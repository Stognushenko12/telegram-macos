import ImageBoxBlur
import ImageDecodeXPC
import Foundation; import LoomCore; import PlatformServices
import SwiftSignalKit
import TelegramCore
import LoomUI
import RangeSet
import FoundationUtils
import TelegramUtils
import TelegramTheme

public func mapResourceToAvatarSizes(engine: TelegramEngine, resource: EngineMediaResource, representations: [TelegramMediaImageRepresentation]) -> Signal<[Int: Data], NoError> {
    return engine.account.postbox.mediaBox.resourceData(resource._asResource())
        |> take(1)
        |> deliverOn(Queue(queue: ImageDecodeClient.synchronousQueue))
        |> map { data -> [Int: Data] in
            guard data.complete, let image = data.read().flatMap({ isolatedCGImage(data: $0) }) else {
                return [:]
            }
            
            var result: [Int: Data] = [:]
            for i in 0 ..< representations.count {
                if let scaledImage = image.redrawn(representations[i].dimensions.size) {
                    result[i] = Platform.current.jpegData(scaledImage, quality: 0.6) ?? Data()
                }
            }
            return result
    }
}

public func blurredImage(_ image: LoomPixelImage, radius: CGFloat, iterations: Int = 3) -> LoomPixelImage? {
    blurredImage(image, radius: radius, iterations: iterations, accelerator: Platform.current as? PlatformBoxBlurring)
}

func blurredImage(_ image: LoomPixelImage, radius: CGFloat, iterations: Int, accelerator: PlatformBoxBlurring?) -> LoomPixelImage? {
    guard let plan = BoxBlurPlan(radius: Double(radius), iterations: iterations) else { return nil }
    let width = image.width
    let height = image.height
    if width <= 0 || height <= 0 || radius <= 0 { return image }
    guard image.isByteRGB else { return nil }
    if plan.isIdentity { return image }
    if let result = accelerator?.boxBlurredImage(image, boxSize: UInt32(plan.boxSize), iterations: plan.iterations) {
        return result
    }
    let rowBytes = image.bytesPerRow
    guard width <= rowBytes / 4, let bytes = image.bytes else { return nil }
    return plan.apply(to: bytes, width: width, height: height, rowBytes: rowBytes).flatMap(image.replacing)
}

public func prepareTextAttachments(_ attachments: [(data: Data, name: String)]) -> Signal<[URL], NoError> {
    Signal { subscriber in
        let cancelled = Atomic<Bool>(value: false)
        resourcesQueue.async {
            var urls: [URL] = []
            for (data, name) in attachments where !name.isEmpty {
                if cancelled.with({ $0 }) {
                    urls.forEach { try? FileManager.default.removeItem(at: $0) }
                    return subscriber.putCompletion()
                }
                let raw = URL(fileURLWithPath: name).lastPathComponent
                let safe = raw.isEmpty || raw == "." || raw == ".." || raw == "/" || raw.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7f }) ? "attachment" : raw
                let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tg_attach_\(UUID().uuidString)")
                guard (try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])) != nil else { continue }
                let url = dir.appendingPathComponent(safe)
                if (try? data.write(to: url, options: .atomic)) != nil { urls.append(url) }
            }
            subscriber.putNext(urls)
            subscriber.putCompletion()
        }
        return ActionDisposable { _ = cancelled.swap(true) }
    } |> runOn(prepareQueue)
}
