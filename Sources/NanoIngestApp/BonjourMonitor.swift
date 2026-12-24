import Foundation
import Network

/// NWBrowser delivers every callback on the main queue. A stopped browser may
/// still send a final state change, so check its generation before publishing.
@MainActor
final class BonjourMonitor {
    enum State: Sendable {
        case idle
        case ready
        case waiting(String)
        case failed(String)
    }

    private var browser: NWBrowser?
    private var generation = 0
    private var desiredName = ""
    private var visible = Set<String>()
    private let serviceAppeared: (String) -> Void
    private let stateChanged: (State) -> Void

    init(serviceAppeared: @escaping (String) -> Void, stateChanged: @escaping (State) -> Void) {
        self.serviceAppeared = serviceAppeared
        self.stateChanged = stateChanged
    }

    func start(serviceName: String) -> Bool {
        let requested = serviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !requested.isEmpty else { stop(); return false }
        if desiredName != requested {
            desiredName = requested
            announceMatch(in: visible)
        }
        guard browser == nil else { return false }
        generation &+= 1
        let browser = NWBrowser(for: .bonjour(type: "_smb._tcp", domain: nil), using: .tcp)
        self.browser = browser
        browser.browseResultsChangedHandler = { [weak self, generation] results, _ in
            MainActor.assumeIsolated {
                guard let self, generation == self.generation else { return }
                let services = Set(results.compactMap { result -> String? in
                    if case let .service(name, _, _, _) = result.endpoint { return name }
                    return nil
                })
                let new = services.subtracting(self.visible)
                self.visible = services
                self.announceMatch(in: new)
            }
        }
        browser.stateUpdateHandler = { [weak self, generation] state in
            MainActor.assumeIsolated {
                guard let self, generation == self.generation else { return }
                switch state {
                case .setup: break
                case .ready: self.stateChanged(.ready)
                case .waiting(let error): self.stateChanged(.waiting(error.localizedDescription))
                case .failed(let error):
                    self.stop()
                    self.stateChanged(.failed(error.localizedDescription))
                case .cancelled: self.stop()
                @unknown default: self.stateChanged(.failed(String(localized: "未知的网络浏览状态")))
                }
            }
        }
        browser.start(queue: .main)
        return true
    }

    func stop() {
        guard let browser else { return }
        generation &+= 1
        self.browser = nil
        browser.cancel()
        visible.removeAll()
        stateChanged(.idle)
    }

    private func announceMatch(in names: Set<String>) {
        guard let name = names.first(where: { desiredName.caseInsensitiveCompare($0) == .orderedSame }) else {
            return
        }
        serviceAppeared(name)
    }
}
