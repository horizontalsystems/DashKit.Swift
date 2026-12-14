import BitcoinCore
import Foundation
import HsExtensions

class ISLockParser: IMessageParser {
    let id = "islock"

    let hasher: IDashHasher

    init(hasher: IDashHasher) {
        self.hasher = hasher
    }

    func parse(data: Data) throws -> IMessage {
        let byteStream = ByteStream(data)

        let inputCountVarInt = try byteStream.read(VarInt.self)
        guard let inputsCount = Int(exactly: inputCountVarInt.underlyingValue), inputsCount <= byteStream.availableBytes / 36 else { // outpoint: 32 + 4
            throw BitcoinCoreErrors.Deserialization.tooManyItems
        }

        var outpoints = [Outpoint]()
        for _ in 0 ..< inputsCount {
            try outpoints.append(Outpoint(byteStream: byteStream))
        }

        let txHash = try byteStream.read(Data.self, count: 32)
        let sign = try byteStream.read(Data.self, count: 96)

        let command = VarInt(id.count).data + (id.data(using: .ascii) ?? Data())

        // requestId - parameter to found quorum. 'islock' + count of inputs + each inputs(outpoint)
        var requestID = command + inputCountVarInt.data
        for outpoint in outpoints {
            requestID += outpoint.txHash + Data(from: outpoint.vout) // TODO: check little or big endian
        }
        requestID = hasher.hash(data: requestID)

        let hash = hasher.hash(data: data)
        return ISLockMessage(inputs: outpoints, txHash: txHash, sign: sign, hash: hash, requestID: requestID)
    }
}
