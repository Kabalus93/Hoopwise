import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

/// Which Settings tab to open on (Help ▸ Set Up Claude Desktop… opens Claude).
enum MacSettingsTab: String, Hashable {
    case general, profile, notifications, coaching, controls, claude, sync, about
    @MainActor static var requested: MacSettingsTab?
}

/// Hoopsidian ▸ Settings… (⌘,) — the standard tabbed Settings window
/// (SPEC.md §4.16). Every row writes what the iPhone and iPad settings write.
struct MacSettings: View {
    @State private var tab: MacSettingsTab = MacSettingsTab.requested ?? .general

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings()
                .tabItem { Label(tr("General", "通用"), systemImage: "gearshape") }
                .tag(MacSettingsTab.general)
            ProfileSettings()
                .tabItem { Label(tr("Profile", "个人资料"), systemImage: "person.crop.circle") }
                .tag(MacSettingsTab.profile)
            NotificationSettings()
                .tabItem { Label(tr("Notifications", "通知"), systemImage: "bell") }
                .tag(MacSettingsTab.notifications)
            CoachingSettings()
                .tabItem { Label(tr("Coaching", "执教"), systemImage: "figure.basketball") }
                .tag(MacSettingsTab.coaching)
            FilmControlSettings()
                .tabItem { Label(tr("Keyboard & Mouse", "键盘与鼠标"), systemImage: "keyboard") }
                .tag(MacSettingsTab.controls)
            ClaudeSettings()
                .tabItem { Label(tr("AI","AI 助手"), systemImage: "sparkles") }
                .tag(MacSettingsTab.claude)
            SyncSettings()
                .tabItem { Label(tr("Sync & Data", "同步与数据"), systemImage: "icloud") }
                .tag(MacSettingsTab.sync)
            AboutSettings()
                .tabItem { Label(tr("About", "关于"), systemImage: "info.circle") }
                .tag(MacSettingsTab.about)
        }
        .frame(width: 560)
        .onAppear {
            if let wanted = MacSettingsTab.requested { tab = wanted; MacSettingsTab.requested = nil }
        }
    }
}

// MARK: - General

struct GeneralSettings: View {
    @EnvironmentObject private var data: DataManager
    @EnvironmentObject private var language: LocalizationManager
    @State private var settings: AppSettings = .default
    @AppStorage(MacTextSize.key) private var textSize = MacTextSize.standard.rawValue
    @AppStorage(ProfileBackgroundRemoval.enabledKey) private var removePhotoBackgrounds = true
    @State private var spotlightOn = SpotlightIndex.isEnabled
    @State private var playTheme = PlayThemeStore.shared.theme
    @State private var areaChoices: [AreaLanguage.Area: AreaLanguage.Choice] = [:]

    private var zh: Bool { language.currentLanguage == .chinese }

