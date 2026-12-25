import SwiftUI

@main
struct BossViewApp: App {
    @State private var model = SpikeModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
    }
}
