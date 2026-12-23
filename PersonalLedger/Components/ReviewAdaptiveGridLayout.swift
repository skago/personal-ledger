import SwiftUI

/// A small, non-lazy grid that chooses 3 / 2 / 1 columns from the measured
/// ideal width of its children and the actual available width. Used for the
/// review summary and count definitions so huge amounts and Dynamic Type can
/// reflow without truncating a value or relying on an extremely small font.
struct ReviewAdaptiveGridLayout: Layout {
    var maxColumns: Int
    var columnSpacing: CGFloat
    var rowSpacing: CGFloat

    init(maxColumns: Int, columnSpacing: CGFloat = 8, rowSpacing: CGFloat = 12) {
        self.maxColumns = max(1, maxColumns)
        self.columnSpacing = columnSpacing
        self.rowSpacing = rowSpacing
    }

    private struct Plan {
        let columns: Int
        let columnWidth: CGFloat
        let rowHeights: [CGFloat]
        let totalWidth: CGFloat
        let totalHeight: CGFloat
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let plan = plan(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: proposal.width ?? plan.totalWidth,
                      height: proposal.height ?? plan.totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                       subviews: Subviews, cache: inout ()) {
        let plan = plan(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        var index = 0
        for row in plan.rowHeights.indices {
            var x = bounds.minX
            for _ in 0..<plan.columns where index < subviews.count {
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: plan.columnWidth, height: nil)
                )
                x += plan.columnWidth + columnSpacing
                index += 1
            }
            y += plan.rowHeights[row] + rowSpacing
        }
    }

    private func plan(width: CGFloat, subviews: Subviews) -> Plan {
        guard !subviews.isEmpty else {
            return Plan(columns: 1, columnWidth: 0, rowHeights: [],
                        totalWidth: 0, totalHeight: 0)
        }
        let idealWidth = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        var columns = 1

        if width.isFinite {
            for candidate in stride(from: min(maxColumns, subviews.count), through: 1, by: -1) {
                let required = idealWidth * CGFloat(candidate)
                    + columnSpacing * CGFloat(candidate - 1)
                if candidate == 1 || required <= width {
                    columns = candidate
                    break
                }
            }
        } else {
            columns = min(maxColumns, subviews.count)
        }

        let columnWidth: CGFloat
        if width.isFinite {
            columnWidth = columns == 1 ? width : idealWidth
        } else {
            columnWidth = idealWidth
        }

        let rowCount = (subviews.count + columns - 1) / columns
        var rowHeights: [CGFloat] = []
        rowHeights.reserveCapacity(rowCount)
        for row in 0..<rowCount {
            var height: CGFloat = 0
            for column in 0..<columns {
                let item = row * columns + column
                guard item < subviews.count else { break }
                let size = subviews[item].sizeThatFits(
                    ProposedViewSize(width: columnWidth, height: nil)
                )
                height = max(height, size.height)
            }
            rowHeights.append(height)
        }
        let totalHeight = rowHeights.reduce(0, +)
            + rowSpacing * CGFloat(max(0, rowCount - 1))
        let totalWidth = columnWidth * CGFloat(columns)
            + columnSpacing * CGFloat(max(0, columns - 1))
        return Plan(columns: columns, columnWidth: columnWidth,
                    rowHeights: rowHeights, totalWidth: totalWidth,
                    totalHeight: totalHeight)
    }
}

/// A single amount string that first tries the natural size on one line and
/// only then falls back to a modest `minimumScaleFactor` (never a tiny font).
/// The adaptive grid above is the primary layout mechanism; this protects a
/// single-column, very large Dynamic Type + very large amount edge case.
struct ReviewAmountText: View {
    let text: String
    var font: Font
    var weight: Font.Weight

