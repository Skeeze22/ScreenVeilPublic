import SwiftUI

struct StoreView: View {
    @ObservedObject var viewModel: PaywallViewModel

    private var isLoadingProducts: Bool { viewModel.isLoadingProducts }
    private var isPurchasing: Bool { viewModel.isPurchasing }
    private var isRestoring: Bool { viewModel.isRestoring }
    private var actionError: String? { viewModel.actionError }

    private var orderedProducts: [StoreProduct] { viewModel.products }
    private var selectedProduct: StoreProduct? { viewModel.selectedProduct }

    private var highlightedMessage: String? { viewModel.reason.message }

    private var benefitRows: [StoreBenefit] {
        [
            StoreBenefit(
                icon: "square.stack.3d.up.fill",
                text: sanitizedBenefitText(
                    String(localized: "reason_to_by_checked_0", comment: "✅ ∞ количество панелей любых типов")
                )
            ),
            StoreBenefit(
                icon: "bolt.badge.clock.fill",
                text: sanitizedBenefitText(
                    String(localized: "reason_to_by_checked_1", comment: "✅ ∞ количество динамических панелей")
                )
            ),
            StoreBenefit(
                icon: "bookmark.circle.fill",
                text: sanitizedBenefitText(
                    String(localized: "reason_to_by_checked_2", comment: "✅ ∞ количество сохраненных пресетов")
                )
            )
        ]
    }

    private var annualSavingsPercent: Int? { viewModel.annualSavingsPercent }

    private var ctaTitle: String {
        if let selectedProduct {
            return "\(String(localized: "Buy_a_pro", comment: "Купить PRO подписку")) • \(selectedProduct.displayPrice)"
        }

        return String(localized: "Buy_a_pro", comment: "Купить PRO подписку")
    }

