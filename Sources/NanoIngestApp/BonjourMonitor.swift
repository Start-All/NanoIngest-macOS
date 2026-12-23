import Foundation
import NanoIngestCore
import Network

final class BonjourMonitor {
    enum State: Sendable {
        case idle
        case ready
        case waiting(String)
        case failed(String)
    }

    private let queue = DispatchQueue(label: "com.nanoingest.bonjour")
    private var browser: NWBrowser?
    private var startGate = OneShotStartGate()
    private var desiredServiceName = ""
    private var visibleServices = Set<String>()
    private let serviceAppeared: (String) -> Void
    private let stateChanged: (State) -> Void

    init(
        serviceAppeared: @escaping (String) -> Void,
        stateChanged: @escaping (State) -> Void
    ) {
        self.serviceAppeared = serviceAppeared
        self.stateChanged = stateChanged
    }

    @discardableResult
    func start(serviceName: String) -> Bool {
        desiredServiceName = serviceName
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard startGate.beginIfNeeded() else { return false }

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
        browser.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .setup:
                self.stateChanged(.idle)
            case .ready:
                self.stateChanged(.ready)
            case .waiting(let error):
                self.stateChanged(.waiting(error.localizedDescription))
            case .failed(let error):
                self.stateChanged(.failed(error.localizedDescription))
            case .cancelled:
                self.stateChanged(.idle)
            @unknown default:
                self.stateChanged(.failed(String(localized: "未知的网络浏览状态")))
            }
        }
        browser.start(queue: queue)
        self.browser = browser
        return true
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
        startGate.reset()
        visibleServices.removeAll()
        stateChanged(.idle)
    }
}
