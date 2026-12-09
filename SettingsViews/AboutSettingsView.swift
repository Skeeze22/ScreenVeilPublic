import SwiftUI

struct AboutSettingsView: View {
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @EnvironmentObject private var runtime: ApplicationRuntime
    
    /// Открывает системное окно создания письма
    private func composeSupportEmail(to recipients: [String], subject: String, body: String, kind: String) {
        guard let service = NSSharingService(named: .composeEmail) else { return }
        AppAnalytics.shared.reportSupportContactOpened(kind: kind, source: "settings_about")
        service.recipients = recipients
        service.subject = subject
        service.perform(withItems: [body])
    }
    
    private func openPaywall(source: String) { runtime.windows.showPaywall(reason: .manual, source: source) }

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Image("AppIconForApp")
                    .resizable()
                    .frame(width: 100, height: 100)
                    .cornerRadius(20)
                    .shadow(radius: 1)
                VStack(alignment: .leading) {
                    Text(String(localized: "App_name_about", comment: "Название приложения в About"))
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(.primary)
                    Text("\(String(localized: "Version", comment: "Версия:")) \(Bundle.main.versionWithBuildNumber)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                    if subscriptionManager.hasActiveSubscription {
                        
                        Text(String(localized: "Pro_sub_ends_at", comment: "PRO подписка закончится:"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.primary)
                        
                        Text("\(subscriptionManager.expectedDate)")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.primary)
                        
                    } else {
                        Button(String(localized: "Buy_a_pro", comment: "Купить PRO подписку")) {
                            openPaywall(source: "settings_about_cta")
                        }
                    }
                    Text(String(localized: "all_rights_reserved", comment: "все права защищены"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }.padding(10)
            Divider()
            VStack(alignment: .leading) {
                Text(String(localized: "FeedBack", comment:"Отзывы и предложения"))
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                Text(String(localized: "Got_idea", comment: "Got a great idea for a new feature? Or maybe something isn't working as expected? Let us know and we'll try our best to improve."))
                    .padding(.horizontal, 10)
                HStack() {
                    Spacer()
                    Button(String(localized: "Report_a_bug", comment: "Сообщить об ошибке")) {
                        composeSupportEmail(to: ["support@arffis.com"], subject: "Bug report", body: "I have a bug", kind: "bug_report")
                    }.padding(.horizontal, 10)
                    Button(String(localized: "Feature_request", comment:"Запросить функции")) {
                        composeSupportEmail(to: ["support@arffis.com"], subject: "Feature request", body: "I have a feature", kind: "feature_request")
                    }
                }.padding(.horizontal, 10)
            }.padding(10)
           // Divider()
        }
        .onAppear {
            subscriptionManager.checkSubscriptionStatus()
        }
    }
}
