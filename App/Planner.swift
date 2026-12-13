import Foundation
import UserNotifications

enum Day {
    static var cal: Calendar { Calendar(identifier:.gregorian) }
    static func start(_ date: Date) -> Date { cal.startOfDay(for:date) }
    static func add(_ n: Int, _ date: Date) -> Date { cal.date(byAdding:.day,value:n,to:start(date)) ?? start(date) }
    static func key(_ date: Date) -> Int {
        let d = cal.dateComponents([.year,.month,.day], from:date)
        return (d.year ?? 0)*10000 + (d.month ?? 0)*100 + (d.day ?? 0)
    }
    static func label(_ date: Date) -> String {
        "\(cal.component(.month,from:date))月\(cal.component(.day,from:date))日"
    }
    static func weekday(_ date: Date) -> String {
        ["日","一","二","三","四","五","六"][cal.component(.weekday,from:date)-1]
    }
    static func clock(_ seconds: Int) -> String { String(format:"%02d:%02d",seconds/60,seconds%60) }
    static func amount(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) 秒" }
        if seconds < 3600 { return "\(seconds/60) 分钟" }
        let m = seconds%3600/60
        return "\(seconds/3600) 小时" + (m == 0 ? "" : " \(m) 分钟")
    }
}

enum Field: String, Codable, CaseIterable {
    case study = "学习", work = "工作", craft = "创作", life = "生活", fitness = "运动", free = "自由"
    var symbol: String {
        switch self {
        case .study: return "book.fill"
        case .work: return "briefcase.fill"
        case .craft: return "paintbrush.fill"
        case .life: return "leaf.fill"
        case .fitness: return "figure.run"
        case .free: return "sparkles"
        }
    }
    var pigment: Int { Self.allCases.firstIndex(of:self) ?? 0 }
}
enum Cycle: String, Codable, CaseIterable {
    case once = "不重复", daily = "每天", weekdays = "周一至周五", weekly = "每周同一天"
}
struct Plan: Identifiable, Codable, Equatable {
    var id = UUID()
    var title = ""
    var field = Field.study
    var date = Date()
    var cycle = Cycle.once
    var minutes = 25
    var priority = false
    var note = ""
    var completed: Set<Int> = []
    var stopped: Int?
    var photoLesson: Int? = nil
    var valid: Bool {
        !title.isEmpty && title.count <= 120 && note.count <= 1000 && (1...180).contains(minutes) && (photoLesson.map { (0..<21).contains($0) } ?? true)
    }
    func occurs(_ day: Date, carry: Bool = false) -> Bool {
        let k = Day.key(day), first = Day.key(date)
        guard k >= first, k < (stopped ?? Int.max) else { return false }
        switch cycle {
        case .once: return k == first || (carry && completed.isEmpty) || completed.contains(k)
        case .daily: return true
        case .weekdays: return (2...6).contains(Day.cal.component(.weekday,from:day))
        case .weekly: return Day.cal.component(.weekday,from:day) == Day.cal.component(.weekday,from:date)
        }
    }
    func done(_ day: Date) -> Bool { cycle == .once ? !completed.isEmpty : completed.contains(Day.key(day)) }
    mutating func toggle(_ day: Date) {
        if done(day) {
            if cycle == .once { completed.removeAll() } else { completed.remove(Day.key(day)) }
        } else { completed.insert(Day.key(day)) }
    }
}

struct Session: Codable, Identifiable, Equatable {
    var id = UUID()
    var taskID: UUID?
    var title: String
    var field: Field
    var started: Date
    var ended: Date
    var seconds: Int
    var note = ""
    var valid: Bool { (1...10800).contains(seconds) && title.count <= 120 && note.count <= 500 && ended >= started }
}
struct Running: Codable, Equatable, Identifiable {
    var id = UUID()
    var taskID: UUID?
    var title: String
    var field: Field
    var started: Date
    var length: Int
    var deadline: Date?
    var frozen: Int
    init(plan: Plan?, minutes: Int, now: Date) {
        taskID = plan?.id
        title = plan?.title ?? "自由专注"
        field = plan?.field ?? .free
        started = now
        length = minutes*60
        frozen = length
        deadline = now.addingTimeInterval(Double(length))
    }
    var valid: Bool { (60...10800).contains(length) && (0...length).contains(frozen) && title.count <= 120 }
    func remaining(_ now: Date) -> Int {
        guard let deadline else { return frozen }
        return Int(min(Double(length),max(0,deadline.timeIntervalSince(now).rounded(.up))))
    }
    mutating func pauseOrResume(_ now: Date) {
        frozen = remaining(now)
        deadline = deadline == nil ? now.addingTimeInterval(Double(frozen)) : nil
    }
}

