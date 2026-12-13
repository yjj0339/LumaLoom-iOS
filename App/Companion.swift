import SwiftUI
import FoundationModels
import AVFoundation

struct Tip: Identifiable {
    var id = UUID()
    var text: String
    var tool: Place? = nil
    var task = ""
    var engine = "本地建议"
    var mine = false
}
enum Navigator {
    static func reply(_ question: String,_ shelf: Shelf,_ date: Date) -> Tip {
        let state = shelf.harbor
        func matches(_ keys: [String],in text: String) -> Bool { keys.contains { text.contains($0) } }
        func topic(_ text: String) -> Place? {
            if matches(["练习","课程","学习摄影","七日","七天","挑战"],in:text) { return .course }
            if matches(["报价","赚钱","成本","接单","创业","客户","定价"],in:text) { return .price }
            if matches(["月","星空","太空","宇宙","天文"],in:text) { return .sky }
            if matches(["拍","摄影","电影","影视","色彩","照片","取色","设计","视频"],in:text) { return .photo }
            return nil
        }
        if matches(["累","烦","难受","难过","焦虑","紧张","没劲","放松","休息"],in:question) {
            return Tip(text:"先给自己留两分钟。把手机放低一点，看一眼远处，找出视野里最舒服的颜色。等你想说时，可以从今天最累的那一刻说起。",task:"去窗边休息两分钟")
        }
        let next = shelf.agenda.list(date,carry:true).first { !$0.done(date) }
        if let next, matches(["今天","计划","先做","安排"],in:question) {
            return Tip(text:"先从「\(next.title)」开始吧。给它 \(next.minutes) 分钟，如果觉得难，就先做最小的一步。你可以在「今天」点播放键。")
        }
        let focus = topic(question) ?? (state.personal ? topic(state.memory) ?? state.favorite : nil)
        switch focus {
        case .course:
            return Tip(text:"选一个你愿意连续观察七天的主题吧。每天只拍一个镜头，最后把它们排成一个故事。",tool:.course)
        case .price:
            return Tip(text:"先选出你最满意的三张照片，做一组给客户看的样片。再把沟通、拍摄和修图时间都算进去，看看这次接单值不值得。",tool:.price,task:"选三张样片，整理一份拍摄报价")
        case .sky:
            return Tip(text:"今晚可以试试用一扇窗框住天空。去观星台看看月亮亮不亮，再选一晚，把这次拍摄放进计划。",tool:.sky,task:"找一处可以拍天空的窗景")
        case .photo:
            let prompts = [
                ("让玻璃里的倒影当主角。先对焦窗外，再拍一次窗内，挑更像电影画面的那张。","拍一组窗内外的倒影"),
                ("拍同一个人的三个细节，手、影子和背影。挑一张最能让人猜到故事的，做成作品卡。","用三个细节讲一个人的故事"),
                ("找一处暖光和冷色相遇的地方。拍下交界线，再选一抹颜色带回岛上。","拍一张有冷暖对比的照片")
            ]
            let prompt = prompts[Day.key(date)%prompts.count]
            return Tip(text:prompt.0,tool:.photo,task:prompt.1)
        default:
            return Tip(text:"试试用一张照片回答「今天有什么值得留下？」拍完挑出最喜欢的颜色，给岛上的小屋换个屋顶。",tool:.photo,task:"拍下今天想留住的一刻")
        }
    }
}

