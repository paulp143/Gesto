import Foundation

/// One row of the global gesture list (issue #72).
public struct GlobalBindingEntry: Equatable, Sendable {
    public enum Origin: Equatable, Sendable {
        /// Default gesture with its default action.
        case standard
        /// Default gesture bound to another action.
        case changed(default: ActionReference)
        /// Gesture without a default.
        case added
        /// Default gesture the user removed; `reference` is `nil`.
        case removed(default: ActionReference)
    }

    public let gesture: Gesture
    public let reference: ActionReference?
    public let origin: Origin

    public init(gesture: Gesture, reference: ActionReference?, origin: Origin) {
        self.gesture = gesture
        self.reference = reference
        self.origin = origin
    }
}

extension GestoSettings {
    /// Base bindings before overrides: the defaults mapped to action references.
    func baseReferences(defaults: ActionMap) -> [Gesture: ActionReference] {
        defaults.allReferences
    }

    /// Effective global bindings. Computed on settings changes only, never per gesture.
    public func globalBindings(defaults: ActionMap) -> ActionBindings {
        var refs = baseReferences(defaults: defaults)
        for (g, override) in globalBindingOverrides {
            switch override {
            case .bound(let r):
                refs[g] = r
            case .removed:
                refs[g] = nil
            }
        }
        return ActionBindings(refs.compactMapValues(boundAction(for:)))
    }

    /// Effective reference of `gesture`: override, else base, `nil` if removed or unbound.
    public func globalReference(for gesture: Gesture, defaults: ActionMap) -> ActionReference? {
        switch globalBindingOverrides[gesture] {
        case .bound(let r):
            return r
        case .removed:
            return nil
        case nil:
            return defaults.reference(for: gesture)
        }
    }

    /// The action the hot path performs; `nil` for an unknown user shortcut id.
    public func boundAction(for reference: ActionReference) -> BoundAction? {
        switch reference {
        case .builtIn(let action):
            return .builtIn(action)
        case .system(let function):
            return .system(function)
        case .userShortcut(let id):
            guard let shortcut = userShortcuts.first(where: { $0.id == id }) else { return nil }
            return .custom(shortcut.customAction)
        case .profileShortcut:
            return nil
        case .activateApp(let app):
            return .activateApp(app)
        }
    }

    /// Every default gesture (removed ones included) plus every added gesture, sorted by hint order.
    public func globalBindingEntries(defaults: ActionMap) -> [GlobalBindingEntry] {
        var allGestures = Set(defaults.allReferences.keys)
        for (g, override) in globalBindingOverrides {
            if case .bound = override {
                allGestures.insert(g)
            }
        }

        var entries: [GlobalBindingEntry] = []
        for g in allGestures {
            let def = defaults.reference(for: g)
            let ref: ActionReference? = switch globalBindingOverrides[g] {
            case .bound(let r): r
            case .removed: nil
            case nil: def
            }
            let origin: GlobalBindingEntry.Origin
            if let def {
                if ref == nil {
                    origin = .removed(default: def)
                } else if ref == def {
                    origin = .standard
                } else {
                    origin = .changed(default: def)
                }
            } else {
                guard ref != nil else { continue }
                origin = .added
            }
            entries.append(GlobalBindingEntry(gesture: g, reference: ref, origin: origin))
        }

        return entries.sorted { Gesture.precedesInHints($0.gesture, $1.gesture) }
    }

    /// Gestures whose effective reference equals `reference`, sorted by hint order.
    public func globalGestures(for reference: ActionReference, defaults: ActionMap) -> [Gesture] {
        globalBindingEntries(defaults: defaults)
            .filter { $0.reference == reference }
            .map(\.gesture)
    }

    /// Binds `gesture` to `reference`, or removes it for `nil`. Normalizes the diff. No-op for an
    /// empty gesture, an unknown user shortcut id, or binding `quitApp` to `quitConfirmation.gesture`.
    public mutating func setGlobalBinding(_ reference: ActionReference?, for gesture: Gesture, defaults: ActionMap) {
        guard !gesture.isEmpty else { return }
        if case .profileShortcut? = reference { return }
        if reference == .builtIn(.quitApp), gesture == quitConfirmation.gesture { return }
        if case .userShortcut(let id) = reference, !userShortcuts.contains(where: { $0.id == id }) {
            return
        }
        let base = defaults.reference(for: gesture)
        if let reference {
            if reference == base || reference.activatesSameApp(as: base) {
                globalBindingOverrides[gesture] = nil
            } else {
                globalBindingOverrides[gesture] = .bound(reference)
            }
        } else {
            if base != nil {
                globalBindingOverrides[gesture] = .removed
            } else {
                globalBindingOverrides[gesture] = nil
            }
        }
    }

    /// Drops the override of `gesture`: a default comes back, an added gesture disappears.
    public mutating func resetGlobalBinding(for gesture: Gesture) {
        globalBindingOverrides[gesture] = nil
        resolveQuitConfirmationCollision(defaults: .globalDefaults)
    }

    /// Drops every override. `disabledActions` and `userShortcuts` stay.
    public mutating func resetAllGlobalBindings() {
        globalBindingOverrides = [:]
        resolveQuitConfirmationCollision(defaults: .globalDefaults)
    }

    /// Moves the binding of `source` to `target` (issue #71): the row of `source` is re-drawn as
    /// `target`. Normalizes like `setGlobalBinding`: a default `source` becomes a `.removed`
    /// tombstone, an added `source` disappears, and a `target` whose default is the same action is
    /// restored to its default (no override). Never overwrites or merges: returns `false` and changes
    /// nothing if `target` is empty or equal to `source`, if `source` has no effective binding or only
    /// an unknown user shortcut, or if `target` already has any effective binding (same action
    /// included). Settings changes only, never per gesture.
    @discardableResult
    public mutating func moveGlobalBinding(from source: Gesture, to target: Gesture, defaults: ActionMap) -> Bool {
        guard !target.isEmpty, source != target,
              let reference = globalReference(for: source, defaults: defaults),
              boundAction(for: reference) != nil,
              !(reference == .builtIn(.quitApp) && target == quitConfirmation.gesture),
              globalReference(for: target, defaults: defaults) == nil else { return false }
        setGlobalBinding(nil, for: source, defaults: defaults)
        setGlobalBinding(reference, for: target, defaults: defaults)
        return true
    }
}
