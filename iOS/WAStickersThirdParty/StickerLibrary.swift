import UIKit
import SQLite3
import ImageIO
import UniformTypeIdentifiers

/// SQLite is kept in Application Support, not in an iCloud-synchronised directory:
/// copying a live database with iCloud Drive is not a safe synchronisation strategy.
final class StickerLibrary {
    static let shared = StickerLibrary()
    private let url: URL

    private init() {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appendingPathComponent("stickers.sqlite")
    }

    private func open(_ location: URL, readOnly: Bool = false) throws -> OpaquePointer {
        var db: OpaquePointer?
        guard sqlite3_open_v2(location.path, &db, readOnly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE), nil) == SQLITE_OK, let connection = db else {
            if let db = db { sqlite3_close(db) }
            throw LibraryError.database
        }
        sqlite3_busy_timeout(connection, 5000)
        if !readOnly {
            do {
                try execute(connection, "PRAGMA foreign_keys=ON; CREATE TABLE IF NOT EXISTS packs (id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, publisher TEXT NOT NULL, tray BLOB NOT NULL, animated INTEGER NOT NULL); CREATE TABLE IF NOT EXISTS stickers (id INTEGER PRIMARY KEY, pack_id TEXT NOT NULL REFERENCES packs(id) ON DELETE CASCADE, position INTEGER NOT NULL, image BLOB NOT NULL, format TEXT NOT NULL, audio BLOB, emojis BLOB, accessibility TEXT);")
            } catch { sqlite3_close(connection); throw error }
        }
        return connection
    }

    private func execute(_ db: OpaquePointer, _ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw LibraryError.database }
    }

    private func statement(_ db: OpaquePointer, _ sql: String) throws -> OpaquePointer {
        var result: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &result, nil) == SQLITE_OK, let result = result else { throw LibraryError.database }
        return result
    }

    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    private func bind(_ text: String, _ index: Int32, _ stmt: OpaquePointer) {
        _ = sqlite3_bind_text(stmt, index, text, -1, transient)
    }
    private func bind(_ data: Data, _ index: Int32, _ stmt: OpaquePointer) {
        _ = data.withUnsafeBytes { sqlite3_bind_blob(stmt, index, $0.baseAddress, Int32(data.count), transient) }
    }
    private func text(_ stmt: OpaquePointer, _ index: Int32) throws -> String {
        guard let value = sqlite3_column_text(stmt, index) else { throw LibraryError.invalidBackup }
        return String(cString: value)
    }
    private func data(_ stmt: OpaquePointer, _ index: Int32) throws -> Data {
        guard let bytes = sqlite3_column_blob(stmt, index) else { throw LibraryError.invalidBackup }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(stmt, index)))
    }

    func packs() throws -> [StickerPack] {
        let db = try open(url); defer { sqlite3_close(db) }
        return try readPacks(db)
    }

    private func readPacks(_ db: OpaquePointer) throws -> [StickerPack] {
        let query = try statement(db, "SELECT id, name, publisher, tray, animated FROM packs ORDER BY rowid")
        defer { sqlite3_finalize(query) }
        var result: [StickerPack] = []
        while true {
            let step = sqlite3_step(query)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else { throw LibraryError.invalidBackup }
            let pack = try StickerPack(identifier: text(query, 0), name: text(query, 1), publisher: text(query, 2), trayImagePNGData: data(query, 3), publisherWebsite: nil, privacyPolicyWebsite: nil, licenseAgreementWebsite: nil)
            pack.animated = sqlite3_column_int(query, 4) != 0
            let items = try statement(db, "SELECT image, format, audio, emojis, accessibility FROM stickers WHERE pack_id = ? ORDER BY position, id")
            defer { sqlite3_finalize(items) }
            bind(pack.identifier, 1, items)
            while true {
                let itemStep = sqlite3_step(items)
                if itemStep == SQLITE_DONE { break }
                guard itemStep == SQLITE_ROW, pack.stickers.count < Limits.MaxStickersPerPack, let format = ImageDataExtension(rawValue: try text(items, 1)) else { throw LibraryError.invalidBackup }
                let audio = sqlite3_column_type(items, 2) == SQLITE_NULL ? nil : try data(items, 2)
                let emojis: [String]? = sqlite3_column_type(items, 3) == SQLITE_NULL ? nil : try JSONDecoder().decode([String].self, from: data(items, 3))
                let accessibility = sqlite3_column_type(items, 4) == SQLITE_NULL ? nil : try text(items, 4)
                try pack.addSticker(imageData: data(items, 0), type: format, emojis: emojis, accessibilityText: accessibility, soundData: audio)
            }
            result.append(pack)
        }
        return result
    }

    func save(_ pack: StickerPack) throws {
        let db = try open(url); defer { sqlite3_close(db) }
        try save(pack, in: db)
    }

    func updateTrayImage(_ png: Data, for pack: StickerPack) throws -> StickerPack {
        let updated = try StickerPack(identifier: pack.identifier, name: pack.name, publisher: pack.publisher,
                                      trayImagePNGData: png, publisherWebsite: pack.publisherWebsite,
                                      privacyPolicyWebsite: pack.privacyPolicyWebsite, licenseAgreementWebsite: pack.licenseAgreementWebsite)
        updated.animated = pack.animated
        updated.stickers = pack.stickers
        let db = try open(url); defer { sqlite3_close(db) }
        let query = try statement(db, "UPDATE packs SET tray = ? WHERE id = ?"); defer { sqlite3_finalize(query) }
        bind(png, 1, query); bind(pack.identifier, 2, query)
        guard sqlite3_step(query) == SQLITE_DONE, sqlite3_changes(db) == 1 else { throw LibraryError.database }
        return updated
    }

    private func save(_ pack: StickerPack, in db: OpaquePointer) throws {
        try execute(db, "BEGIN IMMEDIATE")
        do {
            let delete = try statement(db, "DELETE FROM packs WHERE id = ?")
            bind(pack.identifier, 1, delete)
            let deleted = sqlite3_step(delete); sqlite3_finalize(delete)
            guard deleted == SQLITE_DONE else { throw LibraryError.database }
            let insert = try statement(db, "INSERT INTO packs (id,name,publisher,tray,animated) VALUES (?,?,?,?,?)")
            bind(pack.identifier, 1, insert); bind(pack.name, 2, insert); bind(pack.publisher, 3, insert); bind(pack.trayImage.data, 4, insert)
            sqlite3_bind_int(insert, 5, pack.animated ? 1 : 0)
            let inserted = sqlite3_step(insert); sqlite3_finalize(insert)
            guard inserted == SQLITE_DONE else { throw LibraryError.database }
            for (position, sticker) in pack.stickers.enumerated() {
                let encodedEmojis = try sticker.emojis.map { try JSONEncoder().encode($0) }
                let item = try statement(db, "INSERT INTO stickers (pack_id,position,image,format,audio,emojis,accessibility) VALUES (?,?,?,?,?,?,?)")
                bind(pack.identifier, 1, item); sqlite3_bind_int(item, 2, Int32(position)); bind(sticker.imageData.data, 3, item); bind(sticker.imageData.type.rawValue, 4, item)
                if let audio = sticker.soundData { bind(audio.data, 5, item) }
                if let emojis = encodedEmojis { bind(emojis, 6, item) }
                if let accessibility = sticker.accessibilityText { bind(accessibility, 7, item) }
                let saved = sqlite3_step(item); sqlite3_finalize(item)
                guard saved == SQLITE_DONE else { throw LibraryError.database }
            }
            try execute(db, "COMMIT")
        } catch { try? execute(db, "ROLLBACK"); throw error }
    }

    func delete(_ pack: StickerPack) throws {
        let db = try open(url); defer { sqlite3_close(db) }
        let query = try statement(db, "DELETE FROM packs WHERE id = ?"); defer { sqlite3_finalize(query) }
        bind(pack.identifier, 1, query)
        guard sqlite3_step(query) == SQLITE_DONE else { throw LibraryError.database }
    }

    private func copy(from source: OpaquePointer, to destination: OpaquePointer) throws {
        guard let backup = sqlite3_backup_init(destination, "main", source, "main") else { throw LibraryError.database }
        let result = sqlite3_backup_step(backup, -1)
        let finish = sqlite3_backup_finish(backup)
        guard result == SQLITE_DONE && finish == SQLITE_OK else { throw LibraryError.database }
    }

    func exportDatabase() throws -> URL {
        let source = try open(url); defer { sqlite3_close(source) }
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
        let destination = try open(target); defer { sqlite3_close(destination) }
        try copy(from: source, to: destination)
        return target
    }

    func importDatabase(from sourceURL: URL) throws {
        let accessing = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessing { sourceURL.stopAccessingSecurityScopedResource() } }
        // Take a local snapshot first, then validate the exact bytes that will be restored.
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
        defer { try? FileManager.default.removeItem(at: temporary) }
        try FileManager.default.copyItem(at: sourceURL, to: temporary)
        let source = try open(temporary, readOnly: true); defer { sqlite3_close(source) }
        let check = try statement(source, "PRAGMA integrity_check"); defer { sqlite3_finalize(check) }
        guard sqlite3_step(check) == SQLITE_ROW, try text(check, 0) == "ok" else { throw LibraryError.invalidBackup }
        let foreignKeys = try statement(source, "PRAGMA foreign_key_check"); defer { sqlite3_finalize(foreignKeys) }
        guard sqlite3_step(foreignKeys) == SQLITE_DONE else { throw LibraryError.invalidBackup }
        let packs = try readPacks(source)
        let count = try statement(source, "SELECT COUNT(*) FROM stickers"); defer { sqlite3_finalize(count) }
        guard sqlite3_step(count) == SQLITE_ROW,
              sqlite3_column_int64(count, 0) == Int64(packs.reduce(0) { $0 + $1.stickers.count }) else { throw LibraryError.invalidBackup }
        let rebuiltURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
        defer { try? FileManager.default.removeItem(at: rebuiltURL) }
        let rebuilt = try open(rebuiltURL); defer { sqlite3_close(rebuilt) }
        for pack in packs { try save(pack, in: rebuilt) }
        let destination = try open(url); defer { sqlite3_close(destination) }
        try copy(from: rebuilt, to: destination)
    }
}

