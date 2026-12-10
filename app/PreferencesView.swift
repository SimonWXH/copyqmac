// Preferences window (F-11): general, tabs, ignored apps, and shortcuts.

import AppKit
import SwiftUI

/// A settings row's supporting line: callout size in the secondary label
/// colour, matching the prototype's `.form-row-detail`.
private struct SettingsDetailText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(DesignTokens.Typography.callout)
            .foregroundStyle(.secondary)
    }
}

/// The settings window's content canvas: the prototype's translucent gradient
/// (`settings.html` `.prefs-body`) over the window glass, under the grouped
/// form's plates.
private struct SettingsCanvas: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.themeAccent) private var themeAccent

    var body: some View {
        LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    private var stops: [Gradient.Stop] {
        let isDark = colorScheme == .dark
        let appearance = NSAppearance(named: isDark ? .darkAqua : .aqua) ?? NSAppearance.currentDrawing()
        let windowBackground = DesignTokens.Colors.resolvedWindowBackgroundNSColor(appearance: appearance)
        let paletteStops = ThemePalettes.palette(for: themeAccent.paletteID)?.listGradientStops(isDark: isDark)
        let start = paletteStops?.start.nsColor ?? NSColor(themeAccent.color)
        let mid = paletteStops?.mid.nsColor ?? NSColor(themeAccent.color)
        let end = paletteStops?.end.nsColor ?? NSColor(themeAccent.color)
        func tint(_ color: NSColor, _ fraction: CGFloat, _ opacity: CGFloat) -> Color {
            Color(nsColor: DesignTokens.Colors.colorMix(
                color,
                fraction: fraction,
                over: windowBackground,
                backgroundOpacity: opacity
            ))
        }
        if isDark {
            return [
                Gradient.Stop(color: tint(start, 0.34, 0.48), location: 0),
                Gradient.Stop(color: tint(mid, 0.16, 0.44), location: 0.55),
                Gradient.Stop(color: tint(end, 0.10, 0.44), location: 1),
            ]
        }
        return [
            Gradient.Stop(color: tint(start, 0.04, 0.52), location: 0),
            Gradient.Stop(color: tint(end, 0.035, 0.48), location: 1),
        ]
    }
}

enum PreferencesPane: String, CaseIterable, Hashable {
    case general
    case tabs
    case ignoredApps
    case shortcut

    var toolbarItemIdentifier: NSToolbarItem.Identifier {
        NSToolbarItem.Identifier("CopyQmacPreferences.\(rawValue)")
    }

    var symbolName: String {
        switch self {
        case .general: return "gearshape"
        case .tabs: return "square.on.square"
        case .ignoredApps: return "hand.raised"
        case .shortcut: return "keyboard"
        }
    }

    func title(language: AppLanguage) -> String {
        switch self {
        case .general: return Localization.string(.settingsTabGeneral, language: language)
        case .tabs: return Localization.string(.settingsTabTabs, language: language)
        case .ignoredApps: return Localization.string(.settingsTabIgnoredApps, language: language)
        case .shortcut: return Localization.string(.settingsTabShortcut, language: language)
        }
    }

    init?(toolbarItemIdentifier: NSToolbarItem.Identifier) {
        guard let match = Self.allCases.first(where: { $0.toolbarItemIdentifier == toolbarItemIdentifier }) else {
            return nil
        }
        self = match
    }
}

@MainActor
final class PreferencesNavigationState: ObservableObject {
    private static let selectedPaneKey = "CopyQmacPreferencesSelectedPane"
    private let userDefaults: UserDefaults?

    @Published var selectedPane: PreferencesPane {
        didSet {
            userDefaults?.set(selectedPane.rawValue, forKey: Self.selectedPaneKey)
        }
    }

    init(userDefaults: UserDefaults? = nil) {
        self.userDefaults = userDefaults
        let raw = userDefaults?.string(forKey: Self.selectedPaneKey)
        let migrated = raw == "history" ? PreferencesPane.general.rawValue : raw
        self.selectedPane = migrated.flatMap(PreferencesPane.init(rawValue:)) ?? .general
    }
}

struct PreferencesView: View {
    @ObservedObject var model: AppModel
    let fontFamilies: FontFamilyCatalog
    @ObservedObject var navigation: PreferencesNavigationState
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @State private var renamingTab: ClipboardTab?
    @State private var renameText = ""
    @State private var reduceTransparency = DesignTokens.Colors.shouldReduceTransparency

    init(
        model: AppModel,
        fontFamilies: FontFamilyCatalog,
        navigation: PreferencesNavigationState? = nil
    ) {
        self.model = model
        self.fontFamilies = fontFamilies
        self.navigation = navigation ?? PreferencesNavigationState()
    }

