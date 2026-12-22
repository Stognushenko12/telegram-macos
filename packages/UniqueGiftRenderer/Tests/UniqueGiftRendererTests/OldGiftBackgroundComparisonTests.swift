import XCTest
import CoreGraphics
@testable import UniqueGiftRenderer

final class OldGiftBackgroundComparisonTests: XCTestCase {
    private func bytes(_ image: CGImage?) -> [UInt8]? {
        guard let image = image else {
            return nil
        }
        let width = image.width
        let height = image.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: UniqueGiftBackgroundRenderer.colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return nil
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.makeImage()?.dataProvider?.data as Data? else {
            return nil
        }
        return [UInt8](data)
    }

    private func glyph(asymmetric: Bool, mask: Bool) -> CGImage {
        let size = UniqueGiftBackgroundRenderer.glyphPixelSize
        let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: UniqueGiftBackgroundRenderer.colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        context.setFillColor(UniqueGiftBackgroundRenderer.color(0x204080, alpha: 0.7))
        if asymmetric {
            context.fill(CGRect(x: 0, y: size / 2, width: size, height: size / 2))
            context.fill(CGRect(x: 0, y: 0, width: size / 3, height: size / 2))
        } else {
            context.fillEllipse(in: CGRect(x: 8, y: 8, width: size - 16, height: size - 16))
        }
        let image = context.makeImage()!
        if mask {
            return UniqueGiftGlyph(image: image)!.mask
        }
        return UniqueGiftBackgroundRenderer.makeGlyphTemplate(fromMask: UniqueGiftGlyph(image: image)!.mask)!
    }

    func testCurrentOutputMatchesRendererBeforeLayerDescription() {
        let colors = [
            UniqueGiftColors(centerRGB: 0xd18c96, edgeRGB: 0x8a4a5a, patternRGB: 0x3d1520),
            UniqueGiftColors(centerRGB: 0x000000, edgeRGB: 0xffffff, patternRGB: 0x00ff00),
            UniqueGiftColors(centerRGB: 0x7cc06e, edgeRGB: 0x3f8a52, patternRGB: 0x1d4a26),
        ]
        var geometries: [(String, UniqueGiftBackgroundGeometry)] = [
            ("option", .item(size: CGSize(width: 110, height: 154), giftCenterY: 60, cornerRadius: 0)),
            ("option rounded", .item(size: CGSize(width: 110, height: 154), giftCenterY: 60, cornerRadius: 90)),
            ("profile cell", .item(size: CGSize(width: 114, height: 114), giftCenterY: 57, cornerRadius: 16)),
            ("nonsquare 90x140", .item(size: CGSize(width: 90, height: 140), giftCenterY: 70, cornerRadius: 16)),
            ("nonsquare 600x240", .item(size: CGSize(width: 600, height: 240), giftCenterY: 120, cornerRadius: 16)),
            ("tile", .item(size: CGSize(width: 60, height: 60), giftCenterY: 30, cornerRadius: 0)),
            ("header", .header(size: CGSize(width: 390, height: 240))),
            ("header extension", .header(size: CGSize(width: 340, height: 278), patternCenterY: 90, topExtension: 20)),
            ("message", .message(size: CGSize(width: 212, height: 232), cornerRadius: 20)),
            ("profile", .profile(size: CGSize(width: 400, height: 254), avatarCenter: CGPoint(x: 200, y: 110), avatarSize: 100, defaultHeight: 254, gradientCenter: CGPoint(x: 0.5, y: 0.5))),
            ("profile off center", .profile(size: CGSize(width: 320, height: 180), avatarCenter: CGPoint(x: 90, y: 40), avatarSize: 64, defaultHeight: 180, gradientCenter: CGPoint(x: 0.3, y: 0.8))),
            ("fractional", .item(size: CGSize(width: 90.5, height: 140.25), giftCenterY: 61.5, cornerRadius: 7.5)),
            ("negative radius", .item(size: CGSize(width: 100, height: 120), giftCenterY: 50, cornerRadius: -4)),
            ("tiny", .item(size: CGSize(width: 1, height: 1), giftCenterY: 0.5, cornerRadius: 0)),
        ]
        for (name, geometry) in geometries {
            var transparent = geometry
            transparent.patternOnly = true
            geometries.append((name + " pattern only", transparent))
            var shifted = geometry
            shifted.patternCenter.x = 5000
            geometries.append((name + " shifted", shifted))
        }
        let glyphs: [(String, CGImage?)] = [
            ("absent", nil),
            ("circle", glyph(asymmetric: false, mask: false)),
            ("asymmetric", glyph(asymmetric: true, mask: false)),
            ("gray mask", glyph(asymmetric: true, mask: true)),
        ]
        let spaces: [CGColorSpace?] = [nil, CGColorSpace(name: CGColorSpace.displayP3)]
        var compared = 0
        var differing = 0
        var missing = 0
        var categories: [String: Int] = [:]
        for (name, geometry) in geometries {
            for color in colors {
                for (glyphName, glyph) in glyphs {
                    for scale in [1.0, 2.0] as [CGFloat] {
                        for space in spaces {
                            let current = bytes(UniqueGiftBackgroundRenderer.makeImage(geometry: geometry, colors: color, glyph: glyph, scale: scale, colorSpace: space))
                            let previous = bytes(OldUniqueGiftBackgroundRenderer.makeImage(geometry: geometry, colors: color, glyph: glyph, scale: scale, colorSpace: space))
                            compared += 1
                            if current == nil || previous == nil {
                                if (current == nil) != (previous == nil) {
                                    missing += 1
                                    print("missing mismatch \(name) \(glyphName) scale \(scale)")
                                }
                                continue
                            }
                            if current != previous {
                                differing += 1
                                if differing <= 12 {
                                    let lhs = current!
                                    let rhs = previous!
                                    var changed = 0
                                    var maxDifference = 0
                                    for index in 0 ..< min(lhs.count, rhs.count) {
                                        let difference = abs(Int(lhs[index]) - Int(rhs[index]))
                                        if difference != 0 {
                                            changed += 1
                                        }
                                        maxDifference = max(maxDifference, difference)
                                    }
                                    print("different \(name) glyph \(glyphName) scale \(scale) p3 \(space != nil) sizes \(lhs.count) \(rhs.count) changed \(changed) max \(maxDifference)")
                                }
                            }
                            let key = "\(glyphName)|\(geometry.patternOnly ? "transparent" : "opaque")|\(geometry.size.width == geometry.size.height ? "square" : "nonsquare")|\(Int(scale))x"
                            categories[key, default: 0] += 1
                        }
                    }
                }
            }
        }
        for key in categories.keys.sorted() {
            print("category \(key): \(categories[key]!)")
        }
        print("compared \(compared), differing \(differing), missing mismatch \(missing)")
        XCTAssertGreaterThan(compared, 100)
        XCTAssertEqual(differing, 0)
        XCTAssertEqual(missing, 0)
    }
}
