import Testing
import GestoCore

@Suite("WrappedTips")
struct WrappedTipsTests {
    @Test("ranking and excluded actions cover every GestureAction exactly once")
    func rankingPlusExcludedCoversAllCases() {
        let ranked = WrappedTips.ranking
        #expect(Set(ranked).count == ranked.count, "duplicates in ranking")
        #expect(ranked.allSatisfy { !WrappedTips.excluded.contains($0) })
        #expect(Set(ranked).union(WrappedTips.excluded) == Set(GestureAction.allCases))
    }

    @Test("the first ranked action that is bound is suggested first")
    func firstRankedWins() {
        let bindings = ActionBindings([
            Gesture(.left): .builtIn(.back),
            Gesture(.up): .builtIn(.undo),
        ])
        let tips = WrappedTips.tips(usedActions: [], bindings: bindings, disabledActions: [])
        #expect(tips.map(\.action) == [.back, .undo])
        #expect(tips.first == WrappedTip(action: .back, gesture: Gesture(.left)))
    }

    @Test("the search menu is suggested right after find")
    func searchMenuAfterFind() {
        let bindings = ActionBindings([
            Gesture(.down, .right): .builtIn(.searchMenu),
            Gesture(.up, .left): .builtIn(.switchApp),
        ])
        let used: Set<GestureAction> = [.back, .undo, .closeTab, .reopenTab, .openAppMenu, .forward, .redo, .hideApp, .find]
        let tips = WrappedTips.tips(usedActions: used, bindings: bindings, disabledActions: [])
        #expect(tips.map(\.action) == [.searchMenu, .switchApp])
        #expect(tips.first == WrappedTip(action: .searchMenu, gesture: Gesture(.down, .right)))
    }

    @Test("used actions are skipped")
    func skipsUsed() {
        let bindings = ActionBindings([
            Gesture(.left): .builtIn(.back),
            Gesture(.up): .builtIn(.undo),
        ])
        let tips = WrappedTips.tips(usedActions: [.back], bindings: bindings, disabledActions: [])
        #expect(tips.map(\.action) == [.undo])
    }

    @Test("disabled actions are skipped")
    func skipsDisabled() {
        let bindings = ActionBindings([
            Gesture(.left): .builtIn(.back),
            Gesture(.up): .builtIn(.undo),
        ])
        let tips = WrappedTips.tips(usedActions: [], bindings: bindings, disabledActions: [.back])
        #expect(tips.map(\.action) == [.undo])
    }

    @Test("unbound actions are skipped, and non-builtin bindings never give a tip")
    func skipsUnbound() {
        let bindings = ActionBindings([
            Gesture(.down, .right): .builtIn(.closeTab),
            Gesture(.left): .activateApp(LauncherApp(bundleIdentifier: "com.apple.finder", name: "Finder")!),
        ])
        let tips = WrappedTips.tips(usedActions: [], bindings: bindings, disabledActions: [])
        #expect(tips == [WrappedTip(action: .closeTab, gesture: Gesture(.down, .right))])
    }

    @Test("at most three tips")
    func maximumCount() {
        let bindings = ActionBindings([
            Gesture(.left): .builtIn(.back),
            Gesture(.up): .builtIn(.undo),
            Gesture(.down, .right): .builtIn(.closeTab),
            Gesture(.right, .left): .builtIn(.reopenTab),
        ])
        let tips = WrappedTips.tips(usedActions: [], bindings: bindings, disabledActions: [])
        #expect(tips.count == WrappedTips.maximumCount)
    }

    @Test("the shortest gesture is chosen, ties by description")
    func shortestGesture() {
        let bindings = ActionBindings([
            Gesture(.down, .right, .up): .builtIn(.back),
            Gesture(.left, .up): .builtIn(.back),
            Gesture(.right, .up): .builtIn(.back),
        ])
        let tips = WrappedTips.tips(usedActions: [], bindings: bindings, disabledActions: [])
        #expect(tips == [WrappedTip(action: .back, gesture: Gesture(.left, .up))])
    }
}
