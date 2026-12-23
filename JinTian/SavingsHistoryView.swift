import SwiftUI

struct SavingsHistoryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var editing: DayRecord?

    private var records: [DayRecord] {
        model.goal.records.filter { !$0.isDeleted }.sorted { $0.day > $1.day }
    }

    var body: some View {
        SheetFrame(title: L.t("完整历史"), closeIdentifier: "closeHistory") {
            if records.isEmpty {
                ContentUnavailableView(L.t("还没有存钱记录"), systemImage: "calendar")
            } else {
                List(records) { record in
                    Button { editing = record } label: {
                        HStack {
                            Label(record.day, systemImage: record.isSaved ? "checkmark.circle.fill" : "circle.dashed")
                            Spacer()
                            Text(Money.string(record.amountCents)).monospacedDigit()
                        }
                        .foregroundStyle(Palette.ink)
                    }.listRowBackground(Palette.card)
                }
                .sheet(item: $editing) { RecordEditorView(day: $0.day) }
            }
        }
    }
}
