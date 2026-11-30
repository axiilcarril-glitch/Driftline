import Foundation
import Security

/// Code-signature checks used to accept only updates signed like the running app.
public enum SignatureCheck {
    /// True if the app bundle is validly signed and satisfies the requirement text.
    public static func satisfies(appAt url: URL, requirement: String) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return false }
        var req: SecRequirement?
        guard SecRequirementCreateWithString(requirement as CFString, [], &req) == errSecSuccess, let req else { return false }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        return SecStaticCodeCheckValidity(code, flags, req) == errSecSuccess
    }

    /// The running app's own designated requirement as text (nil when unsigned or ad-hoc).
    public static func ownRequirement() -> String? {
        var me: SecCode?
        guard SecCodeCopySelf([], &me) == errSecSuccess, let me else { return nil }
        var staticMe: SecStaticCode?
        guard SecCodeCopyStaticCode(me, [], &staticMe) == errSecSuccess, let staticMe else { return nil }
        var req: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(staticMe, [], &req) == errSecSuccess, let req else { return nil }
        var text: CFString?
        guard SecRequirementCopyString(req, [], &text) == errSecSuccess, let s = text as String? else { return nil }
        // Ad-hoc builds have a cdhash-only requirement: accepting it would mean "only this exact build".
        return s.contains("certificate") ? s : nil
    }
}

extension SignatureCheck {
    /// The update's app must be a real folder inside the download folder: not a symbolic link
    /// (which would pass the signature check by pointing at the installed app).
    public static func isRealBundle(_ url: URL, within dir: URL) -> Bool {
        guard let v = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey]),
              v.isSymbolicLink != true, v.isDirectory == true else { return false }
        let real = url.resolvingSymlinksInPath().standardizedFileURL.path
        let base = dir.resolvingSymlinksInPath().standardizedFileURL.path
        return real.hasPrefix(base + "/")
    }
}
