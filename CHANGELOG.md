# Changelog

## 4.4.3 Build 271 (2026-12-13)

修复搜索框的清除按钮点了没反应：按钮点击区扩大到 44pt，并在清空前先结束输入法的未上屏文字，第三方中文键盘下也能一次清空。

------

## 4.4.3 Build 271 (2026-12-13) [EN]

Fixed the search bar's clear button not responding: its hit area is now 44pt, and any uncommitted IME text is ended before clearing, so one tap clears the field with third-party Chinese keyboards too.

------

## 4.4.3 Build 270 (2026-12-12)

修复停在注入完成页时再拷贝一个插件进来，会不停重复注入：现在先关掉当前选择页，再为新文件打开一个新的；同一个注入页无论出现几次只注入一次。

------

## 4.4.3 Build 270 (2026-12-12) [EN]

Fixed endless re-injection when another plug-in was sent in while the "Completed" page was showing: the current selector sheet now closes before the new file opens a fresh one, and an inject page injects only once however often it reappears.

------

## 4.4.3 Build 269 (2026-12-12)

冷启动拷贝插件后弹出选择页更快：不再固定等 0.6 秒，改为界面一就绪立即弹出（通常 0.1 秒内）；万一被系统吞掉会自动再弹一次。

------

## 4.4.3 Build 269 (2026-12-12) [EN]

The selector sheet now appears faster after a cold-launch "Copy to / Open in": instead of a fixed 0.6s wait it opens as soon as the window is active (usually within 0.1s), and re-presents once if the system drops it.

------

## 4.4.3 Build 268 (2026-12-12)

修复冷启动时“拷贝到 / 用 TrollFools 打开”插件会停在主页、要再拷贝一次才进入注入：启动瞬间弹出的选择页会被系统丢掉。现在先暂存收到的文件，等界面就绪后再弹出（显示免责声明时收到的文件也不会丢）。

------

## 4.4.3 Build 268 (2026-12-12) [EN]

Fixed cold-launch "Copy to / Open in TrollFools" stopping on the app list until the file was sent a second time: the selector sheet set during the first layout was dropped. The opened file is now held until the window is ready (also when the disclaimer is showing).

------

## 4.4.3 Build 267 (2026-12-12)

- 新增插件目标解析：用 TrollFools 打开 deb / zip / dylib 时，后台读取其中的过滤 plist（Filter.Bundles / Executables），列表顶部显示“插件目标应用”；只有一个目标时自动进入它的注入页（高级选项里可关闭）。
- 长按应用卡片的预览不再带出整行底色和直角（iOS 15 / 16+）。

------

## 4.4.3 Build 267 (2026-12-12) [EN]

- Plug-in target engine: opening a deb / zip / dylib reads its filter plist (Filter.Bundles / Executables) in the background and pins "Plug-in Target Apps" at the top; a single target opens its inject page automatically (toggle in Advanced Settings).
- The long-press preview of an app card no longer shows the row background or square corners (iOS 15 / 16+).

------

## 4.4.3 Build 266 (2026-12-12)

修复从其他应用“用 TrollFools 打开”插件后，注入中途弹回应用列表：弹出的选择页每次主列表刷新都会被重建，注入一改应用包就触发刷新。现在选择页的数据只建一次。

------

## 4.4.3 Build 266 (2026-12-12) [EN]

Fixed "Open in TrollFools" injections bouncing back to the app list mid-way: the selector sheet rebuilt its model on every main-list refresh, which injection itself triggers. The sheet now keeps one model.

------

## 4.4.3 Build 265 (2026-12-12)

修复目标应用正在运行时注入会弹回列表：注入会结束该应用，系统随之通知应用列表变化，列表整体刷新把页面顶回去了。现在进入应用页面期间推迟刷新，回到列表再更新。

------

## 4.4.3 Build 265 (2026-12-12) [EN]

Fixed injecting into a running app bouncing back to the list: killing the app made LaunchServices post a change and the list rebuilt under the open page. The list now waits until you are back on it before refreshing.

------

## 4.4.3 Build 264 (2026-12-12)

修复选好插件后注入页偶尔自动弹回、要注入两次才成功的问题。

------

## 4.4.3 Build 264 (2026-12-12) [EN]

Fixed the inject page sometimes popping straight back after picking plug-ins, which made you inject twice.

------

## 4.4.3 Build 263 (2026-12-12)

分段切换改回 0.2 秒整体淡入淡出，卡片不再飞来飞去；版本号升到 4.4.3。

------

## 4.4.3 Build 263 (2026-12-12) [EN]

Scope switching is back to a 0.2s cross-dissolve, so cards no longer fly around; version bumped to 4.4.3.

------

## 4.4.2 Build 262 (2026-12-12)

分段栏、提示文案和第一个分组标题合成一个整体，去掉中间的大段空白；切换分段时提示文案不再闪。

------

## 4.4.2 Build 262 (2026-12-12) [EN]

