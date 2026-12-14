import SwiftUI

struct EmptyServers: View {
    var compact = false
    var onUseNtfySh: () -> Void
    var onAddServer: () -> Void

    var body: some View {
        VStack(spacing: compact ? 8 : 12) {
            AppMark(size: compact ? 44 : 72)
                .padding(.bottom, 4)
            Text("No servers yet")
                .font(compact ? .headline : .title3.weight(.semibold))
            Text("Add ntfy.sh to start right away, or sign in to your own server.")
                .font(compact ? .callout : .body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
            HStack(spacing: 8) {
                Button("Use ntfy.sh", action: onUseNtfySh)
                    .buttonStyle(.glass)
                Button("Add Server", systemImage: "plus", action: onAddServer)
                    .buttonStyle(.glassProminent)
            }
            .controlSize(compact ? .regular : .large)
            .padding(.top, 6)
        }
        .padding(compact ? 20 : 40)
    }
}
