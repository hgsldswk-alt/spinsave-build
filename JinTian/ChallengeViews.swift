import SwiftUI

extension Challenge.Kind {
    var title: String {
        switch self {
        case .envelopes100: return L.t("100 信封挑战")
        case .weeks52: return L.t("52 周挑战")
        case .days365: return L.t("365 天挑战")
        case .custom: return L.t("自定义格子")
        }
    }
}

struct ChallengeWall: View {
    let challenge: Challenge
    let records: [DayRecord]
    let theme: String
    var forShare = false
    @State private var expanded: Bool? = nil

    private var drawn: Set<Int> { challenge.drawn(records) }
    private var saved: Set<Int> {
        Set(SaveCore.saved(challenge.scoped(records)).filter { $0.spunCents % challenge.unitCents == 0 }.map { $0.spunCents / challenge.unitCents })
    }
    private var left: Int { challenge.count - drawn.count }
    private var leftCents: Int { challenge.totalCents - drawn.reduce(0) { $0 + $1 * challenge.unitCents } }
    private var isOpen: Bool { forShare || (expanded ?? (challenge.count <= 100)) }
    private func money(_ cents: Int) -> String { "¥" + Money.display(cents, integersOnly: challenge.unitCents % 100 == 0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(challenge.kind.title).font(.headline)
                Spacer()
                if !forShare {
                    Button(isOpen ? L.t("收起") : L.t("展开")) { expanded = !isOpen }
                        .font(.footnote.bold()).accessibilityIdentifier("challenge.toggle")
                }
            }
            Text(left == 0 ? L.t("挑战完成！") : L.f("剩 %@ 格", String(left)) + " · " + L.f("还差 %@", money(leftCents)))
                .font(.subheadline.monospacedDigit()).foregroundStyle(Palette.sub).accessibilityIdentifier("challenge.left")
            ProgressView(value: Double(drawn.count), total: Double(max(1, challenge.count))).tint(Palette.accent(theme))
            if isOpen {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: challenge.count > 100 ? 15 : 10), spacing: 4) {
                    ForEach(1...max(1, challenge.count), id: \.self) { n in cell(n) }
                }.accessibilityElement(children: .contain).accessibilityIdentifier("challenge.grid")
            }
            if !forShare && drawn.count > 0 {
                ShareLink(item: shareImage, preview: SharePreview(challenge.kind.title, image: shareImage)) {
                    Label(L.t("分享格子墙"), systemImage: "square.and.arrow.up").font(.footnote.bold())
                }.accessibilityIdentifier("challenge.share")
            }
        }
        .padding(14)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("challenge.wall")
    }

    private func cell(_ n: Int) -> some View {
        let isDrawn = drawn.contains(n), isSaved = saved.contains(n)
        let accent = Palette.accent(theme)
        return Text(String(n))
            .font(.system(size: challenge.count > 100 ? 8 : 11, weight: .bold).monospacedDigit())
            .minimumScaleFactor(0.5).lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: challenge.count > 100 ? 16 : 26)
            .foregroundStyle(isDrawn ? Color.white : Palette.sub)
            .background(isDrawn ? (isSaved ? accent : accent.opacity(0.45)) : Palette.background, in: RoundedRectangle(cornerRadius: 5))
            .overlay { if isDrawn { Rectangle().fill(Color.white.opacity(0.7)).frame(height: 1).rotationEffect(.degrees(-30)) } }
    }

    @MainActor private var shareImage: Image {
        let view = ChallengeWall(challenge: challenge, records: records, theme: theme, forShare: true)
            .frame(width: 540).padding(24).background(Palette.background)
            .frame(width: 600, height: 800).background(Palette.background)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return renderer.uiImage.map { Image(uiImage: $0) } ?? Image(systemName: "square.grid.3x3")
    }
}

struct ChallengePicker: View {
    @Binding var kind: Challenge.Kind?
    @Binding var count: String
    @Binding var unit: String
    @Binding var descending: Bool

    var built: Challenge? {
        guard let kind, let unitCents = Money.parse(unit), unitCents > 0 else { return nil }
        var c = Challenge.preset(kind, unitCents: unitCents)
        if kind == .custom { guard let n = Int(count), (1...Challenge.maxCount).contains(n) else { return nil }; c.count = n }
        if kind == .weeks52 { c.descending = descending }
        return c.isValid ? c : nil
    }

    var body: some View {
        Picker(L.t("存钱挑战"), selection: $kind) {
            Text(L.t("不用挑战（随机转盘）")).tag(Challenge.Kind?.none)
            ForEach(Challenge.Kind.allCases, id: \.self) { Text($0.title).tag(Challenge.Kind?.some($0)) }
        }.accessibilityIdentifier("challenge.kind")
        if let kind {
            if kind == .custom {
                TextField(L.t("格子数"), text: $count).keyboardType(.numberPad).accessibilityIdentifier("challenge.count")
            }
            TextField(L.t("每格倍数（元）"), text: $unit).keyboardType(.decimalPad).accessibilityIdentifier("challenge.unit")
            if kind == .weeks52 {
                Toggle(L.t("倒序（从最大的开始）"), isOn: $descending).accessibilityIdentifier("challenge.descending")
            }
            if let built {
                Text(L.f("挑战总额 %@", "¥" + Money.display(built.totalCents, integersOnly: built.unitCents % 100 == 0)))
                    .font(.subheadline.bold()).accessibilityIdentifier("challenge.total")
            }
            Text(L.t(kind == .weeks52 ? "按顺序存（第 n 次存 n）" : "每次随机抽一个没抽过的格子，金额 = 格子编号 × 倍数。"))
                .font(.caption).foregroundStyle(Palette.sub)
            Text(L.t("选了挑战会把目标金额设为挑战总额。")).font(.caption).foregroundStyle(Palette.sub)
        }
    }
}
