import GestoCore
import Observation

/// Main-actor UI mirror of `GestureInputController.status` and `isPermissionGranted`.
/// Changes only on transitions.
@MainActor
@Observable
final class GestureStatusModel {
    var status: GestureInputStatus = .inactive
    /// Mirror of `GestureInputController.isPermissionGranted`; independent of pause.
    var isPermissionGranted = false
}
