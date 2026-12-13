import SwiftUI

enum PhotoSeries {
    static let themes = ["城市漫游","光影静物","自然来信"]
    static let names = ["一个开场","光从哪里来","靠近一点","让颜色说话","静与动","画外的故事","最后一帧"]
    static let shots = [
        ["选一条熟悉的街，在路口拍一张远景。让道路从画面底部延伸，把视线带进街里。",
         "在同一条街找一片斜着落下的光。对亮处测光，等建筑阴影把画面切成两块。",
         "拍门把手、旧招牌或墙面纹路。只留一个能说出这条街年龄的细节。",
         "选一种醒目的颜色，在这条街上找三次。把最喜欢的一张带回相馆取色。",
         "站在人行道内侧，固定画面拍车流。对比凝固的一刻和运动模糊，挑能表现节奏的那张。",
         "借一扇橱窗的倒影把两处街景叠在一起。试试移动半步，让两个轮廓错开。",
         "傍晚回到第一天的位置，再拍一次开场。把七张照片按明暗顺序排好，选一张做封面。"],
        ["选一件有故事的小物，连同它平时所在的环境一起拍。留一点空白，给它一个出场的机会。",
         "把小物放到窗边，分别拍顺光、侧光和逆光。挑一张最能看出材质的。",
         "靠近拍一处磨损、接缝或反光。让人暂时猜不出它是什么。",
         "找一张和小物颜色相近的纸当背景，再换成对比色。比较两张照片的情绪。",
         "让物品本身保持不动，拍下掠过它的影子。可以用一片叶子来制造变化。",
         "把一件相关的小物放在画面边缘，只露出一点。试试让观众猜它们的关系。",
         "用第一天的构图，拿走主角再拍一张。给七张照片起个标题，挑一张做作品卡。"],
        ["挑一棵树或一片草地，把周围的天空一起拍进去。让画面留出大块安静的位置。",
         "从背光的一面看树叶。避开太阳直射，让细小的叶脉亮起来。",
         "找一处重复的纹理，只拍叶脉、树皮或水纹。换三个距离找最清晰的一张。",
         "找两种差别很小的绿色。用相馆提取颜色，选一抹作为小岛的新屋顶。",
         "固定取景，等一阵风。连拍几张，挑一张能看出风从哪边来的。",
         "把近处枝叶当成前景，透过缝隙拍远处。再把焦点移到枝叶上，比较空间感。",
         "傍晚回到第一天的位置。用天空衬出树的轮廓，把这一周最喜欢的一张做成卡片。"]
    ]
    static func pending(_ theme: Int,_ plans: [Plan],from date: Date) -> [Plan] {
        guard themes.indices.contains(theme) else { return [] }
        let ids = Set(plans.compactMap(\.photoLesson))
        var additions = [Plan]()
        for day in names.indices where !ids.contains(theme*7+day) {
            let title = "\(themes[theme]) · \(day+1) \(names[day])"
            let item = Plan(title:title,field:.craft,date:Day.add(additions.count,date),minutes:15,
                            note:shots[theme][day],photoLesson:theme*7+day)
            additions.append(item)
        }
        return additions
    }
}

struct PhotoCourse: View {
    @EnvironmentObject var vault: Vault
    @EnvironmentObject var flow: Flow
    @State private var theme = 0
    @State private var index = 0
    @State private var grid = true
    var plans: [Plan] { vault.shelf.agenda.plans }
    var pending: [Plan] { PhotoSeries.pending(theme,plans,from:flow.today) }
    func lesson(_ i: Int) -> Plan? { plans.first { $0.photoLesson == theme*7+i } }
    func complete(_ i: Int) -> Bool { lesson(i)?.completed.isEmpty == false }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                Picker("选一个主题",selection:$theme) {
                    ForEach(0..<3,id:\.self) { i in Text(PhotoSeries.themes[i]).tag(i) }
                }.pickerStyle(.segmented)
                ZStack(alignment:.bottomTrailing) {
                    Viewfinder(theme:theme,grid:grid).frame(height:192).clipShape(RoundedRectangle(cornerRadius:26))
                    Button { grid.toggle() } label: { Image(systemName:"grid") }
                        .clearButton().accessibilityLabel("切换构图线").padding(12)
                }
                HStack(spacing:6) {
                    ForEach(0..<7,id:\.self) { i in
                        Button { index = i } label: {
                            Group {
                                if complete(i) { Image(systemName:"checkmark") }
                                else { Text("\(i+1)") }
                            }.font(.headline).frame(maxWidth:.infinity,minHeight:43)
                                .foregroundStyle(i == index ? Color.white : .indigo)
                                .background(i == index ? Color.indigo : .white.opacity(0.86),in:Capsule())
                        }.accessibilityLabel("第 \(i+1) 天，\(PhotoSeries.names[i])")
                    }
                }
                VStack(alignment:.leading,spacing:10) {
                    HStack {
                        Text(PhotoSeries.names[index]).font(.title3.bold())
                        Spacer()
                        Text(complete(index) ? "已完成" : (lesson(index).map { Day.label($0.date) } ?? "15 分钟"))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text(PhotoSeries.shots[theme][index]).lineSpacing(5).frame(maxWidth:.infinity,alignment:.leading)
                    Divider()
                    NavigationLink(value:Place.photo) { Label("去相馆拍摄或制卡",systemImage:Place.photo.symbol).font(.subheadline.bold()) }
                }.paper()
                Button {
                    let additions = pending
                    guard additions.isEmpty || vault.update({ $0.plans.append(contentsOf:additions) }) else { return }
                    flow.selected = lesson(index)?.date ?? flow.today
                    flow.tab = 1
                    flow.sheet = nil
                } label: {
                    Label(pending.isEmpty ? "查看拍摄计划" : "从今天起安排 \(pending.count) 次拍摄",systemImage:"calendar.badge.plus").frame(maxWidth:.infinity)
                }.primaryGlass().accessibilityIdentifier("schedule-series")
                Text("每天一张，已完成 \(Array(0..<7).filter(complete).count) / 7。在计划里点标题查看拍法，拍完打勾。已安排的练习不会重复添加。")
                    .font(.footnote).foregroundStyle(.secondary)
            }.padding(18)
        }.onChange(of:theme) { index = (0..<7).first { !complete($0) } ?? 0 }
    }
}

