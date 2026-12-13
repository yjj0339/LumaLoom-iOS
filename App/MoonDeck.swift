import SwiftUI

struct Lunation {
    // https://eclipse.gsfc.nasa.gov/phase/phases1901.html
    // https://eclipse.gsfc.nasa.gov/phase/phasecat.html
    static let start = Date(timeIntervalSince1970:947182440)
    static let period = 29.530588
    let phase: Double
    init(_ instant: Date) {
        let cycles = instant.timeIntervalSince(Self.start)/(86400*Self.period)
        phase = cycles-floor(cycles)
    }
    var lit: Double { (1-cos(2 * .pi*phase))*0.5 }
    var label: String {
        ["新月","蛾眉月","上弦月","盈凸月","满月","亏凸月","下弦月","残月"][Int((phase*8).rounded())%8]
    }
    var idea: (String,String) {
        if lit < 0.18 { return ("拍一张星空剪影","找一段清晰的屋脊或树梢当作前景。把手机固定好，试试夜间模式，给星空多留些位置。") }
        if lit > 0.83 { return ("把月亮装进城市","试着用长焦让月亮和远处的楼顶同框。点月面测光，再轻轻下调曝光，让明亮的边缘留住细节。") }
        return ("寻找月面的明暗线","试试把亮面放在画面一侧，留出大片天空。用长焦观察光影交界处，寻找环形山的阴影。")
    }
}

struct MoonDisk: View {
    let phase: Double
    var body: some View {
        Canvas { ctx,size in
            let r = size.width/2
            let center = CGPoint(x:r,y:r)
            let disk = Path(ellipseIn:CGRect(origin:.zero,size:size))
            ctx.fill(disk,with:.radialGradient(Gradient(colors:[Color(swatch:0x9294df),Color(swatch:0x6165b2)]),
                                              center:CGPoint(x:r*0.55,y:r*0.5),startRadius:0,endRadius:r*1.52))
            var light = Path()
            let scale = cos(phase*2 * .pi), side: Double = phase < 0.5 ? 1 : -1
            for i in 0...240 {
                let t = Double(i) * .pi/120
                let x = side * abs(sin(t)) * (i > 120 ? scale : 1)
                let p = CGPoint(x:r*(1+CGFloat(x)),y:r*(1-CGFloat(cos(t))))
                if i == 0 { light.move(to:p) } else { light.addLine(to:p) }
            }
            light.closeSubpath()
            ctx.fill(light,with:.radialGradient(Gradient(colors:[.white,Color(swatch:0xffefc5),Color(swatch:0xffc898)]),
                                                center:center,startRadius:0,endRadius:r*1.4))
            ctx.clip(to:disk)
            for i in 1...95 {
                let a = CGFloat(i)*2.4, distance = sqrt(CGFloat(i)/95)*r
                let x = center.x + cos(a)*distance, y = center.y + sin(a)*distance
                let radius = r*(i%9 == 0 ? 0.16 : CGFloat(i%6+1)*0.013)
                let width = radius*(1-distance/r*0.65)
                var crater = Path(ellipseIn:CGRect(x:-width,y:-radius,width:width*2,height:radius*2))
                crater = crater.applying(CGAffineTransform(translationX:x,y:y).rotated(by:a))
                ctx.fill(crater,with:.color(.indigo.opacity(0.10)))
                ctx.stroke(crater,with:.color(.white.opacity(0.18)),lineWidth:0.9)
            }
        }.aspectRatio(1,contentMode:.fit).accessibilityHidden(true)
    }
}

struct MoonDeck: View {
    @EnvironmentObject var flow: Flow
    @State private var offset = 0
    var date: Date { Day.add(offset,flow.today) }
    func moon(_ date: Date) -> Lunation {
        Lunation(Day.cal.date(bySettingHour:20,minute:0,second:0,of:date) ?? date)
    }
    var body: some View {
        let m = moon(date)
        ScrollView {
            VStack(spacing:18) {
                Text("\(Day.label(date))  星期\(Day.weekday(date))  ·  晚上 8 点").font(.subheadline.weight(.medium))
                ZStack {
                    ForEach(0..<12,id:\.self) { i in
                        Image(systemName:i%3 == 0 ? "sparkle" : "circle.fill")
                            .font(.system(size:i%3 == 0 ? 17 : 5))
                            .foregroundStyle(i%2 == 0 ? .orange : .indigo).opacity(0.48)
                            .offset(x:CGFloat(cos(Double(i)*0.52)*145),y:CGFloat(sin(Double(i)*0.52)*79))
                    }
                    Ellipse().stroke(.indigo.opacity(0.22),lineWidth:1).frame(width:300,height:110).rotationEffect(.degrees(-21))
                    MoonDisk(phase:m.phase).frame(width:172,height:172).shadow(color:.indigo.opacity(0.24),radius:24,y:12)
                }.padding(.vertical,8)
                Text("\(m.label)  ·  约 \(Int((m.lit*100).rounded()))% 受光").font(.title3.bold())
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack(spacing:8) {
                        ForEach(0...30,id:\.self) { i in
                            let d = Day.add(i,flow.today)
                            Button { offset = i } label: {
                                VStack(spacing:8) {
                                    MoonDisk(phase:moon(d).phase).frame(width:30,height:30)
                                    Text(i == 0 ? "今天" : "\(Day.cal.component(.day,from:d))日").font(.caption.bold())
                                }.frame(width:52,height:78)
                                    .background(i == offset ? Color.indigo.opacity(0.16) : .white.opacity(0.72),in:RoundedRectangle(cornerRadius:20))
                            }.accessibilityLabel("\(Day.label(d))，\(moon(d).label)")
                        }
                    }.padding(.horizontal,18)
                }
                VStack(alignment:.leading,spacing:10) {
                    Label(m.idea.0,systemImage:"camera.aperture").font(.headline)
                    Text(m.idea.1).font(.subheadline).lineSpacing(4)
                    SendToPlan(title:m.idea.0,detail:"\(m.label) · \(m.idea.1)",date:date,minutes:20,label:offset == 0 ? "加入今天" : "加入\(Day.label(date))计划")
                }.paper().padding(.horizontal,18)
                Text("采用平均朔望月估算，图中亮面朝向仅为示意。实际能否看到月亮，还要看当地月出时间和天气。")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal,22)
            }.padding(.vertical,18)
        }
    }
}