    var body: some View {
        Form {
            Section {
                Picker(tr("Language", "语言"), selection: Binding(
                    get: { language.currentLanguage },
                    set: { new in
                        LocalizationManager.shared.setLanguage(new)
                        settings.language = new.rawValue
                        data.updateAppSettings(settings)
                    })) {
                    Text("English").tag(AppLanguage.english)
                    Text("中文").tag(AppLanguage.chinese)
                    Text("Español").tag(AppLanguage.spanish)
                }
                Picker(tr("Text size", "文字大小"), selection: $textSize) {
                    ForEach(MacTextSize.allCases) { Text($0.title).tag($0.rawValue) }
                }
            } footer: {
                Text(tr("Text size changes the type in pages and documents; menus and the sidebar follow the system.",
                        "文字大小改变页面和文档中的文字；菜单和侧边栏跟随系统。"))
            }

            Section(tr("Languages by area", "分区语言")) {
                ForEach(AreaLanguage.Area.allCases) { area in
                    Picker(area.title(chinese: zh), selection: Binding(
                        get: { areaChoices[area] ?? AreaLanguage.choice(for: area) },
                        set: { choice in
                            AreaLanguage.set(choice, for: area)
                            areaChoices[area] = choice
                        })) {
                        ForEach(AreaLanguage.Choice.allCases) { Text($0.title(chinese: zh)).tag($0) }
                    }
                }
            }

            Section {
                Picker(tr("Currency", "货币"), selection: Binding(
                    get: { settings.currency },
                    set: { settings.currency = $0; data.updateAppSettings(settings) })) {
                    ForEach(CurrencyType.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Picker(tr("Play drawing style", "战术画法"), selection: Binding(
                    get: { playTheme },
                    set: { playTheme = $0; PlayThemeStore.shared.theme = $0 })) {
                    ForEach(PlayTheme.allCases) { Text(verbatim: jp($0.label)).tag($0) }
                }
                Toggle(tr("Remove photo backgrounds", "去除照片背景"), isOn: $removePhotoBackgrounds)
                Toggle(tr("Show in Spotlight & Siri", "在聚焦搜索和 Siri 中显示"), isOn: Binding(
                    get: { spotlightOn },
                    set: { on in spotlightOn = on; SpotlightIndex.setEnabled(on, dataManager: data) }))
            } footer: {
                Text(tr("Spotlight & Siri: athletes, classes, sessions, plays, drills and the glossary can be found from this Mac's search. Kept on this Mac only; never guardian contacts, money or medical notes. Turning it off clears it.",
                        "在聚焦搜索和 Siri 中显示：学员、训练班、课程、战术、训练和术语可在本机搜索中找到。只保存在本机，不包含家长联系方式、金额或健康备注。关闭后清除。"))
            }
        }
        .formStyle(.grouped)
        .onAppear { settings = data.appSettings }
    }
}

// MARK: - Notifications

struct NotificationSettings: View {
    @EnvironmentObject private var data: DataManager
    @State private var settings: AppSettings = .default
    @State private var calendarOn = UserDefaults.standard.bool(forKey: CalendarSync.enabledKey)
    @State private var calendarMessage: String?
    @State private var permissionDenied = false

    var body: some View {
        Form {
            Section {
                Toggle(tr("Notifications", "通知"), isOn: Binding(
                    get: { settings.notificationsEnabled },
                    set: { on in
                        if on { requestPermission() } else { save { $0.notificationsEnabled = false } }
                    }))
                Toggle(tr("Session reminders", "课程提醒"), isOn: Binding(
                    get: { settings.sessionReminders },
                    set: { on in
                        save { $0.sessionReminders = on }
                        if on && settings.notificationsEnabled {
                            SessionReminderScheduler.schedule(sessions: data.sessionEvents, minutesBefore: settings.reminderMinutesBefore)
                        } else {
                            SessionReminderScheduler.cancel()
                        }
                    }))
                if settings.sessionReminders {
                    Stepper(value: Binding(get: { settings.reminderMinutesBefore },
                                           set: { v in save { $0.reminderMinutesBefore = v } }),
                            in: 5...120, step: 5) {
                        LabeledContent(tr("Remind me", "提前"),
                                       value: "\(settings.reminderMinutesBefore) " + tr("min before", "分钟"))
                    }
                }
            }
            Section {
                Toggle(tr("Add sessions to Calendar", "同步到日历"), isOn: Binding(
                    get: { calendarOn }, set: { setCalendar($0) }))
                    .disabled(Self.isDevCopy)
            } footer: {
                Text(Self.isDevCopy ? tr("Not in the development copy — it would write into your real Calendar.", "开发版不可用 — 会写入你真实的日历。")
                     : calendarMessage ?? tr("Adds a Hoopsidian calendar to the Calendar app with your sessions from the last 7 days to the next 60. It updates when a session moves or is cancelled.",
                                           "在「日历」App 中新建 Hoopsidian 日历，显示前 7 天到之后 60 天的课程；课程改动或取消时自动更新。"))
            }
        }
        .formStyle(.grouped)
        .onAppear { settings = data.appSettings }
        .alert(tr("Notifications are off for Hoopsidian", "Hoopsidian 的通知已关闭"), isPresented: $permissionDenied) {
            Button(tr("Open System Settings", "打开系统设置")) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            }
            Button(tr("Cancel", "取消"), role: .cancel) {}
        } message: {
            Text(tr("Allow notifications for Hoopsidian in System Settings ▸ Notifications.",
                    "请在 系统设置 ▸ 通知 中允许 Hoopsidian 发送通知。"))
        }
    }

    private func save(_ change: (inout AppSettings) -> Void) {
        change(&settings)
        data.updateAppSettings(settings)
    }

    private func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
            DispatchQueue.main.async {
                save { $0.notificationsEnabled = granted }
                if !granted { permissionDenied = true }
            }
        }
    }

    /// The development copy shares the coach's real Calendar: it never writes there.
    static var isDevCopy: Bool {
        #if HOOPWISE_MACDEV
        true
        #else
        false
        #endif
    }

    private func setCalendar(_ on: Bool) {
        calendarMessage = nil
        if on {
            Task { @MainActor in
                if await CalendarSync.requestAccess() {
                    UserDefaults.standard.set(true, forKey: CalendarSync.enabledKey)
                    calendarOn = true
                    CalendarSync.syncNow(dataManager: data)
                } else {
                    calendarOn = false
                    calendarMessage = tr("Calendar access is off. Allow Full Access in System Settings ▸ Privacy & Security ▸ Calendars.",
                                         "没有日历权限。请在 系统设置 ▸ 隐私与安全性 ▸ 日历 中选择「完全访问」。")
                }
            }
        } else {
            UserDefaults.standard.set(false, forKey: CalendarSync.enabledKey)
            calendarOn = false
            CalendarSync.removeCalendar()
        }
    }
}

