import Foundation

enum AnalyticsEvent: String, Codable {
    case appOpened = "app_opened"
    case setupCompleted = "setup_completed"
    case firstLog = "first_log"
    case weekTwoReturn = "week_two_return"
    case paywallViewed = "paywall_viewed"
    case purchaseCompleted = "purchase_completed"

    var oncePerInstallation: Bool {
        self == .firstLog || self == .weekTwoReturn
    }
}

@MainActor @Observable final class AnalyticsClient {
    private(set) var isOptedIn: Bool
    var isEnabled: Bool { endpoint != nil }

    private let endpoint: URL?
    private let session: URLSession
    private let defaults: UserDefaults
    private let now: () -> Date
    private var sending: [UUID: Task<Void, Never>] = [:]
    private var pendingMilestones: Set<AnalyticsEvent> = []
    private static let preference = "along.metrics.optIn"
    private static let start = "along.metrics.start"

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    init(info: [String: Any] = Bundle.main.infoDictionary ?? [:], session: URLSession? = nil,
         defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 20
        self.session = session ?? URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        self.endpoint = Self.resolveEndpoint(from: info)
        isOptedIn = defaults.bool(forKey: Self.preference)
    }

    static func resolveEndpoint(from info: [String: Any]) -> URL? {
        for key in ["ALONG_ANALYTICS_URL", "ALONG_EVENTS_URL"] {
            guard let raw = info[key] as? String else { continue }
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let lowered = value.lowercased()
            let unfinished = value.isEmpty || value.contains("$(") || value.contains("${")
                || lowered.contains("replace_me") || lowered.contains("your_")
                || lowered.contains("placeholder")
            guard !unfinished, let url = URL(string: value), url.scheme == "https",
                  let host = url.host, host.contains("."), host != "localhost",
                  url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else {
                continue
            }
            let normalizedPath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if normalizedPath == "events" || normalizedPath.hasSuffix("/events") {
                return url
            }
            return url.appending(path: "events")
        }
        return nil
    }

    func setOptIn(_ enabled: Bool) {
        guard isEnabled, enabled != isOptedIn else { return }
        isOptedIn = enabled
        defaults.set(enabled, forKey: Self.preference)
        if enabled {
            defaults.set(now(), forKey: Self.start)
        } else {
            for task in sending.values { task.cancel() }
            sending.removeAll()
            pendingMilestones.removeAll()
            defaults.removeObject(forKey: Self.start)
        }
    }

    func opened() {
        guard isEnabled, isOptedIn else { return }
        track(.appOpened)
        if let start = defaults.object(forKey: Self.start) as? Date,
           (7..<14).contains(Int(now().timeIntervalSince(start) / 86_400)) {
            track(.weekTwoReturn)
        }
    }

    @discardableResult func track(_ event: AnalyticsEvent) -> Task<Void, Never>? {
        guard isOptedIn, let endpoint else { return nil }
        let key = "along.metrics.sent." + event.rawValue
        if event.oncePerInstallation {
            guard !defaults.bool(forKey: key), pendingMilestones.insert(event).inserted else { return nil }
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(Payload(name: event))
        let id = UUID()
        let task = Task {
            defer {
                if sending.removeValue(forKey: id) != nil { pendingMilestones.remove(event) }
            }
            guard !Task.isCancelled,
                  let (data, response) = try? await session.data(for: request),
                  !Task.isCancelled, isOptedIn,
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let ack = try? JSONDecoder().decode(Acknowledgment.self, from: data),
                  ack.accepted, ack.stored else { return }
            if event.oncePerInstallation { defaults.set(true, forKey: key) }
        }
        sending[id] = task
        return task
    }

    func waitForPendingEvents() async {
        for task in Array(sending.values) { await task.value }
    }

    private struct Payload: Encodable {
        let name: AnalyticsEvent
        let properties = ["platform": "ios"]
    }

    private struct Acknowledgment: Decodable {
        let accepted: Bool
        let stored: Bool
    }
}
