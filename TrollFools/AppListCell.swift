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
        cellContent
            .modifier(CellContextMenuModifier(menu: cellContextMenuWrapper, preview: contextPreview))
            .background(cellBackground)
    }

    /// Long-press preview drawn on its own, so it no longer snapshots the list row's
    /// card background (square top corners, a second tint around the row).
    var contextPreview: some View {
        cellContent
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(width: max(UIScreen.main.bounds.width - 32, 0), alignment: .leading)
            .background(Color(UIColor.secondarySystemGroupedBackground))
            .environmentObject(appList)
    }

    var cellContent: some View {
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
                // Covers the whole card and rounds the preview like the card, so the
                // long-press preview no longer shows the row background's square top
                // or an extra tint around it.
                Color.clear
                    .padding(.horizontal, -16)
                    .padding(.vertical, -6)
                    .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: OneUICorner.card, style: .continuous))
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

/// iOS 16+: menu with a custom preview. iOS 14/15 keep the old behaviour
/// (the wrapper is empty on iOS 15, where cellBackground carries the menu).
private struct CellContextMenuModifier<Menu: View, Preview: View>: ViewModifier {
    let menu: Menu
    let preview: Preview

    func body(content: Content) -> some View {
        if #available(iOS 16, *) {
            content
                .contextMenu {
                    menu
                } preview: {
                    preview
                }
        } else {
            content
                .oneUIContextPreview()
                .contextMenu {
                    menu
                }
        }
    }
}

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

// MARK: - Card picker (replaces Picker's default push page)

struct CardPickerOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    var id: Value { value }
}

/// A Form row that pushes a selection list drawn with the same One UI cards as the
/// rest of the app. SwiftUI's own Picker pushes a plain system list with square edges.
struct CardPicker<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [CardPickerOption<Value>]

    init(_ title: String, selection: Binding<Value>, options: [CardPickerOption<Value>]) {
        self.title = title
        _selection = selection
        self.options = options
    }

    var body: some View {
        NavigationLink {
            CardPickerPage(title: title, selection: $selection, options: options)
        } label: {
            HStack {
                Text(title)
                    .lineLimit(1)
                Spacer(minLength: 12)
                Text(options.first { $0.value == selection }?.title ?? "")
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

private struct CardPickerPage<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [CardPickerOption<Value>]

    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        List {
            Section {
                ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                    Button {
                        selection = option.value
                        presentationMode.wrappedValue.dismiss()
                    } label: {
                        HStack {
                            Text(option.title)
                                .foregroundColor(.primary)
                            Spacer()
                            if option.value == selection {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundColor(.accentColor)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .cardRow(index: index, count: options.count)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Floating capsule search bar (same look as CocoaTop)

private struct ThickMaterialBlur: UIViewRepresentable {
    func makeUIView(context: Context) -> UIVisualEffectView {
        UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterial))
    }

    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {}
}

/// 48pt capsule at the bottom of the screen: thick blur, hairline border, soft shadow.
/// Placed in the bottom safe area, so it rises with the keyboard.
struct FloatingSearchBar: View {
    @Binding var text: String
    var placeholder: String
    @State private var handle = FieldHandle()

    private final class FieldHandle {
        weak var field: UITextField?
    }

    private struct SearchField: UIViewRepresentable {
        @Binding var text: String
        let placeholder: String
        let handle: FieldHandle

        final class Coordinator: NSObject, UITextFieldDelegate {
            var text: Binding<String>

            init(text: Binding<String>) {
                self.text = text
            }

            @objc func editingChanged(_ field: UITextField) {
                text.wrappedValue = field.text ?? ""
            }

            func textFieldShouldReturn(_ textField: UITextField) -> Bool {
                textField.resignFirstResponder()
                return true
            }
        }

        func makeCoordinator() -> Coordinator {
            Coordinator(text: $text)
        }

        func makeUIView(context: Context) -> UITextField {
            let field = UITextField()
            field.font = .systemFont(ofSize: 16)
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
            field.returnKeyType = .search
            field.borderStyle = .none
            field.clearButtonMode = .never
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            field.delegate = context.coordinator
            field.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)
            handle.field = field
            return field
        }

        func updateUIView(_ uiView: UITextField, context: Context) {
            context.coordinator.text = $text
            uiView.placeholder = placeholder
            if uiView.markedTextRange == nil, uiView.text != text {
                uiView.text = text
            }
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.secondary)
                .accessibilityHidden(true)

            SearchField(text: $text, placeholder: placeholder, handle: handle)
                .frame(maxWidth: .infinity)

            if !text.isEmpty {
                Button {
                    handle.field?.unmarkText()
                    handle.field?.text = ""
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(Color(.tertiaryLabel))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())
                .accessibilityLabel(NSLocalizedString("Clear", comment: ""))
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, text.isEmpty ? 14 : 0)
        .frame(height: 48)
        .background(ThickMaterialBlur().clipShape(Capsule(style: .continuous)))
        .overlay(
            Capsule(style: .continuous)
                .stroke(Color(UIColor.separator.withAlphaComponent(0.25)), lineWidth: 1 / UIScreen.main.scale)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 14, x: 0, y: 4)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}

extension View {
    /// Puts the floating search bar at the bottom; rows scroll out from under it.
    @ViewBuilder
    func floatingSearch(text: Binding<String>, placeholder: String, isHidden: Bool = false) -> some View {
        if isHidden {
            self
        } else if #available(iOS 15, *) {
            safeAreaInset(edge: .bottom, spacing: 0) {
                FloatingSearchBar(text: text, placeholder: placeholder)
            }
        } else {
            VStack(spacing: 0) {
                self
                FloatingSearchBar(text: text, placeholder: placeholder)
            }
        }
    }
}

// MARK: - Capsule segmented control

struct CapsuleSegmentedControl: View {
    @Binding var selection: Int
    var titles: [String]
    @Namespace private var thumb

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                Button {
                    guard selection != index else { return }
                    UISelectionFeedbackGenerator().selectionChanged()
                    // No withAnimation here: it would also animate the whole list swap and flash.
                    selection = index
                } label: {
                    Text(title)
                        .font(.system(size: 14, weight: selection == index ? .semibold : .regular))
                        .foregroundColor(selection == index ? .primary : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(Group {
                            if selection == index {
                                Capsule(style: .continuous)
                                    .fill(Color(UIColor { $0.userInterfaceStyle == .dark
                                        ? UIColor(white: 0.39, alpha: 1) : .white }))
                                    .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        })
                        .contentShape(Capsule())
                }
                .buttonStyle(PlainButtonStyle())
                .accessibilityAddTraits(selection == index ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(Color(.tertiarySystemFill)))
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: selection)
        .transaction { transaction in
            // The list swap runs with animations disabled; keep the thumb's own spring.
            transaction.disablesAnimations = false
        }
    }
}
