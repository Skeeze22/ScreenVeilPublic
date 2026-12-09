import Foundation
import SwiftData
import SQLite3
import Darwin

/// Ремонт и миграция выполняются на временном снимке SQLite.
@MainActor
enum PresetStoreBootstrap {
    enum Phase: String, CaseIterable {
        case backup, repair, migration, names, validation, promotion
    }

    struct OpenedStore {
        let container: ModelContainer
        let lease: StoreLease
        let backupURL: URL?
    }

    static func open(at url: URL, defaults: UserDefaults,
                     checkpoint: (Phase) throws -> Void = { _ in }) throws -> OpenedStore {
        var phase = Phase.backup
        var backupURL: URL?
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let lease = try StoreLease(url: url)
            let directory = url.deletingLastPathComponent().appendingPathComponent(".bootstrap-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
            defer { try? FileManager.default.removeItem(at: directory) }
            let stagedURL = directory.appendingPathComponent("staged.store")
            let exists = FileManager.default.fileExists(atPath: url.path)
            var original: SQLiteStoreConnection? = exists ? try SQLiteStoreConnection(url: url) : nil
            try original?.lockExclusively()
            let expectedPanels = try original?.panelCount()
            if let original {
                try original.validateStore()
                let firstBackup = url.appendingPathExtension("before-bootstrap.sqlite")
                var isDirectory: ObjCBool = false
                let occupied = FileManager.default.fileExists(atPath: firstBackup.path, isDirectory: &isDirectory)
                guard !isDirectory.boolValue else { throw BootstrapError(message: "The preset backup path is occupied by a directory.") }
                // Готовые снимки восстановления неизменяемы. Следующий запуск не должен перезаписать исходную копию старой базы
                let backup = occupied ? url.appendingPathExtension("before-bootstrap-\(UUID().uuidString).sqlite") : firstBackup
                try original.snapshot(to: backup)
                backupURL = backup
                try original.snapshot(to: stagedURL)
            }
            try checkpoint(phase)

            phase = .repair
            try LegacyPresetStoreRepair.repairIfNeeded(at: stagedURL)
            try checkpoint(phase)
            phase = .migration
            let schema = Schema([PanelData.self, PresetData.self])
            let staged = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: stagedURL)])
            staged.mainContext.autosaveEnabled = false
            try checkpoint(phase)
            phase = .names
            try PresetRepository.importLegacyNames(in: staged.mainContext, defaults: defaults)
            try checkpoint(phase)
            phase = .validation
            let panels = try staged.mainContext.fetch(FetchDescriptor<PanelData>())
            let presets = try staged.mainContext.fetch(FetchDescriptor<PresetData>())
            guard expectedPanels == nil || expectedPanels == panels.count,
                  Set(panels.map(\.id)).count == panels.count,
                  Set(presets.map(\.number)).count == presets.count,
                  Set(panels.compactMap(\.presetId)).isSubset(of: Set(presets.map(\.number))) else {
                throw BootstrapError(message: "Preset validation failed: records are missing or duplicated.")
            }
            // Декодируем поля Codable и проверяем количество записей
            for panel in panels { _ = PanelSnapshot(record: panel) }
            let prepared = try SQLiteStoreConnection(url: stagedURL)
            try prepared.validateStore()
            try prepared.execute("CREATE TABLE IF NOT EXISTS SCREENVEIL_BOOTSTRAP (version INTEGER PRIMARY KEY)")
            try prepared.execute("INSERT OR IGNORE INTO SCREENVEIL_BOOTSTRAP VALUES (1)")
            let readyURL = directory.appendingPathComponent("ready.sqlite")
            try prepared.snapshot(to: readyURL)
            try checkpoint(phase)
            phase = .promotion
            try checkpoint(phase)
            if let destination = original {
                let ready = try SQLiteStoreConnection(url: readyURL)
                try ready.copy(into: destination)
                original = nil
            } else {
                guard Darwin.link(readyURL.path, url.path) == 0 else {
                    throw BootstrapError(message: "Could not publish the new preset store: \(String(cString: strerror(errno)))")
                }
               
                guard Darwin.unlink(readyURL.path) == 0 else {
                    throw BootstrapError(message: "Could not finish publishing the preset store: \(String(cString: strerror(errno)))")
                }
            }
            let loaded = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
            return OpenedStore(container: loaded, lease: lease, backupURL: backupURL)
        } catch {
            let recovery = backupURL.map { "\nBackup: \($0.path)" } ?? ""
            throw BootstrapError(message: "Could not open presets (\(phase.rawValue)): \(error.localizedDescription)\(recovery)")
        }
    }

    struct BootstrapError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
}

