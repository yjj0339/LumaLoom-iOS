import SwiftUI
import Charts

struct DailyTotal: Identifiable {
    var day: Date
    var seconds: Int
    var id: Int { Day.key(day) }
}
struct Summary {
    var days: [DailyTotal]
    var fields: [Field:Int] = [:]
    var total = 0
    var prior = 0
    var sessionCount = 0
    init(_ p: Planner, _ end: Date, _ count: Int) {
        var index: [Int:Int] = [:]
        let start = Day.add(1-count,end)
        let before = Day.key(Day.add(-count,start))
        let first = Day.key(start), last = Day.key(end)
        for entry in p.sessions {
            let key = Day.key(entry.ended)
            if key >= first && key <= last {
                index[key,default:0] += entry.seconds
                fields[entry.field,default:0] += entry.seconds
                total += entry.seconds
                sessionCount += 1
            } else if key >= before && key < first { prior += entry.seconds }
        }
        days = (0..<count).map { n in
            let day = Day.add(n,start)
            return DailyTotal(day:day,seconds:index[Day.key(day)] ?? 0)
        }
    }
    var comparison: String {
        guard prior != 0 else { return total == 0 ? "完成一轮专注，就能看到趋势" : "上一周期暂无记录" }
        if total == prior { return "与上一周期持平" }
        return "比上一周期" + (total > prior ? "多 " : "少 ") + Day.amount(abs(total-prior))
    }
}

