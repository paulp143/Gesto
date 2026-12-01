import Foundation
import Security

/// The designated requirement of the running app (issue #194). An update is only installed if the new app
/// satisfies it: the same bundle identifier and the same release certificate, which is also what keeps the
/// Accessibility permission across the update (docs/signing.md).
enum RunningAppSigning {
    /// The bundle identifier of release builds. Debug builds use `com.gesto.app.debug`.
    static let releaseBundleIdentifier = "com.gesto.app"

    /// True for an app that is signed with a certificate and has the release identifier. A Debug build, an
    /// ad-hoc signature (no certificate) or an unsigned app is not: there is nothing to compare an update with.
    static func isReleaseSigned(identifier: String?, certificateCount: Int) -> Bool {
        identifier == releaseBundleIdentifier && certificateCount > 0
    }

    /// The designated requirement of the running app as text, only if it is release-signed; otherwise nil.
    /// The text, not a `SecRequirement`, is passed around because Core Foundation types are not `Sendable`.
    static func releaseRequirementText() -> String? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }

        var information: CFDictionary?
        let flags = SecCSFlags(rawValue: UInt32(kSecCSSigningInformation))
        guard SecCodeCopySigningInformation(staticCode, flags, &information) == errSecSuccess,
              let dictionary = information as? [String: Any]
        else { return nil }
        let identifier = dictionary[kSecCodeInfoIdentifier as String] as? String
        let certificates = (dictionary[kSecCodeInfoCertificates as String] as? [Any])?.count ?? 0
        guard isReleaseSigned(identifier: identifier, certificateCount: certificates) else { return nil }

        var requirement: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(staticCode, [], &requirement) == errSecSuccess, let requirement
        else { return nil }
        var text: CFString?
        guard SecRequirementCopyString(requirement, [], &text) == errSecSuccess, let text else { return nil }
        return text as String
    }
}
