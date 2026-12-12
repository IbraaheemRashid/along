import SwiftUI

/// Full-screen 3D injection-site picker, shown after a peptide is chosen.
/// Spin the body, tap an area to zoom in, then tap an exact spot. Heat shows
/// past logs only — Along never suggests where to inject.
struct InjectionSitePicker: View {
    var peptideName: String
    var heat: SpotHeat
    var lastSpot: InjectionSpot?
    var initial: InjectionSpot?
    /// Interactive teaching surface in setup — same 3D body, no log/save chrome.
    var isDemo = false
    /// Read-only history in Progress: count badges per area, no Skip or Save,
    /// and nothing that suggests where to inject next.
    var isReview = false
    /// Called with the chosen spot, or nil when the person skips the site.
    var onFinish: (InjectionSpot?) -> Void
    var onCancel: () -> Void

    @Environment(\.alongReducedMotion) private var reduceMotion
    @State private var model = BodySceneModel()
    @State private var selected: InjectionSpot?
    @State private var side: BodySide = .left

    static let cool = Color(red: 0.72, green: 0.82, blue: 0.78)
    static let warm = Color(red: 0.92, green: 0.78, blue: 0.48)
    static let hot = Color(red: 0.86, green: 0.42, blue: 0.36)
    /// Ink for anything drawn over the 3D body, which stays light in dark mode.
    /// Matches `SetupTheme.ink` in light mode.
    static let onBody = Color(red: 0.07, green: 0.07, blue: 0.09)

    private var focusedRegion: BodyRegion? { model.focusedArea?.region }

