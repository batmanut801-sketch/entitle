import SwiftUI

struct ResultsView: View {
    @EnvironmentObject var store: EntitleStore
    @Binding var pickerMode: PickerMode?

    var body: some View {
        List {
            headerSection
            if let analysis = store.analysis {
                profileSection(analysis)
                signatureSection(analysis)
                diffSection(analysis)
            }
            entitlementsSection
            commonSection
            exportSection
            if let analysis = store.analysis, !analysis.notes.isEmpty {
                notesSection(analysis)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .sheet(item: $store.editTarget) { target in
            EntitlementEditorSheet(target: target)
                .environmentObject(store)
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    EntitleMark(size: 46, corner: 12)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(displayTitle)
                            .font(.title3.bold())
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(subtitleLine)
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) {
                    StatChip(
                        value: "\(store.entitlements.count)",
                        label: store.entitlements.count == 1 ? "key" : "keys",
                        tint: Theme.accent
                    )
                    if let analysis = store.analysis, let signature = analysis.signatureEntitlements, !signature.isEmpty {
                        StatChip(value: "\(signature.count)", label: "signed", tint: Theme.green)
                    }
                    if let analysis = store.analysis, analysis.profileFound {
                        StatChip(value: "\(analysis.profileEntitlements.count)", label: "profile", tint: Theme.orange)
                    }
                    Spacer(minLength: 0)
                }
                if store.busy {
                    HStack(spacing: 8) {
                        ProgressView()
                            .tint(Theme.accent)
                        Text(store.statusText)
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .padding(.vertical, 4)
            .cardRow()
        }
    }

    private var displayTitle: String {
        if store.editingImportedFile, let name = store.sourceName {
            return (name as NSString).deletingPathExtension
        }
        return store.analysis?.appName ?? store.appName
    }

    private var versionLine: String? {
        guard let version = store.analysis?.version, !version.isEmpty else { return nil }
        if let build = store.analysis?.build, !build.isEmpty { return "v\(version) (\(build))" }
        return "v\(version)"
    }

    private var subtitleLine: String {
        var parts: [String] = []
        if let source = store.sourceName {
            parts.append(store.editingImportedFile ? "Imported file: \(source)" : "IPA: \(source)")
        }
        if let analysis = store.analysis, !store.editingImportedFile {
            if let bundleID = analysis.bundleID, !bundleID.isEmpty { parts.append(bundleID) }
            if let version = versionLine { parts.append(version) }
        }
        if parts.isEmpty { return "Imported entitlements" }
        return parts.joined(separator: " · ")
    }

    // MARK: - Provisioning profile

    @ViewBuilder
    private func profileSection(_ analysis: IPAAnalysis) -> some View {
        Section {
            if analysis.profileFound {
                VStack(alignment: .leading, spacing: 0) {
                    InfoRow(label: "Application identifier", value: analysis.profileInfo.applicationIdentifier ?? "Not set")
                    Divider().overlay(Theme.stroke)
                    InfoRow(label: "Team ID", value: analysis.profileInfo.teamID ?? "Not set")
                    Divider().overlay(Theme.stroke)
                    InfoRow(
                        label: "Expiration date",
                        value: analysis.profileInfo.expirationDate.map { EntitlementValues.prettyDate($0) } ?? "Not set"
                    )
                    Divider().overlay(Theme.stroke)
                    InfoRow(
                        label: "Device count",
                        value: analysis.profileInfo.deviceCount.map { "\($0)" } ?? "Not listed"
                    )
                    Divider().overlay(Theme.stroke)
                    InfoRow(
                        label: "get-task-allow",
                        value: analysis.profileInfo.getTaskAllow.map { $0 ? "true" : "false" } ?? "Not set"
                    )
                    if let name = analysis.profileInfo.profileName, !name.isEmpty {
                        Divider().overlay(Theme.stroke)
                        InfoRow(label: "Profile name", value: name)
                    }
                    if let teamName = analysis.profileInfo.teamName, !teamName.isEmpty {
                        Divider().overlay(Theme.stroke)
                        InfoRow(label: "Team name", value: teamName)
                    }
                }
                .cardRow()
            } else if analysis.profileReadFailed {
                NoteRow(
                    text: "embedded.mobileprovision was found, but it could not be read. The notes at the bottom say why.",
                    icon: "exclamationmark.triangle.fill",
                    tint: Theme.orange
                )
                .cardRow()
            } else {
                NoteRow(
                    text: analysis.signatureEntitlements?.isEmpty == false
                        ? "No profile in this IPA. Entitlements come from the app signature."
                        : "No profile in this IPA. The notes at the bottom say why.",
                    icon: "info.circle.fill",
                    tint: Theme.accent
                )
                .cardRow()
            }
        } header: {
            SectionHeader(
                title: "Provisioning profile",
                subtitle: analysis.profileFound
                    ? "embedded.mobileprovision · \(analysis.profileEntitlements.count) \(analysis.profileEntitlements.count == 1 ? "key" : "keys")"
                    : "Not in this IPA"
            )
        }
    }

    // MARK: - App signature

    @ViewBuilder
    private func signatureSection(_ analysis: IPAAnalysis) -> some View {
        if let signature = analysis.signatureEntitlements, !signature.isEmpty {
            Section {
                ForEach(signature.keys.sorted(), id: \.self) { key in
                    ReadOnlyEntitlementRow(key: key, value: signature[key] ?? "")
                        .cardRow()
                }
            } header: {
                SectionHeader(
                    title: "Entitlements from the app signature",
                    subtitle: "\(signature.count) \(signature.count == 1 ? "key" : "keys") · XML plist in the binary's code signature"
                )
            } footer: {
                Text("Read-only. The merged list below starts with these values and adds profile keys that are missing.")
                    .font(.caption2)
                    .foregroundStyle(Theme.faint)
            }
        }
    }

    // MARK: - Diff note

    @ViewBuilder
    private func diffSection(_ analysis: IPAAnalysis) -> some View {
        if !analysis.diffNotes.isEmpty {
            Section {
                ForEach(analysis.diffNotes, id: \.self) { note in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.footnote)
                            .foregroundStyle(Theme.orange)
                            .padding(.top, 1)
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(Theme.text.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .cardRow()
                }
            } header: {
                SectionHeader(title: "Profile vs app signature", subtitle: "Diff note")
            }
        } else if analysis.sourcesMatch {
            Section {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.green)
                        .padding(.top, 1)
                    Text("The provisioning profile and the app signature have the same entitlements.")
                        .font(.footnote)
                        .foregroundStyle(Theme.text.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .cardRow()
            } header: {
                SectionHeader(title: "Profile vs app signature", subtitle: "No differences")
            }
        }
    }

    // MARK: - Editable entitlements

    private var entitlementsSection: some View {
        Section {
            if store.entitlements.isEmpty {
                EmptyStateView(
                    title: "No entitlements to edit",
                    message: emptyMessage,
                    systemImage: "key.slash"
                )
                .cardRow()
            } else {
                ForEach(store.sortedKeys, id: \.self) { key in
                    EntitlementRow(key: key)
                        .cardRow()
                }
                .onDelete { offsets in
                    let keys = store.sortedKeys
                    for index in offsets where index < keys.count {
                        store.deleteKey(keys[index])
                    }
                }
            }
        } header: {
            SectionHeader(
                title: "Entitlements",
                subtitle: store.entitlements.isEmpty ? nil : "\(store.entitlements.count) \(store.entitlements.count == 1 ? "key" : "keys") · merged, editable"
            )
        } footer: {
            if !store.entitlements.isEmpty {
                Text("Tap a key to edit it. Swipe left on a key to delete it. Boolean keys have a switch.")
                    .font(.caption2)
                    .foregroundStyle(Theme.faint)
            }
        }
    }

    private var emptyMessage: String {
        if let analysis = store.analysis, !analysis.notes.isEmpty {
            return analysis.notes.joined(separator: "\n\n")
        }
        return "This file has no entitlement keys. Add a key or use the common entitlements below."
    }

    // MARK: - Common keys

    private var commonSection: some View {
        Section {
            ForEach(CommonEntitlement.allCases) { item in
                CommonKeyRow(item: item)
                    .cardRow()
            }
        } header: {
            SectionHeader(title: "Common entitlements", subtitle: "One tap to add. Tap Edit on a present key to change it.")
        }
    }

    // MARK: - Export

    private var exportSection: some View {
        Section {
            VStack(spacing: 12) {
                Button {
                    store.export()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "square.and.arrow.up.on.square")
                        Text("Export .entitlements")
                        Spacer(minLength: 0)
                        Text("\(store.entitlements.count)")
                            .font(.system(.footnote, design: .rounded, weight: .bold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(Color.white.opacity(0.18), in: Capsule())
                    }
                    .padding(.horizontal, 18)
                }
                .buttonStyle(PrimaryButtonStyle())
                .opacity(store.entitlements.isEmpty ? 0.55 : 1)

                if let last = store.lastExport {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(Theme.green)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Last export: \(last.fileName)")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Theme.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text("\(last.savedFolder) · \(last.keyCount) \(last.keyCount == 1 ? "key" : "keys")")
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 8)
                        ShareLink(item: last.url) {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Theme.accent.opacity(0.18), in: Capsule())
                                .foregroundStyle(Theme.accent)
                        }
                    }
                }

                if store.hasOriginalFromIPA {
                    Button {
                        store.resetToOriginal()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.uturn.backward")
                            Text("Reset to the IPA's original entitlements")
                        }
                        .padding(.horizontal, 14)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(.vertical, 4)
            .cardRow()
        } header: {
            SectionHeader(title: "Export", subtitle: "Valid Apple XML plist · saved to On My iPhone > Entitle")
        } footer: {
            Text("File name: entitlements-\(store.appName).plist. Import it in LCSign, FlareStore, Feather or your signer. If the list is empty, Entitle writes nothing and shows an error.")
                .font(.caption2)
                .foregroundStyle(Theme.faint)
        }
    }

    // MARK: - Notes

    private func notesSection(_ analysis: IPAAnalysis) -> some View {
        Section {
            ForEach(analysis.notes, id: \.self) { note in
                NoteRow(text: note, icon: "info.circle.fill", tint: Theme.orange)
                    .cardRow()
            }
        } header: {
            SectionHeader(title: "Notes from the IPA read", subtitle: "Steps and parse messages (also in entitle.log.txt)")
        }
    }
}
