import SwiftUI

/// A card whose controls need the helper: with no helper running it gets an "Install helper" button in its corner,
/// instead of leaving the user to work out why everything is greyed out.
struct HelperLock: ViewModifier {
    @ObservedObject var model: Model
    /// False for cards that work without the helper (the read-only macOS limit card).
    var enabled = true

    func body(content: Content) -> some View {
        content.overlay(alignment: .topTrailing) {
            if enabled, model.status == nil {
                Button { model.setUp() } label: { Label(model.helperInstalled ? "Reinstall helper" : "Install helper", systemImage: "lock.fill") }
                    .font(.caption.weight(.semibold)).buttonStyle(.liquidProminent).tint(.orange).controlSize(.small)
                    .padding(12).disabled(model.busy)
            }
        }
    }
}
