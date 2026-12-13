import SwiftUI
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

enum Output: Int, CaseIterable {
    case wallpaper, square, movie
    var title: String { ["手机壁纸","方形大图","循环短片"][rawValue] }
    var size: String { ["1800 × 3840","3072 × 3072","1080 × 1920 · 6 秒"][rawValue] }
    var ratio: CGFloat { [1800.0/3840,1,9.0/16][rawValue] }
}
enum StudioExport {
    enum Failure: Error { case failed }
    static func make(_ art: Art, _ kind: Output, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let folder = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("织光·" + art.name + (kind == .movie ? ".mp4" : ".png"))
        if kind == .movie {
            try await movie(art, url, progress: progress)
        } else {
            let square = kind == .square
            guard let image = art.raster(square ? 3072 : 1800,square ? 3072 : 3840,quality:1),
                  let sink = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
            else { throw Failure.failed }
            CGImageDestinationAddImage(sink,image,nil)
            guard CGImageDestinationFinalize(sink) else { throw Failure.failed }
        }
        return url
    }
    static func movie(_ art: Art, _ url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let w = 1080, h = 1920, frames = 144
        let writer = try AVAssetWriter(outputURL:url, fileType:.mp4)
        let input = AVAssetWriterInput(mediaType:.video,outputSettings:[
            AVVideoCodecKey:AVVideoCodecType.h264, AVVideoWidthKey:w, AVVideoHeightKey:h,
            AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:14_000_000]])
        let adapter = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String:w, kCVPixelBufferHeightKey as String:h,
            kCVPixelBufferBytesPerRowAlignmentKey as String:64])
        guard writer.canAdd(input) else { throw Failure.failed }
        writer.add(input)
        guard writer.startWriting() else { throw Failure.failed }
        writer.startSession(atSourceTime:.zero)
        defer { if writer.status == .writing { writer.cancelWriting() } }
        guard let pool = adapter.pixelBufferPool else { throw Failure.failed }
        for i in 0..<frames {
            try Task.checkCancellation()
            let deadline = Date().addingTimeInterval(30)
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing, Date()<deadline else { throw Failure.failed }
                try await Task.sleep(for:.milliseconds(10))
            }
            try autoreleasepool {
                var ref: CVPixelBuffer?
                guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&ref) == kCVReturnSuccess, let buffer = ref,
                      CVPixelBufferLockBaseAddress(buffer,[]) == kCVReturnSuccess else { throw Failure.failed }
                let row = CVPixelBufferGetBytesPerRow(buffer)
                let bytes = CVPixelBufferGetBaseAddress(buffer)!
                var frame = art
                frame.phase = (art.phase + 2 * .pi * Double(i)/Double(frames)).truncatingRemainder(dividingBy:2 * .pi)
                guard let data = frame.raster(w,h)?.dataProvider?.data, let src = CFDataGetBytePtr(data) else {
                    CVPixelBufferUnlockBaseAddress(buffer,[])
                    throw Failure.failed
                }
                withExtendedLifetime(data) {
                    for y in 0..<h { memcpy(bytes.advanced(by:y*row),src.advanced(by:y*w*4),w*4) }
                }
                CVPixelBufferUnlockBaseAddress(buffer,[])
                guard adapter.append(buffer, withPresentationTime:CMTime(value:Int64(i), timescale:24)) else { throw Failure.failed }
            }
            progress(Double(i+1)/Double(frames))
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw Failure.failed }
    }
}

struct ExportView: View {
    let art: Art
    @State private var kind = Output.wallpaper
    @State private var file: URL?
    @State private var busy = false
    @State private var failed = false
    @State private var percent = 0.0
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing:18) {
                Still(art:art, ratio:kind.ratio, width:640)
                    .aspectRatio(kind.ratio,contentMode:.fit)
                    .clipShape(RoundedRectangle(cornerRadius:24))
                    .overlay(RoundedRectangle(cornerRadius:24).stroke(.indigo.opacity(0.13)))
                    .padding(.vertical,6)
                Picker("格式",selection:$kind) {
                    ForEach(Output.allCases,id:\.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).disabled(busy)
                Text(kind.size).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                if failed { Text("没能导出，请检查剩余空间后重试。").foregroundStyle(.orange) }
                if let file {
                    ShareLink(item:file) { Label("保存或分享",systemImage:"square.and.arrow.up").frame(maxWidth:.infinity) }
                        .primaryGlass()
                } else if busy {
                    if kind == .movie { ProgressView(value:percent) { Text("正在绘制第 \(Int(percent*144)) 帧，共 144 帧") } }
                    else { ProgressView("正在绘制高清图") }
                } else {
                    Button { busy = true } label: { Text("生成" + kind.title).frame(maxWidth:.infinity) }.primaryGlass()
                }
            }
            .padding(24).navigationTitle("导出作品").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(busy ? "取消" : "完成") { dismiss() } }
            .onChange(of:kind) { file = nil; failed = false }
            .task(id:busy) {
                guard busy else { return }
                percent = 0
                failed = false
                do {
                    file = try await StudioExport.make(art,kind) { value in
                        Task { @MainActor in percent = value }
                    }
                } catch { failed = true }
                busy = false
            }
            .onDisappear { if let file { try? FileManager.default.removeItem(at:file) } }
        }
    }
}
