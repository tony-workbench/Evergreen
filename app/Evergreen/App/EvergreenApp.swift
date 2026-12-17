import SwiftUI

@main
struct EvergreenApp: App {
    @State private var model: AppModel

    init() {
        Theme.registerFonts()
        #if DEBUG
            // `-uiTest <name>`: a throwaway in-memory store with made-up history (Background/UITestSeed.swift).
            // The unit tests get one too: they never open the phone's own.
            if let seeded = UITestSeed.launch() ?? (UnitTests.running ? UITestSeed.make(.empty) : nil) {
                _model = State(initialValue: seeded.model)
                return
            }
        #endif
        // Asked of the files themselves: there is no `UIApplication` to ask yet.
        let isUnlocked = KeptFile.canLockedFilesBeUsed()
        // Before anything reads the Keychain or makes a file.
        FreshInstall.clearLeftovers(unlocked: isUnlocked)
        let opened = Storage.open(unlocked: isUnlocked)
        _model = State(initialValue: AppModel(context: opened.container.mainContext, setup: AppModel.Setup(isStandIn: opened.isStandIn)))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(\.networkStatus, NetworkStatus.shared)
        }
        .backgroundTask(.appRefresh(Refresh.taskId)) { [model] in await Refresh.run(model) }
    }
}
