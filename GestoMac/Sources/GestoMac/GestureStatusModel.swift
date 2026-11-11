import GestoCore
import Observation

/// Main-actor UI mirror of `GestureInputController.status`. Changes only on status transitions.
@MainActor
@Observable
final class GestureStatusModel {
    var status: GestureInputStatus = .inactive
}
