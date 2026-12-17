import SwiftUI

@main
struct PersonalLedgerApp: App {
    @State private var model: AppModel

    @MainActor
    init() {
        let model = AppModel.makeForLaunch()
        _model = State(initialValue: model)
        model.autoBackup.registerBackgroundTask()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
        }
    }
}