    var body: some View {
        ZStack {
            paywallBackground

            VStack(spacing: 12) {
                heroSection
                benefitsSection
                plansSection
                purchaseSection
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            await viewModel.load()
        }
        .onAppear { viewModel.appeared() }
        .onDisappear { viewModel.disappeared() }
    }

    private var paywallBackground: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.98, green: 0.96, blue: 0.92),
                    Color.white,
                    Color(red: 0.94, green: 0.97, blue: 1.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(Color(red: 0.99, green: 0.78, blue: 0.62).opacity(0.42))
                .frame(width: 240, height: 240)
                .blur(radius: 14)
                .offset(x: 170, y: -280)

            Circle()
                .fill(Color(red: 0.38, green: 0.63, blue: 1.0).opacity(0.18))
                .frame(width: 280, height: 280)
                .blur(radius: 20)
                .offset(x: 170, y: 260)
        }
        .ignoresSafeArea()
    }

    private var heroSection: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.94),
                            Color(red: 0.98, green: 0.97, blue: 0.94).opacity(0.96)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .stroke(Color.white.opacity(0.9), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.08), radius: 24, x: 0, y: 14)

            Circle()
                .fill(Color(red: 0.96, green: 0.81, blue: 0.67).opacity(0.5))
                .frame(width: 96, height: 96)
                .blur(radius: 6)
                .offset(x: 24, y: -34)

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(String(localized: "Pro_Subscription", comment: "Pro подписка"), systemImage: "sparkles")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(red: 0.12, green: 0.28, blue: 0.84))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.88), in: Capsule())

                    Spacer()
                }

                Text(String(localized: "Buy_pro_CTA", comment: "Пользуйтесь всем функционалом без ограничений"))
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundStyle(Color(red: 0.09, green: 0.1, blue: 0.14))
                    .lineSpacing(-2)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(String(localized: "Pro_Subscription", comment: "Pro подписка"))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(red: 0.29, green: 0.33, blue: 0.43))

                if let highlightedMessage {
                    Text(highlightedMessage)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(red: 0.37, green: 0.41, blue: 0.47))
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.74), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
            }
            .padding(18)
        }
    }

    private var benefitsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(benefitRows) { benefit in
                HStack(alignment: .center, spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(red: 0.98, green: 0.9, blue: 0.64))

                        Image(systemName: benefit.icon)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Color(red: 0.76, green: 0.55, blue: 0.09))
                    }
                    .frame(width: 38, height: 38)

                    Text(benefit.text)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(red: 0.12, green: 0.13, blue: 0.16))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading)
                }
            }
        }
        .padding(16)
        .background(.white.opacity(0.84), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(Color.white.opacity(0.86), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.05), radius: 18, x: 0, y: 12)
    }

    private var plansSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(localized: "Paywall_choose_plan", comment: "Выберите план"))
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(red: 0.09, green: 0.1, blue: 0.14))

            if isLoadingProducts {
                loadingPlansCard
            } else if orderedProducts.isEmpty {
                unavailablePlansCard
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 200, maximum: 260), spacing: 14)],
                    spacing: 14
                ) {
                    ForEach(orderedProducts, id: \.id) { product in
                        planCard(for: product)
                    }
                }
            }
        }
        .padding(16)
        .background(.white.opacity(0.74), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(Color.white.opacity(0.82), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.05), radius: 18, x: 0, y: 12)
    }

    private var loadingPlansCard: some View {
        HStack(spacing: 12) {
            ProgressView()
                .controlSize(.regular)

            Text(String(localized: "Paywall_loading_products", comment: "Загружаем варианты подписки"))
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 104)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var unavailablePlansCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "Something goes wrong...", comment: "Что-то пошло не так"))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            Text(String(localized: "Paywall_loading_retry", comment: "Попробуйте открыть окно подписки ещё раз"))
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func planCard(for product: StoreProduct) -> some View {
        let isSelected = selectedProduct?.id == product.id

        return Button {
            viewModel.select(product.id)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let badgeValue = annualSavingsPercent, isYearlyProduct(product) {
                            Text(discountBadgeText(percent: badgeValue))
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundStyle(Color(red: 0.11, green: 0.47, blue: 0.24))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0.79, green: 0.95, blue: 0.8),
                                            Color(red: 0.67, green: 0.9, blue: 0.73)
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    ),
                                    in: Capsule()
                                )
                        } else {
                            Color.clear
                                .frame(height: 29)
                        }

                        Text(planTitle(for: product))
                            .font(.system(size: 20, weight: .black, design: .rounded))
                            .foregroundStyle(Color(red: 0.11, green: 0.12, blue: 0.15))

                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text(product.displayPrice)
                                .font(.system(size: 24, weight: .black, design: .rounded))
                                .foregroundStyle(Color(red: 0.11, green: 0.12, blue: 0.15))

                            Text(planBillingCycle(for: product))
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.38, green: 0.42, blue: 0.48))
                        }

                        if isYearlyProduct(product) {
                            Text(String(localized: "Paywall_best_value", comment: "Лучший выбор"))
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 0.11, green: 0.47, blue: 0.24))
                        }
                    }

                    Spacer()

                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(isSelected ? Color(red: 0.18, green: 0.44, blue: 0.97) : Color.gray.opacity(0.4))
                }

                Spacer(minLength: 4)

                Text(planBillingDescription(for: product))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(red: 0.38, green: 0.42, blue: 0.48))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(isSelected ? Color.white.opacity(0.98) : Color.white.opacity(0.68))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        isSelected ? Color(red: 0.18, green: 0.44, blue: 0.97) : Color.white.opacity(0.82),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
            .shadow(color: Color.black.opacity(isSelected ? 0.09 : 0.04), radius: 20, x: 0, y: 10)
        }
        .buttonStyle(.plain)
    }

    private var purchaseSection: some View {
        VStack(spacing: 10) {
            Button {
                Task {
                    await viewModel.purchase()
                }
            } label: {
                HStack(spacing: 10) {
                    if isPurchasing {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    }

                    Text(ctaTitle)
                        .font(.system(size: 15, weight: .black, design: .rounded))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    LinearGradient(
                        colors: [
                            Color(red: 0.23, green: 0.49, blue: 1.0),
                            Color(red: 0.15, green: 0.38, blue: 0.96)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: RoundedRectangle(cornerRadius: 24, style: .continuous)
                )
                .shadow(color: Color(red: 0.16, green: 0.36, blue: 0.92).opacity(0.3), radius: 22, x: 0, y: 12)
            }
            .buttonStyle(.plain)
            .disabled(selectedProduct == nil || isLoadingProducts || isPurchasing || isRestoring)
            .opacity(selectedProduct == nil || isLoadingProducts ? 0.7 : 1)

            if viewModel.lastOutcome == .pending {
                Text(String(localized: "Purchase_pending", defaultValue: "Purchase is awaiting approval. Access will update automatically."))
                    .font(.callout).foregroundStyle(.secondary)
            }
            if let actionError {
                Text(actionError)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            ViewThatFits {
                footerActionsLayout
                footerActionsStackedLayout
            }
        }
    }

    private var footerActionsLayout: some View {
        HStack(spacing: 16) {
            restoreButton
            footerDivider
            footerLink(title: String(localized: "Paywall_privacy_policy", comment: "Политика конфиденциальности"), destination: "https://screenveil.netlify.app/privacy")
            footerDivider
            footerLink(title: String(localized: "Paywall_terms_of_use", comment: "Условия использования"), destination: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
        }
    }

    private var footerActionsStackedLayout: some View {
        VStack(spacing: 10) {
            restoreButton
            HStack(spacing: 16) {
                footerLink(title: String(localized: "Paywall_privacy_policy", comment: "Политика конфиденциальности"), destination: "https://screenveil.netlify.app/privacy")
                footerDivider
                footerLink(title: String(localized: "Paywall_terms_of_use", comment: "Условия использования"), destination: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")
            }
        }
    }

    private var restoreButton: some View {
        Button {
            Task {
                await viewModel.restore()
            }
        } label: {
            HStack(spacing: 8) {
                if isRestoring {
                    ProgressView()
                        .controlSize(.small)
                }

                Text(String(localized: "Paywall_restore_purchases", comment: "Восстановить покупки"))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
            }
            .foregroundStyle(Color(red: 0.34, green: 0.38, blue: 0.45))
        }
        .buttonStyle(.plain)
        .disabled(isPurchasing || isRestoring)
    }

    private var footerDivider: some View {
        Rectangle()
            .fill(Color.secondary.opacity(0.2))
            .frame(width: 1, height: 12)
    }

    private func footerLink(title: String, destination: String) -> some View {
        Link(title, destination: URL(string: destination)!)
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(Color(red: 0.34, green: 0.38, blue: 0.45))
    }

    private func isYearlyProduct(_ product: StoreProduct) -> Bool {
        product.id == StoreProductID.annual
    }

    private func isMonthlyProduct(_ product: StoreProduct) -> Bool {
        product.id == StoreProductID.monthly
    }

    private func planTitle(for product: StoreProduct) -> String {
        if isYearlyProduct(product) {
            return String(localized: "Paywall_annual", comment: "Годовой")
        }

        if isMonthlyProduct(product) {
            return String(localized: "Paywall_monthly", comment: "Месячный")
        }

        return product.displayName.uppercased()
    }

    private func planBillingCycle(for product: StoreProduct) -> String {
        if isYearlyProduct(product) {
            return String(localized: "Paywall_per_year_short", comment: "Короткая подпись /год")
        }

        if isMonthlyProduct(product) {
            return String(localized: "Paywall_per_month_short", comment: "Короткая подпись /мес")
        }

        return product.displayName
    }

    private func planBillingDescription(for product: StoreProduct) -> String {
        if isYearlyProduct(product) {
            return String(localized: "Paywall_billed_annually", comment: "Списание раз в год")
        }

        if isMonthlyProduct(product) {
            return String(localized: "Paywall_billed_monthly", comment: "Списание раз в месяц")
        }

        return product.displayName
    }

    private func sanitizedBenefitText(_ text: String) -> String {
        text.replacingOccurrences(of: "✅ ", with: "")
    }

    private func discountBadgeText(percent: Int) -> String {
        String(
            format: String(localized: "Paywall_discount_badge", comment: "Текст бейджа со скидкой для годового плана"),
            locale: Locale.current,
            Int64(percent)
        )
    }
}

private struct StoreBenefit: Identifiable {
    let id = UUID()
    let icon: String
    let text: String
}
