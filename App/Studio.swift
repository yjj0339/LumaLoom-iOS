import SwiftUI

extension View {
    @ViewBuilder func primaryGlass() -> some View {
        if #available(iOS 26, *) { self.buttonStyle(.glassProminent).controlSize(.large).tint(Color(red:0.42,green:0.32,blue:0.98)) }
        else { self.buttonStyle(.borderedProminent).controlSize(.large).tint(.indigo) }
    }
    @ViewBuilder func clearButton() -> some View {
        if #available(iOS 26, *) { self.buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large) }
        else { self.buttonStyle(.bordered).buttonBorderShape(.circle).controlSize(.large) }
    }
    @ViewBuilder func lens<S: Shape>(_ shape: S) -> some View {
        if #available(iOS 26, *) { self.glassEffect(.regular,in:shape) }
        else { self.background(.ultraThinMaterial,in:shape) }
    }
}
struct GlassGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        if #available(iOS 26, *) { GlassEffectContainer(spacing:8) { content() } }
        else { content() }
    }
}
struct Still: View {
    let art: Art
    var ratio: CGFloat = 1
    var width = 360
    @State private var picture: CGImage?
    var body: some View {
        ZStack {
            Color(red:0.975,green:0.979,blue:1)
            if let picture { Image(decorative:picture,scale:1).resizable() }
        }.task(id:Key(art:art,ratio:ratio,width:width)) {
            let source = art, w = width, h = Int(CGFloat(width)/ratio)
            let result = await Task.detached(priority:.utility) { source.raster(w,h) }.value
            if !Task.isCancelled { picture = result }
        }
    }
    private struct Key: Equatable { let art: Art; let ratio: CGFloat; let width: Int }
}

struct LiveArt: View {
    @Binding var art: Art
    @Binding var playing: Bool
    @Binding var panel: Panel?
    var moving: Bool { playing && panel == nil }
    @Binding var phase: Double
    @State private var picture: CGImage?
    @Environment(\.scenePhase) private var scene
    var body: some View {
        GeometryReader { box in
            ZStack {
                Color(red:0.975,green:0.979,blue:1)
                if let picture { Image(decorative:picture,scale:1).resizable() }
            }.task(id:scene) {
                guard scene == .active else { return }
                var last = Date()
                var previous: Art?
                var oldSize = CGSize.zero
                var oldMoving = false
                var targetWidth = 720
                var samples = 0
                var elapsed = 0.0
                while !Task.isCancelled {
                    let now = Date()
                    let size = box.size
                    if moving { phase = (phase + min(0.12,now.timeIntervalSince(last)) * .pi/3).truncatingRemainder(dividingBy:2 * .pi) }
                    last = now
                    var sample = art
                    sample.phase = phase
                    if sample != previous || size != oldSize || moving != oldMoving {
                        let w = moving ? targetWidth : 1120
                        let h = max(16,min(3600,Int(size.height * CGFloat(w) / max(1,size.width))))
                        let snapshot = sample, quality: Int32 = moving ? -1 : 0
                        let result = await Task.detached(priority:.userInitiated) { snapshot.raster(w,h,quality:quality) }.value
                        if Task.isCancelled { return }
                        picture = result
                        if moving {
                            samples += 1
                            elapsed += Date().timeIntervalSince(now)
                            if samples == 12 {
                                if elapsed > 0.48 { targetWidth = max(432,targetWidth-96) }
                                if elapsed < 0.26 { targetWidth = min(864,targetWidth+48) }
                                elapsed = 0
                                samples = 0
                            }
                        }
                        previous = sample
                        oldSize = size
                        oldMoving = moving
                    }
                    let remaining = (moving ? 1.0/30 : 0.04) - Date().timeIntervalSince(now)
                    if remaining > 0 { try? await Task.sleep(for:.seconds(remaining)) }
                }
            }
        }
    }
}

