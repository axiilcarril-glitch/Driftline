import Foundation
import DriftlineCore

@MainActor
func updateChecks(_ t: CheckRunner) {
    t.run("updates") {
        let json = #"""
        {"tag_name":"v0.2.0","body":"Fishing!","assets":[
          {"name":"notes.txt","browser_download_url":"https://github.com/alice/Driftline/releases/download/v0.2.0/notes.txt"},
          {"name":"Driftline-0.2.0.zip","browser_download_url":"https://github.com/alice/Driftline/releases/download/v0.2.0/Driftline-0.2.0.zip"}]}
        """#
        let r = ReleaseInfo.parse(Data(json.utf8), owner: "alice", repo: "Driftline")
        t.check("parses version and zip asset", r?.version == "0.2.0" && r?.zipURL.lastPathComponent == "Driftline-0.2.0.zip", "\(String(describing: r))")

        let foreign = json.replacingOccurrences(of: "github.com/alice/Driftline", with: "github.com/mallory/Driftline")
        t.check("asset from another repo is refused", ReleaseInfo.parse(Data(foreign.utf8), owner: "alice", repo: "Driftline") == nil)
        let offsite = json.replacingOccurrences(of: "https://github.com/alice/Driftline/releases/download/v0.2.0/Driftline-0.2.0.zip", with: "https://example.com/Driftline.zip")
        t.check("asset hosted elsewhere is refused", ReleaseInfo.parse(Data(offsite.utf8), owner: "alice", repo: "Driftline") == nil)

        t.check("newer version detected", Version.isNewer("0.2.0", than: "0.1.0") && Version.isNewer("0.10.0", than: "0.9.9"))
        t.check("same or older is not newer", !Version.isNewer("0.1.0", than: "0.1.0") && !Version.isNewer("0.0.9", than: "0.1.0"))

        // Signature check against real apps on this Mac.
        let calculator = URL(fileURLWithPath: "/System/Applications/Calculator.app")
        t.check("Apple app satisfies 'anchor apple'", SignatureCheck.satisfies(appAt: calculator, requirement: "anchor apple"))
        t.check("Apple app fails a Driftline requirement",
                !SignatureCheck.satisfies(appAt: calculator, requirement: #"identifier "io.github.driftline.app" and certificate leaf = H"1dce556e3067b9ec02673a9915bf0254f6be7512""#))
        t.check("garbage requirement is refused", !SignatureCheck.satisfies(appAt: calculator, requirement: "this is not a requirement"))
    }
}
