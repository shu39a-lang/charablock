import SwiftUI
import UIKit

/// 固定電話のそばに貼る紙(A4)
struct PosterView: View {
    let members: [Member]
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                Text("お金の話が来たら").font(.system(size: 56, weight: .black))
                Text("待って！").font(.system(size: 128, weight: .black))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity).frame(height: 285)
            .background(Color.signRed)
            VStack(alignment: .leading, spacing: 20) {
                row("1", "電話を切る")
                row("2", "iPhoneの赤いボタンを押す")
                row("3", "家族に電話する")
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(members.enumerated()), id: \.offset) { _, m in
                        HStack {
                            Text(m.label).font(.system(size: 27, weight: .bold))
                            Spacer()
                            Text(m.phone).font(.system(size: 33, weight: .black)).monospacedDigit()
                        }
                        .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    if members.isEmpty { Text("電話番号：").font(.system(size: 30, weight: .bold)).padding(.bottom, 40) }
                }
                .padding(18)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.ink, lineWidth: 4))
                Spacer(minLength: 0)
                Text("警察への相談は #9110　急ぐときは 110").font(.system(size: 24, weight: .bold))
            }
            .foregroundColor(.ink)
            .padding(30)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.white)
        }
        .frame(width: 595, height: 842)
        .background(Color.white)
    }
    private func row(_ n: String, _ t: String) -> some View {
        HStack(spacing: 14) {
            Text(n).font(.system(size: 32, weight: .black)).foregroundColor(.white)
                .frame(width: 54, height: 54).background(Circle().fill(Color.signRed))
            Text(t).font(.system(size: 36, weight: .black)).lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    @MainActor static func pdf(_ members: [Member]) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("電話のそばに貼る紙.pdf")
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let c = CGContext(url as CFURL, mediaBox: &box, nil) else { return nil }
        ImageRenderer(content: PosterView(members: members)).render { _, draw in
            c.beginPDFPage(nil)
            draw(c)
            c.endPDFPage()
        }
        c.closePDF()
        return url
    }

    @MainActor static func printOut(_ members: [Member]) {
        guard let url = pdf(members) else { return }
        let p = UIPrintInteractionController.shared
        p.printingItem = url
        p.present(animated: true)
    }
}
