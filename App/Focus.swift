import SwiftUI
import FoundationModels

@available(iOS 26.0, *)
@Generable
struct Steps {
    @Guide(description:"按顺序列出三到五个可独立完成的中文小任务，每项以动作开头，不含序号，每项少于二十字。")
    var tasks: [String]
}
extension Inspiration {
    static func steps(_ text: String) async throws -> [String] {
        if #available(iOS 26.0,*), AI.chain(.chat).first == .apple {
            let model = LanguageModelSession(instructions:"你是个人日程助手。只拆分用户提出的目标，不添加无关任务。")
            let result = try? await model.respond(to:String(text.prefix(120)),generating:Steps.self)
            let lines = (result?.content.tasks ?? []).map { String($0.replacingOccurrences(of:"\n",with:" ").prefix(120)) }.filter { !$0.isEmpty }
            if lines.count >= 2 { return Array(lines.prefix(5)) }
        }
        if let (raw,_) = await AI.complete(.chat,system:"把目标拆成三到五件可以独立完成的小事，每项少于二十字，用中文，每行一件，不要标题、序号和说明。",prompt:String(text.prefix(120)),maxTokens:340) {
            let lines = raw.split(separator:"\n").map { String($0.prefix(120)).trimmingCharacters(in:.whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if lines.count >= 2 { return Array(lines.prefix(5)) }
        }
        throw VaultError.invalid
    }
}

struct Preferences: View {
    @EnvironmentObject var vault: Vault
    @Environment(\.dismiss) var dismiss
    @State private var goal = 60
    @State private var quick = 25
    @State private var sound = false
    @State private var denied = false
    @State private var busy = false
    var body: some View {
        NavigationStack {
            Form {
                Section("每日专注目标") { MinuteControl(value:$goal,range:1...720,choices:[30,60,90,120,180]) }
                Section("自由专注和新计划的默认时长") { MinuteControl(value:$quick,range:1...180,choices:[5,15,25,45,60]) }
                Section {
                    Toggle("到点提醒",isOn:$sound)
                } footer: {
                    Text("打开后，锁屏时也可以收到本机通知。通知不会显示任务内容。")
                }
                if denied {
                    Text("提醒没有开启。请到手机的「设置」中允许织光发送通知。")
                        .foregroundStyle(.orange)
                }
            }
            .navigationTitle("专注设置")
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) { Button("保存") { save() }.disabled(busy) }
            }
            .onAppear {
                let p = vault.shelf.agenda
                goal = p.goal; quick = p.quick; sound = p.notify
            }
        }
    }
    func save() {
        busy = true
        Task {
            defer { busy = false }
            if sound {
                let granted = await Bell.permission()
                if !granted { sound = false; denied = true; return }
            }
            if vault.update({ $0.goal = goal; $0.quick = quick; $0.notify = sound }) { dismiss() }
        }
    }
}

