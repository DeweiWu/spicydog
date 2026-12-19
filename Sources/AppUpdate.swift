import Sparkle
import SwiftUI

@MainActor
final class AppUpdate: ObservableObject {
    static let shared = AppUpdate()
    private let controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil
    )
    @Published private(set) var canCheck = false
    @Published private(set) var automatic = false

    private init() {
        controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
        controller.updater.publisher(for: \.automaticallyChecksForUpdates).assign(to: &$automatic)
    }

    func start() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "SUEnableAutomaticChecks") == nil,
           let previous = defaults.object(forKey: "autoAppUpdates") as? Bool {
            defaults.set(previous, forKey: "SUEnableAutomaticChecks")
        }
        controller.startUpdater()
    }

    func setAutomatic(_ enabled: Bool) {
        controller.updater.automaticallyChecksForUpdates = enabled
    }

    func check() {
        if controller.updater.canCheckForUpdates { controller.checkForUpdates(nil) }
    }
}

@MainActor
struct UpdateControls: View {
    @ObservedObject private var updater = AppUpdate.shared
    var body: some View {
        Section(L("应用更新")) {
            LabeledContent {
                Button(L("检查更新…")) { updater.check() }
                    .disabled(!updater.canCheck)
            } label: {
                Text(L("当前版本"))
                Text(AppBrand.version)
            }
            Toggle(L("自动检查更新"), isOn: Binding(
                get: { updater.automatic }, set: { updater.setAutomatic($0) }
            ))
        }
    }
}