    var body: some View {
        let lang = model.preferences.language
        Group {
            switch navigation.selectedPane {
            case .general:
                GeneralPreferences(model: model, fontFamilies: fontFamilies)
            case .tabs:
                TabsPreferences(model: model, renamingTab: $renamingTab, renameText: $renameText)
            case .ignoredApps:
                IgnoredAppsPreferences(model: model)
            case .shortcut:
                ShortcutPreferences(model: model)
            }
        }
        .id(lang)
        .frame(minWidth: 560, minHeight: 420)
        .background(SettingsCanvas())
        .background(
            GlassWindowBackground(
                lightAlpha: 0.74,
                darkAlpha: 0.68,
                reduceTransparency: reduceTransparency
            )
        )
        .onReceive(NotificationCenter.default.publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)) { _ in
            reduceTransparency = DesignTokens.Colors.shouldReduceTransparency
        }
        .themeAccent(
            paletteID: model.preferences.themePalette,
            colorScheme: colorScheme,
            increaseContrast: colorSchemeContrast == .increased
        )
        .alert(Localization.string(.alertRenameTabTitle, language: lang), isPresented: renameBinding) {
            TextField(Localization.string(.alertRenameTabPlaceholder, language: lang), text: $renameText)
            Button(Localization.string(.alertRenameTabConfirm, language: lang)) {
                if let tab = renamingTab { model.renameTab(tab, to: renameText) }
                renamingTab = nil
            }
            Button(Localization.string(.alertRenameTabCancel, language: lang), role: .cancel) { renamingTab = nil }
        } message: {
            Text(Localization.string(.alertRenameTabMessage, language: lang))
        }
    }

    private var renameBinding: Binding<Bool> {
        Binding(
            get: { renamingTab != nil },
            set: { if !$0 { renamingTab = nil } }
        )
    }
}

/// One entry of the Accent palette menu: "Follow system" first, then the
/// twenty palette records in catalog order.
struct AccentPalettePickerOption: Equatable {
    let id: ThemePaletteID
    let title: String
}

/// The Accent palette menu's entries for `language`. Kept out of the view so a
/// headless test can read the same list the popup presents.
func accentPalettePickerOptions(language: AppLanguage) -> [AccentPalettePickerOption] {
    var options = [
        AccentPalettePickerOption(
            id: .system,
            title: Localization.string(.settingsAccentPaletteFollowSystem, language: language)
        ),
    ]
    options.append(contentsOf: ThemePalettes.all.map {
        AccentPalettePickerOption(id: $0.id, title: $0.name(language: language))
    })
    return options
}

// MARK: - General

private struct GeneralPreferences: View {
    @ObservedObject var model: AppModel
    @ObservedObject var fontFamilies: FontFamilyCatalog
    @State private var maxItemsText = ""
    @FocusState private var maxItemsFocused: Bool
    @State private var maxLinesText = ""
    @FocusState private var maxLinesFocused: Bool

