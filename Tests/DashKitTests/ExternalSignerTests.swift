import BitcoinCore
@testable import DashKit
import HdWalletKit
import HsCryptoKit
import XCTest

final class ExternalSignerTests: XCTestCase {
    private static let words = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about".components(separatedBy: " ")

    // Addresses of the mnemonic above at m/44'/coin'/account'/change/index, computed outside the kit (BIP32 and Base58Check)
    private static let mainNetFirstAddress = "XoJA8qE3N2Y3jMLEtZ3vcN42qseZ8LvFf5" // m/44'/5'/0'/0/0
    private static let mainNetFirstChangeAddress = "XeBdurzVrhrFtgqf9SxzQqvhHodb53njW4" // m/44'/5'/0'/1/0
    private static let mainNetSecondAccountAddress = "XfoXRyRePBFFhg7fKbsGRQBixHipJSGqNf" // m/44'/5'/1'/0/0
    private static let testNetFirstAddress = "yRd4FhXfVGHXpsuZXPNkMrfD9GVj46pnjt" // m/44'/1'/0'/0/0
    private static let recipient = "XbctnEsgWTn5j1co3emZynemxSFPqkLRKZ" // m/44'/5'/0'/0/1

    private let seed = Mnemonic.seed(mnemonic: ExternalSignerTests.words)!
    private let seedPath: SeedPath = DeprecatedSeedPath()
    private var walletIds = [String]()

