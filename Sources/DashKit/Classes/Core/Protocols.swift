import BigInt
import BitcoinCore
import Foundation

// BitcoinCore Compatibility

protocol IDashDifficultyEncoder {
    func decodeCompact(bits: Int) -> BigInt
    func encodeCompact(from bigInt: BigInt) -> Int
}

protocol IDashHasher {
    func hash(data: Data) -> Data
}

protocol IDashBlockValidatorHelper {
    func previous(for block: Block, count: Int) throws -> Block?
}

protocol IDashTransactionSizeCalculator {
    func transactionSize(previousOutputs: [Output], outputScriptTypes: [ScriptType], memo: String?) -> Int
    func outputSize(type: ScriptType) -> Int
    func inputSize(type: ScriptType) -> Int
    func toBytes(fee: Int) -> Int
}

protocol IDashTransactionSyncer {
    func handleRelayed(transactions: [FullTransaction])
}

protocol IDashPeer: IPeer {
    var delegate: PeerDelegate? { get set }
    var localBestBlockHeight: Int32 { get set }
    var announcedLastBlockHeight: Int32 { get }
    var host: String { get }
    var logName: String { get }
    var ready: Bool { get }
    var connected: Bool { get }
    var synced: Bool { get set }
    var blockHashesSynced: Bool { get set }
    func connect()
    func disconnect(error: Error?)
    func add(task: PeerTask)
    func filterLoad(bloomFilter: BloomFilter)
    func sendMempoolMessage()
    func sendPing(nonce: UInt64)
    func equalTo(_ peer: IPeer?) -> Bool
}

// ###############################

public protocol DashKitDelegate: AnyObject {
    func transactionsUpdated(inserted: [DashTransactionInfo], updated: [DashTransactionInfo])
    func transactionsDeleted(hashes: [String])
    func balanceUpdated(balance: BalanceInfo)
    func lastBlockInfoUpdated(lastBlockInfo: BlockInfo)
    func kitStateUpdated(state: BitcoinCore.KitState)
}

protocol IPeerTaskFactory {
    func createRequestMasternodeListDiffTask(baseBlockHash: Data, blockHash: Data) -> PeerTask
}

protocol IMasternodeListManager {
    func baseBlockHash() throws -> Data
    func updateList(masternodeListDiffMessage: MasternodeListDiffMessage) throws
}

protocol IQuorumListManager {
    /// Validates the quorum list of the diff. Returns the list to store, or nil when the diff carries no quorum commitment
    /// and the stored quorums stay as they are. Stores nothing itself.
    func updateList(masternodeListDiffMessage: MasternodeListDiffMessage) throws -> [Quorum]?
    func quorum(for requestID: Data, type: QuorumType) throws -> Quorum
}

protocol IMasternodeListSyncer {}

protocol IDashStorage {
    func masternodes() throws -> [Masternode]
    func quorums() throws -> [Quorum]
    func masternodeListState() throws -> MasternodeListState?
    /// Replaces the masternode list, the quorum list (when `quorums` is not nil) and moves the list state to them in one transaction,
    /// so the state never points past a stale masternode or quorum list.
    func save(masternodes: [Masternode], quorums: [Quorum]?, masternodeListState: MasternodeListState) throws

    func quorums(by type: QuorumType) throws -> [Quorum]
    func inputs(transactionHash: Data) throws -> [Input]

    func instantTransactionHashes() throws -> [Data]
    func add(instantTransactionHash: Data) throws

    func add(instantTransactionInput: InstantTransactionInput) throws
    /// Inserts the inputs in one transaction: all or none are stored
    func add(instantTransactionInputs: [InstantTransactionInput]) throws
    func removeInstantTransactionInputs(for txHash: Data) throws
    func instantTransactionInputs(for txHash: Data) throws -> [InstantTransactionInput]
    func instantTransactionInput(for inputTxHash: Data) throws -> InstantTransactionInput?

