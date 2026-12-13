import SwiftUI

struct MenuBarContent: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            header
            EmptyServers(compact: true)
            Divider()
            footer
        }
        .frame(width: 360)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("ntfyd")
                    .font(.headline)
                Label("No servers", systemImage: "circle.fill")
                    .labelStyle(StatusLabelStyle(color: .secondary))
            }
            Spacer()
            Button("Open ntfyd", systemImage: "macwindow", action: showMain)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Open ntfyd")
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
    }

    private var footer: some View {
        HStack(spacing: 4) {
            Button("Open ntfyd", systemImage: "macwindow", action: showMain)
            SettingsLink {
                Label("Settings", systemImage: "gearshape")
            }
            Button("Quit", systemImage: "power") {
                NSApp.terminate(nil)
            }
        }
        .buttonStyle(FooterButtonStyle())
        .padding(6)
    }

    private func showMain() {
        openWindow(id: WindowID.main)
        DockPolicy.bringForward()
    }
}

struct StatusLabelStyle: LabelStyle {
    var color: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon
                .font(.system(size: 6))
                .foregroundStyle(color)
            configuration.title
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct FooterButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .contentShape(.rect(cornerRadius: 8))
            .background(
                .quaternary.opacity(hovering || configuration.isPressed ? 1 : 0),
                in: .rect(cornerRadius: 8)
            )
            .onHover { hovering = $0 }
    }
}
