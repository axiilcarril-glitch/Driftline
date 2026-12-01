/// How many of one shop item to buy right now.
public enum PurchasePlanner {
    public static func quantity(wish: WishItem, boughtThisSession: Int, stock: Int, unitPrice: Int, coins: Int, minCoins: Int) -> Int {
        // An unreadable price would skip the coin minimum: buy nothing (review 2026-12-01).
        guard stock > 0, unitPrice > 0 else { return 0 }
        let wanted = wish.max ? Int.max : Swift.max(0, wish.amount - boughtThisSession)
        let affordable = Swift.max(0, coins - minCoins) / unitPrice
        return Swift.min(wanted, stock, affordable)
    }
}
