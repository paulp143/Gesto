import AppKit
import GestoCore
import SwiftUI

/// Content of the tutorial window (issues #99–#101): app icon and headline on top, the step's
/// practice area in the middle (exercises or the app-menu grid), "Überspringen", progress dots
/// and "Weiter" at the bottom.
///
/// A short start sequence plays once when the window opens: icon, headline, practice area and
/// the example stroke appear one after the other (about 1.5 s). It animates only opacity, scale,
/// offset and a stroke trim, never the layout, and has no timer or loop. With "Reduce motion"
/// enabled everything is shown at once.
struct TutorialView: View {
    /// Fixed window size. The window must not follow the content height: a content-driven size
    /// (`NSHostingController.sizingOptions = [.preferredContentSize]`) loops between constraints
    /// and layout when the practice area changes, and AppKit aborts after 39 passes (issue #96).
    /// Every region below has a fixed height, so no state (hint text, checklist length) changes it.
    static let width: CGFloat = 520
    static let height: CGFloat = 600

    let model: TutorialModel
    /// Picks and clears app-menu slots on step 2 (issue #101). One per window.
    let appMenu: AppMenuSettingsModel
    /// Settings, icons and the open-settings action of steps 2 and 3 (issues #101, #102).
    let dependencies: TutorialDependencies
    /// The trigger the user chose; the texts name it (issue #279).
    private var gestureTrigger: GestureTrigger { dependencies.settings.gestureTrigger }
    /// The optional second trigger (issue #378).
    private var secondTrigger: GestureTrigger? { dependencies.settings.secondGestureTrigger }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// `false` until the view appeared; flipping it starts the start sequence. Stays `true`, so
    /// changing the step never replays it.
    @State private var isRevealed = false

    var body: some View {
        let progress = model.progress
        VStack(spacing: 16) {
            header(progress)
            practiceArea(progress)
            footer(progress)
        }
        .padding(.horizontal, 28)
        .padding(.top, 4)
        .padding(.bottom, 20)
        .frame(width: Self.width, height: Self.height)
        .onAppear { isRevealed = true }
    }

    // MARK: Header