struct FocusCountdown: View {
    @EnvironmentObject var vault: Vault
    @EnvironmentObject var flow: Flow
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var stop = false
    @State private var denied = false
    @State private var rotation = 0.0
    var body: some View {
        ZStack {
            Dawn()
            if let run = vault.shelf.agenda.active {
                VStack(spacing:18) {
                    HStack {
                        Button { flow.cover = nil } label: { Image(systemName:"chevron.down") }
                            .clearButton().accessibilityLabel("收起计时器")
                        Spacer()
                        Text(run.deadline == nil ? "已暂停" : "专注中").font(.headline)
                        Spacer()
                        Button { reminder() } label: { Image(systemName:vault.shelf.agenda.notify ? "bell.fill" : "bell.slash") }
                            .clearButton().accessibilityLabel("切换到点提醒")
                    }
                    Spacer(minLength:4)
                    Label(run.field.rawValue,systemImage:run.field.symbol).foregroundStyle(run.field.color).font(.subheadline.weight(.medium))
                    Text(run.title).font(.title2.bold()).multilineTextAlignment(.center).lineLimit(2)
                    dial(run)
                    if let end = run.deadline {
                        Text("预计 \(end.formatted(date:.omitted,time:.shortened)) 结束").foregroundStyle(.secondary)
                    } else { Text("暂停期间不计时").foregroundStyle(.secondary) }
                    Spacer(minLength:6)
                    HStack(spacing:14) {
                        Button { stop = true } label: {
                            Text("结束").font(.headline).frame(minWidth:80,minHeight:52).lens(Capsule())
                        }.accessibilityIdentifier("endRound")
                        Button {
                            if run.remaining(Date()) == 0 { flow.settle(vault) }
                            else { vault.update { $0.active?.pauseOrResume(Date()) } }
                        } label: {
                            Label(run.deadline == nil ? "继续专注" : "暂停",systemImage:run.deadline == nil ? "play.fill" : "pause.fill")
                                .font(.headline).frame(maxWidth:.infinity)
                        }.primaryGlass().accessibilityIdentifier(run.deadline == nil ? "resume" : "pause")
                    }
                    Text(run.deadline == nil ? "点继续专注恢复计时" : "收起或锁屏后仍按结束时间计时").font(.footnote).foregroundStyle(.secondary)
                }.padding(24)
            }
        }
        .interactiveDismissDisabled()
        .task {
            while !Task.isCancelled {
                flow.settle(vault)
                try? await Task.sleep(for:.seconds(1))
            }
        }
        .confirmationDialog("要提前结束本轮专注吗？",isPresented:$stop,titleVisibility:.visible) {
            Button("保存实际时长并结束") { flow.settle(vault,early:true) }
            Button("放弃本轮，不记录",role:.destructive) {
                if vault.update({ $0.active = nil }) { flow.cover = nil }
            }
            Button("继续专注",role:.cancel) {}
        }
        .alert("没有通知权限",isPresented:$denied) { Button("知道了") {} } message: { Text("请在手机设置中允许织光发送通知。") }
    }
    private func dial(_ run: Running) -> some View {
        let art = Art.preset([1,3,0,4,2,5][run.field.pigment])
        return ZStack {
            Still(art:art,width:850).clipShape(Circle())
                .rotationEffect(.degrees(rotation))
                .task(id:run.deadline) {
                    rotation = 0
                    guard !reduced, run.deadline != nil else { return }
                    withAnimation(.linear(duration:70).repeatForever(autoreverses:false)) { rotation = 360 }
                }
            Circle().stroke(.white.opacity(0.91),lineWidth:7)
            TimelineView(.periodic(from:.now,by:1)) { tick in
                let left = run.remaining(tick.date)
                ZStack {
                    Circle().trim(from:0,to:CGFloat(left)/CGFloat(run.length))
                        .stroke(AngularGradient(colors:[.indigo,.pink,.orange,.indigo],center:.center),style:StrokeStyle(lineWidth:7,lineCap:.round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing:7) {
                        Text(Day.clock(left)).font(.system(size:46,weight:.semibold,design:.rounded)).monospacedDigit().minimumScaleFactor(0.52).lineLimit(1)
                        Text("共 \(run.length/60) 分钟").font(.footnote).foregroundStyle(.secondary)
                    }.padding(12).frame(maxWidth:190,maxHeight:190).aspectRatio(1,contentMode:.fit).lens(Circle())
                }.aspectRatio(1,contentMode:.fit)
            }
        }.aspectRatio(1,contentMode:.fit).padding(8).frame(maxWidth:400)
    }
    private func reminder() {
        if vault.shelf.agenda.notify { vault.update { $0.notify = false }; return }
        Task {
            if await Bell.permission() { vault.update { $0.notify = true } }
            else { denied = true }
        }
    }
}

struct LogPage: View {
    @State var entry: Session
    @EnvironmentObject var vault: Vault
    @EnvironmentObject var flow: Flow
    @Environment(\.dismiss) var dismiss
    @State private var confirm = false
    @State private var mark = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label(entry.title,systemImage:entry.field.symbol).font(.headline)
                    LabeledContent("专注时长",value:Day.amount(entry.seconds))
                    LabeledContent("结束时间",value:entry.ended.formatted(date:.abbreviated,time:.shortened))
                    Picker("分类",selection:$entry.field) {
                        ForEach(Field.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                    }
                    if let task = vault.shelf.agenda.plans.first(where:{ $0.id == entry.taskID }),
                       !task.done(entry.started), task.occurs(entry.started,carry:true) {
                        Toggle("同时完成这件事",isOn:$mark)
                    }
                }
                Section("这次做到了什么？") {
                    TextField("记下收获或下一步",text:$entry.note,axis:.vertical).lineLimit(3...8)
                    Text("\(entry.note.count) / 500").font(.caption).foregroundStyle(.secondary)
                }
                Button("删除这次记录",role:.destructive) { confirm = true }
            }
            .navigationTitle("专注记录").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) { Button("保存") { save(false) }.disabled(entry.note.count > 500) }
            }
            .confirmationDialog("删除后会重新计算专注时长。",isPresented:$confirm,titleVisibility:.visible) {
                Button("删除",role:.destructive) { save(true) }
            }
        }
    }
    func save(_ delete: Bool) {
        let ok = vault.update { p in
            guard let i = p.sessions.firstIndex(where:{ $0.id == entry.id }) else { return }
            if delete { p.sessions.remove(at:i); return }
            p.sessions[i] = entry
            if mark, let j = p.plans.firstIndex(where:{ $0.id == entry.taskID }), !p.plans[j].done(entry.started) {
                p.plans[j].toggle(entry.started)
            }
        }
        if ok { flow.receipt = nil; dismiss() }
    }
}
