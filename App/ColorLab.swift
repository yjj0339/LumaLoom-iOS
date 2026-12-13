import SwiftUI
import PhotosUI
import Vision
import AVFoundation

enum Pigments {
    static func thumbnail(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData,nil) else { return nil }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                       kCGImageSourceThumbnailMaxPixelSize:2400,
                       kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source,0,options)
    }
    static func colors(_ image: CGImage) -> [Int] {
        let n = 64
        guard let ctx = CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:n*4,
                                  space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let bytes = ctx.data?.assumingMemoryBound(to:UInt8.self) else { return [] }
        ctx.interpolationQuality = .medium
        ctx.setFillColor(gray:1,alpha:1)
        ctx.fill(CGRect(x:0,y:0,width:n,height:n))
        ctx.draw(image,in:CGRect(x:0,y:0,width:n,height:n))
        typealias RGB = SIMD3<Double>
        func gap(_ lhs: RGB,_ rhs: RGB) -> Double {
            let delta = lhs-rhs
            return (delta*delta).sum()
        }
        var samples = [RGB]()
        for k in stride(from:0,to:n*n*4,by:4) {
            samples.append(RGB(Double(bytes[k]),Double(bytes[k+1]),Double(bytes[k+2])))
        }
        var centers = [samples[n*n/2]], nearest = [Double](repeating:.infinity,count:samples.count)
        while centers.count < 5 {
            let newest = centers.last!
            for i in samples.indices { nearest[i] = min(nearest[i],gap(samples[i],newest)) }
            guard let i = nearest.indices.max(by:{ nearest[$0] < nearest[$1] }), nearest[i] > 81 else { break }
            centers.append(samples[i])
        }
        var counts = [Int]()
        for _ in 0..<9 {
            var sums = [RGB](repeating:.zero,count:centers.count)
            counts = [Int](repeating:0,count:centers.count)
            for sample in samples {
                var closest = 0, best = Double.infinity
                for i in centers.indices {
                    let d = gap(sample,centers[i])
                    if d < best { best = d; closest = i }
                }
                sums[closest] += sample
                counts[closest] += 1
            }
            for i in centers.indices where counts[i] > 0 { centers[i] = sums[i]/Double(counts[i]) }
        }
        return centers.indices.sorted { counts[$0] > counts[$1] }.map { i in
            let c = centers[i]
            return (Int(c.x.rounded()) << 16) | (Int(c.y.rounded()) << 8) | Int(c.z.rounded())
        }
    }
    static func read(_ image: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["zh-Hans","en-US"]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage:image,options:[:]).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator:"\n")
    }
}

struct Capture: UIViewControllerRepresentable {
    let done: (UIImage?) -> Void
    func makeCoordinator() -> Delegate { Delegate(done) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController,context: Context) {}
    final class Delegate: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void
        init(_ done: @escaping (UIImage?) -> Void) { self.done = done }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
        func imagePickerController(_ picker: UIImagePickerController,didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey:Any]) {
            done(info[.originalImage] as? UIImage)
        }
    }
}

struct PrintCard: View {
    let image: CGImage
    let swatches: [Int]
    let title: String
    var body: some View {
        VStack(spacing:12) {
            Image(decorative:image,scale:1).resizable().scaledToFit()
                .frame(maxWidth:.infinity,maxHeight:315)
            HStack(spacing:0) {
                ForEach(swatches.indices,id:\.self) { i in Color(swatch:swatches[i]) }
            }.frame(height:26).clipShape(Capsule())
            HStack {
                Text(title.isEmpty ? "光的收藏" : title).font(.headline).lineLimit(2)
                Spacer()
                Image(systemName:"camera.aperture").foregroundStyle(.secondary)
            }
        }.foregroundStyle(Color(swatch:0x243550)).padding(16).background(.white)
    }
}

