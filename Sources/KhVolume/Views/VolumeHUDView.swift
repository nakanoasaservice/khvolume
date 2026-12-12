import AppKit
import SwiftUI

/// The volume HUD, shaped after the system's own: a capsule of glass with the speaker symbol and a
/// bar of segments. Unlike the system's, it also names the level, since the speakers' level is a
/// number the user sets on purpose.
struct VolumeHUDView: View {
    /// Clear space around the capsule. The glass draws its shadow there, and so does the window.
    static let margin: CGFloat = 16

    @Bindable var store: SpeakerStore
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: store.levelSymbolName)
                .font(.system(size: 24, weight: .medium))
                // The symbols get wider with every wave. Leading, so that the speaker stays in place.
                .frame(width: 34, alignment: .leading)
                .accessibilityHidden(true)

            VolumeHUDBar(fraction: store.levelFraction)

            Text(store.levelText)
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .frame(width: 28, alignment: .trailing)
        }
        // Plain white or black, as in the system's HUD. `.primary` comes out greyer on glass.
        .foregroundStyle(colorScheme == .dark ? Color.white : Color.black)
        .padding(.leading, 20)
        .padding(.trailing, 24)
        .frame(width: 308, height: 64)
        .volumeHUDGlass()
        .overlay { VolumeHUDRim() }
        .padding(Self.margin)
    }
}

/// Sixteen segments like the system's bar, filled up to any point inside a segment: one volume step
/// is much less than a segment.
private struct VolumeHUDBar: View {
    let fraction: Double

    var body: some View {
        segments
            .opacity(0.14)
            .overlay {
                segments
                    .mask(alignment: .leading) {
                        GeometryReader { geo in
                            Rectangle().frame(width: geo.size.width * fraction)
                        }
                    }
            }
            .clipShape(Capsule())
            .frame(height: 4)
    }

    private var segments: some View {
        HStack(spacing: 1.5) {
            ForEach(0..<16, id: \.self) { _ in
                Rectangle()
            }
        }
    }
}

/// The light along the upper and lower edge that the system's HUD has. The glass an app gets comes
/// without it, whatever its variant and whether or not the window is key, and looks flat. The
/// amounts are measured from the system's HUD on macOS 27.
private struct VolumeHUDRim: View {
    /// The glow that the edge throws into the glass, over a trace of white that the system's glass
    /// has all over.
    private static let glow = LinearGradient(
        stops: [
            .init(color: .white.opacity(0.16), location: 0),
            .init(color: .white.opacity(0.13), location: 0.012),
            .init(color: .white.opacity(0.087), location: 0.027),
            .init(color: .white.opacity(0.068), location: 0.043),
            .init(color: .white.opacity(0.05), location: 0.066),
            .init(color: .white.opacity(0.03), location: 0.16),
            .init(color: .white.opacity(0.03), location: 0.84),
            .init(color: .white.opacity(0.05), location: 0.934),
            .init(color: .white.opacity(0.068), location: 0.957),
            .init(color: .white.opacity(0.087), location: 0.973),
            .init(color: .white.opacity(0.13), location: 0.988),
            .init(color: .white.opacity(0.16), location: 1),
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    /// The light is weaker towards both ends.
    private static let ends = LinearGradient(
        stops: [
            .init(color: .white.opacity(0.5), location: 0),
            .init(color: .white, location: 0.2),
            .init(color: .white, location: 0.8),
            .init(color: .white.opacity(0.5), location: 1),
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    var body: some View {
        ZStack {
            Capsule().fill(Self.glow)
            Capsule().strokeBorder(Self.edge(0.2), lineWidth: 0.5)
            // Outside the glass, over the dark hairline that the glass ends in.
            Capsule().inset(by: -0.5).strokeBorder(Self.edge(0.6), lineWidth: 0.5)
        }
        .mask { Self.ends.padding(-1) }
    }

    /// Light for the edge itself: brightest where the edge is level, gone where it is upright.
    private static func edge(_ peak: Double) -> LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .white.opacity(peak), location: 0),
                .init(color: .white.opacity(peak * 0.58), location: 0.1),
                .init(color: .white.opacity(0), location: 0.38),
                .init(color: .white.opacity(0), location: 0.62),
                .init(color: .white.opacity(peak * 0.58), location: 0.9),
                .init(color: .white.opacity(peak), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

extension View {
    /// Liquid Glass where the system has it, and the HUD material before macOS 26.
    @ViewBuilder
    fileprivate func volumeHUDGlass() -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular, in: .capsule)
        } else {
            background { VolumeHUDMaterial() }
        }
    }
}

private struct VolumeHUDMaterial: NSViewRepresentable {
    func makeNSView(context _: Context) -> NSVisualEffectView {
        let view = CapsuleEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        return view
    }

    func updateNSView(_: NSVisualEffectView, context _: Context) {
        // The effect view has no SwiftUI state to follow.
    }
}

private final class CapsuleEffectView: NSVisualEffectView {
    override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 2
    }
}
