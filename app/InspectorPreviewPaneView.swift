import AppKit
import SwiftUI

// MARK: - Inspector Preview Pane

struct InspectorPreviewPane: View {
    @ObservedObject var model: AppModel
    let selectedEntry: ClipboardEntry?

    var body: some View {
        let lang = model.preferences.language
        VStack(alignment: .leading, spacing: 0) {
            if let entry = selectedEntry {
                let presentation = model.presentation(for: entry)
                switch presentation?.kind {
                case .image:
                    if let image = model.selectedPreviewImage ?? model.thumbnail(for: entry, maxSize: 240) {
                        Image(nsImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.media, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: DesignTokens.Radius.media, style: .continuous)
                                    .strokeBorder(DesignTokens.Surface.separator, lineWidth: DesignTokens.ControlMetrics.borderWidth)
                            )
                            .padding(DesignTokens.Spacing.card)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    } else {
                        ContentUnavailableView(
                            Localization.string(.previewImageUnavailable, language: lang),
                            systemImage: "photo"
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                case .files:
                    ScrollView {
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xSmall) {
                            ForEach(Array((presentation?.fileURLs ?? []).enumerated()), id: \.offset) { _, url in
                                HStack(spacing: DesignTokens.Spacing.small) {
                                    if let icon = model.fileIcon(forPath: url.path) {
                                        Image(nsImage: icon)
                                            .resizable().frame(width: 16, height: 16)
                                    }
                                    Text(url.lastPathComponent)
                                        .font(DesignTokens.Typography.callout)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                        .padding(DesignTokens.Spacing.card)
                    }
                default:
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            if let richText = model.richText(for: entry) {
                                Text(richText.preview)
                                    .font(DesignTokens.Typography.callout)
                                    .lineSpacing(DesignTokens.Typography.previewLineSpacing)
                                    .textSelection(.enabled)
                            } else {
                                Text(presentation?.searchText ?? presentation?.primaryText ?? "")
                                    .font(DesignTokens.Typography.callout)
                                    .lineSpacing(DesignTokens.Typography.previewLineSpacing)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(DesignTokens.Spacing.card)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
            } else {
                ContentUnavailableView(
                    Localization.string(.previewSelectPrompt, language: lang),
                    systemImage: "rectangle.on.rectangle"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
    }
}
