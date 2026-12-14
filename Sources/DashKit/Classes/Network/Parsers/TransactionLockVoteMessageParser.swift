import BitcoinCore
import Foundation
import HsCryptoKit
import HsExtensions

class TransactionLockVoteMessageParser: IMessageParser {
    var id: String { "txlvote" }

    func parse(data: Data) throws -> IMessage {
        let byteStream = ByteStream(data)

        let txHash = try byteStream.read(Data.self, count: 32)
        let outpoint = try Outpoint(byteStream: byteStream)
        let outpointMasternode = try Outpoint(byteStream: byteStream)
        let quorumModifierHash = try byteStream.read(Data.self, count: 32)
        let masternodeProTxHash = try byteStream.read(Data.self, count: 32)
        let signatureLength = try byteStream.read(VarInt.self)
        guard let signatureSize = Int(exactly: signatureLength.underlyingValue) else {
            throw BitcoinCoreErrors.Deserialization.invalidLength
        }
        let vchMasternodeSignature = try byteStream.read(Data.self, count: signatureSize)

        let hash = Crypto.doubleSha256(data.prefix(168))

        return TransactionLockVoteMessage(txHash: txHash,
                                          outpoint: outpoint,
                                          outpointMasternode: outpointMasternode,
                                          quorumModifierHash: quorumModifierHash,
                                          masternodeProTxHash: masternodeProTxHash,
                                          vchMasternodeSignature: vchMasternodeSignature, hash: hash)
    }
}
