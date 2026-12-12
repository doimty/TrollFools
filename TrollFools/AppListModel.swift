//
//  AppListModel.swift
//  TrollFools
//
//  Created by 82Flex on 2024/10/30.
//

import notify
import CocoaLumberjackSwift
import Combine
import OrderedCollections
import SwiftUI

final class AppListModel: ObservableObject {
    enum Scope: Int, CaseIterable {
        case all
        case user
        case troll
        case system

        var localizedShortName: String {
            switch self {
            case .all:
                NSLocalizedString("All", comment: "")
            case .user:
                NSLocalizedString("User", comment: "")
            case .troll:
                NSLocalizedString("TrollStore", comment: "")
            case .system:
                NSLocalizedString("System", comment: "")
            }
        }

        var localizedName: String {
            switch self {
            case .all:
                NSLocalizedString("All Applications", comment: "")
            case .user:
                NSLocalizedString("User Applications", comment: "")
            case .troll:
                NSLocalizedString("TrollStore Applications", comment: "")
            case .system:
                NSLocalizedString("Injectable System Applications", comment: "")
            }
        }
    }

    static let isLegacyDevice: Bool = { UIScreen.main.fixedCoordinateSpace.bounds.height <= 736.0 }()
    static let hasTrollStore: Bool = { LSApplicationProxy(forIdentifier: "com.opa334.TrollStore") != nil }()
    private var _allApplications: [App] = []

    let selectorURL: URL?
    var isSelectorMode: Bool { selectorURL != nil }

    @Published var filter = FilterOptions()
    @Published var activeScope: Scope = .all
    @Published var activeScopeApps: OrderedDictionary<String, [App]> = [:]
    @Published private(set) var favoriteBids: [String] = []
    @Published private(set) var favoriteApps: [App] = []
    @Published private(set) var plugInTargetApps: [App] = []
    @Published private(set) var autoOpenTarget: App?

    private var plugInTargets: PlugInTargets?
    private var targetLookup: AnyCancellable?
    private var hasConsumedAutoTarget = false

    @Published var unsupportedCount: Int = 0

    private static let favoriteBidsStorageKey = "FavoriteAppBids"

    lazy var isFilzaInstalled: Bool = {
        if let filzaURL {
            UIApplication.shared.canOpenURL(filzaURL)
        } else {
            false
        }
    }()
    private let filzaURL = URL(string: "filza://view")

    @Published var isRebuildNeeded: Bool = false

    private let applicationChanged = PassthroughSubject<Void, Never>()
    private var cancellables = Set<AnyCancellable>()
    private var darwinNotifyToken: Int32 = NOTIFY_TOKEN_INVALID
    private var isFilterScheduled = false

    /// While an app's page is pushed on iPhone, rows must not change section:
    /// moving a row (e.g. into the Injected section after the first injection)
    /// destroys its NavigationLink and pops the whole page back to the list.
    /// Killing a running target app also makes LaunchServices post
    /// ApplicationsChanged, and the full reload it triggers rebuilds every row.
    /// Filters and reloads asked for meanwhile run once the list is visible again.
    private var isFilterHeld = false
    private var hasHeldFilter = false
    private var hasHeldReload = false
    private var heldTargetApps: [App]?

    func holdFilter() {
        isFilterHeld = true
    }

    func releaseFilter() {
        isFilterHeld = false
        if let heldTargetApps, !hasHeldReload {
            plugInTargetApps = heldTargetApps
        }
        heldTargetApps = nil
        if hasHeldReload {
            hasHeldReload = false
            hasHeldFilter = false
            reload()
        } else if hasHeldFilter {
            hasHeldFilter = false
            schedulePerformFilter()
        }
    }

    init(selectorURL: URL? = nil) {
        self.selectorURL = selectorURL
        favoriteBids = UserDefaults.standard.stringArray(forKey: Self.favoriteBidsStorageKey) ?? []
        reload()

        if let selectorURL {
            PlugInTargetResolver.resolve(selectorURL) { [weak self] targets in
                guard let self, !targets.bundleIDs.isEmpty || !targets.executables.isEmpty else { return }
                self.plugInTargets = targets
                self.updatePlugInTargetApps()
            }
        }

        // Scope changes used to share the search-field throttle, so the scope bar
        // waited half a second. Refresh on the next common-mode turn instead:
        // that still runs while the list is tracking, and it stays off the
        // highlight's current turn.
        $activeScope
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                self?.schedulePerformFilter()
            }
            .store(in: &cancellables)

