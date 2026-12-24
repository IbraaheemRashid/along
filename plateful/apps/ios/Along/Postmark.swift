import SwiftUI

/// The rings of a postmark, with an optional line of text set around the rim.
struct StampRing: View {
    var size: CGFloat
    var color: Color
    var rim: String?

    var body: some View {
        ZStack {
            Circle().strokeBorder(color, lineWidth: size * 0.045)
            Circle().inset(by: size * 0.085)
                .strokeBorder(color.opacity(0.75), style: StrokeStyle(lineWidth: size * 0.045, dash: [size * 0.018, size * 0.042]))
                .opacity(rim == nil ? 1 : 0)
            Circle().inset(by: size * (rim == nil ? 0.16 : 0.185)).strokeBorder(color.opacity(0.85), lineWidth: size * 0.02)
            if let rim {
                let letters = Array(rim.uppercased())
                let step = min(15.0, 330.0 / Double(max(letters.count, 1)))
                let start = -step * Double(letters.count - 1) / 2
                ForEach(letters.indices, id: \.self) { index in
                    Text(String(letters[index]))
                        .font(.system(size: size * 0.092, weight: .heavy))
                        .offset(y: -size * 0.392)
                        .rotationEffect(.degrees(start + step * Double(index)))
                }
            }
        }
        .foregroundStyle(color)
        .frame(width: size, height: size)
    }
}

/// The same postmark with a total in the middle, for covers and summaries.
struct CountStamp: View {
    var count: Int
    var rim: String
    var size: CGFloat = 108
    var ink: Color = .white

    var body: some View {
        ZStack {
            StampRing(size: size, color: ink, rim: rim)
            Text(count, format: .number).font(.system(size: size * 0.30, weight: .heavy)).monospacedDigit()
                .minimumScaleFactor(0.4).lineLimit(1).frame(width: size * 0.5)
            // Sits where the rim text leaves a gap, like the date bar on a real postmark.
            Image(systemName: "checkmark").font(.system(size: size * 0.085, weight: .black)).offset(y: size * 0.392)
        }
        .foregroundStyle(ink)
        .rotationEffect(.degrees(-9))
        .accessibilityHidden(true)
    }
}

/// The same postmark around a symbol, for pages that confirm something.
struct EmblemStamp: View {
    var symbol: String
    var rim: String
    var size: CGFloat = 156
    var ink: Color = Daybook.cobalt

    var body: some View {
        ZStack {
            StampRing(size: size, color: ink, rim: rim)
            Image(systemName: symbol).font(.system(size: size * 0.27, weight: .bold))
                .frame(width: size * 0.5, height: size * 0.5)
        }
        .foregroundStyle(ink)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The wavy cancellation lines of a postmark, used as a quiet texture.
struct PostmarkWaves: Shape {
    var spacing: CGFloat = 15
    func path(in rect: CGRect) -> Path {
        Path { path in
            var y = rect.minY - 20
            while y < rect.maxY + 20 {
                path.move(to: CGPoint(x: rect.midX - 10, y: y))
                var x = rect.midX - 10
                while x < rect.maxX + 40 {
                    path.addQuadCurve(to: CGPoint(x: x + 26, y: y), control: CGPoint(x: x + 13, y: y - 9))
                    path.addQuadCurve(to: CGPoint(x: x + 52, y: y), control: CGPoint(x: x + 39, y: y + 9))
                    x += 52
                }
                y += spacing
            }
        }
    }
}