    init(_ text: String, font: Font = .headline, weight: Font.Weight = .semibold) {
        self.text = text
        self.font = font
        self.weight = weight
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(text)
                .font(font)
                .fontWeight(weight)
                .monospacedDigit()
                .fixedSize(horizontal: true, vertical: false)
            Text(text)
                .font(font)
                .fontWeight(weight)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(text)
                .font(.subheadline)
                .fontWeight(weight)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}


/// One paragraph made of ordinary text runs and atomic amount runs. The custom
/// flow layout wraps between runs; an amount is never split into `19,995,000.0`
/// + `0` even at AccessibilityXXXL. Amount runs may scale down by 20% if one
/// number is wider than the whole column; their full digits and precision stay.
struct ReviewAmountSentence: View {
    let text: String
    var font: Font = .subheadline
    var weight: Font.Weight = .regular
    private let tokens: [ReviewAmountSentenceToken]

    init(_ text: String, font: Font = .subheadline, weight: Font.Weight = .regular) {
        self.text = text
        self.font = font
        self.weight = weight
        self.tokens = Self.tokens(for: text)
    }

    /// Tokenization is internal so the P4.1.3 regression tests can verify that
    /// amounts stay atomic and that the whitespace after an amount is a
    /// removable-only-at-line-start token. `text` (and therefore the
    /// accessibility label) is never modified.
    static func tokens(for text: String) -> [ReviewAmountSentenceToken] {
        var result: [ReviewAmountSentenceToken] = []
        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        let matches = AmountTokenRegex.regex.matches(in: text, range: range)
        var cursor = 0

        func appendText(_ textRange: NSRange) {
            guard textRange.length > 0 else { return }
            let piece = nsText.substring(with: textRange)
            let leading = piece.prefix { $0.isWhitespace }
            if !leading.isEmpty {
                result.append(ReviewAmountSentenceToken(
                    id: result.count, text: String(leading), isAmount: false,
                    isCollapsibleSpace: true
                ))
                let rest = piece.dropFirst(leading.count)
                if !rest.isEmpty {
                    result.append(ReviewAmountSentenceToken(
                        id: result.count, text: String(rest), isAmount: false,
                        isCollapsibleSpace: false
                    ))
                }
            } else {
                result.append(ReviewAmountSentenceToken(
                    id: result.count, text: piece, isAmount: false,
                    isCollapsibleSpace: false
                ))
            }
        }

        for match in matches {
            if match.range.location < cursor { continue }
            if match.range.location > cursor {
                appendText(NSRange(location: cursor,
                                   length: match.range.location - cursor))
            }
            // Keep Chinese sentence punctuation attached to the amount token so
            // a bare `。` can never be orphaned on the next line at AXXXL.
            var end = match.range.location + match.range.length
            while end < nsText.length {
                let next = nsText.substring(with: NSRange(location: end, length: 1))
                guard "。，；：".contains(next) else { break }
                end += 1
            }
            result.append(ReviewAmountSentenceToken(
                id: result.count,
                text: nsText.substring(with: NSRange(location: match.range.location,
                                                     length: end - match.range.location)),
                isAmount: true,
                isCollapsibleSpace: false
            ))
            cursor = end
        }
        if cursor < nsText.length {
            appendText(NSRange(location: cursor, length: nsText.length - cursor))
        }
        if result.isEmpty {
            result = [ReviewAmountSentenceToken(id: 0, text: text, isAmount: false,
                                                isCollapsibleSpace: false)]
        }
        return result
    }

    var body: some View {
        ReviewTokenFlowLayout(spacing: 0, rowSpacing: 0) {
            ForEach(tokens) { token in
                if token.isAmount {
                    Text(token.text)
                        .font(font)
                        .fontWeight(weight)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } else {
                    Text(token.text)
                        .font(font)
                        .fontWeight(weight)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutValue(key: ReviewCollapsibleSpaceKey.self,
                                     value: token.isCollapsibleSpace)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text))
    }
}

struct ReviewAmountSentenceToken: Identifiable, Equatable {
    let id: Int
    let text: String
    let isAmount: Bool
    let isCollapsibleSpace: Bool
}

private enum AmountTokenRegex {
    static let regex: NSRegularExpression = {
        // Optional sign / 3-letter currency code / symbol, then a full digit
        // run including grouping separators, decimal mark and optional percent.
        // Pure integers such as a year are also kept together; harmless.
        let pattern = #"(?<![A-Za-z0-9])(?:[+\-−]?(?:[A-Z]{2,3} ?)?[¥$€£₩₹][0-9][0-9.,'’]*|[+\-−]?[A-Z]{2,3} ?[0-9][0-9.,'’]*|[+\-−]?[0-9][0-9.,'’]* ?%|[+\-−]?[0-9][0-9.,'’]*[.,][0-9]+)"#
        return try! NSRegularExpression(pattern: pattern)
    }()
}

private struct ReviewCollapsibleSpaceKey: LayoutValueKey {
    static let defaultValue = false
}

/// Standard wrapping flow in which a subview that is wider than the column is
/// proposed the full width (so its own Text / minimumScaleFactor logic applies).
struct ReviewTokenFlowLayout: Layout {
    var spacing: CGFloat
    var rowSpacing: CGFloat

