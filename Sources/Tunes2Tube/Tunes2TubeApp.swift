import SwiftUI

@main
struct Tunes2TubeApp: App {
    @StateObject private var session = ProcessingSession()

    var body: some Scene {
        WindowGroup("Tunes2Tube") {
            ContentView()
                .environmentObject(session)
                .frame(minWidth: 720, minHeight: 580)
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
