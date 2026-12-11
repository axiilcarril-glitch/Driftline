import DriftlineCore

/// Owner 2026-12-08: from 09:44 Collection never opened again (the click only lit the book), so
/// selling and the return to fishing failed every time. Rejoin the private server after 3 misses in a
/// row, at most once every 30 minutes so it can never loop on rejoins.
@MainActor
func collectionWatchChecks(_ t: CheckRunner) {
    t.run("Collection won't open: rejoin after 3 misses in a row") {
        var w = CollectionWatch()
        t.check("1st miss: no rejoin", !w.missed(at: 0))
        t.check("2nd miss: no rejoin", !w.missed(at: 60))
        t.check("3rd miss: rejoin", w.missed(at: 120))
        t.check("right after a rejoin: counts again from zero", !w.missed(at: 200) && !w.missed(at: 260))
        t.check("3 more within 30 minutes: no second rejoin", !w.missed(at: 320))
        t.check("after 30 minutes: rejoin again", w.missed(at: 120 + 1800))

        var o = CollectionWatch()
        _ = o.missed(at: 0); _ = o.missed(at: 10)
        o.opened()
        t.check("an open in between: starts over", !o.missed(at: 20) && !o.missed(at: 30) && o.missed(at: 40))
    }
}
