import Foundation
import Network

protocol NetworkWatching: Sendable {
    /// Whether there is a network, at once and then on every change. `true` is the moment to send the queue of unsent changes.
    /// It does not promise that the server answers: the result of a request decides that.
    func changes() -> AsyncStream<Bool>
}

struct NetworkMonitor: NetworkWatching {
    func changes() -> AsyncStream<Bool> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let monitor = NWPathMonitor()
            // The handler runs on one serial queue, so `last` is never touched from two threads.
            nonisolated(unsafe) var last: Bool?
            monitor.pathUpdateHandler = { path in
                let online = path.status == .satisfied
                guard online != last else { return }
                last = online
                continuation.yield(online)
            }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "lt.impulsera.nutri.network"))
        }
    }
}

/// For previews and tests.
struct NetworkStandIn: NetworkWatching {
    var states = [true]
    func changes() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            for s in states { continuation.yield(s) }
            continuation.finish()
        }
    }
}
