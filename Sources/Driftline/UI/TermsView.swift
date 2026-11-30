import SwiftUI
import DriftlineCore

/// Shown before anything else until the current disclaimer/terms are accepted.
struct TermsView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Before you start").font(.title2.bold())
            ScrollView {
                Text(Legal.summary).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 220)
            HStack {
                Link("Full Disclaimer", destination: URL(string: "https://github.com/\(AppInfo.githubOwner)/\(AppInfo.githubRepo)/blob/main/DISCLAIMER.md")!)
                Link("Terms of Use", destination: URL(string: "https://github.com/\(AppInfo.githubOwner)/\(AppInfo.githubRepo)/blob/main/TERMS.md")!)
                Link("Privacy", destination: URL(string: "https://github.com/\(AppInfo.githubOwner)/\(AppInfo.githubRepo)/blob/main/PRIVACY.md")!)
            }
            .font(.callout)
            HStack {
                Button("Quit") { NSApp.terminate(nil) }
                Spacer()
                Button("I understand and accept") { model.config.acceptedTermsVersion = Legal.termsVersion }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
    }
}
