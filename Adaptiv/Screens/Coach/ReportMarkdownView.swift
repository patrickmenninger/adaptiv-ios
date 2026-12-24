import AdaptivKit
import SwiftUI

/// A report's blocks as native text. Nothing in it is interpreted again: HTML stays as written and
/// there are no links or images.
struct ReportMarkdownView: View {
    let blocks: [MarkdownBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { item in
                block(item.element)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func block(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let children):
            heading(level, children)
        case .paragraph(let children):
            paragraph(children)
        case .list(let ordered, let start, let items):
            list(ordered: ordered, start: start, items: items)
        case .code(let text):
            Text(text)
                .font(.app(.caption).monospaced())
                .foregroundStyle(Theme.foreground)
        case .rule:
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
                .padding(.vertical, 6)
                .accessibilityHidden(true)
        }
    }

    private func heading(_ level: Int, _ children: [MarkdownInline]) -> some View {
        let font: Font =
            level == 1 ? .headline : level == 2 ? .subheadline.weight(.semibold) : .subheadline.weight(.medium)
        return Text(styled(children))
            .font(font)
            .foregroundStyle(level == 3 ? Theme.muted : Theme.foreground)
            .padding(.top, 6)
            .accessibilityAddTraits(.isHeader)
    }

    private func paragraph(_ children: [MarkdownInline]) -> some View {
        Text(styled(children))
            .font(.app(.subheadline))
            .foregroundStyle(Theme.foreground)
    }

    private func list(ordered: Bool, start: Int, items: [[MarkdownInline]]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(items.enumerated()), id: \.offset) { item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: ordered ? "\(start + item.offset)." : "•")
                        .font(.app(.subheadline).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                    paragraph(item.element)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func styled(_ nodes: [MarkdownInline]) -> AttributedString {
        var result = AttributedString()
        for run in MarkdownRun.runs(nodes) {
            // Plain text: this initializer reads no Markdown.
            var part = AttributedString(run.text)
            var intent: InlinePresentationIntent = []
            if run.isBold { intent.insert(.stronglyEmphasized) }
            if run.isItalic { intent.insert(.emphasized) }
            if run.isCode { intent.insert(.code) }
            if !intent.isEmpty { part.inlinePresentationIntent = intent }
            result.append(part)
        }
        return result
    }
}
