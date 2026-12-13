import SwiftUI
import SwiftData
import LocalAuthentication
import UniformTypeIdentifiers

@MainActor final class SharedStore: ObservableObject {
    static let shared = SharedStore()
    @Published private(set) var container: ModelContainer?
    private let schema = Schema(allModels)
    private let base = URL.applicationSupportDirectory.appendingPathComponent("Qing",isDirectory:true)
    private var manifest: URL { base.appendingPathComponent("active.json") }
    private struct Location: Codable { let id: UUID; let version: String }
    private init() { open() }

    private func url(_ id: UUID) -> URL { base.appendingPathComponent(id.uuidString+".store") }
    private func activate(_ db: ModelContainer,_ id: UUID) throws {
        let value = Location(id:id,version:StoreGuard.currentVersion)
        try JSONEncoder().encode(value).write(to:manifest,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
        UserDefaults.standard.set(true,forKey:"loomLedgerCreated")
        StoreGuard.lastProblem = nil
        container = db
    }
    func open() {
        let files = FileManager.default
        var original: URL?
        do {
            #if DEBUG
            if Launch.demo || UserDefaults.standard.string(forKey:"preview") != nil {
                let db = try ModelContainer(for:schema,configurations:ModelConfiguration(schema:schema,isStoredInMemoryOnly:true))
                if Launch.demo { Demo.seed(db.mainContext) }
                container = db
                return
            }
            #endif
            try files.createDirectory(at:base,withIntermediateDirectories:true)
            var old: Location?
            if files.fileExists(atPath:manifest.path) {
                old = try JSONDecoder().decode(Location.self,from:Data(contentsOf:manifest))
            } else {
                guard !UserDefaults.standard.bool(forKey:"loomLedgerCreated"),
                      try files.contentsOfDirectory(atPath:base.path).isEmpty else { throw VaultError.invalid }
            }
            let id = old?.id ?? UUID()
            original = url(id)
            let db = try StoreGuard.open(url(id),schema:schema,version:StoreGuard.currentVersion,previous:old?.version)
            try activate(db,id)
        } catch {
            if let original { StoreGuard.salvage(original) }
            StoreGuard.lastProblem = "账本未能安全打开，已暂停写入，原文件保留。"
            container = nil
        }
    }
    func recover(_ file: Backup.File) throws {
        guard container == nil, file.total > 0 else { throw VaultError.invalid }
        let id = UUID()
        try FileManager.default.createDirectory(at:base,withIntermediateDirectories:true)
        let db = try ModelContainer(for:schema,configurations:ModelConfiguration(schema:schema,url:url(id)))
        guard Backup.restore(file,into:db.mainContext) > 0,
              try Backup.snapshot(db.mainContext).total > 0 else { throw VaultError.invalid }
        try activate(db,id)
    }
}

struct LedgerRecovery: View {
    @ObservedObject var book: SharedStore
    @State private var importing = false
    @State private var message = ""
    @State private var selected: Backup.File?
    var body: some View {
        NavigationStack {
            List {
                Section("晴账已暂停写入") {
                    Text("这次没能安全打开账本。原文件已保留，可以重试，或选择一份备份恢复到新文件。")
                    Button("重新打开") { book.open(); message = "如仍无法打开，请先检查可用空间。" }
                    Button("从晴账备份文件找回") { importing = true }
                    if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
                }
                Section("设备上的备份") {
                    ForEach(StoreGuard.backups()) { item in
                        Button("\(item.label) · \(Day.label(item.date)) · \(item.total) 条") { read(item.url) }
                    }
                }
            }.navigationTitle("找回账本")
                .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
                    guard let url = try? result.get() else { return }
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    read(url)
                }
                .alert("恢复所选的 \(selected?.total ?? 0) 条记录？",isPresented:Binding(get:{ selected != nil },set:{ if !$0 { selected = nil } }),presenting:selected) { file in
                    Button("恢复到新文件") {
                        do { try book.recover(file) }
                        catch { message = "恢复失败。请检查手机空间，或换一份备份。" }
                    }
                    Button("取消",role:.cancel) {}
                } message: { _ in Text("不会覆盖出错的文件。") }
        }
    }
    func read(_ url: URL) {
        guard let data = try? Data(contentsOf:url), let file = Backup.decode(data), file.total > 0 else {
            message = "请选择有记录的晴账备份。"; return
        }
        selected = file
    }
}

/// A separate privacy window also covers presented sheets and the app switcher.
@MainActor final class PrivacyScreen: ObservableObject {
    private var window: UIWindow?
    private var verifying = false
    private var requested = false
    func protect() {
        requested = false
        guard UserDefaults.standard.bool(forKey:"faceLock"), window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let shield = UIWindow(windowScene:scene)
        shield.windowLevel = .alert + 1
        let controller = UIHostingController(rootView:LockView { [weak self] in self?.ask() }.preferredColorScheme(.light))
        shield.rootViewController = controller
        shield.isHidden = false
        window = shield
    }
    func resume() {
        if !requested, window != nil { ask() }
    }
    func ask() {
        guard !verifying else { return }
        requested = true
        verifying = true
        Task {
            let auth = LAContext()
            let ok = try? await auth.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"解锁织光，查看账本和个人资料")
            verifying = false
            if ok == true && UIApplication.shared.applicationState != .background {
                window?.isHidden = true
                window = nil
            }
        }
    }
}

struct BookHost: View {
    @StateObject private var book = SharedStore.shared
    @StateObject private var watcher = ScreenshotWatcher()
    @StateObject private var privacy = PrivacyScreen()
    @Environment(\.scenePhase) private var phase
    let studio: Bool
    var body: some View {
        Group {
            if let db = book.container {
                Group {
                    if studio { Studio() }
                    else if Launch.args.contains("-book") { RootView() }
                    else { Home() }
                }.environmentObject(watcher).modelContainer(db)
            } else { LedgerRecovery(book:book) }
        }
        .onAppear {
            privacy.protect()
            if phase == .active { privacy.resume() }
            if !Launch.demo { watcher.scan() }
        }
        .onChange(of:phase) { _, next in
            if next == .background {
                privacy.protect()
                if let db = book.container { Backup.autoBackupIfNeeded(db.mainContext) }
            }
            if next == .active { privacy.resume(); if !Launch.demo { watcher.scan() } }
        }
    }
}
