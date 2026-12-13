import SwiftUI

struct Toolbox: View {
    @EnvironmentObject var flow: Flow
    @EnvironmentObject var vault: Vault
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    Button { flow.sheet = .place(.chat) } label: {
                        HStack(spacing:8) {
                            VStack(alignment:.leading,spacing:8) {
                                Label("和小曜聊聊",systemImage:"sparkles").font(.title3.bold())
                                Text(vault.shelf.harbor.personal ? "查看偏好，聊聊下一步" : "理清想法，安排今天").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Still(art:Art.preset(3),width:320).frame(width:90,height:90).clipShape(Circle())
                        }.frame(maxWidth:.infinity,alignment:.leading).paper(16)
                    }.buttonStyle(.plain)
                    Text("生活与账本").font(.title3.bold())
                    VStack(spacing:15) {
                        Button { flow.cover = .book } label: { row("晴账工作台","square.grid.2x2") }
                        Divider()
                        Button { flow.sheet = .ledger(.capture) } label: { row("说一句记账","waveform") }
                        Divider()
                        Button { flow.sheet = .ledger(.advisor) } label: { row("问晴账","bubble.left.and.text.bubble.right") }
                        Divider()
                        Button { flow.sheet = .ledger(.models) } label: { row("模型与接口","sparkles") }
                        Divider()
                        Button { flow.sheet = .ledger(.account) } label: { row("晴账设置与备份","externaldrive") }
                    }.buttonStyle(.plain).paper()
                    Text("创作与生活").font(.title3.bold())
                    LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:12) {
                        tile(.photo,"取色、识字、做卡片",.blue)
                        tile(.price,"估成本、发报价",.orange)
                        tile(.sky,"月相与拍摄灵感",.indigo)
                        Button { flow.cover = .studio } label: {
                            tileBody("光影创作台","光雕、壁纸与短片","paintpalette.fill",.pink)
                        }.buttonStyle(.plain)
                    }
                    VStack(spacing:16) {
                        Button { flow.sheet = .place(.course) } label: { row("七日摄影",Place.course.symbol) }
                            .accessibilityIdentifier("tool-course")
                        Divider()
                        Button { flow.cover = .fit } label: { row("有空做什么","clock") }
                        Divider()
                        Button { flow.tab = 3; flow.cover = .island } label: { row("我的星屿","mountain.2") }
                        Divider()
                        Button { flow.sheet = .backup } label: { row("织光备份与找回","externaldrive") }
                    }.buttonStyle(.plain).paper()
                }.padding(.horizontal,18).padding(.bottom,24)
            }.navigationTitle("工具").background { Dawn() }
                .toolbar { Button { flow.sheet = .help } label: { Image(systemName:"questionmark") }.accessibilityLabel("使用说明") }
        }
    }
    func row(_ label: String,_ icon: String) -> some View {
        HStack {
            Label(label,systemImage:icon).font(.headline)
            Spacer()
            Image(systemName:"chevron.right").font(.footnote).foregroundStyle(.secondary)
        }.contentShape(Rectangle())
    }
    func tile(_ place: Place,_ subtitle: String,_ color: Color) -> some View {
        Button { flow.sheet = .place(place) } label: {
            tileBody(place.title,subtitle,place.symbol,color)
        }.buttonStyle(.plain).accessibilityIdentifier("tool-\(place.rawValue)")
    }
    func tileBody(_ title: String,_ subtitle: String,_ symbol: String,_ color: Color) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Image(systemName:symbol).font(.title).foregroundStyle(color).padding(.bottom,8)
            Text(title).font(.headline)
            Text(subtitle).font(.footnote).foregroundStyle(.secondary)
        }.multilineTextAlignment(.leading).frame(maxWidth:.infinity,alignment:.leading).paper(16)
    }
}

struct HarborPage: View {
    let place: Place
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            Room(place:place)
                .navigationDestination(for:Place.self) { next in Room(place:next) }
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) {
                        Button { dismiss() } label: { Image(systemName:"xmark") }.accessibilityLabel("关闭")
                    }
                }
        }
    }
    struct Room: View {
        let place: Place
        @EnvironmentObject var vault: Vault
        @State private var seen = false
        var body: some View {
            ZStack {
                Dawn()
                switch place {
                case .course: PhotoCourse()
                case .photo: ColorLab()
                case .price: Pricing()
                case .chat: Companion()
                case .sky: MoonDeck()
                }
            }.navigationTitle(place.title).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.principal) { Text(place.title).font(.headline) } }
                .onAppear {
                    if !seen { seen = true; vault.decorate { $0.visit(place) } }
                }
        }
    }
}

struct SendToPlan: View {
    var title: String
    var detail = ""
    var date = Date()
    var field = Field.craft
    var minutes = 25
    var label = "加入今天"
    @EnvironmentObject var flow: Flow
    @EnvironmentObject var vault: Vault
    var body: some View {
        Button {
            let name = String(title.trimmingCharacters(in:.whitespacesAndNewlines).prefix(120))
            guard !name.isEmpty else { return }
            let plan = Plan(title:name,field:field,date:date,minutes:minutes,note:String(detail.prefix(1000)))
            if vault.update({ $0.plans.append(plan) }) {
                flow.selected = Day.start(date)
                flow.tab = Day.key(date) == Day.key(Date()) ? 0 : 1
                flow.sheet = nil
            }
        } label: { Label(label,systemImage:"calendar.badge.plus").frame(maxWidth:.infinity) }
            .primaryGlass().disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).accessibilityIdentifier("send-plan")
    }
}

