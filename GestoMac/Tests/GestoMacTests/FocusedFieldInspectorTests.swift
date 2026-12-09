import Testing

@Suite("Typing target rules")
struct FocusedFieldInspectorTests {
    private func field(_ bundle: String?, _ role: String?, _ subrole: String?) -> FocusedField {
        FocusedField(bundleIdentifier: bundle, role: role, subrole: subrole)
    }

    @Test func spotlightAcceptsItsSearchFieldOnMacOS26() {
        #expect(TypingTargetRule.spotlight.accepts(field("com.apple.campo", "AXTextField", "AXSearchField")))
    }

    @Test func spotlightAcceptsTheOlderBundleIdentifier() {
        #expect(TypingTargetRule.spotlight.accepts(field("com.apple.Spotlight", "AXTextField", "AXSearchField")))
    }

    @Test func spotlightRefusesTheSourceApp() {
        #expect(!TypingTargetRule.spotlight.accepts(field("com.apple.TextEdit", "AXTextArea", nil)))
        #expect(!TypingTargetRule.spotlight.accepts(field("com.apple.TextEdit", "AXTextField", "AXSearchField")))
    }

    @Test func spotlightRefusesAFieldWithoutSearchSubrole() {
        #expect(!TypingTargetRule.spotlight.accepts(field("com.apple.campo", "AXTextField", nil)))
    }

    @Test func finderAcceptsItsSearchField() {
        #expect(TypingTargetRule.finderSearch.accepts(field("com.apple.finder", "AXTextField", "AXSearchField")))
    }

    @Test func finderRefusesTheRenameField() {
        // The rename field of a file is an AXTextField without subrole. It must never receive the query.
        #expect(!TypingTargetRule.finderSearch.accepts(field("com.apple.finder", "AXTextField", nil)))
    }

    @Test func missingBundleOrRoleIsRefused() {
        #expect(!TypingTargetRule.spotlight.accepts(field(nil, "AXTextField", "AXSearchField")))
        #expect(!TypingTargetRule.spotlight.accepts(field("com.apple.campo", nil, "AXSearchField")))
    }

    @Test func nilSubroleInTheRuleAcceptsAnySubrole() {
        let rule = TypingTargetRule(
            bundleIdentifiers: ["com.example.app"],
            fields: [TypingFieldKind(role: "AXTextField", subrole: nil)]
        )
        #expect(rule.accepts(field("com.example.app", "AXTextField", "AXSomething")))
        #expect(rule.accepts(field("com.example.app", "AXTextField", nil)))
        #expect(!rule.accepts(field("com.example.app", "AXTextArea", nil)))
    }
}
