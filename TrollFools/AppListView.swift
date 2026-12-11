//
//  AppListView.swift
//  TrollFools
//
//  Created by Lessica on 2024/7/19.
//

import CocoaLumberjackSwift
import OrderedCollections
import SwiftUI
import SwiftUIIntrospect

typealias Scope = AppListModel.Scope

struct AppListView: View {
    let isPad: Bool = UIDevice.current.userInterfaceIdiom == .pad

    @StateObject var searchViewModel = AppListSearchModel()
    @EnvironmentObject var appList: AppListModel
    @Environment(\.verticalSizeClass) var verticalSizeClass
    @Environment(\.displayScale) private var displayScale
    @ScaledMetric(relativeTo: .body) private var floatingFavoriteRowHeight: CGFloat = 56

    @State var selectorOpenedURL: URLIdentifiable? = nil
    @State var selectedIndex: String? = nil
    @State private var scopeCrossfade = ScopeCrossfade()
    @State private var listChrome = AppListChrome()
    @State private var floatingFavoritesFadeID = 0

    @State var isWarningPresented = false
    @State var temporaryOpenedURL: URLIdentifiable? = nil

    @State var latestVersionString: String?

    @State var isGlobalInjectionBusy = false
    @State var isGlobalDisableConfirmPresented = false
    @State var isGlobalResultPresented = false
    @State var globalResultMessage = ""

    @AppStorage("isWarningHidden")
    var isWarningHidden: Bool = false

    var appString: String {
        let appNameString = Bundle.main.infoDictionary?["CFBundleName"] as? String ?? "TrollFools"
        let appVersionString = String(
            format: "v%@ (%@)",
            Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0",
            Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        )

        let appStringFormat = """
        %@ %@
        %@ © 2024-%d %@
        """

        return String(
            format: appStringFormat,
            appNameString, appVersionString,
            NSLocalizedString("Copyright", comment: ""),
            Calendar.current.component(.year, from: Date()),
            NSLocalizedString("Lessica, huami1314, iosdump and other contributors", comment: "")
        )
    }

