import BitcoinCore
import Combine
import Foundation
import HsToolKit

class MasternodeListSyncer: IMasternodeListSyncer {
    private var cancellables = Set<AnyCancellable>()
    private weak var bitcoinCore: BitcoinCore?
    private let initialBlockDownload: IInitialDownload
    private let peerTaskFactory: IPeerTaskFactory
    private let masternodeListManager: IMasternodeListManager
    private let logger: Logger?

    // accessed only on `queue`
    private var workingPeer: IPeer? = nil
    private let queue: DispatchQueue

    init(bitcoinCore: BitcoinCore, initialBlockDownload: IInitialDownload, peerTaskFactory: IPeerTaskFactory, masternodeListManager: IMasternodeListManager,
         queue: DispatchQueue = DispatchQueue(label: "io.horizontalsystems.dash-kit.masternode-list-syncer", qos: .background), logger: Logger? = nil)
    {
        self.bitcoinCore = bitcoinCore
        self.initialBlockDownload = initialBlockDownload
        self.peerTaskFactory = peerTaskFactory
        self.masternodeListManager = masternodeListManager
        self.queue = queue
        self.logger = logger
    }

    /// Errors caused by the diff the peer sent. Anything else (a local storage error) is not the peer's fault.
    private static func isPeerError(_ error: Error) -> Bool {
        error is DashKitErrors.MasternodeListValidation
            || error is DashKitErrors.QuorumListValidation
            || error is BitcoinCoreErrors.MerkleBlockValidation
    }

    private func assignNextSyncPeer() {
        queue.async {
            guard self.workingPeer == nil,
                  let lastBlockInfo = self.bitcoinCore?.lastBlockInfo,
                  let syncedPeer = self.initialBlockDownload.syncedPeers.first,
                  let blockHash = lastBlockInfo.headerHash.reversedData
            else {
                return
            }

            let baseBlockHash: Data
            do {
                baseBlockHash = try self.masternodeListManager.baseBlockHash()
            } catch {
                // no peer is assigned; the next onPeerSynced / onPeerDisconnect retries
                self.logger?.storageError(error, context: ["MasternodeListSyncer", "baseBlockHash"])
                return
            }

            if blockHash != baseBlockHash {
                let task = self.peerTaskFactory.createRequestMasternodeListDiffTask(baseBlockHash: baseBlockHash, blockHash: blockHash)
                syncedPeer.add(task: task)

                self.workingPeer = syncedPeer
            }
        }
    }

    func subscribeTo(publisher: AnyPublisher<PeerGroupEvent, Never>) {
        publisher
            .sink { [weak self] event in
                switch event {
                case let .onPeerDisconnect(peer, error): self?.onPeerDisconnect(peer: peer, error: error)
                default: ()
                }
            }
            .store(in: &cancellables)
    }

    func subscribeTo(publisher: AnyPublisher<InitialDownloadEvent, Never>) {
        publisher
            .sink { [weak self] event in
                switch event {
                case let .onPeerSynced(peer): self?.onPeerSynced(peer: peer)
                default: ()
                }
            }
            .store(in: &cancellables)
    }
}

extension MasternodeListSyncer {
    private func onPeerSynced(peer _: IPeer) {
        assignNextSyncPeer()
    }
}

extension MasternodeListSyncer {
    private func onPeerDisconnect(peer: IPeer, error _: Error?) {
        queue.async {
            if peer.equalTo(self.workingPeer) {
                self.workingPeer = nil

                self.assignNextSyncPeer()
            }
        }
    }
}

extension MasternodeListSyncer: IPeerTaskHandler {
    func handleCompletedTask(peer: IPeer, task: PeerTask) -> Bool {
        switch task {
        case let listDiffTask as RequestMasternodeListDiffTask:
            if let message = listDiffTask.masternodeListDiffMessage {
                do {
                    try masternodeListManager.updateList(masternodeListDiffMessage: message)
                    queue.async {
                        self.workingPeer = nil
                    }
                } catch where Self.isPeerError(error) {
                    peer.disconnect(error: error)
                } catch {
                    // a local storage error: keep the peer and let the next sync trigger retry
                    logger?.storageError(error, context: ["MasternodeListSyncer", "updateList"])
                    queue.async {
                        self.workingPeer = nil
                    }
                }
            }
            return true
        default: return false
        }
    }
}