struct Planner: Codable, Equatable {
    var plans: [Plan] = []
    var sessions: [Session] = []
    var active: Running?
    var goal = 60
    var quick = 25
    var notify = false
    var valid: Bool {
        (1...720).contains(goal) && (1...180).contains(quick) &&
        plans.allSatisfy(\.valid) && sessions.allSatisfy(\.valid) && active?.valid != false &&
        Set(plans.map(\.id)).count == plans.count && Set(sessions.map(\.id)).count == sessions.count
    }
    func list(_ date: Date, carry: Bool = false) -> [Plan] {
        plans.filter { $0.occurs(date,carry:carry) }.sorted { a,b in
            if a.done(date) != b.done(date) { return !a.done(date) }
            if a.priority != b.priority { return a.priority }
            return false
        }
    }
    func entries(_ day: Date) -> [Session] {
        let k = Day.key(day)
        return sessions.filter { Day.key($0.ended) == k }
    }
    func seconds(_ day: Date) -> Int { entries(day).reduce(0) { $0+$1.seconds } }
    func streak(_ today: Date) -> Int {
        let days = Set(sessions.map { Day.key($0.ended) })
        var date = days.contains(Day.key(today)) ? today : Day.add(-1,today)
        var count = 0
        while days.contains(Day.key(date)) && count < days.count {
            count += 1; date = Day.add(-1,date)
        }
        return count
    }
    func artwork(_ day: Date) -> Art {
        let records = entries(day)
        guard !records.isEmpty else { return Art() }
        var totals = [Int](repeating:0,count:6)
        for item in records { totals[item.field.pigment] += item.seconds }
        let dominant = totals.firstIndex(of:totals.max() ?? 0) ?? 0
        let total = totals.reduce(0,+)
        var a = Art.preset([1,3,0,4,2,5][dominant])
        a.palette = [0,1,3,4,2,5][dominant]
        a.seed = abs(Day.key(day) % 90000) + records.count % 999
        a.fold = min(1,0.24+Double(total)/9000)
        a.twist = 0.36+Double(records.count%8)*0.055
        a.phase = Double(total%3600)/3600*2*Double.pi
        return a
    }
    mutating func start(_ plan: Plan?, now: Date) {
        guard active == nil else { return }
        active = Running(plan:plan,minutes:plan?.minutes ?? quick,now:now)
    }
    @discardableResult mutating func finish(now: Date, early: Bool = false) -> Session? {
        guard let run = active else { return nil }
        let left = run.remaining(now)
        guard early || left == 0 else { return nil }
        active = nil
        let seconds = run.length - left
        guard seconds > 0 else { return nil }
        let end = max(run.started,min(now,run.deadline ?? now))
        let entry = Session(id:run.id, taskID:run.taskID, title:run.title, field:run.field,
                            started:run.started, ended:end, seconds:seconds)
        sessions.insert(entry,at:0)
        return entry
    }
}

extension Shelf {
    var agenda: Planner {
        get { planner ?? Planner() }
        set { planner = newValue }
    }
}

@MainActor extension Vault {
    @discardableResult func update(_ edit: (inout Planner) -> Void) -> Bool {
        var next = shelf
        edit(&next.agenda)
        if next == shelf { return true }
        let sync = next.agenda.active != shelf.agenda.active || next.agenda.notify != shelf.agenda.notify
        guard commit(next) else { return false }
        if sync && defaults != nil { Bell.sync(next.agenda) }
        return true
    }
}

@MainActor enum Bell {
    private static let key = "loom.timer"
    private static var revision = 0
    static func permission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound])) == true
    }
    static func sync(_ planner: Planner) {
        revision += 1
        let version = revision
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers:[key])
        guard planner.notify, let end = planner.active?.deadline, end.timeIntervalSinceNow > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = "本轮专注完成"
        content.body = "辛苦了，休息一下吧。"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval:max(1,end.timeIntervalSinceNow),repeats:false)
        let request = UNNotificationRequest(identifier:key,content:content,trigger:trigger)
        Task {
            guard version == revision else { return }
            do { try await center.add(request) }
            catch { return }
        }
    }
}
