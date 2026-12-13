import SwiftUI
import SwiftData

enum LedgerTool: String, Identifiable {
    case account, models, capture, advisor, newBill, todo, habit, countdown, clock, findLedger
    var id: String { rawValue }
}
struct LedgerSheet: View {
    let tool: LedgerTool
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        switch tool {
        case .capture: CaptureView()
        case .advisor: AIChatView()
        case .models: AICenterView()
        case .newBill: AddEntryView(editing:nil)
        case .findLedger: RecoverView()
        default:
            NavigationStack {
                Group {
                    switch tool {
                    case .todo: TodoView()
                    case .habit: HabitView()
                    case .countdown: CountdownView()
                    case .clock: FocusView()
                    default: MineView().navigationTitle("晴账设置").navigationBarTitleDisplayMode(.inline)
                    }
                }
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) {
                        Button { dismiss() } label: { Image(systemName:"xmark") }.accessibilityLabel("关闭")
                    }
                }
            }
        }
    }
}

struct IslandPortal: View {
    @EnvironmentObject var flow: Flow
    var body: some View {
        IslandHome()
            .sheet(item:$flow.sheet,onDismiss:{ if flow.tab != 3 { flow.cover = nil } }) { route in
                switch route {
                case .place(let p): HarborPage(place:p)
                case .landscape: Landscape()
                default: Help()
                }
            }
    }
}

private struct SilkLight: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var scene
    let paused: Bool
    @State private var pull: CGFloat = 0
    var body: some View {
        TimelineView(.animation(minimumInterval:1.0/18,paused:paused || reduce || scene != .active || ProcessInfo.processInfo.isLowPowerModeEnabled)) { tick in
            let t = reduce ? 0 : tick.date.timeIntervalSinceReferenceDate
            Canvas { ctx,size in
                let w = size.width, h = size.height
                let drift = CGFloat(sin(t*0.48))*0.055 + pull
                let gradient = Gradient(colors:[Color(swatch:0x97cfef),Color(swatch:0x68b8fe),Color(swatch:0x9e9cf3),Color(swatch:0xe9b7da),Color(swatch:0xffc692)])
                for i in 0..<112 {
                    let f = CGFloat(i)/111
                    let p = 0.5-f
                    var line = Path()
                    let mid: CGFloat = 0.53 + p*0.05 + drift
                    let slope: CGFloat = 0.19 + p*0.34
                    line.move(to:CGPoint(x:-2,y:h*(0.54+p*0.33)))
                    line.addCurve(to:CGPoint(x:w*0.5,y:h*mid),
                        control1:CGPoint(x:w*0.16,y:h*(0.10-drift-p*0.86)),
                        control2:CGPoint(x:w*0.35,y:h*(mid+slope)))
                    line.addCurve(to:CGPoint(x:w+2,y:h*(0.48+p*0.36)),
                        control1:CGPoint(x:w*0.65,y:h*(mid-slope)),
                        control2:CGPoint(x:w*0.79,y:h*(0.12-p*0.57-drift)))
                    ctx.opacity = 0.10+Double(f)*0.27
                    ctx.stroke(line,with:.linearGradient(gradient,startPoint:.zero,endPoint:CGPoint(x:w,y:0)),lineWidth:i%4 == 0 ? 1.25 : 0.58)
                }
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance:8).onChanged { event in
            if !reduce { pull = 0.24*tanh(event.translation.width/110) }
        }.onEnded { _ in withAnimation(.spring(response:0.55,dampingFraction:0.82)) { pull = 0 } })
        .accessibilityHidden(true)
    }
}

