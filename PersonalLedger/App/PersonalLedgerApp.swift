import SwiftUI

@main
struct PersonalLedgerApp: App {
    private let startup: Task<AppModel, Never>
    @State private var model: AppModel?

    @MainActor
    init() {
        let startup = Task { @MainActor in await AppModel.makeForLaunch() }
        self.startup = startup
        // Register before launch finishes, even for a background-only launch.
        AutoBackupController.registerBackgroundTask {
            let model = await startup.value
            return model.bootError == nil ? model.autoBackup : nil
        }
    }

    var body: some Scene {
        WindowGroup {
            if let model {
                RootView().environment(model)
            } else {
                ZStack {
                    Color.ledgerCanvas.ignoresSafeArea()
                    ProgressView()
                }
                .task { model = await startup.value }
            }
        }
    }
}
