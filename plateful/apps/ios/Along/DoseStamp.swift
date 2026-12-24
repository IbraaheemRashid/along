import SwiftUI

/// A round postmark for a recorded dose: the time it was logged, pressed on a
/// slight angle. Drawn rather than an image, so it stays crisp at any size.
struct DoseStamp: View {
    var status: DoseLog.Status
    var date: Date
    var size: CGFloat = 54
    var ink: Color?
    /// Text set around the rim. Only drawn when the stamp is large enough to read.
    var rim: String?

    private var color: Color { ink ?? (status == .taken ? Daybook.leaf : Daybook.muted) }

    /// "8:04 AM" becomes "8:04" and "AM"; 24-hour locales have no second part.
    private var parts: (time: String, period: String?) {
        let text = date.formatted(date: .omitted, time: .shortened)
        let pieces = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let time = pieces.first(where: { $0.contains(where: \.isNumber) }) else { return (text, nil) }
        return (time, pieces.first { $0 != time })
    }

    var body: some View {
        ZStack {
            StampRing(size: size, color: color, rim: rim)
            center(scale: rim == nil ? 1 : 0.84)
        }
        .foregroundStyle(color)
        .frame(width: size, height: size)
        .rotationEffect(.degrees(status == .taken ? -11 : 6))
        .accessibilityHidden(true)
    }

    private func center(scale: CGFloat) -> some View {
        let unit = size * scale
        return VStack(spacing: -unit * 0.01) {
            Image(systemName: status == .taken ? "checkmark" : "minus")
                .font(.system(size: unit * 0.16, weight: .black))
            if status == .taken {
                Text(parts.time)
                    .font(.system(size: unit * 0.215, weight: .heavy)).monospacedDigit()
                    .minimumScaleFactor(0.6).lineLimit(1)
                if let period = parts.period {
                    Text(period).font(.system(size: unit * 0.115, weight: .heavy)).tracking(unit * 0.008)
                }
            } else {
                Text("SKIP").font(.system(size: unit * 0.17, weight: .heavy)).tracking(unit * 0.01)
            }
        }
        .frame(width: size * (rim == nil ? 0.62 : 0.5))
    }

}

/// Presses a fresh stamp onto the page. Only runs for a record made moments ago,
/// so scrolling or reopening a day never replays it.
struct StampLanding: ViewModifier {
    @Environment(\.alongReducedMotion) private var reduceMotion
    var fresh: Bool
    @State private var landed = false

    func body(content: Content) -> some View {
        let settled = landed || !fresh || reduceMotion
        content
            .scaleEffect(settled ? 1 : 2.1)
            .rotationEffect(.degrees(settled ? 0 : -18))
            .opacity(settled ? 1 : 0)
            .onAppear {
                guard fresh, !reduceMotion else { landed = true; return }
                withAnimation(.spring(duration: 0.36, bounce: 0.28)) { landed = true }
            }
    }
}

extension View {
    func stampLanding(fresh: Bool) -> some View { modifier(StampLanding(fresh: fresh)) }
}

extension DoseLog {
    /// Recorded in the last few seconds on this device.
    func isFresh(now: Date = .now) -> Bool { abs(takenAt.timeIntervalSince(now)) < 4 }
}

#Preview("Stamps") {
    VStack(spacing: 30) {
        DoseStamp(status: .taken, date: .now)
        DoseStamp(status: .skipped, date: .now)
        DoseStamp(status: .taken, date: .now, size: 150, rim: "All logged · Monday")
    }
    .padding(40).background(Daybook.surface)
}