struct Daybreak: View {
    @EnvironmentObject private var flow: Flow
    @EnvironmentObject private var vault: Vault
    @EnvironmentObject private var watcher: ScreenshotWatcher
    @Environment(\.scenePhase) private var phase
    @State private var hour = Calendar.current.component(.hour,from:Date())
    @AppStorage("hideDayValues") private var concealed = false
    private var greeting: String {
        switch hour {
        case 5..<11: return "早上好"
        case 11..<14: return "中午好"
        case 14..<18: return "下午好"
        default: return "晚上好"
        }
    }
    var body: some View {
        ZStack {
            LinearGradient(colors:[Color(swatch:0xfafcff),Color(swatch:0xf1f7ff),Color(swatch:0xf9fafc)],startPoint:.top,endPoint:.bottom)
                .ignoresSafeArea()
            RadialGradient(colors:[Color(swatch:0xc6e7ff).opacity(0.65),.clear],center:.topLeading,startRadius:0,endRadius:330).ignoresSafeArea()
            RadialGradient(colors:[Color(swatch:0xffe6d4).opacity(0.55),.clear],center:UnitPoint(x:1,y:0.31),startRadius:0,endRadius:200).ignoresSafeArea()
            ScrollView {
                VStack(spacing:0) {
                    header.padding(.horizontal,23).padding(.top,16)
                    ZStack(alignment:.bottom) {
                        SilkLight(paused:flow.tab != 3 || flow.cover != nil || flow.sheet != nil)
                            .frame(height:172)
                        command.padding(.horizontal,21)
                    }
                    if !watcher.found.isEmpty {
                        Button { flow.cover = .book } label: {
                            Label("有 \(watcher.found.count) 条截图记录待确认",systemImage:"doc.viewfinder")
                        }.padding(.top,18)
                    }
                    DailySummary(day:flow.today,hidden:$concealed)
                        .id(flow.today).padding(.horizontal,21).padding(.top,32)
                    if let receipt = flow.receipt {
                        Button { flow.sheet = .log(receipt); flow.receipt = nil } label: {
                            Label("记下刚才的专注收获",systemImage:"checkmark.circle").font(.subheadline)
                        }.padding(.top,16)
                    }
                }.padding(.bottom,26)
            }.scrollIndicators(.hidden)
        }.tint(Color(swatch:0x266bdf))
            .task(id:phase) {
                guard phase == .active else { return }
                while !Task.isCancelled {
                    hour = Calendar.current.component(.hour,from:Date())
                    try? await Task.sleep(for:.seconds(60))
                }
            }
    }

    private var header: some View {
        HStack(alignment:.center,spacing:12) {
            VStack(alignment:.leading,spacing:6) {
                Text(greeting).font(.system(.largeTitle,design:.default,weight:.bold)).foregroundStyle(Color(swatch:0x172c46))
                Text("\(Day.label(flow.today))  星期\(Day.weekday(flow.today))").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            }
            Spacer()
            GlassGroup {
                HStack(spacing:10) {
                    Button { flow.cover = .island } label: { Image(systemName:"mountain.2").frame(width:23,height:23) }
                        .clearButton().accessibilityLabel("我的星屿").accessibilityIdentifier("island-button")
                    Menu {
                        Button("模型与接口",systemImage:"sparkles") { flow.sheet = .ledger(.models) }
                        Button("问晴账",systemImage:"bubble.left.and.text.bubble.right") { flow.sheet = .ledger(.advisor) }
                        Button("晴账设置与备份",systemImage:"creditcard") { flow.sheet = .ledger(.account) }
                        Button("织光备份与找回",systemImage:"externaldrive") { flow.sheet = .backup }
                        Button("使用说明",systemImage:"questionmark.circle") { flow.sheet = .help }
                    } label: { Image(systemName:"ellipsis").frame(width:23,height:23) }
                    .clearButton().accessibilityLabel("更多").accessibilityIdentifier("day-more")
                }
            }.tint(Color(swatch:0x243952))
        }
    }
    @ViewBuilder private var record: some View {
        let button = Button { flow.sheet = .ledger(.capture) } label: {
            Label("说一句",systemImage:"waveform").font(.subheadline.weight(.semibold)).padding(.horizontal,3)
        }.buttonBorderShape(.capsule).controlSize(.large).accessibilityIdentifier("day-capture")
        if #available(iOS 26,*) { button.buttonStyle(.glassProminent) }
        else { button.buttonStyle(.borderedProminent) }
    }

