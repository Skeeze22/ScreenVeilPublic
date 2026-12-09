import SwiftUI
import SwiftData
import SQLite3

@MainActor
final class PersistenceController: ObservableObject {
    @Published private(set) var container: ModelContainer?
    @Published private(set) var errorMessage: String?
    @Published private(set) var backupURL: URL?
    private let storeURL: URL?
    private let defaults: UserDefaults
    private var storeLease: StoreLease?
    private let checkpoint: (PresetStoreBootstrap.Phase) throws -> Void

    init(storeURL: URL? = nil, defaults: UserDefaults = .standard,
         checkpoint: @escaping (PresetStoreBootstrap.Phase) throws -> Void = { _ in }) {
        self.storeURL = storeURL
        self.defaults = defaults
        self.checkpoint = checkpoint
        reload()
    }

    func reload() {
        guard container == nil else { return }
        do {
            let schema = Schema([PanelData.self, PresetData.self])
            var configuration = ModelConfiguration(schema: schema)
            if let storeURL { configuration = ModelConfiguration(schema: schema, url: storeURL) }
            #if DEBUG
            // Явный каталог используется отдельными проверками. Обычный запуск
            // Xcode сохраняет стандартный URL SwiftData в контейнере приложения.
            if storeURL == nil, let path = ProcessInfo.processInfo.environment["SCREENVEIL_DATA_DIRECTORY"] {
                let directory = URL(fileURLWithPath: path, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                configuration = ModelConfiguration(schema: schema, url: directory.appendingPathComponent("default.store"))
            }
            #endif
            if storeURL == nil, !FileManager.default.fileExists(atPath: configuration.url.path) {
                let nested = configuration.url.deletingLastPathComponent()
                    .appendingPathComponent("ScreenVeil/default.store")
                if FileManager.default.fileExists(atPath: nested.path) {
                    configuration = ModelConfiguration(schema: schema, url: nested)
                }
            }
            let opened = try PresetStoreBootstrap.open(at: configuration.url, defaults: defaults, checkpoint: checkpoint)
            storeLease = opened.lease
            backupURL = opened.backupURL
            container = opened.container
            errorMessage = nil
        } catch {
            // Не удаляем и не заменяем пользовательское хранилище пустым при ошибке открытия
            errorMessage = error.localizedDescription
            container = nil
        }
    }
}

struct PersistenceFailureView: View {
    @ObservedObject var persistence: PersistenceController

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "Presets_unavailable", defaultValue: "Could not open saved presets"))
                .font(.headline)
            Text(persistence.errorMessage ?? "").textSelection(.enabled)
            Text(String(localized: "Presets_preserved", defaultValue: "Your saved data has not been deleted. Retry or contact support."))
            Button(String(localized: "Retry", defaultValue: "Retry")) { persistence.reload() }
        }
        .padding()
        .frame(width: 320)
    }
}

