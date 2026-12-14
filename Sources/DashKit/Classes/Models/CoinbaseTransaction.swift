import BitcoinCore
import Foundation
import HsExtensions

struct CoinbaseTransaction {
    private let coinbasePayloadSize = 70 // additional size of coinbase v2 parameters
    let transaction: FullTransaction
    let coinbaseTransactionSize: Data
    let version: UInt16
    let height: UInt32
    let merkleRootMNList: Data
    let merkleRootQuorums: Data?
    var bestCLHeightDiff: Data?
    var bestCLSignature: Data?
    var creditPoolBalance: Data?

    init(transaction: FullTransaction, coinbaseTransactionSize: Data, version: UInt16, height: UInt32, merkleRootMNList: Data, merkleRootQuorums: Data? = nil, bestCLHeightDiff: Data?, bestCLSignature: Data?, creditPoolBalance: Data?) {
        self.transaction = transaction
        self.coinbaseTransactionSize = coinbaseTransactionSize
        self.version = version
        self.height = height
        self.merkleRootMNList = merkleRootMNList
        self.merkleRootQuorums = merkleRootQuorums
        self.bestCLHeightDiff = bestCLHeightDiff
        self.bestCLSignature = bestCLSignature
        self.creditPoolBalance = creditPoolBalance
    }

    init(byteStream: ByteStream) throws {
        transaction = try TransactionSerializer.deserialize(byteStream: byteStream, withoutWitness: true)
        let size = try byteStream.read(VarInt.self)
        coinbaseTransactionSize = size.data
        version = try byteStream.read(UInt16.self)
        height = try byteStream.read(UInt32.self)
        merkleRootMNList = try byteStream.read(Data.self, count: 32)
        merkleRootQuorums = try version >= 2 ? byteStream.read(Data.self, count: 32) : nil

        if version >= 3 {
            let bestCLHeightDiffSize = try byteStream.read(VarInt.self)
            bestCLHeightDiff = bestCLHeightDiffSize.data

            bestCLSignature = try byteStream.read(Data.self, count: 96)
            creditPoolBalance = try byteStream.read(Data.self, count: 8)
        }

//        let needToRead = Int(size.underlyingValue) - coinbasePayloadSize
//        if needToRead > 0 {
//            _ = byteStream.read(Data.self, count: needToRead)
//        }
    }
}