    var body: some View {
        if #available(iOS 15, *) {
            content
                .alert(
                    NSLocalizedString("Notice", comment: ""),
                    isPresented: $isWarningPresented,
                    presenting: temporaryOpenedURL
                ) { result in
                    Button {
                        selectorOpenedURL = result
                    } label: {
                        Text(NSLocalizedString("Continue", comment: ""))
                    }
                    Button(role: .destructive) {
                        selectorOpenedURL = result
                        isWarningHidden = true
                    } label: {
                        Text(NSLocalizedString("Continue and Don’t Show Again", comment: ""))
                    }
                    Button(role: .cancel) {
                        temporaryOpenedURL = nil
                        isWarningPresented = false
                    } label: {
                        Text(NSLocalizedString("Cancel", comment: ""))
                    }
                } message: {
                    Text(OptionView.warningMessage([$0.url]))
                }
        } else {
            content
        }
    }

    var content: some View {
        styledNavigationView
            .sheet(item: $selectorOpenedURL) { urlWrapper in
                AppListView()
                    .environmentObject(AppListModel(selectorURL: urlWrapper.url))
            }
            .onOpenURL { url in
                let ext = url.pathExtension.lowercased()
                guard url.isFileURL,
                      ext == "dylib" || ext == "deb" || ext == "zip"
                else {
                    return
                }

                let urlIdent = URLIdentifiable(url: preprocessURL(url))
                if #available(iOS 15, *) {
                    if !isWarningHidden && ext == "deb" {
                        temporaryOpenedURL = urlIdent
                        isWarningPresented = true
                        return
                    }
                }

                selectorOpenedURL = urlIdent
            }
            .onAppear {
                Self.scopeChangeFeedback.prepare()

                CheckUpdateManager.shared.checkUpdateIfNeeded { latestVersion, _ in
                    DispatchQueue.main.async {
                        withAnimation {
                            latestVersionString = latestVersion?.tagName
                        }
                    }
                }
            }
    }

    @ViewBuilder
    var styledNavigationView: some View {
        if isPad {
            navigationView
                .navigationViewStyle(.automatic)
        } else {
            navigationView
                .navigationViewStyle(.stack)
        }
    }

    var navigationView: some View {
        NavigationView {
            ScrollViewReader { reader in
                ZStack {
                    refreshableListView

                    if verticalSizeClass == .regular && appList.activeScopeApps.keys.count > 1 {
                        IndexableScroller(
                            indexes: appList.activeScopeApps.keys.elements,
                            currentIndex: $selectedIndex
                        )
                        .accessibilityHidden(true)
                    }
                }
                .overlay(
                    ScopeSwipeAnchor(
                        crossfade: scopeCrossfade,
                        firstFavoriteRow: firstFavoriteRow,
                        onChromeChange: { chrome in
                            Self.withoutAnimation { listChrome = chrome }
                        }
                    ) { delta in
                        shiftScope(by: delta)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                )
                .onChange(of: selectedIndex) { index in
                    if let index {
                        reader.scrollTo("AppSection-\(index)", anchor: .center)
                    }
                }
            }

            // Detail view shown when nothing has been selected
            if !appList.isSelectorMode {
                PlaceholderView()
            }
        }
    }

    @ViewBuilder
    var refreshableListView: some View {
        if #available(iOS 15, *) {
            searchableListView
        } else {
            searchableListView
                .introspect(.list, on: .iOS(.v14)) { tableView in
                    if tableView.refreshControl == nil {
                        tableView.refreshControl = {
                            let refreshControl = UIRefreshControl()
                            refreshControl.addAction(UIAction { action in
                                appList.reload()
                                if let control = action.sender as? UIRefreshControl {
                                    control.endRefreshing()
                                }
                            }, for: .valueChanged)
                            return refreshControl
                        }()
                    }
                }
        }
    }

    var searchableListView: some View {
        listView
            .overlayPreferenceValue(ScopeBarBoundsKey.self) { bounds in
                GeometryReader { geometry in
                    let top = max(0, bounds.map { geometry[$0].maxY } ?? geometry.safeAreaInsets.top)
                    let height = max(0, geometry.size.height - geometry.safeAreaInsets.bottom - top)
                    floatingFavoritesOverlay(maxHeight: height)
                        .padding(.top, top)
                }
            }
            .onReceive(searchViewModel.$searchKeyword) {
                appList.filter.searchKeyword = $0
            }
            .onReceive(appList.$activeScopeApps) { _ in
                // Replace the floating rows in the same update as the list crossfade.
                if scopeCrossfade.fireIfArmed(), canFloatFavorites, listChrome.favoriteCardInsets != nil {
                    floatingFavoritesFadeID += 1
                }
            }
            .onReceive(searchViewModel.$searchScopeIndex) {
                changeScope(to: Scope(rawValue: $0) ?? .all)
            }
            .floatingSearch(
                text: $searchViewModel.searchKeyword,
                placeholder: appList.filter.showPatchedOnly
                    ? NSLocalizedString("Search Patched…", comment: "")
                    : NSLocalizedString("Search…", comment: "")
            )
    }

    var scopePicker: some View {
        CapsuleSegmentedControl(
            selection: Binding(
                get: { appList.activeScope.rawValue },
                set: { index in
                    if let scope = Scope(rawValue: index) {
                        selectScope(scope)
                    }
                }
            ),
            titles: Scope.allCases.map { $0.localizedShortName }
        )
    }

    @available(iOS 15, *)
    private var stickyScopeBar: some View {
        scopePicker
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
            .background(Color(.systemGroupedBackground))
            .overlay(alignment: .bottom) {
                if listChrome.showsScopeSeparator {
                    Color(.separator)
                        .frame(height: 1 / displayScale)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .anchorPreference(key: ScopeBarBoundsKey.self, value: .bounds) { $0 }
    }

    @ViewBuilder
    var listView: some View {
        let list = List {
            if hasTopSection {
                topSection
            }

            favoritesSection

            appSections
        }
        .animation(.easeOut, value: combines(
            appList.isRebuildNeeded,
            appList.filter,
            appList.unsupportedCount,
            appList.favoriteBids
        ))
        .listStyle(.insetGrouped)
        .navigationTitle(appList.isSelectorMode ?
            NSLocalizedString("Select Application to Inject", comment: "") :
            NSLocalizedString("TrollFools", comment: "")
        )
        .navigationBarTitleDisplayMode((AppListModel.isLegacyDevice || appList.isSelectorMode) ? .inline : .automatic)
        .toolbar {
            ToolbarItem(placement: .principal) {
                if appList.isSelectorMode, let selectorURL = appList.selectorURL {
                    VStack {
                        Text(selectorURL.lastPathComponent).font(.headline)
                        Text(NSLocalizedString("Select Application to Inject", comment: "")).font(.caption)
                    }
                }
            }
            ToolbarItem(placement: .navigationBarLeading) {
                if showsGlobalInjectionButton {
                    globalInjectionButton
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    appList.filter.showPatchedOnly.toggle()
                } label: {
                    if #available(iOS 15, *) {
                        Image(systemName: appList.filter.showPatchedOnly
                            ? "line.3.horizontal.decrease.circle.fill"
                            : "line.3.horizontal.decrease.circle")
                    } else {
                        Image(systemName: appList.filter.showPatchedOnly
                            ? "eject.circle.fill"
                            : "eject.circle")
                    }
                }
                .accessibilityLabel(NSLocalizedString("Show Patched Only", comment: ""))
            }
        }

        if #available(iOS 15, *) {
            let refreshableList = list.refreshable { appList.reload() }
            if #available(iOS 15.2, *) {
                refreshableList.safeAreaInset(edge: .top, spacing: 0) {
                    stickyScopeBar
                }
            } else {
                // Early iOS 15 lists did not reserve space for safe-area insets.
                VStack(spacing: 0) {
                    stickyScopeBar
                    refreshableList
                }
            }
        } else {
            list
        }
    }

    /// Top-left SF Symbol button: tap to turn every injection off (with confirmation) or back on.
    var globalInjectionButton: some View {
        Button {
            if appList.isGlobalInjectionOn {
                isGlobalDisableConfirmPresented = true
            } else {
                performGlobalInjection(true)
            }
        } label: {
            if isGlobalInjectionBusy {
                ProgressView()
            } else {
                Image(systemName: appList.isGlobalInjectionOn ? "bolt.circle.fill" : "bolt.slash.circle")
                    .foregroundColor(appList.isGlobalInjectionOn ? .accentColor : .secondary)
            }
        }
        .disabled(isGlobalInjectionBusy)
        .accessibilityLabel(NSLocalizedString("All Injections", comment: ""))
        .accessibilityValue(NSLocalizedString(appList.isGlobalInjectionOn ? "On" : "Off", comment: ""))
        .alert(isPresented: $isGlobalDisableConfirmPresented) {
            Alert(
                title: Text(NSLocalizedString("Turn Off All Injections?", comment: "")),
                message: Text(NSLocalizedString("Every plug-in in every app will be disabled. They are kept, so you can turn them back on here later.", comment: "")),
                primaryButton: .destructive(Text(NSLocalizedString("Turn Off", comment: ""))) {
                    performGlobalInjection(false)
                },
                secondaryButton: .cancel()
            )
        }
        .background(
            Color.clear
                .alert(isPresented: $isGlobalResultPresented) {
                    Alert(
                        title: Text(NSLocalizedString("All Injections", comment: "")),
                        message: Text(globalResultMessage),
                        dismissButton: .default(Text(NSLocalizedString("OK", comment: "")))
                    )
                }
        )
    }

    private func performGlobalInjection(_ isOn: Bool) {
        guard !isGlobalInjectionBusy else { return }
        isGlobalInjectionBusy = true
        appList.setGlobalInjection(isOn) { processed, failed in
            isGlobalInjectionBusy = false
            var message = String(format: NSLocalizedString("%d apps updated.", comment: ""), processed)
            if !failed.isEmpty {
                message += "\n" + String(format: NSLocalizedString("Failed: %@", comment: ""), failed.joined(separator: ", "))
            }
            globalResultMessage = message
            isGlobalResultPresented = true
        }
    }

    var topSection: some View {
        Section {
            if #available(iOS 15, *) {
                if !showsRebuildButton {
                    topSectionNotes
                        .buttonStyle(BorderlessButtonStyle())
                        // Notes pad themselves like a footer; no extra row inset.
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            } else {
                scopePicker
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
            }

            if showsRebuildButton {
                rebuildButton
                    .cardRow(.single)
                    .transition(.opacity)
            }
        } footer: {
            if #available(iOS 15, *) {
                if showsRebuildButton {
                    topSectionNotes
                }
            } else {
                topSectionNotes
            }
        }
        .id("TopSection")
    }

    private var hasTopSection: Bool {
        if #available(iOS 15, *) {
            return showsRebuildButton || showsUpgradeButton || topSectionMessage != nil
        }
        return true
    }

    private var topSectionNotes: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsUpgradeButton {
                upgradeButton
                    .transition(.opacity)
            }

            if let message = topSectionMessage {
                paddedHeaderFooterText(message)
                    .transition(.opacity)
            }
        }
    }

    private var showsUpgradeButton: Bool {
        appList.activeScope == .all && latestVersionString != nil
    }

    private var topSectionMessage: String? {
        guard !appList.filter.isSearching, !appList.filter.showPatchedOnly, !appList.isRebuildNeeded else {
            return nil
        }
        if appList.activeScope == .system {
            return NSLocalizedString("Only removable system applications are eligible and listed.", comment: "")
        }
        if appList.activeScope != .troll, appList.unsupportedCount > 0 {
            return String(format: NSLocalizedString("And %d more unsupported user applications.", comment: ""), appList.unsupportedCount)
        }
        if #available(iOS 15, *) { return nil }
        return ""
    }

    private var showsRebuildButton: Bool {
        AppListModel.hasTrollStore && appList.isRebuildNeeded
    }

    private var showsGlobalInjectionButton: Bool {
        !appList.isSelectorMode && !appList.appsWithPlugIns.isEmpty
    }

    var rebuildButton: some View {
        Button {
            appList.rebuildIconCache()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(NSLocalizedString("Rebuild Icon Cache", comment: ""))
                        .font(.headline)
                        .foregroundColor(.primary)

                    Text(NSLocalizedString("You need to rebuild the icon cache in TrollStore to apply changes.", comment: ""))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Image(systemName: "timelapse")
                    .font(.title)
                    .foregroundColor(.accentColor)
            }
            .padding(.vertical, 4)
        }
    }

    var upgradeButton: some View {
        Button {
            CheckUpdateManager.shared.executeUpgrade()
        } label: {
            Text(String(format: NSLocalizedString("New version %@ available!", comment: ""), latestVersionString ?? "(null)"))
                .font(.footnote)
        }
    }

    @ViewBuilder
    var favoritesSection: some View {
        if !appList.favoriteApps.isEmpty {
            Section {
                // Own ids, so a favorite never shares identity with its row in the ★ or A-Z sections.
                ForEach(Array(appList.favoriteApps.enumerated()), id: \.element.favoriteRowID) { index, app in
                    appNavigationLink(app)
                        .id("FavoriteApp-\(app.bid)")
                        .cardRow(index: index, count: appList.favoriteApps.count)
                }
            } header: {
                paddedHeaderFooterText(NSLocalizedString("Favorites", comment: ""))
                    .textCase(.none)
            }
            .id("AppSection-Favorites")
        }
    }

    private var canFloatFavorites: Bool {
        !appList.isSelectorMode && appList.filter.searchKeyword.isEmpty && !appList.favoriteApps.isEmpty
    }

    private var firstFavoriteRow: IndexPath? {
        guard canFloatFavorites else { return nil }
        return IndexPath(row: 0, section: hasTopSection ? 1 : 0)
    }

    private func floatingFavoritesOverlay(maxHeight: CGFloat) -> some View {
        ZStack(alignment: .top) {
            if canFloatFavorites, let insets = listChrome.favoriteCardInsets, maxHeight > 0 {
                floatingFavoritesCard(maxHeight: maxHeight)
                    .padding(insets)
                    .id(floatingFavoritesFadeID)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: ScopeCrossfade.duration), value: floatingFavoritesFadeID)
    }

    private func floatingFavoritesCard(maxHeight: CGFloat) -> some View {
        let favorites = appList.favoriteApps
        let rowHeight = max(44, floatingFavoriteRowHeight)
        let height = min(CGFloat(min(3, favorites.count)) * rowHeight, maxHeight)
        let shape = RoundedRectangle(cornerRadius: OneUICorner.card, style: .continuous)
        let rows = LazyVStack(spacing: 0) {
            ForEach(Array(favorites.enumerated()), id: \.element.favoriteRowID) { index, app in
                appNavigationLink(app)
                    .buttonStyle(FloatingFavoriteLinkStyle(height: rowHeight))
                    .overlay(
                        Group {
                            if index < favorites.count - 1 {
                                Divider().padding(.leading, 16 + 32 + 12)
                            }
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true),
                        alignment: .bottom
                    )
            }
        }

        return Group {
            if CGFloat(favorites.count) * rowHeight > height {
                ScrollView { rows }
                    .frame(height: height)
            } else {
                rows
            }
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(shape)
        .shadow(color: .black.opacity(0.16), radius: 10, x: 0, y: 3)
    }

    var appSections: some View {
        ForEach(appList.activeScopeApps.isEmpty ? ["_"] : Array(appList.activeScopeApps.keys), id: \.self) { sectionKey in
            appSection(forKey: sectionKey)
        }
    }

    func appNavigationLink(_ app: App) -> some View {
        NavigationLink {
            if appList.isSelectorMode, let selectorURL = appList.selectorURL {
                InjectEntryView(app, urlList: [selectorURL])
            } else {
                OptionView(app)
            }
        } label: {
            if #available(iOS 16, *) {
                AppListCell(app: app)
            } else {
                AppListCell(app: app)
                    .padding(.vertical, 4)
            }
        }
    }

    func appSection(forKey sectionKey: String) -> some View {
        let apps = appList.activeScopeApps[sectionKey] ?? []

        return Section {
            ForEach(Array(apps.enumerated()), id: \.element.bid) { index, app in
                appNavigationLink(app)
                    .id("App-\(app.bid)")
                    .cardRow(index: index, count: apps.count)
            }
        } header: {
            if sectionKey == "_" {
                paddedHeaderFooterText(NSLocalizedString("No Applications", comment: ""))
                    .textCase(.none)
            } else if sectionKey == AppListModel.injectedSectionKey {
                paddedHeaderFooterText(
                    sectionKey == selectedIndex
                        ? "→ \(NSLocalizedString("Injected", comment: ""))"
                        : NSLocalizedString("Injected", comment: "")
                )
                .textCase(.none)
            } else {
                paddedHeaderFooterText(sectionKey == selectedIndex ? "→ \(sectionKey)" : sectionKey)
            }
        } footer: {
            if (sectionKey == "_" || sectionKey == appList.activeScopeApps.keys.last) && !appList.isSelectorMode && !appList.filter.isSearching {
                footer
            }
        }
        .id("AppSection-\(sectionKey)")
    }

    @ViewBuilder
    var footer: some View {
        if #available(iOS 16, *) {
            footerContent
                .padding(.vertical, 16)
        } else if #available(iOS 15, *) {
            footerContent
                .padding(.top, 10)
                .padding(.bottom, 16)
        } else {
            footerContent
                .padding(.all, 16)
        }
    }

    var footerContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(appString)
                .font(.footnote)

            Button {
                UIApplication.shared.open(URL(string: "https://github.com/Lessica/TrollFools")!)
            } label: {
                Text(NSLocalizedString("Source Code", comment: ""))
                    .font(.footnote)
            }
        }
    }

    private func preprocessURL(_ url: URL) -> URL {
        let isInbox = url.path.contains("/Documents/Inbox/")
        guard isInbox else {
            return url
        }
        let fileNameNoExt = url.deletingPathExtension().lastPathComponent
        let fileNameComps = fileNameNoExt.components(separatedBy: CharacterSet(charactersIn: "._- "))
        guard let lastComp = fileNameComps.last, fileNameComps.count > 1, lastComp.rangeOfCharacter(from: CharacterSet.decimalDigits.inverted) == nil else {
            return url
        }
        let newURL = url.deletingLastPathComponent()
            .appendingPathComponent(String(fileNameNoExt.prefix(fileNameNoExt.count - lastComp.count - 1)))
            .appendingPathExtension(url.pathExtension)
        do {
            try? FileManager.default.removeItem(at: newURL)
            try FileManager.default.copyItem(at: url, to: newURL)
            return newURL
        } catch {
            return url
        }
    }

    private static let scopeChangeFeedback = UISelectionFeedbackGenerator()

    /// Moves the scope bar by one segment, wrapping past either end.
    private func shiftScope(by delta: Int) {
        let scopes = Scope.allCases
        let count = scopes.count
        guard count > 1, let current = scopes.firstIndex(of: appList.activeScope) else { return }
        let next = (current + delta % count + count) % count
        let feedback = Self.scopeChangeFeedback
        feedback.selectionChanged()
        feedback.prepare()
        selectScope(scopes[next])
    }

    private func selectScope(_ scope: Scope) {
        changeScope(to: scope)
        if searchViewModel.searchScopeIndex != scope.rawValue {
            searchViewModel.searchScopeIndex = scope.rawValue
        }
    }

    private func changeScope(to scope: Scope) {
        guard appList.activeScope != scope else { return }
        scopeCrossfade.arm()
        Self.withoutAnimation { appList.activeScope = scope }
    }

    /// Scope switches swap the whole list; animating that makes the pinned card fly around.
    private static func withoutAnimation(_ body: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, body)
    }

    @ViewBuilder
    private func paddedHeaderFooterText(_ content: String) -> some View {
        if #available(iOS 15, *) {
            Text(content)
                .font(.footnote)
        } else {
            Text(content)
                .font(.footnote)
                .padding(.horizontal, 16)
        }
    }
}

