import AppKit
import SwiftUI

// MARK: - Inspector Note Pane

struct InspectorNotePane: View {
    @ObservedObject var model: AppModel
    let selectedEntry: ClipboardEntry?
    @Binding var noteFocused: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.themeAccent) private var themeAccent

    var body: some View {
        let lang = model.preferences.language
        let noteShape = RoundedRectangle(cornerRadius: DesignTokens.Radius.panel, style: .continuous)
        let isFocused = noteFocused && selectedEntry != nil

        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xSmall) {
            Label(
                Localization.string(.previewNoteLabel, language: lang),
                systemImage: "note.text"
            )
            .font(DesignTokens.Typography.caption)
            .foregroundStyle(.secondary)

            ZStack(alignment: .topLeading) {
                PlainTextEditor(
                    text: noteBinding,
                    font: PlainTextEditor.noteFont,
                    isFocused: $noteFocused,
                    onEditingChanged: { model.setNoteEditing($0) }
                )

                if (selectedEntry?.note ?? "").isEmpty {
                    Text(Localization.string(.previewNotePlaceholder, language: lang))
                        .font(Font(PlainTextEditor.noteFont))
                        .foregroundStyle(.tertiary)
                        .padding(.leading, DesignTokens.Spacing.compact)
                        .padding(.top, PlainTextEditor.firstLineHeadroom)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxHeight: .infinity)
            .padding(DesignTokens.Spacing.small)
            .background(.ultraThinMaterial)
            .background(noteBackgroundColor)
            .clipShape(noteShape)
            .overlay(
                noteShape
                    .strokeBorder(
                        isFocused ? themeAccent.color : noteGlassBorderColor,
                        lineWidth: DesignTokens.ControlMetrics.borderWidth
                    )
            )
            .overlay(
                noteShape
                    .stroke(
                        isFocused ? themeAccent.color.opacity(0.40) : Color.clear,
                        lineWidth: 2
                    )
                    .padding(-1)
            )
            .disabled(selectedEntry == nil)
            .opacity(selectedEntry == nil ? 0.5 : 1.0)
        }
        .padding(.top, DesignTokens.Spacing.small)
        .padding(.horizontal, DesignTokens.Spacing.card)
        .padding(.bottom, DesignTokens.Spacing.card)
    }

    private var noteBackgroundColor: Color {
        let isDark = colorScheme == .dark
        let appearance = NSAppearance(named: isDark ? .darkAqua : .aqua) ?? NSAppearance()
        let windowBg = DesignTokens.Colors.resolvedWindowBackgroundNSColor(appearance: appearance)
        if isDark {
            let label = DesignTokens.Colors.resolvedLabelNSColor(appearance: appearance)
            return Color(nsColor: DesignTokens.Colors.colorMix(
                label,
                fraction: 0.055,
                over: windowBg,
                backgroundOpacity: 0.42
            ))
        } else {
            return Color(nsColor: windowBg.withAlphaComponent(0.56))
        }
    }

    private var noteGlassBorderColor: Color {
        let isDark = colorScheme == .dark
        let separator = NSColor.separatorColor.usingColorSpace(.sRGB) ?? NSColor.separatorColor
        return Color(nsColor: DesignTokens.Colors.colorMix(
            .white,
            fraction: isDark ? 0.16 : 0.42,
            over: separator
        ))
    }

    private var noteBinding: Binding<String> {
        Binding(
            get: { selectedEntry?.note ?? "" },
            set: { model.setNoteDraft($0) }
        )
    }
}