// MARK: - Claude

struct ClaudeSettings: View {
    @EnvironmentObject private var data: DataManager
    @State private var connectorOn = ConnectorSetup.isEnabled
    @State private var askingConsent = false
    @State private var savingBridge = false
    @State private var bridgeSaved = false
    @State private var setupCopied = false

    var body: some View {
        Form {
            DrillAISettings()
            Section {
                Toggle(tr("Let Claude Desktop use Hoopsidian", "允许 Claude Desktop 使用 Hoopsidian"), isOn: Binding(
                    get: { connectorOn },
                    set: { on in if on { askingConsent = true } else { setConnector(false) } }))
                if connectorOn {
                    Button(bridgeSaved ? tr("Bridge saved", "已保存连接脚本") : tr("Save the Bridge…", "保存连接脚本…")) {
                        savingBridge = true
                    }
                    Button(setupCopied ? tr("Copied", "已复制") : tr("Copy Setup for Claude Desktop", "复制 Claude Desktop 设置")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(ConnectorSetup.claudeDesktopConfig(), forType: .string)
                        setupCopied = true
                    }
                }
            } header: {
                Text("Claude Desktop")
            } footer: {
                Text(tr("When on, Claude Desktop on this Mac can read athletes' names, sessions, attendance and plans, and make changes you approve — including deleting sessions and plays. Athlete records, contracts and payments are never deleted. What Claude reads is sent to Anthropic under their terms. The setup contains this Mac's access key — don't share it.",
                        "开启后，本机上的 Claude Desktop 可以查看学员姓名、课程、考勤和训练计划，并在你同意后进行修改，包括删除课程和战术；学员档案、合同和付款永远不会被删除。数据会按 Anthropic 的条款发送给 Claude。设置里含有访问密钥，请勿分享。"))
            }

        }
        .formStyle(.grouped)
        .frame(height:520)
        .alert(tr("Let Claude Desktop in?", "允许 Claude Desktop 访问？"), isPresented: $askingConsent) {
            Button(tr("Allow", "允许")) { setConnector(true) }
            Button(tr("Cancel", "取消"), role: .cancel) {}
        } message: {
            Text(tr("Claude Desktop will be able to read athletes' names, sessions, attendance and plans, and what it reads is sent to Anthropic. Claude asks before every change. You can switch this off at any time.",
                    "Claude Desktop 将能读取学员姓名、课程、考勤和训练计划，这些内容会发送给 Anthropic。每次修改前 Claude 都会征求你的同意。你可以随时关闭。"))
        }
        .fileExporter(isPresented: $savingBridge, document: ConnectorBridgeDocument(),
                      contentType: .pythonScript, defaultFilename: ConnectorBridgeScript.fileName) { result in
            if case .success(let url) = result {
                UserDefaults.standard.set(url.path, forKey: ConnectorSetup.savedBridgeKey)
                bridgeSaved = true
                setupCopied = false
            }
        }
    }

