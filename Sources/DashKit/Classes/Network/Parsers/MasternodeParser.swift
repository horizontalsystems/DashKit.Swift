import BitcoinCore
import Foundation

class MasternodeParser: IMasternodeParser {
    let hasher: IDashHasher

    init(hasher: IDashHasher) {
        self.hasher = hasher
    }

    func parse(byteStream: ByteStream) throws -> Masternode {
        let nVersion = try byteStream.read(UInt16.self)
        let proRegTxHash = try byteStream.read(Data.self, count: 32)
        let confirmedHash = try byteStream.read(Data.self, count: 32)
        let ipAddress = try byteStream.read(Data.self, count: 16)
        let port = try byteStream.read(UInt16.self)
        let pubKeyOperator = try byteStream.read(Data.self, count: 48)
        let keyIDVoting = try byteStream.read(Data.self, count: 20)
        let isValid = try byteStream.read(UInt8.self) != 0
        var type: UInt16?
        var platformHTTPPort: UInt16?
        var platformNodeID: Data?
        if nVersion >= 2 {
            let typeInt = try byteStream.read(UInt16.self)
            type = typeInt
            if typeInt == 1 {
                platformHTTPPort = try byteStream.read(UInt16.self)
                platformNodeID = try byteStream.read(Data.self, count: 20)
            }
        }

        let confirmedHashWithProRegTxHash = hasher.hash(data: proRegTxHash + confirmedHash)

        return Masternode(nVersion: nVersion, proRegTxHash: proRegTxHash, confirmedHash: confirmedHash, confirmedHashWithProRegTxHash: confirmedHashWithProRegTxHash, ipAddress: ipAddress, port: port, pubKeyOperator: pubKeyOperator, keyIDVoting: keyIDVoting, isValid: isValid, type: type, platformHTTPPort: platformHTTPPort, platformNodeID: platformNodeID)
    }
}