private struct ScopeBarBoundsKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

private struct AppListChrome: Equatable {
    var showsScopeSeparator = false
    var favoriteCardInsets: EdgeInsets?
}

private struct FloatingFavoriteLinkStyle: ButtonStyle {
    let height: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.label.foregroundColor(.primary)
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundColor(Color(.tertiaryLabel))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .frame(height: height)
        .contentShape(Rectangle())
        .background(configuration.isPressed ? Color(.tertiarySystemFill) : Color.clear)
    }
}

/// Fade the list's rows while SwiftUI applies the new scope.
private final class ScopeCrossfade {
    static let duration = 0.2
    weak var coordinator: ScopeSwipeAnchor.Coordinator?
    private var isArmed = false

    func arm() {
        isArmed = true
    }

    func fireIfArmed() -> Bool {
        guard isArmed else { return false }
        isArmed = false
        if let layer = coordinator?.scrollView?.layer {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = Self.duration
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(fade, forKey: "scopeCrossfade")
        }
        return true
    }
}

private extension App {
    var favoriteRowID: String { "favorite-" + bid }
}

struct URLIdentifiable: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// Horizontal scope swipe. Stays in `.possible` until the drag is far enough to
/// change scopes, then switches immediately and cancels that touch so the
/// full-width row does not also open.
private final class ScopeSwipeGestureRecognizer: UIGestureRecognizer {
    private(set) var translation: CGPoint = .zero
    private(set) var velocity: CGPoint = .zero

