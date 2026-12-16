import BitcoinCore

class ConfirmedUnspentOutputProvider {
    let storage: IDashStorage
    let confirmationsThreshold: Int

    init(storage: IDashStorage, confirmationsThreshold: Int) {
        self.storage = storage
        self.confirmationsThreshold = confirmationsThreshold
    }
}

extension ConfirmedUnspentOutputProvider: IUnspentOutputProvider {
    func spendableUtxo(filters: UtxoFilters) throws -> [UnspentOutput] {
        let lastBlockHeight = try storage.lastBlock?.height ?? 0

        // Output must have a public key, that is, must belong to the user
        return try storage.unspentOutputs().filter { utxo in
            guard isOutputConfirmed(unspentOutput: utxo, lastBlockHeight: lastBlockHeight) else {
                return false
            }

            if let scriptTypes = filters.scriptTypes, !scriptTypes.contains(utxo.output.scriptType) {
                return false
            }

            if let outputsCount = filters.maxOutputsCountForInputs,
               try storage.outputsCount(transactionHash: utxo.transaction.dataHash) > outputsCount
            {
                return false
            }

            return true
        }
    }

    func confirmedSpendableUtxo(filters: UtxoFilters) throws -> [UnspentOutput] {
        try spendableUtxo(filters: filters)
    }

    private func isOutputConfirmed(unspentOutput: UnspentOutput, lastBlockHeight: Int) -> Bool {
        guard let blockHeight = unspentOutput.blockHeight else {
            return false
        }

        return blockHeight <= lastBlockHeight - max(0, confirmationsThreshold) + 1
    }
}