    @ViewBuilder
    private func header(_ progress: TutorialProgress) -> some View {
        if let step = progress.currentStep {
            VStack(spacing: 6) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)
                    .introReveal(isRevealed, reduceMotion: reduceMotion, delay: 0, duration: 0.4, scale: 0.7)
                Text(TutorialPresentation.headerTitle(for: step))
                    .font(.system(size: 26, weight: .bold))
                    .introReveal(isRevealed, reduceMotion: reduceMotion, delay: 0.25)
                Text(TutorialPresentation.explanation(for: step, trigger: gestureTrigger, second: secondTrigger))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .frame(height: 52, alignment: .top)
                    .introReveal(isRevealed, reduceMotion: reduceMotion, delay: 0.4)
            }
        } else {
            Spacer().frame(height: 150)
        }
    }

    // MARK: Practice area

    private func practiceArea(_ progress: TutorialProgress) -> some View {
        VStack(spacing: 10) {
            if let step = progress.currentStep {
                switch step {
                case .basicGestures:
                    exercisePanel(progress)
                case .appMenu:
                    TutorialAppMenuStepView(settings: dependencies.settings, icons: dependencies.launcherIcons, model: appMenu)
                case .settings:
                    TutorialSettingsStepView(openSettings: {
                        dependencies.openSettings(TutorialPresentation.settingsTourTab)
                    })
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .introReveal(isRevealed, reduceMotion: reduceMotion, delay: 0.6, lift: 12)
    }

    @ViewBuilder
    private func exercisePanel(_ progress: TutorialProgress) -> some View {
        GestureTrail(isDrawn: isRevealed, reduceMotion: reduceMotion, delay: 0.9)
        if let exercise = progress.currentExercise {
            exerciseSymbol(exercise)
            Text(TutorialPresentation.instruction(for: exercise, trigger: gestureTrigger, second: secondTrigger))
                .font(.headline)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(height: 36, alignment: .top)
        } else {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.green)
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            Text(TutorialPresentation.stepDoneText)
                .font(.headline)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(height: 36, alignment: .top)
        }
        statusLine
        checklist(progress)
        Text(TutorialPresentation.anywhereNote)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .frame(height: 32, alignment: .bottom)
    }

    private func exerciseSymbol(_ exercise: TutorialExercise) -> some View {
        ZStack {
            Circle().fill(Color.accentColor.opacity(0.15))
            if let gesture = exercise.expectedGesture, let glyph = HUDGestureSymbol.image(for: gesture) {
                Image(nsImage: glyph)
                    .resizable()
                    .frame(width: 40, height: 40)
            } else if let name = TutorialPresentation.systemImage(for: exercise) {
                Image(systemName: name)
                    .font(.system(size: 28, weight: .semibold))
            } else {
                Text(TutorialPresentation.symbol(for: exercise, trigger: gestureTrigger))
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
            }
        }
        .foregroundStyle(Color.accentColor)
        .frame(width: 64, height: 64)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TutorialPresentation.accessibilityLabel(for: exercise, trigger: gestureTrigger))
    }

    /// Feedback of the last attempt or the availability note. Always two lines high.
    private var statusLine: some View {
        Group {
            switch model.feedback {
            case .confirmed(let text):
                Label(text, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .hint(let text):
                Label(text, systemImage: "exclamationmark.circle").foregroundStyle(.orange)
            case .none:
                switch model.availability {
                case .ready:
                    EmptyView()
                case .windowInactive:
                    Text(TutorialPresentation.windowInactiveText).foregroundStyle(.secondary)
                case .inputUnavailable:
                    Text(TutorialPresentation.unavailableText).foregroundStyle(.secondary)
                }
            }
        }
        .font(.callout)
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .frame(maxWidth: .infinity)
        .frame(height: 36, alignment: .top)
    }

    private func checklist(_ progress: TutorialProgress) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .leading), count: 3)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 4) {
            ForEach(Array(progress.currentExercises.enumerated()), id: \.offset) { index, exercise in
                checklistRow(exercise, isSolved: index < progress.solvedExerciseCount)
            }
        }
        .frame(height: 68, alignment: .top)
    }

    /// One checklist row: status icon, name and the gesture as the HUD glyph (text if none).
    private func checklistRow(_ exercise: TutorialExercise, isSolved: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: isSolved ? "checkmark.circle.fill" : "circle")
            if let gesture = exercise.expectedGesture, let glyph = HUDGestureSymbol.image(for: gesture) {
                Text(TutorialPresentation.checklistName(for: exercise, trigger: gestureTrigger))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Image(nsImage: glyph)
                    .resizable()
                    .frame(width: 14, height: 14)
                    .accessibilityHidden(true)
            } else {
                // No glyph (more than two directions): the full title keeps the gesture as text.
                Text(TutorialPresentation.checklistTitle(for: exercise, trigger: gestureTrigger))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .font(.callout)
        .foregroundStyle(isSolved ? Color.primary : Color.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TutorialPresentation.checklistTitle(for: exercise, trigger: gestureTrigger))
    }

    // MARK: Footer

    private func footer(_ progress: TutorialProgress) -> some View {
        HStack {
            Button(TutorialPresentation.skipTitle) { model.skip() }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            Spacer()
            Button(TutorialPresentation.continueButtonTitle(isLastStep: progress.isLastStep)) {
                model.continueToNextStep()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(!progress.canContinue)
        }
        .overlay { progressDots(progress) }
        .frame(height: 36)
        .introReveal(isRevealed, reduceMotion: reduceMotion, delay: 0.6)
    }

    private func progressDots(_ progress: TutorialProgress) -> some View {
        HStack(spacing: 8) {
            ForEach(0..<progress.stepCount, id: \.self) { index in
                Circle()
                    .fill(index == progress.stepIndex ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            TutorialPresentation.progressText(stepNumber: progress.stepNumber, stepCount: progress.stepCount)
        )
    }
}

/// An arrow that draws itself from left to right once, like a first stroke. Decoration only.
private struct GestureTrail: View {
    let isDrawn: Bool
    let reduceMotion: Bool
    let delay: Double

    var body: some View {
        TrailLine()
            .trim(from: 0, to: isDrawn ? 1 : 0)
            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            .frame(width: 120, height: 24)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.6).delay(delay), value: isDrawn)
            .accessibilityHidden(true)
    }
}

/// Horizontal line with an arrow head on the right.
private struct TrailLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 4, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX - 4, y: rect.midY))
        path.move(to: CGPoint(x: rect.maxX - 12, y: rect.midY - 7))
        path.addLine(to: CGPoint(x: rect.maxX - 4, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX - 12, y: rect.midY + 7))
        return path
    }
}

/// Fades a view in once after `delay`, optionally scaling or lifting it into place. Only opacity,
/// scale and offset change, never the layout size (see `TutorialView.height`).
private struct IntroReveal: ViewModifier {
    let isRevealed: Bool
    let reduceMotion: Bool
    let delay: Double
    let duration: Double
    let scale: CGFloat
    let lift: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(isRevealed ? 1 : 0)
            .scaleEffect(isRevealed ? 1 : scale)
            .offset(y: isRevealed ? 0 : lift)
            .animation(reduceMotion ? nil : .easeOut(duration: duration).delay(delay), value: isRevealed)
    }
}

private extension View {
    func introReveal(
        _ isRevealed: Bool,
        reduceMotion: Bool,
        delay: Double,
        duration: Double = 0.35,
        scale: CGFloat = 1,
        lift: CGFloat = 0
    ) -> some View {
        modifier(IntroReveal(
            isRevealed: isRevealed,
            reduceMotion: reduceMotion,
            delay: delay,
            duration: duration,
            scale: scale,
            lift: lift
        ))
    }
}