    private var trackedTouch: UITouch?
    private var startPoint: CGPoint = .zero
    private var previousPoint: CGPoint = .zero
    private var previousTimestamp: TimeInterval = 0

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        let touchCount = event.allTouches?.count ?? touches.count
        guard state == .possible, trackedTouch == nil, touches.count == 1, touchCount == 1,
              let touch = touches.first, let view else {
            failOrCancel()
            return
        }
        let point = touch.location(in: view)
        if Self.leadingDistance(of: point, in: view) < 28 {
            state = .failed
            return
        }
        trackedTouch = touch
        startPoint = point
        previousPoint = point
        previousTimestamp = touch.timestamp
        translation = .zero
        velocity = .zero
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = trackedTouch, touches.contains(touch), let view else { return }
        if (event.allTouches?.count ?? 0) > 1 {
            failOrCancel()
            return
        }
        let point = touch.location(in: view)
        let dt = max(touch.timestamp - previousTimestamp, 1.0 / 120)
        velocity = CGPoint(
            x: (point.x - previousPoint.x) / CGFloat(dt),
            y: (point.y - previousPoint.y) / CGFloat(dt)
        )
        previousPoint = point
        previousTimestamp = touch.timestamp
        translation = CGPoint(x: point.x - startPoint.x, y: point.y - startPoint.y)