    private struct Placement {
        let index: Int
        let origin: CGPoint
        let size: CGSize
    }

    private struct Plan {
        let placements: [Placement]
        let usedWidth: CGFloat
        let height: CGFloat
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews,
                      cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let plan = plan(maxWidth: maxWidth, subviews: subviews)
        return CGSize(width: proposal.width ?? plan.usedWidth, height: plan.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                       subviews: Subviews, cache: inout ()) {
        let plan = plan(maxWidth: bounds.width, subviews: subviews)
        for placement in plan.placements {
            subviews[placement.index].place(
                at: CGPoint(x: bounds.minX + placement.origin.x,
                            y: bounds.minY + placement.origin.y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: placement.size.width, height: nil)
            )
        }
    }

    static func shouldCollapseLeadingSpace(isCollapsibleSpace: Bool,
                                           lineHasItems: Bool) -> Bool {
        isCollapsibleSpace && !lineHasItems
    }

    private func plan(maxWidth: CGFloat, subviews: Subviews) -> Plan {
        var placements: [Placement] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var lineHasItems = false
        var usedWidth: CGFloat = 0

        for index in subviews.indices {
            let subview = subviews[index]
            let isCollapsibleSpace = subview[ReviewCollapsibleSpaceKey.self]
            let natural = subview.sizeThatFits(.unspecified)

            // The whitespace after an amount belongs only between inline
            // runs. At a wrapped line start it would be visible indentation,
            // so drop it; inside a line it still separates words normally.
            if Self.shouldCollapseLeadingSpace(isCollapsibleSpace: isCollapsibleSpace,
                                              lineHasItems: lineHasItems) { continue }

            // A run that is wider than the whole column cannot share a line.
            // Give it the full width so text can wrap internally and an amount
            // can apply its modest minimumScaleFactor.
            if natural.width > maxWidth {
                if lineHasItems {
                    y += lineHeight + rowSpacing
                    x = 0
                    lineHeight = 0
                    lineHasItems = false
                }
                let constrained = subview.sizeThatFits(
                    ProposedViewSize(width: maxWidth, height: nil)
                )
                placements.append(Placement(index: index, origin: CGPoint(x: 0, y: y),
                                            size: CGSize(width: maxWidth,
                                                         height: constrained.height)))
                usedWidth = max(usedWidth, maxWidth)
                y += constrained.height + rowSpacing
                lineHeight = 0
                lineHasItems = false
                continue
            }

            if lineHasItems && x + natural.width > maxWidth {
                y += lineHeight + rowSpacing
                x = 0
                lineHeight = 0
                lineHasItems = false
            }
            if Self.shouldCollapseLeadingSpace(isCollapsibleSpace: isCollapsibleSpace,
                                              lineHasItems: lineHasItems) { continue }

            let measured = subview.sizeThatFits(
                ProposedViewSize(width: natural.width, height: nil)
            )
            placements.append(Placement(index: index, origin: CGPoint(x: x, y: y),
                                        size: CGSize(width: natural.width,
                                                     height: measured.height)))
            usedWidth = max(usedWidth, x + natural.width)
            x += natural.width + spacing
            lineHeight = max(lineHeight, measured.height)
            lineHasItems = true
        }
        let height = lineHasItems ? y + lineHeight : max(0, y - rowSpacing)
        return Plan(placements: placements, usedWidth: usedWidth, height: height)
    }
}
