import Foundation
import ScreenCaptureKit

struct DisplayScanner {
    func scanDisplays() async -> [CaptureDisplayOption] {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) else {
            return []
        }

        return content.displays.enumerated().map { index, display in
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let dimensions = GameWindowResolver.pixelDimensions(contentRect: filter.contentRect, pointPixelScale: filter.pointPixelScale)
            return CaptureDisplayOption(
                displayID: display.displayID,
                name: "Display \(index + 1)",
                width: dimensions.width,
                height: dimensions.height
            )
        }
    }
}
