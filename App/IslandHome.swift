import SwiftUI

extension Color {
    init(swatch n: Int) {
        self.init(red:Double(n >> 16 & 255)/255,green:Double(n >> 8 & 255)/255,blue:Double(n & 255)/255)
    }
}
struct IslandFrame {
    let image: CGImage
    let points: [CGPoint]
    static func make(width: Int, yaw: Double, pitch: Double, zoom: Double, time: Double, state: Harbor, flowers: Int) -> Self? {
        guard (64...2400).contains(width) else { return nil }
        let w = width, h = w*5/4
        var data = Data(count:w*h*4)
        var dots = [Float](repeating:0,count:10)
        data.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
            island(buffer.bindMemory(to:UInt8.self).baseAddress,Int32(w),Int32(h),Float(yaw),Float(pitch),Float(zoom),Float(time),
                   Int32(state.season),Int32(min(8,flowers)),Int32(state.garden),Int32(state.accent),&dots)
        }
        guard let provider = CGDataProvider(data:data as CFData),
              let picture = CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,
                  space:CGColorSpace(name:CGColorSpace.sRGB)!,
                  bitmapInfo:[.byteOrder32Little,CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedFirst.rawValue)],
                  provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else { return nil }
        let points = (0..<5).map { CGPoint(x:CGFloat(dots[$0*2]),y:CGFloat(dots[$0*2+1])) }
        return Self(image:picture,points:points)
    }
}

struct IslandScene: View {
    let state: Harbor
    let flowers: Int
    let active: Bool
    let onHit: (Int) -> Void
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var frame: IslandFrame?
    @State private var turn = 0.0
    @State private var tilt = 0.45
    @State private var zoom = 1.0
    @State private var drag = CGSize.zero
    @State private var pinch = 1.0
    @State private var clock = 0.0
    @State private var touched = Date()
    @State private var reset = 0
    @State private var moving = true
    @State private var resting = false
    private struct Key: Equatable {
        let state: Harbor, flowers: Int, active: Bool, reduce: Bool, reset: Int
    }
    var body: some View {
        GeometryReader { box in
            let w = box.size.width
            ZStack {
                if let frame {
                    Image(decorative:frame.image,scale:1).resizable().interpolation(.high)
                } else { ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity) }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:5).onChanged { e in
                drag = e.translation
                resting = false
                touched = Date()
            }.onEnded { e in
                turn = (turn-Double(e.translation.width)*0.011).truncatingRemainder(dividingBy:2 * .pi)
                tilt = min(1.10,max(0.13,tilt+Double(e.translation.height)*0.006))
                drag = .zero
            })
            .simultaneousGesture(MagnifyGesture().onChanged { e in
                pinch = Double(e.magnification)
                resting = false
                touched = Date()
            }.onEnded { e in
                zoom = min(1.85,max(0.68,zoom*Double(e.magnification)))
                pinch = 1
            })
            .onTapGesture { p in
                guard let frame else { return }
                let distances = frame.points.map { hypot($0.x*w-p.x,$0.y*box.size.height-p.y) }
                if let d = distances.min(), d < max(38,w*0.125), let index = distances.firstIndex(of:d) {
                    onHit(index)
                } else { restore() }
            }
            .accessibilityElement(children:.ignore)
            .accessibilityLabel("空中小岛，建筑功能也可从工具页打开")
            .accessibilityAction(named:"重置视角") { restore() }
        }
        .task(id:Key(state:state,flowers:flowers,active:active && phase == .active,reduce:reduce,reset:reset)) {
            guard active && phase == .active else { return }
            touched = Date()
            resting = false
            var last = Date()
            var idleFrame = false
            while !Task.isCancelled {
                let now = Date()
                let orbit = turn-Double(drag.width)*0.011
                let pitch = min(1.1,max(0.13,tilt+Double(drag.height)*0.006))
                let scale = min(1.85,max(0.68,zoom*pinch))
                let interacting = drag != .zero || pinch != 1 || now.timeIntervalSince(touched) < 0.15
                if !resting && now.timeIntervalSince(touched) >= 30 { resting = true }
                let animate = moving && !reduce && !ProcessInfo.processInfo.isLowPowerModeEnabled && !resting
                if animate { clock += min(0.15,now.timeIntervalSince(last)) }
                last = now
                if interacting || animate || !idleFrame {
                    idleFrame = !interacting && !animate
                    let resolution = interacting ? 580 : (animate ? 968 : 1440)
                    let snapshot = state, count = flowers, t = clock
                    let output = await Task.detached(priority:.userInitiated) {
                        IslandFrame.make(width:resolution,yaw:orbit,pitch:pitch,zoom:scale,time:t,state:snapshot,flowers:count)
                    }.value
                    if Task.isCancelled { return }
                    frame = output
                }
                let interval = interacting ? 0.033 : (animate ? 0.084 : 0.08)
                try? await Task.sleep(for:.seconds(max(0.004,interval-Date().timeIntervalSince(now))))
            }
        }
        .overlay(alignment:.bottomTrailing) {
            HStack {
                Button { restore() } label: { Image(systemName:"viewfinder") }.clearButton().accessibilityLabel("回到正面")
                if !reduce && !ProcessInfo.processInfo.isLowPowerModeEnabled {
                    Button { moving = resting || !moving; resting = false; touched = Date() } label: { Image(systemName:moving && !resting ? "pause.fill" : "play.fill") }
                        .clearButton().accessibilityLabel(moving && !resting ? "暂停岛上动画" : "播放岛上动画")
                }
            }.padding(.horizontal,18).padding(.bottom,14)
        }
    }
    private func restore() {
        turn = 0; tilt = 0.45; zoom = 1; drag = .zero; pinch = 1; reset += 1
    }
}

