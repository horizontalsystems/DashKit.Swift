import Foundation

/// Appended on the InstantSend queue and the kit's delegate queue, read from any thread that builds a `TransactionInfo`
class InstantTransactionState: IInstantTransactionState {
    private let lock = NSLock()
    private var instantTransactionHashes = Set<Data>()

    func set(hashes: [Data]) {
        lock.lock()
        defer { lock.unlock() }
        instantTransactionHashes = Set(hashes)
    }

    func append(_ hash: Data) {
        lock.lock()
        defer { lock.unlock() }
        instantTransactionHashes.insert(hash)
    }

    func contains(_ hash: Data) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return instantTransactionHashes.contains(hash)
    }
}
