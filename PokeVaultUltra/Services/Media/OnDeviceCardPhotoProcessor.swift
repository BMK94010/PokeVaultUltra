import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import Vision

/// Studio Photo IA (Ajout #4): straightens the card, balances the light and resizes for Vinted. 100 % on-device.
struct StudioPhotoOptions: Equatable, Sendable {
    var straighten = true
    var autoLight = true
    var sharpen = true
    /// Sealed products keep a plain, flat photo: no perspective change.
    var isSealedProduct = false
    var maxDimension: CGFloat = 1440
}

enum StudioPhotoError: LocalizedError {
    case unreadableImage
    case renderFailed

    var errorDescription: String? {
        switch self {
        case .unreadableImage: return "Photo illisible."
        case .renderFailed: return "Le traitement de la photo a échoué."
        }
    }
}

enum OnDeviceCardPhotoProcessor {
    private static let context = CIContext(options: [.useSoftwareRenderer: false])

    static func process(_ image: UIImage, options: StudioPhotoOptions) throws -> UIImage {
        let upright = normalized(image, maxDimension: 2048)
        guard let cgInput = upright.cgImage else { throw StudioPhotoError.unreadableImage }
        var output = CIImage(cgImage: cgInput)

        if options.straighten, !options.isSealedProduct, let quad = detectCard(in: output) {
            output = correctPerspective(output, quad: quad)
        }

        if options.autoLight {
            for filter in output.autoAdjustmentFilters(options: [.enhance: true, .redEye: false]) {
                filter.setValue(output, forKey: kCIInputImageKey)
                if let adjusted = filter.outputImage {
                    output = adjusted
                }
            }
        }

        if options.sharpen {
            let sharpen = CIFilter.sharpenLuminance()
            sharpen.inputImage = output
            sharpen.sharpness = 0.3
            if let sharpened = sharpen.outputImage {
                output = sharpened
            }
        }

        let longest = max(output.extent.width, output.extent.height)
        if longest > options.maxDimension, longest > 0 {
            let scale = options.maxDimension / longest
            output = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }

        guard let rendered = context.createCGImage(output, from: output.extent) else {
            throw StudioPhotoError.renderFailed
        }
        return UIImage(cgImage: rendered)
    }

    private static func normalized(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        let scale = longest > maxDimension && longest > 0 ? maxDimension / longest : 1
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func detectCard(in image: CIImage) -> VNRectangleObservation? {
        let request = VNDetectRectanglesRequest()
        request.minimumAspectRatio = 0.55
        request.maximumAspectRatio = 0.85
        request.minimumConfidence = 0.7
        request.minimumSize = 0.3
        request.maximumObservations = 1
        do {
            try VNImageRequestHandler(ciImage: image, options: [:]).perform([request])
        } catch {
            return nil
        }
        return request.results?.first
    }

    private static func correctPerspective(_ image: CIImage, quad: VNRectangleObservation) -> CIImage {
        let width = image.extent.width
        let height = image.extent.height
        func point(_ normalized: CGPoint) -> CGPoint {
            CGPoint(x: normalized.x * width, y: normalized.y * height)
        }
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = image
        filter.topLeft = point(quad.topLeft)
        filter.topRight = point(quad.topRight)
        filter.bottomLeft = point(quad.bottomLeft)
        filter.bottomRight = point(quad.bottomRight)
        return filter.outputImage ?? image
    }
}
