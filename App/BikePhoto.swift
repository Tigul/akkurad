import CoreImage
import UIKit
import Vision

/// Stellt das Rad im Foto frei. Läuft ganz auf dem iPhone.
enum BikePhoto {
    static func prepare(_ data: Data) -> Data? {
        guard let original = UIImage(data: data) else { return nil }
        let image = resized(original, maxSide: 1600)
        return resized(cutOut(image) ?? image, maxSide: 700).pngData()
    }

    private static func cutOut(_ image: UIImage) -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage)
        guard (try? handler.perform([request])) != nil,
              let result = request.results?.first,
              let pixels = try? result.generateMaskedImage(
                  ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: true)
        else { return nil }
        let masked = CIImage(cvPixelBuffer: pixels)
        return CIContext().createCGImage(masked, from: masked.extent).map { UIImage(cgImage: $0) }
    }

    /// Zeichnet neu und dreht das Foto dabei aufrecht.
    private static func resized(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let factor = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * factor, height: image.size.height * factor)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
