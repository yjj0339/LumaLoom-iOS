import SwiftUI

/// One 0/1 knapsack row per available minute. Each plan may occur only once.
struct TimeFit {
    var items: [Plan] = []
    var minutes = 0
    var priorityCount = 0
    var carried = 0

    private func preferred(to other: Self) -> Bool {
        if priorityCount != other.priorityCount { return priorityCount > other.priorityCount }
        if carried != other.carried { return carried > other.carried }
        if minutes != other.minutes { return minutes > other.minutes }
        return items.count < other.items.count
    }

    static func best(_ plans: [Plan], on day: Date, limit: Int) -> Self {
        let cap = min(180,max(0,limit))
        var slots = [Self](repeating:Self(),count:cap+1)
        for task in plans where task.minutes > 0 && task.minutes <= cap {
            guard task.occurs(day,carry:true), !task.done(day) else { continue }
            let late = task.cycle == .once && Day.key(task.date) < Day.key(day)
            for index in stride(from:cap,through:task.minutes,by:-1) {
                var pick = slots[index-task.minutes]
                pick.minutes += task.minutes
                if task.priority { pick.priorityCount += 1 }
                if late { pick.carried += 1 }
                pick.items.append(task)
                if pick.preferred(to:slots[index]) { slots[index] = pick }
            }
        }
        return slots[cap]
    }
}
struct FitPage: View {
    @EnvironmentObject var vault: Vault
    @EnvironmentObject var flow: Flow
    @State private var limit = 30
    var body: some View {
        let day = flow.today
        let pending = vault.shelf.agenda.list(day,carry:true).filter { !$0.done(day) }
        let pick = TimeFit.best(pending,on:day,limit:limit)
        ZStack {
            Dawn()
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    HStack {
                        Text("有空做什么").font(.largeTitle.bold())
                        Spacer()
                        Button { flow.cover = nil } label: { Image(systemName:"xmark") }.clearButton().accessibilityLabel("关闭")
                    }
                    VStack(alignment:.leading,spacing:14) {
                        Text("现在有多少时间？").font(.headline)
                        MinuteControl(value:$limit,range:1...180,choices:[10,15,30,45,60])
                            .font(.title2.bold())
                    }.paper()
                    if let first = pick.items.first {
                        VStack(alignment:.leading,spacing:16) {
                            HStack {
                                Text("建议做 \(pick.items.count) 件").font(.title2.bold())
                                Spacer()
                                Text("共 \(pick.minutes) 分钟").foregroundStyle(.secondary).font(.subheadline)
                            }
                            GeometryReader { geo in
                                HStack(spacing:0) {
                                    ForEach(pick.items) { item in
                                        Rectangle().fill(item.field.color.gradient).frame(width:geo.size.width*CGFloat(item.minutes)/CGFloat(limit))
                                    }
                                }
                            }.frame(height:12).background(.quaternary).clipShape(Capsule())
                            if limit > pick.minutes {
                                Text("还剩 \(limit-pick.minutes) 分钟，可以留给休息。").font(.footnote).foregroundStyle(.secondary)
                            }
                            ForEach(pick.items) { task in
                                Divider()
                                HStack(spacing:12) {
                                    Image(systemName:task.field.symbol).foregroundStyle(task.field.color).frame(width:30)
                                    VStack(alignment:.leading,spacing:5) {
                                        Text(task.title).font(.headline)
                                        Text(task.field.rawValue + " · \(task.minutes) 分钟" + (task.priority ? " · 优先" : ""))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button { start(task) } label: { Image(systemName:"play.fill") }.clearButton().accessibilityLabel("开始" + task.title)
                                }
                            }
                        }.paper()
                        Button { start(first) } label: { Text("从第一件开始").font(.headline).frame(maxWidth:.infinity) }.primaryGlass().accessibilityIdentifier("startSuggested")
                        Text("优先安排标星和顺延的事，再尽量用好剩余时间。按每次专注时长估算，只启动你选择的这一件。")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else if !pending.isEmpty {
                        if let task = pending.first {
                            VStack(alignment:.leading,spacing:14) {
                                Text("先做一小段").font(.title2.bold())
                                Text("待办都比空闲时间长。可以先为「\(task.title)」专注 \(limit) 分钟，原计划的时长不变。")
                                Button {
                                    var part = task
                                    part.minutes = limit
                                    start(part)
                                } label: { Text("先做 \(limit) 分钟").frame(maxWidth:.infinity) }.primaryGlass()
                            }.paper()
                        }
                    } else {
                        ContentUnavailableView("今天的计划已完成",systemImage:"checkmark.seal")
                    }
                }.padding(20)
            }
        }
    }
    private func start(_ task: Plan) { flow.begin(task,vault) }
}
