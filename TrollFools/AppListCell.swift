//
//  AppListCell.swift
//  TrollFools
//
//  Created by 82Flex on 2024/10/30.
//

import CocoaLumberjackSwift
import SwiftUI

struct AppListCell: View {
    @EnvironmentObject var appList: AppListModel

    @StateObject var app: App

    @available(iOS 15, *)
    var highlightedName: AttributedString {
        let name = app.name
        var attributedString = AttributedString(name)
        if let range = attributedString.range(of: appList.filter.searchKeyword, options: [.caseInsensitive, .diacriticInsensitive]) {
            attributedString[range].foregroundColor = .accentColor
        }
        return attributedString
    }

    @available(iOS 15, *)
    var highlightedId: AttributedString {
        let bid = app.bid
        var attributedString = AttributedString(bid)
        if let range = attributedString.range(of: appList.filter.searchKeyword, options: [.caseInsensitive, .diacriticInsensitive]) {
            attributedString[range].foregroundColor = .accentColor
        }
        return attributedString
    }

    var body: some View {
        HStack(spacing: 12) {
            if #available(iOS 15, *) {
                Image(uiImage: app.alternateIcon ?? app.icon ?? UIImage())
                    .resizable()
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 7.2, style: .continuous))
            } else {
                Image(uiImage: app.alternateIcon ?? app.icon ?? UIImage())
                    .resizable()
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 7.2, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if #available(iOS 15, *) {
                        Text(highlightedName)
                            .font(.headline)
                            .lineLimit(1)
                    } else {
                        Text(app.name)
                            .font(.headline)
                            .lineLimit(1)
                    }

                    if appList.isFavorite(app.bid) {
                        Image(systemName: "star.fill")
                            .font(.subheadline)
                            .foregroundColor(.yellow)
                            .accessibilityLabel(NSLocalizedString("Favorites", comment: ""))
                            .transition(.opacity)
                    }

                    if app.isInjected || app.hasPersistedAssets {
                        Image(systemName: app.isInjected ? "bandage" : "exclamationmark.triangle")
                            .font(.subheadline)
                            .foregroundColor(.orange)
                            .accessibilityLabel(app.isInjected ? NSLocalizedString("Patched", comment: "") : NSLocalizedString("Includes Disabled PlugIns", comment: ""))
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut, value: combines(
                    app.isInjected,
                    app.hasPersistedAssets,
                    appList.isFavorite(app.bid)
                ))

                if #available(iOS 15, *) {
                    Text(highlightedId)
                        .font(.subheadline)
                        .lineLimit(1)
                } else {
                    Text(app.bid)
                        .font(.subheadline)
                        .lineLimit(1)
                }
            }

            Spacer()

            if let version = app.version {
                if app.isUser && app.isDetached {
                    HStack(spacing: 4) {
                        Image(systemName: "lock")
                            .font(.subheadline)
                            .foregroundColor(.red)
                            .accessibilityLabel(NSLocalizedString("Pinned Version", comment: ""))

                        Text(version)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                } else {
                    Text(version)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .oneUIContextPreview()
        .contextMenu {
            cellContextMenuWrapper
        }
        .background(cellBackground)
    }

    @ViewBuilder
    var favoriteMenuButton: some View {
        Button {
            appList.toggleFavorite(app.bid)
        } label: {
            if appList.isFavorite(app.bid) {
                Label(NSLocalizedString("Remove from Favorites", comment: ""), systemImage: "star.slash")
            } else {
                Label(NSLocalizedString("Add to Favorites", comment: ""), systemImage: "star")
            }
        }
    }

    @ViewBuilder
    var cellContextMenu: some View {
        if !appList.isSelectorMode {
            Button {
                launch()
            } label: {
                Label(NSLocalizedString("Launch", comment: ""), systemImage: "command")
            }
        }

        favoriteMenuButton

        if !appList.isSelectorMode {
            normalContextMenuItems
        }
    }

    @ViewBuilder
    var normalContextMenuItems: some View {
        if AppListModel.hasTrollStore && app.isAllowedToAttachOrDetach {
            if app.isDetached {
                Button {
                    do {
                        try InjectorV3(app.url).setMetadataDetached(false)
                        app.reload()
                        appList.isRebuildNeeded = true
                    } catch { DDLogError("\(error)", ddlog: InjectorV3.main.logger) }
                } label: {
                    Label(NSLocalizedString("Unlock Version", comment: ""), systemImage: "lock.open")
                }
            } else {
                Button {
                    do {
                        try InjectorV3(app.url).setMetadataDetached(true)
                        app.reload()
                        appList.isRebuildNeeded = true
                    } catch { DDLogError("\(error)", ddlog: InjectorV3.main.logger) }
                } label: {
                    Label(NSLocalizedString("Lock Version", comment: ""), systemImage: "lock")
                }
            }
        }

        Button {
            openInFilza()
        } label: {
            if isFilzaInstalled {
                Label(NSLocalizedString("Show in Filza", comment: ""), systemImage: "scope")
            } else {
                Label(NSLocalizedString("Filza (URL Scheme) Not Installed", comment: ""), systemImage: "xmark.octagon")
            }
        }
        .disabled(!isFilzaInstalled)
    }

    @ViewBuilder
    var cellContextMenuWrapper: some View {
        if #available(iOS 16, *) {
            // iOS 16
            cellContextMenu
        } else {
            if #available(iOS 15, *) { }
            else {
                // iOS 14
                cellContextMenu
            }
        }
    }

    @ViewBuilder
    var cellBackground: some View {
        if #available(iOS 15, *) {
            if #available(iOS 16, *) { }
            else {
                // iOS 15
                Color.clear
                    .contextMenu {
                        cellContextMenu
                    }
                    .id(combines(app.isDetached, appList.isFavorite(app.bid)))
            }
        }
    }

    private func launch() {
        LSApplicationWorkspace.default().openApplication(withBundleID: app.bid)
    }

    var isFilzaInstalled: Bool { appList.isFilzaInstalled }

    private func openInFilza() {
        appList.openInFilza(app.url)
    }
}