    override func tearDownWithError() throws {
        let directory = try DirectoryHelper.directoryURL(for: "DashKit")
        for url in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) where walletIds.contains(where: { url.lastPathComponent.hasPrefix($0) }) {
            try? FileManager.default.removeItem(at: url)
        }
        walletIds = []
    }

    func testFirstAddressFromAccountPublicKey() throws {
        for (networkType, address) in [(Kit.NetworkType.mainNet, Self.mainNetFirstAddress), (.testNet, Self.testNetFirstAddress)] {
            let source = PublicKeySource(seed: seed, networkType: networkType)
            let accountPublicKey = try XCTUnwrap(source.accountPublicKey(account: 0))

            XCTAssertEqual(try Kit.firstAddress(accountPublicKey: accountPublicKey, networkType: networkType).stringValue, address, "\(networkType)")
            XCTAssertEqual(try Kit.firstAddress(seed: seed, networkType: networkType).stringValue, address, "\(networkType)")
        }

        let secondAccountPublicKey = try XCTUnwrap(PublicKeySource(seed: seed, networkType: .mainNet).accountPublicKey(account: 1))
        XCTAssertEqual(try Kit.firstAddress(accountPublicKey: secondAccountPublicKey, networkType: .mainNet).stringValue, Self.mainNetSecondAccountAddress)

        // a key below the account level is refused, not turned into an address of another path
        XCTAssertThrowsError(try Kit.firstAddress(accountPublicKey: secondAccountPublicKey.derived(at: 0), networkType: .mainNet)) {
            XCTAssertEqual($0 as? BitcoinCoreBuilder.BuildError, .notSupported)
        }
    }

    func testKitFromPublicKeySourceHasTheKeysAndAddressesOfTheSeedKit() throws {
        let seedWalletId = newWalletId()
        let sourceWalletId = newWalletId()
        let seedKit = try seedPath.kit(seed: seed, walletId: seedWalletId)
        let sourceKit = try Kit(publicKeySource: PublicKeySource(seed: seed, networkType: .mainNet), inputSigner: nil, walletId: sourceWalletId, confirmationsThreshold: 1, logger: nil)

        XCTAssertEqual(sourceKit.receiveAddress(), Self.mainNetFirstAddress)
        XCTAssertEqual(seedKit.receiveAddress(), Self.mainNetFirstAddress)
        XCTAssertEqual(try sourceKit.bitcoinCore.address(from: sourceKit.changePublicKey()).stringValue, Self.mainNetFirstChangeAddress)
        XCTAssertEqual(try sourceKit.changePublicKey().raw, try seedKit.changePublicKey().raw)
        XCTAssertTrue(sourceKit.watchAccount)

        // every key the kit derived and stored: both chains of every discovered account
        let seedKeys = try storage(walletId: seedWalletId).publicKeys().sorted { $0.path < $1.path }
        let sourceKeys = try storage(walletId: sourceWalletId).publicKeys().sorted { $0.path < $1.path }

        XCTAssertGreaterThanOrEqual(seedKeys.count, 40)
        XCTAssertEqual(sourceKeys.map(\.path), seedKeys.map(\.path))
        XCTAssertEqual(sourceKeys.map(\.raw), seedKeys.map(\.raw))
    }

    func testKitWithInputSignerOpensTheSeedKitDatabaseAndSignsTheSameTransaction() async throws {
        let walletId = newWalletId()

        var seedKit: Kit? = try seedPath.kit(seed: seed, walletId: walletId)
        try fund(kit: XCTUnwrap(seedKit), walletId: walletId)
        let seedTransaction = try seedPath.signedTransaction(kit: XCTUnwrap(seedKit), params: Self.sendParameters())
        seedKit = nil

        let signer = InputSigner(seed: seed)
        let kit = try Kit(publicKeySource: PublicKeySource(seed: seed, networkType: .mainNet), inputSigner: signer, walletId: walletId, confirmationsThreshold: 1, logger: nil)

        // the outputs stored through the seed kit are there: it is the same database
        XCTAssertFalse(kit.watchAccount)
        XCTAssertEqual(kit.balance.spendable, 200_000)
        XCTAssertEqual(try kit.unspentOutputs(filters: UtxoFilters()).count, 2)

        let transaction = try await kit.signedTransaction(params: Self.sendParameters())

        XCTAssertEqual(seedTransaction.inputs.count, 2)
        XCTAssertEqual(TransactionSerializer.serialize(transaction: transaction), TransactionSerializer.serialize(transaction: seedTransaction))
        XCTAssertEqual(transaction.header.dataHash, seedTransaction.header.dataHash)

        // one call for the transaction, with a request for the receive key and one for the change key
        XCTAssertEqual(signer.calls.count, 1)
        XCTAssertEqual(Set(signer.calls.first?.map(\.external) ?? []), [true, false])
        XCTAssertEqual(Set(signer.calls.first?.map(\.scheme) ?? []), [.ecdsa])

        XCTAssertThrowsError(try seedPath.signedTransaction(kit: kit, params: Self.sendParameters())) {
            XCTAssertEqual($0 as? BitcoinCore.SendError, .asyncSignerRequired)
        }
    }

    func testKitFromAccountPublicKeyWithInputSignerSignsTheSameTransaction() async throws {
        let walletId = newWalletId()

        var seedKit: Kit? = try seedPath.kit(seed: seed, walletId: walletId)
        try fund(kit: XCTUnwrap(seedKit), walletId: walletId)
        let seedTransaction = try seedPath.signedTransaction(kit: XCTUnwrap(seedKit), params: Self.sendParameters())
        seedKit = nil

        let accountPublicKey = try XCTUnwrap(PublicKeySource(seed: seed, networkType: .mainNet).accountPublicKey(account: 0))
        let kit = try Kit(extendedKey: .public(key: accountPublicKey), inputSigner: InputSigner(seed: seed), walletId: walletId, confirmationsThreshold: 1, logger: nil)

        let transaction = try await kit.signedTransaction(params: Self.sendParameters())

        XCTAssertFalse(kit.watchAccount)
        XCTAssertEqual(TransactionSerializer.serialize(transaction: transaction), TransactionSerializer.serialize(transaction: seedTransaction))
    }
}

extension ExternalSignerTests {
    private static func sendParameters() -> SendParameters {
        SendParameters(address: recipient, value: 150_000, feeRate: 5, sortType: .bip69)
    }

    private func newWalletId() -> String {
        let walletId = UUID().uuidString
        walletIds.append(walletId)
        return walletId
    }