struct Companion: View {
    @EnvironmentObject var vault: Vault
    @EnvironmentObject var flow: Flow
    @ObservedObject private var models = AIStore.shared
    @ObservedObject private var device = LocalLLM.shared
    @State private var showModels = false
    @State private var turns = [Tip]()
    @State private var text = ""
    @State private var waiting = false
    @State private var settings = false
    @State private var note = ""
    @State private var enabled = false
    @State private var speaker = AVSpeechSynthesizer()
    @State private var reading: UUID?
    @State private var request: Task<Void,Never>?
    @FocusState private var focused: Bool
    private var state: Harbor { vault.shelf.harbor }
    private var welcome: String {
        if let favorite = state.favorite {
            return "今天也见面了。你最近常去\(favorite.title)，想接着探索，还是换个心情？"
        }
        if state.personal && !state.memory.isEmpty { return "我记得你留下的偏好。今天想听点新灵感，还是先理一理手上的事？" }
        return "我是小曜。今天想去拍一张好看的照片，试试接单，还是只想歇一会儿？"
    }
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing:15) {
                    VStack(spacing:8) {
                        ZStack {
                            Circle().fill(LinearGradient(colors:[Color(swatch:0xffe1cf),.white,Color(swatch:0xbddcff)],startPoint:.topLeading,endPoint:.bottomTrailing))
                                .frame(width:92,height:92).shadow(color:.blue.opacity(0.17),radius:14,y:8)
                            Capsule().fill(Color(swatch:0x203d64)).frame(width:65,height:42)
                            HStack(spacing:15) {
                                ForEach(0..<2,id:\.self) { _ in Capsule().fill(.cyan).frame(width:7,height:14) }
                            }
                            Image(systemName:"sparkle").foregroundStyle(.orange).font(.title2).offset(x:43,y:-31)
                        }.padding(.top,10)
                        Button { showModels = true } label: {
                            HStack(spacing:4) {
                                Text(AI.available ? AI.chatStatusText : "本地建议 · 选择模型")
                                Image(systemName:"chevron.down").font(.caption2)
                            }
                        }
                            .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    }
                    Text(welcome).lineSpacing(4).frame(maxWidth:.infinity,alignment:.leading).paper()
                    if turns.isEmpty {
                        ForEach(["今天先做什么？","我想练习拍电影感照片","想用摄影接单，怎么报价？","今天有点累，想放松一下"],id:\.self) { q in
                            Button { ask(q) } label: {
                                HStack {
                                    Text(q).multilineTextAlignment(.leading)
                                    Spacer()
                                    Image(systemName:"arrow.up.right").font(.subheadline)
                                }.padding(.horizontal,16).frame(minHeight:47).lens(Capsule())
                            }.buttonStyle(.plain)
                        }
                        Text("聊天关闭后消失。点右上角可设置你想让我记住的内容。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(turns) { tip in bubble(tip) }
                    if waiting { ProgressView("小曜在想…") }
                    Color.clear.frame(height:2).id("end")
                }.padding(.horizontal,18)
            }.scrollDismissesKeyboard(.interactively)
                .onChange(of:turns.count) {
                    withAnimation { proxy.scrollTo("end",anchor:.bottom) }
                }
        }
        .safeAreaInset(edge:.bottom) {
            VStack(spacing:5) {
                if AI.chain(.chat).contains(where:{ $0.isCloud }) {
                    Text("当前允许云端处理本次对话，不发送偏好笔记。").font(.caption2).foregroundStyle(.secondary)
                }
                HStack(spacing:8) {
                TextField("说说你的想法",text:$text,axis:.vertical).lineLimit(1...4).focused($focused)
                    .onChange(of:text) { text = String(text.prefix(500)) }
                    .padding(.horizontal,18).padding(.vertical,14).lens(RoundedRectangle(cornerRadius:25))
                Button { ask(text) } label: { Image(systemName:"arrow.up").font(.headline) }
                    .primaryGlass().buttonBorderShape(.circle).disabled(waiting || text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("发送")
            }.padding(.horizontal,16).padding(.vertical,10)
            }
        }
        .toolbar {
            ToolbarItem(placement:.primaryAction) {
                Button { remember("") } label: { Image(systemName:"person.crop.circle.badge.checkmark") }.accessibilityLabel("小曜的记忆")
            }
        }
        .sheet(isPresented:$showModels) { AICenterView() }
        .sheet(isPresented:$settings) { preferences }
        .task {
            #if DEBUG
            if UserDefaults.standard.string(forKey:"preview") == "memory" {
                try? await Task.sleep(for:.milliseconds(800))
                remember("")
            }
            #endif
        }
        .onDisappear { request?.cancel(); waiting = false; speaker.stopSpeaking(at:.immediate); reading = nil }
    }
    @ViewBuilder func bubble(_ tip: Tip) -> some View {
        if tip.mine {
            VStack(alignment:.trailing,spacing:8) {
                Text(tip.text).padding(14).background(.indigo.opacity(0.13),in:RoundedRectangle(cornerRadius:20))
                Button("记住这句话") { remember(tip.text) }.font(.caption).disabled(waiting)
            }.padding(.leading,26).frame(maxWidth:.infinity,alignment:.trailing)
        } else {
            VStack(alignment:.leading,spacing:12) {
                HStack {
                    Text(tip.engine).font(.caption.bold()).foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        let stop = reading == tip.id && speaker.isSpeaking
                        speaker.stopSpeaking(at:.immediate)
                        if !stop {
                            let speech = AVSpeechUtterance(string:tip.text)
                            speech.voice = AVSpeechSynthesisVoice(language:"zh-CN")
                            reading = tip.id
                            speaker.speak(speech)
                        }
                    } label: { Image(systemName:"speaker.wave.2") }.accessibilityLabel("朗读或停止")
                }
                Text(tip.text).textSelection(.enabled).lineSpacing(4)
                if let place = tip.tool {
                    NavigationLink(value:place) { Label("打开\(place.title)",systemImage:place.symbol) }
                }
                if !tip.task.isEmpty {
                    Text("建议行动  \(tip.task)").font(.subheadline).foregroundStyle(.secondary)
                    SendToPlan(title:tip.task,minutes:tip.task.contains("两分钟") ? 2 : 15)
                }
            }.paper()
        }
    }
    func remember(_ sentence: String) {
        focused = false; enabled = state.personal || !sentence.isEmpty
        note = [state.memory,sentence].filter { !$0.isEmpty }.joined(separator:"\n")
        settings = true
    }
    var preferences: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("根据偏好推荐",isOn:$enabled)
                    TextField("比如，喜欢拍光影，希望周末试着接单",text:$note,axis:.vertical)
                        .lineLimit(3...8)
                    Text("\(note.count) / 500 字").font(.caption).foregroundStyle(note.count > 500 ? Color.red : .secondary)
                } footer: {
                    Text("开启后，小曜可参考上面的文字，并统计相馆、七日摄影、报价和观星台的打开次数。关闭后暂停统计和使用，保留原有内容。")
                }
                Section("已记录的偏好") {
                    ForEach([Place.photo,.course,.price,.sky]) { item in
                        LabeledContent(item.title,value:"\(state.visits[item.rawValue,default:0]) 次")
                    }
                    Button("清空当前偏好并关闭",role:.destructive) {
                        vault.decorate { $0.memory = ""; $0.personal = false; $0.visits = [:] }
                        settings = false
                    }
                }
                Section {
                    Text("偏好随本机资料备份，旧备份可能仍有记录。聊天本身不会自动存档。")
                }
            }.navigationTitle("小曜的记忆").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("取消") { settings = false } }
                    ToolbarItem(placement:.confirmationAction) {
                        Button("保存") {
                            vault.decorate { $0.memory = note; $0.personal = enabled }
                            settings = false
                        }.disabled(note.count > 500)
                    }
                }
        }
    }
    func ask(_ raw: String) {
        let q = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !q.isEmpty && !waiting else { return }
        text = ""; focused = false
        let previous = turns.suffix(4).map { ($0.mine ? "我说" : "小曜说")+String($0.text.prefix(200)) }.joined(separator:"\n")
        turns.append(Tip(text:q,mine:true))
        waiting = true
        let prefs = state.personal ? "用户主动保存的偏好：\(state.memory)。常用工具：\(state.favorite?.title ?? "暂无")。" : ""
        let tip = Navigator.reply(q,vault.shelf,flow.today)
        request = Task { @MainActor in
            var result = tip
            let remote = AI.chain(.chat).contains { $0.isCloud }
            let context = remote ? "" : prefs
            let system = "你叫小曜，是一个温和的中文伙伴。不要声称已经操作手机或执行任务。"+models.replyLength.rule+models.replyRule
            if let (answer,name) = await AI.complete(.chat,system:system,prompt:"\(context)\n\(previous)\n我说：\(q)",maxTokens:models.replyLength.maxTokens,temperature:0.55) {
                let cleaned = models.plainReply ? AI.tidy(answer) : answer
                if !cleaned.isEmpty { result = Tip(text:cleaned,tool:tip.tool,task:tip.task,engine:name) }
            }
            guard !Task.isCancelled else { return }
            turns.append(result)
            waiting = false
        }
    }
}
