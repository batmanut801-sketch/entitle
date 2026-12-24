import SwiftUI

enum Theme {
    static let background = Color(red: 0.043, green: 0.051, blue: 0.071)
    static let card = Color(red: 0.082, green: 0.094, blue: 0.122)
    static let cardRaised = Color(red: 0.110, green: 0.125, blue: 0.161)
    static let stroke = Color.white.opacity(0.08)
    static let accent = Color(red: 0.35, green: 0.62, blue: 0.98)
    static let accentDark = Color(red: 0.24, green: 0.40, blue: 0.92)
    static let green = Color(red: 0.27, green: 0.80, blue: 0.49)
    static let orange = Color(red: 0.98, green: 0.66, blue: 0.28)
    static let red = Color(red: 0.96, green: 0.40, blue: 0.42)
    static let text = Color.white
    static let muted = Color.white.opacity(0.62)
    static let faint = Color.white.opacity(0.42)
}

struct Card<Content: View>: View {
    let padding: CGFloat
    let content: Content

    init(padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.stroke, lineWidth: 1)
            )
    }
}

struct EntitleMark: View {
    var size: CGFloat = 64
    var corner: CGFloat? = nil

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: corner ?? size * 0.24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.16, green: 0.24, blue: 0.48), Color(red: 0.20, green: 0.42, blue: 0.88)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "key.fill")
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: corner ?? size * 0.24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
        )
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                LinearGradient(colors: [Theme.accent, Theme.accentDark], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.text

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, weight: .semibold))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.stroke, lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.text)
                .textCase(nil)
            if let subtitle {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .textCase(nil)
            }
        }
        .padding(.top, 4)
    }
}

struct TypeBadge: View {
    let kind: EntitlementKind

    var body: some View {
        Text(kind.shortTitle)
            .font(.system(.caption2, weight: .semibold, design: .monospaced))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Theme.accent.opacity(0.14), in: Capsule())
    }
}

struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.muted)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.trailing)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .textSelection(.enabled)
        }
        .padding(.vertical, 8)
    }
}

struct NoteRow: View {
    let text: String
    var icon: String = "info.circle.fill"
    var tint: Color = Theme.orange

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(text)
                .font(.footnote)
                .foregroundStyle(Theme.text.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}

struct EmptyStateView: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 30))
                .foregroundStyle(Theme.faint)
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .padding(.horizontal, 6)
    }
}

struct StatChip: View {
    let value: String
    let label: String
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            Text(value)
                .font(.system(.caption, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(tint.opacity(0.12), in: Capsule())
    }
}

/// Editable row for one entitlement key. Booleans use a switch; other types open the editor.
struct EntitlementRow: View {
    @EnvironmentObject var store: EntitleStore
    let key: String

    private var value: Any { store.entitlements[key] ?? "" }
    private var kind: EntitlementKind { EntitlementValues.kind(of: value) }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(key)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if kind != .bool {
                    Text(EntitlementValues.summary(value))
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 8)
            if kind == .bool {
                Toggle("", isOn: Binding(
                    get: { EntitlementValues.bool(value) },
                    set: { newValue in
                        store.setValue(key: key, value: newValue)
                        EntitleLog.log("Edited \(key) = \(newValue ? "true" : "false")")
                    }
                ))
                .labelsHidden()
                .tint(Theme.green)
            } else {
                TypeBadge(kind: kind)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.faint)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if kind != .bool {
                store.editTarget = EditTarget(key: key, isNew: false)
            }
        }
    }
}

/// Read-only row for the app signature section.
struct ReadOnlyEntitlementRow: View {
    let key: String
    let value: Any

    private var kind: EntitlementKind { EntitlementValues.kind(of: value) }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(key)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(EntitlementValues.summary(value))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 8)
            TypeBadge(kind: kind)
        }
    }
}

/// One-tap row for a common entitlement key.
struct CommonKeyRow: View {
    @EnvironmentObject var store: EntitleStore
    let item: CommonEntitlement

    private var isPresent: Bool { store.entitlements[item.key] != nil }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.key)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("\(item.typeLabel) · \(item.detail)")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            if isPresent {
                Button {
                    store.editTarget = EditTarget(key: item.key, isNew: false)
                } label: {
                    Text("Edit")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.accent.opacity(0.18), in: Capsule())
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
                Button {
                    store.deleteKey(item.key)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.body)
                        .foregroundStyle(Theme.red.opacity(0.9))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(item.key)")
            } else {
                Button {
                    store.addCommon(item)
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.green.opacity(0.18), in: Capsule())
                        .foregroundStyle(Theme.green)
                }
                .buttonStyle(.plain)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if !isPresent { store.addCommon(item) }
        }
    }
}

extension View {
    /// Dark card row for Lists.
    func cardRow() -> some View {
        self
            .listRowBackground(Theme.card)
            .listRowSeparatorTint(Theme.stroke)
    }
}
