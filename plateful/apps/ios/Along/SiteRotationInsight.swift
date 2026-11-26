import Foundation

/// Plain-language summary of the member’s own pin-site history.
/// Tracking context only — never ranks, recommends, or advises where to inject.
struct SiteRotationInsight: Equatable {
    struct RegionCount: Equatable, Identifiable {
        var region: String
        var count: Int
        var id: String { region }
    }

    var takenWithSite: Int
    var distinctSpots: Int
    var regionCounts: [RegionCount]
    var mostUsedRegion: String?
    var leastUsedLoggedRegion: String?

    var hasEnoughData: Bool { takenWithSite >= 3 }

    var headline: String {
        if takenWithSite == 0 { return "Pin sites appear when you log them" }
        if distinctSpots <= 1 { return "Most logs share one spot so far" }
        return "\(distinctSpots) spots across \(regionCounts.count) regions"
    }

    var detail: String {
        if takenWithSite == 0 {
            return "When you log a dose, optionally mark the exact spot on the 3D map. Over time you’ll see your own rotation pattern here."
        }
        var parts: [String] = ["\(takenWithSite) doses include a site."]
        if let most = mostUsedRegion {
            parts.append("Most logged: \(most).")
        }
        if let least = leastUsedLoggedRegion, least != mostUsedRegion {
            parts.append("Least among those used: \(least).")
        }
        parts.append("Along never chooses a site for you.")
        return parts.joined(separator: " ")
    }

    static func build(logs: [DoseLog], peptideID: UUID? = nil) -> SiteRotationInsight {
        let relevant = logs.filter {
            $0.status == .taken && $0.spot != nil && (peptideID == nil || $0.peptideID == peptideID)
        }
        var spotIDs = Set<String>()
        var regions: [String: Int] = [:]
        for log in relevant {
            guard let spot = log.spot else { continue }
            spotIDs.insert(spot.id)
            regions[spot.region.title, default: 0] += 1
        }
        let ranked = regions.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key < rhs.key
        }
        return SiteRotationInsight(
            takenWithSite: relevant.count,
            distinctSpots: spotIDs.count,
            regionCounts: ranked.map { RegionCount(region: $0.key, count: $0.value) },
            mostUsedRegion: ranked.first?.key,
            leastUsedLoggedRegion: ranked.last?.key
        )
    }
}
