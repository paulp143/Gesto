import SwiftUI

/// The content of the Wrapped window (420×760 points): the current card scaled to fit, and the controls below.
/// Arrow keys move between cards; the primary button saves the PNG on the summary card.
struct WrappedView: View {
    let model: WrappedModel

    var body: some View {
        VStack(spacing: 16) {
            WrappedCardView(card: model.card, model: model)
                .frame(width: 540, height: 960)
                .scaleEffect(0.7, anchor: .topLeading)
                .frame(width: 378, height: 672, alignment: .topLeading)
                .clipped()
            controls
                .frame(height: 40)
        }
        .padding(.horizontal, 21)
        .padding(.vertical, 16)
        .frame(width: 420, height: 760)
        .background(WrappedStyle.gradient)
    }

    private var controls: some View {
        HStack {
            Button(WrappedPresentation.back) {
                model.previous()
            }
            .keyboardShortcut(.leftArrow, modifiers: [])
            .disabled(!model.canGoBack)

            Spacer()

            HStack(spacing: 8) {
                ForEach(WrappedCard.allCases, id: \.self) { card in
                    Circle()
                        .fill(card == model.card ? WrappedStyle.accent : WrappedStyle.line)
                        .frame(width: 7, height: 7)
                }
            }

            Spacer()

            Button(model.primaryButtonTitle) {
                model.primaryAction()
            }
            .keyboardShortcut(.rightArrow, modifiers: [])
        }
        .buttonStyle(.bordered)
    }
}
