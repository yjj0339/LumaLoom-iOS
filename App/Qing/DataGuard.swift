import Foundation
import SwiftData

/// 账本保护：升级前先把数据库原样复制一份；数据库打不开时绝不悄悄换成空账本，而是用旧格式读出来自动搬回
enum StoreGuard {
    static let fm = FileManager.default

    static var protectFolder: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("数据保护", isDirectory: true)
    }
    static var currentVersion: String {
        let s = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(s)(\(b))"
    }
    static var stamp: String { Fmt.make("yyyyMMdd-HHmmss").string(from: Date()) }

    /// 最近一次打开数据库出的问题（给「我的」页面显示）
    static var lastProblem: String? {
        get { UserDefaults.standard.string(forKey: "storeProblem") }
        set { UserDefaults.standard.set(newValue, forKey: "storeProblem") }
    }
    static func preserve(_ url: URL, reason: String) throws {
        let dir = protectFolder.appendingPathComponent("\(reason)-\(stamp)-\(UUID())", isDirectory:true)
        try fm.createDirectory(at:dir,withIntermediateDirectories:true)
        for suffix in ["","-wal","-shm"] {
            let source = URL(fileURLWithPath:url.path+suffix)
            if !suffix.isEmpty && !fm.fileExists(atPath:source.path) { continue }
            let target = dir.appendingPathComponent(source.lastPathComponent)
            try fm.copyItem(at:source,to:target)
            guard fm.contentsEqual(atPath:source.path,andPath:target.path) else { throw VaultError.invalid }
        }
    }

    static func open(_ path: URL, schema: Schema, version: String, previous: String?) throws -> ModelContainer {
        let existing = fm.fileExists(atPath:path.path)
        if previous != nil && !existing { throw VaultError.invalid }
        if existing && previous != version { try preserve(path,reason:"升级前") }
        if existing {
            let size = try fm.attributesOfItem(atPath:path.path)[.size] as? NSNumber
            guard (size?.intValue ?? 0) > 0 else { throw VaultError.invalid }
        }
        let store = try ModelContainer(for:schema,configurations:ModelConfiguration(schema:schema,url:path))
        let context = ModelContext(store)
        if existing && previous != version {
            try Backup.checkpoint(try Backup.snapshot(context),label:"升级前")
        } else {
            _ = try context.fetchCount(FetchDescriptor<Entry>())
        }
        return store
    }

    static func salvage(_ url: URL) {
        guard fm.fileExists(atPath:url.path) else { return }
        do {
            try preserve(url,reason:"打不开")
            let old = Schema([Entry.self,TodoItem.self,Habit.self,HabitLog.self,FocusSession.self,Countdown.self])
            let cfg = ModelConfiguration(schema:old,url:url,allowsSave:false)
            let db = try ModelContainer(for:old,configurations:cfg)
            let rescue = try Backup.snapshot(ModelContext(db),includeNew:false)
            if rescue.total > 0 { try Backup.checkpoint(rescue,label:"旧版找回") }
        } catch { return }
    }

    /// 能用来找回的备份：自动备份 + 数据保护里的 json，新的在前
    struct Item: Identifiable {
        var id: URL { url }
        let url: URL
        let date: Date
        let entries: Int
        let total: Int
        let label: String
    }
    static func backups() -> [Item] {
        var out: [Item] = []
        for (dir, label) in [(Backup.autoFolder, "自动备份"), (protectFolder, "数据保护")] {
            let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for u in files where u.pathExtension == "json" {
                guard let d = try? Data(contentsOf: u), let f = Backup.decode(d) else { continue }
                let total = f.total
                out.append(Item(url: u, date: f.exportedAt, entries: f.entries.count, total: total, label: label))
            }
        }
        return out.sorted { $0.date > $1.date }
    }
}
