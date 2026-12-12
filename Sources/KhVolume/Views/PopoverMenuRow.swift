import SwiftUI

/// What the rows and the icon buttons of the popover share: the rounded shape a click lands on,
/// and the colour behind the one that the pointer or the keyboard is on.
enum PopoverHighlight {
    static let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)

    static func color(isOn: Bool) -> Color {
        isOn ? Color(nsColor: .selectedContentBackgroundColor).opacity(0.85) : .clear
    }
}

/// Menu row with macOS Sound-menu-style hover highlight.
struct PopoverMenuRow: View {
    let title: String
    var isSelected: Bool = false
    var isKeyboardFocused: Bool = false
    var isEnabled: Bool = true
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .contentShape(PopoverHighlight.shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .disabled(!isEnabled)
        .background {
            PopoverHighlight.shape.fill(PopoverHighlight.color(isOn: isEnabled && (isHovered || isKeyboardFocused)))
        }
        .onHover { isHovered = $0 }
    }
}
