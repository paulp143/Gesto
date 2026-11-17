import AppKit
import GestoCore
import SwiftUI

/// 3×3 grid of the app-menu step (issue #101), laid out like the real ring: row 0 on top,
/// column 0 on the left, the centre is the pointer. Pure, O(1).
enum TutorialAppMenuGridLayout {
    static let rows: [[MenuDirection?]] = [
        [.upLeft, .up, .upRight],
        [.left, nil, .right],
        [.downLeft, .down, .downRight],
    ]
    /// Fixed sizes; the grid never changes the window height (see `TutorialView.height`).
    static let cellSize: CGFloat = 76
    static let spacing: CGFloat = 6
    /// Side length of the whole grid: 3 × 76 + 2 × 6 = 240.
    static var gridSide: CGFloat { 3 * cellSize + 2 * spacing }

    /// Direction of the cell; `nil` for the centre and for cells outside 0...2.
    static func direction(row: Int, column: Int) -> MenuDirection? {
        guard rows.indices.contains(row), rows[row].indices.contains(column) else { return nil }
        return rows[row][column]
    }
}

/// Practice area of the app-menu step (issue #101): eight slot buttons around the pointer and
/// one status line (error or note). Layout only; storage and errors come from
/// `AppMenuSettingsModel`, exactly like the "App-Menü" tab. No animation, no timer.
struct TutorialAppMenuStepView: View {
    let settings: SettingsModel
    let icons: LauncherIconCache
    let model: AppMenuSettingsModel

    /// Height of the status line below the grid: two lines of callout text.
    static let statusHeight: CGFloat = 36
    /// Total fixed height: grid, spacing and status line.
    static var height: CGFloat { TutorialAppMenuGridLayout.gridSide + 10 + statusHeight }

    var body: some View {
        VStack(spacing: 10) {
            VStack(spacing: TutorialAppMenuGridLayout.spacing) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: TutorialAppMenuGridLayout.spacing) {
                        ForEach(0..<3, id: \.self) { column in
                            cell(row: row, column: column)
                        }
                    }
                }
            }
            .frame(width: TutorialAppMenuGridLayout.gridSide, height: TutorialAppMenuGridLayout.gridSide)
            statusLine
        }
        .frame(height: Self.height)
    }

    @ViewBuilder
    private func cell(row: Int, column: Int) -> some View {
        if let direction = TutorialAppMenuGridLayout.direction(row: row, column: column) {
            TutorialAppMenuSlot(
                direction: direction,
                app: settings.launcherApps[direction],
                icons: icons,
                model: model
            )
        } else {
            Image(systemName: TutorialPresentation.systemImage(for: .appMenu))
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(Color.accentColor)
                .frame(width: TutorialAppMenuGridLayout.cellSize, height: TutorialAppMenuGridLayout.cellSize)
                .accessibilityHidden(true)
        }
    }

    /// The error of the last pick, or the note about the settings. Always two lines high.
    private var statusLine: some View {
        Group {
            if let message = model.errorMessage {
                Text(message).foregroundStyle(.red)
            } else {
                Text(TutorialPresentation.appMenuLaterNote).foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .frame(maxWidth: .infinity)
        .frame(height: Self.statusHeight, alignment: .top)
    }
}

/// One slot: the arrow of its direction, the app icon and name or "Leer". A filled slot has a
/// clear button in its corner, placed outside the choose button so both clicks stay separate.
private struct TutorialAppMenuSlot: View {
    let direction: MenuDirection
    let app: LauncherApp?
    let icons: LauncherIconCache
    let model: AppMenuSettingsModel

    private var corner: RoundedRectangle {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
    }

    var body: some View {
        Button { model.chooseApp(for: direction) } label: {
            VStack(spacing: 4) {
                if let app {
                    let icon = icons.icon(for: app)
                    Image(nsImage: icon.image)
                        .resizable()
                        .frame(width: 36, height: 36)
                        .opacity(icon.isAvailable ? 1 : 0.45)
                    Text(app.name)
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 36)
                    Text(AppMenuSettingsPane.emptySlot)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)
            .frame(width: TutorialAppMenuGridLayout.cellSize, height: TutorialAppMenuGridLayout.cellSize)
            .background(Color(nsColor: .controlBackgroundColor), in: corner)
            .overlay(alignment: .topLeading) {
                Text(String(direction.symbol))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(5)
                    .accessibilityHidden(true)
            }
            .contentShape(corner)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppMenuSettingsPane.chooseAccessibilityLabel(direction))
        .accessibilityValue(app?.name ?? AppMenuSettingsPane.emptySlot)
        .overlay(alignment: .topTrailing) {
            if app != nil {
                Button { model.clearApp(for: direction) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(AppMenuSettingsPane.clearButton)
                .accessibilityLabel(AppMenuSettingsPane.clearAccessibilityLabel(direction))
            }
        }
    }
}
