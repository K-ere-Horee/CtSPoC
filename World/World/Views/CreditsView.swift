//
//  CreditsView.swift
//  World
//
//  Credits screen reached from the Main Menu's "Credits" button.
//

import SwiftUI

private struct CreditsEntry {
    let role: String
    let names: [String]
}

struct CreditsView: View {
    let onBack: () -> Void

    private static let entries: [CreditsEntry] = [
        CreditsEntry(role: "Art and Game Design", names: ["Bintang Lay"]),
        CreditsEntry(role: "3D and Game Program", names: ["Radit Silver", "Calzy"]),
        CreditsEntry(role: "Music and Sound Design", names: ["Gerald"]),
    ]

    var body: some View {
        ZStack {
            Color(hex: "281E0D").ignoresSafeArea()

            VStack(spacing: 20) {
                Text("Credits")
                    .font(.fredokaBold(28))
                    .foregroundStyle(Theme.buttonLabel)

                ScrollView {
                    VStack(spacing: 40) {
                        team
                        assets
                    }
                    .frame(maxWidth: 960)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity)
                }

                Button(action: onBack) {
                    ShadowedLabel(
                        text: "Back",
                        font: .fredokaBold(20),
                        color: Theme.buttonLabel,
                        shadowColor: Theme.buttonLabelShadow
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Theme.buttonFill, in: RoundedRectangle(cornerRadius: 18))
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .padding(.top, 60)
        }
    }

    private var team: some View {
        VStack(spacing: 20) {
            ForEach(Self.entries, id: \.role) { entry in
                VStack(spacing: 6) {
                    Text(entry.role)
                        .font(.fredokaBold(16))
                        .foregroundStyle(Theme.buttonLabel)
                    ForEach(entry.names, id: \.self) { name in
                        Text(name)
                            .font(.fredoka(16))
                            .foregroundStyle(Theme.buttonLabel.opacity(0.8))
                    }
                }
            }
        }
        .multilineTextAlignment(.center)
    }

    private var assets: some View {
        VStack(spacing: 28) {
            Text("Third-Party Assets")
                .font(.fredokaBold(22))
                .foregroundStyle(Theme.buttonLabel)

            ForEach(AssetCredits.groups) { group in
                VStack(alignment: .leading, spacing: 12) {
                    Text(group.name)
                        .font(.fredokaBold(16))
                        .foregroundStyle(Theme.buttonLabel)
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 260), spacing: 24, alignment: .topLeading)],
                        alignment: .leading,
                        spacing: 16
                    ) {
                        ForEach(group.credits) { AssetCreditRow(credit: $0) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 16) {
                Text(AssetCredits.modificationNotice)
                Text(AssetCredits.threeJSLicense)
            }
            .font(.fredoka(12))
            .foregroundStyle(Theme.buttonLabel.opacity(0.7))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct AssetCreditRow: View {
    let credit: AssetCredit

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(credit.title)
                .font(.fredokaBold(15))
                .foregroundStyle(Theme.buttonLabel)
            Text("by \(credit.author)")
                .font(.fredoka(14))
                .foregroundStyle(Theme.buttonLabel.opacity(0.8))
            HStack(spacing: 12) {
                link(credit.source, to: credit.url)
                link(credit.license.name, to: credit.license.url)
            }
            .font(.fredoka(13))
            .foregroundStyle(Theme.buttonLabel.opacity(0.8))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func link(_ label: String, to url: URL?) -> some View {
        if let url {
            Link(destination: url) { Text(label).underline() }
        } else {
            Text(label)
        }
    }
}

#Preview {
    CreditsView(onBack: {})
}
