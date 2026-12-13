import SwiftUI

extension Field {
    var color: Color { [Color.indigo,.blue,.pink,.teal,.orange,.purple][pigment] }
}
extension View {
    func paper(_ padding: CGFloat = 18) -> some View {
        self.padding(padding).background(.white.opacity(0.78), in:RoundedRectangle(cornerRadius:26,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:26).stroke(.white.opacity(0.9)))
    }
}
struct Dawn: View {
    var body: some View {
        ZStack {
            Color(red:0.966,green:0.97,blue:1)
            RadialGradient(colors:[Color.cyan.opacity(0.14),.clear],center:.topTrailing,startRadius:0,endRadius:345)
            RadialGradient(colors:[Color.pink.opacity(0.11),.clear],center:UnitPoint(x:0,y:0.32),startRadius:0,endRadius:300)
            RadialGradient(colors:[Color.indigo.opacity(0.11),.clear],center:.bottomTrailing,startRadius:0,endRadius:350)
        }.ignoresSafeArea()
    }
}

enum Overlay: Identifiable {
    case place(Place), landscape, ledger(LedgerTool)
    case edit(Plan), settings, backup, help, log(Session), printArt(Art), schedule
    var id: String {
        switch self {
        case .ledger(let tool): return tool.rawValue
        case .place(let p): return p.rawValue
        case .landscape: return "landscape"
        case .edit(let plan): return plan.id.uuidString
        case .settings: return "settings"
        case .backup: return "backup"
        case .help: return "help"
        case .log(let session): return session.id.uuidString
        case .printArt: return "print"
        case .schedule: return "schedule"
        }
    }
}
enum Screen: String, Identifiable {
    case timer, studio, fit, book, expenses, nutrition, reporting, island
    var id: String { rawValue }
}
@MainActor final class Flow: ObservableObject {
    @Published var tab = 3
    init() {
        #if DEBUG
        let name = UserDefaults.standard.string(forKey:"preview")
        if let name, !["island","landscape","dawn","welcome"].contains(name) { tab = 0 }
        if name == "tools" || Place(rawValue:name ?? "") != nil { tab = 4 }
        if name == "plans" { tab = 1 }
        if name == "review" || name == "log" { tab = 2 }
        #endif
    }
    @Published var sheet: Overlay?
    @Published var cover: Screen?
    var islandVisible: Bool {
        guard tab == 3 && cover == .island else { return false }
        if case .landscape? = sheet { return true }
        return sheet == nil
    }
    @Published var today = Day.start(Date())
    @Published var selected = Day.start(Date())
    @Published var receipt: Session?
    func begin(_ plan: Plan?, _ vault: Vault) {
        if vault.shelf.agenda.active == nil {
            guard vault.update({ $0.start(plan,now:Date()) }) else { return }
        }
        cover = .timer
    }
    func settle(_ vault: Vault, early: Bool = false) {
        guard let run = vault.shelf.agenda.active, early || run.remaining(Date()) == 0 else { return }
        var entry: Session?
        let saved = vault.update { entry = $0.finish(now:Date(),early:early) }
        guard saved else { return }
        if cover == .timer { cover = nil }
        receipt = entry
    }
}
struct Home: View {
    @StateObject private var flow = Flow()
    @EnvironmentObject var vault: Vault
    @Environment(\.scenePhase) var scene
    @State private var ready = false
    var body: some View {
        TabView(selection:$flow.tab) {
            Daybreak().tabItem { Label("首页",systemImage:"house.fill") }.tag(3)
            Today().tabItem { Label("今天",systemImage:"sun.max.fill") }.tag(0)
            Toolbox().tabItem { Label("工具",systemImage:"square.grid.2x2.fill") }.tag(4)
            Schedule().tabItem { Label("计划",systemImage:"calendar") }.tag(1)
            Review().tabItem { Label("回顾",systemImage:"chart.bar.fill") }.tag(2)
        }
        .sheet(item:Binding<Overlay?>(get:{ flow.cover == .island ? nil : flow.sheet },set:{ flow.sheet = $0 })) { route in
            switch route {
            case .ledger(let tool): LedgerSheet(tool:tool)
            case .place(let place): HarborPage(place:place)
            case .landscape: Landscape()
            case .edit(let item): EditPlan(plan:item)
            case .settings: Preferences()
            case .backup: Recovery(locked:false)
            case .help: Help()
            case .log(let item): LogPage(entry:item)
            case .printArt(let art): ExportView(art:art)
            case .schedule: DateSheet()
            }
        }
        .fullScreenCover(item:$flow.cover) { view in
            switch view {
            case .book: RootView(start:0)
            case .expenses: RootView(start:1)
            case .reporting: RootView(start:2)
            case .nutrition: RootView(start:4)
            case .island: IslandPortal()
            case .timer: FocusCountdown()
            case .studio: Studio()
            case .fit: FitPage()
            }
        }
        .environmentObject(flow).tint(.indigo)
        .onAppear {
            guard !ready else { return }
            ready = true
            #if DEBUG
            if let page = UserDefaults.standard.string(forKey:"preview") {
                Task { @MainActor in
                    try? await Task.sleep(for:.milliseconds(220))
                    preview(page)
                }
            }
            #endif
            Bell.sync(vault.shelf.agenda)
        }
        .onChange(of:vault.recoveryID) { flow.receipt = nil; Bell.sync(vault.shelf.agenda) }
        .task(id:scene) {
            while !Task.isCancelled && scene == .active {
                let day = Day.start(Date())
                if day != flow.today {
                    if flow.selected == flow.today { flow.selected = day }
                    flow.today = day
                }
                flow.settle(vault)
                try? await Task.sleep(for:.seconds(1))
            }
        }
        .sensoryFeedback(.success,trigger:flow.receipt?.id)
    }
    #if DEBUG
    private func preview(_ page: String) {
        guard page != "first" && page != "welcome" else { return }
        if ["aiPicker","aiEditor","aiCloud","aiStyle","aiLocal"].contains(page) { flow.sheet = .ledger(.models); return }
        if let tool = LedgerTool(rawValue:page) { flow.sheet = .ledger(tool); return }
        if page == "postcard" { flow.sheet = .place(.photo); return }
        if page == "memory" { flow.sheet = .place(.chat); return }
        if let place = Place(rawValue:page) { flow.sheet = .place(place); return }
        if page == "landscape" { flow.sheet = .landscape; return }
        let plan = Planner.sample(flow.today)
        vault.update { $0 = plan }
        switch page {
        case "island": flow.cover = .island
        case "fit": flow.cover = .fit
        case "plans","review": break
        case "timer":
            vault.update { $0.start(plan.plans.first,now:Date().addingTimeInterval(-322)) }
            flow.cover = .timer
        case "edit": flow.sheet = .edit(plan.plans[0])
        case "settings": flow.sheet = .settings
        case "log": flow.sheet = .log(plan.sessions[0])
        default: break
        }
    }
    #endif
}

