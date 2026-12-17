import SwiftUI

@main
struct PersonalLedgerApp: App {
    @State private var model = AppModel.makeForLaunch()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
        }
    }
}
