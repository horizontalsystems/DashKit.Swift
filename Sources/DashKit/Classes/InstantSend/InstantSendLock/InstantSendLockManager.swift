import BitcoinCore
import Foundation

class InstantSendLockManager: IInstantSendLockManager {
    private let instantSendLockValidator: IInstantSendLockValidator

    /// Peer-fed: capped, the oldest entries are dropped first. Touched only on the InstantSend queue.
    static let maxRelayedLocks = 1000

    private(set) var relayedLocks = [Data: ISLockMessage]()
    private var relayedLockOrder = [Data]() // tx hashes in insertion order

    init(instantSendLockValidator: IInstantSendLockValidator) {
        self.instantSendLockValidator = instantSendLockValidator
    }

    func add(relayed: ISLockMessage) {
        // the first pending lock for a transaction is kept; a later one for the same hash is ignored
        guard relayedLocks[relayed.txHash] == nil else {
            return
        }

        relayedLocks[relayed.txHash] = relayed
        relayedLockOrder.append(relayed.txHash)

        if relayedLockOrder.count > Self.maxRelayedLocks {
            let dropped = relayedLockOrder.prefix(relayedLockOrder.count - Self.maxRelayedLocks)
            for txHash in dropped {
                relayedLocks[txHash] = nil
            }
            relayedLockOrder.removeFirst(dropped.count)
        }
    }

    func takeRelayedLock(for txHash: Data) -> ISLockMessage? {
        guard let lock = relayedLocks.removeValue(forKey: txHash) else {
            return nil
        }

        if let index = relayedLockOrder.firstIndex(of: txHash) {
            relayedLockOrder.remove(at: index)
        }
        return lock
    }

    func validate(isLock: ISLockMessage) throws {
        try instantSendLockValidator.validate(isLock: isLock)
    }
}
