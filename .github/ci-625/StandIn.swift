import AppKit
import LoomUI

public struct InstantPageUrlItem: Hashable {
    public let url: String
    public let webpageId: MediaId?
    public let tonAddress: String?
    public init(url: String, webpageId: MediaId?, tonAddress: String? = nil) {
        self.url = url
        self.webpageId = webpageId
        self.tonAddress = tonAddress
    }
}

public struct InstantPageSpan {
    var face: LoomCoreTextBackend.Label.Span
    var spacing: CGFloat?
    var marker: NSColor?
    var anchor: InstantPageTextAnchorItem?
    var strike = false
    public internal(set) var url: InstantPageUrlItem?
    public var font: NSFont? { face.font }
    public var color: NSColor? { face.color }
}
