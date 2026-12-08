import SwiftUI

struct AutoHeightTextEditor: View {
    @Environment(\.isEnabled) private var isEnabled
    @Binding var text: String
    var minHeight: CGFloat = 34

    var body: some View {
        Group {
            if isEnabled {
                TextEditor(text: $text)
                    .scrollDisabled(true)
            } else {
                Text(verbatim: text)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .environment(\.isEnabled, true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(minHeight: minHeight, alignment: .topLeading)
    }
}