The scope bar, its note and the first section title now sit together with no blank band between them; the note no longer flashes when switching scopes.

------

## 4.4.2 Build 261 (2026-12-12)

去掉应用列表顶部“另有 N 个不支持的应用”下方的大块留白；注入目标和注入策略的选择页改成圆角卡片；分段切换恢复原版动画。

------

## 4.4.2 Build 261 (2026-12-12) [EN]

Removed the large blank band under the unsupported-apps note; the inject target and strategy pickers now open card-style pages with rounded corners; scope switching uses the original animation again.

------

## 4.4.2 Build 260 (2026-11-29)

左右滑动切换顶部分段时，高亮和列表会更快跟上。

------

## 4.4.2 Build 260 (2026-11-29) [EN]

Switching the top scope bar with a horizontal swipe updates the highlight and the list sooner.

------

## 4.3 Build 253 (2026-04-23)

修复与 MachOKit 有关的一处断言崩溃。

------

## 4.3 Build 253 (2026-04-23) [EN]

Fixed an assertion crash related to MachOKit.

------

## 4.3 Build 246 (2026-04-16)

修复二次注入时可能误选已注入动态库作为目标 Mach-O 的问题。

### 修复

- 注入目标选取：修复追加注入时，上次注入的动态库可能被误选为注入目标的问题。  
  新增三层防御：从注入前备份读取原始 Load Commands 以还原真实依赖链；枚举阶段跳过 `.troll-fools.bak` 备份文件；通过备份差分精确识别并排除已注入的动态库。

------

## 4.3 Build 246 (2026-04-16) [EN]

Fixed an issue where re-injection could incorrectly select a previously-injected dylib as the target Mach-O.

### Fixed

- Target selection: Fixed re-injection potentially picking a previously-injected dylib as the injection target.  
  Added three-layer defense: read original load commands from pre-injection backup to restore the true dependency chain; skip `.troll-fools.bak` backup files during enumeration; use backup-diff to precisely identify and exclude previously-injected dylibs.

------

## 4.3 (2026-04-13)

本次版本聚焦于“动态加载框架兼容性”和“页面说明可理解性”，并包含插件管理流程调整与资源清理。

### 修复

- 注入兼容性：修复部分 Unity/运行时 `dlopen` 场景下无法命中可注入目标的问题。  
  当主程序静态链接交集为空时，改为回退扫描 `Frameworks/` 中可用 Mach-O（含一级目录下 `.dylib`）。
- 插件管理：调整“移除插件”流程，区分已启用与已禁用插件：  
  已启用插件执行卸载；已禁用插件执行标记清理，降低批量处理风险。

### 新增

- 高级选项：新增“启用兼容模式回退”开关（默认开启），可控制是否在无静态链接命中时启用回退候选。
- 结果页提示：当本次注入通过兼容模式完成时，在“已完成”下方显示额外提示。

### 优化

- 候选筛选：回退候选新增过滤，排除 `libswift*` 与已忽略注入相关动态库/框架，并统一大小写处理。
- 诊断日志：增强 Mach-O 扫描日志，输出候选数量、文件大小、加密/不可读统计与最终选择结果，便于定位“无可用目标”问题。
- 设置说明：优化高级选项页面结构与说明文案，减少非技术用户理解成本。
- 广告与资源：移除内置广告位 `Letterpress` 及相关本地化词条/图标资源；更新营销图素材。

### 本地化

- 更新 `en/zh-Hans/it/vi` 词条，补充兼容模式与设置说明相关文案，并清理移除条目对应文案。

------

## 4.3 (2026-04-13) [EN]

This release focuses on dynamic-framework injection compatibility and clearer user guidance, plus plugin-management flow adjustments and resource cleanup.

### Fixed

- Injection compatibility: Fixed cases (notably Unity/runtime `dlopen` flows) where no injectable target could be selected.  
  When the static-link intersection is empty, TrollFools now falls back to scanning eligible Mach-O files under `Frameworks/` (including top-level `.dylib`).
- Plugin management: Updated plugin removal flow to handle enabled vs disabled plugins separately:  
  enabled plugins are ejected, while disabled plugins are cleaned via desist/marker path handling.

### Added

- Advanced Settings: Added **Enable Compatibility Fallback** (default ON) to control fallback candidate behavior when no static-link match is found.
- Result-page notice: Added a subtitle under **Completed** when injection succeeds through compatibility fallback.

### Improved

- Candidate filtering: Fallback candidates now exclude `libswift*` and ignored injection-related dylib/framework names, with consistent case-insensitive handling.
- Diagnostics: Expanded Mach-O scan logs with candidate counts, file sizes, encrypted/unreadable stats, and final target selection.
- Settings clarity: Refined Advanced Settings layout and explanatory copy for better non-technical readability.
- Ads/assets: Removed built-in `Letterpress` ad entry and related localization/icon assets; refreshed marketing artwork.

### Localization

- Updated `en/zh-Hans/it/vi` strings for compatibility-fallback and settings guidance, and removed strings for deleted entries.
