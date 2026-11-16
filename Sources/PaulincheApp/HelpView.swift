import SwiftUI

/// In-app user documentation, presented in its own window.
/// Topics are plain data so they stay easy to extend or localize later.
struct HelpView: View {
    @State private var selection: HelpArticle.ID = HelpArticle.all.first?.id ?? ""

    var body: some View {
        NavigationSplitView {
            List(HelpArticle.all, selection: $selection) { article in
                Label(article.title, systemImage: article.systemImage)
                    .tag(article.id)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
        } detail: {
            ScrollView {
                if let article = HelpArticle.all.first(where: { $0.id == selection }) {
                    VStack(alignment: .leading, spacing: Design.Spacing.lg) {
                        Text(article.title)
                            .font(.largeTitle.weight(.semibold))
                        ForEach(Array(article.blocks.enumerated()), id: \.offset) { _, block in
                            HelpBlockView(block: block)
                        }
                    }
                    .frame(maxWidth: 640, alignment: .leading)
                    .padding(Design.Spacing.xxl)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(minWidth: 760, minHeight: 540)
    }
}

private struct HelpBlockView: View {
    let block: HelpBlock

    var body: some View {
        switch block {
            case let .heading(text):
                Text(text)
                    .font(.title3.weight(.semibold))
                    .padding(.top, Design.Spacing.sm)
            case let .paragraph(text):
                Text(.init(text))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            case let .bullets(items):
                VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                    ForEach(items, id: \.self) { item in
                        HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.sm) {
                            Text("•")
                                .foregroundStyle(.tertiary)
                            Text(.init(item))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            case let .keys(rows):
                VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                    ForEach(rows, id: \.self) { row in
                        HStack(alignment: .firstTextBaseline, spacing: Design.Spacing.md) {
                            Text(row.keys)
                                .font(Design.Typography.valueCompact)
                                .padding(.horizontal, Design.Spacing.sm)
                                .padding(.vertical, 2)
                                .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: Design.Radius.tile))
                                .frame(width: 132, alignment: .leading)
                            Text(.init(row.description))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            case let .sketch(text, caption):
                VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(text)
                            .font(Design.Typography.valueCompact)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: true, vertical: true)
                            .padding(Design.Spacing.md)
                    }
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: Design.Radius.tile))
                    if let caption {
                        Text(.init(caption))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
        }
    }
}

enum HelpBlock {
    case heading(String)
    case paragraph(String)
    case bullets([String])
    case keys([KeyRow])
    /// Monospaced ASCII sketch with an optional caption — the tracker-native
    /// way to draw signal flow and timelines without shipping image assets.
    case sketch(String, caption: String? = nil)

    struct KeyRow: Hashable {
        let keys: String
        let description: String
    }
}

struct HelpArticle: Identifiable {
    let id: String
    let title: String
    let systemImage: String
    let blocks: [HelpBlock]
}