private struct Viewfinder: View {
    let theme: Int
    let grid: Bool
    var body: some View {
        Canvas { c,s in
            let w = s.width, h = s.height
            func rect(_ x: CGFloat,_ y: CGFloat,_ b: CGFloat,_ a: CGFloat) -> Path {
                Path(CGRect(x:x*w,y:y*h,width:b*w,height:a*h))
            }
            let top = [0x8fb5ff,0xf7c7ae,0x89d9ee][theme]
            c.fill(rect(0,0,1,1),with:.linearGradient(Gradient(colors:[Color(swatch:top),Color(swatch:0xffedcb),Color(swatch:0xf6a2a0)]),
                startPoint:.zero,endPoint:CGPoint(x:w*0.18,y:h)))
            c.fill(Path(ellipseIn:CGRect(x:w*0.67-30,y:h/3-30,width:60,height:60)),with:.color(Color(swatch:0xfff4ca)))
            if theme == 0 {
                for layer in 0...2 {
                    let colors = [0xbc98bc,0x926f9f,0x505989]
                    for i in 0...14 {
                        let x = CGFloat(i)*0.081 - 0.06*CGFloat(layer)
                        let noise = sin(CGFloat(i*7+layer*4))
                        let y: CGFloat = 0.34 + 0.14*CGFloat(layer) + 0.17*noise
                        c.fill(rect(x,y,0.085,1),with:.color(Color(swatch:colors[layer])))
                        for j in 0...5 where (j+i)%3 != 0 {
                            c.fill(rect(x+0.018,y+0.05*CGFloat(j+1),0.024,0.02),with:.color(.yellow.opacity(0.6)))
                        }
                    }
                }
            } else if theme == 1 {
                c.fill(rect(0,0.74,1,0.3),with:.color(Color(swatch:0xc77769)))
                c.fill(Path(ellipseIn:CGRect(x:w*0.23,y:h*0.69,width:w*0.51,height:31)),with:.color(.indigo.opacity(0.22)))
                let center = w/3
                let handle = Path(ellipseIn:CGRect(x:center+18,y:h*0.46,width:53,height:44))
                c.stroke(handle,with:.color(.white),lineWidth:11)
                c.fill(Path(roundedRect:CGRect(x:center-42,y:h*0.39,width:84,height:h*0.41),cornerRadius:22),
                       with:.linearGradient(Gradient(colors:[Color(swatch:0x8b9dc5),.white]),startPoint:CGPoint(x:center-42,y:0),endPoint:CGPoint(x:center+38,y:0)))
                c.fill(Path(ellipseIn:CGRect(x:center-41,y:h*0.37,width:82,height:22)),with:.color(.white))
                c.fill(Path(ellipseIn:CGRect(x:center-36,y:h*0.39,width:72,height:16)),with:.color(.brown))
            } else {
                for layer in 0...3 {
                    var ridge = Path()
                    ridge.move(to:CGPoint(x:0,y:h))
                    for i in 0...90 {
                        let f = CGFloat(i)/90
                        let wave: CGFloat = 0.12*sin(6*f+CGFloat(layer)*2) + 0.03*sin(f*21)
                        let y: CGFloat = 0.40+CGFloat(layer)*0.14+wave
                        ridge.addLine(to:CGPoint(x:f*w,y:h*y))
                    }
                    ridge.addLine(to:CGPoint(x:w,y:h))
                    c.fill(ridge,with:.color(Color(swatch:[0x9abbb6,0x72aa9d,0x438886,0x2a626d][layer])))
                }
            }
            if grid {
                for i in [CGFloat(1)/3,CGFloat(2)/3] {
                    c.fill(rect(i,0,1/w,1),with:.color(.white.opacity(0.60)))
                    c.fill(rect(0,i,1,1/h),with:.color(.white.opacity(0.60)))
                }
            }
        }.accessibilityLabel("示例构图")
    }
}