struct Pricing: View {
    @EnvironmentObject var vault: Vault
    @State private var offer = Offer()
    @State private var selected: UUID?
    @State private var pendingRemoval: Offer?
    @State private var history = false
    @FocusState private var editing: Bool
    var saved: [Offer] { vault.shelf.harbor.quotes }
    var same: Bool { saved.contains(offer) }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                summary
                VStack(alignment:.leading,spacing:14) {
                    TextField("项目名称",text:$offer.name).font(.title3.bold()).focused($editing)
                        .onChange(of:offer.name) { offer.name = String(offer.name.prefix(50)) }
                    Divider()
                    input("预计用时","小时",$offer.hours)
                    input("每小时人工","元",$offer.rate)
                    input("交通、场地等","元",$offer.expenses)
                    input("目标利润率","%",$offer.margin)
                    Divider()
                    Text("交付约定").font(.headline)
                    TextField("填写内容和修改次数",text:$offer.deliverable,axis:.vertical).lineLimit(1...5)
                        .focused($editing).onChange(of:offer.deliverable) { offer.deliverable = String(offer.deliverable.prefix(400)) }
                }.paper()
                HStack {
                    Button {
                        editing = false
                        offer.date = Date()
                        if selected == nil { offer.id = UUID() }
                        let snapshot = offer
                        if vault.decorate({ state in
                            state.quotes.removeAll { $0.id == snapshot.id }
                            state.quotes.insert(snapshot,at:0)
                        }) { selected = snapshot.id }
                    } label: {
                        Text(same ? "已保存" : (selected == nil ? "保存报价" : "更新报价")).frame(maxWidth:.infinity)
                    }.primaryGlass().disabled(!offer.valid || same).accessibilityIdentifier("save-quote")
                    ShareLink(item:offer.external) {
                        Label("发给客户",systemImage:"square.and.arrow.up").frame(maxWidth:.infinity)
                    }.buttonStyle(.bordered).controlSize(.large).disabled(!offer.valid)
                }
                Text("分享只包含项目名称、交付约定和报价。人工与费用按实际情况填写，未填入的费用不会参与估算。")
                    .font(.footnote).foregroundStyle(.secondary)
                if same {
                    SendToPlan(title:"跟进「\(offer.name)」",detail:offer.external,field:.work,minutes:10,label:"把跟进加入今天")
                }
            }.padding(18)
        }.scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement:.primaryAction) {
                    Button { editing = false; history = true } label: { Image(systemName:"clock.arrow.circlepath") }
                        .accessibilityLabel("历史报价").accessibilityIdentifier("quotes")
                }
                ToolbarItemGroup(placement:.keyboard) { Spacer(); Button("完成") { editing = false } }
            }
            .sheet(isPresented:$history) { historyList }
    }
    @ViewBuilder var summary: some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Label("建议报价",systemImage:"tag.fill").font(.headline)
                Spacer()
                Button("新建") { offer = Offer(); selected = nil; editing = false }.font(.subheadline.bold())
            }
            if let total = offer.total {
                Text("¥ \(String(describing:total.price))").font(.system(size:46,weight:.bold,design:.rounded))
                    .foregroundStyle(.indigo).lineLimit(1).minimumScaleFactor(0.5)
                HStack {
                    Text("成本 ¥\(String(describing:total.cost))")
                    Spacer()
                    Text("预计利润 ¥\(String(describing:total.balance))")
                }.font(.subheadline.weight(.medium))
                Text("按成本 ÷（1 − 利润率）向上取整到元").font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("用时和总成本需大于零，利润率填 0 到 95，各项最多两位小数。").foregroundStyle(.orange)
            }
        }.padding(18).lens(RoundedRectangle(cornerRadius:28))
    }
    func input(_ label: String,_ unit: String,_ value: Binding<String>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0",text:value).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                .focused($editing).textFieldStyle(.roundedBorder).frame(width:105).accessibilityLabel(label)
            Text(unit).font(.footnote).foregroundStyle(.secondary).frame(width:28,alignment:.leading)
        }
    }
    var historyList: some View {
        NavigationStack {
            List {
                if saved.isEmpty { Text("保存后，报价会出现在这里。") }
                ForEach(saved) { item in
                    Button {
                        selected = item.id; offer = item; history = false
                    } label: {
                        VStack(alignment:.leading,spacing:5) {
                            Text(item.name).font(.headline)
                            Text("¥\(String(describing:item.total?.price ?? 0))  ·  \(Day.label(item.date))")
                        }
                    }.swipeActions {
                        Button("删除",role:.destructive) { pendingRemoval = item }
                    }
                }
            }.navigationTitle("历史报价")
                .toolbar { Button("完成") { history = false } }
                .alert("删除这条报价？",isPresented:Binding(get:{pendingRemoval != nil},set:{ if !$0 { pendingRemoval = nil } }),presenting:pendingRemoval) { item in
                    Button("删除",role:.destructive) {
                        vault.decorate { $0.quotes.removeAll { $0.id == item.id } }
                        if selected == item.id { selected = nil; offer = Offer() }
                    }
                    Button("取消",role:.cancel) {}
                }
        }
    }
}
