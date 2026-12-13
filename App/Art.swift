import SwiftUI
import FoundationModels

struct Art: Codable, Equatable, Sendable {
    static let forms = ["星芒花", "潮汐结", "流金幕", "螺旋星云", "森之眼", "双生蝶"]
    static let colors = ["霓虹", "冰海", "熔金", "鸢尾", "青萤", "月白"]
    static let stops: [[UInt32]] = [
        [0x5924ff,0x09ceff,0xff357e,0xffab35], [0x143cca,0x04ffd5,0x8881ff,0xf3eaff],
        [0xb30924,0xff4301,0xffbe31,0xffedbb], [0x4519c9,0xb52eff,0xff4597,0xffb49a],
        [0x00686a,0x02db80,0xbdff8e,0xffc649], [0x36476d,0x8196bc,0xecfbff,0xffbf72]
    ]
    var form = 1, palette = 0, seed = 17
    var yaw = -0.16, tilt = 0.28, zoom = 0.93, fold = 0.6, twist = 0.59, light = 1.15
    var phase = 0.0
    var chroma: Double? = nil
    var shift: Double {
        get { chroma ?? 0.5 }
        set { chroma = newValue }
    }
    var name: String { Self.forms[form] }
    var valid: Bool {
        (0..<6).contains(form) && (0..<6).contains(palette) && (0...99999).contains(seed)
        && (0...1).contains(shift) && (0...1).contains(fold) && (0...1).contains(twist) && (0.4...2.5).contains(zoom)
        && (0.2...2).contains(light) && abs(yaw) <= 7 && abs(tilt) <= 7 && abs(phase) <= 7
    }
    static func preset(_ i: Int) -> Self {
        if i == 1 { return Art() }
        return Art(form:i, palette:[3,0,2,1,4,5][i], seed:17+i, yaw:0, tilt:0.29, zoom:0.92, fold:0.55, twist:0.53)
    }
    mutating func surprise() {
        form = Int.random(in:0..<6)
        palette = Int.random(in:0..<6)
        seed = Int.random(in:1...99999)
        yaw = Double.random(in:-0.75...0.75)
        tilt = Double.random(in:-0.8...0.8)
        fold = Double.random(in:0...1)
        twist = Double.random(in:0...1)
        zoom = 0.94
    }
    func raster(_ w: Int, _ h: Int, quality: Int32 = 0) -> CGImage? {
        guard valid, w >= 16, h >= 16, w <= 4096, h <= 4096 else { return nil }
        var data = Data(count:w*h*4)
        data.withUnsafeMutableBytes { (ptr: UnsafeMutableRawBufferPointer) in
            weave(ptr.bindMemory(to: UInt8.self).baseAddress, Int32(w), Int32(h), Int32(form), Int32(palette),
                  Float(phase), Float(yaw), Float(tilt), Float(zoom), Float(fold), Float(twist), Float(light), Float(shift), Int32(seed), quality)
        }
        guard let provider = CGDataProvider(data:data as CFData) else { return nil }
        return CGImage(width:w, height:h, bitsPerComponent:8, bitsPerPixel:32, bytesPerRow:w*4,
                       space:CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo:[.byteOrder32Little,CGBitmapInfo(rawValue:CGImageAlphaInfo.noneSkipFirst.rawValue)],
                       provider:provider, decode:nil, shouldInterpolate:true, intent:.defaultIntent)
    }
}

@available(iOS 26.0, *)
@Generable
struct Design {
    @Guide(description: "形状编号，0 花，1 绳结，2 帷幕，3 星云，4 球体，5 蝴蝶", .range(0...5))
    var form: Int
    @Guide(description: "颜色编号，0 多彩霓虹，1 冰蓝，2 金红，3 紫粉，4 青绿，5 银白", .range(0...5))
    var palette: Int
    @Guide(description: "起伏幅度，越平静越小", .range(0...100))
    var fold: Int
    @Guide(description: "扭转程度", .range(0...100))
    var twist: Int
}

enum Inspiration {
    static var available: Bool { AI.available }
    static func compose(_ text: String) async throws -> Art {
        if #available(iOS 26.0,*), AI.chain(.chat).first == .apple {
            let session = LanguageModelSession(instructions:"根据描述给光丝艺术品选择造型、色彩和曲线参数。")
            if let d = try? await session.respond(to:text,generating:Design.self).content {
                return Art(form:d.form,palette:d.palette,fold:Double(d.fold)/100,twist:Double(d.twist)/100)
            }
        }
        if let (raw,_) = await AI.complete(.chat,system:"为描述选择一种形状和一种颜色。形状只选花、结、浪、星云、球、蝶。颜色只选彩、蓝、金、紫、绿、银。仅输出颜色和形状这两个词。",prompt:text,maxTokens:100) {
            return rules(raw)
        }
        return rules(text)
    }
    static func rules(_ text: String) -> Art {
        func match(_ groups: [String], _ fallback: Int) -> Int {
            groups.firstIndex { group in group.contains { text.contains($0) } } ?? fallback
        }
        let code = text.utf8.reduce(17) { ($0 * 31 + Int($1)) % 99999 }
        var art = Art.preset(match(["花瓣","结环","浪幕帘","星云旋","球眼","蝶翼"], code%6))
        art.palette = match(["虹彩","蓝冰海","金红火橙","紫粉","绿森萤","白银雪"], (code/6)%6)
        art.seed = code
        art.fold = text.contains("静") ? 0.15 : Double(code%101)/100
        art.twist = Double((code/101)%101)/100
        return art
    }
}
