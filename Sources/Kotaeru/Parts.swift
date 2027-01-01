import SwiftUI

extension Color {
    static let wall = Color(red: 0.953, green: 0.643, blue: 0.404)
    static let ink = Color(red: 0.169, green: 0.078, blue: 0.047)
    static let cream = Color(red: 1, green: 0.957, blue: 0.902)
    static let wood = Color(red: 0.478, green: 0.227, blue: 0.11)
    static let go = Color(red: 0.039, green: 0.42, blue: 0.231)
    static let phone = Color(red: 0.09, green: 0.29, blue: 0.55)
}

struct Press: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? 0.97 : 1).opacity(c.isPressed ? 0.8 : 1)
    }
}

struct BigLabel: View {
    let title: String
    var icon: String? = nil
    var fill = Color.cream
    var ink = Color.ink
    var size: CGFloat = 28
    var height: CGFloat = 84
    /// 白い所に置くときの、ふち
    var edge = false
    var body: some View {
        HStack(spacing: 12) {
            if let icon { Image(systemName: icon).accessibilityHidden(true) }
            Text(title).lineLimit(2).minimumScaleFactor(0.6)
        }
        .font(.system(size: size, weight: .heavy))
        .multilineTextAlignment(.center)
        .foregroundColor(ink)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: height)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(fill))
        .overlay { if edge { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.wood.opacity(0.45), lineWidth: 2) } }
        .contentShape(Rectangle())
    }
}

/// 話している間、口が動く絵
struct Face: View {
    var talking = false
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.17)) { t in
            Image(talking && Int(t.date.timeIntervalSinceReferenceDate / 0.17) % 2 == 0 ? "FaceB" : "FaceA").resizable().scaledToFit()
        }
        .accessibilityHidden(true)
    }
}

/// 木の写真立て
struct Frame: View {
    let photo: UIImage?
    var body: some View {
        Color.clear.aspectRatio(1, contentMode: .fit)
            .overlay { if let photo { Image(uiImage: photo).resizable().scaledToFill() } else { Face() } }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .padding(13)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.wood).shadow(color: .black.opacity(0.28), radius: 0, x: 0, y: 8))
            .accessibilityHidden(true)
    }
}

/// たて向きは上下、よこ向きは左右に並べる
struct Split<A: View, B: View>: View {
    @ViewBuilder let a: A
    @ViewBuilder let b: B
    var body: some View {
        GeometryReader { g in
            if g.size.width > g.size.height {
                HStack(spacing: 24) { a.frame(width: g.size.width * 0.4); b.frame(maxWidth: .infinity) }.frame(maxHeight: .infinity)
            } else {
                VStack(spacing: 14) { a.frame(maxHeight: .infinity); b }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
    }
}
