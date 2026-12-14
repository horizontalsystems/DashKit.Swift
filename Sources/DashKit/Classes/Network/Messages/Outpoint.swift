import BitcoinCore
import Foundation

class Outpoint {
    let txHash: Data
    let vout: UInt32

    init(txHash: Data, vout: UInt32) {
        self.txHash = txHash
        self.vout = vout
    }

    init(byteStream: ByteStream) throws {
        txHash = try byteStream.read(Data.self, count: 32)
        vout = try byteStream.read(UInt32.self)
    }
}
