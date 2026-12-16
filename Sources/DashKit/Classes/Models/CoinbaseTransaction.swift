import BitcoinCore
import Foundation
import HsExtensions

struct CoinbaseTransaction {
    static let specialTransactionType: UInt32 = 5

    let transaction: FullTransaction
    let coinbaseTransactionSize: Data
    let version: UInt16
    let height: UInt32
    let merkleRootMNList: Data
    let merkleRootQuorums: Data?
    var bestCLHeightDiff: Data?
    var bestCLSignature: Data?
    var creditPoolBalance: Data?
    /// Payload bytes after the fields known to this version (fields of a newer coinbase version). Kept so the serialized
    /// transaction, and so its hash, stays byte-exact.
    let unknownPayloadTail: Data

    init(transaction: FullTransaction, coinbaseTransactionSize: Data, version: UInt16, height: UInt32, merkleRootMNList: Data, merkleRootQuorums: Data? = nil, bestCLHeightDiff: Data?, bestCLSignature: Data?, creditPoolBalance: Data?, unknownPayloadTail: Data = Data()) {
        self.transaction = transaction
        self.coinbaseTransactionSize = coinbaseTransactionSize
        self.version = version
        self.height = height
        self.merkleRootMNList = merkleRootMNList
        self.merkleRootQuorums = merkleRootQuorums
        self.bestCLHeightDiff = bestCLHeightDiff
        self.bestCLSignature = bestCLSignature
        self.creditPoolBalance = creditPoolBalance
        self.unknownPayloadTail = unknownPayloadTail
    }

    init(byteStream: ByteStream) throws {
        transaction = try TransactionSerializer.deserialize(byteStream: byteStream, withoutWitness: true)

        // the upper 16 bits of a special transaction's version are its type; 5 is the coinbase (CbTx)
        guard UInt32(truncatingIfNeeded: transaction.header.version) >> 16 == CoinbaseTransaction.specialTransactionType else {
            throw DashKitErrors.MasternodeListValidation.notCoinbaseTransaction
        }

        let size = try byteStream.read(VarInt.self)
        coinbaseTransactionSize = size.data

        // The payload is bounded by its declared size, so the rest of the message stays aligned whatever the payload holds
        guard let payloadSize = Int(exactly: size.underlyingValue) else {
            throw BitcoinCoreErrors.Deserialization.invalidLength
        }
        let payload = try byteStream.subStream(count: payloadSize)

        version = try payload.read(UInt16.self)
        height = try payload.read(UInt32.self)
        merkleRootMNList = try payload.read(Data.self, count: 32)
        merkleRootQuorums = try version >= 2 ? payload.read(Data.self, count: 32) : nil

        if version >= 3 {
            let bestCLHeightDiffSize = try payload.read(VarInt.self)
            bestCLHeightDiff = bestCLHeightDiffSize.data

            bestCLSignature = try payload.read(Data.self, count: 96)
            creditPoolBalance = try payload.read(Data.self, count: 8)
        }

        unknownPayloadTail = try payload.read(Data.self, count: payload.availableBytes)
    }
}