        switch state {
        case .possible:
            // A vertical drag belongs to the list. Give up before claiming the touch.
            if abs(translation.y) > 12, abs(translation.y) >= abs(translation.x) {
                state = .failed
                return
            }
            guard Self.qualifies(translation: translation, velocity: velocity) else { return }
            state = .began
        case .began, .changed:
            state = .changed
        default:
            break
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = trackedTouch, touches.contains(touch) else { return }
        if let view {
            let point = touch.location(in: view)
            let dt = max(touch.timestamp - previousTimestamp, 1.0 / 120)
            velocity = CGPoint(
                x: (point.x - previousPoint.x) / CGFloat(dt),
                y: (point.y - previousPoint.y) / CGFloat(dt)
            )
            translation = CGPoint(x: point.x - startPoint.x, y: point.y - startPoint.y)
        }
        if state == .began || state == .changed {
            state = .ended
        } else if state == .possible, Self.qualifies(translation: translation, velocity: velocity) {
            // The last sample can cross the threshold only as the finger lifts.
            state = .ended
        } else {
            state = .failed
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        failOrCancel()
    }

    override func reset() {
        super.reset()
        trackedTouch = nil
        translation = .zero
        velocity = .zero
        startPoint = .zero
        previousPoint = .zero
        previousTimestamp = 0
    }

    /// The list pan must not block a scope swipe, and a scope swipe must not block scrolling.
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
        false
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
        Self.shouldCancelRowTap(preventedGestureRecognizer)
    }

    /// Same threshold the scope change uses. Recognition cancels the row touch,
    /// so this must not succeed for a drag that is still only a tap.
    fileprivate static func qualifies(translation: CGPoint, velocity: CGPoint) -> Bool {
        let horizontal = abs(translation.x) > abs(translation.y) * 1.25
        let distanceReached = abs(translation.x) > 32
            || (abs(translation.x) > 16 && abs(velocity.x) > 420 && abs(velocity.x) > abs(velocity.y))
        return horizontal && distanceReached
    }

    fileprivate static func shouldCancelRowTap(_ recognizer: UIGestureRecognizer) -> Bool {
        if recognizer is UITapGestureRecognizer { return true }
        let typeName = NSStringFromClass(type(of: recognizer))
        return typeName.contains("Tap") || typeName.contains("Click")
    }

