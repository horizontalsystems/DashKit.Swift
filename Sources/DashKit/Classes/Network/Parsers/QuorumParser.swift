import BitcoinCore
import Foundation
import HsCryptoKit
import HsExtensions

class QuorumParser: IQuorumParser {
    let hasher: IDashHasher

    init(hasher: IDashHasher) {
        self.hasher = hasher
    }

    func parse(byteStream: ByteStream) throws -> Quorum {
        let versionData = try byteStream.read(Data.self, count: 2)
        let version = versionData.hs.to(type: UInt16.self).littleEndian

        let typeWithQuorumHash = try byteStream.read(Data.self, count: 33)
        let type = typeWithQuorumHash[0]
        let quorumHash = typeWithQuorumHash.subdata(in: Range(uncheckedBounds: (lower: 1, upper: 33)))

        var quorumIndexData: Data?
        var quorumIndex: UInt16?
        if version == 2 || version == 4 { // read v2 quorumIndex
            let indexData = try byteStream.read(Data.self, count: 2)
            quorumIndex = indexData.hs.to(type: UInt16.self).littleEndian
            quorumIndexData = indexData
        }

        let signerSizeVarInt = try byteStream.read(VarInt.self)
        guard let signerSize = Int(exactly: signerSizeVarInt.underlyingValue), signerSize <= Int.max - 7 else {
            throw BitcoinCoreErrors.Deserialization.invalidLength
        }

        let signers = try byteStream.read(Data.self, count: (signerSize + 7) / 8)

        let validMemberSizeVarInt = try byteStream.read(VarInt.self)
        guard let validMemberSize = Int(exactly: validMemberSizeVarInt.underlyingValue), validMemberSize <= Int.max - 7 else {
            throw BitcoinCoreErrors.Deserialization.invalidLength
        }

        let members = try byteStream.read(Data.self, count: (validMemberSize + 7) / 8)

        let quorumPublicKey = try byteStream.read(Data.self, count: 48)
        let quorumVvecHash = try byteStream.read(Data.self, count: 32)
        let quorumSig = try byteStream.read(Data.self, count: 96)
        let sig = try byteStream.read(Data.self, count: 96)

        var data = versionData +
            type +
            quorumHash
        if let index = quorumIndexData {
            data += index
        }
        data += signerSizeVarInt.data +
            signers +
            validMemberSizeVarInt.data +
            members +
            quorumPublicKey +
            quorumVvecHash +
            quorumSig +
            sig
        let hash = hasher.hash(data: data)
        return Quorum(hash: hash, version: version, type: type, quorumHash: quorumHash, typeWithQuorumHash: typeWithQuorumHash, quorumIndex: quorumIndex, signers: signers, validMembers: members, quorumPublicKey: quorumPublicKey, quorumVvecHash: quorumVvecHash, quorumSig: quorumSig, sig: sig)
    }
}