struct ColorLab: View {
    @EnvironmentObject var vault: Vault
    @State private var selected: PhotosPickerItem?
    @State private var photo: CGImage?
    @State private var sample = true
    @State private var title = "光的收藏"
    @State private var colors = [Int]()
    @State private var index = 0
    @State private var words = ""
    @State private var camera = false
    @State private var alert: String?
    @State private var busy = false
    @State private var reading = false
    private struct Card: Identifiable {
        var id = UUID()
        let image: UIImage
    }
    @State private var card: Card?
    @State private var copied = false
    @State private var token = UUID()
    @FocusState private var editing: Bool
    var caption: String { String(title.prefix(36)) }
    var body: some View {
        ScrollView {
            VStack(spacing:16) {
                HStack {
                    PhotosPicker(selection:$selected,matching:.images) {
                        Label("选照片",systemImage:"photo").frame(maxWidth:.infinity)
                    }.primaryGlass()
                    Button { openCamera() } label: {
                        Label("拍一张",systemImage:"camera").frame(maxWidth:.infinity)
                    }.buttonStyle(.bordered).controlSize(.large)
                }.disabled(busy || reading)
                if let photo, !busy {
                    ZStack(alignment:.topLeading) {
                        Image(decorative:photo,scale:1).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:282)
                        if sample { Text("示例光雕").font(.caption).padding(9).lens(Capsule()).padding(10) }
                    }.background(.white).clipShape(RoundedRectangle(cornerRadius:26))
                    if colors.indices.contains(index) { palette }
                    VStack(spacing:14) {
                        TextField("作品标题",text:$title).font(.headline).focused($editing)
                            .onChange(of:title) { title = caption }
                        HStack(spacing:12) {
                            Button {
                                makeCard(photo)
                            } label: { Label("做作品卡",systemImage:"rectangle.portrait").frame(maxWidth:.infinity) }
                            .accessibilityIdentifier("make-card")
                            Button { recognize(photo) } label: {
                                Label(reading ? "识别中" : "识别文字",systemImage:"text.viewfinder").frame(maxWidth:.infinity)
                            }.disabled(reading)
                        }.font(.subheadline.bold()).buttonStyle(.bordered).controlSize(.large)
                    }.paper()
                    if !words.isEmpty {
                        VStack(alignment:.leading,spacing:14) {
                            HStack {
                                Text("图片中的文字").font(.headline)
                                Spacer()
                                Button(copied ? "已复制" : "复制") { UIPasteboard.general.string = words; copied = true }
                            }
                            TextField("识别内容",text:$words,axis:.vertical).lineLimit(2...10).focused($editing)
                                .onChange(of:words) { copied = false }
                            SendToPlan(title:String(words.prefix(50)),detail:String(words.prefix(1000)),field:.life,label:"取前 50 字加入今天")
                            if words.count > 1000 { Text("计划备注最多保留前 1000 字。").font(.caption) }
                        }.paper()
                    }
                } else if busy { ProgressView("正在取色") }
                Text("图片只在这次打开时使用。选中的颜色会保存在小岛，作品卡请自行分享或存入照片。")
                    .font(.footnote).foregroundStyle(.secondary)
            }.padding(18)
        }.scrollDismissesKeyboard(.interactively)
        .task {
            if photo == nil && !busy { load(nil,example:true) }
        }
        .onChange(of:selected) { _, item in
            guard let item else { return }
            busy = true
            Task {
                let data = try? await item.loadTransferable(type:Data.self)
                selected = nil
                load(data)
            }
        }
        .fullScreenCover(isPresented:$camera) {
            Capture { image in
                camera = false
                if let image { load(image.jpegData(compressionQuality:0.96)) }
            }.ignoresSafeArea()
        }
        .sheet(item:$card) { item in
                NavigationStack {
                    ScrollView {
                        Image(uiImage:item.image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius:22)).padding()
                        ShareLink(item:Image(uiImage:item.image),preview:SharePreview("作品卡",image:Image(uiImage:item.image))) {
                            Label("保存或分享",systemImage:"square.and.arrow.up").frame(maxWidth:.infinity)
                        }.primaryGlass().padding(.horizontal).accessibilityIdentifier("share-card")
                    }.navigationTitle("作品卡").background { Dawn() }
                        .toolbar { Button("完成") { card = nil } }
                }
        }
        .alert("拾色相馆",isPresented:Binding(get:{alert != nil},set:{ if !$0 { alert = nil } })) {
            Button("好") {}
        } message: { Text(alert ?? "") }
    }
    var palette: some View {
        let rgb = colors[index]
        let used = vault.shelf.harbor.accent == rgb
        return VStack(spacing:14) {
            HStack(spacing:8) {
                ForEach(colors.indices,id:\.self) { i in
                    Button { index = i } label: {
                        RoundedRectangle(cornerRadius:15).fill(Color(swatch:colors[i])).frame(height:55)
                            .overlay { if i == index { Image(systemName:"checkmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white,.indigo).font(.title3) } }
                    }.buttonStyle(.plain).accessibilityLabel(String(format:"颜色 %06X",colors[i]))
                }
            }
            HStack {
                Button { UIPasteboard.general.string = String(format:"#%06X",rgb); alert = "已复制颜色编号。" } label: {
                    Label(String(format:"#%06X",rgb),systemImage:"doc.on.doc").font(.subheadline.monospaced())
                }
                Spacer()
                Button(used ? "已带回小岛" : "带回小岛") { vault.decorate { $0.collect(rgb) } }
                    .buttonStyle(.borderedProminent).disabled(used).accessibilityIdentifier("collect")
            }
        }.paper()
    }
    @MainActor func makeCard(_ image: CGImage) {
        let renderer = ImageRenderer(content:PrintCard(image:image,swatches:colors,title:caption)
            .frame(width:390).environment(\.colorScheme,.light))
        renderer.scale = 3
        if let output = renderer.uiImage { card = Card(image:output) }
        else { alert = "暂时无法制卡，请重试。" }
    }
    func openCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else { alert = "相机不可用，请从照片中选择。"; return }
        Task {
            if await AVCaptureDevice.requestAccess(for:.video) { camera = true }
            else { alert = "请在系统设置里允许织光使用相机，也可以直接选照片。" }
        }
    }
    func load(_ data: Data?,example: Bool = false) {
        busy = true
        let id = UUID()
        token = id
        Task {
            let pair = await Task.detached(priority:.userInitiated) { () -> (CGImage,[Int])? in
                guard let img = example ? Art.preset(0).raster(1050,780) : data.flatMap(Pigments.thumbnail) else { return nil }
                return (img,Pigments.colors(img))
            }.value
            guard id == token else { return }
            busy = false
            guard let pair else { alert = "图片读取失败，请换一张再试。"; return }
            photo = pair.0; colors = pair.1; words = ""; sample = example
            index = colors.firstIndex { n in
                let c = [n>>16,(n>>8)&255,n&255]
                return (c.max() ?? 0)-(c.min() ?? 0)>50
            } ?? 0
            #if DEBUG
            if example && UserDefaults.standard.string(forKey:"preview") == "postcard" {
                try? await Task.sleep(for:.milliseconds(600))
                makeCard(pair.0)
            }
            #endif
        }
    }
    func recognize(_ image: CGImage) {
        reading = true
        Task {
            defer { reading = false }
            do {
                words = try await Task.detached(priority:.userInitiated) { try Pigments.read(image) }.value
                if words.isEmpty { alert = "没找到清晰的文字。可以换一张有文字的图片。" }
                else { alert = "识别完成，在下方可以校对、复制或加入计划。" }
            } catch { alert = "识别未完成，请换一张图片重试。" }
        }
    }
}
