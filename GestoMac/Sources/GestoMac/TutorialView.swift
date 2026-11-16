import GestoCore
import SwiftUI

/// Content of the tutorial window (issue #99): progress on top, practice area in the middle,
/// "Überspringen" and "Weiter" at the bottom. No animations, no timers.
struct TutorialView: View {
    let model: TutorialModel

    var body: some View {
        let progress = model.progress
        VStack(alignment: .leading, spacing: 16) {
            header(progress)
            practiceArea(progress)
            footer(progress)
        }
        .padding(20)
        .frame(width: 520)
    }

    private func header(_ progress: TutorialProgress) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(TutorialPresentation.progressText(stepNumber: progress.stepNumber, stepCount: progress.stepCount))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let step = progress.currentStep {
                Text(TutorialPresentation.title(for: step))
                    .font(.title2)
                    .bold()
            }
        }
    }

    private func practiceArea(_ progress: TutorialProgress) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let step = progress.currentStep {
                Text(TutorialPresentation.explanation(for: step))
                    .fixedSize(horizontal: false, vertical: true)
                if step == .basicGestures {
                    exercisePanel(progress)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 260, alignment: .topLeading)
        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private func exercisePanel(_ progress: TutorialProgress) -> some View {
        if let exercise = progress.currentExercise {
            Text(TutorialPresentation.symbol(for: exercise))
                .font(.system(size: 40, weight: .semibold))
                .frame(maxWidth: .infinity)
                .accessibilityLabel(TutorialPresentation.accessibilityLabel(for: exercise))
            Text(TutorialPresentation.instruction(for: exercise))
                .frame(maxWidth: .infinity)
        } else {
            Text(TutorialPresentation.stepDoneText)
                .frame(maxWidth: .infinity)
        }
        feedbackLine
        availabilityLine
        checklist(progress)
        Text(TutorialPresentation.anywhereNote)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var feedbackLine: some View {
        switch model.feedback {
        case .none:
            EmptyView()
        case .confirmed(let text):
            Label(text, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .hint(let text):
            Label(text, systemImage: "exclamationmark.circle").foregroundStyle(.orange)
        }
    }

    @ViewBuilder
    private var availabilityLine: some View {
        switch model.availability {
        case .ready:
            EmptyView()
        case .windowInactive:
            Text(TutorialPresentation.windowInactiveText).foregroundStyle(.secondary)
        case .inputUnavailable:
            Text(TutorialPresentation.unavailableText).foregroundStyle(.secondary)
        }
    }

    private func checklist(_ progress: TutorialProgress) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(progress.currentExercises.enumerated()), id: \.offset) { index, exercise in
                let isSolved = index < progress.solvedExerciseCount
                Label(
                    TutorialPresentation.checklistTitle(for: exercise),
                    systemImage: isSolved ? "checkmark.circle.fill" : "circle"
                )
                .foregroundStyle(isSolved ? Color.primary : Color.secondary)
            }
        }
    }

    private func footer(_ progress: TutorialProgress) -> some View {
        HStack {
            Button(TutorialPresentation.skipTitle) { model.skip() }
            Spacer()
            Button(TutorialPresentation.continueButtonTitle(isLastStep: progress.isLastStep)) {
                model.continueToNextStep()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!progress.canContinue)
        }
    }
}
