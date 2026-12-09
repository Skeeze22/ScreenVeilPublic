import SwiftUI

extension View {
    func errorAlert(_ message: Binding<String?>) -> some View {
        alert(String(localized: "Error", defaultValue: "Error"), isPresented: Binding(
            get: { message.wrappedValue != nil },
            set: { if !$0 { message.wrappedValue = nil } }
        )) {
            Button("OK") { message.wrappedValue = nil }
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
