//
//  TrollFoolsApp.swift
//  TrollFools
//
//  Created by Lessica on 2024/7/19.
//

import SwiftUI

/// Holds a file handed to TrollFools ("Open in" / copy to) until the app list can present it.
/// At cold launch the URL arrives before the window can show a sheet, so it waits here.
final class OpenedURLInbox: ObservableObject {
    static let shared = OpenedURLInbox()

    @Published var pendingURL: URL?
}

@main
struct TrollFoolsApp: SwiftUI.App {

    @AppStorage("isDisclaimerHiddenV2")
    var isDisclaimerHidden: Bool = false

    init() {
        try? FileManager.default.removeItem(at: InjectorV3.temporaryRoot)
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if isDisclaimerHidden {
                    AppListView()
                        .environmentObject(AppListModel())
                        .transition(.opacity)
                } else {
                    DisclaimerView(isDisclaimerHidden: $isDisclaimerHidden)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut, value: isDisclaimerHidden)
            .environmentObject(OpenedURLInbox.shared)
            .onOpenURL { url in
                OpenedURLInbox.shared.pendingURL = url
            }
        }
    }
}
