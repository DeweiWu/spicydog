import AppKit

enum AppBrand {
    static let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String).map { "v" + $0 } ?? ""
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? L("辣狗")

    @MainActor static let logo = Bundle.main.url(forResource: "SpicyDogMark", withExtension: "png")
        .flatMap { NSImage(contentsOf: $0) }

    @MainActor static func configureDockIcon() {
        guard let logo else { return }
        let tile = NSApp.dockTile
        let view = NSImageView(frame: NSRect(origin: .zero, size: tile.size))
        view.image = logo
        view.imageScaling = .scaleProportionallyUpOrDown
        view.imageFrameStyle = .none
        tile.contentView = view
        tile.display()
    }

    @MainActor static func menuBarIcon() -> NSImage? {
        guard let image = logo?.copy() as? NSImage else {
            return NSImage(systemSymbolName: "macwindow.on.rectangle", accessibilityDescription: name)
        }
        image.size = NSSize(width: 19, height: 19)
        image.accessibilityDescription = name
        return image
    }
}