/// Граница совместимости с прежним хранилищем без версий схемы
enum LegacyPresetStoreRepair {
    static func repairIfNeeded(at url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        var pointer: OpaquePointer?
        guard sqlite3_open_v2(url.path, &pointer, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK,
              let db = pointer else {
            defer { sqlite3_close(pointer) }
            throw RepairError(message: "Could not open the existing preset database.")
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 1000)

        func execute(_ sql: String) throws {
            guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
                throw RepairError(message: String(cString: sqlite3_errmsg(db)))
            }
        }
        func strings(_ sql: String) throws -> Set<String> {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
                throw RepairError(message: String(cString: sqlite3_errmsg(db)))
            }
            defer { sqlite3_finalize(statement) }
            var result = Set<String>()
            var status = sqlite3_step(statement)
            while status == SQLITE_ROW {
                if let value = sqlite3_column_text(statement, 0) { result.insert(String(cString: value)) }
                status = sqlite3_step(statement)
            }
            guard status == SQLITE_DONE else { throw RepairError(message: String(cString: sqlite3_errmsg(db))) }
            return result
        }
        let tables = try strings("SELECT name FROM sqlite_master WHERE type='table'")
        guard tables.contains("ZPANELDATA") else { return }
        if tables.contains("SCREENVEIL_REPAIRS"),
           try strings("SELECT version FROM SCREENVEIL_REPAIRS WHERE version='1'").contains("1") { return }
        let columns = try strings("SELECT name FROM pragma_table_info('ZPANELDATA')")
        // Необязательные столбцы исправляются только при наличии точной старой структуры
        // Строки, радиус и уровень заполняют обязательные поля SwiftData
        // Прозрачность и оформление текста воспроизводят прежние значения интерфейса
        // Столбцы выравнивания соответствуют старому представлению enum
        // Компоненты цвета исправляются независимо: строка может смешивать нормализованные и байтовые значения
        let candidates: [(Set<String>, String)] = [
            (["ZPATH"], "UPDATE ZPANELDATA SET ZPATH='' WHERE ZPATH IS NULL"),
            (["ZTEXT1"], "UPDATE ZPANELDATA SET ZTEXT1='' WHERE ZTEXT1 IS NULL"),
            (["ZCORNERRADIUS"], "UPDATE ZPANELDATA SET ZCORNERRADIUS=20 WHERE ZCORNERRADIUS IS NULL"),
            (["ZWINDOWLEVELRAWVALUE"], "UPDATE ZPANELDATA SET ZWINDOWLEVELRAWVALUE='screenSaver' WHERE ZWINDOWLEVELRAWVALUE IS NULL OR ZWINDOWLEVELRAWVALUE=''"),
            (["ZOPACITY", "ZBLUR", "ZCOLOR"], "UPDATE ZPANELDATA SET ZOPACITY=CASE WHEN ZBLUR IS NOT NULL THEN 0.8 WHEN ZCOLOR IS NOT NULL THEN 1.0 ELSE 0.0 END WHERE ZOPACITY IS NULL"),
            (["ZTEXTFONT", "ZTEXT"], "UPDATE ZPANELDATA SET ZTEXTFONT=CASE WHEN ZTEXT IS NOT NULL THEN 'SFPro-Regular' ELSE 'HelveticaNeue-Light' END WHERE ZTEXTFONT IS NULL OR ZTEXTFONT=''"),
            (["ZTEXTSIZE", "ZTEXT"], "UPDATE ZPANELDATA SET ZTEXTSIZE=CASE WHEN ZTEXT IS NOT NULL THEN 15 ELSE 0 END WHERE ZTEXTSIZE IS NULL"),
            (["ZLEADING", "ZTRAILING", "ZCENTER", "ZTEXT"], "UPDATE ZPANELDATA SET ZLEADING='leading' WHERE ZTEXT IS NOT NULL AND ZLEADING IS NULL AND ZTRAILING IS NULL AND ZCENTER IS NULL"),
            (["ZLEADING", "ZTRAILING", "ZCENTER", "ZTEXT"], "UPDATE ZPANELDATA SET ZCENTER='center' WHERE ZTEXT IS NULL AND ZLEADING IS NULL AND ZTRAILING IS NULL AND ZCENTER IS NULL"),
            (["ZRED1", "ZGREEN1", "ZBLUE1", "ZALPHA1", "ZTEXT"], "UPDATE ZPANELDATA SET ZRED1=CASE WHEN ZTEXT IS NOT NULL THEN 0.345098 ELSE 1.0 END, ZGREEN1=CASE WHEN ZTEXT IS NOT NULL THEN 0.345098 ELSE 1.0 END, ZBLUE1=CASE WHEN ZTEXT IS NOT NULL THEN 0.345098 ELSE 1.0 END, ZALPHA1=1.0 WHERE ZRED1 IS NULL OR ZGREEN1 IS NULL OR ZBLUE1 IS NULL OR ZALPHA1 IS NULL")
        ]
        let firstBackup = url.appendingPathExtension("before-repair-v1.sqlite")
        let backupURL = FileManager.default.fileExists(atPath: firstBackup.path)
            ? url.appendingPathExtension("before-repair-v1-\(UUID().uuidString).sqlite") : firstBackup
        try backup(db, to: backupURL)
        try execute("BEGIN IMMEDIATE")
        do {
            for (required, sql) in candidates where required.isSubset(of: columns) { try execute(sql) }
            // Нормализуем каналы независимо: байтовое значение одного канала не должно повторно делить уже нормализованные значения других
            for column in ["ZRED", "ZGREEN", "ZBLUE", "ZRED1", "ZGREEN1", "ZBLUE1"] where columns.contains(column) {
                try execute("UPDATE ZPANELDATA SET \(column)=\(column)/255.0 WHERE \(column)>1.0")
            }
            try execute("CREATE TABLE IF NOT EXISTS SCREENVEIL_REPAIRS (version TEXT PRIMARY KEY)")
            try execute("INSERT INTO SCREENVEIL_REPAIRS(version) VALUES ('1')")
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private static func backup(_ source: OpaquePointer, to url: URL) throws {
        let temporary = url.appendingPathExtension("partial-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temporary) }
        var destination: OpaquePointer?
        guard sqlite3_open(temporary.path, &destination) == SQLITE_OK, let destination else {
            sqlite3_close(destination)
            throw RepairError(message: "Could not create the preset backup.")
        }
        guard let operation = sqlite3_backup_init(destination, "main", source, "main") else {
            sqlite3_close(destination)
            throw RepairError(message: "Could not initialize the preset backup.")
        }
        let status = sqlite3_backup_step(operation, -1)
        let finished = sqlite3_backup_finish(operation)
        let closed = sqlite3_close(destination)
        guard status == SQLITE_DONE, finished == SQLITE_OK, closed == SQLITE_OK else {
            throw RepairError(message: "Could not complete the preset backup. The original store was not changed.")
        }
        try FileManager.default.moveItem(at: temporary, to: url)
    }

    struct RepairError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
}