#if DEBUG
extension Planner {
    static func sample(_ today: Date) -> Planner {
        var p = Planner()
        p.goal = 90
        p.plans = [
            Plan(title:"阅读建筑摄影教材",field:.study,date:today,cycle:.daily,priority:true,note:"整理三种构图方法，挑一张照片练习。"),
            Plan(title:"整理展览提案",field:.work,date:today,minutes:45),
            Plan(title:"画一张街角速写",field:.craft,date:today,minutes:15),
            Plan(title:"傍晚散步",field:.fitness,date:today,cycle:.daily,minutes:20)
        ]
        p.plans[2].toggle(today)
        for i in [0,3] { p.plans[i].date = Day.add(-28,today) }
        for i in [1,2,3,5,6] { p.plans[0].toggle(Day.add(-i,today)) }
        for i in [1,3,4,6] { p.plans[3].toggle(Day.add(-i,today)) }
        for n in 0..<28 {
            let d = Day.add(-n,today)
            if n == 5 || n == 12 || n == 20 { continue }
            let count = n == 0 ? 2 : (n*7%5)+1
            for i in 0..<count {
                let plan = p.plans[n == 0 ? (i == 0 ? 0 : 2) : (n+i)%4]
                let end = d.addingTimeInterval(Double(10+i)*3600)
                let secs = n == 0 ? (i == 0 ? 30 : 15)*60 : plan.minutes*60
                p.sessions.append(Session(taskID:plan.id,title:plan.title,field:plan.field,started:end.addingTimeInterval(-Double(secs)),ended:end,seconds:secs))
            }
        }
        return p
    }
}
#endif

