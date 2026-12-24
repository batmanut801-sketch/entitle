import SwiftUI

/// Shows where the file was saved and how many keys it has, with a Share button.
struct ExportConfirmationView: View {
    @EnvironmentObject var store: EntitleStore
    @Environment(\.dismiss) private var dismiss
    let result: ExportResult

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    ZStack {
                        Circle()
                            .fill(Theme.green.opacity(0.16))
                            .frame(width: 76, height: 76)
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 36, weight: .semibold))
                            .foregroundStyle(Theme.green)
                    }
                    .padding(.top, 22)

                    VStack(spacing: 6) {
                        Text("Exported \(result.keyCount) \(result.keyCount == 1 ? "key" : "keys")")
                            .font(.title2.bold())
                            .foregroundStyle(Theme.text)
                        Text("Your .entitlements file is ready for your signer.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 0) {
                            InfoRow(label: "File", value: result.fileName)
                            Divider().overlay(Theme.stroke)
                            InfoRow(label: "Saved to", value: result.savedFolder)
                            Divider().overlay(Theme.stroke)
                            InfoRow(label: "Keys", value: "\(result.keyCount)")
                            Divider().overlay(Theme.stroke)
                            InfoRow(label: "Saved at", value: EntitlementValues.prettyDate(result.savedAt))
                        }
                    }

                    VStack(spacing: 10) {
                        ShareLink(item: result.url) {
                            HStack(spacing: 10) {
                                Image(systemName: "square.and.arrow.up")
                                Text("Share .entitlements")
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 18)
                        }
                        .buttonStyle(PrimaryButtonStyle())

                        Button {
                            dismiss()
                        } label: {
                            Text("Done")
                                .padding(.horizontal, 18)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }

                    Text("Open Files > On My iPhone > Entitle to find the file. In your signer, choose Import entitlements and pick this file.")
                        .font(.caption)
                        .foregroundStyle(Theme.faint)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 6)
                        .padding(.bottom, 12)
                }
                .padding(.horizontal, 20)
            }
        }
    }
}