    private func setConnector(_ on: Bool) {
        ConnectorSetup.isEnabled = on
        connectorOn = on
        if on { ConnectorServer.shared.start(dataManager: data) } else { ConnectorServer.shared.stop() }
    }
}

// MARK: - Sync & Data

struct SyncSettings: View {
    @EnvironmentObject private var data: DataManager
    @ObservedObject private var sync = CloudSyncMonitor.shared
    @State private var reloading = false
    @State private var makingBackup = false
    @State private var backupDocument: DataBackupDocument?
    @State private var backupName = ""
    @State private var savingBackup = false
    @State private var choosingBackup = false
    @State private var pendingBackup: (data: Data, manifest: DataBackup.Manifest)?
    @State private var backupError: String?
    @State private var showingChargeAudit = false
    @State private var showingClips = false

    var body: some View {
        Form {
            Section {
                #if HOOPWISE_MACDEV
                LabeledContent("iCloud", value: tr("Off — development copy", "已关闭 — 开发副本"))
                #else
                LabeledContent("iCloud", value: sync.accountStatusLabel)
                #endif
                LabeledContent(tr("Last synced", "上次同步"), value: sync.lastSyncLabel)
                if let error = sync.lastErrorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                Button {
                    reloading = true
                    Task { await data.refreshAllCaches(); reloading = false }
                } label: {
                    HStack {
                        Text(tr("Reload Data", "重新载入数据"))
                        if reloading { ProgressView().controlSize(.small) }
                    }
                }
                .disabled(reloading)
            } header: {
                Text(tr("Sync", "同步"))
            } footer: {
                Text(tr("Data syncs with iCloud automatically; there is nothing to trigger by hand. Reload Data only refreshes what is already on this Mac.",
                        "数据通过 iCloud 自动同步，无需手动触发。「重新载入数据」仅刷新本机上已有的数据。"))
            }

            Section {
                Button(tr("Clip Storage & Sync…", "片段存储与同步…")) { showingClips = true }
                    .sheet(isPresented: $showingClips) {
                        ClipStorageView().environmentObject(data)
                    }
            }

            Section(tr("Backup", "备份")) {
                Button {
                    backupError = nil
                    makingBackup = true
                    Task { @MainActor in
                        defer { makingBackup = false }
                        do {
                            let made = try DataBackup.makeArchive()
                            backupDocument = DataBackupDocument(data: made.data)
                            backupName = DataBackup.fileName(for: made.manifest.createdAt)
                            savingBackup = true
                        } catch { backupError = error.localizedDescription }
                    }
                } label: {
                    HStack {
                        Text(tr("Export a Full Backup…", "导出完整备份…"))
                        if makingBackup { ProgressView().controlSize(.small) }
                    }
                }
                .disabled(makingBackup)
                Button(tr("Restore from a Backup…", "从备份恢复…")) { backupError = nil; choosingBackup = true }
                Button(tr("Check for Charges Made in Error…", "检查可能多扣的课时…")) { showingChargeAudit = true }
                if let backupError {
                    Label(backupError, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                if let report = DataBackup.lastRestoreReport {
                    Label(report.ok
                          ? tr("Restored from a backup · ", "已从备份恢复 · ") + report.date.formatted(date: .abbreviated, time: .shortened)
                          : tr("The restore failed: ", "恢复失败：") + (report.error ?? "\(report.mismatches)"),
                          systemImage: report.ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(report.ok ? Color.green : Color.orange)
                }
            }
        }
        .formStyle(.grouped)
        .task { await sync.refreshAccountStatus() }
        .fileExporter(isPresented: $savingBackup, document: backupDocument, contentType: .zip,
                      defaultFilename: backupName) { result in
            if case .failure(let error) = result { backupError = error.localizedDescription }
        }
        .fileImporter(isPresented: $choosingBackup, allowedContentTypes: [.zip]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let raw = try Data(contentsOf: url)
                pendingBackup = (raw, try DataBackup.manifest(of: raw))
            } catch { backupError = error.localizedDescription }
        }
        .confirmationDialog(tr("Restore from this backup?", "从这个备份恢复？"),
                            isPresented: Binding(get: { pendingBackup != nil }, set: { if !$0 { pendingBackup = nil } }),
                            titleVisibility: .visible) {
            Button(tr("Restore and Quit Hoopsidian", "恢复并退出 Hoopsidian"), role: .destructive) {
                guard let pending = pendingBackup else { return }
                do { try DataBackup.stageRestore(pending.data); NSApp.terminate(nil) }
                catch { backupError = error.localizedDescription }
            }
            Button(tr("Cancel", "取消"), role: .cancel) { pendingBackup = nil }
        } message: {
            if let m = pendingBackup?.manifest {
                Text(tr("Backed up \(m.createdAt.formatted(date: .abbreviated, time: .shortened)): \(m.count("SDStudent")) athletes · \(m.count("SDSessionEvent")) sessions · \(m.count("SDContract")) contracts. Each record in the backup replaces the same record here; records added since are kept, records deleted since come back. Hoopsidian will quit; open it again to restore.",
                        "备份于 \(m.createdAt.formatted(date: .abbreviated, time: .shortened))：\(m.count("SDStudent")) 名学员 · \(m.count("SDSessionEvent")) 节课 · \(m.count("SDContract")) 份合同。备份中的每条记录会替换这里同一条记录；之后新增的保留，之后删除的会回来。Hoopsidian 会退出——再次打开即开始恢复。"))
            }
        }
        .sheet(isPresented: $showingChargeAudit) { MacChargeAudit() }
    }
}

/// Settings ▸ Sync & Data ▸ Check for Charges Made in Error: READ-ONLY, the
/// same list the phone shows (ChargeAudit). Refunds are made on the contract.
struct MacChargeAudit: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let found = ChargeAudit.suspects(sessions: data.sessionEvents, students: data.students,
                                         contracts: data.contracts)
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("Possible Charges in Error", "可能多扣的课时")).font(.mac(.title2)).padding()
            List {
                Section {
                    if found.isEmpty {
                        Text(tr("Nothing found.", "没有找到。")).foregroundStyle(.secondary)
                    }
                    ForEach(found) { s in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(data.students.first { $0.id == s.studentId }?.primaryDisplayName ?? "—")
                                .font(.mac(.headline))
                            Text(s.sessionStart.formatted(date: .abbreviated, time: .shortened) + " · "
                                 + tr("contract \(s.contractNumber)", "合同 \(s.contractNumber)"))
                                .font(.mac(.caption)).foregroundStyle(.secondary)
                            Text(s.reason == .beforeRecord
                                 ? tr("Charged as absent at a session held before their record was created", "缺勤扣课，但这节课在建档之前")
                                 : tr("One of the absences charged before they first came to this class", "在这个班第一次到场之前的连续缺勤扣课"))
                                .font(.mac(.caption))
                        }
                    }
                } footer: {
                    Text(tr("A list only — nothing is changed. Refund on the athlete's contract. Cannot be found: a refund that was later undone, or an athlete Claude added and nobody marked.",
                            "只列出，不做任何修改。退回请在学员的合同里操作。无法找到：之后被撤销的退回，以及 Claude 加入后未点名的情况。"))
                }
            }
            HStack { Spacer(); Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction) }.padding()
        }
        .frame(width: 520, height: 460)
    }
}