struct IslandHome: View {
    @EnvironmentObject var vault: Vault
    @EnvironmentObject var flow: Flow
    private var state: Harbor { vault.shelf.harbor }
    private var count: Int { vault.shelf.growth }
    private var todo: [Plan] { vault.shelf.agenda.list(flow.today,carry:true).filter { !$0.done(flow.today) } }
    var body: some View {
        GeometryReader { box in
            let small = box.size.height < 630
            ZStack {
                let sky = [0x9bdbff,0xffcddd,0xffd098,0xbccdfd][state.season]
                LinearGradient(colors:[Color(swatch:sky),Color(swatch:0xf9fdff),Color(swatch:0xe6ecff)],startPoint:.top,endPoint:.bottom)
                    .ignoresSafeArea()
                RadialGradient(colors:[.white.opacity(0.98),.white.opacity(0.3),.clear],center:UnitPoint(x:0.14,y:0.22),startRadius:24,endRadius:165)
                    .ignoresSafeArea()
                VStack(spacing:0) {
                    HStack {
                        Button { flow.cover = nil } label: { Image(systemName:"chevron.left") }.clearButton().accessibilityLabel("回到首页")
                        VStack(alignment:.leading,spacing:4) {
                            Text("星屿").font(.largeTitle.bold())
                            Text("\(Day.label(flow.today))  星期\(Day.weekday(flow.today))  ·  \(Landscape.seasons[state.season])")
                                .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { flow.sheet = .landscape } label: { Image(systemName:"slider.horizontal.3") }
                            .clearButton().accessibilityLabel("装扮小岛").accessibilityIdentifier("customize")
                        Button { flow.sheet = .help } label: { Image(systemName:"questionmark") }.clearButton().accessibilityLabel("使用说明")
                    }.padding(.top,6).zIndex(1)
                    GeometryReader { area in
                        let w = max(1,min(area.size.width,area.size.height/1.16))
                        IslandScene(state:state,flowers:min(8,count),active:flow.islandVisible,onHit:hit)
                            .frame(width:w,height:w*1.25)
                            .position(x:area.size.width/2,y:min(area.size.height/2,area.size.height-w*0.625))
                    }.padding(.horizontal,-18)
                    VStack(spacing:small ? 8 : 12) {
                        Button { flow.sheet = .place(.chat) } label: {
                            HStack(spacing:12) {
                                Image(systemName:"sparkles").font(.title2).foregroundStyle(.indigo)
                                    .frame(width:44,height:44).background(.white,in:Circle())
                                VStack(alignment:.leading,spacing:4) {
                                    Text("小曜").font(.headline).foregroundStyle(.indigo)
                                    Text(greeting).font(.subheadline.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                                }
                                Spacer(minLength:0)
                                Image(systemName:"chevron.right").font(.footnote.bold()).foregroundStyle(.secondary)
                            }.padding(14).contentShape(Rectangle())
                        }.buttonStyle(.plain).lens(RoundedRectangle(cornerRadius:27)).accessibilityIdentifier("meet")
                        HStack(spacing:8) {
                            shortcut(.photo,"拾色",.blue)
                            shortcut(.price,"报价",.orange)
                            shortcut(.sky,"观星",.indigo)
                        }
                    }
                }.padding(.horizontal,18).padding(.bottom,small ? 6 : 16)
            }.foregroundStyle(Color(swatch:0x183457))
        }
    }
    private func shortcut(_ place: Place,_ label: String,_ color: Color) -> some View {
        Button { flow.sheet = .place(place) } label: {
            Label { Text(label) } icon: { Image(systemName:place.symbol).foregroundStyle(color) }
                .font(.subheadline.bold()).frame(maxWidth:.infinity,minHeight:46).contentShape(Capsule())
        }.buttonStyle(.plain).lens(Capsule()).accessibilityIdentifier("open-\(place.rawValue)")
    }
    var greeting: String {
        if let run = vault.shelf.agenda.active { return "「\(run.title)」还在进行。点灯塔，回到今天。" }
        if let plan = todo.first { return "今天还有 \(todo.count) 件事。先花 \(plan.minutes) 分钟做「\(plan.title)」？" }
        if let favorite = state.favorite { return "要再去一次\(favorite.title)吗？也可以跟我聊聊今天。" }
        return count == 0 ? "试试转动小岛，点小屋，给屋顶换上你拍到的颜色。" : "岛上已经有 \(min(count,8)) 簇花了。今天想拍点什么？"
    }
    func hit(_ index: Int) {
        switch index {
        case 0: flow.sheet = .place(.price)
        case 1: flow.sheet = .place(.photo)
        case 2: flow.cover = nil; flow.tab = 0
        case 3: flow.sheet = .place(.sky)
        default: flow.sheet = .place(.chat)
        }
    }
}

struct Landscape: View {
    @EnvironmentObject var vault: Vault
    @Environment(\.dismiss) var dismiss
    static let seasons = ["晴空","樱花","金秋","初雪"]
    static let decor = ["草坪","花树","风车"]
    var state: Harbor { vault.shelf.harbor }
    var body: some View {
        NavigationStack {
            Form {
                Section("季节") {
                    Picker("季节",selection:Binding(get:{ state.season },set:{ i in vault.decorate { $0.season = i } })) {
                        ForEach(0..<4,id:\.self) { Text(Self.seasons[$0]).tag($0) }
                    }.pickerStyle(.segmented)
                }
                Section("溪边") {
                    Picker("溪边",selection:Binding(get:{ state.garden },set:{ i in vault.decorate { $0.garden = i } })) {
                        ForEach(0..<3,id:\.self) { Text(Self.decor[$0]).tag($0) }
                    }.pickerStyle(.segmented)
                }
                Section("屋顶颜色") {
                    if state.swatches.isEmpty { Text("在拾色相馆选一张照片，把喜欢的颜色带回来。").foregroundStyle(.secondary) }
                    else {
                        LazyVGrid(columns:[GridItem(.adaptive(minimum:44))]) {
                            ForEach(state.swatches,id:\.self) { rgb in
                                Button { vault.decorate { $0.accent = rgb } } label: {
                                    Circle().fill(Color(swatch:rgb)).frame(width:42,height:42)
                                        .overlay { if state.accent == rgb { Image(systemName:"checkmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white,.indigo) } }
                                }.buttonStyle(.plain).accessibilityLabel(String(format:"颜色 %06X",rgb))
                            }
                        }
                        Button("跟随季节") { vault.decorate { $0.accent = -1 } }
                    }
                }
                Section("花园 · \(min(vault.shelf.growth,8)) / 8") {
                    ProgressView(value:Double(min(vault.shelf.growth,8)),total:8)
                    Text("每次完成计划、记录专注、收藏光雕、保存报价或收集新颜色，都会添一簇花。花园随现有记录变化。")
                }
            }.navigationTitle("装扮小岛").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("完成") { dismiss() } }
        }.presentationDetents([.fraction(0.69),.large])
    }
}
