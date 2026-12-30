import SwiftUI

/// 「|」の所でだけ折り返す日本語の文。単語の途中で切れると読みにくいため
struct Phrase: View {
    let raw: String
    init(_ raw: String) { self.raw = raw }
    var plain: String { raw.replacingOccurrences(of: "|", with: "") }
    var body: some View {
        Text(raw.split(separator: "|").map { $0.map(String.init).joined(separator: "\u{2060}") }.joined(separator: "\u{200B}"))
            .accessibilityLabel(plain)
    }
}

/// 「止まれ」の標識と同じ、逆三角形
struct SignShape: Shape {
    func path(in r: CGRect) -> Path {
        let c = min(r.width, r.height) * 0.09
        let a = CGPoint(x: r.minX, y: r.minY), b = CGPoint(x: r.maxX, y: r.minY), d = CGPoint(x: r.midX, y: r.maxY)
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addArc(tangent1End: b, tangent2End: d, radius: c)
        p.addArc(tangent1End: d, tangent2End: a, radius: c)
        p.addArc(tangent1End: a, tangent2End: b, radius: c)
        p.closeSubpath()
        return p
    }
}

struct SignView: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .top) {
                SignShape().fill(.white)
                SignShape().fill(Color.signRed).padding(.horizontal, w * 0.055).padding(.top, w * 0.032).padding(.bottom, w * 0.07)
                VStack(spacing: w * 0.005) {
                    Text("お金の話が").font(.system(size: w * 0.115, weight: .black))
                    Text("来た！").font(.system(size: w * 0.165, weight: .black))
                    Text("押す").font(.system(size: w * 0.085, weight: .black))
                }
                .foregroundColor(.white)
                .fixedSize()
                .padding(.top, w * 0.085)
            }
        }
        .aspectRatio(1.12, contentMode: .fit)
    }
}

struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.offset(y: configuration.isPressed ? 4 : 0).opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct BigLabel: View {
    let title: String
    var small: String? = nil
    var fill = Color.white
    var ink = Color.ink
    var size: CGFloat = 27
    var height: CGFloat = 76
    var body: some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: size, weight: .black)).lineLimit(2).minimumScaleFactor(0.6)
            if let small { Text(small).font(.system(size: 17, weight: .medium)) }
        }
        .multilineTextAlignment(.center)
        .foregroundColor(ink)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: height)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(fill))
        .contentShape(Rectangle())
    }
}

struct PracticeBand: View {
    var body: some View {
        Text("いまは練習です。電話はかかりません")
            .font(.system(size: 18, weight: .black))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0, green: 0.31, blue: 0.6)))
    }
}