        $filter
            .removeDuplicates()
            .dropFirst()
            .throttle(for: 0.5, scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] _ in
                self?.performFilter()
            }
            .store(in: &cancellables)

        applicationChanged
            .throttle(for: 0.5, scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] _ in
                self?.reload()
            }
            .store(in: &cancellables)

        // Uses notify_register_dispatch instead of CFNotificationCenterAddObserver to avoid
        // Unmanaged pointer management. Unlike CFNotificationCenterAddObserver with .coalesce,
        // notify_register_dispatch may deliver queued notifications individually upon app resume,
        // but the .throttle(for: 0.5, ...) on applicationChanged already coalesces rapid bursts.
        notify_register_dispatch("com.apple.LaunchServices.ApplicationsChanged", &darwinNotifyToken, .main) { [weak self] _ in
            self?.applicationChanged.send()
        }
    }

    deinit {
        if darwinNotifyToken != NOTIFY_TOKEN_INVALID {
            notify_cancel(darwinNotifyToken)
        }
    }

    func reload() {
        if isFilterHeld {
            hasHeldReload = true
            return
        }
        let allApplications = Self.fetchApplications(&unsupportedCount)
        allApplications.forEach { $0.appList = self }
        _allApplications = allApplications
        updatePlugInTargetApps()
        performFilter()
    }

    func consumeAutoTarget() {
        hasConsumedAutoTarget = true
        if autoOpenTarget != nil {
            autoOpenTarget = nil
        }
    }

    private func updatePlugInTargetApps() {
        guard let plugInTargets else { return }
        if autoOpenTarget != nil {
            autoOpenTarget = nil
        }
        targetLookup = Just(_allApplications)
            .receive(on: DispatchQueue.global(qos: .userInitiated))
            .map { Self.matchingApps(in: $0, targets: plugInTargets) }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] apps in
                guard let self else { return }
                if self.isFilterHeld {
                    self.heldTargetApps = apps
                    return
                }
                self.plugInTargetApps = apps
                guard !self.hasConsumedAutoTarget else { return }
                if apps.count == 1 {
                    self.autoOpenTarget = apps.first
                } else {
                    self.consumeAutoTarget()
                }
            }
    }

    private static func matchingApps(in applications: [App], targets: PlugInTargets) -> [App] {
        var orderedIDs = OrderedSet(targets.bundleIDs)
        let executables = Set(targets.executables)
        var appsByID = [String: App]()
        for app in applications {
            appsByID[app.bid] = app
            if !executables.isEmpty, !orderedIDs.contains(app.bid),
               let name = Bundle(url: app.url)?.executableURL?.lastPathComponent,
               executables.contains(name) {
                orderedIDs.append(app.bid)
            }
        }
        return orderedIDs.compactMap { appsByID[$0] }
    }

    /// Coalesces scope-driven rebuilds onto the common run-loop modes.
    /// `DispatchQueue.main` does not drain during scroll tracking, which held
    /// the new scope until the finger lifted.
    func schedulePerformFilter() {
        if isFilterHeld {
            hasHeldFilter = true
            return
        }
        guard !isFilterScheduled else { return }
        isFilterScheduled = true
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            guard let self else { return }
            self.isFilterScheduled = false
            self.performFilter()
        }
    }

    func performFilter() {
        var filteredApplications = _allApplications

        if !filter.searchKeyword.isEmpty {
            filteredApplications = filteredApplications.filter {
                $0.name.localizedCaseInsensitiveContains(filter.searchKeyword) || $0.bid.localizedCaseInsensitiveContains(filter.searchKeyword) ||
                    (
                        $0.latinName.localizedCaseInsensitiveContains(
                            filter.searchKeyword
                                .components(separatedBy: .whitespaces).joined()
                        )
                    )
            }
        }

        if filter.showPatchedOnly {
            filteredApplications = filteredApplications.filter { $0.isInjected || $0.hasPersistedAssets }
        }

        let scopedApplications: [App]
        switch activeScope {
        case .all:
            scopedApplications = filteredApplications
        case .user:
            scopedApplications = filteredApplications.filter { $0.isUser }
        case .troll:
            scopedApplications = filteredApplications.filter { $0.isFromTroll }
        case .system:
            scopedApplications = filteredApplications.filter { $0.isFromApple }
        }

        activeScopeApps = Self.groupedAppList(scopedApplications)
        favoriteApps = favoriteBids.compactMap { bid in
            scopedApplications.first { $0.bid == bid }
        }
    }

    func isFavorite(_ bid: String) -> Bool {
        favoriteBids.contains(bid)
    }

    func toggleFavorite(_ bid: String) {
        if let index = favoriteBids.firstIndex(of: bid) {
            favoriteBids.remove(at: index)
        } else {
            favoriteBids.insert(bid, at: 0)
        }
        UserDefaults.standard.set(favoriteBids, forKey: Self.favoriteBidsStorageKey)
        performFilter()
    }

    private static func fetchApplications(_ unsupportedCount: inout Int) -> [App] {
        let allApps: [App] = LSApplicationWorkspace.default()
            .allApplications()
            .compactMap { proxy in
                guard let id = proxy.applicationIdentifier(),
                      let url = proxy.bundleURL(),
                      let teamID = proxy.teamID(),
                      let appType = proxy.applicationType(),
                      let localizedName = proxy.localizedName()
                else {
                    return nil
                }

                guard !id.hasPrefix("wiki.qaq.") && !id.hasPrefix("com.82flex.") && !id.hasPrefix("ch.xxtou.") else {
                    return nil
                }

                let shortVersionString: String? = proxy.shortVersionString()
                let app = App(
                    bid: id,
                    name: localizedName,
                    type: appType,
                    teamID: teamID,
                    url: url,
                    version: shortVersionString
                )

                if app.isUser && app.isFromApple {
                    return nil
                }

                guard app.isRemovable else {
                    return nil
                }

                return app
            }

        let filteredApps = allApps
            .filter { $0.isSystem || InjectorV3.main.checkIsEligibleAppBundle($0.url) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        unsupportedCount = allApps.count - filteredApps.count

        return filteredApps
    }
}