    var body: some View {
        let lang = model.preferences.language
        Form {
            Section(Localization.string(.settingsSectionAppearance, language: lang)) {
                LabeledContent {
                    Picker(
                        Localization.string(.settingsThemeLabel, language: lang),
                        selection: themeBinding
                    ) {
                        Text(Localization.string(.settingsThemeSystem, language: lang)).tag(AppTheme.system)
                        Text(Localization.string(.settingsThemeLight, language: lang)).tag(AppTheme.light)
                        Text(Localization.string(.settingsThemeDark, language: lang)).tag(AppTheme.dark)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                } label: {
                    Text(Localization.string(.settingsThemeLabel, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsThemeDetail, language: lang))
                }

                LabeledContent {
                    HStack(spacing: DesignTokens.Spacing.medium) {
                        Picker(
                            Localization.string(.settingsAccentPaletteLabel, language: lang),
                            selection: themePaletteBinding
                        ) {
                            ForEach(accentPalettePickerOptions(language: lang), id: \.id) { option in
                                Text(option.title).tag(option.id)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        PaletteSwatchView(palette: ThemePalettes.palette(for: model.preferences.themePalette))
                    }
                } label: {
                    Text(Localization.string(.settingsAccentPaletteLabel, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsAccentPaletteDetail, language: lang))
                }
            }

            Section(Localization.string(.settingsSectionLanguage, language: lang)) {
                LabeledContent {
                    Picker(
                        Localization.string(.settingsLanguageLabel, language: lang),
                        selection: languageBinding
                    ) {
                        Text(AppLanguage.english.displayName).tag(AppLanguage.english)
                        Text(AppLanguage.simplifiedChinese.displayName).tag(AppLanguage.simplifiedChinese)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                } label: {
                    Text(Localization.string(.settingsLanguageLabel, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsLanguageDetail, language: lang))
                }
            }

            Section(Localization.string(.settingsSectionFonts, language: lang)) {
                FontPreferenceRow(
                    label: Localization.string(.settingsItemListFontLabel, language: lang),
                    detail: Localization.string(.settingsItemListFontDetail, language: lang),
                    language: lang,
                    families: fontFamilies.itemList,
                    preference: Binding(
                        get: { model.preferences.itemListFont },
                        set: { value in model.updatePreferences { $0.itemListFont = value } }
                    )
                )
                FontPreferenceRow(
                    label: Localization.string(.settingsEditorFontLabel, language: lang),
                    detail: Localization.string(.settingsEditorFontDetail, language: lang),
                    language: lang,
                    families: fontFamilies.editor,
                    preference: Binding(
                        get: { model.preferences.editorFont },
                        set: { value in model.updatePreferences { $0.editorFont = value } }
                    )
                )
            }

            Section(Localization.string(.settingsSectionHistoryAndSearch, language: lang)) {
                LabeledContent {
                    HStack(spacing: DesignTokens.Spacing.medium) {
                        TextField("", text: $maxItemsText)
                            .frame(width: 78)
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .focused($maxItemsFocused)
                            .accessibilityLabel(Text(Localization.string(.settingsMaxItemsLabel, language: lang)))
                            .onSubmit { commitMaxItems(); maxItemsFocused = false }
                        Stepper(
                            Localization.string(.settingsMaxItemsLabel, language: lang),
                            value: maxItemsBinding,
                            in: 1...100_000,
                            step: 50
                        )
                        .labelsHidden()
                        .accessibilityLabel(Text(Localization.string(.settingsMaxItemsLabel, language: lang)))
                    }
                } label: {
                    Text(Localization.string(.settingsMaxItemsLabel, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsMaxItemsDetail, language: lang))
                }

                LabeledContent {
                    HStack(spacing: DesignTokens.Spacing.medium) {
                        TextField("", text: $maxLinesText)
                            .frame(width: 78)
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .focused($maxLinesFocused)
                            .accessibilityLabel(Text(Localization.string(.settingsMaxLinesLabel, language: lang)))
                            .onSubmit { commitMaxLines(); maxLinesFocused = false }
                            .help(Localization.string(.settingsMaxLinesHelp, language: lang))
                        Stepper(
                            Localization.string(.settingsMaxLinesLabel, language: lang),
                            value: maxLinesBinding,
                            in: Preferences.itemListMaxLinesRange,
                            step: 1
                        )
                        .labelsHidden()
                        .accessibilityLabel(Text(Localization.string(.settingsMaxLinesLabel, language: lang)))
                        .help(Localization.string(.settingsMaxLinesHelp, language: lang))
                    }
                } label: {
                    Text(Localization.string(.settingsMaxLinesLabel, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsMaxLinesDetail, language: lang))
                }

                Toggle(
                    isOn: Binding(
                        get: { model.preferences.searchAllTabs },
                        set: { model.setSearchAllTabs($0) }
                    )
                ) {
                    Text(Localization.string(.settingsSearchAllTabsToggle, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsSearchAllTabsDetail, language: lang))
                }
            }

            Section(Localization.string(.settingsActivationSection, language: lang)) {
                Toggle(isOn: activationBinding(\.singleClickActivates)) {
                    Text(Localization.string(.settingsActivationSingleClick, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsActivationSingleClickDetail, language: lang))
                }

                Toggle(isOn: activationBinding(\.paste)) {
                    Text(Localization.string(.settingsActivationPaste, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsActivationPasteDetail, language: lang))
                }

                Toggle(isOn: activationBinding(\.focusPreviousApp)) {
                    Text(Localization.string(.settingsActivationFocus, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsActivationFocusDetail, language: lang))
                }

                Toggle(isOn: activationBinding(\.closeWindow)) {
                    Text(Localization.string(.settingsActivationCloseWindow, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsActivationCloseWindowDetail, language: lang))
                }

                Toggle(isOn: activationBinding(\.moveToTop)) {
                    Text(Localization.string(.settingsActivationMoveToTop, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsActivationMoveToTopDetail, language: lang))
                }
            }

            Section(Localization.string(.settingsSectionStartupAndStorage, language: lang)) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.small) {
                    Toggle(isOn: launchAtLoginBinding) {
                        Text(Localization.string(.settingsLaunchAtLoginToggle, language: lang))
                        SettingsDetailText(text: launchAtLoginDetail)
                    }
                    .disabled(model.launchAtLogin.isUnavailable)

                    if let problem = model.launchAtLoginProblem {
                        Text(Localization.runtimeMessage(problem, language: lang))
                            .font(DesignTokens.Typography.callout)
                            .foregroundStyle(DesignTokens.Colors.destructive)
                    }
                    if model.launchAtLogin == .requiresApproval {
                        Button(Localization.string(.settingsOpenLoginItemsButton, language: lang)) {
                            model.openLoginItemsSettings()
                        }
                    }
                }

                LabeledContent(Localization.string(.settingsStoredItemsLabel, language: lang)) {
                    Text("\(model.totalEntryCount)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .onAppear {
            syncMaxItemsText()
            syncMaxLinesText()
            // The user may have changed Login Items in System Settings since
            // the app last looked, so the toggle always starts from the truth.
            model.refreshLaunchAtLoginState()
        }
        .onChange(of: model.preferences.defaultMaxItems) { _, _ in
            if !maxItemsFocused { syncMaxItemsText() }
        }
        .onChange(of: maxItemsFocused) { wasFocused, isFocused in
            if wasFocused && !isFocused { commitMaxItems() }
        }
        .onChange(of: model.preferences.itemListMaxLines) { _, _ in
            if !maxLinesFocused { syncMaxLinesText() }
        }
        .onChange(of: maxLinesFocused) { wasFocused, isFocused in
            if wasFocused && !isFocused { commitMaxLines() }
        }
        .onDisappear {
            commitMaxItems()
            commitMaxLines()
        }
    }

    private var themeBinding: Binding<AppTheme> {
        Binding(
            get: { model.preferences.theme },
            set: { value in model.updatePreferences { $0.theme = value } }
        )
    }

    private var themePaletteBinding: Binding<ThemePaletteID> {
        Binding(
            get: { model.preferences.themePalette },
            set: { value in
                model.updatePreferences { $0.themePalette = value }
            }
        )
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding(
            get: { model.preferences.language },
            set: { value in model.updatePreferences { $0.language = value } }
        )
    }

    private var maxItemsBinding: Binding<Int> {
        Binding(
            get: { model.preferences.defaultMaxItems },
            set: { value in model.updatePreferences { $0.defaultMaxItems = value } }
        )
    }

    private var maxLinesBinding: Binding<Int> {
        Binding(
            get: { model.preferences.itemListMaxLines },
            set: { value in model.updatePreferences { $0.itemListMaxLines = value } }
        )
    }

    /// One General ▸ Activation switch. The whole group is stored together, so
    /// a change rewrites one preferences blob.
    private func activationBinding(
        _ keyPath: WritableKeyPath<ActivationOptions, Bool>
    ) -> Binding<Bool> {
        Binding(
            get: { model.preferences.activation[keyPath: keyPath] },
            set: { value in model.setActivation { $0[keyPath: keyPath] = value } }
        )
    }

    /// The toggle mirrors the real registration state, never a stored flag.
    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { model.launchAtLogin.isEnabled },
            set: { model.setLaunchAtLogin($0) }
        )
    }

    private var launchAtLoginDetail: String {
        let lang = model.preferences.language
        switch model.launchAtLogin {
        case .enabled:
            return Localization.string(.settingsLaunchAtLoginEnabledDetail, language: lang)
        case .disabled:
            return Localization.string(.settingsLaunchAtLoginDisabledDetail, language: lang)
        case .requiresApproval:
            return Localization.string(.settingsLaunchAtLoginApprovalDetail, language: lang)
        case .unavailable(let reason):
            return Localization.runtimeMessage(reason, language: lang)
        }
    }

    private func syncMaxItemsText() {
        maxItemsText = String(model.preferences.defaultMaxItems)
    }

    private func commitMaxItems() {
        guard let value = Int(maxItemsText.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            syncMaxItemsText()
            return
        }
        guard value != model.preferences.defaultMaxItems else { return }
        model.updatePreferences { $0.defaultMaxItems = value }
        syncMaxItemsText()
    }

    private func syncMaxLinesText() {
        maxLinesText = String(model.preferences.itemListMaxLines)
    }

    private func commitMaxLines() {
        guard let value = Int(maxLinesText.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            syncMaxLinesText()
            return
        }
        guard value != model.preferences.itemListMaxLines else { return }
        model.updatePreferences { $0.itemListMaxLines = value }
        syncMaxLinesText()
    }
}

// MARK: - Fonts

/// The installed font families the font pickers offer.
///
/// Reading and filtering the installed families costs more than a settings
/// layout pass, so the preferences window loads this when it is shown instead of
/// on every body evaluation: a font installed while the app runs appears the
/// next time Preferences opens.
@MainActor
final class FontFamilyCatalog: ObservableObject {
    /// Every installed family, which the item list may use: its font never
    /// reaches a payload.
    @Published private(set) var itemList: [String] = []
    /// The installed families whose default face both rich-text writers record
    /// unchanged.
    ///
    /// An editor font is written into the item's own document, so a family or
    /// face the writer would rename would refuse every save of an item the
    /// editor opened.
    @Published private(set) var editor: [String] = []

    func load() {
        let installed = NSFontManager.shared.availableFontFamilies.sorted()
        itemList = installed
        editor = installed.filter { family in
            guard let font = NSFont(
                name: family,
                size: CGFloat(StyledTextDocument.defaultPointSize)
            ) else { return false }
            return RichTextEditing.isRepresentable(font: font, format: .html)
                && RichTextEditing.isRepresentable(font: font, format: .rtf)
        }
    }
}

/// One font setting: the family picker and the point size.
///
/// `families` is what the picker offers besides the system entry, and the
/// stored family stays in the list even when it is no longer offered, so it
/// still shows as the selected value instead of silently reading as "System".
///
/// Not private so the tests can host the real row and drive its picker and
/// stepper, the way `TabSettingsRow` is hosted for its field.
struct FontPreferenceRow: View {
    let label: String
    let detail: String
    let language: AppLanguage
    /// The families this surface may draw with.
    let families: [String]
    @Binding var preference: FontPreference

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.small) {
            HStack(spacing: DesignTokens.Spacing.large) {
                Text(label)
                Spacer(minLength: DesignTokens.Spacing.large)
                Picker(
                    Localization.string(.settingsFontFamilyLabel, language: language),
                    selection: familyBinding
                ) {
                    Text(Localization.string(.settingsFontSystemOption, language: language))
                        .tag(String?.none)
                    ForEach(familyChoices, id: \.self) { family in
                        Text(family).tag(String?.some(family))
                    }
                }
                .labelsHidden()
                .frame(width: 200)

                HStack(spacing: DesignTokens.Spacing.medium) {
                    Text("\(Int(preference.nsFont.pointSize.rounded())) pt")
                        .monospacedDigit()
                    Stepper(
                        Localization.string(.settingsFontSizeLabel, language: language),
                        value: sizeBinding,
                        in: 6...200,
                        step: 1
                    )
                    .labelsHidden()
                    .accessibilityLabel(Text("\(label) \(Localization.string(.settingsFontSizeLabel, language: language))"))
                    .help(Localization.string(.settingsFontSizeLabel, language: language))
                }
                .frame(width: 78, alignment: .trailing)
            }
            SettingsDetailText(text: detail)
        }
    }

    private var familyChoices: [String] {
        var choices = families
        if let family = preference.family,
           !family.isEmpty,
           !choices.contains(family) {
            choices.insert(family, at: 0)
        }
        return choices
    }

    private var familyBinding: Binding<String?> {
        Binding(
            get: { preference.family },
            set: { family in
                var updated = preference
                updated.family = family
                // Plain "System" also drops a chosen size, so it means exactly
                // what it says: the font the surface drew with before this
                // setting existed.
                if family == nil { updated.pointSize = nil }
                preference = updated
            }
        )
    }

    private var sizeBinding: Binding<Int> {
        Binding(
            get: { Int(preference.nsFont.pointSize.rounded()) },
            set: { value in
                var updated = preference
                updated.pointSize = Double(value)
                preference = updated
            }
        )
    }
}

// MARK: - Ignored apps

private struct IgnoredAppsPreferences: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let lang = model.preferences.language
        Form {
            Section {
                SettingsDetailText(text: Localization.string(.settingsIgnoredAppsExplanation, language: lang))
            }

            Section(Localization.string(.settingsSectionPrivacy, language: lang)) {
                Toggle(
                    isOn: Binding(
                        get: { model.preferences.apiKeyGuardEnabled },
                        set: { model.setAPIKeyGuardEnabled($0) }
                    )
                ) {
                    Text(Localization.string(.settingsAPIKeyGuardToggle, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsAPIKeyGuardDetail, language: lang))
                }
            }

            Section(Localization.string(.settingsIgnoredAppsHeader, language: lang)) {
                if model.preferences.captureExclusions.isEmpty {
                    Text(Localization.string(.settingsNoAppsIgnored, language: lang))
                        .foregroundStyle(.secondary)
                }
                ForEach(model.preferences.captureExclusions) { rule in
                    HStack(spacing: DesignTokens.Spacing.card) {
                        Toggle(
                            Localization.format(.settingsIgnoreAppToggle, language: lang, rule.name),
                            isOn: Binding(
                                get: { rule.isEnabled },
                                set: { model.setCaptureExclusionEnabled(rule, $0) }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .help(
                            rule.isEnabled
                                ? Localization.format(.settingsStopIgnoringAppHelp, language: lang, rule.name)
                                : Localization.format(.settingsIgnoreAppHelp, language: lang, rule.name)
                        )

                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxSmall) {
                            Text(rule.name)
                            Text(rule.bundleIdentifier)
                                .font(DesignTokens.Typography.caption)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }

                        Spacer()

                        Button(role: .destructive) {
                            model.removeCaptureExclusion(rule)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.hover)
                        .help(Localization.format(.settingsRemoveAppHelp, language: lang, rule.name))
                    }
                }
            }

            Section {
                HStack {
                    Button {
                        model.addObservedAppToCaptureExclusions()
                    } label: {
                        Label(
                            Localization.string(.settingsAddLastAppButton, language: lang),
                            systemImage: "plus"
                        )
                    }
                    .disabled(addLastAppDisabled)
                    Spacer()
                }

                if let app = model.observedSourceApplication {
                    SettingsDetailText(
                        text: Localization.format(
                            .settingsLastAppObserved,
                            language: lang,
                            app.name,
                            app.bundleIdentifier
                        )
                    )
                    .textSelection(.enabled)
                } else {
                    SettingsDetailText(text: Localization.string(.settingsLastAppNone, language: lang))
                }
            } header: {
                Text(Localization.string(.settingsAddAppHeader, language: lang))
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var addLastAppDisabled: Bool {
        guard let app = model.observedSourceApplication else { return true }
        return model.preferences.captureExclusions.contains {
            $0.id == app.bundleIdentifier.lowercased()
        }
    }
}

// MARK: - Tabs

private struct TabsPreferences: View {
    @ObservedObject var model: AppModel
    @Binding var renamingTab: ClipboardTab?
    @Binding var renameText: String

    var body: some View {
        let lang = model.preferences.language
        Form {
            Section(Localization.string(.settingsCaptureTabHeader, language: lang)) {
                Picker(
                    Localization.string(.settingsCaptureTabPickerLabel, language: lang),
                    selection: captureTabBinding
                ) {
                    ForEach(model.tabs) { tab in
                        Text(tab.name).tag(tab.id)
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
            }

            Section(Localization.string(.settingsSectionFolderSync, language: lang)) {
                SettingsDetailText(text: Localization.string(.settingsSyncFolderBehaviorDetail, language: lang))

                Toggle(
                    isOn: Binding(
                        get: { model.preferences.syncPaused },
                        set: { model.setSyncPaused($0) }
                    )
                ) {
                    Text(Localization.string(.settingsPauseSyncToggle, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsPauseSyncDetail, language: lang))
                }
            }

            Section(Localization.string(.settingsTabsListHeader, language: lang)) {
                ForEach(model.tabs) { tab in
                    TabSettingsRow(
                        model: model,
                        tab: tab,
                        onRename: {
                            renameText = tab.name
                            renamingTab = tab
                        }
                    )
                }

                HStack {
                    Button {
                        model.addTab(named: "Tab \(model.tabs.count + 1)")
                    } label: {
                        Label(Localization.string(.settingsAddTabButton, language: lang), systemImage: "plus")
                    }
                    Spacer()
                    SettingsDetailText(text: Localization.string(.settingsTabReorderDetail, language: lang))
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var captureTabBinding: Binding<Int64> {
        Binding(
            get: { model.captureTab?.id ?? model.tabs.first?.id ?? 0 },
            set: { id in
                if let tab = model.tabs.first(where: { $0.id == id }) {
                    model.setCaptureTab(tab)
                }
            }
        )
    }
}

// Not private so the tests can host the real row and drive its text field;
// the debounced commit is only proven by exercising this view.
struct TabSettingsRow: View {
    /// How long the field waits after the last keystroke before committing, so
    /// a pasted path is stored without the user leaving the field or pressing
    /// Return, while typing does not write the store on every character.
    private static let commitDelay = Duration.milliseconds(400)

    @ObservedObject var model: AppModel
    let tab: ClipboardTab
    let onRename: () -> Void
    @Environment(\.themeAccent) private var themeAccent

    @State private var syncFolder: String = ""
    @State private var syncFolderDraft = SyncFolderDraft()
    @State private var pendingSyncFolderCommit: Task<Void, Never>?
    @State private var showsIconPicker = false
    @FocusState private var syncFolderFocused: Bool

    var body: some View {
        let lang = model.preferences.language
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.small) {
            HStack {
                Button {
                    showsIconPicker.toggle()
                } label: {
                    Image(systemName: tab.resolvedIconName)
                        .font(.system(size: 12))
                        .foregroundStyle(themeAccent.color)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.hover)
                .help(Localization.string(.settingsTabIconButtonHelp, language: lang))
                .popover(isPresented: $showsIconPicker, arrowEdge: .bottom) {
                    TabIconPicker(
                        selectedIcon: tab.icon,
                        language: lang,
                        onPick: applyIcon
                    )
                }

                Text(tab.name).fontWeight(.medium)
                if tab.isDefault {
                    Text(Localization.string(.settingsTabCaptureBadge, language: lang))
                        .font(DesignTokens.Typography.caption2.weight(.semibold))
                        .padding(.horizontal, DesignTokens.Spacing.small)
                        .padding(.vertical, DesignTokens.Spacing.hairline)
                        .background(
                            RoundedRectangle(cornerRadius: DesignTokens.Radius.tag, style: .continuous)
                                .fill(themeAccent.color.opacity(0.14))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignTokens.Radius.tag, style: .continuous)
                                .strokeBorder(themeAccent.color.opacity(0.30), lineWidth: DesignTokens.ControlMetrics.borderWidth)
                        )
                }
                Spacer()
                Button(Localization.string(.settingsTabRenameButton, language: lang), action: onRename)
                    .buttonStyle(.hover)
                Button(role: .destructive) {
                    model.removeTab(tab)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.hover)
                .disabled(model.tabs.count <= 1)
                .help(Localization.string(.settingsTabRemoveHelp, language: lang))
            }

            HStack(spacing: DesignTokens.Spacing.medium) {
                Text(Localization.string(.settingsTabSyncFolderLabel, language: lang))
                    .foregroundStyle(.secondary)
                TextField(
                    Localization.string(.settingsTabSyncFolderPlaceholder, language: lang),
                    text: $syncFolder
                )
                .font(DesignTokens.Typography.subheadline.monospaced())
                .textFieldStyle(.roundedBorder)
                .focused($syncFolderFocused)
                // Return commits and drops focus; the change itself also
                // commits after the debounce below.
                .onSubmit { syncFolderFocused = false; commitPendingSyncFolder() }
            }
            .padding(.leading, 28)

            SettingsDetailText(
                text: (tab.syncFolder ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? Localization.string(.settingsTabSyncFolderLocalDetail, language: lang)
                    : Localization.string(.settingsTabSyncFolderSyncingDetail, language: lang)
            )
            .padding(.leading, 28)
        }
        .padding(.vertical, DesignTokens.Spacing.xSmall)
        .onAppear(perform: syncFromTab)
        .onChange(of: syncFolder) { _, _ in scheduleSyncFolderCommit() }
        .onChange(of: tab) { _, _ in
            // The pending text belongs to the tab it was typed for, so it is
            // committed before the field shows the new tab's folder instead
            // of being silently dropped.
            commitPendingSyncFolder()
            syncFromTab()
        }
        .onChange(of: syncFolderFocused) { wasFocused, isFocused in
            if wasFocused && !isFocused {
                commitPendingSyncFolder()
                syncFromTab()
            }
        }
        .onDisappear(perform: commitPendingSyncFolder)
    }

    /// Stores the chosen SF Symbol name, or no name at all for the tab's
    /// default icon. Only the name is stored: the icon is local to this machine
    /// and never reaches a sync folder.
    private func applyIcon(_ symbol: String?) {
        showsIconPicker = false
        guard var updated = model.tab(id: tab.id), updated.icon != symbol else { return }
        updated.icon = symbol
        model.updateTab(updated)
    }

    private func syncFromTab() {
        syncFolder = SyncFolderDraft.fieldText(
            storedFolder: tab.syncFolder,
            typed: syncFolder,
            isFocused: syncFolderFocused,
            hasPendingCommit: syncFolderDraft.hasPendingCommit
        )
    }

    /// Arms the debounce after a change, replacing any earlier pending commit
    /// so the last typed value wins. A change that needs no write (the trimmed
    /// text already matches the tab's folder) leaves nothing pending.
    private func scheduleSyncFolderCommit() {
        pendingSyncFolderCommit?.cancel()
        pendingSyncFolderCommit = nil

        guard syncFolderDraft.record(
            tabID: tab.id,
            storedFolder: tab.syncFolder,
            text: syncFolder
        ) else { return }

        pendingSyncFolderCommit = Task { @MainActor in
            try? await Task.sleep(for: Self.commitDelay)
            guard !Task.isCancelled else { return }
            commitPendingSyncFolder()
        }
    }

    /// Commits the pending draft, if any, to the tab it was typed for.
    private func commitPendingSyncFolder() {
        pendingSyncFolderCommit?.cancel()
        pendingSyncFolderCommit = nil

        guard let commit = syncFolderDraft.takeCommit() else { return }
        guard var updated = model.tab(id: commit.tabID) else { return }
        updated.syncFolder = commit.folder
        model.updateTab(updated)
    }
}

// MARK: - Tab Icon Picker

/// The curated SF Symbol library a tab's icon is chosen from, laid out as a
/// 6-column, 4-row grid plus a "Default" entry that clears the choice.
struct TabIconPicker: View {
    let selectedIcon: String?
    let language: AppLanguage
    let onPick: (String?) -> Void
    @Environment(\.themeAccent) private var themeAccent

    private let columns = Array(
        repeating: GridItem(.fixed(24), spacing: DesignTokens.Spacing.xSmall),
        count: TabIcon.gridColumns
    )

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.medium) {
            Text(Localization.string(.settingsTabIconPickerTitle, language: language))
                .font(DesignTokens.Typography.headline)

            LazyVGrid(columns: columns, spacing: DesignTokens.Spacing.xSmall) {
                ForEach(TabIcon.library, id: \.self) { symbol in
                    Button {
                        onPick(symbol)
                    } label: {
                        Image(systemName: symbol)
                            .font(.system(size: 12))
                            .foregroundStyle(symbol == selectedIcon ? themeAccent.color : .primary)
                            .frame(width: 24, height: 24)
                            .background(
                                RoundedRectangle(
                                    cornerRadius: DesignTokens.Radius.media,
                                    style: .continuous
                                )
                                .fill(
                                    symbol == selectedIcon
                                        ? themeAccent.color.opacity(0.18)
                                        : Color.clear
                                )
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(symbol)
                }
            }

            Divider()

            Button {
                onPick(nil)
            } label: {
                HStack(spacing: DesignTokens.Spacing.small) {
                    Text(Localization.string(.settingsTabIconPickerDefault, language: language))
                    Spacer(minLength: DesignTokens.Spacing.large)
                    if selectedIcon == nil {
                        Image(systemName: "checkmark")
                            .foregroundStyle(themeAccent.color)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(DesignTokens.Spacing.large)
    }
}

// MARK: - Shortcuts

private struct ShortcutPreferences: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let lang = model.preferences.language
        Form {
            Section(
                Localization.format(
                    .settingsPlainTextShortcutHeader,
                    language: lang,
                    Localization.hotKeyLabel(
                        model.preferences.plainTextHotKeyDisplayLabel,
                        language: lang
                    )
                )
            ) {
                LabeledContent {
                    HotKeyRecorderView(
                        shortcut: HotKeyShortcut.plainText(from: model.preferences),
                        language: lang,
                        onChange: applyPlainText
                    )
                    .frame(width: 200, height: 26)
                } label: {
                    Text(Localization.string(.settingsRecordLabel, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsPlainTextShortcutDetail, language: lang))
                    if let problem = model.plainTextHotKeyProblem {
                        Text(problem.message(language: lang))
                            .font(DesignTokens.Typography.callout)
                            .foregroundStyle(DesignTokens.Colors.destructive)
                    }
                }
            }

            Section(
                Localization.format(
                    .settingsSummonShortcutHeader,
                    language: lang,
                    Localization.hotKeyLabel(
                        model.preferences.hotKeyDisplayLabel,
                        language: lang
                    )
                )
            ) {
                Picker(
                    Localization.string(.settingsPresetLabel, language: lang),
                    selection: presetBinding
                ) {
                    ForEach(HotKeyShortcut.presets, id: \.label) { preset in
                        Text(Localization.hotKeyLabel(preset.label, language: lang)).tag(preset.label)
                    }
                    Text(Localization.string(.settingsPresetCustom, language: lang)).tag("custom")
                }

                LabeledContent {
                    HotKeyRecorderView(
                        shortcut: HotKeyShortcut(preferences: model.preferences),
                        language: lang,
                        onChange: apply
                    )
                    .frame(width: 200, height: 26)
                } label: {
                    Text(Localization.string(.settingsRecordLabel, language: lang))
                    SettingsDetailText(text: Localization.string(.settingsShortcutRecordDetail, language: lang))
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var presetBinding: Binding<String> {
        Binding(
            get: {
                let current = HotKeyShortcut(preferences: model.preferences)
                return HotKeyShortcut.presets.first { $0.keyCode == current.keyCode && $0.modifiers == current.modifiers }?.label
                    ?? "custom"
            },
            set: { label in
                guard let preset = HotKeyShortcut.presets.first(where: { $0.label == label }) else { return }
                apply(preset)
            }
        )
    }

    private func apply(_ shortcut: HotKeyShortcut) {
        model.updatePreferences { shortcut.apply(to: &$0) }
    }

    private func applyPlainText(_ shortcut: HotKeyShortcut) {
        model.updatePreferences { shortcut.applyPlainText(to: &$0) }
    }
}