// MARK: - About

struct AboutSettings: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return "\(short) (\(build))"
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hoopsidian").font(.mac(.headline))
                        Text(tr("Basketball Training Manager", "篮球训练管理系统")).font(.mac(.caption)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(version).font(.mac(.caption)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            Section {
                Link(tr("Help", "帮助"), destination: URL(string: "https://support.apple.com")!)
                Link(tr("Privacy", "隐私"), destination: URL(string: "https://www.apple.com/legal/privacy")!)
                Link(tr("Terms", "条款"), destination: URL(string: "https://www.apple.com/legal/internet-services/terms")!)
            }
        }
        .formStyle(.grouped)
    }
}

private struct DrillAISettings: View {
    @EnvironmentObject private var data: DataManager
    @ObservedObject private var queue = DrillTranslationQueue.shared
    @State private var provider = DrillProvider.current
    @State private var model = DrillProvider.current.model
    @State private var hasKey = DrillProvider.current.key != nil
    @State private var draft = ""
    @State private var editing = false
    @State private var keyError = false
    @State private var enabled = UserDefaults.standard.bool(forKey:DrillProvider.autoKey)

    private func enable(_ value:Bool) {
        enabled = value
        UserDefaults.standard.set(value,forKey:DrillProvider.autoKey)
        queue.reset(data)
    }

