import Foundation

// The web app's `domain/coaching/report-markdown.ts`: a small Markdown reader for coach reports. The
// result is plain data, so HTML in the text stays literal text and a link keeps only its text. It
// works on UTF-16 units, as JavaScript does, so that the same text is cut at the same places.

public enum MarkdownInline: Sendable, Equatable {
    case text(String)
    case bold([MarkdownInline])
    case italic([MarkdownInline])
    case code(String)
}

public enum MarkdownBlock: Sendable, Equatable {
    /// Level 1 to 3.
    case heading(Int, [MarkdownInline])
    case paragraph([MarkdownInline])
    case list(ordered: Bool, start: Int, items: [[MarkdownInline]])
    case code(String)
    case rule
}

/// A stretch of one line with one style.
public struct MarkdownRun: Sendable, Equatable {
    public let text: String
    public let isBold: Bool
    public let isItalic: Bool
    public let isCode: Bool

    public static func runs(_ nodes: [MarkdownInline]) -> [MarkdownRun] {
        var result: [MarkdownRun] = []
        append(nodes, bold: false, italic: false, to: &result)
        return result
    }

    private static func append(
        _ nodes: [MarkdownInline], bold: Bool, italic: Bool, to result: inout [MarkdownRun]
    ) {
        for node in nodes {
            switch node {
            case .text(let text):
                result.append(MarkdownRun(text: text, isBold: bold, isItalic: italic, isCode: false))
            case .code(let text):
                result.append(MarkdownRun(text: text, isBold: bold, isItalic: italic, isCode: true))
            case .bold(let children):
                append(children, bold: true, italic: italic, to: &result)
            case .italic(let children):
                append(children, bold: bold, italic: true, to: &result)
            }
        }
    }
}

public enum ReportMarkdown {
    public static func parse(_ markdown: String) -> [MarkdownBlock] {
        var lines = Array(markdown.utf16).split(separator: Unit.newline, omittingEmptySubsequences: false)
            .map { Array($0) }
        // `\r\n` ends a line too; a lone `\r` stays in it.
        for index in lines.indices.dropLast() where lines[index].last == Unit.carriageReturn {
            lines[index].removeLast()
        }

        var blocks: [MarkdownBlock] = []
        var paragraph: [[UInt16]] = []
        var list: (ordered: Bool, start: Int, items: [[UInt16]])?

        func closeParagraph() {
            if !paragraph.isEmpty {
                blocks.append(.paragraph(inline(Array(paragraph.joined(separator: [Unit.space])), depth: 0)))
            }
            paragraph = []
        }
        func closeList() {
            if let open = list {
                let items = open.items.map { inline($0, depth: 0) }
                blocks.append(.list(ordered: open.ordered, start: open.start, items: items))
            }
            list = nil
        }

        var number = 0
        while number < lines.count {
            let line = lines[number]
            number += 1
            let trimmed = trim(line)

            if isFence(trimmed) {
                closeParagraph()
                closeList()
                var code: [[UInt16]] = []
                while number < lines.count, !isFence(trim(lines[number])) {
                    code.append(lines[number])
                    number += 1
                }
                // The closing fence.
                number += 1
                blocks.append(.code(string(Array(code.joined(separator: [Unit.newline])))))
                continue
            }
            if trimmed.isEmpty {
                closeParagraph()
                continue
            }
            if let found = heading(line) {
                closeParagraph()
                closeList()
                blocks.append(.heading(found.level, inline(stripClosingHashes(trim(found.text)), depth: 0)))
                continue
            }
            if isRule(trimmed) {
                closeParagraph()
                closeList()
                blocks.append(.rule)
                continue
            }
            let bulleted = bullet(line)
            let numbered = bulleted == nil ? numberedItem(line) : nil
            if let content = bulleted ?? numbered?.text {
                closeParagraph()
                let ordered = numbered != nil
                if let open = list, open.ordered != ordered { closeList() }
                if list == nil { list = (ordered, numbered?.number ?? 1, []) }
                list?.items.append(trim(content))
                continue
            }
            if let open = list, let first = line.first, isSpaceOrTab(first) {
                // An indented continuation line belongs to the last item.
                list?.items[open.items.count - 1] += [Unit.space] + trimmed
                continue
            }
            closeList()
            paragraph.append(trimmed)
        }
        closeParagraph()
        closeList()
        return blocks
    }

    // MARK: - Inline

    /// How far a delimiter looks for its partner. A longer span is plain text.
    private static let maxSpan = 500
    private static let maxDepth = 3

