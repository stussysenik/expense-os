import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// Renders a string (here, an `otpauth://` URI) into a crisp QR `Image` an
/// authenticator app can scan. Returns nil if generation fails.
enum QRCodeImage {
    private static let context = CIContext()

    static func make(from string: String) -> Image? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"

        guard let output = filter.outputImage else { return nil }
        // Scale up so the small native QR matrix renders sharp, not blurry.
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return Image(decorative: cgImage, scale: 1, orientation: .up)
            .interpolation(.none)
    }
}
