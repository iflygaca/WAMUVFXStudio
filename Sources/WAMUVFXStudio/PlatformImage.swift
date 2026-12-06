import CoreGraphics
import Foundation
import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
typealias PlatformImage = NSImage
#else
import Photos
import UIKit
typealias PlatformImage = UIImage
#endif

extension Image {
    init(platformImage: PlatformImage) {
        #if os(macOS)
        self.init(nsImage: platformImage)
        #else
        self.init(uiImage: platformImage)
        #endif
    }
}

extension PlatformImage {
    static func fromData(_ data: Data) -> PlatformImage? {
        #if os(macOS)
        return NSImage(data: data)
        #else
        return UIImage(data: data)
        #endif
    }

    static func fromCGImage(_ cgImage: CGImage) -> PlatformImage {
        #if os(macOS)
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        #else
        return UIImage(cgImage: cgImage)
        #endif
    }

    var pixelSize: CGSize {
        #if os(macOS)
        if let cgImage = cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return CGSize(width: cgImage.width, height: cgImage.height)
        }
        return size
        #else
        return CGSize(width: size.width * scale, height: size.height * scale)
        #endif
    }

    var resolutionLabel: String {
        let px = pixelSize
        guard px.width > 0, px.height > 0 else { return "" }
        return "\(Int(px.width.rounded())) × \(Int(px.height.rounded()))"
    }

    /// Resizes overly large images (such as 48MP iPhone photos) while preserving aspect ratio and fixing orientation.
    func resizedIfNeeded(maxDimension: CGFloat = 1920) -> PlatformImage {
        #if os(macOS)
        guard let cgImage = cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return self
        }
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        let maxSide = max(width, height)
        guard maxSide > maxDimension else { return self }

        let ratio = maxDimension / maxSide
        let targetSize = CGSize(width: (width * ratio).rounded(), height: (height * ratio).rounded())
        let resized = NSImage(size: targetSize)
        resized.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        draw(
            in: NSRect(origin: .zero, size: targetSize),
            from: NSRect(origin: .zero, size: size),
            operation: .copy,
            fraction: 1.0
        )
        resized.unlockFocus()
        return resized
        #else
        let width = size.width * scale
        let height = size.height * scale
        let maxSide = max(width, height)
        let ratio = maxSide > maxDimension ? (maxDimension / maxSide) : 1.0
        let needsOrientationFix = imageOrientation != .up

        guard ratio < 1.0 || needsOrientationFix else { return self }

        let targetSize = CGSize(width: (width * ratio).rounded(), height: (height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
        #endif
    }

    func encodedPNGData() -> Data? {
        #if os(macOS)
        guard let tiffData = tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else {
            return nil
        }
        return bitmap.representation(using: .png, properties: [:])
        #else
        return pngData()
        #endif
    }

    func encodedJPEGData(quality: CGFloat = 0.88) -> Data? {
        #if os(macOS)
        guard let tiffData = tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else {
            return nil
        }
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: quality])
        #else
        return jpegData(compressionQuality: quality)
        #endif
    }
}

enum PlatformClipboard {
    @MainActor
    static func pasteImage() -> PlatformImage? {
        #if os(macOS)
        let pasteboard = NSPasteboard.general
        if let objects = pasteboard.readObjects(forClasses: [NSImage.self]) as? [NSImage],
           let first = objects.first {
            return first
        }
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self]) as? [URL],
           let firstURL = urls.first,
           let img = NSImage(contentsOf: firstURL) {
            return img
        }
        return nil
        #else
        return UIPasteboard.general.image
        #endif
    }

    @MainActor
    static var hasImage: Bool {
        #if os(macOS)
        return NSPasteboard.general.canReadObject(forClasses: [NSImage.self], options: nil)
        #else
        return UIPasteboard.general.hasImages
        #endif
    }
}

struct VideoFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.mpeg4Movie] }

    let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    init(configuration: ReadConfiguration) throws {
        throw CocoaError(.fileReadUnsupportedScheme)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(url: fileURL, options: .immediate)
    }
}

#if os(iOS)
enum PhotosSaveError: LocalizedError {
    case permissionDenied
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Photo Library access was denied. Enable Add Photos access in Settings."
        case .saveFailed(let reason):
            return "Could not save video to Photos: \(reason)"
        }
    }
}

enum PhotosSaver {
    static func saveVideo(at url: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw PhotosSaveError.permissionDenied
        }

        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }
    }
}

struct CameraPickerView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onImageCaptured: (UIImage) -> Void

    static var isCameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPickerView

        init(parent: CameraPickerView) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImageCaptured(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
#endif
