import Foundation

/// Configure a verified address to enable email feedback.
struct SupportConfiguration: Sendable {
    let supportEmail: String?
    let repositoryURL: URL
    let issuesURL: URL
    let discussionsURL: URL
    let securityAdvisoryURL: URL
    let siteRootURL: URL

    static let current = SupportConfiguration(supportEmail: nil)

    init(supportEmail: String?,
         repositoryURL: URL = URL(string: "https://github.com/skago/personal-ledger")!,
         issuesURL: URL = URL(string: "https://github.com/skago/personal-ledger/issues/new/choose")!,
         discussionsURL: URL = URL(string: "https://github.com/skago/personal-ledger/discussions")!,
         securityAdvisoryURL: URL = URL(string: "https://github.com/skago/personal-ledger/security/advisories/new")!,
         siteRootURL: URL = URL(string: "https://skago.github.io/personal-ledger/")!) {
        self.supportEmail = supportEmail
        self.repositoryURL = repositoryURL
        self.issuesURL = issuesURL
        self.discussionsURL = discussionsURL
        self.securityAdvisoryURL = securityAdvisoryURL
        self.siteRootURL = siteRootURL
    }

    var configuredSupportEmail: String? {
        guard let value = supportEmail?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return nil }
        return value
    }

    var hasSupportEmail: Bool { configuredSupportEmail != nil }

    func privacyURL(for locale: Locale) -> URL {
        pageURL("privacy", locale: locale)
    }

    func supportPageURL(for locale: Locale) -> URL {
        pageURL("support", locale: locale)
    }

    private func pageURL(_ page: String, locale: Locale) -> URL {
        let base = siteRootURL.appendingPathComponent(page, isDirectory: true)
        let identifier = locale.identifier.lowercased()
        if identifier.hasPrefix("zh-hant") || identifier.contains("hant") {
            return base.appendingPathComponent("zh-Hant", isDirectory: true)
        }
        if identifier.hasPrefix("zh") {
            return base.appendingPathComponent("zh-Hans", isDirectory: true)
        }
        return base
    }
}