extension AppListModel {
    func openInFilza(_ url: URL) {
        guard let filzaURL else {
            return
        }

        let fileURL: URL
        if #available(iOS 16, *) {
            fileURL = filzaURL.appending(path: url.path)
        } else {
            fileURL = URL(string: filzaURL.absoluteString + (url.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""))!
        }

        UIApplication.shared.open(fileURL)
    }

    func rebuildIconCache() {
        // Sadly, we can't call `trollstorehelper` directly because only TrollStore can launch it without error.
        DispatchQueue.global(qos: .userInitiated).async {
            LSApplicationWorkspace.default().openApplication(withBundleID: "com.opa334.TrollStore")
        }
    }
}

extension AppListModel {
    static let allowedCharacters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ#"
    private static let allowedCharacterSet = CharacterSet(charactersIn: allowedCharacters)

    static func allowsSectionKey(_ scalar: UnicodeScalar) -> Bool {
        allowedCharacterSet.contains(scalar)
    }

    private static func groupedAppList(_ apps: [App]) -> OrderedDictionary<String, [App]> {
        var groupedApps = OrderedDictionary<String, [App]>()

        for app in apps {
            let key = app.sectionKey

            if groupedApps[key] == nil {
                groupedApps[key] = []
            }

            groupedApps[key]?.append(app)
        }

        groupedApps.sort { app1, app2 in
            if let c1 = app1.key.first,
               let c2 = app2.key.first,
               let idx1 = allowedCharacters.firstIndex(of: c1),
               let idx2 = allowedCharacters.firstIndex(of: c2)
            {
                return idx1 < idx2
            }
            return app1.key < app2.key
        }

        return groupedApps
    }
}

// MARK: - Global injection switch

extension AppListModel {
    /// Every eligible app, ignoring scope and search.
    var allEligibleApplications: [App] { _allApplications }

