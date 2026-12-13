import SwiftUI

/// Colours and the shared frame of the Wrapped cards (issue #217). Taken from the Figma frames and
/// `tasks/design/Gesto Wrapped Tips.svg`. The cards never animate.
enum WrappedStyle {
    static let top = Color(wrappedHex: 0x0B1E3F)
    static let bottom = Color(wrappedHex: 0x13306B)
    static let accent = Color(wrappedHex: 0x4C8DFF)
    static let header = Color(wrappedHex: 0xC9D9F5)
    static let eyebrow = Color(wrappedHex: 0x7FA8FF)
    static let secondary = Color(wrappedHex: 0x9DB4DD)
    static let line = Color(wrappedHex: 0x2A4170)
    static let rowStrong = Color(wrappedHex: 0x1F3A6B)
    static let rowMedium = Color(wrappedHex: 0x1A3360)
    static let rowSoft = Color(wrappedHex: 0x162C58)

    static let gradient = LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
}

extension Color {
    /// `0xRRGGBB` in sRGB.
    init(wrappedHex value: UInt32) {
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

/// The frame every card shares: header with the page indicator, the card content, and the year in the footer.
/// The size is fixed at 540×960 points, so the window and the PNG show the same layout.
struct WrappedCardFrame<Content: View>: View {
    let card: WrappedCard
    let year: Int
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(WrappedPresentation.cardHeader)
                    .font(.system(size: 22, weight: .semibold))
                    .tracking(4)
                    .foregroundStyle(WrappedStyle.header)
                Spacer()
                Text(WrappedPresentation.pageIndicator(card))
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(WrappedStyle.accent)
            }
            Rectangle().fill(WrappedStyle.line).frame(height: 2).padding(.vertical, 24)
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Rectangle().fill(WrappedStyle.line).frame(height: 2).padding(.bottom, 16)
            Text(String(year))
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 36)
        .padding(.vertical, 48)
        .frame(width: 540, height: 960)
        .background(WrappedStyle.gradient)
        .foregroundStyle(.white)
    }
}
