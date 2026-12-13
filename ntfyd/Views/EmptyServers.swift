import SwiftUI

struct EmptyServers: View {
    var compact = false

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
                Button("Use ntfy.sh") {}
                    .buttonStyle(.glass)
                Button("Add Server", systemImage: "plus") {}
                    .buttonStyle(.glassProminent)
            }
            .controlSize(compact ? .regular : .large)
            .padding(.top, 6)
            .disabled(true)
        }
        .padding(compact ? 20 : 40)
    }
}