enum LibraryError: LocalizedError {
    case database, invalidBackup, unsupportedMedia, imageTooLarge, animationTooLarge, whatsAppUnavailable
    var errorDescription: String? {
        switch self {
        case .database: return "Impossibile leggere o scrivere il database."
        case .invalidBackup: return "Il database non è valido o non è compatibile."
        case .unsupportedMedia: return "Formato non supportato oppure WebP animato non conforme."
        case .imageTooLarge: return "Non è possibile ottimizzare l'immagine entro il limite consentito."
        case .animationTooLarge: return "Non è possibile comprimere l'animazione entro il limite consentito."
        case .whatsAppUnavailable: return "Invio non riuscito. Verifica WhatsApp e configura un identificativo app diverso da quello di esempio."
        }
    }
}

enum StickerImageImporter {
    private static func isCompliantPNG(_ input: Data, image: UIImage, size: CGSize, maximumBytes: Int, isTray: Bool) -> Bool {
        guard input.count <= maximumBytes, image.imageOrientation == .up,
              let cgImage = image.cgImage, cgImage.width == Int(size.width), cgImage.height == Int(size.height),
              let source = CGImageSourceCreateWithData(input as CFData, nil),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              CGImageSourceGetStatus(source) == .statusComplete, CGImageSourceGetCount(source) == 1,
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { return false }
        return (try? ImageData.imageDataIfCompliant(rawData: input, extensionType: .png, isTray: isTray)) != nil
    }