    private static func inline(_ s: [UInt16], depth: Int) -> [MarkdownInline] {
        var out: [MarkdownInline] = []
        var buffer: [UInt16] = []
        func flush() {
            if !buffer.isEmpty { out.append(.text(string(buffer))) }
            buffer = []
        }
        func at(_ index: Int) -> UInt16? { s.indices.contains(index) ? s[index] : nil }
        func slice(_ from: Int, _ to: Int) -> [UInt16] { Array(s[from..<to]) }

        var i = 0
        while i < s.count {
            let c = s[i]
            if c == Unit.backtick {
                if let j = findClose(s, [c], from: i + 1), j > i + 1 {
                    flush()
                    out.append(.code(string(slice(i + 1, j))))
                    i = j + 1
                    continue
                }
            } else if c == Unit.openBracket, depth < maxDepth {
                if let close = findClose(s, [Unit.closeBracket], from: i + 1), close > i + 1,
                    at(close + 1) == Unit.openParen, let paren = findUrlEnd(s, from: close + 2), paren > close + 1
                {
                    flush()
                    out += inline(slice(i + 1, close), depth: depth + 1)
                    i = paren + 1
                    continue
                }
            } else if c == Unit.asterisk || c == Unit.underscore, depth < maxDepth {
                let star = c == Unit.asterisk
                let boundaryOk = star || !isWordUnit(at(i - 1))
                if boundaryOk, at(i + 1) == c {
                    // Bold: **x** or __x__.
                    let inner = i + 2
                    if !isSpace(at(inner)),
                        let j = findClose(
                            s, [c, c], from: inner + 1,
                            accept: { k in !isSpace(at(k - 1)) && (star || !isWordUnit(at(k + 2))) }),
                        j > inner
                    {
                        flush()
                        out.append(.bold(inline(slice(inner, j), depth: depth + 1)))
                        i = j + 2
                        continue
                    }
                } else if boundaryOk, at(i + 1) != c, !isSpace(at(i + 1)) {
                    // Italic: *x* or _x_.
                    if let j = findClose(
                        s, [c], from: i + 2,
                        accept: { k in
                            !isSpace(at(k - 1)) && at(k + 1) != c && at(k - 1) != c && (star || !isWordUnit(at(k + 1)))
                        }), j > i + 1
                    {
                        flush()
                        out.append(.italic(inline(slice(i + 1, j), depth: depth + 1)))
                        i = j + 1
                        continue
                    }
                }
            }
            buffer.append(c)
            i += 1
        }
        flush()
        return merged(out)
    }

    /// Adjacent text becomes one.
    private static func merged(_ nodes: [MarkdownInline]) -> [MarkdownInline] {
        var result: [MarkdownInline] = []
        var pending = ""
        for node in nodes {
            if case .text(let text) = node {
                pending += text
            } else {
                if !pending.isEmpty { result.append(.text(pending)) }
                pending = ""
                result.append(node)
            }
        }
        if !pending.isEmpty { result.append(.text(pending)) }
        return result
    }

    private static func findClose(
        _ s: [UInt16], _ token: [UInt16], from: Int, accept: (Int) -> Bool = { _ in true }
    ) -> Int? {
        let end = min(s.count - token.count, from + maxSpan)
        var j = from
        while j <= end {
            if s[j] == token[0], token.count == 1 || s[j + 1] == token[1], accept(j) { return j }
            j += 1
        }
        return nil
    }

    /// The ")" ending a link's address, with balanced parentheses inside it.
    private static func findUrlEnd(_ s: [UInt16], from: Int) -> Int? {
        let end = min(s.count - 1, from + maxSpan)
        var open = 0
        var j = from
        while j <= end {
            if s[j] == Unit.openParen {
                open += 1
            } else if s[j] == Unit.closeParen {
                if open == 0 { return j }
                open -= 1
            }
            j += 1
        }
        return nil
    }

    // MARK: - Lines

    private static func isFence(_ trimmed: [UInt16]) -> Bool {
        trimmed.starts(with: [Unit.backtick, Unit.backtick, Unit.backtick])
    }

    /// What follows the marker's spaces; nil without one, or with a line break inside, which the web
    /// app's patterns do not match.
    private static func content(_ line: [UInt16], after index: Int) -> [UInt16]? {
        var start = index
        guard start < line.count, isSpaceOrTab(line[start]) else { return nil }
        while start < line.count, isSpaceOrTab(line[start]) { start += 1 }
        let rest = Array(line[start...])
        return rest.contains(where: isLineBreak) ? nil : rest
    }