    private func failOrCancel() {
        if state == .began || state == .changed {
            state = .cancelled
        } else if state == .possible {
            state = .failed
        }
    }

    private static func leadingDistance(of point: CGPoint, in view: UIView) -> CGFloat {
        view.effectiveUserInterfaceLayoutDirection == .rightToLeft
            ? view.bounds.width - point.x
            : point.x
    }
}

/// Attaches a horizontal pan to the app list so a swipe anywhere on the list
/// changes the scope bar. Vertical scrolling and row swipe actions stay intact.
private struct ScopeSwipeAnchor: UIViewRepresentable {
    var crossfade: ScopeCrossfade
    var firstFavoriteRow: IndexPath?
    var onChromeChange: (AppListChrome) -> Void
    var onShift: (Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ uiView: AnchorView, context: Context) {
        context.coordinator.onShift = onShift
        context.coordinator.firstFavoriteRow = firstFavoriteRow
        context.coordinator.onChromeChange = onChromeChange
        crossfade.coordinator = context.coordinator
        uiView.coordinator = context.coordinator
        uiView.attachIfPossible()
    }

    final class AnchorView: UIView {
        weak var coordinator: Coordinator?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
            isAccessibilityElement = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            attachIfPossible()
            DispatchQueue.main.async { [weak self] in
                self?.attachIfPossible()
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            attachIfPossible()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            attachIfPossible()
        }

        func attachIfPossible() {
            guard window != nil else { return }
            coordinator?.attach(from: self)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onShift: ((Int) -> Void)?
        var firstFavoriteRow: IndexPath?
        var onChromeChange: ((AppListChrome) -> Void)?

        private(set) weak var scrollView: UIScrollView?
        private weak var anchor: UIView?
        private weak var styledNavigationItem: UINavigationItem?
        private var scrollObservations: [NSKeyValueObservation] = []
        private var chromeUpdateScheduled = false
        private var chrome = AppListChrome()
        private var pan: ScopeSwipeGestureRecognizer?
        private var lockedOffsetY: CGFloat?
        private var lockedHorizontal = false
        private var gaveUp = false
        private var didShift = false
        private var locateAttempts = 0
        private var savedAllowsSelection: Bool?

        deinit {
            restoreRowActivation()
            if let pan {
                pan.view?.removeGestureRecognizer(pan)
            }
        }

        func attach(from anchor: UIView) {
            self.anchor = anchor
            scheduleChromeUpdate()
            if let scrollView, pan?.view === scrollView {
                return
            }
            if scrollView != nil, pan?.view == nil {
                self.scrollView = nil
                scrollObservations.removeAll()
                locateAttempts = 0
            }
            // Ignore passes that happen before the list column has a real size.
            guard anchor.bounds.height > 120 else { return }
            guard locateAttempts < 30 else { return }
            locateAttempts += 1
            guard let scrollView = Self.locateListScrollView(from: anchor) else { return }
            install(on: scrollView)
        }

        private func install(on scrollView: UIScrollView) {
            if let existing = scrollView.gestureRecognizers?.first(where: { $0.name == Self.gestureName }),
               existing !== pan {
                scrollView.removeGestureRecognizer(existing)
            }
            if pan?.view === scrollView {
                self.scrollView = scrollView
                return
            }
            restoreRowActivation()
            let pan = ScopeSwipeGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            pan.name = Self.gestureName
            pan.delegate = self
            // Claim the touch only after the recognizer decides this is a scope swipe.
            // Until then the row still receives the touch, so a tap can open the app.
            pan.cancelsTouchesInView = true
            pan.delaysTouchesBegan = false
            pan.delaysTouchesEnded = true
            scrollView.addGestureRecognizer(pan)
            self.pan = pan
            self.scrollView = scrollView
            scrollObservations = [
                scrollView.observe(\.contentOffset) { [weak self] _, _ in self?.scheduleChromeUpdate() },
                scrollView.observe(\.contentSize) { [weak self] _, _ in self?.scheduleChromeUpdate() },
                scrollView.observe(\.adjustedContentInset) { [weak self] _, _ in self?.scheduleChromeUpdate() }
            ]
        }

        @available(iOS 15, *)
        private func styleNavigationItem(from anchor: UIView) {
            var responder: UIResponder? = anchor
            while let current = responder {
                if let controller = current as? UIViewController, controller.parent is UINavigationController {
                    // Style this screen's item so the appearance stays local to the list.
                    let item = controller.navigationItem
                    let appearance = UINavigationBarAppearance()
                    appearance.configureWithOpaqueBackground()
                    appearance.backgroundColor = .systemGroupedBackground
                    appearance.shadowColor = .clear
                    styledNavigationItem = item
                    item.standardAppearance = appearance
                    item.scrollEdgeAppearance = appearance
                    item.compactAppearance = appearance
                    item.compactScrollEdgeAppearance = appearance
                    return
                }
                let parent: UIResponder? = (current as? UIViewController)?.parent
                responder = parent ?? current.next
            }
        }

        private func scheduleChromeUpdate() {
            guard !chromeUpdateScheduled else { return }
            chromeUpdateScheduled = true
            // Read the list after layout, including while UIKit is tracking a drag.
            RunLoop.main.perform(inModes: [.common]) { [weak self] in
                guard let self else { return }
                self.chromeUpdateScheduled = false
                self.updateChrome()
            }
        }

        private func updateChrome() {
            guard let anchor, let window = anchor.window else { return }
            if #available(iOS 15, *), styledNavigationItem == nil {
                styleNavigationItem(from: anchor)
            }
            guard let scrollView, scrollView.window === window else { return }
            let top = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
            var updated = AppListChrome()
            if #available(iOS 15, *) {
                updated.showsScopeSeparator = top > 0.5
            }
            if let firstFavoriteRow, let frame = rowFrame(at: firstFavoriteRow, in: scrollView),
               frame.height > 0, top > frame.minY + 0.5 {
                updated.favoriteCardInsets = cardInsets(in: scrollView, relativeTo: anchor)
            }
            guard chrome != updated else { return }
            chrome = updated
            onChromeChange?(updated)
        }

