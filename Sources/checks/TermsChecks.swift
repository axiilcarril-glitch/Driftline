import Foundation
import DriftlineCore

@MainActor
func termsChecks(_ t: CheckRunner) {
    t.run("terms") {
        var c = AppConfig()
        t.check("fresh install must accept terms", c.needsTermsAcceptance)
        c.acceptedTermsVersion = Legal.termsVersion
        t.check("accepted current terms", !c.needsTermsAcceptance)
        c.acceptedTermsVersion = Legal.termsVersion - 1
        t.check("older acceptance asks again", c.needsTermsAcceptance)
        let d = tempDir()
        try Data(#"{"userInputPauseSeconds": 4}"#.utf8).write(to: d.appendingPathComponent("config.json"))
        t.check("config from before terms existed asks", ConfigStore(directory: d).load().config.needsTermsAcceptance)
    }
}

@MainActor
func secretChecks(_ t: CheckRunner) {
    t.run("secrets") {
        let d = tempDir()
        var c = AppConfig()
        c.webhooks = [WebhookConfig(name: "w", url: "https://discord.com/api/webhooks/1/secret")]
        try ConfigStore(directory: d).save(c)
        let attrs = try FileManager.default.attributesOfItem(atPath: d.appendingPathComponent("config.json").path)
        let perms = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
        t.check("config file readable only by its owner", perms == 0o600, String(perms, radix: 8))
    }
}
