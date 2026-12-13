import SwiftUI
import UniformTypeIdentifiers

struct SaveView: View {
    @EnvironmentObject var vault: Vault
    @Environment(\.dismiss) var dismiss
    let art: Art
    var done: () -> Void
    @State private var title = ""
    var body: some View {
        NavigationStack {
            VStack(spacing:20) {
                Still(art:art).aspectRatio(1,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:20))
                TextField("给作品起个名字",text:$title).textFieldStyle(.roundedBorder)
                Button {
                    let trimmed = title.trimmingCharacters(in:.whitespacesAndNewlines)
                    var next = vault.shelf
                    next.draft = art
                    next.items.insert(Work(art:art,title:trimmed.isEmpty ? art.name : String(trimmed.prefix(40))),at:0)
                    if vault.commit(next) { done() }
                } label: { Text("存入作品集").frame(maxWidth:.infinity) }.primaryGlass()
            }.padding(22).navigationTitle("收藏作品").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("取消") { dismiss() } }
                .onAppear { title = art.name + " · " + Art.colors[art.palette] }
        }
    }
}
struct Library: View {
    @EnvironmentObject var vault: Vault
    @Environment(\.dismiss) var dismiss
    var open: (Art) -> Void
    @State private var selection: Work?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    if !vault.shelf.items.isEmpty {
                        Text("我的收藏").font(.title2.bold())
                        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:16) {
                            ForEach(vault.shelf.items) { item in
                                tile(item.art,item.title).contextMenu {
                                    Button("删除",systemImage:"trash",role:.destructive) { selection = item }
                                }
                            }
                        }
                    }
                    Text("光谱精选").font(.title2.bold())
                    LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:18) {
                        ForEach(0..<6,id:\.self) { i in tile(.preset(i),Art.forms[i]) }
                    }
                    Text("点按打开，长按收藏可删除。").font(.footnote).foregroundStyle(.secondary)
                }.padding()
            }
            .navigationTitle("作品集").toolbar { Button("完成") { dismiss() } }
            .alert("要删除这件作品吗？",isPresented:Binding(get:{selection != nil},set:{ if !$0 { selection = nil } }),presenting:selection) { item in
                Button("删除",role:.destructive) {
                    var shelf = vault.shelf
                    shelf.items.removeAll { $0.id == item.id }
                    vault.commit(shelf)
                }
                Button("取消",role:.cancel) {}
            }
        }
    }
    func tile(_ art: Art,_ title: String) -> some View {
        Button { open(art) } label: {
            VStack(alignment:.leading,spacing:8) {
                Still(art:art,width:480).aspectRatio(1,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:24))
                HStack {
                    Text(title).font(.headline).lineLimit(1)
                    Spacer()
                    Text(Art.colors[art.palette]).font(.caption).foregroundStyle(.secondary)
                }.padding(.horizontal,5)
            }
        }.buttonStyle(.plain)
    }
}
struct Magic: View {
    var apply: (Art) -> Void
    @Environment(\.dismiss) var dismiss
    @State private var text = ""
    @State private var busy = false
    @State private var failed = false
    var body: some View {
        NavigationStack {
            VStack(alignment:.leading,spacing:18) {
                Text("想看怎样的光？").font(.title.bold())
                Text(Inspiration.available && !failed ? "优先使用 " + AI.chatStatusText + " 生成配色和造型。" : "关键词模式 · 试试颜色、花朵、蝴蝶或星云。").font(.subheadline).foregroundStyle(.secondary)
                TextField("比如，一朵安静的紫色花",text:$text,axis:.vertical).lineLimit(2...3).padding().lens(RoundedRectangle(cornerRadius:22))
                HStack { ForEach(["冰蓝蝴蝶","金色海浪","紫色星云"],id:\.self) { title in
                    Button(title) { text = title }.buttonStyle(.bordered).font(.subheadline)
                } }
                if failed { Text("模型暂时不可用，可点下方按钮按关键词生成。").font(.footnote) }
                Button {
                    let input = String(text.prefix(160))
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            let result = failed ? Inspiration.rules(input) : try await Inspiration.compose(input)
                            if !Task.isCancelled { apply(result) }
                        } catch { failed = true }
                    }
                } label: { Text(busy ? "正在构思…" : "生成光雕").frame(maxWidth:.infinity) }
                    .primaryGlass().disabled(text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || busy)
            }.padding(22).toolbar { Button("关闭") { dismiss() }.disabled(busy) }
        }.interactiveDismissDisabled(busy)
    }
}
struct Recovery: View {
    @EnvironmentObject var vault: Vault
    @Environment(\.dismiss) var dismiss
    var locked: Bool
    @State private var files: [URL] = []
    @State private var exporting = false
    @State private var importing = false
    @State private var document: FileBackup?
    @State private var candidate: Data?
    @State private var message: String?
    var body: some View {
        NavigationStack {
            List {
                if locked {
                    Section("资料暂时打不开") {
                        Text("已停止写入，原文件会保留。请先解锁手机、检查存储空间，再试一次，或从下方找回。")
                        Button("重新读取") { vault.load() }
                    }
                }
                Section {
                    if !locked {
                        Button("立即备份",systemImage:"clock.badge.checkmark") {
                            perform { try vault.backup(); files = vault.copies; message = "备份已保存到本机。" }
                        }
                        Button("导出到文件",systemImage:"square.and.arrow.up") {
                            perform { document = FileBackup(try Archive.encode(vault.shelf)); exporting = true }
                        }
                    }
                    Button("从文件找回",systemImage:"folder") { importing = true }
                } footer: { Text("升级前自动备份。卸载或换签名之前，请先导出到手机的其他文件夹。") }
                Section("本机备份") {
                    if files.isEmpty { Text("暂无本机备份").foregroundStyle(.secondary) }
                    ForEach(files,id:\.self) { url in
                        Button {
                            perform {
                                let data = try Data(contentsOf:url)
                                _ = try Archive.decode(data)
                                candidate = data
                            }
                        } label: {
                            let parts = url.lastPathComponent.split(separator:"-")
                            let date = Date(timeIntervalSince1970:(Double(parts.first ?? "") ?? 0)/1000)
                            HStack {
                                Text(date.formatted(date:.abbreviated,time:.standard))
                                Spacer()
                                Text(url.path.contains("-upgrade-") ? "升级前" : url.path.contains("-manual-") ? "手动" : url.path.contains("-before-") ? "恢复前" : "自动").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }.navigationTitle("备份与找回")
                .toolbar { if !locked { Button("完成") { dismiss() } } }
                .onAppear { files = vault.copies }
                .fileExporter(isPresented:$exporting,document:document,contentType:.json,defaultFilename:"织光备份") { result in
                    if case .failure = result { message = "导出未完成，请重试。" }
                }
                .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
                    perform {
                        let url = try result.get()
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        let data = try Data(contentsOf:url)
                        _ = try Archive.decode(data)
                        candidate = data
                    }
                }
                .alert("恢复这份备份？",isPresented:Binding(get:{candidate != nil},set:{if !$0 { candidate = nil }}),presenting:candidate) { data in
                    Button("恢复",role:.destructive) { perform { try vault.restore(data); files = vault.copies; message = "已恢复备份中的资料。" } }
                    Button("取消",role:.cancel) {}
                } message: { _ in Text("当前资料会先保留一份，再用备份替换。") }
                .alert("备份与找回",isPresented:Binding(get:{message != nil},set:{if !$0 { message = nil }})) { Button("好") {} } message: { Text(message ?? "") }
        }
    }
    func perform(_ work: () throws -> Void) {
        do { try work() } catch { message = "没有完成。请检查文件是否完整、手机是否有足够空间。" }
    }
}
struct Help: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("首页与晴账") {
                    Text("点「说一句」记账、打卡或加待办。点「晴账」进入完整工作台，点支出和摄入数字可以直达对应页面。首页专注时长合计两处记录。")
                    Text("点右上角的更多菜单，选「模型与接口」。可下载本地模型，也可填写自己的服务密钥。启用第三方服务前请确认费用和隐私设置。")
                    Text("从旧晴账的「我的」导出备份文件，再在这里点「晴账设置与备份」中的「从备份恢复」。计划与光雕使用独立的「织光备份与找回」。")
                }
                Section("星屿") {
                    Text("拖动旋转，双指缩放。点灯塔回到今天，点机器人找小曜。小屋可以取色，红顶店铺可以报价，圆顶天文台看月相。也能从工具页直接打开。")
                    Text("点右上角的滑杆换季节、布置溪边。把照片的颜色带回岛上，可以给屋顶换色。")
                    Text("在工具页点「七日摄影」，选一个主题就能安排七次拍摄。点计划标题看拍摄方法。")
                    Text("小曜的记忆需要你主动开启。相馆图片和聊天不会自动保存。请自己保存想留下的作品卡。")
                }
                Section("安排今天") {
                    Text("在今天页点添加，每行一件事。点圆圈标记完成，点播放键为这件事计时。一次性任务没做完会顺延。重复计划按日独立打勾。")
                    Text("有待办时，点「有空做什么」输入空闲时间。优先安排标星和顺延的事。时间不够时，可以先做一小段。")
                    Text("长任务可以分多次专注。计时结束会记录时间，完成计划需另行勾选。在右上角设置每日目标和到点提醒。")
                }
                Section("回顾和创作") {
                    Text("重复计划可以只打勾。忘了记录时，在计划页选过去的日期补勾。想保留历史，编辑时选择「明天起停止重复」。")
                    Text("在回顾页轻点柱状图或日期，查看每天的记录，补充收获或导出当天的光雕。跨夜专注按结束日期统计。")
                    Text("今天页右上角的调色盘会打开原来的创作台和作品集。")
                }
                Section("雕刻光丝") {
                    Text("单指拖动旋转，双指缩放。轻点两下画面进入或退出全屏。")
                    Text("用骰子尝试新组合，魔法棒可把一句话变成光雕。点暂停可定格画面。")
                }
                Section("保存与导出") {
                    Text("书签会保存可继续编辑的作品。导出可制作壁纸、大图或循环视频，在分享菜单里选择保存。")
                    Text("计划、记录和作品都存在这台设备上。换签名、卸载前，请先到「备份与找回」导出文件。")
                }
                Section("版本") {
                    let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
                    let build = Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? ""
                    Text("织光  \(version) （\(build)）")
                }
            }.navigationTitle("使用说明").toolbar { Button("完成") { dismiss() } }
        }
    }
}