        // Favorites lead the list after the optional top section. Use layout geometry
        // so the first row's position remains available after its cell scrolls away.
        private func rowFrame(at indexPath: IndexPath, in scrollView: UIScrollView) -> CGRect? {
            if let table = scrollView as? UITableView,
               indexPath.section < table.numberOfSections, table.numberOfRows(inSection: indexPath.section) > 0 {
                return table.rectForRow(at: indexPath)
            }
            if let collection = scrollView as? UICollectionView,
               indexPath.section < collection.numberOfSections, collection.numberOfItems(inSection: indexPath.section) > 0 {
                return collection.layoutAttributesForItem(at: indexPath)?.frame
            }
            return nil
        }

        private func cardInsets(in scrollView: UIScrollView, relativeTo anchor: UIView) -> EdgeInsets {
            let cell: UIView?
            if let table = scrollView as? UITableView {
                cell = table.visibleCells.first
            } else {
                cell = (scrollView as? UICollectionView)?.visibleCells.first
            }

            let viewport = scrollView.convert(scrollView.bounds, to: anchor)
            var row = viewport.inset(by: scrollView.layoutMargins)
            if let cell, cell.bounds.width > 0, cell.bounds.width < viewport.width - 0.5 {
                row = cell.convert(cell.bounds, to: anchor)
                if row.minX <= viewport.minX + 0.5 {
                    row.origin.x = viewport.midX - row.width / 2
                }
            }
            let left = max(0, row.minX - anchor.bounds.minX)
            let right = max(0, anchor.bounds.maxX - row.maxX)
            let isRTL = scrollView.effectiveUserInterfaceLayoutDirection == .rightToLeft
            return EdgeInsets(top: 0, leading: isRTL ? right : left, bottom: 0, trailing: isRTL ? left : right)
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? ScopeSwipeGestureRecognizer else { return false }
            return ScopeSwipeGestureRecognizer.qualifies(translation: pan.translation, velocity: pan.velocity)
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            if otherGestureRecognizer === scrollView?.panGestureRecognizer {
                return true
            }
            let typeName = NSStringFromClass(type(of: otherGestureRecognizer))
            return typeName.contains("SwipeAction")
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            otherGestureRecognizer is UIScreenEdgePanGestureRecognizer
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // A row tap waits until this swipe fails. Once the swipe wins, the tap cannot open the app.
            ScopeSwipeGestureRecognizer.shouldCancelRowTap(otherGestureRecognizer)
        }

        @objc private func handlePan(_ pan: ScopeSwipeGestureRecognizer) {
            guard let scrollView = pan.view as? UIScrollView else { return }
            switch pan.state {
            case .began:
                lockedOffsetY = scrollView.contentOffset.y
                lockedHorizontal = true
                gaveUp = false
                // Switch as soon as the drag qualifies. Waiting for the finger
                // to lift is what made the scope bar feel late.
                shiftScopeIfNeeded(pan, in: scrollView)
                suppressRowActivation(on: scrollView)
            case .changed:
                guard lockedHorizontal, !gaveUp else { return }
                let translation = pan.translation
                if abs(translation.y) > 12, abs(translation.y) >= abs(translation.x) {
                    gaveUp = true
                    return
                }
                if let lockedOffsetY,
                   abs(scrollView.contentOffset.y - lockedOffsetY) > 0.5 {
                    scrollView.contentOffset.y = lockedOffsetY
                }
            case .ended:
                if lockedOffsetY == nil {
                    suppressRowActivation(on: scrollView)
                }
                shiftScopeIfNeeded(pan, in: scrollView)
                finishScopePan()
            default:
                finishScopePan()
            }
        }

        private func shiftScopeIfNeeded(_ pan: ScopeSwipeGestureRecognizer, in scrollView: UIScrollView) {
            guard !didShift, !gaveUp else { return }
            guard abs(pan.translation.x) > abs(pan.translation.y) else { return }
            guard !Self.isShowingRowActions(scrollView) else { return }
            didShift = true
            let isRTL = scrollView.effectiveUserInterfaceLayoutDirection == .rightToLeft
            let forward = isRTL ? pan.translation.x > 0 : pan.translation.x < 0
            onShift?(forward ? 1 : -1)
        }

        private func finishScopePan() {
            lockedOffsetY = nil
            lockedHorizontal = false
            gaveUp = false
            didShift = false
            scheduleRestoreRowActivation()
        }

        /// The row is full width, so a horizontal swipe still ends inside it.
        /// Drop highlight, selection, and any tap recognizer before the finger lifts.
        private func suppressRowActivation(on scrollView: UIScrollView) {
            if savedAllowsSelection == nil {
                if let tableView = scrollView as? UITableView {
                    savedAllowsSelection = tableView.allowsSelection
                    tableView.allowsSelection = false
                } else if let collectionView = scrollView as? UICollectionView {
                    savedAllowsSelection = collectionView.allowsSelection
                    collectionView.allowsSelection = false
                }
            }
            silenceTaps(on: scrollView)
            let cells: [UIView]
            if let tableView = scrollView as? UITableView {
                cells = tableView.visibleCells
            } else if let collectionView = scrollView as? UICollectionView {
                cells = collectionView.visibleCells
            } else {
                return
            }
            for cell in cells {
                silenceView(cell, depth: 0)
            }
        }