/// Удерживается всё время жизни контейнера приложения
final class StoreLease {
    private let descriptor: Int32

    init(url: URL) throws {
        let descriptor = Darwin.open(url.appendingPathExtension("screenveil-lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw PresetStoreBootstrap.BootstrapError(message: "Could not lock the preset store: \(String(cString: strerror(errno)))") }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            Darwin.close(descriptor)
            throw PresetStoreBootstrap.BootstrapError(message: "The preset store is already in use. Close the other ScreenVeil instance and retry.")
        }
        self.descriptor = descriptor
    }

    deinit { flock(descriptor, LOCK_UN); Darwin.close(descriptor) }
}


final class SQLiteStoreConnection {
    private let db: OpaquePointer
    private var closed = false

    init(url: URL, create: Bool = false) throws {
        var pointer: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | (create ? SQLITE_OPEN_CREATE : 0)
        guard sqlite3_open_v2(url.path, &pointer, flags, nil) == SQLITE_OK, let pointer else {
            let message = pointer.map { String(cString: sqlite3_errmsg($0)) } ?? "Could not open the preset database."
            sqlite3_close(pointer)
            throw PresetStoreBootstrap.BootstrapError(message: message)
        }
        db = pointer
        sqlite3_busy_timeout(db, 1000)
    }

    deinit { if !closed { sqlite3_close(db) } }

    private func close() throws {
        guard sqlite3_close(db) == SQLITE_OK else { throw failure() }
        closed = true
    }

    func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw failure() }
    }

    func scalar(_ sql: String) throws -> String? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw failure() }
        defer { sqlite3_finalize(statement) }
        let status = sqlite3_step(statement)
        if status == SQLITE_DONE { return nil }
        guard status == SQLITE_ROW else { throw failure() }
        return sqlite3_column_text(statement, 0).map { String(cString: $0) }
    }

    func lockExclusively() throws {
        try execute("PRAGMA locking_mode=EXCLUSIVE")
        try execute("BEGIN EXCLUSIVE")
        try execute("COMMIT")
    }

    func panelCount() throws -> Int {
        guard let count = try scalar("SELECT COUNT(*) FROM ZPANELDATA"), let value = Int(count) else { throw failure() }
        return value
    }

    func validateStore() throws {
        guard try scalar("PRAGMA quick_check") == "ok",
              try scalar("SELECT name FROM sqlite_master WHERE name='Z_METADATA'") != nil else {
            throw PresetStoreBootstrap.BootstrapError(message: "The file is not a valid ScreenVeil SwiftData store.")
        }
        if try scalar("SELECT name FROM sqlite_master WHERE name='SCREENVEIL_BOOTSTRAP'") != nil,
           let version = try scalar("SELECT MAX(version) FROM SCREENVEIL_BOOTSTRAP"), Int(version) != 1 {
            throw PresetStoreBootstrap.BootstrapError(message: "This store was opened by a newer ScreenVeil version. Update the app before opening it.")
        }
    }

    func copy(into destination: SQLiteStoreConnection) throws {
        guard let operation = sqlite3_backup_init(destination.db, "main", db, "main") else { throw destination.failure() }
        let status = sqlite3_backup_step(operation, -1)
        let finished = sqlite3_backup_finish(operation)
        guard status == SQLITE_DONE, finished == SQLITE_OK else {
            let code = status == SQLITE_DONE ? finished : status
            throw PresetStoreBootstrap.BootstrapError(message: "SQLite copy failed (\(code)): \(String(cString: sqlite3_errstr(code)))")
        }
    }

    func snapshot(to url: URL) throws {
        let temporary = url.appendingPathExtension("partial-\(UUID().uuidString)")
        defer {
         
            for path in [temporary.path, temporary.path + "-wal", temporary.path + "-shm"] {
                try? FileManager.default.removeItem(atPath: path)
            }
        }
        do {
            let destination = try SQLiteStoreConnection(url: temporary, create: true)
            try copy(into: destination)
     
            try destination.execute("PRAGMA journal_mode=DELETE")
            guard try destination.scalar("PRAGMA quick_check") == "ok" else { throw destination.failure() }
            try destination.close()
        }

        guard Darwin.rename(temporary.path, url.path) == 0 else {
            throw PresetStoreBootstrap.BootstrapError(message: "Could not publish the preset backup: \(String(cString: strerror(errno)))")
        }
    }

    private func failure() -> PresetStoreBootstrap.BootstrapError {
        .init(message: String(cString: sqlite3_errmsg(db)))
    }
}
