import SwiftUI

@main
struct QuipuMobileApp: App {
    @StateObject private var model = MobileModel()

    var body: some Scene {
        WindowGroup {
            LocalizedContent {
                RecordingsView().environmentObject(model)
            }
            .task { await model.launch() }
        }
    }
}
