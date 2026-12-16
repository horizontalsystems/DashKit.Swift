import BlsKit

class InstantSendLockValidator: IInstantSendLockValidator {
    private let quorumListManager: IQuorumListManager
    private let hasher: IDashHasher

    init(quorumListManager: IQuorumListManager, hasher: IDashHasher) {
        self.quorumListManager = quorumListManager
        self.hasher = hasher
    }

    func validate(isLock: ISLockMessage) throws {
        // 01. Get quorum for islock requestID
        let quorum = try quorumListManager.quorum(for: isLock.requestID, type: QuorumType.quorum50_60)

        // 02. Make signId data to verify signature
        var signId = quorum.typeWithQuorumHash +
            isLock.requestID +
            isLock.txHash
        signId = hasher.hash(data: signId)

        // 03. Verify signature by BLS
        guard BlsInput.isValid(messageDigest: signId, publicKey: quorum.quorumPublicKey, signature: isLock.sign) else {
            throw DashKitErrors.ISLockValidation.signatureNotValid
        }

        let verified = BlsKit.verify(signId, publicKey: quorum.quorumPublicKey, signature: isLock.sign)

        guard verified else {
            throw DashKitErrors.ISLockValidation.signatureNotValid
        }
    }
}