enum Panel: String, Identifiable {
    case library, backup, export, magic, save, help
    var id: String { rawValue }
}
@main struct LoomApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var vault: Vault
    init() {
        #if DEBUG
        if UserDefaults.standard.string(forKey:"preview") != nil {
            _vault = StateObject(wrappedValue:Vault(folder:URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
            return
        }
        #endif
        _vault = StateObject(wrappedValue:Vault())
    }
    var studioPreview: Bool {
        #if DEBUG
        let screen = UserDefaults.standard.string(forKey:"preview") ?? ""
        return ["studio","palette","motion","immersive","library","export","backup","magic","save","help"].contains(screen)
        #else
        return false
        #endif
    }
    var body: some Scene {
        WindowGroup {
            Group {
                if vault.blocked { Recovery(locked:true) }
                else { BookHost(studio:studioPreview) }
            }.environmentObject(vault).preferredColorScheme(.light).environment(\.locale,Locale(identifier:"zh_CN"))
        }
    }
}

struct Studio: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var vault: Vault
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var scene
    @State private var art = Art()
    @State private var phase = 0.0
    @State private var playing = false
    @State private var immersive = false
    @State private var tab = 0
    @State private var panel: Panel?
    @State private var undo: [Art] = []
    @State private var redo: [Art] = []
    @State private var origin: Art?
    @State private var gestureZoom: Double?
    @State private var toast = ""
    @State private var preview = false
    @State private var started = false
    @State private var feedback = 0
    private var frame: Art { var a = art; a.phase = phase; return a }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 700
            ZStack {
                Color(red:0.975,green:0.979,blue:1).ignoresSafeArea()
                LiveArt(art:$art, playing:$playing, panel:$panel, phase:$phase)
                    .frame(width:geo.size.width,height:geo.size.height+150)
                    .offset(y:immersive ? 0 : (compact ? -88 : -112))
                    .allowsHitTesting(false)
                if !immersive {
                    ambient(geo.size).allowsHitTesting(false)
                }
                VStack(spacing:0) {
                    if !immersive { header.padding(.horizontal,19).padding(.top,6) }
                    canvas.overlay(alignment:.topTrailing) {
                        if immersive {
                            Button { full() } label: { Image(systemName:"arrow.down.right.and.arrow.up.left") }
                                .clearButton().accessibilityLabel("返回编辑").padding()
                        }
                    }
                    if !immersive {
                        VStack(spacing:compact ? 10 : 16) {
                            caption
                            controls(compact)
                            footer
                        }.padding(.horizontal,16).padding(.bottom,8)
                    }
                }.frame(width:geo.size.width,height:geo.size.height)
                if !toast.isEmpty {
                    Text(toast).font(.callout.bold()).padding().lens(Capsule()).allowsHitTesting(false)
                }
            }.frame(width:geo.size.width,height:geo.size.height)
        }
        .statusBarHidden(immersive)
        .sensoryFeedback(.selection,trigger:feedback)
        .sheet(item:$panel) { route in
            switch route {
            case .export: ExportView(art:frame)
            case .library: Library { replace($0); panel = nil }
            case .magic: Magic { replace($0); panel = nil }.presentationDetents([.medium,.large])
            case .backup: Recovery(locked:false)
            case .help: Help()
            case .save: SaveView(art:frame) { panel = nil; toast = "已存入作品集" }.presentationDetents([.medium,.large])
            }
        }
        .task(id:toast) {
            if !toast.isEmpty { try? await Task.sleep(for:.seconds(1.7)); if !Task.isCancelled { toast = "" } }
        }
        .onAppear {
            guard !started else { return }
            started = true
            art = vault.shelf.draft
            phase = art.phase
            playing = !reduce
            #if DEBUG
            if let page = UserDefaults.standard.string(forKey:"preview") {
                preview = true; playing = false; art = Art(); phase = 0
                if page == "palette" { tab = 1; art = .preset(0); art.shift = 0.72 }
                if page == "motion" { tab = 2; art = .preset(2) }
                if page == "immersive" { immersive = true; art = .preset(3); art.zoom = 1.15 }
                panel = Panel(rawValue:page)
            }
            #endif
        }
        .onChange(of:reduce) { if reduce { playing = false } }
        .onChange(of:scene) { if scene != .active && !preview { vault.saveDraft(frame) } }
        .task(id:art) {
            try? await Task.sleep(for:.milliseconds(650))
            if !Task.isCancelled && !preview && started { vault.saveDraft(frame) }
        }
        .onChange(of:vault.shelf.draft) { _, value in
            if panel == .backup && !preview { art = value; phase = value.phase; undo = []; redo = [] }
        }
    }

    private func ambient(_ size: CGSize) -> some View {
        let stops = Art.stops[art.palette]
        func tone(_ n: UInt32) -> Color {
            Color(red:Double(n>>16)/255,green:Double((n>>8)&255)/255,blue:Double(n&255)/255)
        }
        return ZStack {
            RadialGradient(colors:[tone(stops[0]).opacity(0.25),.clear],center:UnitPoint(x:0.06,y:0.80),startRadius:0,endRadius:size.width*0.76)
            RadialGradient(colors:[tone(stops[2]).opacity(0.20),.clear],center:UnitPoint(x:0.98,y:0.84),startRadius:0,endRadius:size.width*0.68)
            RadialGradient(colors:[tone(stops[1]).opacity(0.16),.clear],center:UnitPoint(x:0.86,y:0.02),startRadius:0,endRadius:size.width*0.54)
        }.frame(width:size.width,height:size.height+230).animation(.easeInOut(duration:reduce ? 0 : 0.35),value:art.palette)
    }
    private var header: some View {
        HStack(spacing:12) {
            Button { if !preview { vault.saveDraft(frame) }; dismiss() } label: { Image(systemName:"chevron.down") }.clearButton().accessibilityLabel("返回今天")
            Text("创作台").font(.title.bold())
            Spacer()
            GlassGroup {
                HStack(spacing:12) {
                    Button { panel = .library } label: { Image(systemName:"square.stack.3d.up") }.clearButton().accessibilityLabel("作品集")
                    Menu {
                        Button("使用说明",systemImage:"questionmark.circle") { panel = .help }
                        Button("备份与找回",systemImage:"clock.arrow.circlepath") { panel = .backup }
                        Button("重置造型",systemImage:"arrow.counterclockwise") { replace(.preset(art.form)) }
                    } label: { Image(systemName:"ellipsis").frame(width:24,height:24) }.clearButton().accessibilityLabel("更多")
                }
            }
        }
    }
    private var canvas: some View {
        Color.clear.contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:3).onChanged { value in
                if origin == nil { record(); origin = art }
                guard let base = origin else { return }
                art.yaw = (base.yaw + value.translation.width/110).truncatingRemainder(dividingBy:2 * .pi)
                art.tilt = (base.tilt - value.translation.height/110).truncatingRemainder(dividingBy:2 * .pi)
            }.onEnded { _ in origin = nil })
            .simultaneousGesture(MagnifyGesture().onChanged { value in
                if gestureZoom == nil { record(); gestureZoom = art.zoom }
                art.zoom = min(2.5,max(0.4,(gestureZoom ?? 1)*value.magnification))
            }.onEnded { _ in gestureZoom = nil })
            .onTapGesture(count:2) { full() }
            .accessibilityElement().accessibilityLabel("三维光丝，拖动旋转，双指缩放，轻点两下切换全屏")
            .accessibilityAdjustableAction { direction in
                record(); art.yaw = (art.yaw + (direction == .increment ? 0.25 : -0.25)).truncatingRemainder(dividingBy:2 * .pi)
            }
    }
    private var caption: some View {
        HStack(spacing:10) {
            VStack(alignment:.leading,spacing:4) {
                Text(art.name).font(.title2.bold())
                Text(Art.colors[art.palette] + " · 拖动与缩放").font(.caption).foregroundStyle(.primary.opacity(0.70))
            }
            Spacer(minLength:0)
            GlassGroup {
                HStack(spacing:10) {
                    Button { record(); art.surprise(); feedback += 1 } label: { Image(systemName:"dice") }.clearButton().accessibilityLabel("随机变奏")
                    Button { playing.toggle(); if !playing { art.phase = phase } } label: { Image(systemName:playing ? "pause.fill" : "play.fill") }.clearButton().accessibilityLabel(playing ? "暂停" : "播放")
                    Button { full() } label: { Image(systemName:"arrow.up.left.and.arrow.down.right") }.clearButton().accessibilityLabel("全屏")
                }
            }
        }.padding(.horizontal,4)
    }
    private func controls(_ compact: Bool) -> some View {
        VStack(spacing:compact ? 8 : 13) {
            Picker("调整",selection:$tab) {
                Text("造型").tag(0); Text("色彩").tag(1); Text("光效").tag(2)
            }.pickerStyle(.segmented)
            if tab != 2 {
                HStack(spacing:9) {
                    ForEach(0..<6,id:\.self) { i in
                        let selected = (tab == 0 ? art.form : art.palette) == i
                        Button {
                            record()
                            if tab == 0 { art.form = i } else { art.palette = i }
                            feedback += 1
                        } label: {
                            Group {
                                if tab == 0 { Still(art:.preset(i),width:156) }
                                else {
                                    AngularGradient(colors:Art.stops[i].map { n in
                                        Color(red:Double(n>>16)/255,green:Double((n>>8)&255)/255,blue:Double(n&255)/255)
                                    },center:.bottomLeading,startAngle:.degrees(-90),endAngle:.zero)
                                }
                            }.aspectRatio(1,contentMode:.fit).clipShape(Circle())
                                .padding(2).overlay(Circle().stroke(Color.indigo.opacity(selected ? 1 : 0.16),lineWidth:selected ? 2 : 1))
                        }.buttonStyle(.plain).accessibilityLabel(tab == 0 ? Art.forms[i] : Art.colors[i])
                            .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            } else { slider("亮度",\.light,0.2...2) }
            if tab == 0 { slider("起伏",\.fold,0...1) }
            if tab == 1 { slider("色移",\.shift,0...1) }
            if tab == 2 { slider("扭转",\.twist,0...1) }
        }.padding(14).lens(RoundedRectangle(cornerRadius:30,style:.continuous))
    }
    private func slider(_ title: String,_ path: WritableKeyPath<Art,Double>,_ range: ClosedRange<Double>) -> some View {
        HStack(spacing:14) {
            Text(title).font(.subheadline)
            Slider(value:Binding(get:{ art[keyPath:path] },set:{ art[keyPath:path] = $0 }),in:range,onEditingChanged:{ if $0 { record() } })
                .tint(.indigo).accessibilityLabel(title)
            Text("\(Int((art[keyPath:path]*100).rounded()))").monospacedDigit().font(.caption).frame(width:30)
        }
    }
    private var footer: some View {
        HStack(spacing:10) {
            HStack(spacing:0) {
                Button { if let v = undo.popLast() { redo.append(frame); art = v; phase = v.phase } } label: { Image(systemName:"arrow.uturn.backward").frame(width:43,height:46) }.disabled(undo.isEmpty).accessibilityLabel("撤销")
                Button { if let v = redo.popLast() { undo.append(frame); art = v; phase = v.phase } } label: { Image(systemName:"arrow.uturn.forward").frame(width:43,height:46) }.disabled(redo.isEmpty).accessibilityLabel("重做")
            }.buttonStyle(.plain).lens(Capsule())
            Button { panel = .magic } label: { Image(systemName:"wand.and.stars") }.clearButton().accessibilityLabel("文字灵感")
            Spacer(minLength:0)
            Button { panel = .save } label: { Image(systemName:"bookmark") }.clearButton().accessibilityLabel("收藏作品")
            Button { panel = .export } label: { Label("导出",systemImage:"square.and.arrow.up").font(.headline) }.primaryGlass()
        }
    }
    private func full() { withAnimation(reduce ? nil : .snappy) { immersive.toggle() } }
    private func record() {
        if undo.count >= 60 { undo.removeFirst() }
        undo.append(frame); redo = []
    }
    private func replace(_ value: Art) { record(); art = value; phase = value.phase; feedback += 1 }
}


