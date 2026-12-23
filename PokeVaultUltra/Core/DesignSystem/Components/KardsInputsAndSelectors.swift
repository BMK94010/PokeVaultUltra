import SwiftUI

/// Segmented selector with a sliding thumb.
struct KardsSegmented<Item: Hashable & Identifiable>: View {
    let items: [Item]
    @Binding var selection: Item
    let title: (Item) -> String
    @Namespace private var thumb
    @Environment(\.kards) private var k

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                let isSelected = selection == item
                Button {
                    guard !isSelected else { return }
                    Haptics.selection()
                    KardsMotion.animate(KardsMotion.snappy) { selection = item }
                } label: {
                    Text(title(item))
                        .kardsText(.callout)
                        .fontWeight(isSelected ? .semibold : .regular)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(isSelected ? k.text : k.textMuted)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(k.surfaceFloating)
                                    .overlay(Capsule().strokeBorder(k.line, lineWidth: 1))
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(k.surfaceRaised, in: Capsule())
    }
}

/// Pro / Perso / Tout universe switch shown in the top bar of root screens.
struct KardsWorkspaceSwitch: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.kards) private var k

    var body: some View {
        HStack(spacing: 2) {
            ForEach([WorkspaceScope.all, .pro, .perso]) { scope in
                let isSelected = container.activeWorkspace == scope
                Button {
                    guard !isSelected else { return }
                    Haptics.selection()
                    KardsMotion.animate(KardsMotion.quick) { container.activeWorkspace = scope }
                } label: {
                    Text(scope.shortLabel)
                        .font(.footnote.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? KardsTokens.onAccentColor(for: scope) : k.textMuted)
                        .padding(.horizontal, KardsMetrics.s3)
                        .frame(minHeight: 32)
                        .background(isSelected ? k.accent(scope) : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Univers \(scope.shortLabel)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(k.surfaceRaised, in: Capsule())
    }
}

/// Text field with an optional leading icon and a clear button.
struct KardsField: View {
    let placeholder: String
    @Binding var text: String
    var icon: String? = nil
    var isSecure: Bool = false
    @FocusState private var isFocused: Bool
    @Environment(\.kards) private var k

    var body: some View {
        HStack(spacing: KardsMetrics.s2) {
            if let icon {
                Image(systemName: icon)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(k.textMuted)
            }
            Group {
                if isSecure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .font(.body)
            .foregroundStyle(k.text)
            .focused($isFocused)

            if !text.isEmpty {
                Button {
                    text = ""
                    Haptics.selection()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(k.textFaint)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Effacer")
            }
        }
        .padding(.horizontal, KardsMetrics.s3)
        .frame(minHeight: KardsMetrics.touch)
        .background(k.surfaceRaised, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                .strokeBorder(isFocused ? KardsTokens.accent() : k.line, lineWidth: isFocused ? 1.5 : 1)
        )
        .kardsAnimation(KardsMotion.quick, value: isFocused)
    }
}

/// Search field for root screens.
struct KardsSearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        KardsField(placeholder: placeholder, text: $text, icon: "magnifyingglass")
            .submitLabel(.search)
            .autocorrectionDisabled()
            .accessibilityAddTraits(.isSearchField)
    }
}
