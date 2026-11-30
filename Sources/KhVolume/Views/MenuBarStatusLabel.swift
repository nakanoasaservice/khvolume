import SwiftUI

struct MenuBarStatusLabel: View {
    @Bindable var store: SpeakerStore

    var body: some View {
        Group {
            switch store.connection {
            case .connected, .searching:
                Image(systemName: "hifispeaker.fill")
                    .accessibilityLabel("KH Volume")
            case .disconnected, .failed:
                Image(systemName: "hifispeaker.badge.minus.fill")
                    .accessibilityLabel("KH Volume, not connected")
            }
        }
        .frame(minWidth: 24, minHeight: 16, alignment: .center)
    }
}
