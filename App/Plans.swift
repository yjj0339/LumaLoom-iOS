import SwiftUI

struct Schedule: View {
    @EnvironmentObject var flow: Flow
    @EnvironmentObject var vault: Vault
    @State private var query = ""
    @State private var filter: Field?
    var p: Planner { vault.shelf.agenda }
    var date: Date { flow.selected }
    var visible: [Plan] {
        let base = query.isEmpty ? p.list(date,carry:date == flow.today) : p.plans.filter {
            $0.stopped == nil && ($0.title.localizedCaseInsensitiveContains(query) || $0.note.localizedCaseInsensitiveContains(query))
        }
        return base.filter { filter == nil || $0.field == filter }
    }
    var body: some View {
        ZStack {
            Dawn()
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    HStack {
                        Text("计划").font(.largeTitle.bold())
                        Spacer()
                        Button { flow.sheet = .schedule } label: { Image(systemName:"calendar") }.clearButton().accessibilityLabel("选择日期")
                        Button { flow.sheet = .edit(Plan(date:max(flow.today,date),minutes:p.quick)) } label: { Image(systemName:"plus") }.clearButton().accessibilityLabel("添加计划")
                    }
                    HStack {
                        Image(systemName:"magnifyingglass")
                        TextField("搜索所有计划和备注",text:$query)
                        if !query.isEmpty { Button("清除") { query = "" } }
                    }.padding(14).lens(Capsule())
                    if query.isEmpty { week }
                    if let run = p.active { Resume(run:run) }
                    HStack {
                        Text(query.isEmpty ? Day.label(date) : "搜索结果").font(.title2.bold())
                        Spacer()
                        Menu {
                            Button("全部分类") { filter = nil }
                            ForEach(Field.allCases,id:\.self) { f in
                                Button(f.rawValue,systemImage:f.symbol) { filter = f }
                            }
                        } label: { Label(filter?.rawValue ?? "全部分类",systemImage:"line.3.horizontal.decrease.circle").font(.subheadline) }
                    }
                    let rows = visible
                    if rows.isEmpty {
                        ContentUnavailableView(query.isEmpty ? "这一天还没有计划" : "没找到相关计划",systemImage:"calendar",description:Text("点右上角的加号添加。"))
                    } else { PlanList(items:rows,day:date,search:!query.isEmpty) }
                }.padding(.horizontal,19).padding(.vertical,12)
            }.scrollDismissesKeyboard(.interactively)
        }
    }
    var week: some View {
        VStack(spacing:16) {
            HStack {
                Button { flow.selected = Day.add(-7,date) } label: { Image(systemName:"chevron.left").frame(width:38,height:32) }.accessibilityLabel("上一周")
                Spacer()
                Button("回到今天") { flow.selected = flow.today }.font(.subheadline)
                Spacer()
                Button { flow.selected = Day.add(7,date) } label: { Image(systemName:"chevron.right").frame(width:38,height:32) }.accessibilityLabel("下一周")
            }
            let offset = (Day.cal.component(.weekday,from:date)+5)%7
            HStack(spacing:2) {
                ForEach(0..<7,id:\.self) { i in
                    let day = Day.add(i-offset,date)
                    let selected = Day.key(day) == Day.key(date)
                    Button { flow.selected = day } label: {
                        VStack(spacing:9) {
                            Text(Day.weekday(day)).font(.caption)
                            Text("\(Day.cal.component(.day,from:day))").font(.headline)
                            Circle().fill(selected ? Color.white : .indigo).frame(width:5,height:5).opacity(p.list(day).isEmpty ? 0 : 1)
                        }.frame(maxWidth:.infinity).padding(.vertical,10)
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .background(selected ? Color.indigo : .clear,in:Capsule())
                    }.buttonStyle(.plain)
                }
            }
        }.paper(14)
    }
}

