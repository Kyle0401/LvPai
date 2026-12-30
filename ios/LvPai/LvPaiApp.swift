import SwiftUI

@main
struct LvPaiApp: App {
    @StateObject private var studio = Studio()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Home()
                .environmentObject(studio)
                .tint(Ink.green)
                .onChange(of: phase) { _, phase in
                    if phase == .background { studio.sceneChanged(background: true) }
                    if phase == .active { studio.sceneChanged(background: false) }
                }
        }
    }
}
