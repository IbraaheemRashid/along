import Foundation

private final class MetricsTransport: URLProtocol, @unchecked Sendable {
    static var calls: [(URLRequest, Data)] = []
    static var stored = true
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var bytes = [UInt8](repeating: 0, count: 1024)
            while true {
                let count = stream.read(&bytes, maxLength: bytes.count)
                precondition(count >= 0)
                if count == 0 { break }
                body.append(contentsOf: bytes.prefix(count))
            }
        }
        Self.calls.append((request, body))
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.stored ? 200 : 202,
                                       httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{\"accepted\":true,\"stored\":\(Self.stored)}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main struct AnalyticsTests {
    @MainActor static func main() async throws {
        let suite = "metrics-tests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [MetricsTransport.self]
        let session = URLSession(configuration: cfg)
        var date = Date()
        let info = ["ALONG_ANALYTICS_URL": "https://metrics.example.org"]
        func makeClient() -> AnalyticsClient {
            AnalyticsClient(info: info, session: session, defaults: defaults, now: { date })
        }
        let client = makeClient()
        precondition(!AnalyticsClient(info: [:]).isEnabled)
        precondition(!AnalyticsClient(info: ["ALONG_ANALYTICS_URL": "$(ALONG_ANALYTICS_URL)"]).isEnabled)
        precondition(!AnalyticsClient(info: ["ALONG_ANALYTICS_URL": "https://your_worker.workers.dev"]).isEnabled)
        precondition(!AnalyticsClient(info: ["ALONG_ANALYTICS_URL": "http://metrics.example.org"]).isEnabled)
        precondition(!AnalyticsClient(info: ["ALONG_ANALYTICS_URL": "https://localhost"]).isEnabled)
        precondition(AnalyticsClient.resolveEndpoint(from: ["ALONG_EVENTS_URL": " https://api.along.app "])?.absoluteString == "https://api.along.app/events")
        precondition(AnalyticsClient.resolveEndpoint(from: ["ALONG_EVENTS_URL": "https://api.along.app/events"])?.absoluteString == "https://api.along.app/events")
        precondition(AnalyticsClient.resolveEndpoint(from: ["ALONG_ANALYTICS_URL": "$(ALONG_ANALYTICS_URL)", "ALONG_EVENTS_URL": "https://api.along.app"])?.absoluteString == "https://api.along.app/events")
        precondition(!client.isOptedIn && client.track(.appOpened) == nil)
        client.setOptIn(true)
        for event in [AnalyticsEvent.appOpened, .paywallViewed, .setupCompleted, .purchaseCompleted] {
            await client.track(event)?.value
        }
        MetricsTransport.stored = false
        await client.track(.firstLog)?.value
        MetricsTransport.stored = true
        let first = client.track(.firstLog)
        precondition(first != nil && client.track(.firstLog) == nil)
        await first?.value
        precondition(makeClient().track(.firstLog) == nil)
        date.addTimeInterval(7 * 86_400)
        client.opened()
        await client.waitForPendingEvents()
        client.opened()
        await client.waitForPendingEvents()
        let payloads = try MetricsTransport.calls.map { request, data -> String in
            precondition(request.url?.absoluteString == "https://metrics.example.org/events")
            precondition(request.httpMethod == "POST")
            let body = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            precondition(Set(body.keys) == ["name", "properties"])
            precondition(body["properties"] as? [String: String] == ["platform": "ios"])
            return body["name"] as! String
        }
        precondition(payloads.count == 9 && payloads.filter { $0 == "week_two_return" }.count == 1)
        precondition(Set(payloads) == ["app_opened","paywall_viewed","setup_completed","purchase_completed","first_log","week_two_return"])
        client.setOptIn(false)
        precondition(makeClient().track(.appOpened) == nil)
        print("Analytics transport, consent, payloads, acknowledgement and week-two checks passed")
    }
}
