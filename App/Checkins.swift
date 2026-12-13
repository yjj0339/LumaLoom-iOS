import SwiftUI

struct HabitWeek: Identifiable {
    enum State: Equatable { case skipped, remaining, checked }
    let plan: Plan
    let states: [State]
    var id: UUID { plan.id }
    var planned: Int { states.filter { $0 != .skipped }.count }
    var checked: Int { states.filter { $0 == .checked }.count }
    init(plan: Plan, days: [DailyTotal]) {
        self.plan = plan
        states = days.map { day in
            if plan.completed.contains(day.id) { return .checked }
            return plan.occurs(day.day) ? .remaining : .skipped
        }
    }
}

struct Checkins: View {
    let plans: [Plan]
    let days: [DailyTotal]
    @Binding var selection: Date?
    var body: some View {
        let rows = plans.filter { $0.cycle != .once }.map { HabitWeek(plan:$0,days:days) }.filter { $0.planned > 0 }
        if !rows.isEmpty {
            VStack(alignment:.leading,spacing:16) {
                Text("习惯打卡").font(.title3.bold())
                ForEach(rows) { row in
                    VStack(spacing:10) {
                        HStack {
                            Image(systemName:row.plan.field.symbol).foregroundStyle(row.plan.field.color)
                            Text(row.plan.title).font(.subheadline.weight(.medium)).lineLimit(2)
                            Spacer()
                            Text("\(row.checked) / \(row.planned) 次").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        HStack(spacing:days.count > 7 ? 3 : 6) {
                            ForEach(days.indices,id:\.self) { i in
                                let day = days[i]
                                let state = row.states[i]
                                let selected = selection.map { Day.key($0) == day.id } ?? false
                                RoundedRectangle(cornerRadius:days.count > 7 ? 3 : 8)
                                    .fill(state == .checked ? row.plan.field.color : Color.secondary.opacity(state == .skipped ? 0.04 : 0.16))
                                    .frame(height:days.count > 7 ? 20 : 30)
                                    .overlay {
                                        if days.count == 7 {
                                            Text(Day.weekday(day.day)).font(.caption.weight(.medium))
                                                .foregroundStyle(state == .checked ? Color.white : Color.secondary)
                                        }
                                    }
                                    .overlay(RoundedRectangle(cornerRadius:days.count > 7 ? 3 : 8).strokeBorder(Color.indigo.opacity(selected ? 1 : 0),lineWidth:1.5))
                                    .accessibilityLabel(Day.label(day.day) + (state == .checked ? "，已完成" : state == .skipped ? "，未安排" : "，未完成"))
                            }
                        }.contentShape(Rectangle())
                        .overlay {
                            GeometryReader { geo in
                                Color.clear.contentShape(Rectangle()).onTapGesture { point in
                                    guard geo.size.width > 0, !days.isEmpty else { return }
                                    let i = Int(point.x / geo.size.width * CGFloat(days.count))
                                    if days.indices.contains(i) { selection = days[i].day }
                                }
                            }
                        }
                    }
                }
                Text("彩色是已完成，灰色是待完成。点日期格查看当天记录。").font(.caption).foregroundStyle(.secondary)
            }.paper()
        }
    }
}
