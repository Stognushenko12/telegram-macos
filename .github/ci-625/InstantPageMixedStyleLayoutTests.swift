import AppKit
import XCTest
@testable import InstantPageRendering

private enum Piece {
    case plain(String)
    case bold([Piece])
    case italic([Piece])
    case fixed([Piece])
    case sub([Piece])
    case sup([Piece])
    case serif([Piece])
    case concat([Piece])
}

final class InstantPageMixedStyleLayoutTests: XCTestCase {
    private let article: [Piece] = [
        .concat([.plain("Mill "), .bold([.plain("Notes")])]),
        .concat([
            .plain("The wheel turned while "),
            .bold([.plain("oak"), .italic([.plain("en gears")])]),
            .plain(" hummed beside "),
            .fixed([.plain("rpm=48")]),
            .plain(". Steam left H"),
            .sub([.plain("2")]),
            .plain("O and the lift followed x"),
            .sup([.plain("2")]),
            .plain(" along a sentence long enough to wrap across the column more than once at both reader sizes."),
        ]),
        .serif([.concat([.plain("After the "), .italic([.plain("flood")])])]),
    ]

    private func apply(_ piece: Piece, stack: InstantPageTextStyleStack, into text: NSMutableAttributedString) {
        switch piece {
        case let .plain(string):
            let span = stack.span(string)
            var attrs: [NSAttributedString.Key: Any] = [:]
            if let font = span.font { attrs[.font] = font }
            if let baseline = span.face.baseline { attrs[.baselineOffset] = baseline }
            text.append(NSAttributedString(string: string, attributes: attrs))
        case let .bold(inner):
            stack.push(.bold); inner.forEach { apply($0, stack: stack, into: text) }; stack.pop()
        case let .italic(inner):
            stack.push(.italic); inner.forEach { apply($0, stack: stack, into: text) }; stack.pop()
        case let .fixed(inner):
            stack.push(.fontFixed(true)); inner.forEach { apply($0, stack: stack, into: text) }; stack.pop()
        case let .sub(inner):
            stack.push(.subscript); inner.forEach { apply($0, stack: stack, into: text) }; stack.pop()
        case let .sup(inner):
            stack.push(.superscript); inner.forEach { apply($0, stack: stack, into: text) }; stack.pop()
        case let .serif(inner):
            stack.push(.fontSerif(true)); inner.forEach { apply($0, stack: stack, into: text) }; stack.pop()
        case let .concat(inner):
            inner.forEach { apply($0, stack: stack, into: text) }
        }
    }

