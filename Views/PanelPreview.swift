import SwiftUI


struct PanelPreview: View {
    var body: some View { PanelContent(configuration: .defaults(for: .Text)).frame(width: 300, height: 200) }
}

#Preview { PanelPreview() }