        private func silenceTaps(on view: UIView) {
            guard let recognizers = view.gestureRecognizers else { return }
            for recognizer in recognizers where recognizer !== pan
                && ScopeSwipeGestureRecognizer.shouldCancelRowTap(recognizer) {
                recognizer.isEnabled = false
                recognizer.isEnabled = true
            }
        }

        private func silenceView(_ view: UIView, depth: Int) {
            if let tableCell = view as? UITableViewCell, tableCell.isHighlighted {
                tableCell.setHighlighted(false, animated: false)
            }
            if let collectionCell = view as? UICollectionViewCell, collectionCell.isHighlighted {
                collectionCell.isHighlighted = false
            }
            if let control = view as? UIControl {
                control.isHighlighted = false
                if control.isTracking {
                    control.cancelTracking(with: nil)
                }
            }
            silenceButtonGestures(on: view)
            guard depth < 16 else { return }
            for subview in view.subviews {
                silenceView(subview, depth: depth + 1)
            }
        }

        /// SwiftUI row actions are not always `UITapGestureRecognizer`. Fail whatever
        /// is still tracking inside the cell, and leave scrolling and swipe actions alone.
        private func silenceButtonGestures(on view: UIView) {
            guard let recognizers = view.gestureRecognizers else { return }
            for recognizer in recognizers where shouldSilenceDuringSwipe(recognizer) {
                recognizer.isEnabled = false
                recognizer.isEnabled = true
            }
        }

        private func shouldSilenceDuringSwipe(_ recognizer: UIGestureRecognizer) -> Bool {
            if recognizer === pan { return false }
            if recognizer is UIPanGestureRecognizer
                || recognizer is UILongPressGestureRecognizer
                || recognizer is UIScreenEdgePanGestureRecognizer
                || recognizer is UIPinchGestureRecognizer
                || recognizer is UIRotationGestureRecognizer {
                return false
            }
            let typeName = NSStringFromClass(type(of: recognizer))
            if typeName.contains("SwipeAction") || typeName.contains("LongPress")
                || typeName.contains("Hover") || typeName.contains("Scroll")
                || typeName.contains("Pan") || typeName.contains("Drag") {
                return false
            }
            switch recognizer.state {
            case .possible, .began, .changed:
                return true
            default:
                return false
            }
        }

        private func scheduleRestoreRowActivation() {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let state = self.pan?.state
                guard state != .began, state != .changed else { return }
                self.restoreRowActivation()
            }
        }

        private func restoreRowActivation() {
            guard let allows = savedAllowsSelection else { return }
            savedAllowsSelection = nil
            if let tableView = scrollView as? UITableView {
                tableView.allowsSelection = allows
            } else if let collectionView = scrollView as? UICollectionView {
                collectionView.allowsSelection = allows
            }
        }

        private static let gestureName = "trollfools.scopeSwipe"

        private static func locateListScrollView(from anchor: UIView) -> UIScrollView? {
            var current: UIView? = anchor.superview
            var level = 0
            while let view = current, level < 12 {
                if let list = listScrollView(view), list.bounds.height > 120 {
                    return list
                }
                current = view.superview
                level += 1
            }

            var responder: UIResponder? = anchor
            while let current = responder {
                if let viewController = current as? UIViewController {
                    var best: UIScrollView?
                    largestList(in: viewController.view, excluding: anchor, depth: 0, best: &best)
                    return best
                }
                responder = current.next
            }
            return nil
        }

        private static func listScrollView(_ view: UIView) -> UIScrollView? {
            if view is UITableView || view is UICollectionView {
                return view as? UIScrollView
            }
            return nil
        }

        private static func largestList(in view: UIView, excluding: UIView, depth: Int, best: inout UIScrollView?) {
            if view !== excluding,
               let scrollView = listScrollView(view),
               scrollView.bounds.height > 120,
               scrollView.bounds.height > (best?.bounds.height ?? 0) {
                best = scrollView
            }
            guard depth < 16 else { return }
            for subview in view.subviews {
                largestList(in: subview, excluding: excluding, depth: depth + 1, best: &best)
            }
        }

        private static func isShowingRowActions(_ scrollView: UIScrollView) -> Bool {
            let cells: [UIView]
            if let tableView = scrollView as? UITableView {
                cells = tableView.visibleCells
            } else if let collectionView = scrollView as? UICollectionView {
                cells = collectionView.visibleCells
            } else {
                return false
            }
            return cells.contains(where: cellIsRevealingSwipeAction)
        }

        private static func cellIsRevealingSwipeAction(_ cell: UIView) -> Bool {
            if let tableCell = cell as? UITableViewCell {
                if tableCell.showingDeleteConfirmation { return true }
                if abs(tableCell.contentView.frame.minX) > 8 { return true }
            }
            return subtreeContainsSwipeAction(cell, depth: 0)
        }

        private static func subtreeContainsSwipeAction(_ view: UIView, depth: Int) -> Bool {
            if depth > 8 { return false }
            if NSStringFromClass(type(of: view)).contains("SwipeAction") { return true }
            for subview in view.subviews {
                if subtreeContainsSwipeAction(subview, depth: depth + 1) { return true }
            }
            return false
        }
    }
}