    private func previousFont(_ items: [InstantPageTextStyle<NSColor>]) -> (NSFont?, Double?) {
        var fontSize: CGFloat?
        var fontSerif: Bool?
        var fontFixed: Bool?
        var bold = false, semibold = false, medium = false, italic = false
        var baselineOffset: CGFloat?
        for item in items.reversed() {
            switch item {
            case let .fontSize(value): fontSize = fontSize ?? value
            case let .fontSerif(value): fontSerif = fontSerif ?? value
            case let .fontFixed(value): fontFixed = fontFixed ?? value
            case .bold: bold = true
            case .semibold: semibold = true
            case .medium: medium = true
            case .italic: italic = true
            case .subscript where baselineOffset == nil: baselineOffset = 0.35
            case .superscript where baselineOffset == nil: baselineOffset = -0.35
            default: break
            }
        }
        var parsed = fontSize ?? 16.0
        var baseline: Double?
        if let baselineOffset {
            baseline = Double(round(parsed * baselineOffset))
            parsed = round(parsed * 0.85)
        }
        let font: NSFont?
        if fontSerif == true, semibold || medium {
            font = NSFont.serif(parsed, weight: bold ? .bold : (semibold ? .semibold : .medium), italic: italic)
        } else if fontSerif == true || fontFixed == true {
            let name = fontSerif == true ? "Georgia" : "Menlo"
            let suffix = (bold ? "Bold" : "") + (italic ? "Italic" : "")
            font = NSFont(name: suffix.isEmpty ? name : "\(name)-\(suffix)", size: parsed)
        } else {
            let base: NSFont
            switch (bold, semibold, medium) {
            case (true, _, _): base = NSFont.bold(parsed)
            case (_, true, _): base = NSFont.semibold(parsed)
            case (_, _, true): base = NSFont.medium(parsed)
            default: base = NSFont.normal(parsed)
            }
            font = italic ? NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask) : base
        }
        return (font, baseline)
    }

    private func applyPrevious(_ piece: Piece, items: inout [InstantPageTextStyle<NSColor>], into text: NSMutableAttributedString) {
        switch piece {
        case let .plain(string):
            let resolved = previousFont(items)
            var attrs: [NSAttributedString.Key: Any] = [:]
            if let font = resolved.0 { attrs[.font] = font }
            if let baseline = resolved.1 { attrs[.baselineOffset] = baseline }
            text.append(NSAttributedString(string: string, attributes: attrs))
        case let .bold(inner):
            items.append(.bold); inner.forEach { applyPrevious($0, items: &items, into: text) }; items.removeLast()
        case let .italic(inner):
            items.append(.italic); inner.forEach { applyPrevious($0, items: &items, into: text) }; items.removeLast()
        case let .fixed(inner):
            items.append(.fontFixed(true)); inner.forEach { applyPrevious($0, items: &items, into: text) }; items.removeLast()
        case let .sub(inner):
            items.append(.subscript); inner.forEach { applyPrevious($0, items: &items, into: text) }; items.removeLast()
        case let .sup(inner):
            items.append(.superscript); inner.forEach { applyPrevious($0, items: &items, into: text) }; items.removeLast()
        case let .serif(inner):
            items.append(.fontSerif(true)); inner.forEach { applyPrevious($0, items: &items, into: text) }; items.removeLast()
        case let .concat(inner):
            inner.forEach { applyPrevious($0, items: &items, into: text) }
        }
    }

    private func lines(_ text: NSAttributedString, width: CGFloat) -> (starts: [Int], baselines: [CGFloat], count: Int) {
        let storage = NSTextStorage(attributedString: text)
        let manager = NSLayoutManager()
        storage.addLayoutManager(manager)
        let container = NSTextContainer(size: NSSize(width: width, height: 10_000))
        container.lineFragmentPadding = 0
        manager.addTextContainer(container)
        manager.ensureLayout(for: container)
        var starts: [Int] = []
        var baselines: [CGFloat] = []
        manager.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: manager.numberOfGlyphs)) { rect, _, _, glyphRange, _ in
            let chars = manager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
            starts.append(chars.location)
            baselines.append(rect.minY + manager.location(forGlyphAt: glyphRange.location).y)
        }
        return (starts, baselines, starts.count)
    }

    func testMixedStyleArticleKeepsLineBreaksAndBaselinesAtTwoTextSizes() {
        var counts: [CGFloat: Int] = [:]
        for size: CGFloat in [17, 24] {
            var total = 0
            for piece in article {
                let stack = InstantPageTextStyleStack()
                stack.push(.fontSize(size))
                let current = NSMutableAttributedString()
                apply(piece, stack: stack, into: current)
                var items: [InstantPageTextStyle<NSColor>] = [.fontSize(size)]
                let previous = NSMutableAttributedString()
                applyPrevious(piece, items: &items, into: previous)
                XCTAssertEqual(current.string, previous.string)
                let currentLines = lines(current, width: 280)
                let previousLines = lines(previous, width: 280)
                XCTAssertEqual(currentLines.starts, previousLines.starts, "size \(size)")
                XCTAssertEqual(currentLines.baselines, previousLines.baselines, "size \(size)")
                XCTAssertGreaterThan(currentLines.count, 0, "size \(size)")
                if currentLines.count > 1 {
                    XCTAssertEqual(currentLines.baselines, currentLines.baselines.sorted(), "size \(size)")
                }
                total += currentLines.count
            }
            XCTAssertGreaterThan(total, 3, "size \(size)")
            counts[size] = total
        }
        XCTAssertGreaterThanOrEqual(counts[24] ?? 0, counts[17] ?? 0)
    }
}
