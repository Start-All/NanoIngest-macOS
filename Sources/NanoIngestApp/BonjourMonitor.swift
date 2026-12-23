import Foundation
import Network

final class BonjourMonitor {
    private let queue = DispatchQueue(label: "com.nanoingest.bonjour")
    private var browser: NWBrowser?
    private var desiredServiceName = ""
    private var visibleServices = Set<String>()
    private let serviceAppeared: (String) -> Void

    init(serviceAppeared: @escaping (String) -> Void) {
        self.serviceAppeared = serviceAppeared
    }

    func start(serviceName: String) {
        desiredServiceName = serviceName
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard browser == nil else { return }

        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        let browser = NWBrowser(
            for: .bonjour(type: "_smb._tcp", domain: nil),
            using: parameters
        )
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self else { return }
            let names = Set(results.compactMap { result -> String? in
                if case let .service(name, _, _, _) = result.endpoint {
                    return name
                }
                return nil
            })
            let newlyVisible = names.subtracting(self.visibleServices)
            self.visibleServices = names

            guard !self.desiredServiceName.isEmpty else { return }
            if let match = newlyVisible.first(where: {
                $0.caseInsensitiveCompare(self.desiredServiceName) == .orderedSame
            }) {
                self.serviceAppeared(match)
            }
        }
        browser.stateUpdateHandler = { _ in }
        browser.start(queue: queue)
        self.browser = browser
    }

    func update(serviceName: String) {
        queue.async { [weak self] in
            self?.desiredServiceName = serviceName
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    func stop() {
        browser?.cancel()
        browser = nil
        visibleServices.removeAll()
    }
}
