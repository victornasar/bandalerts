import AppKit

/// Brand artwork shipped as SVG/icns under `App/Resources`.
/// The packaged `.app` loads them from `Contents/Resources` via `Bundle.main`
/// (SwiftPM's `Bundle.module` does not resolve once the binary is moved into an app bundle).
enum BrandImages {
    static func logomark() -> NSImage { svg("logomark-orange") }

    static func menuBarIcon() -> NSImage { svg("MenuBarIconTemplate") }

    private static func svg(_ name: String) -> NSImage {
        if let url = locate(name, ext: "svg"), let image = NSImage(contentsOf: url) {
            return image
        }
        return NSImage(size: NSSize(width: 16, height: 16))
    }

    private static func locate(_ name: String, ext: String) -> URL? {
        let mains = [
            Bundle.main.url(forResource: name, withExtension: ext),
            Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Resources"),
        ]
        if let hit = mains.compactMap({ $0 }).first { return hit }
        #if SWIFT_PACKAGE
        return Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Resources")
            ?? Bundle.module.url(forResource: name, withExtension: ext)
        #else
        return nil
        #endif
    }
}