    private func storage(walletId: String) throws -> DashGrdbStorage {
        // the file name the kit gives its database: wallet id, network and sync mode, nothing about the kind of key
        let url = try DirectoryHelper.directoryURL(for: "DashKit").appendingPathComponent("\(walletId)-mainNet-api")
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        return try DashGrdbStorage(databaseFilePath: url.path)
    }

    /// Stores a confirmed transaction that pays 100 000 duffs to the first receive key and 100 000 duffs to the first change key.
    private func fund(kit: Kit, walletId: String) throws {
        let storage = try storage(walletId: walletId)

        let outputs = try [kit.receivePublicKey(), kit.changePublicKey()].enumerated().map { index, publicKey in
            let address = try kit.bitcoinCore.address(from: publicKey)
            return Output(withValue: 100_000, index: index, lockingScript: address.lockingScript, type: .p2pkh, address: address.stringValue, lockingScriptPayload: address.lockingScriptPayload, publicKey: publicKey)
        }

        let header = Transaction(version: 1, lockTime: 0, timestamp: 1_700_000_000)
        header.blockHash = try XCTUnwrap(storage.lastBlock).headerHash
        header.isMine = true

        try storage.add(transaction: FullTransaction(header: header, inputs: [], outputs: outputs))
    }
}

/// The seed-based API is deprecated; it is reached through a protocol so that the reference path compiles without warnings.
private protocol SeedPath {
    func kit(seed: Data, walletId: String) throws -> Kit
    func signedTransaction(kit: Kit, params: SendParameters) throws -> FullTransaction
}

private struct DeprecatedSeedPath: SeedPath {
    @available(*, deprecated)
    func kit(seed: Data, walletId: String) throws -> Kit {
        try Kit(seed: seed, walletId: walletId, confirmationsThreshold: 1, logger: nil)
    }

    @available(*, deprecated)
    func signedTransaction(kit: Kit, params: SendParameters) throws -> FullTransaction {
        try kit.signedTransaction(params: params)
    }
}

private func hdWallet(seed: Data, networkType: Kit.NetworkType = .mainNet) -> HDWallet {
    HDWallet(seed: seed, coinType: networkType.network.coinType, xPrivKey: HDExtendedKeyVersion.xprv.rawValue, purpose: .bip44)
}

/// What the app provides: the account-level extended public keys, derived outside the kit.
private final class PublicKeySource: IHDPublicKeySource, @unchecked Sendable {
    private let keys: [HDPublicKey]

    init(seed: Data, networkType: Kit.NetworkType, accounts: Int = 10) {
        let wallet = hdWallet(seed: seed, networkType: networkType)
        keys = (0 ..< accounts).map { try! wallet.privateKey(account: $0).publicKey() }
    }

    func accountPublicKey(account: Int) -> HDPublicKey? {
        keys.indices.contains(account) ? keys[account] : nil
    }

    func requestAccountPublicKey(account _: Int) {}
}

/// What the app provides: signatures made outside the kit, with the key at the path the request names.
private final class InputSigner: ITransactionInputSigner, @unchecked Sendable {
    private let wallet: HDWallet
    private let lock = NSLock()
    private var _calls = [[InputSigningRequest]]()

    init(seed: Data) {
        wallet = hdWallet(seed: seed)
    }

    var calls: [[InputSigningRequest]] {
        lock.lock()
        defer { lock.unlock() }
        return _calls
    }

    func sign(_ requests: [InputSigningRequest]) async throws -> [Data] {
        record(requests)

        return try requests.map { request in
            guard request.scheme == .ecdsa else {
                throw BitcoinCore.SendError.invalidSignature(inputIndex: 0)
            }

            let privateKey = try wallet.privateKey(account: request.account, index: request.index, chain: request.external ? .external : .internal).raw
            return try Crypto.sign(data: request.digest, privateKey: privateKey, compact: true)
        }
    }

    private func record(_ requests: [InputSigningRequest]) {
        lock.lock()
        defer { lock.unlock() }
        _calls.append(requests)
    }
}