    var body: some View {
        Section {
            Picker(tr("Provider","服务商"),selection:$provider) {
                ForEach(DrillProvider.allCases,id:\.rawValue) { Text($0.rawValue).tag($0) }
            }
            .onChange(of:provider) { _, value in
                enable(false)
                UserDefaults.standard.set(value.rawValue,forKey:DrillProvider.providerKey)
                draft = ""
                editing = false
                keyError = false
                model = value.model
                hasKey = value.key != nil
            }
            HStack {
                TextField(tr("Model ID","模型 ID"),text:$model)
                Button(tr("Apply","应用")) {
                    UserDefaults.standard.set(model.trimmingCharacters(in:.whitespacesAndNewlines),forKey:provider.modelKey)
                    model = provider.model
                    queue.reset(data)
                }.disabled(model == provider.model || model.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }
            if hasKey && !editing {
                LabeledContent(tr("API key","API 密钥")) {
                    Button(tr("Change","更换")) { editing = true }
                    Button(tr("Remove","移除"),role:.destructive) {
                        enable(false)
                        keyError = !provider.remove()
                        hasKey = provider.key != nil
                    }
                }
            } else {
                SecureField(provider.rawValue + " API key",text:$draft)
                HStack {
                    Spacer()
                    if hasKey { Button(tr("Cancel","取消")) { draft = ""; editing = false } }
                    Button(tr("Save to Keychain","保存到钥匙串")) {
                        keyError = !provider.save(draft)
                        if !keyError {
                            draft = ""
                            hasKey = true
                            editing = false
                            queue.reset(data)
                        }
                    }.disabled(draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
            if keyError { Text(tr("Keychain update failed.","钥匙串更新失败。")).foregroundStyle(.red) }
        } header: {
            Text(tr("Drill assistant","训练助手"))
        } footer: {
            Text(tr("Return in drill search sends your query and drill catalogue to the selected provider. Return in the drill form sends the drill details to draft steps. Keys stay in this Mac’s Keychain.",
                    "搜索时按回车会将搜索词和训练目录发送给所选服务商。新建训练时按回车会发送训练信息以生成步骤。密钥仅保存在本机钥匙串中。"))
        }
        Section {
            Toggle(tr("Auto-translate drills into Simplified Chinese","自动翻译为简体中文"),
                   isOn:Binding(get:{enabled},set:enable)).disabled(!hasKey && !enabled)
            if enabled {
                HStack {
                    if queue.busy { ProgressView().controlSize(.small) }
                    Text(tr("\(queue.completed) translated · \(queue.pending) pending","已翻译 \(queue.completed) 项 · 待处理 \(queue.pending) 项"))
                    Spacer()
                    Button(tr("Retry","重试")) { queue.reset(data) }.disabled(queue.busy)
                }
                if !queue.failure.isEmpty { Text(queue.failure).foregroundStyle(.orange) }
            }
        } header: {
            Text(tr("Chinese translations","中文翻译"))
        } footer: {
            Text(tr("Enabling this sends missing drill text from existing, new and edited drills to \(provider.rawValue). API usage may cost money. Keep personal details out of drill text. Originals are preserved. Translations sync with drills. Switching providers pauses translation.",
                    "开启后，现有、新建和修改的训练中缺少翻译的文字会发送至 \(provider.rawValue)，可能产生 API 费用。请勿在训练文字中填写个人信息。原文保留，译文随训练同步。切换服务商后需重新开启。"))
        }
    }
}
