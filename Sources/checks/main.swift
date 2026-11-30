import Foundation

let t = CheckRunner()
coreSmokeChecks(t)
configChecks(t)
parserChecks(t)
tailerChecks(t)
inputChecks(t)
await webhookChecks(t)
supervisorChecks(t)
reviewFixChecks(t)
print("\(t.passes) passed, \(t.failures) failed")
exit(t.failures == 0 ? 0 : 1)
