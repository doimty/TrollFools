//
//  SettingsView.swift
//  TrollFools
//
//  Created by Lessica on 2024/7/28.
//

import SwiftUI

struct SettingsView: View {
    let app: App

    init(_ app: App) {
        self.app = app
        _useWeakReference = AppStorage(wrappedValue: true, "UseWeakReference-\(app.bid)")
        _preferMainExecutable = AppStorage(wrappedValue: false, "PreferMainExecutable-\(app.bid)")
        _useFrameworkEnumerationFallback = AppStorage(wrappedValue: true, "UseFrameworkEnumerationFallback-\(app.bid)")
        _injectStrategy = AppStorage(wrappedValue: .lexicographic, "InjectStrategy-\(app.bid)")
        _useAdvancedInjection = AppStorage(wrappedValue: false, InjectorV3.advancedInjectionStorageKey(for: app.bid))
        _useSmartInjection = AppStorage(wrappedValue: true, InjectorV3.smartInjectionStorageKey(for: app.bid))
    }

    @AppStorage var useWeakReference: Bool
    @AppStorage var preferMainExecutable: Bool
    @AppStorage var useFrameworkEnumerationFallback: Bool
    @AppStorage var injectStrategy: InjectorV3.Strategy
    @AppStorage var useAdvancedInjection: Bool
    @AppStorage var useSmartInjection: Bool
    @AppStorage("isAutoTargetEnabled") private var isAutoTargetEnabled = true

    @StateObject var viewControllerHost = ViewControllerHost()

    var body: some View {
        NavigationView {
            Form {
                Section {
                    Toggle(NSLocalizedString("Advanced Injection", comment: ""), isOn: $useAdvancedInjection)
                        .cardRow(useAdvancedInjection ? .first : .single)
                    if useAdvancedInjection {
                        Toggle(NSLocalizedString("Smart Mode", comment: ""), isOn: $useSmartInjection)
                            .cardRow(.last)
                    }
                } footer: {
                    paddedHeaderFooterText(NSLocalizedString("When enabled, plug-ins default to ProtobufLite. If ProtobufLite3 is present, they default to that instead. Plug-ins that do not need it stay on the main executable. Smart Mode reuses each plug-in’s first choice next time without asking.", comment: ""))
                }

                Section {
                    CardPicker(
                        NSLocalizedString("Injection Strategy", comment: ""),
                        selection: $injectStrategy,
                        options: InjectorV3.Strategy.allCases.map {
                            CardPickerOption(value: $0, title: $0.localizedDescription)
                        }
                    )
                    .cardRow(.single)
                } footer: {
                    paddedHeaderFooterText(NSLocalizedString("Choose how TrollFools tries possible targets. If the plug-in does not work as expected, try another option.", comment: ""))
                }

                Section {
                    Toggle(NSLocalizedString("Enable Compatibility Fallback", comment: ""), isOn: $useFrameworkEnumerationFallback)
                        .cardRow(.single)
                } footer: {
                    paddedHeaderFooterText(NSLocalizedString("If needed, TrollFools will use a compatibility mode to improve success rate. Keeping this on is recommended.", comment: ""))
                }

                Section {
                    Toggle(NSLocalizedString("Prefer Main Executable", comment: ""), isOn: $preferMainExecutable)
                        .cardRow(.single)
                } footer: {
                    paddedHeaderFooterText(NSLocalizedString("Try the app’s main file first. Turn this on when the plug-in does not seem active.", comment: ""))
                }

                Section {
                    Toggle(NSLocalizedString("Use Weak Reference", comment: ""), isOn: $useWeakReference)
                        .cardRow(.single)
                } footer: {
                    paddedHeaderFooterText(NSLocalizedString("Controls whether the app crashes when the plug-in cannot be found. Keeping this on can reduce unexpected crashes in some scenarios, but the plug-in will not work in those cases.", comment: ""))
                }

                Section {
                    Toggle(NSLocalizedString("Auto open plug-in target", comment: ""), isOn: $isAutoTargetEnabled)
                        .cardRow(.single)
                } footer: {
                    paddedHeaderFooterText(NSLocalizedString("Opening a package that targets one app goes straight to its inject page.", comment: ""))
                }
            }
            .navigationTitle(NSLocalizedString("Advanced Settings", comment: ""))
            .navigationBarTitleDisplayMode(.inline)
            .onViewWillAppear {
                viewControllerHost.viewController = $0
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        viewControllerHost.viewController?.dismiss(animated: true)
                    } label: {
                        Text(NSLocalizedString("Done", comment: ""))
                    }
                }
            }
        }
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