    /// Apps that currently have at least one plug-in on disk or in persistence.
    var appsWithPlugIns: [App] {
        _allApplications.filter { $0.isInjected || $0.hasPersistedAssets }
    }

    /// On while no app has plug-ins waiting to be restored.
    /// Only apps without the substrate are scanned, so the check stays cheap.
    var isGlobalInjectionOn: Bool {
        !_allApplications.contains {
            $0.hasPersistedAssets && !$0.isInjected && !Self.pendingRestoreURLs(for: $0).isEmpty
        }
    }

    /// Persisted plug-ins the switch would turn back on for this app:
    /// - a last-enabled record exists: only those names (an empty record means the user
    ///   turned everything off on purpose, so nothing is restored);
    /// - no record (plug-ins lost after an app update, or injected by an older build): all of them.
    /// Plug-ins already in the bundle (including bundle-only ones) are skipped.
    static func pendingRestoreURLs(for app: App) -> [URL] {
        let persisted = InjectorV3.main.persistedAssetURLs(bid: app.bid)
        guard !persisted.isEmpty else { return [] }
        let candidates: [URL]
        if InjectorV3.hasLastEnabledRecord(bid: app.bid) {
            let names = Set(InjectorV3.lastEnabledPlugInNames(bid: app.bid))
            candidates = persisted.filter { names.contains($0.lastPathComponent) }
        } else {
            candidates = persisted
        }
        guard !candidates.isEmpty else { return [] }
        let enabledNames = Set(InjectorV3.main.injectedAssetURLsInBundle(app.url).map(\.lastPathComponent))
        return candidates.filter { !enabledNames.contains($0.lastPathComponent) }
    }

    private static func configuredInjector(for app: App) throws -> InjectorV3 {
        let injector = try InjectorV3(app.url)
        if injector.appID.isEmpty {
            injector.appID = app.bid
        }
        if injector.teamID.isEmpty {
            injector.teamID = app.teamID
        }
        let defaults = UserDefaults.standard
        injector.useWeakReference = defaults.object(forKey: "UseWeakReference-\(app.bid)") as? Bool ?? true
        injector.preferMainExecutable = defaults.object(forKey: "PreferMainExecutable-\(app.bid)") as? Bool ?? false
        injector.useFrameworkEnumerationFallback = defaults.object(forKey: "UseFrameworkEnumerationFallback-\(app.bid)") as? Bool ?? true
        if let raw = defaults.string(forKey: "InjectStrategy-\(app.bid)"),
           let strategy = InjectorV3.Strategy(rawValue: raw)
        {
            injector.injectStrategy = strategy
        } else {
            injector.injectStrategy = .lexicographic
        }
        return injector
    }

    /// Turns every plug-in in every app off (keeping them for restore) or back on.
    /// Runs off the main thread; `completion` gets the names of apps that failed, on main.
    func setGlobalInjection(_ isOn: Bool, completion: @escaping (_ processed: Int, _ failedAppNames: [String]) -> Void) {
        let apps = appsWithPlugIns
        DispatchQueue.global(qos: .userInitiated).async {
            var processed = 0
            var failed = [String]()

            for app in apps {
                do {
                    if isOn {
                        let urls = Self.pendingRestoreURLs(for: app)
                        guard !urls.isEmpty else { continue }
                        let injector = try Self.configuredInjector(for: app)
                        try injector.injectUsingStoredHosts(urls, shouldPersist: false)
                        processed += 1
                    } else {
                        let enabledNames = InjectorV3.main.injectedAssetURLsInBundle(app.url).map(\.lastPathComponent)
                        guard !enabledNames.isEmpty else { continue }
                        InjectorV3.replaceLastEnabledPlugInNames(enabledNames, bid: app.bid)
                        let injector = try Self.configuredInjector(for: app)
                        try injector.ejectAll(shouldDesist: false)
                        processed += 1
                    }
                } catch {
                    DDLogError("Global injection \(isOn ? "restore" : "disable") failed for \(app.bid): \(error)", ddlog: InjectorV3.main.logger)
                    failed.append(app.name)
                }
            }

            DispatchQueue.main.async {
                apps.forEach { $0.reload() }
                completion(processed, failed)
            }
        }
    }
}
