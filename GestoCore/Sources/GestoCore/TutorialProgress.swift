/// Result of one capture fed into the tutorial (issue #100).
public enum TutorialAttempt: Sendable, Equatable {
    /// The current exercise is solved; progress moved to the next one.
    case accepted(TutorialExercise, drawn: Gesture)
    /// A recognized gesture that does not solve the exercise. Shows a hint, stays.
    case wrongGesture(Gesture)
    /// A click without a gesture. Shows a hint, stays.
    case noGesture
    /// The stroke had too many directions. Shows a hint, stays.
    case tooManyDirections
    /// Input stopped before the stroke ended. No hint, stays.
    case interrupted
    /// No exercise is pending (step without exercises, step done, or tutorial ended).
    case ignored
}

/// Value-type state machine of the onboarding tutorial (issue #97). O(1) per call, no timers.
public struct TutorialProgress: Sendable, Equatable {
    /// All steps in order.
    public static let steps: [TutorialStep] = TutorialStep.allCases

    /// Exercises of `.basicGestures`, fixed at start.
    public let basicExercises: [TutorialExercise]
    /// 0-based index into `steps`. Keeps its last value after the end.
    public private(set) var stepIndex: Int = 0
    /// Solved exercises within the current step. Reset when the step changes.
    public private(set) var solvedExerciseCount: Int = 0
    /// `nil` while running.
    public private(set) var end: TutorialEnd?

    public init(basicExercises: [TutorialExercise]) {
        self.basicExercises = basicExercises
    }

    public var stepCount: Int { Self.steps.count }
    /// 1-based, for "Schritt x von y".
    public var stepNumber: Int { stepIndex + 1 }
    public var isFinished: Bool { end != nil }
    /// The current step; `nil` once ended.
    public var currentStep: TutorialStep? { isFinished ? nil : Self.steps[stepIndex] }
    public var isLastStep: Bool { stepIndex == Self.steps.count - 1 }

    /// The exercises of `step`: `basicExercises` for `.basicGestures`, none for the app-menu and settings steps.
    public func exercises(for step: TutorialStep) -> [TutorialExercise] {
        switch step {
        case .basicGestures: basicExercises
        case .appMenu, .settings: []
        }
    }

    /// The exercises of the current step; empty once ended.
    public var currentExercises: [TutorialExercise] {
        guard let step = currentStep else { return [] }
        return exercises(for: step)
    }

    /// The next unsolved exercise; `nil` if the step has none left or the tutorial ended.
    public var currentExercise: TutorialExercise? {
        let exercises = currentExercises
        return solvedExerciseCount < exercises.count ? exercises[solvedExerciseCount] : nil
    }

    /// `true` when "Weiter" may move on: running and no exercise left in the current step.
    public var canContinue: Bool { !isFinished && currentExercise == nil }

    /// Maps a capture onto the current exercise. Only `.accepted` changes state.
    public mutating func record(_ capture: GestureCapture) -> TutorialAttempt {
        guard let exercise = currentExercise else { return .ignored }
        switch capture {
        case .gesture(let gesture):
            guard exercise.accepts(gesture) else { return .wrongGesture(gesture) }
            solvedExerciseCount += 1
            return .accepted(exercise, drawn: gesture)
        case .click:
            return .noGesture
        case .overflow:
            return .tooManyDirections
        case .interrupted:
            return .interrupted
        }
    }

    /// Moves to the next step, or completes the tutorial on the last one.
    /// Returns `false` and changes nothing unless `canContinue`.
    @discardableResult
    public mutating func continueToNextStep() -> Bool {
        guard canContinue else { return false }
        if isLastStep {
            end = .completed
        } else {
            stepIndex += 1
            solvedExerciseCount = 0
        }
        return true
    }

    /// Ends the tutorial as skipped from any step. Returns `false` once ended.
    @discardableResult
    public mutating func skip() -> Bool {
        guard !isFinished else { return false }
        end = .skipped
        return true
    }
}
