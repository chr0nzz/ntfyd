import AppKit
import SwiftUI

struct SystemAccent: ViewModifier {
    @State private var multicolor = SystemAccent.isMulticolor

    func body(content: Content) -> some View {
        content
            .tint(multicolor ? Color("Graphite") : nil)
            .onReceive(NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)) { _ in
                multicolor = SystemAccent.isMulticolor
            }
    }

    static var isMulticolor: Bool {
        UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleAccentColor"] == nil
    }
}

extension View {
    func systemAccent() -> some View {
        modifier(SystemAccent())
    }
}

extension ShapeStyle where Self == Color {
    static var onTint: Color {
        Color(nsColor: .textBackgroundColor)
    }
}
