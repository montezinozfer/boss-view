import Foundation

/// Turns pasted lyrics into slides.
public enum LyricsParser {
    /// Splits `text` into slides at blank lines or at lines made only of hyphens.
    ///
    /// Lines made only of whitespace count as blank. Trailing whitespace is
    /// removed from every line, leading whitespace from each block, and empty
    /// blocks are dropped. Windows and classic Mac line endings are accepted.
    public static func slides(from text: String, style: TextStyle = .default) -> [Slide] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var blocks: [[String]] = []
        var current: [String] = []

        for rawLine in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = trimmingTrailingWhitespace(rawLine)
            if isSeparator(line) {
                if !current.isEmpty {
                    blocks.append(current)
                    current = []
                }
            } else {
                // Leading whitespace is dropped too: slides are centered by default.
                current.append(String(line.drop(while: \.isWhitespace)))
            }
        }
        if !current.isEmpty {
            blocks.append(current)
        }

        return blocks.map { Slide(text: $0.joined(separator: "\n"), style: style) }
    }

    /// A blank line, or a line of hyphens such as `-` or `---`.
    private static func isSeparator(_ line: Substring) -> Bool {
        let content = line.drop(while: \.isWhitespace)
        return content.isEmpty || content.allSatisfy { $0 == "-" }
    }

    private static func trimmingTrailingWhitespace(_ line: Substring) -> Substring {
        var end = line.endIndex
        while end > line.startIndex {
            let previous = line.index(before: end)
            guard line[previous].isWhitespace else { break }
            end = previous
        }
        return line[line.startIndex..<end]
    }
}