    var body: some View {
        VStack(spacing: 0) {
            if !isReview { header }
            tile
                .padding(.horizontal, 16)
            areaChips
                .padding(.top, 12)
            footer
                .animation(reduceMotion ? .easeOut(duration: 0.2) : DaybookMotion.out(0.22), value: model.focusedArea?.id)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Read-only history sits inside a card, so it takes the card's surface.
        .background((isReview ? Daybook.surface : Daybook.paper).ignoresSafeArea(edges: isReview ? [] : .all))
        .onAppear {
            model.reduceMotion = reduceMotion
            if let initial {
                selected = initial
                side = initial.side
            }
        }
        .task(id: initial?.id) {
            guard let initial else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            model.focus(areaID: initial.areaID)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 10) {
            if isDemo {
                Text("Try the body map").font(.headline).foregroundStyle(SetupTheme.ink)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
            } else {
                ZStack {
                    Text("Injection site").font(.headline).foregroundStyle(SetupTheme.ink)
                    HStack {
                        Button(action: onCancel) {
                            Label("Back", systemImage: "chevron.left")
                                .labelStyle(.iconOnly)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(SetupTheme.ink)
                                .frame(width: 44, height: 44)
                                .background(SetupTheme.tile, in: Circle())
                                .contentShape(Circle())
                        }
                        .accessibilityIdentifier("site.cancel")
                        Spacer()
                        Button(initial == nil ? "Skip" : "Clear site") { onFinish(nil) }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(SetupTheme.muted)
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityHint(initial == nil ? "Log this dose without a site" : "Removes the site from this dose")
                            .accessibilityIdentifier(initial == nil ? "site.skip" : "site.clear")
                    }
                }
                HStack(spacing: 8) {
                    Text(peptideName)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Daybook.onCobalt)
                        .padding(.horizontal, 14).frame(minHeight: 34)
                        .background(Daybook.cobalt, in: Capsule())
                    Spacer()
                    if let lastSpot {
                        Text("Last: \(lastSpot.shortTitle)").font(.caption.weight(.medium)).foregroundStyle(SetupTheme.muted)
                            .accessibilityIdentifier("site.last")
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
    }

    // MARK: Tile

    private var tile: some View {
        ZStack {
            if model.isAvailable {
                BodySceneView(model: model, background: UIColor(SetupTheme.tile)) { area in
                    if area.side != nil { side = area.side ?? side }
                    model.focus(area)
                }
                spotOverlay
                if isReview { areaBadges }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "figure.stand").font(.system(size: 40)).foregroundStyle(SetupTheme.muted)
                    Text("The 3D body couldn’t load. Pick an area below.").font(.footnote).foregroundStyle(SetupTheme.muted)
                }
            }
            VStack {
                HStack {
                    if model.focusedArea != nil {
                        Button { selected = nil; model.showWholeBody() } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold))
                                Text("Whole body").font(.footnote.weight(.semibold))
                            }
                            .foregroundStyle(Daybook.ink)
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(Daybook.surface, in: Capsule())
                            .overlay(Capsule().strokeBorder(Daybook.edge))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityIdentifier("site.whole-body")
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
                    }
                    Spacer()
                }
                Spacer()
                if model.focusedArea == nil {
                    Text(model.viewLabel).font(.caption.weight(.semibold)).foregroundStyle(SetupTheme.muted)
                        .accessibilityIdentifier("site.view")
                }
            }
            .padding(12)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : DaybookMotion.out(0.16), value: model.focusedArea?.id)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SetupTheme.tile)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(SetupTheme.border))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("site.body")
    }

    private var spotOverlay: some View {
        ZStack {
            if model.spotsVisible, let area = model.focusedArea {
                if area.region == .abdomen { quadrantLabels(area) }
                ForEach(area.spots, id: \.id) { raw in
                    if let spot = InjectionSpot(id: raw.id), let point = model.spotPoints[raw.id] {
                        Button { selected = spot } label: {
                            SpotDot(count: heat.count(for: spot), isLast: spot == lastSpot, isSelected: spot == selected)
                        }
                        .buttonStyle(SetupPressStyle())
                        .accessibilityAddTraits(spot == selected ? .isSelected : [])
                        .accessibilityLabel(spot.title)
                        .accessibilityValue(heat.historyText(for: spot) + (spot == lastSpot ? ", used last time" : ""))
                        .accessibilityIdentifier("site.spot.\(spot.id)")
                        .position(point)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
                    }
                }
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : DaybookMotion.out(0.2), value: model.spotsVisible)
    }

    /// A dark count on each area with logs in the window; none on unused areas.
    private var areaBadges: some View {
        ZStack {
            if model.focusedArea == nil {
                ForEach(heat.areas) { use in
                    if let point = model.areaPoint(use.areaID) {
                        Text("\(use.count)")
                            .font(.system(size: 13, weight: .bold)).monospacedDigit()
                            .foregroundStyle(.white)
                            .frame(minWidth: 26, minHeight: 26)
                            .padding(.horizontal, use.count > 9 ? 4 : 0)
                            .background(Self.onBody, in: Capsule())
                            .overlay(Capsule().strokeBorder(.white, lineWidth: 2))
                            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                            .position(point)
                            .allowsHitTesting(false)
                            .accessibilityLabel("\(use.title), \(use.count) \(use.count == 1 ? "log" : "logs")")
                            .accessibilityIdentifier("site.badge.\(use.areaID)")
                    }
                }
            }
        }
    }

    private func quadrantLabels(_ area: BodySiteManifest.Area) -> some View {
        ForEach(AbdomenQuadrant.allCases) { quadrant in
            ForEach(BodySide.allCases) { side in
                let ids = area.spots.map(\.id).filter { $0.hasPrefix("abdomen.\(side.rawValue).\(quadrant.rawValue).") }
                let points = ids.compactMap { model.spotPoints[$0] }
                if !points.isEmpty {
                    let x = points.map(\.x).reduce(0, +) / CGFloat(points.count)
                    let y = quadrant == .upper ? (points.map(\.y).min() ?? 0) - 30 : (points.map(\.y).max() ?? 0) + 30
                    Text("\(quadrant.title) \(side.rawValue)")
                        .font(.caption.weight(.semibold)).foregroundStyle(Self.onBody.opacity(0.75))
                        .position(x: x, y: y)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    // MARK: Areas

    private var areaChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(BodyRegion.allCases) { region in
                    SetupChip(title: region.title, selected: focusedRegion == region, leading: "circle.fill",
                              identifier: "site.area.\(region.rawValue)") {
                        selected = nil
                        model.focus(areaID: region.isSided ? "\(region.rawValue).\(side.rawValue)" : region.rawValue)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    // MARK: Footer

    @ViewBuilder
    private var footer: some View {
        if let area = model.focusedArea {
            card(area)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    legend(Self.cool, "Cool"); legend(Self.warm, "Warm"); legend(Self.hot, "Often used")
                    Spacer(minLength: 0)
                    Text(isReview ? "Drag to rotate" : "Drag to rotate · tap an area").font(.caption).foregroundStyle(SetupTheme.muted)
                }
                Text(isReview
                     ? "Your log history only. Along never picks a site for you."
                     : isDemo
                     ? "This is the same map you’ll use when logging a dose. Heat builds from your own history — Along never chooses a site for you."
                     : "Optional. Heat shows where you’ve logged recently so you can rotate sites yourself — Along never picks one for you.")
                    .font(.caption).foregroundStyle(SetupTheme.muted)
            }
            .padding(.horizontal, 22).padding(.vertical, 16)
        }
    }

    private func card(_ area: BodySiteManifest.Area) -> some View {
        let spotCount = area.spots.count
        let title = selected.map { s in s.region == .abdomen ? "Abdomen · \(s.quadrantTitle ?? "")" : "\(s.region.title) · \(s.side.title)" }
            ?? (area.side.map { "\(area.region.title) · \($0.title)" } ?? area.region.title)
        let subtitle = isReview
            ? (selected.map { "Spot \($0.index) · \(reviewText(for: $0))" } ?? reviewText(forArea: area.id))
            : (selected.map { "Spot \($0.index) · \(heat.historyText(for: $0))" }
                ?? (area.region == .abdomen ? "4 quadrants · \(spotCount) spots · tap one" : "\(spotCount) spots · tap one"))
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title3.weight(.bold)).foregroundStyle(SetupTheme.ink)
                        .accessibilityIdentifier("site.card.title")
                    Text(subtitle).font(.footnote).foregroundStyle(SetupTheme.muted)
                }
                Spacer()
                if area.region.isSided { sideToggle(area.region) }
            }
            if !isDemo && !isReview {
                SetupPrimaryButton(title: selected == nil ? "Choose a spot" : "Use this spot", enabled: selected != nil,
                                   identifier: "site.use") {
                    if let selected { onFinish(selected) }
                }
            }
        }
        .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 12)
        .background(SetupTheme.surface)
        .overlay(alignment: .top) { Rectangle().fill(SetupTheme.border).frame(height: 1) }
    }

    /// History only: how often and when a spot was last logged.
    private func reviewText(for spot: InjectionSpot) -> String {
        let count = heat.count(for: spot)
        guard count > 0, let last = heat.lastUsed[spot] else { return "No logs in this window" }
        return "\(count) \(count == 1 ? "log" : "logs") · last \(last.formatted(.dateTime.month(.abbreviated).day()))"
    }

    private func reviewText(forArea id: String) -> String {
        let count = heat.count(inArea: id)
        return count == 0 ? "No logs in this window" : "\(count) \(count == 1 ? "log" : "logs") · tap a spot for its last date"
    }

    private func sideToggle(_ region: BodyRegion) -> some View {
        HStack(spacing: 0) {
            ForEach(BodySide.allCases) { value in
                Button {
                    guard side != value else { return }
                    side = value
                    selected = nil
                    model.focus(areaID: "\(region.rawValue).\(value.rawValue)")
                } label: {
                    Text(value.title).font(.footnote.weight(.semibold))
                        .foregroundStyle(side == value ? Daybook.onCobalt : Daybook.ink)
                        .padding(.horizontal, 14).frame(minHeight: 34)
                        .background(side == value ? Daybook.cobalt : Color.clear, in: Capsule())
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityAddTraits(side == value ? .isSelected : [])
                .accessibilityIdentifier("site.side.\(value.rawValue)")
            }
        }
        .padding(.horizontal, 3)
        .background { Capsule().fill(SetupTheme.tile).padding(.vertical, 2) }
    }

    private func legend(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(title).font(.caption).foregroundStyle(SetupTheme.muted)
        }
    }
}

