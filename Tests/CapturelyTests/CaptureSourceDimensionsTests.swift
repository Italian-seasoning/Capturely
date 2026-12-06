import Foundation
import Testing
@testable import Capturely

struct CaptureSourceDimensionsTests {
    @Test(arguments: [
        (2560.0, 1440.0, Float(1), 2560, 1440),
        (1800.0, 1169.0, Float(2), 3600, 2338),
        (1000.0, 700.0, Float(1.5), 1500, 1050),
        (1279.75, 719.75, Float(2), 2559, 1439)
    ])
    func captureSourceDimensionsUsePhysicalPixels(
        pointWidth: Double,
        pointHeight: Double,
        scale: Float,
        expectedWidth: Int,
        expectedHeight: Int
    ) {
        let dimensions = GameWindowResolver.pixelDimensions(
            contentRect: CGRect(x: 1440, y: -120, width: pointWidth, height: pointHeight),
            pointPixelScale: scale
        )

        #expect(dimensions.width == expectedWidth)
        #expect(dimensions.height == expectedHeight)
    }
}