    private static func heading(_ line: [UInt16]) -> (level: Int, text: [UInt16])? {
        var index = 0
        while index < 3, index < line.count, line[index] == Unit.space { index += 1 }
        var hashes = 0
        while index < line.count, line[index] == Unit.hash {
            hashes += 1
            index += 1
        }
        guard (1...6).contains(hashes), let text = content(line, after: index) else { return nil }
        return (min(hashes, 3), text)
    }

    private static func indent(_ line: [UInt16]) -> Int {
        var index = 0
        while index < line.count, isSpaceOrTab(line[index]) { index += 1 }
        return index
    }

    private static func bullet(_ line: [UInt16]) -> [UInt16]? {
        let index = indent(line)
        guard index < line.count, [Unit.hyphen, Unit.asterisk, Unit.plus].contains(line[index]) else { return nil }
        return content(line, after: index + 1)
    }

    private static func numberedItem(_ line: [UInt16]) -> (number: Int, text: [UInt16])? {
        var index = indent(line)
        var digits = 0
        var number = 0
        while index < line.count, (Unit.zero...Unit.nine).contains(line[index]), digits < 10 {
            number = number * 10 + Int(line[index] - Unit.zero)
            digits += 1
            index += 1
        }
        guard (1...9).contains(digits), index < line.count,
            line[index] == Unit.period || line[index] == Unit.closeParen,
            let text = content(line, after: index + 1)
        else { return nil }
        return (number, text)
    }

    private static func isRule(_ trimmed: [UInt16]) -> Bool {
        guard trimmed.count >= 3, let first = trimmed.first, first == Unit.hyphen || first == Unit.asterisk
        else { return false }
        return trimmed.allSatisfy { $0 == first }
    }

    /// "Title ##" -> "Title".
    private static func stripClosingHashes(_ text: [UInt16]) -> [UInt16] {
        var end = text.count
        while end > 0, text[end - 1] == Unit.hash { end -= 1 }
        if end == text.count || end == 0 || !isSpaceOrTab(text[end - 1]) { return text }
        var kept = Array(text[..<end])
        while let last = kept.last, isWhitespace(last) { kept.removeLast() }
        return kept
    }

    // MARK: - Characters

    private enum Unit {
        static let newline: UInt16 = 0x0A
        static let carriageReturn: UInt16 = 0x0D
        static let space: UInt16 = 0x20
        static let tab: UInt16 = 0x09
        static let hash: UInt16 = 0x23
        static let openParen: UInt16 = 0x28
        static let closeParen: UInt16 = 0x29
        static let asterisk: UInt16 = 0x2A
        static let plus: UInt16 = 0x2B
        static let hyphen: UInt16 = 0x2D
        static let period: UInt16 = 0x2E
        static let zero: UInt16 = 0x30
        static let nine: UInt16 = 0x39
        static let openBracket: UInt16 = 0x5B
        static let closeBracket: UInt16 = 0x5D
        static let underscore: UInt16 = 0x5F
        static let backtick: UInt16 = 0x60
    }

    private static func string(_ units: [UInt16]) -> String {
        String(decoding: units, as: UTF16.self)
    }

    private static func isSpaceOrTab(_ unit: UInt16) -> Bool { unit == Unit.space || unit == Unit.tab }

    /// Nil, the end of the text, counts as a space.
    private static func isSpace(_ unit: UInt16?) -> Bool { unit.map(isSpaceOrTab) ?? true }

    private static func isLineBreak(_ unit: UInt16) -> Bool {
        unit == Unit.newline || unit == Unit.carriageReturn || unit == 0x2028 || unit == 0x2029
    }

    /// What JavaScript's `trim` removes.
    private static func isWhitespace(_ unit: UInt16) -> Bool {
        switch unit {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF: true
        default: false
        }
    }

    private static func trim(_ units: [UInt16]) -> [UInt16] {
        var start = 0
        var end = units.count
        while start < end, isWhitespace(units[start]) { start += 1 }
        while end > start, isWhitespace(units[end - 1]) { end -= 1 }
        return Array(units[start..<end])
    }

    /// A letter or number. Half of a surrogate pair is neither, as in the web app.
    private static func isWordUnit(_ unit: UInt16?) -> Bool {
        guard let unit, let scalar = Unicode.Scalar(unit) else { return false }
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber,
            .letterNumber, .otherNumber:
            return true
        default:
            return false
        }
    }
}
