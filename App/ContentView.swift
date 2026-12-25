import BossViewCore
import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 8) {
            Text(verbatim: "BossView")
                .font(.largeTitle.bold())
            Text("Core \(BossViewCore.version)")
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 480, minHeight: 320)
        .padding()
    }
}