    static func png(_ image: UIImage, size: CGFloat) throws -> Data {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false
        let output = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { context in
            context.cgContext.interpolationQuality = .high
            let scale = min(size / image.size.width, size / image.size.height)
            let dimensions = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: (size - dimensions.width) / 2, y: (size - dimensions.height) / 2, width: dimensions.width, height: dimensions.height))
        }
        guard let data = output.pngData() else { throw StickerPackError.invalidImage }
        return data
    }

    static func trayPNG(_ url: URL) throws -> Data {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        return try trayPNG(Data(contentsOf: url))
    }

    static func trayPNG(_ input: Data) throws -> Data {
        guard let image = UIImage(data: input), image.size.width > 0, image.size.height > 0 else { throw LibraryError.unsupportedMedia }
        if isCompliantPNG(input, image: image, size: Limits.TrayImageDimensions,
                          maximumBytes: Limits.MaxTrayImageFileSize, isTray: true) { return input }
        let rendered = try png(image, size: Limits.TrayImageDimensions.width)
        if rendered.count <= Limits.MaxTrayImageFileSize { return rendered }
        if let resized = UIImage(data: rendered),
           let optimized = StickerPNGQuantizer.png(for: resized, maximumBytes: UInt(Limits.MaxTrayImageFileSize)) {
            return optimized
        }
        throw LibraryError.imageTooLarge
    }

    static func load(_ url: URL, animated: Bool, caption: String = "") async throws -> (Data, ImageDataExtension) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        if animated { return (try await AnimatedStickerImporter.load(url), .webp) }
        return try load(Data(contentsOf: url), caption: caption)
    }

    static func load(_ input: Data, caption: String = "") throws -> (Data, ImageDataExtension) {
        guard let image = UIImage(data: input) else { throw LibraryError.unsupportedMedia }
        // Keep compliant, unmodified PNGs byte-for-byte; other formats still need conversion.
        if caption.isEmpty, isCompliantPNG(input, image: image, size: Limits.ImageDimensions,
                                          maximumBytes: Limits.MaxStaticStickerFileSize, isTray: false) {
            return (input, .png)
        }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false
        let output = UIGraphicsImageRenderer(size: CGSize(width: 512, height: 512), format: format).image { context in
            context.cgContext.interpolationQuality = .high
            let scale = min(512 / image.size.width, 512 / image.size.height)
            let dimensions = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: (512 - dimensions.width) / 2, y: (512 - dimensions.height) / 2,
                                  width: dimensions.width, height: dimensions.height))
            if !caption.isEmpty {
                let paragraph = NSMutableParagraphStyle(); paragraph.alignment = .center
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.boldSystemFont(ofSize: 42), .foregroundColor: UIColor.white,
                    .strokeColor: UIColor.black, .strokeWidth: -4, .paragraphStyle: paragraph
                ]
                (caption as NSString).draw(in: CGRect(x: 16, y: 390, width: 480, height: 110), withAttributes: attributes)
            }
        }
        guard let data = output.pngData() else { throw StickerPackError.invalidImage }
        if data.count <= Limits.MaxStaticStickerFileSize { return (data, .png) }
        if let optimized = StickerPNGQuantizer.png(for: output, maximumBytes: UInt(Limits.MaxStaticStickerFileSize)) {
            return (optimized, .png)
        }
        throw LibraryError.imageTooLarge
    }
}
