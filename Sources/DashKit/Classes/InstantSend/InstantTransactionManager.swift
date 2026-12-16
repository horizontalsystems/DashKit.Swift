import BitcoinCore
import Foundation
import HsToolKit

class InstantTransactionManager {
    private let state: IInstantTransactionState

    enum InstantSendHandleError: Error {
        case instantTransactionNotExist
    }

    private let storage: IDashStorage
    private let instantSendFactory: IInstantSendFactory
    private let logger: Logger?

    init(storage: IDashStorage, instantSendFactory: IInstantSendFactory, instantTransactionState: IInstantTransactionState, logger: Logger? = nil) throws {
        self.storage = storage
        self.instantSendFactory = instantSendFactory
        state = instantTransactionState
        self.logger = logger

        try state.set(hashes: storage.instantTransactionHashes())
    }

    private func makeInputs(for txHash: Data, inputs: [Input]) throws -> [InstantTransactionInput] {
        let instantInputs = inputs.map { input in
            instantSendFactory.instantTransactionInput(txHash: txHash, inputTxHash: input.previousOutputTxHash, voteCount: 0, blockHeight: nil)
        }

        try storage.add(instantTransactionInputs: instantInputs)
        return instantInputs
    }
}

extension InstantTransactionManager: IInstantTransactionManager {
    func instantTransactionInputs(for txHash: Data, instantTransaction: FullTransaction?) throws -> [InstantTransactionInput] {
        // check if inputs already created
        let inputs = try storage.instantTransactionInputs(for: txHash)
        if !inputs.isEmpty {
            return inputs
        }

        // if not check coming ix
        if let transaction = instantTransaction {
            return try makeInputs(for: txHash, inputs: transaction.inputs)
        }

        // if we can't get inputs and ix is null, try get tx inputs from db
        return try makeInputs(for: txHash, inputs: storage.inputs(transactionHash: txHash))
    }

    func updateInput(for inputTxHash: Data, transactionInputs: [InstantTransactionInput]) throws {
        var updatedInputs = transactionInputs
        guard let inputIndex = transactionInputs.firstIndex(where: { $0.inputTxHash == inputTxHash }) else {
            // can't find input for this vote. Ignore it
            throw DashKitErrors.LockVoteValidation.txInputNotFound
        }
        let input = transactionInputs[inputIndex]
        let increasedInput = instantSendFactory.instantTransactionInput(txHash: input.txHash, inputTxHash: input.inputTxHash, voteCount: input.voteCount + 1, blockHeight: input.blockHeight)
        try storage.add(instantTransactionInput: increasedInput)

        updatedInputs[inputIndex] = increasedInput
        if (updatedInputs.filter { $0.voteCount < InstantSend.requiredVoteCount }).isEmpty {
            // stored first: the in-memory state only reports what is persisted
            try storage.add(instantTransactionHash: input.txHash)
            state.append(input.txHash)

            // only a cleanup: the transaction is instant already, and the caller still reports it
            do {
                try storage.removeInstantTransactionInputs(for: input.txHash)
            } catch {
                logger?.storageError(error, context: ["InstantTransactionManager", "removeInstantTransactionInputs"])
            }
        }
    }

    func isTransactionInstant(txHash: Data) -> Bool {
        state.contains(txHash)
    }

    func isTransactionExists(txHash: Data) throws -> Bool {
        try storage.transactionExists(byHash: txHash)
    }

    func makeInstant(txHash: Data) throws {
        // stored first: the in-memory state only reports what is persisted
        try storage.add(instantTransactionHash: txHash)
        state.append(txHash)
    }
}
