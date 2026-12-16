import BitcoinCore
@testable import DashKit
import XCTest

final class CoinbaseTransactionTests: XCTestCase {
    private let marker: UInt8 = 0xA5

    private func littleEndian(_ value: some FixedWidthInteger) -> Data {
        withUnsafeBytes(of: value.littleEndian) { Data($0) }
    }

    /// A minimal transaction: one coinbase-style input, one empty output. Version 3, special transaction type 5 (coinbase).
    private var transactionBytes: Data {
        transactionBytes(version: 3 | (5 << 16))
    }

    private func transactionBytes(version: Int32) -> Data {
        var data = Data()
        data += littleEndian(version)
        data += Data([0x01]) // input count
        data += Data(repeating: 0, count: 32) // previous output hash
        data += littleEndian(UInt32.max) // previous output index
        data += Data([0x01, 0x51]) // signature script
        data += littleEndian(UInt32.max) // sequence
        data += Data([0x01]) // output count
        data += littleEndian(UInt64(5000))
        data += Data([0x00]) // empty locking script
        data += littleEndian(UInt32(0)) // lock time
        return data
    }

    private func payload(version: UInt16, height: UInt32 = 1_234_567) -> Data {
        var data = Data()
        data += littleEndian(version)
        data += littleEndian(height)
        data += Data(repeating: 0x11, count: 32) // merkleRootMNList

        if version >= 2 {
            data += Data(repeating: 0x22, count: 32) // merkleRootQuorums
        }

        if version >= 3 {
            data += Data([0x07]) // bestCLHeightDiff
            data += Data(repeating: 0x33, count: 96) // bestCLSignature
            data += littleEndian(UInt64(42)) // creditPoolBalance
        }

        return data
    }

    /// The coinbase bytes as they appear inside `mnlistdiff`, followed by one marker byte of the next field
    private func message(payload: Data, declaredSize: Int? = nil) -> Data {
        var data = transactionBytes
        data += Data([UInt8(declaredSize ?? payload.count)]) // VarInt, all sizes in these tests are below 0xFD
        data += payload
        data += Data([marker])
        return data
    }

    private func parse(_ data: Data) throws -> (CoinbaseTransaction, ByteStream) {
        let byteStream = ByteStream(data)
        return try (CoinbaseTransaction(byteStream: byteStream), byteStream)
    }

    func testVersion1() throws {
        let data = message(payload: payload(version: 1))
        let (coinbase, byteStream) = try parse(data)

        XCTAssertEqual(coinbase.version, 1)
        XCTAssertEqual(coinbase.height, 1_234_567)
        XCTAssertEqual(coinbase.merkleRootMNList, Data(repeating: 0x11, count: 32))
        XCTAssertNil(coinbase.merkleRootQuorums)
        XCTAssertNil(coinbase.bestCLSignature)
        XCTAssertTrue(coinbase.unknownPayloadTail.isEmpty)
        XCTAssertEqual(try byteStream.read(UInt8.self), marker)
        XCTAssertEqual(CoinbaseTransactionSerializer().serialize(coinbaseTransaction: coinbase), data.dropLast())
    }

    func testVersion2() throws {
        let data = message(payload: payload(version: 2))
        let (coinbase, byteStream) = try parse(data)

        XCTAssertEqual(coinbase.version, 2)
        XCTAssertEqual(coinbase.merkleRootQuorums, Data(repeating: 0x22, count: 32))
        XCTAssertNil(coinbase.bestCLSignature)
        XCTAssertEqual(try byteStream.read(UInt8.self), marker)
        XCTAssertEqual(CoinbaseTransactionSerializer().serialize(coinbaseTransaction: coinbase), data.dropLast())
    }

    func testVersion3() throws {
        let data = message(payload: payload(version: 3))
        let (coinbase, byteStream) = try parse(data)

        XCTAssertEqual(coinbase.version, 3)
        XCTAssertEqual(coinbase.bestCLHeightDiff, Data([0x07]))
        XCTAssertEqual(coinbase.bestCLSignature, Data(repeating: 0x33, count: 96))
        XCTAssertEqual(coinbase.creditPoolBalance, littleEndian(UInt64(42)))
        XCTAssertTrue(coinbase.unknownPayloadTail.isEmpty)
        XCTAssertEqual(try byteStream.read(UInt8.self), marker)
        XCTAssertEqual(CoinbaseTransactionSerializer().serialize(coinbaseTransaction: coinbase), data.dropLast())
    }

    func testUnknownTrailingPayloadBytesAreSkipped() throws {
        let tail = Data([0xDE, 0xAD, 0xBE, 0xEF, 0x01])
        let data = message(payload: payload(version: 4) + tail)
        let (coinbase, byteStream) = try parse(data)

        XCTAssertEqual(coinbase.version, 4)
        XCTAssertEqual(coinbase.creditPoolBalance, littleEndian(UInt64(42)))
        XCTAssertEqual(coinbase.unknownPayloadTail, tail)
        // the next field of the message is read from the right offset
        XCTAssertEqual(try byteStream.read(UInt8.self), marker)
        // the serialized transaction, and so its hash, stays byte-exact
        XCTAssertEqual(CoinbaseTransactionSerializer().serialize(coinbaseTransaction: coinbase), data.dropLast())
    }

    func testTransactionOfOtherTypeThrows() {
        // a plain version-3 transaction (type 0) and a special transaction of another type (1, ProRegTx)
        let versions: [Int32] = [3, 3 | (1 << 16)]
        for version in versions {
            var data = transactionBytes(version: version)
            let payload = payload(version: 2)
            data += Data([UInt8(payload.count)])
            data += payload

            XCTAssertThrowsError(try parse(data), "version \(version)") { error in
                guard case .notCoinbaseTransaction = error as? DashKitErrors.MasternodeListValidation else {
                    return XCTFail("unexpected error \(error)")
                }
            }
        }
    }

    func testDeclaredSizeBeyondRemainingBytesThrows() {
        // declares a v2 payload but carries only part of it, and the message ends there
        var data = transactionBytes
        data += Data([70])
        data += payload(version: 2).prefix(50)

        XCTAssertThrowsError(try parse(data))
    }

    func testPayloadShorterThanItsFieldsThrows() {
        // the declared size covers only part of the v2 fields; the read must not run into the next field
        let data = message(payload: payload(version: 2).prefix(50), declaredSize: 50)

        XCTAssertThrowsError(try parse(data))
    }
}
