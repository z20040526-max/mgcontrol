import SwiftUI

@main
struct MGControlApp: App {
    @State private var store = VehicleStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(.mgRed)
                .preferredColorScheme(.light)
        }
    }
}