struct DateSheet: View {
    @EnvironmentObject var flow: Flow
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            DatePicker("选择日期",selection:$flow.selected,displayedComponents:.date)
                .datePickerStyle(.graphical).padding()
                .onChange(of:flow.selected) { flow.selected = Day.start(flow.selected) }
                .toolbar { Button("完成") { dismiss() } }
        }.presentationDetents([.medium,.large])
    }
}

struct PlanList: View {
    var items: [Plan]
    var day: Date
    var search = false
    @EnvironmentObject var vault: Vault
    @EnvironmentObject var flow: Flow
    @State private var feedback = 0
    var body: some View {
        LazyVStack(spacing:0) {
            ForEach(items) { item in
                if item.id != items.first?.id { Divider().padding(.leading,48) }
                row(item)
            }
        }.padding(.vertical,4).padding(.horizontal,14).background(.white.opacity(0.82),in:RoundedRectangle(cornerRadius:26))
            .sensoryFeedback(.success,trigger:feedback)
    }
    @ViewBuilder func row(_ item: Plan) -> some View {
        let done = item.done(day)
        let canAct = !search && day == flow.today
        let active = vault.shelf.agenda.active
        HStack(spacing:9) {
            if canAct || (!search && day < flow.today && item.cycle != .once) {
                Button {
                    _ = withAnimation(.snappy) {
                        vault.update { book in
                            guard let i = book.plans.firstIndex(where:{ $0.id == item.id }) else { return }
                            book.plans[i].toggle(day)
                        }
                    }
                    feedback += 1
                } label: {
                    Image(systemName:done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size:25)).foregroundStyle(done ? Color.indigo : .secondary)
                        .frame(width:36,height:46)
                }.accessibilityIdentifier(done ? "done" : "todo").accessibilityLabel(done ? "取消完成" : "标记完成")
            } else {
                Image(systemName:item.field.symbol).foregroundStyle(item.field.color).frame(width:32)
            }
            Button { flow.sheet = .edit(item) } label: {
                VStack(alignment:.leading,spacing:7) {
                    HStack(spacing:5) {
                        if item.priority { Image(systemName:"star.fill").foregroundStyle(.orange).font(.caption) }
                        Text(item.title).font(.headline).strikethrough(done).foregroundStyle(done ? Color.secondary : .primary).lineLimit(2)
                    }
                    HStack(spacing:7) {
                        Text(item.field.rawValue).foregroundStyle(item.field.color)
                        Text("\(item.minutes) 分钟")
                        if item.cycle != .once { Image(systemName:"repeat") }
                        if search { Text(Day.label(item.date)) }
                        else if canAct && !done && Day.key(item.date) < Day.key(day) && item.cycle == .once {
                            Text("顺延").foregroundStyle(.orange)
                        }
                    }.font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if canAct && !done && (active == nil || active?.taskID == item.id) {
                Button { flow.begin(item,vault) } label: {
                    Image(systemName:active == nil ? "play.fill" : "timer")
                        .font(.subheadline).frame(width:39,height:39)
                        .foregroundStyle(.indigo).background(Color.indigo.opacity(0.09),in:Circle())
                }.accessibilityIdentifier("focusPlan").accessibilityLabel("专注于" + item.title)
            } else {
                Image(systemName:"chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
        }.padding(.vertical,14)
    }
}

struct EditPlan: View {
    @EnvironmentObject var vault: Vault
    @Environment(\.dismiss) var dismiss
    @State var plan: Plan
    @State private var remove = false
    @State private var generating = false
    @State private var aiError = false
    var existing: Bool { vault.shelf.agenda.plans.contains { $0.id == plan.id } }
    var lines: [String] { plan.title.components(separatedBy:.newlines).map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }.filter { !$0.isEmpty } }
    var valid: Bool {
        !lines.isEmpty && lines.count <= (existing ? 1 : 40) && lines.allSatisfy { $0.count <= 120 } && plan.note.count <= 1000
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("比如，读完一章书",text:$plan.title,axis:.vertical).lineLimit(2...6).font(.title3.weight(.medium))
                    TextField("备注（可选）",text:$plan.note,axis:.vertical).lineLimit(1...5)
                    if !existing && Inspiration.available && lines.count == 1 {
                        Button { split() } label: { Label(generating ? "正在拆分…" : "用模型拆成小步骤",systemImage:"wand.and.stars") }.disabled(generating)
                    }
                    if generating || (!existing && Inspiration.available && lines.count == 1) { Text("由 " + AI.chatStatusText + " 优先处理").font(.caption).foregroundStyle(.secondary) }
                    if aiError { Text("没能拆分，请再试一次，或手动换行。").font(.footnote).foregroundStyle(.secondary) }
                } footer: {
                    if !existing { Text("每行一件事，最多 40 件。每件都会使用下面的时间和分类。") }
                    if !valid && !lines.isEmpty { Text("请检查行数、标题（最多 120 字）和备注（最多 1000 字）。").foregroundStyle(.orange) }
                }
                Section {
                    Picker("分类",selection:$plan.field) {
                        ForEach(Field.allCases,id:\.self) { f in Label(f.rawValue,systemImage:f.symbol).tag(f) }
                    }
                    Toggle("优先处理",isOn:$plan.priority)
                    DatePicker("开始日期",selection:$plan.date,displayedComponents:.date)
                    Picker("重复",selection:$plan.cycle) {
                        ForEach(Cycle.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                    }
                } footer: {
                    if existing && plan.cycle != .once { Text("修改会应用到整个重复计划，已记录的专注时长会保留。") }
                }
                Section("每次专注") {
                    MinuteControl(value:$plan.minutes,range:1...180,choices:[5,15,25,45,60])
                }
                if existing && plan.cycle != .once {
                    Section {
                        Toggle("明天起停止重复",isOn:Binding(get:{ plan.stopped != nil },set:{ stop in
                            plan.stopped = stop ? Day.key(Day.add(1,Date())) : nil
                        }))
                    } footer: {
                        Text("停止后保留打卡记录。可回到之前的日期打开计划，再关闭此选项。")
                    }
                }
                if existing {
                    Button("移除计划",role:.destructive) { remove = true }
                }
            }
            .navigationTitle(existing ? "编辑计划" : "添加计划").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button(lines.count > 1 ? "添加 \(lines.count) 件" : "保存") { save() }.disabled(!valid || generating).accessibilityIdentifier("savePlan")
                }
            }
            .confirmationDialog("移除整个计划和打卡记录？专注时间会保留。",isPresented:$remove,titleVisibility:.visible) {
                Button("确认移除",role:.destructive) {
                    if vault.update({ $0.plans.removeAll { $0.id == plan.id } }) { dismiss() }
                }
            }
        }
    }
    private func save() {
        guard valid else { return }
        let ok = vault.update { book in
            if let i = book.plans.firstIndex(where:{ $0.id == plan.id }) {
                var item = plan
                item.title = lines[0]
                item.completed = book.plans[i].completed
                if item.cycle == .once {
                    item.stopped = nil
                    if book.plans[i].cycle != .once { item.completed = [] }
                }
                book.plans[i] = item
            } else {
                for line in lines {
                    var item = plan
                    item.id = UUID()
                    item.title = line
                    book.plans.append(item)
                }
            }
        }
        if ok { dismiss() }
    }
    private func split() {
        let original = plan.title
        generating = true
        aiError = false
        Task {
            defer { generating = false }
            do {
                let result = try await Inspiration.steps(original)
                if plan.title == original { plan.title = result.joined(separator:"\n") }
            } catch { aiError = true }
        }
    }
}

struct MinuteControl: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let choices: [Int]
    var body: some View {
        Stepper("\(value) 分钟",value:$value,in:range)
        HStack {
            ForEach(choices,id:\.self) { m in
                Button { value = m } label: {
                    Text("\(m)").font(.subheadline.weight(.medium)).frame(maxWidth:.infinity,minHeight:34)
                        .foregroundStyle(value == m ? .white : Color.indigo)
                        .background(value == m ? Color.indigo : .indigo.opacity(0.08),in:Capsule())
                }.buttonStyle(.plain)
            }
        }
    }
}
