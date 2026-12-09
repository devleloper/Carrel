import UIKit
import UniformTypeIdentifiers

/// Lets UI tests insert an image. The Photos and Files pickers run outside the app and the simulator has no camera, so
/// the app puts an image on the pasteboard itself, where Paste finds it without asking for permission.
enum UITestingPasteboard {
    static let argument = "-ui-testing-pasteboard-image"

    static func putImage() {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 640, height: 480), format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
        }
        if let data = image.pngData() {
            UIPasteboard.general.setData(data, forPasteboardType: UTType.png.identifier)
        }
    }
}
