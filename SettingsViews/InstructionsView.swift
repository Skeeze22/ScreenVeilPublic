import SwiftUI
import MarkdownUI

/// Общая разметка
struct InstructionsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(String(localized: "Instruction_Title")).font(.largeTitle).accessibilityAddTraits(.isHeader)
                DisclosureGroup(String(localized: "Capture_guidance_title")) {
                    Text(String(localized: "Capture_guidance_body")).textSelection(.enabled)
                }
                Markdown(String(localized: "Instructions_markdown")).textSelection(.enabled)
            }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }.accessibilityIdentifier("instructions.content")
    }
}

#Preview { InstructionsView().frame(width: 500, height: 700) }
