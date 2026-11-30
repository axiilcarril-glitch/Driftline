import SwiftUI
import Combine

/// Local UI state without the @State macro (not shipped with Command Line Tools).
final class PermissionState: ObservableObject {
    @Published var ax = false
    @Published var sr = false
}

struct PermissionsView: View {
    @StateObject private var state = PermissionState()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Driftline needs two permissions").font(.title2.bold())
            Text("macOS asks you to allow these once. Driftline only looks at the Roblox window and only presses game keys.")
                .foregroundStyle(.secondary)
            row("Accessibility", "Lets Driftline press keys in Roblox.", state.ax) {
                Permissions.requestAccessibility(); Permissions.openSettings(.accessibility)
            }
            row("Screen Recording", "Lets Driftline see the Roblox window to know where it is.", state.sr) {
                Permissions.requestScreenRecording(); Permissions.openSettings(.screenRecording)
            }
            Text("After turning one on, macOS may ask you to reopen Driftline.").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(20)
        .onAppear(perform: refresh)
        .onReceive(timer) { _ in refresh() }
    }

    private func refresh() {
        state.ax = Permissions.accessibility
        state.sr = Permissions.screenRecording
    }

    private func row(_ title: String, _ why: String, _ ok: Bool, _ open: @escaping () -> Void) -> some View {
        HStack(alignment: .top) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(ok ? .green : .orange).font(.title3)
            VStack(alignment: .leading) {
                Text(title).bold()
                Text(why).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if !ok { Button("Open Settings", action: open) }
        }
    }
}