/// One tappable spot: white when unused lately, then cool → warm → often used.
private struct SpotDot: View {
    var count: Int
    var isLast: Bool
    var isSelected: Bool

    private var fill: Color {
        if isSelected { return InjectionSitePicker.onBody }
        switch count {
        case 0: return .white
        case 1: return InjectionSitePicker.cool
        case 2: return InjectionSitePicker.warm
        default: return InjectionSitePicker.hot
        }
    }

    @Environment(\.alongReducedMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(fill)
                .overlay(Circle().strokeBorder(isSelected ? InjectionSitePicker.onBody : .white, lineWidth: isSelected ? 3 : 2))
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
            if isSelected {
                Circle().strokeBorder(InjectionSitePicker.onBody, lineWidth: 2).frame(width: 44, height: 44)
                Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            } else if isLast {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 13, weight: .bold)).foregroundStyle(InjectionSitePicker.onBody)
            } else if count > 0 {
                Text("\(count)").font(.system(size: 13, weight: .bold)).foregroundStyle(InjectionSitePicker.onBody)
            }
        }
        .frame(width: 32, height: 32)
        .scaleEffect(reduceMotion || !isSelected ? 1 : 1.08)
        .frame(width: 48, height: 48)
        .contentShape(Circle())
        .animation(reduceMotion ? nil : DaybookMotion.out(0.16), value: isSelected)
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}
