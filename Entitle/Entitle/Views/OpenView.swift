import SwiftUI

struct OpenView: View {
    @EnvironmentObject var store: EntitleStore
    @Binding var pickerMode: PickerMode?

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 14) {
                    EntitleMark(size: 84)
                    VStack(spacing: 6) {
                        Text("Entitle")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundStyle(Theme.text)
                        Text("Read the entitlements in an IPA. Edit them. Export a .entitlements file for your signer.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 28)

                VStack(spacing: 12) {
                    Button {
                        pickerMode = .ipa
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "doc.badge.plus")
                            Text("Open IPA")
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.bold))
                                .opacity(0.8)
                        }
                        .padding(.horizontal, 20)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(store.busy)
                    .accessibilityIdentifier("openIPAButton")

                    Button {
                        pickerMode = .entitlements
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "square.and.arrow.down")
                            Text("Import .entitlements or .plist")
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 18)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(store.busy)
                }

                if store.busy {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(Theme.accent)
                        Text(store.statusText)
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(.vertical, 4)
                }

                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("How it works")
                            .font(.headline)
                            .foregroundStyle(Theme.text)
                        StepRow(
                            number: "1",
                            title: "Open an IPA",
                            detail: "Entitle reads embedded.mobileprovision and the app binary's code signature."
                        )
                        StepRow(
                            number: "2",
                            title: "Check and edit",
                            detail: "Add, change or remove keys. Values keep their plist type: string, boolean, array of strings or raw plist."
                        )
                        StepRow(
                            number: "3",
                            title: "Export .entitlements",
                            detail: "Saved to On My iPhone > Entitle as entitlements-<appname>.plist. Share it or import it in LCSign, FlareStore, Feather or your signer."
                        )
                    }
                }

                Card {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lock.shield")
                            .foregroundStyle(Theme.green)
                        Text("Everything runs on this iPhone. Entitle makes no network calls. A log is kept in Files > On My iPhone > Entitle > entitle.log.txt.")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Link(destination: URL(string: "https://venmo.com/u/Frank-Contreras-80")!) {
                    Card {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "heart.fill")
                                .foregroundStyle(Theme.red)
                            (
                                Text("I'm here helping the community and would appreciate your help. Venmo me at ")
                                    .foregroundStyle(Theme.muted)
                                + Text("https://venmo.com/u/Frank-Contreras-80")
                                    .foregroundStyle(Theme.accent)
                                    .underline()
                            )
                            .font(.footnote)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Support Entitle. I'm here helping the community and would appreciate your help. Venmo me at https://venmo.com/u/Frank-Contreras-80")
                .accessibilityIdentifier("venmoSupportLink")

                Text("Version 1.0.0 (3)")
                    .font(.caption2)
                    .foregroundStyle(Theme.faint)
                    .padding(.bottom, 12)
            }
            .padding(.horizontal, 20)
        }
    }
}

struct StepRow: View {
    let number: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.system(.footnote, design: .rounded, weight: .bold))
                .foregroundStyle(Theme.accent)
                .frame(width: 26, height: 26)
                .background(Theme.accent.opacity(0.16), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
