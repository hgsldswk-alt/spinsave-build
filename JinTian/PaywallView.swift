import StoreKit
import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dynamicTypeSize) private var dynamicType
    var continueToHome: (() -> Void)? = nil

    private var product: Product? { model.products.first { $0.id == model.proID } }
    private var purchased: Bool { model.data.entitlement.purchasedPro }

    var body: some View {
        SheetFrame(title: "", closeIdentifier: continueToHome == nil ? "closePaywall" : "continueToHome",
                   closeAction: continueToHome ?? dismissPaywall,
                   closeTitle: continueToHome == nil ? L.t("关闭") : L.t("继续用免费版")) {
            ScrollView {
                VStack(spacing: 20) {
                    hero
                    features
                    comparison
                    if dynamicType.isAccessibilitySize { purchaseArea }
                }
                .padding(.horizontal, 18).padding(.bottom, 18)
                .frame(maxWidth: 580).frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !dynamicType.isAccessibilitySize {
                    purchaseArea.frame(maxWidth: 580).frame(maxWidth: .infinity)
                        .background(Palette.background)
                }
            }
            .task { if !purchased { await model.loadProducts() } }
            .onChange(of: purchased) { _, unlocked in if unlocked { continueToHome?() } }
        }
    }

    private func dismissPaywall() { model.sheet = nil }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            WheelView(config: WheelConfig())
                .frame(width: 148, height: 148)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            Text(purchased ? L.t("已解锁高级版") : L.t("解锁高级版"))
                .font(.largeTitle.bold()).accessibilityIdentifier("paywallTitle")
            Text(L.t("把每一笔小积累，攒成看得见的进步。"))
                .font(.subheadline).foregroundStyle(Color.white.opacity(0.88))
            let remaining = model.data.entitlement.remainingDays(at: model.now)
            if !purchased, model.premium, remaining > 0 {
                Text(L.f("高级功能还剩 %@ 天", String(remaining)))
                    .font(.footnote.bold()).foregroundStyle(Palette.coinLight)
                    .accessibilityIdentifier("trialRemaining")
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(
            LinearGradient(colors: [Palette.color(0x1C4032), Palette.color(0x426C56)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22)
        )
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 16) {
            feature("flag.2.crossed", 0x276749, "不限存钱目标", "旅行、应急金和大件愿望，各用一个转盘。")
            feature("chart.bar.xaxis", 0x375D85, "完整历史与统计", "回看每笔记录，用图表和年度回顾看清进步。")
            feature("square.and.arrow.up", 0x946124, "导出存钱记录", "把记录存成 CSV，用表格整理和备份。")
            feature("rectangle.on.rectangle", 0x375D85, "全部小组件样式", "桌面中号和锁屏都能看到今天的进度。")
            feature("bell.badge", 0x946124, "额外提醒与补签", "多一次提醒，漏记时也能把打卡补回来。")
            feature("paintpalette", 0x8A5149, "转盘主题配色", "用自己喜欢的颜色攒钱。")
        }.card()
    }

    private func feature(_ icon: String, _ tint: UInt32, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(Palette.color(tint), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(L.t(title)).font(.headline)
                Text(L.t(detail)).font(.subheadline).foregroundStyle(Palette.ink.opacity(0.76))
            }
        }.accessibilityElement(children: .combine)
    }

    private var comparison: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 12) {
            GridRow {
                Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                Text(L.t("免费版"))
                Text(L.t("高级版")).foregroundStyle(Palette.mint)
            }.font(.subheadline.bold())
            Divider()
            comparisonRow("目标", "1 个", "不限")
            comparisonRow("历史", "近期", "全部")
            comparisonRow("小组件", "桌面小号", "桌面与锁屏")
            comparisonRow("每天提醒", "基础", "可加一次")
        }.card().accessibilityIdentifier("premiumComparison")
    }

    private func comparisonRow(_ name: String, _ free: String, _ pro: String) -> some View {
        GridRow {
            Text(L.t(name)).foregroundStyle(Palette.ink.opacity(0.76))
            Text(L.t(free))
            Text(L.t(pro)).fontWeight(.semibold)
        }.font(.footnote)
    }

    private var purchaseArea: some View {
        VStack(spacing: 8) {
            if !purchased {
                Button {
                    Task { await model.purchasePremium() }
                } label: {
                    VStack(spacing: 3) {
                        if model.purchasing {
                            ProgressView().tint(.white)
                        } else if let product {
                            Label(L.f("一次买断 %@", product.displayPrice), systemImage: "lock.open.fill").font(.headline)
                        } else {
                            Text(L.t(model.productLoadFailed ? "暂时无法获取价格" : "正在获取价格…")).font(.headline)
                        }
                        Text(L.t("一次买断 · 永久使用")).font(.caption.bold())
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52).padding(.vertical, 4)
                    .background(Palette.color(product == nil || model.purchasing ? 0x50665B : 0x24513F),
                                in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(.plain).disabled(product == nil || model.purchasing)
                    .accessibilityIdentifier("buyPro")
                if model.productLoadFailed {
                    Button(L.t("重新加载")) { Task { await model.loadProducts() } }
                }
            }
            Text(L.t("无订阅、无广告")).font(.footnote).foregroundStyle(Palette.ink.opacity(0.76))
            Button(L.t("恢复购买")) { Task { await model.restore() } }
                .font(.footnote.bold()).frame(minHeight: 44)
                .disabled(model.purchasing).accessibilityIdentifier("restorePurchases")
        }.padding(.horizontal, 18).padding(.top, 10)
    }
}

struct AchievementView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        SheetFrame(title: L.t("新的里程碑"), closeIdentifier: "closeAchievement") {
            VStack(spacing: 24) {
                Image(systemName: "medal.fill").font(.system(size: 84)).foregroundStyle(Palette.gold)
                ForEach(model.achievementIDs, id: \.self) { Text(L.achievement($0)).font(.title2.bold()) }
                Text(L.t("每一笔小小的积累，都算数。"))
                Button(L.t("晒一下")) { model.share(model.achievementIDs.contains("goal") ? .goal : .streak) }.buttonStyle(PrimaryButtonStyle())
            }.padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
