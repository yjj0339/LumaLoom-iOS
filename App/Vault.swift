import SwiftUI
import CryptoKit
import UniformTypeIdentifiers

struct Work: Codable, Identifiable, Equatable {
    var id = UUID()
    var art: Art
    var title: String
    var time = Date()
}
struct Shelf: Codable, Equatable {
    var draft = Art()
    var items: [Work] = []
    var build = ""
    var planner: Planner? = nil
    var islandState: Harbor? = nil
}
struct Archive: Codable {
    let format: Int
    let payload: Data
    let digest: Data
    static func encode(_ shelf: Shelf) throws -> Data {
        let data = try JSONEncoder().encode(shelf)
        return try JSONEncoder().encode(Archive(format:shelf.islandState != nil ? 3 : (shelf.planner == nil ? 1 : 2), payload:data, digest:Data(SHA256.hash(data:data))))
    }
    static func decode(_ data: Data) throws -> Shelf {
        let file = try JSONDecoder().decode(Self.self, from:data)
        guard (1...3).contains(file.format), Data(SHA256.hash(data:file.payload)) == file.digest else { throw VaultError.invalid }
        let shelf = try JSONDecoder().decode(Shelf.self, from:file.payload)
        guard (file.format != 2 || shelf.planner != nil), (file.format == 3) == (shelf.islandState != nil),
              shelf.harbor.valid, shelf.agenda.valid, shelf.draft.valid, shelf.items.allSatisfy({ $0.art.valid && $0.title.count <= 80 }),
              Set(shelf.items.map(\.id)).count == shelf.items.count else { throw VaultError.invalid }
        return shelf
    }
}
enum VaultError: Error { case invalid }
struct FileBackup: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw VaultError.invalid }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents:data)
    }
}
@MainActor final class Vault: ObservableObject {
    @Published private(set) var shelf = Shelf()
    @Published private(set) var blocked = false
    @Published private(set) var recoveryID = UUID()
    @Published var warning: String?
    let root: URL
    let version: String
    let defaults: UserDefaults?
    var main: URL { root.appendingPathComponent("library.json") }
    var marker: URL { root.appendingPathComponent("initialized") }
    var copies: [URL] {
        ((try? FileManager.default.contentsOfDirectory(at:root, includingPropertiesForKeys:nil)) ?? [])
            .filter { $0.pathExtension == "loom" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
    init(folder: URL? = nil, version: String = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1") {
        root = folder ?? URL.applicationSupportDirectory.appendingPathComponent("Studio")
        defaults = folder == nil ? .standard : nil
        self.version = version
        load()
    }
    private func write(_ data: Data, _ url: URL) throws {
        try data.write(to:url, options:[.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    private func snapshot(_ data: Data, tag: String) throws {
        let file = root.appendingPathComponent("\(Int64(Date().timeIntervalSince1970*1000))-\(tag)-\(UUID()).loom")
        try write(data,file)
        guard try Data(contentsOf:file) == data else { throw VaultError.invalid }
        if tag == "auto" {
            for old in copies.filter({ $0.lastPathComponent.contains("-auto-") }).dropFirst(10) {
                try? FileManager.default.removeItem(at:old)
            }
        }
    }
    func load() {
        do {
            try FileManager.default.createDirectory(at:root, withIntermediateDirectories:true)
            if FileManager.default.fileExists(atPath:main.path) {
                let raw = try Data(contentsOf:main)
                var value = try Archive.decode(raw)
                if value.build != version { try snapshot(raw,tag:"upgrade") }
                if value.build != version {
                    value.build = version
                    try write(Archive.encode(value),main)
                }
                shelf = value
            } else {
                guard defaults?.bool(forKey:"loomCreated") != true,
                      try FileManager.default.contentsOfDirectory(atPath:root.path).isEmpty else { throw VaultError.invalid }
                let first = Shelf(build:version)
                try write(Archive.encode(first),main)
                shelf = first
            }
            defaults?.set(true,forKey:"loomCreated")
            try write(Data([1]),marker)
            blocked = false
            warning = nil
        } catch { blocked = true }
    }
    @discardableResult func commit(_ next: Shelf) -> Bool {
        guard !blocked else { return false }
        do {
            let old = try Data(contentsOf:main)
            guard try Archive.decode(old) == shelf else { throw VaultError.invalid }
            let new = try Archive.encode(next)
            _ = try Archive.decode(new)
            try snapshot(old,tag:"auto")
            try write(new,main)
            shelf = next
            return true
        } catch {
            blocked = true
            return false
        }
    }
    func saveDraft(_ art: Art) {
        if shelf.draft != art { var updated = shelf; updated.draft = art; commit(updated) }
    }
    func backup() throws {
        guard !blocked else { throw VaultError.invalid }
        let data = try Data(contentsOf:main)
        _ = try Archive.decode(data)
        try snapshot(data,tag:"manual")
    }
    func restore(_ data: Data) throws {
        var value = try Archive.decode(data)
        value.build = version
        if FileManager.default.fileExists(atPath:main.path) {
            let original = try Data(contentsOf:main)
            try snapshot(original,tag:"before")
        }
        try write(Archive.encode(value),main)
        load()
        if blocked { throw VaultError.invalid }
        recoveryID = UUID()
    }
}
