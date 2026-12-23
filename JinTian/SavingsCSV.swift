import SwiftUI
import UniformTypeIdentifiers

struct SavingsCSV: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    private let content: Data

    init(goals: [Goal]) {
        var rows = [[L.t("目标"), L.t("日期"), L.f("金额（%@）", Money.symbol())]]
        for goal in goals {
            let name = Self.spreadsheetText(L.goalName(goal))
            for record in SaveCore.saved(goal.records).sorted(by: { $0.day < $1.day }) {
                let amount = String(format: "%d.%02d", record.amountCents / 100, record.amountCents % 100)
                rows.append([name, record.day, amount])
            }
        }
        let text = rows.map { row in row.map(Self.quoted).joined(separator: ",") }.joined(separator: "\r\n")
        content = Data(("\u{FEFF}" + text + "\r\n").utf8)
    }

    init(configuration: ReadConfiguration) throws {
        guard let content = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.content = content
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: content)
    }

    private static func quoted(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func spreadsheetText(_ value: String) -> String {
        let ignored = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        let significant = value.trimmingCharacters(in: ignored)
        guard let first = significant.first, "=+-@".contains(first) else { return value }
        return "'" + value
    }
}
