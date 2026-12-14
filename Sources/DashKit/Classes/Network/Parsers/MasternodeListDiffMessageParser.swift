import BitcoinCore
import Foundation
import HsExtensions

class MasternodeListDiffMessageParser: IMessageParser {
    private let masternodeParser: IMasternodeParser
    private let quorumParser: IQuorumParser

    var id: String { "mnlistdiff" }

    // version 2 + proRegTxHash 32 + confirmedHash 32 + ip 16 + port 2 + pubKeyOperator 48 + keyIDVoting 20 + isValid 1 (version 1, no type fields)
    private static let minMasternodeSize = 153
    // version 2 + type 1 + quorumHash 32 + signers VarInt 1 + validMembers VarInt 1 + publicKey 48 + vvecHash 32 + quorumSig 96 + sig 96
    // (no quorumIndex, empty signers/members bitsets)
    private static let minQuorumSize = 309

    init(masternodeParser: IMasternodeParser, quorumParser: IQuorumParser) {
        self.masternodeParser = masternodeParser
        self.quorumParser = quorumParser
    }

    func parse(data: Data) throws -> IMessage {
        let byteStream = ByteStream(data)

        let baseBlockHash = try byteStream.read(Data.self, count: 32)
        let blockHash = try byteStream.read(Data.self, count: 32)
        let totalTransactions = try byteStream.read(UInt32.self)
        // Counts are validated against the bytes left (minimum serialized item size) so a bogus count throws instead of trapping
        let merkleHashesCount = try UInt32(byteStream.readCount(maxItems: Int(UInt32.max), minItemSize: 32))

        var merkleHashes = [Data]()
        for _ in 0 ..< merkleHashesCount {
            try merkleHashes.append(byteStream.read(Data.self, count: 32))
        }

        let merkleFlagsCount = try UInt32(byteStream.readCount(maxItems: Int(UInt32.max), minItemSize: 1))
        let merkleFlags = try byteStream.read(Data.self, count: Int(merkleFlagsCount))
        let cbTx = try CoinbaseTransaction(byteStream: byteStream)

        let nVersion = try byteStream.read(UInt16.self)
        let deletedMNsCount = try UInt32(byteStream.readCount(maxItems: Int(UInt32.max), minItemSize: 32))
        var deletedMNs = [Data]()
        for _ in 0 ..< deletedMNsCount {
            try deletedMNs.append(byteStream.read(Data.self, count: 32))
        }

        let mnListCount = try UInt32(byteStream.readCount(maxItems: Int(UInt32.max), minItemSize: Self.minMasternodeSize))
        var mnList = [Masternode]()
        for _ in 0 ..< mnListCount {
            try mnList.append(masternodeParser.parse(byteStream: byteStream))
        }

        let deletedQuorumsCount = try byteStream.readCount(maxItems: Int.max, minItemSize: 33) // type + quorumHash
        var deletedQuorums = [(type: UInt8, quorumHash: Data)]()
        for _ in 0 ..< deletedQuorumsCount {
            try deletedQuorums.append((type: byteStream.read(UInt8.self), quorumHash: byteStream.read(Data.self, count: 32)))
        }

        let newQuorumsCount = try byteStream.readCount(maxItems: Int.max, minItemSize: Self.minQuorumSize)
        var quorumList = [Quorum]()
        for _ in 0 ..< newQuorumsCount {
            try quorumList.append(quorumParser.parse(byteStream: byteStream))
        }

        return MasternodeListDiffMessage(
            baseBlockHash: baseBlockHash,
            blockHash: blockHash,
            totalTransactions: totalTransactions,
            merkleHashesCount: merkleHashesCount,
            merkleHashes: merkleHashes,
            merkleFlagsCount: merkleFlagsCount,
            merkleFlags: merkleFlags,
            cbTx: cbTx,
            nVersion: nVersion,
            deletedMNsCount: deletedMNsCount,
            deletedMNs: deletedMNs,
            mnListCount: mnListCount,
            mnList: mnList,
            deletedQuorums: deletedQuorums,
            quorumList: quorumList
        )
    }
}