struct Review: View {
    @EnvironmentObject var vault: Vault
    @EnvironmentObject var flow: Flow
    @State private var span = 7
    @State private var end: Date?
    @State private var chosen: Date?
    var p: Planner { vault.shelf.agenda }
    var date: Date { end ?? flow.today }
    var selection: Date { chosen ?? date }
    var body: some View {
        let s = Summary(p,date,span)
        ZStack {
            Dawn()
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    HStack {
                        Text("回顾").font(.largeTitle.bold())
                        Spacer()
                        Picker("周期",selection:$span) {
                            Text("7 天").tag(7); Text("28 天").tag(28)
                        }.pickerStyle(.segmented).frame(maxWidth:154).onChange(of:span) { chosen = nil; end = nil }
                    }
                    if let run = p.active { Resume(run:run) }
                    graph(s)
                    Checkins(plans:p.plans,days:s.days,selection:$chosen)
                    if s.total > 0 { breakdown(s) }
                    diary
                }.padding(.horizontal,19).padding(.vertical,12)
            }
        }
    }
    private func graph(_ s: Summary) -> some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Button { end = Day.add(-span,date); chosen = nil } label: { Image(systemName:"chevron.left").frame(width:28,height:34) }.accessibilityLabel("上一周期")
                Spacer()
                Text(Day.label(Day.add(1-span,date)) + " – " + Day.label(date)).font(.subheadline.bold())
                Spacer()
                Button {
                    let next = Day.add(span,date)
                    end = next >= flow.today ? nil : next
                    chosen = nil
                } label: { Image(systemName:"chevron.right").frame(width:28,height:34) }.disabled(date >= flow.today).accessibilityLabel("下一周期")
            }
            Text(Day.amount(s.total)).font(.system(.largeTitle,design:.rounded,weight:.bold))
            Text(s.comparison).font(.subheadline).foregroundStyle(.secondary)
            Chart(s.days) { stat in
                BarMark(x:.value("日期",stat.day,unit:.day),y:.value("分钟",Double(stat.seconds)/60))
                    .foregroundStyle(Day.key(selection) == stat.id ? Color.indigo : Color.indigo.opacity(0.38))
                    .cornerRadius(5)
                if stat.id == Day.key(selection) && stat.seconds == 0 {
                    PointMark(x:.value("日期",stat.day,unit:.day),y:.value("分钟",0)).foregroundStyle(Color.indigo)
                }
            }
            .chartXAxis {
                AxisMarks(values:.stride(by:.day,count:span == 7 ? 1 : 4)) {
                    AxisValueLabel(format:.dateTime.day(),centered:true)
                }
            }
            .chartYScale(domain:0...max(5,Double(s.days.map(\.seconds).max() ?? 0)/60 * 1.12))
            .chartXSelection(value:Binding<Date?>(get:{chosen},set:{ next in
                if let next { chosen = min(date,max(Day.add(1-span,date),Day.start(next))) }
            }))
            .frame(height:134)
            HStack(spacing:6) {
                Circle().fill(.indigo).frame(width:8,height:8)
                Text(Day.label(selection))
                Spacer()
                Text(Day.amount(p.seconds(selection))).fontWeight(.semibold)
            }.font(.subheadline).foregroundStyle(.indigo)
            Divider()
            HStack {
                number("\(s.sessionCount) 次","专注次数")
                number("\(s.days.filter { $0.seconds >= p.goal*60 }.count) 天","按当前目标达标")
                number("\(p.streak(flow.today)) 天","当前连续")
            }
        }.paper()
    }
    private func number(_ amount: String,_ label: String) -> some View {
        VStack(spacing:5) {
            Text(amount).font(.headline)
            Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
        }.frame(maxWidth:.infinity)
    }
    private func breakdown(_ s: Summary) -> some View {
        let groups = Field.allCases.filter { s.fields[$0] != nil }.sorted { s.fields[$0,default:0] > s.fields[$1,default:0] }
        return VStack(alignment:.leading,spacing:16) {
            Text("时间去向").font(.title3.bold())
            ForEach(groups,id:\.self) { field in
                let n = s.fields[field,default:0]
                HStack {
                    Label(field.rawValue,systemImage:field.symbol).font(.subheadline.bold()).foregroundStyle(field.color)
                    Spacer()
                    Text(Day.amount(n)).font(.subheadline)
                    Text("\(Int((Double(n)*100/Double(max(1,s.total))).rounded()))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width:42,alignment:.trailing)
                }
                ProgressView(value:Double(n)/Double(max(1,s.total))).tint(field.color)
            }
        }.paper()
    }
    private var diary: some View {
        let day = selection
        let records = p.entries(day)
        let artwork = p.artwork(day)
        return VStack(alignment:.leading,spacing:14) {
            HStack {
                Text(Day.label(day)).font(.title2.bold())
                Spacer()
                DatePicker("查看记录",selection:Binding(get:{ day },set:{ d in
                    let picked = Day.start(d)
                    chosen = picked
                    if picked > date || picked < Day.add(1-span,date) { end = picked }
                }),in:...Date.now,displayedComponents:.date).labelsHidden()
            }
            let done = p.plans.filter { $0.completed.contains(Day.key(day)) }
            ForEach(done) { plan in
                Label(plan.title,systemImage:"checkmark.circle.fill").font(.subheadline.weight(.medium)).foregroundStyle(plan.field.color)
            }
            if records.isEmpty {
                Text("这一天没有计时记录。点图表或日期查看其他日子。").foregroundStyle(.secondary).font(.subheadline)
            } else {
                HStack {
                    Still(art:artwork,width:260).frame(width:84,height:84).clipShape(RoundedRectangle(cornerRadius:18))
                    VStack(alignment:.leading,spacing:6) {
                        Text("这一天的光雕").font(.headline)
                        Text("分类决定配色，时长和次数改变线条。").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { flow.sheet = .printArt(artwork) } label: { Image(systemName:"square.and.arrow.up") }.clearButton().accessibilityLabel("导出光雕")
                }
                ForEach(records) { log in
                    Divider()
                    Button { flow.sheet = .log(log) } label: {
                        HStack {
                            Image(systemName:log.field.symbol).foregroundStyle(log.field.color)
                            VStack(alignment:.leading,spacing:4) {
                                Text(log.title).font(.headline)
                                Text(log.ended.formatted(date:.omitted,time:.shortened) + "  ·  " + Day.amount(log.seconds)).font(.caption).foregroundStyle(.secondary)
                                if !log.note.isEmpty { Text(log.note).font(.footnote).lineLimit(2) }
                            }
                            Spacer()
                            Image(systemName:"chevron.right").foregroundStyle(.secondary).font(.caption)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("historyRow")
                }
            }
        }.paper()
    }
}