struct Today: View {
    @EnvironmentObject var vault: Vault
    @EnvironmentObject var flow: Flow
    var p: Planner { vault.shelf.agenda }
    var body: some View {
        let date = flow.today
        let list = p.list(date,carry:true)
        ZStack {
            Dawn()
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    HStack(spacing:10) {
                        VStack(alignment:.leading,spacing:4) {
                            Text("今天").font(.largeTitle.bold())
                            Text(Day.label(date) + "  星期" + Day.weekday(date)).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { flow.cover = .studio } label: { Image(systemName:"paintpalette") }
                            .clearButton().accessibilityLabel("光影创作台")
                        Menu {
                            Button("专注设置",systemImage:"slider.horizontal.3") { flow.sheet = .settings }
                            Button("备份与找回",systemImage:"clock.arrow.circlepath") { flow.sheet = .backup }
                            Button("使用说明",systemImage:"questionmark.circle") { flow.sheet = .help }
                        } label: { Image(systemName:"ellipsis").frame(width:24,height:24) }.clearButton()
                    }
                    GoalCard()
                    if let receipt = flow.receipt {
                        HStack {
                            Button { flow.sheet = .log(receipt); flow.receipt = nil } label: {
                                Label("已记录 " + Day.amount(receipt.seconds) + "，写下收获",systemImage:"checkmark.seal.fill")
                            }
                            Spacer()
                            Button { flow.receipt = nil } label: { Image(systemName:"xmark") }.accessibilityLabel("关闭")
                        }.font(.subheadline).paper(14)
                    }
                    HStack {
                        Text("今日计划").font(.title2.bold())
                        if !list.isEmpty {
                            Text("\(list.filter { $0.done(date) }.count)/\(list.count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if p.active == nil && list.contains(where:{ !$0.done(date) }) {
                            Button { flow.cover = .fit } label: {
                                Text("有空做什么").font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8).frame(minHeight:40)
                            }.accessibilityIdentifier("suggest").accessibilityHint("按空闲时间推荐能安排的事")
                        }
                        Button { flow.sheet = .edit(Plan(date:date,minutes:p.quick)) } label: {
                            Label("添加",systemImage:"plus").font(.subheadline.bold()).padding(.horizontal,6).frame(height:36)
                        }.buttonStyle(.plain).foregroundStyle(.indigo).padding(.horizontal,8).lens(Capsule())
                    }
                    if list.isEmpty { firstStep }
                    else { PlanList(items:list,day:date) }
                }.padding(.horizontal,19).padding(.vertical,12)
            }
        }
    }
    private var firstStep: some View {
        VStack(alignment:.leading,spacing:14) {
            Text("从一件小事开始").font(.headline)
            Text("选个起点，或点「添加」一次写下多件事。").font(.subheadline).foregroundStyle(.secondary)
            HStack(spacing:10) {
                starter("阅读",.study,20)
                starter("散步",.fitness,15)
                starter("写作",.craft,25)
            }
        }.paper()
    }
    private func starter(_ title: String, _ field: Field, _ minutes: Int) -> some View {
        Button {
            flow.sheet = .edit(Plan(title:title,field:field,date:flow.today,minutes:minutes))
        } label: {
            VStack(spacing:8) {
                Image(systemName:field.symbol).font(.title3).foregroundStyle(field.color)
                Text(title).font(.subheadline.bold())
                Text("\(minutes) 分钟").font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth:.infinity).padding(.vertical,12).background(field.color.opacity(0.08),in:RoundedRectangle(cornerRadius:18))
        }.buttonStyle(.plain).accessibilityIdentifier("start-"+title)
    }
}
struct GoalCard: View {
    @EnvironmentObject var flow: Flow
    @EnvironmentObject var vault: Vault
    var p: Planner { vault.shelf.agenda }
    var body: some View {
        let seconds = p.seconds(flow.today)
        let art = p.artwork(flow.today)
        VStack(spacing:12) {
            HStack(spacing:0) {
                VStack(alignment:.leading,spacing:10) {
                    Text("今日专注").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    HStack(alignment:.lastTextBaseline,spacing:6) {
                        Text("\(seconds > 0 && seconds < 60 ? seconds : seconds/60)").font(.system(size:52,weight:.bold,design:.rounded)).contentTransition(.numericText())
                        Text(seconds > 0 && seconds < 60 ? "秒" : "分钟").font(.subheadline.bold())
                    }.lineLimit(1).minimumScaleFactor(0.65)
                    ProgressView(value:min(1,Double(seconds)/Double(p.goal*60))).tint(.indigo)
                    Button { flow.sheet = .settings } label: {
                        Text("目标 \(p.goal) 分钟  ›").font(.footnote.weight(.medium))
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
                Button { flow.sheet = .printArt(art) } label: {
                    Still(art:art,width:500).aspectRatio(1,contentMode:.fit)
                        .mask(RadialGradient(colors:[.black,.black,.clear],center:.center,startRadius:56,endRadius:91))
                }.frame(maxWidth:172).buttonStyle(.plain).accessibilityLabel("导出今日光雕")
            }.frame(minHeight:144)
            if let run = p.active {
                Resume(run:run)
            } else {
                HStack(spacing:12) {
                    Menu {
                        ForEach([5,10,15,25,30,45,60,90],id:\.self) { m in
                            Button("\(m) 分钟") { vault.update { $0.quick = m } }
                        }
                        Button("自定时长") { flow.sheet = .settings }
                    } label: {
                        HStack(spacing:4) {
                            Text("\(p.quick) 分钟").font(.subheadline.weight(.medium))
                            Image(systemName:"chevron.up.chevron.down").font(.caption2)
                        }.frame(minWidth:88,minHeight:47).padding(.horizontal,5).lens(Capsule())
                    }
                    Button { flow.begin(nil,vault) } label: {
                        Label("开始专注",systemImage:"play.fill").font(.headline).frame(maxWidth:.infinity)
                    }.primaryGlass()
                }
            }
        }.padding(.horizontal,18).padding(.vertical,16)
            .background(LinearGradient(colors:[.white.opacity(0.94),Color.indigo.opacity(0.08),.white.opacity(0.8)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:32))
            .overlay(RoundedRectangle(cornerRadius:32).stroke(.white))
    }
}
struct Resume: View {
    let run: Running
    @EnvironmentObject var flow: Flow
    var body: some View {
        Button { flow.cover = .timer } label: {
            HStack {
                Image(systemName:run.deadline == nil ? "pause.fill" : "timer")
                Text(run.title).lineLimit(1)
                Spacer()
                TimelineView(.periodic(from:.now,by:1)) { tick in
                    Text(Day.clock(run.remaining(tick.date))).monospacedDigit()
                }
                Image(systemName:"chevron.right")
            }.font(.headline)
        }.primaryGlass()
    }
}
