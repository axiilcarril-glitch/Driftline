import DriftlineCore

/// Owner 2026-12-02: the auto-lock rarity was a short list; anyone can type any number now.
@MainActor
func rarityInputChecks(_ t: CheckRunner) {
    t.run("auto-lock rarity: any number typed") {
        t.check("plain", RarityInput.parse("2500000") == 2_500_000)
        t.check("grouped", RarityInput.parse("2,500,000") == 2_500_000 && RarityInput.parse("2 500 000") == 2_500_000
                && RarityInput.parse("2.500.000") == 2_500_000)
        t.check("1 in …", RarityInput.parse("1 in 99,999") == 99_999)
        t.check("k / M / B", RarityInput.parse("750k") == 750_000 && RarityInput.parse("2.5M") == 2_500_000
                && RarityInput.parse("1b") == 1_000_000_000 && RarityInput.parse("1,5m") == 1_500_000)
        t.check("empty or 0: off", RarityInput.parse("") == 0 && RarityInput.parse("0") == 0)
        t.check("not a number: nil", RarityInput.parse("abc") == nil && RarityInput.parse("5x") == nil)
        t.check("shown back", RarityInput.format(2_500_000) == "2,500,000" && RarityInput.format(0) == "")
    }
}
