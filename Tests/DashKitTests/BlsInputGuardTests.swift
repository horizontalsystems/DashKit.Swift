import BitcoinCore
@testable import DashKit
import GRDB
import XCTest

final class BlsInputGuardTests: XCTestCase {
    private let digest = Data(repeating: 1, count: 32)
    private let publicKey = Data(repeating: 2, count: 48)
    private let signature = Data(repeating: 3, count: 96)

    func testExpectedSizesAreAccepted() {
        XCTAssertTrue(BlsInput.isValid(messageDigest: digest, publicKey: publicKey, signature: signature))
    }

    func testWrongSizesAreRejected() {
        for count in [0, 31, 33, 64] {
            XCTAssertFalse(BlsInput.isValid(messageDigest: Data(repeating: 1, count: count), publicKey: publicKey, signature: signature), "digest \(count)")
        }
        for count in [0, 47, 49, 96] {
            XCTAssertFalse(BlsInput.isValid(messageDigest: digest, publicKey: Data(repeating: 2, count: count), signature: signature), "public key \(count)")
        }
        for count in [0, 95, 97, 1000] {
            XCTAssertFalse(BlsInput.isValid(messageDigest: digest, publicKey: publicKey, signature: Data(repeating: 3, count: count)), "signature \(count)")
        }
    }

    /// `BlsKit.verify` would raise an uncaught C++ exception for these inputs; the validator must throw before reaching it
    func testInstantSendLockValidatorRejectsWrongSizesBeforeVerifying() throws {
        let cases: [(quorumPublicKey: Data, sign: Data, hashSize: Int)] = [
            (publicKey, Data(repeating: 3, count: 200), 32), // oversized signature from a peer
            (publicKey, Data(repeating: 3, count: 95), 32),
            (Data(repeating: 2, count: 47), signature, 32),
            (publicKey, signature, 20), // digest of a wrong size
        ]

        for (quorumPublicKey, sign, hashSize) in cases {
            let quorumListManager = try FakeQuorumListManager(quorumPublicKey: quorumPublicKey)
            let validator = InstantSendLockValidator(quorumListManager: quorumListManager, hasher: FakeHasher(size: hashSize))
            let isLock = ISLockMessage(inputs: [], txHash: Data(repeating: 4, count: 32), sign: sign, hash: Data(repeating: 5, count: 32), requestID: Data(repeating: 6, count: 32))

            XCTAssertThrowsError(try validator.validate(isLock: isLock)) { error in
                guard case .signatureNotValid = error as? DashKitErrors.ISLockValidation else {
                    return XCTFail("unexpected error \(error)")
                }
            }
        }
    }
}

private struct FakeHasher: IDashHasher {
    let size: Int

    func hash(data _: Data) -> Data {
        Data(repeating: 7, count: size)
    }
}

private class FakeQuorumListManager: IQuorumListManager {
    private let quorum: Quorum

    init(quorumPublicKey: Data) throws {
        let row: Row = [
            "hash": Data(repeating: 8, count: 32),
            "version": 1,
            "type": 1,
            "quorumHash": Data(repeating: 9, count: 32),
            "typeWithQuorumHash": Data(repeating: 10, count: 33),
            "quorumIndex": nil,
            "signers": Data(),
            "validMembers": Data(),
            "quorumPublicKey": quorumPublicKey,
            "quorumVvecHash": Data(repeating: 11, count: 32),
            "quorumSig": Data(repeating: 12, count: 96),
            "sig": Data(repeating: 13, count: 96),
        ]
        quorum = try Quorum(row: row)
    }

    func updateList(masternodeListDiffMessage _: MasternodeListDiffMessage) throws -> [Quorum]? {
        nil
    }

    func quorum(for _: Data, type _: QuorumType) throws -> Quorum {
        quorum
    }
}
