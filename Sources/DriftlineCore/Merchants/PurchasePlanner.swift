/// How many of one shop item to buy right now.
public enum PurchasePlanner {
    public static func quantity(wish: WishItem, boughtThisSession: Int, stock: Int, unitPrice: Int, coins: Int, minCoins: Int) -> Int {
        guard stock > 0 else { return 0 }
        let wanted = wish.max ? Int.max : Swift.max(0, wish.amount - boughtThisSession)
        let affordable = unitPrice > 0 ? Swift.max(0, coins - minCoins) / unitPrice : Int.max
        return Swift.min(wanted, stock, affordable)
    }
}
