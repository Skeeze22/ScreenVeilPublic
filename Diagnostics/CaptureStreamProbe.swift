#if DEBUG
import AppKit
import AVFoundation
import ScreenCaptureKit

/// Получает настоящие видеокадры в последовательной очереди и при необходимости кодирует эти же кадр
/// Проверяется каждый полный кадр, а не один снимок
final class CaptureStreamProbe: NSObject, SCStreamOutput {
    let queue = DispatchQueue(label: "ScreenVeil.synthetic-capture")
    private let lock = NSLock()
    private var completeFrames = 0
    private var maskedFrames = 0
    private var backgroundFrames = 0
    private var redCentreFrames = 0
    private var centreSamples = Set<String>()
    private var edgeSamples = Set<String>()
    private var failure: String?
    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var started = false
    private var encodedFrames = 0

    init(width: Int, height: Int, movie: URL?) throws {
        super.init()
        if let movie {
            try? FileManager.default.removeItem(at: movie)
            let writer = try AVAssetWriter(outputURL: movie, fileType: .mov)
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width, AVVideoHeightKey: height
            ])
            input.expectsMediaDataInRealTime = true
            guard writer.canAdd(input) else { throw CocoaError(.featureUnsupported) }
            writer.add(input)
            self.writer = writer
            self.input = input
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let info = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let rawStatus = info.first?[.status] as? Int,
              SCFrameStatus(rawValue: rawStatus) == .complete,
              let buffer = sampleBuffer.imageBuffer else { return }
        inspect(buffer)
        if let writer, let input {
            if !started {
                started = writer.startWriting()
                if started { writer.startSession(atSourceTime: sampleBuffer.presentationTimeStamp) }
            }
            if started, input.isReadyForMoreMediaData {
                if input.append(sampleBuffer) { encodedFrames += 1 }
                else { failure = writer.error?.localizedDescription ?? "Could not append a video frame." }
            }
        }
    }

    private func inspect(_ buffer: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let bytes = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) else { return }
        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        func rgba(_ x: Int, _ y: Int) -> [Int] {
            let offset = y * stride + x * 4
            return [Int(bytes[offset + 2]), Int(bytes[offset + 1]), Int(bytes[offset]), Int(bytes[offset + 3])]
        }
        let centre = rgba(width / 2, height / 2)
        let edge = rgba(width / 8, height / 2)
        func red(_ c: [Int]) -> Bool { c[3] > 250 && c[0] > 180 && c[0] > c[1] + 100 && c[0] > c[2] + 100 }
        lock.lock()
        completeFrames += 1
        if centre[3] > 250 && centre.prefix(3).max()! < 16 { maskedFrames += 1 }
        if red(edge) { backgroundFrames += 1 }
        if red(centre) { redCentreFrames += 1 }
        centreSamples.insert(centre.map(String.init).joined(separator: ","))
        edgeSamples.insert(edge.map(String.init).joined(separator: ","))
        lock.unlock()
    }

    func finish() async -> [String: Any] {
        // Вызывается после stopCapture, обрабатываем оставшиеся кадры перед завершением записи
        queue.sync {}
        if let writer, let input {
            input.markAsFinished()
            if started {
                await withCheckedContinuation { continuation in
                    writer.finishWriting { continuation.resume() }
                }
            } else { writer.cancelWriting() }
            if writer.status != .completed { failure = writer.error?.localizedDescription ?? "No video frames were encoded." }
        }
        return statistics()
    }

    private func statistics() -> [String: Any] {
        lock.lock()
        defer { lock.unlock() }
        let frames = completeFrames
        let result: [String: Any] = [
            "completeFrames": frames, "maskedFrames": maskedFrames,
            "syntheticBackgroundFrames": backgroundFrames, "redCentreFrames": redCentreFrames,
            "centreColours": centreSamples.sorted(), "edgeColours": edgeSamples.sorted(), "encodedFrames": encodedFrames,
            "allFramesMasked": frames >= 5 && maskedFrames == frames && backgroundFrames == frames && edgeSamples.count >= 2,
            "allFramesShowBackground": frames >= 5 && redCentreFrames == frames && backgroundFrames == frames && centreSamples.count >= 2,
            "encodingError": failure ?? ""
        ]
        return result
    }

    @MainActor
    static func capture(filter: SCContentFilter, width: Int, height: Int, sourceRect: CGRect? = nil, movie: URL?) async throws -> [String: Any] {
        let configuration = SCStreamConfiguration()
        configuration.width = width
        configuration.height = height
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 15)
        configuration.queueDepth = 5
        configuration.scalesToFit = true
        configuration.showsCursor = false
        configuration.capturesAudio = false
        if let sourceRect { configuration.sourceRect = sourceRect }
        let output = try CaptureStreamProbe(width: width, height: height, movie: movie)
        let stream = SCStream(filter: filter, configuration: configuration, delegate: nil)
        try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: output.queue)
        try await stream.startCapture()
        do { try await Task.sleep(nanoseconds: 900_000_000) }
        catch { try? await stream.stopCapture(); _ = await output.finish(); throw error }
        try await stream.stopCapture()
        var result = await output.finish()
        if let movie { result["savedRecording"] = try await verifyMovie(movie) }
        return result
    }

    /// Декодируем сохранённую H.264-запись отдельным этапом приёмки
    /// Проверки буферов не выявят пустой или некорректно завершённый видеофайл
    private static func verifyMovie(_ url: URL) async throws -> [String: Any] {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw CocoaError(.fileReadCorruptFile) }
        let reader = try AVAssetReader(asset: asset)
        let trackOutput = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        reader.add(trackOutput)
        guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadCorruptFile) }
        let decoded = try CaptureStreamProbe(width: 480, height: 280, movie: nil)
        while let sample = trackOutput.copyNextSampleBuffer() {
            if let buffer = sample.imageBuffer { decoded.inspect(buffer) }
        }
        guard reader.status == .completed else { throw reader.error ?? CocoaError(.fileReadCorruptFile) }
        var result = decoded.statistics()
        result["durationSeconds"] = duration.seconds
        return result
    }
}
#endif