    private var command: some View {
        HStack(spacing:8) {
            Button { flow.sheet = .place(.chat) } label: {
                HStack(spacing:11) {
                    Image(systemName:"sparkles").font(.title2).foregroundStyle(.indigo.gradient)
                    Text("和小曜聊聊").font(.body.weight(.medium)).foregroundStyle(Color(swatch:0x293d55))
                    Spacer(minLength:0)
                }.padding(.leading,18).frame(minHeight:55).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("meet")
            record
        }.padding(7).lens(Capsule())
    }
}

private struct DailySummary: View {
    let day: Date
    @Binding var hidden: Bool
    @Query private var entries: [Entry]
    @Query private var food: [FoodLog]
    @Query private var sessions: [FocusSession]
    @Query private var tasks: [TodoItem]
    @EnvironmentObject private var vault: Vault
    @EnvironmentObject private var flow: Flow
    init(day: Date,hidden: Binding<Bool>) {
        self.day = day
        self._hidden = hidden
        let end = Day.add(1,day)
        _entries = Query(filter:#Predicate<Entry> { $0.date >= day && $0.date < end })
        _food = Query(filter:#Predicate<FoodLog> { $0.date >= day && $0.date < end })
        _sessions = Query(filter:#Predicate<FocusSession> { $0.start >= day && $0.start < end })
        _tasks = Query(filter:#Predicate<TodoItem> { $0.done == false },sort:\TodoItem.createdAt)
    }
    var expense: Int { entries.filter { !$0.isIncome }.reduce(0) { $0+$1.cents } }
    var minutes: Int { vault.shelf.agenda.seconds(day)/60 + sessions.reduce(0) { $0+$1.minutes } }
    var next: Plan? { vault.shelf.agenda.list(day,carry:true).first { !$0.done(day) } }
    var firstTodo: TodoItem? { tasks.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }.first }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("今日概览").font(.title3.bold())
                Button { hidden.toggle() } label: {
                    Image(systemName:hidden ? "eye.slash" : "eye").foregroundStyle(.secondary).font(.subheadline).frame(width:32,height:32)
                }.accessibilityLabel(hidden ? "显示数字" : "隐藏数字")
                Spacer()
                Button { flow.cover = .book } label: {
                    HStack(spacing:4) { Text("晴账"); Image(systemName:"chevron.right").font(.caption.bold()) }
                        .font(.subheadline.weight(.medium)).frame(minHeight:36)
                }.accessibilityIdentifier("day-book")
            }
            HStack(spacing:6) {
                metric("支出","yensign.circle.fill",0x4a82f5,"¥"+Money.str(expense)) { flow.cover = .expenses }
                Divider().frame(height:36)
                metric("摄入","leaf.fill",0x20a785,"\(CalorieStats.intake(food)) 千卡") { flow.cover = .nutrition }
                Divider().frame(height:36)
                metric("专注","timer",0xf29744,"\(minutes) 分钟") { flow.tab = 0 }
            }.padding(.vertical,22).padding(.horizontal,7)
                .background(.white.opacity(0.85),in:RoundedRectangle(cornerRadius:27,style:.continuous))
            HStack {
                Text("接下来").font(.title3.bold())
                Spacer()
                Button { flow.sheet = .edit(Plan(date:day,minutes:vault.shelf.agenda.quick)) } label: {
                    Image(systemName:"plus").font(.headline).frame(width:24,height:24)
                }.clearButton().controlSize(.regular).accessibilityLabel("添加计划")
            }.padding(.top,9)
            VStack(spacing:0) {
                agendaRow
                Divider().padding(.leading,48)
                Button { flow.sheet = .ledger(.todo) } label: {
                    line("checklist",.teal,firstTodo?.title ?? "晴账待办",tasks.isEmpty ? "添加待办" : "\(tasks.count) 件待办")
                }.buttonStyle(.plain)
            }.padding(.horizontal,16).background(.white.opacity(0.85),in:RoundedRectangle(cornerRadius:27,style:.continuous))
        }.foregroundStyle(Color(swatch:0x162b43))
    }
    private func metric(_ label: String,_ icon: String,_ color: Int,_ value: String,action: @escaping () -> Void) -> some View {
        Button(action:action) {
            VStack(spacing:10) {
                HStack(spacing:5) {
                    Image(systemName:icon).foregroundStyle(Color(swatch:color))
                    Text(label).foregroundStyle(.secondary)
                }.font(.subheadline.weight(.medium))
                Text(hidden ? "•••" : value).font(.system(.title3,design:.rounded,weight:.semibold))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.52).contentTransition(.numericText())
            }.frame(maxWidth:.infinity).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var agendaRow: some View {
        let run = vault.shelf.agenda.active
        return Button { flow.begin(next,vault) } label: {
            line(run == nil ? "play.fill" : "timer",.blue,run?.title ?? next?.title ?? "开始专注",
                 run != nil ? "返回计时" : "\(next?.minutes ?? vault.shelf.agenda.quick) 分钟")
        }.buttonStyle(.plain)
    }
    private func line(_ icon: String,_ color: Color,_ title: String,_ detail: String) -> some View {
        HStack(spacing:12) {
            Image(systemName:icon).font(.subheadline.bold()).foregroundStyle(color)
                .frame(width:36,height:36).background(color.opacity(0.11),in:Circle())
            Text(title).font(.body.weight(.medium)).lineLimit(1)
            Spacer(minLength:2)
            Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize()
            Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
        }.frame(minHeight:70).contentShape(Rectangle())
    }
}
