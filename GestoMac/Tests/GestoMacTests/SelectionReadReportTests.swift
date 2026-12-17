import ApplicationServices
import Testing

@Suite("Selection read report")
struct SelectionReadReportTests {
    @Test func messageNamesAppStepsAndCodes() {
        var report = SelectionReadReport(bundleIdentifier: "com.brave.Browser")
        report.record(.selectedText, .noValue, isRetry: false)
        report.record(.markerRange, .attributeUnsupported, isRetry: false)
        report.webAreaDepth = 3
        report.manualAccessibility = .attributeUnsupported
        #expect(report.message == "app=com.brave.Browser webArea=3 manual=-25205 budgetExhausted=false steps=selectedText:-25212,markerRange:-25205 retry=none")
    }

    @Test func missingValuesAreNamed() {
        let report = SelectionReadReport(bundleIdentifier: nil)
        #expect(report.message == "app=unknown webArea=none manual=skipped budgetExhausted=false steps=none retry=none")
    }

    @Test func retryAttemptsAreListedSeparately() {
        var report = SelectionReadReport(bundleIdentifier: "com.brave.Browser")
        report.record(.focusedElement, .noValue, isRetry: true)
        #expect(report.message.hasSuffix("steps=none retry=focusedElement:-25212"))
    }

    @Test func budgetFlagIsShown() {
        var report = SelectionReadReport(bundleIdentifier: "com.brave.Browser")
        report.budgetExhausted = true
        #expect(report.message.contains("budgetExhausted=true"))
    }
}
