import SwiftUI

/// Adds a new key or edits an existing one. The value keeps its plist type.
struct EntitlementEditorSheet: View {
    @EnvironmentObject var store: EntitleStore
    @Environment(\.dismiss) private var dismiss

    let target: EditTarget

    @State private var key = ""
    @State private var kind: EntitlementKind = .string
    @State private var stringValue = ""
    @State private var boolValue = false
    @State private var arrayText = ""
    @State private var integerText = ""
    @State private var rawText = ""
    @State private var errorMessage: String?
    @State private var didLoad = false

    private var isNew: Bool { target.isNew || target.key == nil }
    private var originalKey: String? { target.key }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Key name", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                } header: {
                    Text("Key")
                } footer: {
                    if isNew {
                        Text("Example: com.apple.developer.associated-domains")
                    }
                }

                Section {
                    Picker("Type", selection: $kind) {
                        ForEach(EntitlementKind.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .onChange(of: kind) { _, newKind in
                        prepareForKind(newKind)
                    }

                    switch kind {
                    case .string:
                        valueStringEditor
                    case .bool:
                        Toggle("Value", isOn: $boolValue)
                            .tint(Theme.green)
                    case .stringArray:
                        arrayEditor
                    case .integer:
                        TextField("Number", text: $integerText)
                            .keyboardType(.numbersAndPunctuation)
                    case .raw:
                        rawEditor
                    }
                } header: {
                    Text("Value")
                } footer: {
                    Text(valueHint)
                }

                if let errorMessage {
                    Section {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Theme.orange)
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(Theme.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .listRowBackground(Theme.card)
                }

                if !isNew {
                    Section {
                        Button(role: .destructive) {
                            if let originalKey {
                                store.deleteKey(originalKey)
                                dismiss()
                            }
                        } label: {
                            Label("Delete this key", systemImage: "trash")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(isNew ? "Add entitlement" : "Edit entitlement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                }
            }
        }
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        .onAppear { loadIfNeeded() }
    }

    // MARK: - Editors

    @ViewBuilder
    private var valueStringEditor: some View {
        TextField("Value", text: $stringValue, axis: .vertical)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .lineLimit(1...6)
        if key.trimmingCharacters(in: .whitespacesAndNewlines) == "aps-environment" {
            Picker("aps-environment", selection: $stringValue) {
                Text("development").tag("development")
                Text("production").tag("production")
            }
            .pickerStyle(.segmented)
        }
    }

    @ViewBuilder
    private var arrayEditor: some View {
        TextEditor(text: $arrayText)
            .font(.system(.footnote, design: .monospaced))
            .frame(minHeight: 110)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .scrollContentBackground(.hidden)
        Text("\(arrayLines.count) \(arrayLines.count == 1 ? "item" : "items")")
            .font(.caption2)
            .foregroundStyle(Theme.muted)
    }

    @ViewBuilder
    private var rawEditor: some View {
        TextEditor(text: $rawText)
            .font(.system(.caption, design: .monospaced))
            .frame(minHeight: 220)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .scrollContentBackground(.hidden)
    }

    private var arrayLines: [String] {
        arrayText
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private var valueHint: String {
        switch kind {
        case .string:
            return "Stored as a plist string."
        case .bool:
            return "Stored as a plist boolean (true or false)."
        case .stringArray:
            return "One item per line. Stored as a plist array of strings."
        case .integer:
            return "Stored as a plist number."
        case .raw:
            return "Full XML plist with one dictionary key named \"value\". Use this for dictionaries, mixed arrays, dates or data. The value keeps its plist type."
        }
    }

    // MARK: - Load and save

    private func loadIfNeeded() {
        guard !didLoad else { return }
        didLoad = true
        if let originalKey, let value = store.entitlements[originalKey] {
            key = originalKey
            kind = EntitlementValues.kind(of: value)
            switch kind {
            case .string:
                stringValue = EntitlementValues.string(value)
            case .bool:
                boolValue = EntitlementValues.bool(value)
            case .stringArray:
                arrayText = EntitlementValues.stringArray(value).joined(separator: "\n")
            case .integer:
                integerText = String(EntitlementValues.integer(value) ?? 0)
            case .raw:
                rawText = EntitlementValues.rawXML(value)
            }
        } else {
            key = ""
            kind = .string
            boolValue = true
            rawText = EntitlementValues.templateRawXML(for: .raw)
        }
    }

    private func prepareForKind(_ newKind: EntitlementKind) {
        errorMessage = nil
        if newKind == .raw {
            let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                rawText = EntitlementValues.templateRawXML(for: .raw)
            }
        }
    }

    private func save() {
        let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            errorMessage = "Enter a key name."
            return
        }
        if originalKey != trimmedKey, store.entitlements[trimmedKey] != nil {
            errorMessage = "The key \"\(trimmedKey)\" already exists. Edit that key instead."
            return
        }

        var value: Any = ""
        switch kind {
        case .string:
            value = stringValue
        case .bool:
            value = boolValue
        case .stringArray:
            value = arrayLines
        case .integer:
            let text = integerText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let number = Int(text) else {
                errorMessage = "Enter a whole number for this value."
                return
            }
            value = number
        case .raw:
            switch EntitlementValues.parseRawXML(rawText) {
            case .success(let parsed):
                value = parsed
            case .failure(let error):
                errorMessage = error.localizedDescription
                return
            }
        }

        if let originalKey, originalKey != trimmedKey {
            store.entitlements.removeValue(forKey: originalKey)
            EntitleLog.log("Renamed key \(originalKey) to \(trimmedKey)")
        }
        store.setValue(key: trimmedKey, value: value)
        EntitleLog.log("\(isNew ? "Added" : "Edited") \(trimmedKey) (\(EntitlementValues.typeName(value))) = \(EntitlementValues.summary(value))")
        dismiss()
    }
}
