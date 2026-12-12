import SwiftUI

/// Vector enamel, milled rim and split grosgrain tails. The stamp stays the
/// same size and shape between the engraved and earned versions.
struct MedalArt: View {
    let medal: JournalMedal
    let size: CGFloat
    var preview = false
    private var lit: Bool { medal.earned || preview }
    private var enamel: Color {
        guard lit else { return Color(red: 0.82, green: 0.83, blue: 0.79) }
        return switch medal.series {
        case .wellbeing: Color(red: 0.62, green: 0.22, blue: 0.36)
        case .goal: Color(red: 0.12, green: 0.35, blue: 0.36)
        case .days: Color(red: 0.13, green: 0.26, blue: 0.65)
        case .weeks: Color(red: 0.03, green: 0.45, blue: 0.39)
        case .notes: Color(red: 0.52, green: 0.26, blue: 0.59)
        case .details: Color(red: 0.77, green: 0.29, blue: 0.16)
        }
    }
    private var highlight: Color {
        lit ? Color(red: 1, green: 0.94, blue: 0.72) : Color(white: 0.95)
    }
    private var shadow: Color {
        lit ? Color(red: 0.67, green: 0.36, blue: 0.08) : Color(white: 0.61)
    }
    private var metal: LinearGradient {
        LinearGradient(colors: [shadow, highlight, lit ? .orange : .gray, highlight, shadow],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        ZStack(alignment: .top) {
            ForEach([-1.0, 1.0], id: \.self) { direction in
                ZStack {
                    RibbonTail().fill(enamel.gradient)
                    Rectangle().fill(.white.opacity(0.35)).frame(width: size * 0.032)
                        .offset(x: direction * size * 0.09)
                }
                .frame(width: size * 0.28, height: size * 0.52)
                .clipShape(RibbonTail())
                .rotationEffect(.degrees(-direction * 20))
                .offset(x: direction * size * 0.2, y: size * 0.44)
            }
            ZStack {
                Circle().fill(shadow).offset(y: size * 0.022)
                Circle().fill(metal)
                Circle().strokeBorder(highlight.opacity(0.9), lineWidth: size * 0.012)
                Circle().inset(by: size * 0.036).strokeBorder(shadow.opacity(0.7), lineWidth: size * 0.018)
                Circle().fill(enamel.gradient).frame(width: size * 0.656, height: size * 0.656)
                Circle().inset(by: size * 0.101)
                    .strokeBorder(highlight.opacity(0.75), style: StrokeStyle(lineWidth: size * 0.024, dash: [size * 0.012, size * 0.037]))
                Circle().inset(by: size * 0.148).strokeBorder(highlight.opacity(0.55), lineWidth: size * 0.008)
                Group {
                    if Int(medal.symbol) != nil {
                        Text(medal.symbol).font(.system(size: size * (medal.symbol.count == 3 ? 0.19 : 0.24), weight: .black, design: .rounded))
                    } else {
                        Image(systemName: medal.symbol).resizable().scaledToFit()
                            .frame(width: size * 0.285, height: size * 0.285)
                    }
                }
                .foregroundStyle(lit ? highlight : Color(white: 0.42))
                .shadow(color: .black.opacity(lit ? 0.25 : 0), radius: 0, y: size * 0.016)
            }
            .frame(width: size * 0.79, height: size * 0.79)
        }
        .frame(width: size, height: size, alignment: .top)
        .shadow(color: Daybook.shade.opacity(lit ? 0.18 : 0.06), radius: size * 0.035, y: size * 0.04)
        .accessibilityHidden(true)
    }
}

private struct RibbonTail: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: rect.maxX, y: 0))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.height * 0.8))
            path.addLine(to: CGPoint(x: 0, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
