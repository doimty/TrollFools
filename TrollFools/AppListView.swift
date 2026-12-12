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
    @State private var scopeCrossfade = ScopeCrossfade()
    let isPad: Bool = UIDevice.current.userInterfaceIdiom == .pad

    @StateObject var searchViewModel = AppListSearchModel()
    @EnvironmentObject var appList: AppListModel
    @Environment(\.verticalSizeClass) var verticalSizeClass

    @State var selectorOpenedURL: URLIdentifiable? = nil
    @State var selectedIndex: String? = nil
    @State private var isAutoOpenReady = false
    @State private var autoOpenedApp: App?

    @EnvironmentObject var openedURLInbox: OpenedURLInbox
    @State private var isReadyToPresent = false
    @State private var isSelectorSheetShown = false
    @State private var queuedOpenedURL: URLIdentifiable?

    @State var isWarningPresented = false
    @State var temporaryOpenedURL: URLIdentifiable? = nil

    @State var latestVersionString: String?

    @State var isGlobalInjectionBusy = false
    @State var isGlobalDisableConfirmPresented = false
    @State var isGlobalResultPresented = false
    @State var globalResultMessage = ""

    @AppStorage("isWarningHidden")
    var isWarningHidden: Bool = false

    @AppStorage("isAutoTargetEnabled")
    private var isAutoTargetEnabled = true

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
            .sheet(item: $selectorOpenedURL, onDismiss: presentQueuedURL) { urlWrapper in
                SelectorAppListView(selectorURL: urlWrapper.url)
                    .onAppear { isSelectorSheetShown = true }
                    .onDisappear { isSelectorSheetShown = false }
            }
            .onChange(of: openedURLInbox.pendingURL) { _ in
                deliverPendingURL()
            }
            .onAppear {
                Self.scopeChangeFeedback.prepare()

                // A sheet set during the first layout of a cold launch is silently dropped,
                // so hold the opened file until the window is key and active.
                if !isReadyToPresent {
                    waitForPresentableWindow(attempt: 0)
                }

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
                    ScopeSwipeAnchor(crossfade: scopeCrossfade) { delta in
                        shiftScope(by: delta)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                )
                .onChange(of: selectedIndex) { index in
                    if let index {
                        let isFirst = appSectionsLeadList && appList.activeScopeApps.keys.first == index
                        reader.scrollTo(isFirst ? Self.leadingSectionID : "AppSection-\(index)", anchor: .center)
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
                .refreshable {
                    appList.reload()
                }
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
            .onReceive(searchViewModel.$searchKeyword) {
                appList.filter.searchKeyword = $0
            }
            .onReceive(appList.$activeScopeApps) { _ in
                // Fires just before SwiftUI applies the new scope's rows, in the same commit.
                scopeCrossfade.fireIfArmed()
            }
            .onReceive(searchViewModel.$searchScopeIndex) {
                appList.activeScope = Scope(rawValue: $0) ?? .all
            }
            .floatingSearch(
                text: $searchViewModel.searchKeyword,
                placeholder: appList.filter.showPatchedOnly
                    ? NSLocalizedString("Search Patched…", comment: "")
                    : NSLocalizedString("Search…", comment: "")
            )
    }

    /// Capsule scope picker; replaces the search bar's scope bar.
    var scopeRow: some View {
        CapsuleSegmentedControl(
            selection: Binding(
                get: { appList.activeScope.rawValue },
                set: { index in
                    if searchViewModel.searchScopeIndex != index {
                        searchViewModel.searchScopeIndex = index
                    }
                    if let scope = Scope(rawValue: index), appList.activeScope != scope {
                        scopeCrossfade.arm()
                        Self.withoutAnimation { appList.activeScope = scope }
                    }
                }
            ),
            titles: Scope.allCases.map { $0.localizedShortName }
        )
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
        .listRowBackground(Color.clear)
    }

    var listView: some View {
        listContent
            .background(autoTargetLink)
            .onAppear {
                // Back on the list: apply the filters held while an app page was open.
                appList.releaseFilter()
                guard appList.isSelectorMode, !isAutoOpenReady else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    isAutoOpenReady = true
                }
            }
            .onChange(of: isAutoOpenReady ? appList.autoOpenTarget?.bid : nil) { _ in
                guard let app = appList.autoOpenTarget else { return }
                if isAutoTargetEnabled {
                    autoOpenedApp = app
                }
                appList.consumeAutoTarget()
            }
    }

    @ViewBuilder
    private var autoTargetLink: some View {
        if appList.isSelectorMode {
            NavigationLink(isActive: Binding(
                get: { autoOpenedApp != nil },
                set: { if !$0 { autoOpenedApp = nil } }
            )) {
                if let app = autoOpenedApp {
                    appDestination(app)
                }
            } label: {
                EmptyView()
            }
            .hidden()
        }
    }

    var listContent: some View {
        List {
            plugInTargetsSection

            topSection

            favoritesSection

            appSections
        }
        .environment(\.defaultMinListRowHeight, 1)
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

    @ViewBuilder
    var topSection: some View {
        if showsRebuildButton || showsUpgradeNote {
            Section {
                if showsRebuildButton {
                    rebuildButton
                        .cardRow(.single)
                        .transition(.opacity)
                }

                if showsUpgradeNote {
                    upgradeButton
                        .topNoteRow()
                        .transition(.opacity)
                }
            }
            .id("TopSection")
        }
    }

    /// Scope bar, the scope note and the first section's title, drawn as one header.
    /// Living in the first section's header (instead of a section of its own) removes
    /// the system gap between sections, which iOS 15/16 offer no way to shrink.
    func leadingHeader(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            scopeRow

            // Always one reserved line and never animated: the text changes with the
            // scope, and letting the list animation resize or fade it made the list flash.
            Text(scopeNote.isEmpty ? " " : scopeNote)
                .font(.footnote)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .transaction { $0.animation = nil }

            Text(title)
                .font(.footnote)
                .foregroundColor(.secondary)
                .textCase(nil)
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 6)
        }
        .listRowInsets(EdgeInsets())
    }

    private var showsUpgradeNote: Bool {
        appList.activeScope == .all && latestVersionString != nil
    }

    private var scopeNote: String {
        guard !appList.filter.isSearching, !appList.filter.showPatchedOnly, !appList.isRebuildNeeded else {
            return ""
        }
        if appList.activeScope == .system {
            return NSLocalizedString("Only removable system applications are eligible and listed.", comment: "")
        }
        if appList.activeScope != .troll && appList.unsupportedCount > 0 {
            return String(format: NSLocalizedString("And %d more unsupported user applications.", comment: ""), appList.unsupportedCount)
        }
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

    private var showsPlugInTargets: Bool {
        appList.isSelectorMode && !appList.filter.isSearching && !appList.plugInTargetApps.isEmpty
    }

    private var appSectionsLeadList: Bool {
        !showsPlugInTargets && appList.favoriteApps.isEmpty
    }

    @ViewBuilder
    private var plugInTargetsSection: some View {
        if showsPlugInTargets {
            Section {
                ForEach(Array(appList.plugInTargetApps.enumerated()), id: \.element.targetRowID) { index, app in
                    appNavigationLink(app)
                        .id("TargetApp-\(app.bid)")
                        .cardRow(index: index, count: appList.plugInTargetApps.count)
                }
            } header: {
                leadingHeader(NSLocalizedString("Plug-in Target Apps", comment: ""))
            }
            .id("AppSection-Targets")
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
                let title = NSLocalizedString("Favorites", comment: "")
                if showsPlugInTargets {
                    paddedHeaderFooterText(title)
                        .textCase(nil)
                } else {
                    leadingHeader(title)
                }
            }
            .id("AppSection-Favorites")
        }
    }

    var appSections: some View {
        let keys = appList.activeScopeApps.isEmpty ? ["_"] : Array(appList.activeScopeApps.keys)
        let leadsList = appSectionsLeadList
        // The first section keeps one identity across scopes, so the scope bar in its
        // header stays the same view while its rows animate.
        let rows = keys.enumerated().map { index, key in
            LeadableSectionKey(key: key, isLeading: leadsList && index == 0)
        }
        return ForEach(rows, id: \.identity) { row in
            appSection(forKey: row.key, isLeading: row.isLeading)
        }
    }

    private func appDestination(_ app: App) -> some View {
        Group {
            if appList.isSelectorMode, let selectorURL = appList.selectorURL {
                InjectEntryView(app, urlList: [selectorURL])
            } else {
                OptionView(app)
            }
        }
        .onAppear {
            if appList.isSelectorMode { appList.consumeAutoTarget() }
            // iPad shows the page in a split column, so the row is never popped there.
            if !isPad { appList.holdFilter() }
        }
    }

    func appNavigationLink(_ app: App) -> some View {
        NavigationLink {
            appDestination(app)
        } label: {
            if #available(iOS 16, *) {
                AppListCell(app: app)
            } else {
                AppListCell(app: app)
                    .padding(.vertical, 4)
            }
        }
    }

    func appSection(forKey sectionKey: String, isLeading: Bool) -> some View {
        let apps = appList.activeScopeApps[sectionKey] ?? []

        return Section {
            ForEach(Array(apps.enumerated()), id: \.element.bid) { index, app in
                appNavigationLink(app)
                    .id("App-\(app.bid)")
                    .cardRow(index: index, count: apps.count)
            }
        } header: {
            let title = sectionKey == "_"
                ? NSLocalizedString("No Applications", comment: "")
                : (sectionKey == selectedIndex ? "→ \(sectionKey)" : sectionKey)
            if isLeading {
                leadingHeader(title)
            } else if sectionKey == "_" {
                paddedHeaderFooterText(title)
                    .textCase(.none)
            } else {
                paddedHeaderFooterText(title)
            }
        } footer: {
            if (sectionKey == "_" || sectionKey == appList.activeScopeApps.keys.last) && !appList.isSelectorMode && !appList.filter.isSearching {
                footer
            }
        }
        .id(isLeading ? Self.leadingSectionID : "AppSection-\(sectionKey)")
    }

    private static let leadingSectionID = "AppSection-Leading"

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

    private func deliverPendingURL() {
        // Only the main list takes opened files; the selector sheet's list leaves them alone.
        guard isReadyToPresent, !appList.isSelectorMode,
              let url = openedURLInbox.pendingURL else { return }
        openedURLInbox.pendingURL = nil
        handleOpenedURL(url)
    }

    private func handleOpenedURL(_ url: URL) {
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

        // A file arriving while a selector sheet is up: close that sheet first and open
        // the new one after it is gone, instead of swapping the sheet's content in place.
        if selectorOpenedURL != nil {
            queuedOpenedURL = urlIdent
            selectorOpenedURL = nil
            return
        }

        selectorOpenedURL = urlIdent

        // Safety net: if the system still dropped the sheet, present it once more.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            guard !isSelectorSheetShown, queuedOpenedURL == nil,
                  selectorOpenedURL?.id == urlIdent.id else { return }
            selectorOpenedURL = nil
            DispatchQueue.main.async { selectorOpenedURL = urlIdent }
        }
    }

    private func presentQueuedURL() {
        guard let next = queuedOpenedURL else { return }
        queuedOpenedURL = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            selectorOpenedURL = next
        }
    }

    /// Polls every 50 ms (up to 1 s) until the scene is active with a key window.
    private func waitForPresentableWindow(attempt: Int) {
        let isReady = UIApplication.shared.connectedScenes.contains { scene in
            guard let windowScene = scene as? UIWindowScene,
                  windowScene.activationState == .foregroundActive else { return false }
            return windowScene.windows.contains { $0.isKeyWindow }
        }
        if isReady || attempt >= 20 {
            DispatchQueue.main.async {
                isReadyToPresent = true
                deliverPendingURL()
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                waitForPresentableWindow(attempt: attempt + 1)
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

    /// Index the scope bar would land on after moving by `delta`, wrapping at both ends.
    /// A negative delta goes to the previous scope.
    private func scopeIndex(shiftingBy delta: Int) -> (index: Int, scope: Scope)? {
        let scopes = Scope.allCases
        let count = scopes.count
        guard count > 1, let current = scopes.firstIndex(of: appList.activeScope) else { return nil }
        let next = (current + delta % count + count) % count
        guard let scope = Scope(rawValue: next) else { return nil }
        return (next, scope)
    }

    /// Moves the scope bar by one segment, wrapping past either end.
    private func shiftScope(by delta: Int) {
        guard let next = scopeIndex(shiftingBy: delta) else { return }
        let feedback = Self.scopeChangeFeedback
        feedback.selectionChanged()
        feedback.prepare()
        if searchViewModel.searchScopeIndex != next.index {
            searchViewModel.searchScopeIndex = next.index
        }
        if appList.activeScope != next.scope {
            scopeCrossfade.arm()
            Self.withoutAnimation { appList.activeScope = next.scope }
        }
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

private extension View {
    /// A footnote line inside the top section: no card, no separator, tight insets.
    @ViewBuilder
    func topNoteRow() -> some View {
        let row = self
            .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 0, trailing: 20))
            .listRowBackground(Color.clear)
        if #available(iOS 15, *) {
            row.listRowSeparator(.hidden)
        } else {
            row
        }
    }
}

/// Native-style scope switch: the whole list cross-dissolves (~0.2s) like a system
/// segmented switch. Rows never move, so nothing flies between sections.
private final class ScopeCrossfade {
    weak var coordinator: ScopeSwipeAnchor.Coordinator?
    private var isArmed = false

    func arm() {
        isArmed = true
    }

    func fireIfArmed() {
        guard isArmed else { return }
        isArmed = false
        guard let layer = coordinator?.scrollView?.layer else { return }
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.2
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(fade, forKey: "scopeCrossfade")
    }
}

/// The "Open in TrollFools" sheet. Its model lives in a @StateObject: built
/// inline in the sheet closure, every refresh of the main list (injection
/// changes an app bundle, so LaunchServices posts ApplicationsChanged) created
/// a fresh model and threw the sheet back to its app list mid-injection.
private struct SelectorAppListView: View {
    @StateObject private var appList: AppListModel

    init(selectorURL: URL) {
        _appList = StateObject(wrappedValue: AppListModel(selectorURL: selectorURL))
    }

    var body: some View {
        AppListView()
            .environmentObject(appList)
            .environmentObject(OpenedURLInbox.shared)
    }
}

private struct LeadableSectionKey {
    let key: String
    let isLeading: Bool
    /// The leading section keeps one identity whatever its letter is.
    var identity: String { isLeading ? "\u{1}leading" : key }
}

private extension App {
    var favoriteRowID: String { "favorite-" + bid }
    var targetRowID: String { "target-" + bid }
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

        func attachIfPossible() {
            guard window != nil else { return }
            coordinator?.attach(from: self)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onShift: ((Int) -> Void)?

        private(set) weak var scrollView: UIScrollView?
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
            if let scrollView, pan?.view === scrollView {
                return
            }
            if scrollView != nil, pan?.view == nil {
                self.scrollView = nil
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