    var lastBlock: Block? { get throws }
    func block(byHash: Data) throws -> Block?

    func unspentOutputs() throws -> [UnspentOutput]
    func outputsCount(transactionHash: Data) throws -> Int

    func transactionExists(byHash: Data) throws -> Bool
    func transactionFullInfo(byHash hash: Data) throws -> FullTransactionForInfo?
}

protocol IInstantSendFactory {
    func instantTransactionInput(txHash: Data, inputTxHash: Data, voteCount: Int, blockHeight: Int?) -> InstantTransactionInput
}

protocol IMasternodeSortedList {
    var masternodes: [Masternode] { get }

    func add(masternodes: [Masternode])
    func removeAll()
    func remove(masternodes: [Masternode])
    func remove(by proRegTxHashes: [Data])
}

protocol IQuorumSortedList {
    var quorums: [Quorum] { get }

    func add(quorums: [Quorum])
    func removeAll()
    func remove(quorums: [Quorum])
    func remove(by pairs: [(type: UInt8, quorumHash: Data)])
}

protocol IMasternodeListMerkleRootCalculator {
    func calculateMerkleRoot(sortedMasternodes: [Masternode]) -> Data?
}

protocol IQuorumListMerkleRootCalculator {
    func calculateMerkleRoot(sortedQuorums: [Quorum]) -> Data?
}

protocol IMasternodeCbTxHasher {
    func hash(coinbaseTransaction: CoinbaseTransaction) -> Data
}

protocol IMasternodeSerializer {
    func serialize(masternode: Masternode) -> Data
}

protocol ICoinbaseTransactionSerializer {
    func serialize(coinbaseTransaction: CoinbaseTransaction) -> Data
}

protocol IMerkleRootCreator {
    func create(hashes: [Data]) -> Data?
}

protocol IInstantTransactionManager {
    func instantTransactionInputs(for txHash: Data, instantTransaction: FullTransaction?) throws -> [InstantTransactionInput]
    func updateInput(for inputTxHash: Data, transactionInputs: [InstantTransactionInput]) throws
    func isTransactionInstant(txHash: Data) -> Bool
    func isTransactionExists(txHash: Data) throws -> Bool
    func makeInstant(txHash: Data) throws
}

public protocol IInstantTransactionDelegate: AnyObject {
    func onUpdateInstant(transactionHash: Data)
}

protocol IInstantTransactionState {
    func set(hashes: [Data])
    func append(_ hash: Data)
    func contains(_ hash: Data) -> Bool
}

protocol IMasternodeParser {
    func parse(byteStream: ByteStream) throws -> Masternode
}

protocol IQuorumParser {
    func parse(byteStream: ByteStream) throws -> Quorum
}

protocol ITransactionLockVoteHandler {
    func handle(transaction: FullTransaction)
    func handle(lockVote: TransactionLockVoteMessage)
}

protocol IInstantSendLockHandler {
    func handle(transactionHash: Data)
    func handle(isLock: ISLockMessage)
}

protocol ITransactionLockVoteValidator {
    func validate(lockVote: TransactionLockVoteMessage) throws
}

protocol ITransactionLockVoteManager {
    var relayedLockVotes: Set<TransactionLockVoteMessage> { get }
    var checkedLockVotes: Set<TransactionLockVoteMessage> { get }
    func processed(lvHash: Data) -> Bool
    func add(relayed: TransactionLockVoteMessage)
    func add(checked: TransactionLockVoteMessage)

    func takeRelayedLockVotes(for txHash: Data) -> [TransactionLockVoteMessage]

    func validate(lockVote: TransactionLockVoteMessage) throws
}

protocol IInstantSendLockValidator {
    func validate(isLock: ISLockMessage) throws
}

protocol IInstantSendLockManager {
    var relayedLocks: [Data: ISLockMessage] { get }
    func add(relayed: ISLockMessage)

    func takeRelayedLock(for txHash: Data) -> ISLockMessage?

    func validate(isLock: ISLockMessage) throws
}
