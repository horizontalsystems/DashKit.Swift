import Foundation

/// BlsKit hands the bytes to the BLS library, which throws an uncaught C++ exception (and aborts the app) on input of a wrong size.
/// Peer-supplied signatures and keys are checked against these sizes before `BlsKit.verify` is called.
enum BlsInput {
    static let messageDigestLength = 32
    static let publicKeyLength = 48
    static let signatureLength = 96

    static func isValid(messageDigest: Data, publicKey: Data, signature: Data) -> Bool {
        messageDigest.count == messageDigestLength && publicKey.count == publicKeyLength && signature.count == signatureLength
    }
}