// MARK: - One UI style corners (Samsung-like: large continuous card corners, capsule controls)

enum OneUICorner {
    /// Cards, grouped-list sections, context-menu previews.
    static let card: CGFloat = 26
    /// Large tiles (Inject / Manage).
    static let tile: CGFloat = 26
    /// Small tiles and boxes inside a card.
    static let inner: CGFloat = 16
}

extension View {
    /// Rounds the long-press preview the same way as the card (iOS 15+).
    @ViewBuilder
    func oneUIContextPreview() -> some View {
        if #available(iOS 15, *) {
            self.contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: OneUICorner.card, style: .continuous))
        } else {
            self
        }
    }
}

/// Capsule search field and scope bar, applied to UIKit search bars.
enum OneUIChrome {
    private static let styledTag = 0x0E1C

    static func style(_ searchBar: UISearchBar) {
        let field = searchBar.searchTextField
        field.layer.cornerRadius = field.bounds.height > 0 ? field.bounds.height / 2 : 18
        if #available(iOS 13, *) {
            field.layer.cornerCurve = .continuous
        }
        field.clipsToBounds = true

        if let segmented = firstSegmentedControl(in: searchBar) {
            style(segmented)
        }
    }

    static func style(_ segmented: UISegmentedControl) {
        let height = segmented.bounds.height > 0 ? segmented.bounds.height : 32
        segmented.layer.cornerRadius = height / 2
        segmented.layer.cornerCurve = .continuous
        segmented.clipsToBounds = true
        guard segmented.tag != styledTag else { return }
        segmented.tag = styledTag

        segmented.backgroundColor = .tertiarySystemFill
        let clear = UIImage()
        let thumb = capsuleImage(
            light: .white,
            dark: UIColor(white: 0.39, alpha: 1),
            height: height
        )
        segmented.setBackgroundImage(clear, for: .normal, barMetrics: .default)
        segmented.setBackgroundImage(clear, for: .highlighted, barMetrics: .default)
        segmented.setBackgroundImage(thumb, for: .selected, barMetrics: .default)
        segmented.setBackgroundImage(thumb, for: [.selected, .highlighted], barMetrics: .default)
        for left in [UIControl.State.normal, .selected, .highlighted] {
            for right in [UIControl.State.normal, .selected, .highlighted] {
                segmented.setDividerImage(clear, forLeftSegmentState: left, rightSegmentState: right, barMetrics: .default)
            }
        }
        segmented.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 13, weight: .semibold)], for: .selected)
        segmented.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 13, weight: .regular)], for: .normal)
    }

    private static func firstSegmentedControl(in view: UIView) -> UISegmentedControl? {
        for subview in view.subviews {
            if let segmented = subview as? UISegmentedControl { return segmented }
            if let found = firstSegmentedControl(in: subview) { return found }
        }
        return nil
    }

    /// A resizable capsule with a 2pt inset, drawn separately for light and dark.
    private static func capsuleImage(light: UIColor, dark: UIColor, height: CGFloat) -> UIImage {
        let inset: CGFloat = 2
        let size = CGSize(width: height + 2, height: height)
        func draw(_ color: UIColor, _ style: UIUserInterfaceStyle) -> UIImage {
            let format = UIGraphicsImageRendererFormat(for: UITraitCollection(userInterfaceStyle: style))
            return UIGraphicsImageRenderer(size: size, format: format).image { _ in
                let rect = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
                color.setFill()
                UIBezierPath(roundedRect: rect, cornerRadius: rect.height / 2).fill()
            }
        }
        let cap = height / 2
        let insets = UIEdgeInsets(top: cap, left: cap, bottom: cap, right: cap)
        let asset = UIImageAsset()
        asset.register(draw(light, .light).resizableImage(withCapInsets: insets),
                       with: UITraitCollection(userInterfaceStyle: .light))
        asset.register(draw(dark, .dark).resizableImage(withCapInsets: insets),
                       with: UITraitCollection(userInterfaceStyle: .dark))
        return asset.image(with: .current)
    }
}

// MARK: - Card rows (One UI radius, continuous)

/// Where a row sits inside its grouped section.
enum CardRowPosition {
    case single, first, middle, last

    init(index: Int, count: Int) {
        if count <= 1 {
            self = .single
        } else if index == 0 {
            self = .first
        } else if index == count - 1 {
            self = .last
        } else {
            self = .middle
        }
    }

    var corners: UIRectCorner {
        switch self {
        case .single: return .allCorners
        case .first: return [.topLeft, .topRight]
        case .middle: return []
        case .last: return [.bottomLeft, .bottomRight]
        }
    }
}

/// Rounds only the given corners; UIBezierPath uses continuous (squircle-like) curves.
struct CardRowShape: Shape {
    static let radius: CGFloat = OneUICorner.card

    var corners: UIRectCorner

    func path(in rect: CGRect) -> Path {
        guard !corners.isEmpty else { return Path(rect) }
        return Path(UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: Self.radius, height: Self.radius)
        ).cgPath)
    }
}

extension View {
    /// Draws the grouped-list row background with One UI continuous corners at the section ends.
    /// The system clips sections at a smaller radius, so the larger radius drawn here is what shows.
    func cardRow(_ position: CardRowPosition) -> some View {
        listRowBackground(
            CardRowShape(corners: position.corners)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
        )
    }

    func cardRow(index: Int, count: Int) -> some View {
        cardRow(CardRowPosition(index: index, count: count))
    }
}
