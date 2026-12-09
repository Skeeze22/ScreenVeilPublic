import SwiftUI
import LaunchAtLogin

struct GeneralSettingsView: View {
    @State var launchAtLogin = LaunchAtLogin.isEnabled
    @ObservedObject var settings: AppSettings
    
    var body: some View {
        VStack(alignment: .leading){
            HStack(alignment: .top) {
                Text(String(localized: "Launch", comment: "Запуск"))
                    .frame(width: 90,alignment: .trailing)
                VStack(alignment: .leading) {
                    Toggle(isOn: $launchAtLogin) {
                            Text(String(localized: "Launch_at_login", comment: "Открывать при запуске системы"))
                        }.toggleStyle(.checkbox)
                        .onChange(of: launchAtLogin) {
                            LaunchAtLogin.isEnabled = launchAtLogin
                            AppAnalytics.shared.reportToggle(
                                name: "launch_at_login",
                                isEnabled: launchAtLogin,
                                trigger: "settings"
                            )
                        }

                    
                    Toggle(isOn: $settings.showIconInDock) {
                        Text(String(localized: "Show_dock_Icon", comment: "Показывать иконку в dock"))
                    }.toggleStyle(.checkbox)
                    // Скрытие значка Dock

                }
            }
           
            Spacer()
        }
        .padding(.vertical, 20)
        .frame(height: 100)
    }
    
}
 
