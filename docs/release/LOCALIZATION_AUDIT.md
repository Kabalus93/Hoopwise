# Localization audit — English + 简体中文

29 November 2026, branch `release/app-store-prep`. Read with
[GLOSSARY.md](GLOSSARY.md).

## What you need to know first

1. **How the app is localized did not change.** There is still no String
   Catalog: every string is written inline as `isChinese ? "中文" : "English"`.
   I did not add `zh-Hans.lproj` to the bundle — CLAUDE.md records that doing
   so changes `Locale.current` for the whole app, and that is your decision
   (see "Not done" below). English text is byte-for-byte what it was, so the
   UI tests that find elements by their English labels are unaffected.
2. **Scope.** Three scanners (in `tools/release/`) found the work:
   `l10n_scan.py` — string literals in UI calls with no Chinese beside them;
   `l10n_scan2.py` — prose literals anywhere (enum names, messages);
   `l10n_terms.py` — existing Chinese that uses a term the glossary replaced.
   Code that nothing references (about 190 types, see AUDIT.md) was skipped.
3. **Result.** 438 strings that had no Chinese now have it, and
   116 existing Chinese strings were changed to the glossary's term.
   Every one is in the tables at the end, English beside Chinese, so a
   Chinese speaker can review the lot in one sitting.
4. **I am not a native reviewer.** The Chinese was written to the glossary
   and to the tone of the strings already in the app, but nobody who coaches
   in Chinese has read it. Section "Unsure" lists the ones I would check
   first. Part of the work was done by parallel workers whose own notes were
   lost when the night's usage limit cut them off (see DECISIONS.md 2.6);
   their strings are in the same tables and passed the same build and tests,
   but I did not read each of their translations individually.

## By area

| Area | State |
|---|---|
| First-launch tour | New, both languages, tested (WelcomeTourGateTests checks every step has both). |
| Home, Sessions (calendar, programs list, program page), session page | Translated. The session status pill ("Scheduled", "In Progress"…) and session-type names were English-only in every language; they are now bilingual at the source (`SessionEventStatus.displayName`, `SessionType.displayName`, `SessionGameStatus`, `SessionGameType`, `TrainingFocus`). |
| Add Program / Add Session / Add Phase wizards | Translated (step titles, option descriptions, validation). |
| Athletes list, add/edit athlete, contract sheet, export/import athletes | Translated. |
| Hub → Revenue (the whole page, the private-client card, Schedule Session, Reclassify Contracts) | Was English-only: about 85 strings, now translated. |
| Hub → Organization (venue and age-category forms, roles, court types) | Was largely English-only, now translated. Coach roles and court types showed their stored English raw value; they now go through `localizedName`. |
| Settings (Edit Profile sheet) | Translated. |
| League live scoring (the old screen Home still opens for a league game) | Translated. |
| Sync status and errors (Settings → Sync) | Translated. |
| Class-list import issues | Translated. |
| Home-screen and Lock-Screen widgets | Were English-only by design: the widget process cannot read the app's language. The snapshot the app writes now carries the language (`NextUpSnapshot.language`, optional, older snapshots read as English), and all four widgets, their gallery names, the reason chips and the athlete's name order follow it. |
| Notifications | The banner text was already built in the app's language. The expanded card's one own word ("now" / 现在) followed the PHONE's language; it now follows the language stamped on the notification. |
| Live Activity | Already bilingual. |
| Permission prompts (Info.plist) | Bilingual in one string (English line, Chinese line), because per-language `InfoPlist.strings` needs `zh-Hans.lproj`. The camera text was also corrected: it said "profile photos of students" and the camera also takes the roll-call photo. |
| PDF exports | Parent Guide: glossary fixes (本计划 → 本项目). Statement and agreement are bilingual by design and were not touched. Play sheets, game sheet, progress report, player card take their own language (Languages by Area) and were checked by the scanners only. |
| Plays (Hub → Plays, the editor, the board) | Go through their own table (`jp()` / `JText()`), ported from HoopWise Journal with its Chinese. Not re-audited string by string. |
| Accessibility labels | Those the scanners found are translated (number pad keys, Coach Profile button, bundle rings, stat buttons). Not exhaustively audited with VoiceOver. |

## Unsure — check these first

| Where | English | Chinese | Why |
|---|---|---|---|
| Everywhere | Program | 项目 | The app said 项目 (24 places) and 训练计划 (22). I kept 项目 because 计划 is also the session "Plan". A coach might say 班 or 班级; say so and it is one find-and-replace over the glossary's list. |
| Everywhere | Drill | 训练 | Incumbent (91 places against 练习 21). 练习 is arguably the more exact word for one drill; 训练 also means "training" in general. Kept the majority. |
| Attendance control, tour | Present | 到场 | Was 出席 on the control itself and 到场 in 14 other places, including your roll-call photo band. Unified to 到场. |
| Session page | Attend (tab) | 出勤 | Unchanged; "roll call" as an act is 点名, the record is 出勤. |
| Hub tile, page title | Organization | 机构 | Was 组织 in the Hub and 机构 in the Mac menus. |
| Contract sheet, Hub | Bundle | 课时包 | Was 套餐 / 课包 / 课时包. |
| Team screens | Player | 球员 | Was 队员 in team screens. |
| Revenue | "\(n)-pack used up" | "\(n) 课时包已用完" | "-pack" has no neat Chinese; reads as "the n-session bundle is used up". |
| Revenue | Reclassify contracts… | 重新归类合同… | A maintenance tool with developer-ish wording in English too. |
| Revenue | Top students this month | 本月收入最高的学员 | I read the code as "by revenue"; if it ranks by sessions, change to 本月上课最多的学员. |
| Session statuses | Ready (a game not started) | 待开始 | |
| Session types | Assessment | 评估测试 | Matches the Add Session wizard's 评估测试课. |
| Organization | Courts (count) | 块球场 / 球场数量 | Measure word for courts. |
| Stat buttons (VoiceOver) | Remove one | 减 1 个 | Generic measure word for any stat. |
| Quick Peep / report | Player of the Session | 当堂最佳 vs 本课最佳 | Two wordings exist (Quick Peep and progress report vs session page). Not in the glossary; left as they are. |
| Widgets | Rest day | 今天休息 | |
| Widgets | Cadence | 训练节奏 | Widget name. |
| Widgets | Streak (chip) | 连续到场 | |
| Tour | Roll call is one switch | 点名只用一个开关 | Headline tone. |
| App Store listing | subtitle, promotional text, description | see `listing/zh-Hans/` | Marketing copy: the one place where a native read matters most. |

## Not done, and why

- **Dates: fixed on the app's own screens, not everywhere.** The system
  formats a date in the language of the app BUNDLE, which is English only, so
  a Chinese screen read "Nov 29". The 87 date formats in the views now pass
  the app's language explicitly (`AreaLanguage.appLocale`: Chinese when the
  app is in Chinese, otherwise the phone's own — English behaviour is
  unchanged). Not changed: dates built in services (attention items, some
  notification text, PDFs that take their own language), relative times
  ("7 minutes ago"), and anything SwiftUI formats itself (`Text(date,
  style:)`, date pickers). Those still follow the bundle, i.e. English, until
  `zh-Hans.lproj` exists. Currency and 12/24-hour follow the phone's region.
- **`zh-Hans.lproj` / App Store "Languages".** Without it the App Store page
  lists the app as English only, even though the listing itself can be
  Chinese. Adding it is one folder, and it would also make system controls
  (date pickers, Back, the share sheet, search fields' "Search") Chinese on a
  Chinese phone — a behaviour change CLAUDE.md warns about.
- **Español.** Settings → Language offers it; almost nothing is translated
  (the app has three-language text only for the FEB phase templates). The
  tour offers English and 中文 only. Remove the option or accept it — your
  call (AUDIT.md).
- **Mascot names** (Koalas, Strikers…) and the age-category blurbs are English
  only. Program names are composed from mascot names and stored, so they are
  data, not labels.
- **Default names written into records** ("Phase 1", "Private · <name>",
  sample age categories "Under 8") are stored data and were left.
- **Lexicon content** is English as researched; its chrome is bilingual.
- **Remaining scanner output** (`tools/release/l10n_scan.py`): what is left is
  sample/fixture data used only by previews, the Quick Peep's insights (each
  has its Chinese on the next line, which the scanner cannot see), debug
  reports, and Plays strings that go through `jp()`.

## Proof

Every main screen running in Chinese: `evidence/zh/iphone/` (33 screens,
iPhone 18 Pro) and `evidence/zh/ipad/` (12, iPad Pro 13-inch), captured by
`SAMpUITests/ReleaseScreens` on the fictional demo academy with the app
language set to Chinese and the simulator's region set to China.

What is still English in those screenshots, and why:
- "1 minute ago" on Home's play card — a relative time, formatted by the
  system in the bundle's language.
- "Private · 唐果" — the stored name of a private client's own program.
- "Mikan Drill", "Zone-23", "Box-1", "23 Stack" — proper names of drills and
  plays, as in the library.
- The iPad status bar's date — the system's.

## Re-running the checks

```bash
python3 tools/release/dead_types.py > /dev/null      # writes build/dead-spans.json
python3 tools/release/l10n_scan.py                   # UI literals with no Chinese
python3 tools/release/l10n_terms.py                  # exits 1 if a replaced term is back
python3 tools/release/l10n_diff_report.py 9e88227    # the tables below
```

## Every change

### Strings that had no Chinese (438)

| File | English | Chinese |
|---|---|---|
| `Components/StatPressButton.swift:151` | Remove one | 减 1 个 |
| `Models/BasketballCategory.swift:6` | Size \(rawValue) | \(rawValue) 号球 |
| `Models/MicroCycle.swift:8` | Shooting | 投篮 |
| `Models/MicroCycle.swift:9` | Ball Handling | 控球 |
| `Models/MicroCycle.swift:10` | Passing | 传球 |
| `Models/MicroCycle.swift:11` | Defense | 防守 |
| `Models/MicroCycle.swift:12` | Conditioning | 体能 |
| `Models/MicroCycle.swift:13` | Team Play | 团队配合 |
| `Models/MicroCycle.swift:14` | Game Preparation | 比赛准备 |
| `Models/MicroCycle.swift:15` | Recovery | 恢复 |
| `Models/Session.swift:12` | Warmup | 热身 |
| `Models/Session.swift:13` | Skills | 技术 |
| `Models/Session.swift:14` | Game | 比赛 |
| `Models/Session.swift:67` | Training | 训练 |
| `Models/Session.swift:68` | Scrimmage | 对抗赛 |
| `Models/Session.swift:69` | Game Prep | 赛前准备 |
| `Models/Session.swift:70` | Recovery | 恢复 |
| `Models/Session.swift:71` | Assessment | 评估测试 |
| `Models/Session.swift:72` | Team Practice | 球队训练 |
| `Models/Session.swift:73` | Game | 比赛 |
| `Models/Session.swift:207` | Scheduled | 已排课 |
| `Models/Session.swift:208` | In Progress | 进行中 |
| `Models/Session.swift:209` | Completed | 已完成 |
| `Models/Session.swift:210` | Cancelled | 已取消 |
| `Models/Session.swift:211` | Skipped | 已跳过 |
| `Models/Session.swift:531` | Setup | 设置中 |
| `Models/Session.swift:532` | Ready | 待开始 |
| `Models/Session.swift:533` | In Progress | 进行中 |
| `Models/Session.swift:534` | Paused | 已暂停 |
| `Models/Session.swift:535` | Completed | 已完成 |
| `Models/WidgetSnapshot.swift:254` | Noted | 有笔记 |
| `Models/WidgetSnapshot.swift:255` | Attendance | 出勤 |
| `Models/WidgetSnapshot.swift:256` | Streak | 连续到场 |
| `Models/WidgetSnapshot.swift:257` | Bundle | 课时包 |
| `Services/ClassListImport.swift:163` | \(student) is not under any class | \(student) 不在任何项目下面 |
| `Services/CloudSyncMonitor.swift:61` | Production | 生产环境 |
| `Services/CloudSyncMonitor.swift:190` | iCloud is restricted on this device. | iCloud 在此设备上受限制。 |
| `Services/CloudSyncMonitor.swift:192` | Could not reach iCloud. | 无法连接 iCloud。 |
| `Services/CloudSyncMonitor.swift:194` | iCloud is temporarily unavailable. Reconnecting… | iCloud 暂时不可用，正在重新连接… |
| `Services/CloudSyncMonitor.swift:196` | Could not reach iCloud. | 无法连接 iCloud。 |
| `Services/CloudSyncMonitor.swift:201` | Never | 从未 |
| `Services/CloudSyncMonitor.swift:207` | Signed in | 已登录 |
| `Services/CloudSyncMonitor.swift:208` | No iCloud account | 没有 iCloud 账户 |
| `Services/CloudSyncMonitor.swift:209` | Restricted | 受限制 |
| `Services/CloudSyncMonitor.swift:210` | Unavailable | 不可用 |
| `Services/CloudSyncMonitor.swift:211` | Temporarily unavailable | 暂时不可用 |
| `Services/CloudSyncMonitor.swift:212` | Unavailable | 不可用 |
| `Services/CloudSyncMonitor.swift:221` | Not signed in to iCloud. | 未登录 iCloud。 |
| `Services/CloudSyncMonitor.swift:223` | No network connection to iCloud. | 无法通过网络连接 iCloud。 |
| `Services/CloudSyncMonitor.swift:225` | iCloud storage quota exceeded. | iCloud 储存空间已满。 |
| `Services/CloudSyncMonitor.swift:227` | This managed Apple ID restricts iCloud. | 这个受管理的 Apple ID 限制使用 iCloud。 |
| `Services/CloudSyncMonitor.swift:229` | iCloud permission denied for this container. | 没有访问这个 iCloud 容器的权限。 |
| `Services/DrillFinder.swift:53` | No Anthropic API key is set. | 还没有设置 Anthropic API 密钥。 |
| `Services/DrillFinder.swift:54` | Claude answered \(code): \(message) | Claude 返回了 \(code)：\(message) |
| `Services/DrillFinder.swift:55` | Claude's answer could not be read. | 无法读取 Claude 的回答。 |
| `Views/Coaching/AddPhaseOnboardingView.swift:393` | ^[\(weeks) week](inflect: true) | \(weeks) 周 |
| `Views/Coaching/AddProgramOnboardingView.swift:54` | What kind of program? | 哪种项目？ |
| `Views/Coaching/AddProgramOnboardingView.swift:55` | When does it run? | 什么时候开课？ |
| `Views/Coaching/AddProgramOnboardingView.swift:56` | Which days of the week? | 每周哪几天上课？ |
| `Views/Coaching/AddProgramOnboardingView.swift:57` | What time? | 几点上课？ |
| `Views/Coaching/AddProgramOnboardingView.swift:58` | How long is each session? | 每节课多长时间？ |
| `Views/Coaching/AddProgramOnboardingView.swift:59` | Age group? | 年龄组？ |
| `Views/Coaching/AddProgramOnboardingView.swift:60` | Where will it happen? | 在哪里上课？ |
| `Views/Coaching/AddProgramOnboardingView.swift:61` | Use training phases? | 使用训练阶段？ |
| `Views/Coaching/AddProgramOnboardingView.swift:62` | Add athletes | 添加学员 |
| `Views/Coaching/AddProgramOnboardingView.swift:63` | Ready to create | 准备创建 |
| `Views/Coaching/AddProgramOnboardingView.swift:70` | Pick the format that best fits. | 选择最合适的形式。 |
| `Views/Coaching/AddProgramOnboardingView.swift:71` | Set a start date. Add an end date if it's a fixed-length program. | 设置开始日期。固定期限的项目可以再加上结束日期。 |
| `Views/Coaching/AddProgramOnboardingView.swift:72` | Optional. Leave empty to schedule a session for every day in the date range. | 可选。不选则在日期范围内每天排一节课。 |
| `Views/Coaching/AddProgramOnboardingView.swift:73` | Default start time for every session. | 每节课的默认开始时间。 |
| `Views/Coaching/AddProgramOnboardingView.swift:74` | Most coaches choose 60–90 minutes. | 大多数教练选 60–90 分钟。 |
| `Views/Coaching/AddProgramOnboardingView.swift:75` | Players will be grouped by this age. | 学员会按这个年龄分组。 |
| `Views/Coaching/AddProgramOnboardingView.swift:76` | Choose where sessions happen. | 选择上课的场地。 |
| `Views/Coaching/AddProgramOnboardingView.swift:77` | Phases let you sequence focus areas. You can add them later. | 阶段可以让你按顺序安排训练重点。也可以以后再加。 |
| `Views/Coaching/AddProgramOnboardingView.swift:78` | You can also add athletes after creating. | 创建后也可以再添加学员。 |
| `Views/Coaching/AddProgramOnboardingView.swift:79` | Quick check before we create the program. | 创建项目前快速确认。 |
| `Views/Coaching/AddSessionOnboardingView.swift:56` | What kind of session? | 哪种课程？ |
| `Views/Coaching/AddSessionOnboardingView.swift:57` | When? | 什么时候？ |
| `Views/Coaching/AddSessionOnboardingView.swift:58` | How long? | 多长时间？ |
| `Views/Coaching/AddSessionOnboardingView.swift:59` | Where? | 在哪里？ |
| `Views/Coaching/AddSessionOnboardingView.swift:60` | Repeat weekly? | 每周重复？ |
| `Views/Coaching/AddSessionOnboardingView.swift:61` | Part of a program? | 属于某个项目？ |
| `Views/Coaching/AddSessionOnboardingView.swift:62` | Ready to create | 准备创建 |
| `Views/Coaching/AddSessionOnboardingView.swift:69` | Pick the format that best fits. | 选择最合适的形式。 |
| `Views/Coaching/AddSessionOnboardingView.swift:70` | Date and start time. | 日期和开始时间。 |
| `Views/Coaching/AddSessionOnboardingView.swift:71` | Most coaches choose 60–90 minutes. | 大多数教练选 60–90 分钟。 |
| `Views/Coaching/AddSessionOnboardingView.swift:72` | Choose where it'll be held. | 选择上课的场地。 |
| `Views/Coaching/AddSessionOnboardingView.swift:73` | Generate the same session every week. | 每周生成同样的课程。 |
| `Views/Coaching/AddSessionOnboardingView.swift:74` | Optional — link to a program so attendance and revenue track correctly. | 可选。关联到项目后，出勤和收入才能正确统计。 |
| `Views/Coaching/AddSessionOnboardingView.swift:75` | Quick check before creating. | 创建前快速确认。 |
| `Views/Coaching/AddSessionOnboardingView.swift:457` | ^[\(recurringWeeks) week](inflect: true) | \(recurringWeeks) 周 |
| `Views/Coaching/FlightyProgramDetailView.swift:113` | No schedule set | 未设置上课时间 |
| `Views/Coaching/FlightyProgramDetailView.swift:367` | OK | 好的 |
| `Views/Coaching/FlightyProgramDetailView.swift:383` | OK | 好的 |
| `Views/Coaching/FlightyProgramDetailView.swift:1435` | Save | 保存 |
| `Views/Coaching/FlightyProgramDetailView.swift:1454` | SKILL EXPECTATIONS | 技能要求 |
| `Views/Coaching/FlightyProgramDetailView.swift:1460` | \(program.ageGroup.displayName) • \(program.enrolledCount) athletes | \(program.ageGroup.rawValue) • \(program.enrolledCount) 名学员 |
| `Views/Coaching/FlightyProgramDetailView.swift:1474` | Overall Target | 总体目标 |
| `Views/Coaching/FlightyProgramDetailView.swift:1486` | Not set | 未设置 |
| `Views/Coaching/FlightyProgramDetailView.swift:1502` | Set a target only on the skills this program is about. Athletes are compared on the skills you have rated them on. | 只给这个项目要练的技能设目标。学员只在你评过分的技能上作比较。 |
| `Views/Coaching/FlightyProgramDetailView.swift:1517` | SKILL TARGETS | 技能目标 |
| `Views/Coaching/FlightyProgramDetailView.swift:1551` | No target for \(axis.title) | \(axis.title)不设目标 |
| `Views/Coaching/FlightyProgramDetailView.swift:1572` | ENROLLED ATHLETES | 已加入的学员 |
| `Views/Coaching/FlightyProgramDetailView.swift:1617` | Meets the targets they are rated on | 已评分的技能都达到目标 |
| `Views/Coaching/FlightyProgramDetailView.swift:1625` | \(belowCount) skill\(belowCount > 1 ?  | \(belowCount) 项技能低于目标 |
| `Views/Coaching/FlightyProgramDetailView.swift:1631` | Not rated on these skills yet | 这些技能还没有评分 |
| `Views/Coaching/FlightyProgramDetailView.swift:1631` | No targets set | 未设置目标 |
| `Views/Coaching/FlightyProgramDetailView.swift:1736` | ^[\(group.sessions.count) session](inflect: true) | \(group.sessions.count) 节课 |
| `Views/Coaching/FlightySessionPageView.swift:1814` | \(drill.durationMinutes) min | \(drill.durationMinutes) 分钟 |
| `Views/Coaching/FlightySessionRootView.swift:352` | Private clients · \(privateClientsCount) | 私教学员 · \(privateClientsCount) |
| `Views/Coaching/FlightySessionRootView.swift:379` | ^[\(dayGroup.programs.count) program](inflect: true) | \(dayGroup.programs.count) 个项目 |
| `Views/Coaching/FlightySessionRootView.swift:393` | Archived · \(archivedProgramsCount) | 已归档 · \(archivedProgramsCount) |
| `Views/Coaching/FlightySessionRootView.swift:505` | Also on \(label) | 另外周\(label)也上课 |
| `Views/Coaching/FlightySessionRootView.swift:532` | \(days)d | \(days) 天后 |
| `Views/Coaching/FlightySessionRootView.swift:533` | \(days / 7)w | \(days / 7) 周后 |
| `Views/Coaching/FlightySessionRootView.swift:534` | \(days / 30)mo | \(days / 30) 个月后 |
| `Views/Coaching/FlightySessionRootView.swift:535` | \(days / 365)y | \(days / 365) 年后 |
| `Views/Coaching/FlightySessionRootView.swift:551` | All Programs Archived | 所有项目都已归档 |
| `Views/Coaching/FlightySessionRootView.swift:555` | You have \(archivedProgramsCount) archived program\(archivedProgramsCount == 1 ?  | 你有 \(archivedProgramsCount) 个已归档的项目 |
| `Views/Coaching/FlightySessionRootView.swift:564` | View Archived | 查看已归档 |
| `Views/Coaching/FlightySessionRootView.swift:620` | No Programs Yet | 还没有项目 |
| `Views/Coaching/FlightySessionRootView.swift:624` | Tap + in the header to create one | 点顶部的 + 新建一个 |
| `Views/Coaching/FlightySessionRootView.swift:1904` | ^[\(sessionsForSelectedDate.count) session](inflect: true) | \(sessionsForSelectedDate.count) 节课 |
| `Views/Coaching/FlightySessionRootView.swift:2217` | SESSIONS | 课程 |
| `Views/Coaching/FlightySessionRootView.swift:2509` | NOW | 进行中 |
| `Views/Coaching/FlightySessionRootView.swift:2531` | SKIPPED | 已跳过 |
| `Views/Coaching/FlightySessionRootView.swift:2539` | CANCELLED | 已取消 |
| `Views/Coaching/FlightySessionRootView.swift:2866` | Archived Programs | 已归档的项目 |
| `Views/Coaching/FlightySessionRootView.swift:2870` | Done | 完成 |
| `Views/Coaching/FlightySessionRootView.swift:2888` | No Archived Programs | 没有已归档的项目 |
| `Views/Coaching/FlightySessionRootView.swift:2892` | Programs you archive will appear here | 归档的项目会显示在这里 |
| `Views/Coaching/FlightySessionRootView.swift:2951` | \(program.enrolledStudentIds.count) athletes | \(program.enrolledStudentIds.count) 名学员 |
| `Views/Coaching/FlightySessionRootView.swift:2987` | Permanently Delete? | 永久删除？ |
| `Views/Coaching/FlightySessionRootView.swift:2988` | Cancel | 取消 |
| `Views/Coaching/FlightySessionRootView.swift:2989` | Delete Forever | 永久删除 |
| `Views/Coaching/FlightySessionRootView.swift:2995` | This will permanently delete \"\(program.name)\" and all its phases and sessions. This cannot be undone. | 将永久删除“\(program.name)”及其所有阶段和课程，无法撤销。 |
| `Views/Coaching/SessionGamesTabView.swift:207` | ^[\(session.games.count) game](inflect: true) | \(session.games.count) 场比赛 |
| `Views/Coaching/SessionGamesTabView.swift:424` | \(game.durationMinutes) min | \(game.durationMinutes) 分钟 |
| `Views/Coaching/SessionGamesTabView.swift:515` | \(game.gameType.displayName) · \(game.durationMinutes) min | \(game.gameType.displayName) · \(game.durationMinutes) 分钟 |
| `Views/Coaching/SessionPageView.swift:14` | Session Details | 课程详情 |
| `Views/Coaching/SessionPageView.swift:15` | Title | 课程标题 |
| `Views/Coaching/SessionPageView.swift:16` | Date | 日期 |
| `Views/Coaching/SessionPageView.swift:17` | Start Time | 开始时间 |
| `Views/Coaching/SessionPageView.swift:18` | End Time | 结束时间 |
| `Views/Coaching/SessionPageView.swift:21` | Location | 场地 |
| `Views/Coaching/SessionPageView.swift:22` | Location | 场地 |
| `Views/Coaching/SessionPageView.swift:28` | Notes | 笔记 |
| `Views/Coaching/SessionPageView.swift:36` | Edit Session | 编辑课程 |
| `Views/Coaching/SessionPageView.swift:42` | Save | 保存 |
| `Views/Coaching/SessionPageView.swift:506` | Select Player | 选择球员 |
| `Views/Coaching/SessionPageView.swift:509` | Done | 完成 |
| `Views/Components/AthleteCardShareSheet.swift:141` | OK | 好的 |
| `Views/Components/FloatingNumberPad.swift:94` | Next | 下一项 |
| `Views/Components/FloatingNumberPad.swift:96` | Log | 记录 |
| `Views/Components/FloatingNumberPad.swift:109` | Delete | 删除 |
| `Views/Components/FloatingNumberPad.swift:115` | Next | 下一项 |
| `Views/Components/FloatingNumberPad.swift:117` | Log | 记录 |
| `Views/Dashboard/FlightyActionableDashboard.swift:539` | Coach Profile | 教练资料 |
| `Views/Dashboard/FlightyActionableDashboard.swift:865` | ^[\(playerCount) player](inflect: true) | \(playerCount) 名学员 |
| `Views/Dashboard/FlightyActionableDashboard.swift:1676` | \(filtered.count) attending today | 今天有 \(filtered.count) 名学员上课 |
| `Views/Dashboard/FlightyActionableDashboard.swift:1873` | Session complete | 课程已完成 |
| `Views/Drills/DrillsLibraryView.swift:954` | Unfavorite | 取消收藏 |
| `Views/Drills/DrillsLibraryView.swift:954` | Favorite | 收藏 |
| `Views/Drills/DrillsLibraryView.swift:1000` | \(score) of 3 | \(score) 分，满分 3 分 |
| `Views/Hub/CoachProfileViews.swift:297` | \(item.line.points) PTS · \(item.line.rebounds) REB · \(item.line.assists) AST | \(item.line.points) 分 · \(item.line.rebounds) 篮板 · \(item.line.assists) 助攻 |
| `Views/Hub/FlightyHubView.swift:653` | Revenue | 收入 |
| `Views/Hub/FlightyHubView.swift:662` | Done | 完成 |
| `Views/Hub/FlightyHubView.swift:763` | No activity vs \(prevLabel) | 对比 \(prevLabel)：无收入 |
| `Views/Hub/FlightyHubView.swift:783` | vs \(prevLabel) | 对比 \(prevLabel) |
| `Views/Hub/FlightyHubView.swift:799` | Projected | 预计 |
| `Views/Hub/FlightyHubView.swift:805` | by month-end | 到月底 |
| `Views/Hub/FlightyHubView.swift:835` | Bundles | 课时包 |
| `Views/Hub/FlightyHubView.swift:842` | Pay per session | 按次付费 |
| `Views/Hub/FlightyHubView.swift:849` | Breakdown | 构成 |
| `Views/Hub/FlightyHubView.swift:851` | Bundles are recognized in full when purchased; pay-per-session revenue lands each time a student attends a private session. | 课时包在购买当月全额计入收入；按次付费的收入在学员每次上私教课时计入。 |
| `Views/Hub/FlightyHubView.swift:878` | \(Int((amount / breakdown.total * 100).rounded()))% of total | 占总额 \(Int((amount / breakdown.total * 100).rounded()))% |
| `Views/Hub/FlightyHubView.swift:928` | Private clients | 私教学员 |
| `Views/Hub/FlightyHubView.swift:930` | ^[\(count) client](inflect: true) | \(count) 位学员 |
| `Views/Hub/FlightyHubView.swift:936` | A bundle is paid up front and counts in the month it is bought; its sessions tick down as the student attends. Pay-per-session adds the price each time the stud | 课时包预先付款，在购买当月计入收入，课时随学员上课扣减。按次付费则在学员每次上课时计入课时费。 |
| `Views/Hub/FlightyHubView.swift:954` | Pay per session · \(contract.pricePerSession.formatted(.currency(code: currencyCode).precision(.fractionLength(0)))) each | 按次付费 · 每次 \(contract.pricePerSession.formatted(.currency(code: currencyCode).precision(.fractionLength(0)))) |
| `Views/Hub/FlightyHubView.swift:963` | this month | 本月 |
| `Views/Hub/FlightyHubView.swift:984` | \(contract.bundleSize)-pack used up · last session \(last.formatted(.dateTime.month(.abbreviated).day())) | \(contract.bundleSize) 课时包已用完 · 最后一节 \(last.formatted(.dateTime.month(.abbreviated).day())) |
| `Views/Hub/FlightyHubView.swift:989` | Renew? | 续费？ |
| `Views/Hub/FlightyHubView.swift:1019` | \(contract.bundleSize)-pack · purchased \(contract.effectiveBundlePurchaseDate.formatted(.dateTime.month(.abbreviated).day())) | \(contract.bundleSize) 课时包 · 购于 \(contract.effectiveBundlePurchaseDate.formatted(.dateTime.month(.abbreviated).day())) |
| `Views/Hub/FlightyHubView.swift:1028` | \(remaining) left | 剩 \(remaining) 节 |
| `Views/Hub/FlightyHubView.swift:1049` | 6-month trend | 近 6 个月趋势 |
| `Views/Hub/FlightyHubView.swift:1053` | Avg | 平均 |
| `Views/Hub/FlightyHubView.swift:1105` | Top students this month | 本月收入最高的学员 |
| `Views/Hub/FlightyHubView.swift:1157` | Jump to month | 跳到月份 |
| `Views/Hub/FlightyHubView.swift:1176` | Reclassify contracts… | 重新归类合同… |
| `Views/Hub/FlightyHubView.swift:1179` | Pick month | 选择月份 |
| `Views/Hub/FlightyHubView.swift:1196` | Nothing was billed in \(monthLabel(focusedMonth)). | \(monthLabel(focusedMonth))没有收入。 |
| `Views/Hub/FlightyHubView.swift:1396` | Close | 关闭 |
| `Views/Hub/FlightyHubView.swift:1402` | Schedule | 排课 |
| `Views/Hub/FlightyHubView.swift:1465` | sessions used | 已用课时 |
| `Views/Hub/FlightyHubView.swift:1475` | \(remaining) left | 剩 \(remaining) 节 |
| `Views/Hub/FlightyHubView.swift:1482` | Purchased \(contract.effectiveBundlePurchaseDate.formatted(.dateTime.month(.abbreviated).day().year())) | 购于 \(contract.effectiveBundlePurchaseDate.formatted(.dateTime.month(.abbreviated).day().year())) |
| `Views/Hub/FlightyHubView.swift:1495` | per session | 每节课 |
| `Views/Hub/FlightyHubView.swift:1503` | attended total | 累计上课 |
| `Views/Hub/FlightyHubView.swift:1520` | Upcoming | 即将上课 |
| `Views/Hub/FlightyHubView.swift:1534` | Past · attendance not marked | 已过 · 未点名 |
| `Views/Hub/FlightyHubView.swift:1536` | These sessions don't count toward bundle redemption or pay-per-session revenue until the student is marked attended. Tap a row to fix. | 在把学员标记为到场之前，这些课不会扣课时，也不计入按次付费的收入。点一行即可补记。 |
| `Views/Hub/FlightyHubView.swift:1548` | Tap Schedule to add the first private session. | 点“排课”添加第一节私教课。 |
| `Views/Hub/FlightyHubView.swift:1595` | Scheduled | 已排课 |
| `Views/Hub/FlightyHubView.swift:1682` | Session | 课程 |
| `Views/Hub/FlightyHubView.swift:1683` | Title | 标题 |
| `Views/Hub/FlightyHubView.swift:1684` | Date | 日期 |
| `Views/Hub/FlightyHubView.swift:1685` | Start | 开始时间 |
| `Views/Hub/FlightyHubView.swift:1688` | Duration | 时长 |
| `Views/Hub/FlightyHubView.swift:1690` | \(duration) min | \(duration) 分钟 |
| `Views/Hub/FlightyHubView.swift:1697` | Location | 场地 |
| `Views/Hub/FlightyHubView.swift:1699` | Saved location | 已保存的场地 |
| `Views/Hub/FlightyHubView.swift:1700` | None | 无 |
| `Views/Hub/FlightyHubView.swift:1706` | Or type a place | 或输入场地 |
| `Views/Hub/FlightyHubView.swift:1712` | Mark as attended | 标记为已到场 |
| `Views/Hub/FlightyHubView.swift:1721` | Attendance | 出勤 |
| `Views/Hub/FlightyHubView.swift:1728` | Creating this session redeems 1 prepaid session — \(max(0, remaining - 1)) of \(contract.bundleSize) will remain. Deleting the session returns it. | 创建这节课会扣除 1 课时，之后剩 \(max(0, remaining - 1)) 课时，共 \(contract.bundleSize)。删除这节课会退回。 |
| `Views/Hub/FlightyHubView.swift:1732` | Notes | 备注 |
| `Views/Hub/FlightyHubView.swift:1733` | Optional | 可选 |
| `Views/Hub/FlightyHubView.swift:1737` | Schedule Session | 排课 |
| `Views/Hub/FlightyHubView.swift:1741` | Cancel | 取消 |
| `Views/Hub/FlightyHubView.swift:1744` | Create | 创建 |
| `Views/Hub/FlightyHubView.swift:1820` | Create a private bundle or pay-per-session contract on a student to see them here. | 为学员建立私教课时包或按次付费合同后，会显示在这里。 |
| `Views/Hub/FlightyHubView.swift:1835` | Sessions scheduled from a client's detail page are program-less. They count toward bundle redemption and pay-per-session revenue automatically. | 从学员详情页排的课不属于任何项目，会自动计入课时扣减和按次付费收入。 |
| `Views/Hub/FlightyHubView.swift:1842` | Private clients | 私教学员 |
| `Views/Hub/FlightyHubView.swift:1897` | \(remaining) left | 剩 \(remaining) 节 |
| `Views/Hub/FlightyHubView.swift:1907` | /session | /节 |
| `Views/Hub/FlightyHubView.swift:1973` | Reclassify Contracts | 重新归类合同 |
| `Views/Hub/FlightyHubView.swift:1977` | Cancel | 取消 |
| `Views/Hub/FlightyHubView.swift:1980` | Apply | 应用 |
| `Views/Hub/FlightyHubView.swift:1991` | Reclassify \(contractsToFlip.count) contracts? | 重新归类 \(contractsToFlip.count) 份合同？ |
| `Views/Hub/FlightyHubView.swift:1993` | Cancel | 取消 |
| `Views/Hub/FlightyHubView.swift:1994` | Apply | 应用 |
| `Views/Hub/FlightyHubView.swift:1996` | \(affectedStudentCount) students will be moved to group billing. Bundle counts and per-session prices on those contracts will be cleared. This isn't reversible  | \(affectedStudentCount) 名学员将改为团课计费。这些合同上的课时包数量和每节课价格会被清除。此操作无法在 App 内撤销。 |
| `Views/Hub/FlightyHubView.swift:2007` | Currently private | 目前为私教 |
| `Views/Hub/FlightyHubView.swift:2010` | Keeping | 保留 |
| `Views/Hub/FlightyHubView.swift:2014` | Will flip | 将改为团课 |
| `Views/Hub/FlightyHubView.swift:2020` | Pick the students who actually are private clients. Every other private/bundle contract becomes a group contract when you tap Apply. | 选出真正的私教学员。点“应用”后，其余的私教或课时包合同都会变成团课合同。 |
| `Views/Hub/FlightyHubView.swift:2044` | Pick private clients to keep | 选择要保留的私教学员 |
| `Views/Hub/FlightyHubView.swift:2072` | Edit selection | 修改选择 |
| `Views/Hub/FlightyHubView.swift:2076` | Keep as private | 保留为私教 |
| `Views/Hub/FlightyHubView.swift:2087` | Will become group | 将变为团课 |
| `Views/Hub/FlightyHubView.swift:2089` | \(contractsToFlip.count) contract\(contractsToFlip.count == 1 ?  | \(contractsToFlip.count) 份合同 · \(affectedStudentCount) 名学员 |
| `Views/Hub/FlightyHubView.swift:2094` | `bundleSize`, `bundleSessionIds`, and `pricePerSession` on these contracts will be cleared. | 这些合同上的课时包数量、已扣课程和每节课价格会被清除。 |
| `Views/Hub/FlightyHubView.swift:2116` | Group | 团课 |
| `Views/Hub/FlightyHubView.swift:2211` | Search clients | 搜索学员 |
| `Views/Hub/FlightyHubView.swift:2218` | Done | 完成 |
| `Views/Hub/OrganizationView.swift:906` | Location Name | 场地名称 |
| `Views/Hub/OrganizationView.swift:912` | Court | 块球场 |
| `Views/Hub/OrganizationView.swift:921` | Basic Info | 基本信息 |
| `Views/Hub/OrganizationView.swift:924` | Name | 名称 |
| `Views/Hub/OrganizationView.swift:928` | Required | 必填 |
| `Views/Hub/OrganizationView.swift:939` | Address | 地址 |
| `Views/Hub/OrganizationView.swift:943` | Optional | 可选 |
| `Views/Hub/OrganizationView.swift:952` | City | 城市 |
| `Views/Hub/OrganizationView.swift:956` | Optional | 可选 |
| `Views/Hub/OrganizationView.swift:966` | Court Details | 球场信息 |
| `Views/Hub/OrganizationView.swift:996` | Optional | 可选 |
| `Views/Hub/OrganizationView.swift:1004` | Active | 启用 |
| `Views/Hub/OrganizationView.swift:1016` | Contact | 联系方式 |
| `Views/Hub/OrganizationView.swift:1022` | Optional | 可选 |
| `Views/Hub/OrganizationView.swift:1034` | No amenities added | 还没有添加配套设施 |
| `Views/Hub/OrganizationView.swift:1062` | Add amenity | 添加配套设施 |
| `Views/Hub/OrganizationView.swift:1086` | Delete Location | 删除场地 |
| `Views/Hub/OrganizationView.swift:1098` | Edit Location | 编辑场地 |
| `Views/Hub/OrganizationView.swift:1098` | Add Location | 添加场地 |
| `Views/Hub/OrganizationView.swift:1105` | Save | 保存 |
| `Views/Hub/OrganizationView.swift:1225` | Ages \(minAge)-\(maxAge) | \(minAge)–\(maxAge) 岁 |
| `Views/Hub/OrganizationView.swift:1233` | Basic Info | 基本信息 |
| `Views/Hub/OrganizationView.swift:1236` | Name | 名称 |
| `Views/Hub/OrganizationView.swift:1240` | e.g., Under 8 | 例如：U8 |
| `Views/Hub/OrganizationView.swift:1248` | Short Name | 简称 |
| `Views/Hub/OrganizationView.swift:1265` | Age Range | 年龄范围 |
| `Views/Hub/OrganizationView.swift:1268` | Min Age | 最小年龄 |
| `Views/Hub/OrganizationView.swift:1277` | Max Age | 最大年龄 |
| `Views/Hub/OrganizationView.swift:1288` | Equipment | 器材 |
| `Views/Hub/OrganizationView.swift:1291` | Ball Size | 用球尺寸 |
| `Views/Hub/OrganizationView.swift:1305` | Rim Height | 篮筐高度 |
| `Views/Hub/OrganizationView.swift:1321` | Mascot | 吉祥物 |
| `Views/Hub/OrganizationView.swift:1325` | Name | 名称 |
| `Views/Hub/OrganizationView.swift:1329` | e.g., Koalas | 例如：考拉 |
| `Views/Hub/OrganizationView.swift:1340` | Icon | 图标 |
| `Views/Hub/OrganizationView.swift:1372` | Upload | 上传 |
| `Views/Hub/OrganizationView.swift:1384` | Upload a custom icon image for this category. Use a simple outline icon for best results. | 为这个年龄组上传自定义图标。建议使用简单的线条图标。 |
| `Views/Hub/OrganizationView.swift:1392` | Color | 颜色 |
| `Views/Hub/OrganizationView.swift:1412` | Status | 状态 |
| `Views/Hub/OrganizationView.swift:1414` | Active | 启用 |
| `Views/Hub/OrganizationView.swift:1427` | Delete Category | 删除年龄组 |
| `Views/Hub/OrganizationView.swift:1439` | Edit Category | 编辑年龄组 |
| `Views/Hub/OrganizationView.swift:1439` | Add Category | 添加年龄组 |
| `Views/Hub/OrganizationView.swift:1446` | Save | 保存 |
| `Views/Hub/OrganizationView.swift:1477` | Mascot Name | 吉祥物名称 |
| `Views/Hub/OrganizationView.swift:1637` | Address | 地址 |
| `Views/Hub/OrganizationView.swift:1641` | Start typing... | 开始输入… |
| `Views/League/LiveScoringView.swift:77` | Live Scoring | 实时计分 |
| `Views/League/LiveScoringView.swift:81` | Done | 完成 |
| `Views/League/LiveScoringView.swift:88` | Change Quarter | 更改节次 |
| `Views/League/LiveScoringView.swift:92` | Undo Last Score | 撤销上一次得分 |
| `Views/League/LiveScoringView.swift:97` | End Game | 结束比赛 |
| `Views/League/LiveScoringView.swift:110` | End Game? | 结束比赛？ |
| `Views/League/LiveScoringView.swift:111` | Cancel | 取消 |
| `Views/League/LiveScoringView.swift:112` | End Game | 结束比赛 |
| `Views/League/LiveScoringView.swift:116` | This will mark the game as finished. Final score: \(game.awayScore) - \(game.homeScore) | 比赛将标记为已结束。最终比分：\(game.awayScore) - \(game.homeScore) |
| `Views/League/LiveScoringView.swift:135` | AWY | 客队 |
| `Views/League/LiveScoringView.swift:174` | HME | 主队 |
| `Views/League/LiveScoringView.swift:212` | Next Quarter | 下一节 |
| `Views/League/LiveScoringView.swift:221` | Overtime | 加时 |
| `Views/League/LiveScoringView.swift:238` | Away | 客队 |
| `Views/League/LiveScoringView.swift:256` | Home | 主队 |
| `Views/League/LiveScoringView.swift:294` | Selected - tap stat button to add | 已选中，点按数据按钮记录 |
| `Views/League/LiveScoringView.swift:311` | Select a player below, then tap a stat button | 先在下方选择球员，再点按数据按钮 |
| `Views/League/LiveScoringView.swift:319` | Free Throw | 罚球 |
| `Views/League/LiveScoringView.swift:326` | 2-Pointer | 两分 |
| `Views/League/LiveScoringView.swift:333` | 3-Pointer | 三分 |
| `Views/League/LiveScoringView.swift:344` | REB | 篮板 |
| `Views/League/LiveScoringView.swift:344` | Rebound | 篮板 |
| `Views/League/LiveScoringView.swift:351` | AST | 助攻 |
| `Views/League/LiveScoringView.swift:351` | Assist | 助攻 |
| `Views/League/LiveScoringView.swift:358` | STL | 抢断 |
| `Views/League/LiveScoringView.swift:358` | Steal | 抢断 |
| `Views/League/LiveScoringView.swift:365` | BLK | 盖帽 |
| `Views/League/LiveScoringView.swift:365` | Block | 盖帽 |
| `Views/League/LiveScoringView.swift:376` | Tap to select player | 点按选择球员 |
| `Views/League/LiveScoringView.swift:388` | No players on roster | 名单中没有球员 |
| `Views/League/LiveScoringView.swift:438` | Recent Plays | 最近得分 |
| `Views/League/LiveScoringView.swift:443` | Undo | 撤销 |
| `Views/League/LiveScoringView.swift:453` | No plays recorded yet | 还没有得分记录 |
| `Views/League/LiveScoringView.swift:910` | Player | 球员 |
| `Views/League/LiveScoringView.swift:920` | pts | 分 |
| `Views/League/LiveScoringView.swift:930` | reb | 板 |
| `Views/League/LiveScoringView.swift:1001` | Unknown | 未知 |
| `Views/League/LiveScoringView.swift:1044` | Regulation | 常规时间 |
| `Views/League/LiveScoringView.swift:1051` | Quarter \(quarter) | 第 \(quarter) 节 |
| `Views/League/LiveScoringView.swift:1063` | Overtime | 加时 |
| `Views/League/LiveScoringView.swift:1070` | Overtime \(ot) | 加时 \(ot) |
| `Views/League/LiveScoringView.swift:1082` | Select Quarter | 选择节次 |
| `Views/League/LiveScoringView.swift:1086` | Cancel | 取消 |
| `Views/Profile/FlightyCoachProfileView.swift:1255` | Save | 保存 |
| `Views/Profile/FlightyCoachProfileView.swift:1311` | Tap to change photo | 点击更换照片 |
| `Views/Profile/FlightyCoachProfileView.swift:1369` | CONTACT INFO | 联系方式 |
| `Views/Profile/FlightyCoachProfileView.swift:1381` | Name | 姓名 |
| `Views/Profile/FlightyCoachProfileView.swift:1381` | Your name | 你的姓名 |
| `Views/Profile/FlightyCoachProfileView.swift:1393` | Email | 邮箱 |
| `Views/Profile/FlightyCoachProfileView.swift:1398` | Phone | 电话 |
| `Views/Profile/FlightyCoachProfileView.swift:1398` | Phone number | 电话号码 |
| `Views/Profile/FlightyCoachProfileView.swift:1428` | ABOUT | 关于 |
| `Views/Profile/FlightyCoachProfileView.swift:1447` | A brief description about yourself and your coaching philosophy | 简单介绍你自己和你的执教理念 |
| `Views/Profile/FlightyCoachProfileView.swift:1458` | Years of Experience | 执教年限 |
| `Views/Profile/FlightyCoachProfileView.swift:1560` | Add | 添加 |
| `Views/Profile/PhaseTemplatesEditorView.swift:151` | \(phase.weeks) wk | \(phase.weeks) 周 |
| `Views/Students/AddStudentView.swift:453` | Parent/Guardian Name | 家长/监护人姓名 |
| `Views/Students/AddStudentView.swift:465` | Relationship | 关系 |
| `Views/Students/AddStudentView.swift:486` | Phone Number | 电话号码 |
| `Views/Students/AddStudentView.swift:501` | Email | 邮箱 |
| `Views/Students/AddStudentView.swift:504` | Email address | 邮箱地址 |
| `Views/Students/AddStudentView.swift:518` | WeChat ID | 微信号 |
| `Views/Students/AddStudentView.swift:521` | WeChat ID | 微信号 |
| `Views/Students/AddStudentView.swift:571` | Contracts | 合同 |
| `Views/Students/AddStudentView.swift:580` | Add | 添加 |
| `Views/Students/AddStudentView.swift:591` | No contracts yet | 还没有合同 |
| `Views/Students/AddStudentView.swift:635` | \(contract.attendedSessions)/\(contract.totalSessions) sessions | \(contract.attendedSessions)/\(contract.totalSessions) 课时 |
| `Views/Students/AddStudentView.swift:807` | Remove Photo | 移除照片 |
| `Views/Students/AddStudentView.swift:1018` | ASSIGNMENT | 分配 |
| `Views/Students/AddStudentView.swift:1024` | Category | 年龄组 |
| `Views/Students/AddStudentView.swift:1029` | None | 无 |
| `Views/Students/AddStudentView.swift:1046` | Select category | 选择年龄组 |
| `Views/Students/AddStudentView.swift:1063` | Coach | 教练 |
| `Views/Students/AddStudentView.swift:1068` | None | 无 |
| `Views/Students/AddStudentView.swift:1085` | Select coach | 选择教练 |
| `Views/Students/AddStudentView.swift:1102` | Program | 项目 |
| `Views/Students/AddStudentView.swift:1107` | None | 无 |
| `Views/Students/AddStudentView.swift:1124` | Select program | 选择项目 |
| `Views/Students/AddStudentView.swift:1492` | \(selectedContractType.totalSessions ?? 0) sessions | \(selectedContractType.totalSessions ?? 0) 课时 |
| `Views/Students/AddStudentView.swift:1495` | \(selectedContractType.durationMonths ?? 0) months | \(selectedContractType.durationMonths ?? 0) 个月 |
| `Views/Students/AddStudentView.swift:1498` | \(selectedContractType.sessionsPerWeek ?? 0)x/week | 每周 \(selectedContractType.sessionsPerWeek ?? 0) 次 |
| `Views/Students/AddStudentView.swift:1620` | / \(remaining) left | / 剩 \(remaining) |
| `Views/Students/AttendedSessionsListView.swift:207` | \(session.durationMinutes) min | \(session.durationMinutes) 分钟 |
| `Views/Students/StudentIntelligenceListView.swift:471` | Add Student | 添加学员 |
| `Views/Students/StudentIntelligenceListView.swift:478` | Select Multiple | 多选 |
| `Views/Students/StudentIntelligenceListView.swift:501` | Export… | 导出… |
| `Views/Students/StudentIntelligenceListView.swift:506` | Import… | 导入… |
| `Views/Students/StudentIntelligenceListView.swift:823` | ^[\(gradeGroup.students.count) athlete](inflect: true) | \(gradeGroup.students.count) 名学员 |
| `Views/Students/StudentIntelligenceListView.swift:1243` | \(remaining) left | 剩 \(remaining) 节 |
| `Views/Students/StudentTransferView.swift:57` | Done | 完成 |
| `Views/Students/StudentTransferView.swift:61` | Export | 导出 |
| `Views/Students/StudentTransferView.swift:62` | Import | 导入 |
| `Views/Students/StudentTransferView.swift:114` | Deselect all | 取消全选 |
| `Views/Students/StudentTransferView.swift:114` | Select all | 全选 |
| `Views/Students/StudentTransferView.swift:147` | Students | 学员 |
| `Views/Students/StudentTransferView.swift:152` | Search | 搜索 |
| `Views/Students/StudentTransferView.swift:156` | Export | 导出 |
| `Views/Students/StudentTransferView.swift:164` | Share \(selectedIds.count) student\(selectedIds.count == 1 ?  | 分享 \(selectedIds.count) 名学员 |
| `Views/Students/StudentTransferView.swift:174` | Select students to share | 选择要分享的学员 |
| `Views/Students/StudentTransferView.swift:194` | Pick at least one student to export. Profile photos and history are included. | 至少选择一名学员再导出。头像和历史记录会一并导出。 |
| `Views/Students/StudentTransferView.swift:271` | Import | 导入 |
| `Views/Students/StudentTransferView.swift:294` | Choose a Hoopwise export file | 选择 Hoopwise 导出文件 |
| `Views/Students/StudentTransferView.swift:296` | The recipient app will skip any student that already exists by ID, so re-importing is safe. | 已存在的学员（按 ID 判断）会被跳过，重复导入不会出错。 |
| `Views/Students/StudentTransferView.swift:304` | Choose File | 选择文件 |
| `Views/Students/StudentTransferView.swift:326` | Schema | 格式版本 |
| `Views/Students/StudentTransferView.swift:327` | Exported | 导出时间 |
| `Views/Students/StudentTransferView.swift:328` | From | 来自 |
| `Views/Students/StudentTransferView.swift:331` | Students | 学员 |
| `Views/Students/StudentTransferView.swift:332` | Profiles | 档案 |
| `Views/Students/StudentTransferView.swift:333` | Contracts | 合同 |
| `Views/Students/StudentTransferView.swift:334` | Measurements | 身体数据 |
| `Views/Students/StudentTransferView.swift:335` | Audit entries | 修改记录 |
| `Views/Students/StudentTransferView.swift:337` | Will be imported | 将要导入 |
| `Views/Students/StudentTransferView.swift:345` | \(collisions.count) already exist on this device — they'll be skipped. | 其中 \(collisions.count) 名已在本设备上，将被跳过。 |
| `Views/Students/StudentTransferView.swift:362` | and \(bundle.students.count - 20) more | 还有 \(bundle.students.count - 20) 名 |
| `Views/Students/StudentTransferView.swift:372` | Cancel | 取消 |
| `Views/Students/StudentTransferView.swift:382` | Import | 导入 |
| `Views/Students/StudentTransferView.swift:401` | Imported \(result.added) student\(result.added == 1 ?  | 已导入 \(result.added) 名学员 |
| `Views/Students/StudentTransferView.swift:404` | \(result.skipped) skipped (already on this device) | 跳过 \(result.skipped) 名（已在本设备上） |
| `Views/Students/StudentTransferView.swift:408` | Done | 完成 |
| `Views/Students/StudentTransferView.swift:438` | This file was exported by a newer version of Hoopwise. | 此文件由更新版本的 Hoopwise 导出。 |
| `Views/Students/StudentTransferView.swift:445` | Couldn't read this file. It may be corrupted or not a Hoopwise export. | 无法读取此文件。文件可能已损坏，或不是 Hoopwise 导出文件。 |
| `SAMWidgets/NextUpWidget.swift:218` | Rest day | 今天休息 |
| `SAMWidgets/NextUpWidget.swift:237` | Rest day | 今天休息 |
| `SAMWidgets/NextUpWidget.swift:238` | No sessions scheduled | 没有排课 |
| `SAMWidgets/NextUpWidget.swift:335` | Open app to refresh | 打开 App 以更新 |
| `SAMWidgets/NextUpWidget.swift:360` | under way | 进行中 |
| `SAMWidgets/NextUpWidget.swift:362` | starting soon | 即将开始 |
| `SAMWidgets/NextUpWidget.swift:363` | in \(minutes)m | \(minutes) 分钟后 |
| `SAMWidgets/NextUpWidget.swift:364` | in \(minutes / 60)h \(minutes % 60)m | \(minutes / 60) 小时 \(minutes % 60) 分钟后 |
| `SAMWidgets/NextUpWidget.swift:369` | REST DAY | 今天休息 |
| `SAMWidgets/NextUpWidget.swift:373` | No sessions\nscheduled | 没有排课 |
| `SAMWidgets/WidgetSuite.swift:53` | TODAY | 今天 |
| `SAMWidgets/WidgetSuite.swift:59` | Open app to refresh | 打开 App 以更新 |
| `SAMWidgets/WidgetSuite.swift:65` | Rest day | 今天休息 |
| `SAMWidgets/WidgetSuite.swift:68` | No sessions scheduled | 没有排课 |
| `SAMWidgets/WidgetSuite.swift:80` | +\(sessions.count - maxRows) later | 之后还有 \(sessions.count - maxRows) 节 |
| `SAMWidgets/WidgetSuite.swift:203` | ATTENTION | 需要关注 |
| `SAMWidgets/WidgetSuite.swift:234` | ATTENTION | 需要关注 |
| `SAMWidgets/WidgetSuite.swift:275` | All steady | 一切正常 |
| `SAMWidgets/WidgetSuite.swift:278` | \(percent)% attendance this week | 本周出勤率 \(percent)% |
| `SAMWidgets/WidgetSuite.swift:282` | Nothing needs you right now | 目前没有需要处理的事 |
| `SAMWidgets/WidgetSuite.swift:322` | THIS WEEK | 本周 |
| `SAMWidgets/WidgetSuite.swift:380` | Nothing scheduled | 没有排课 |

### Chinese changed to follow the glossary (116)

| File | English | Was | Now |
|---|---|---|---|
| `Components/AttendanceMarkControl.swift:50` | Present | 出席 | 到场 |
| `Components/AttendanceMarkControl.swift:121` | Attendance | 考勤 | 出勤 |
| `Components/SessionReminderView.swift:329` | New Reminder | 新提醒 | 新建提醒 |
| `Models/CustomTracking.swift:43` | Ball handling | 运球 | 控球 |
| `Services/CalendarSync.swift:111` | \(expected) players | \(expected) 名球员 | \(expected) 名学员 |
| `Services/CalendarSync.swift:113` | Plan: \(plan) activities | 训练计划：\(plan) 项活动 | 计划：\(plan) 项活动 |
| `Services/GameStory.swift:263` | \(quiet.count) players have no stat in any game so far | \(quiet.count) 名队员打了三场以上，还没有任何数据 | \(quiet.count) 名球员打了三场以上，还没有任何数据 |
| `Services/ProgramGuideDocument.swift:354` | No program introduction | 缺少计划简介 | 缺少项目简介 |
| `Views/Coaching/AddProgramOnboardingView.swift:191` | Create Program | 创建训练计划 | 创建项目 |
| `Views/Coaching/AddProgramOnboardingView.swift:244` | 1-on-1 or up to 3 players | 1对1或最多3名球员 | 1对1或最多3名学员 |
| `Views/Coaching/AddProgramOnboardingView.swift:245` | Group Training | 团体训练 | 团课 |
| `Views/Coaching/AddProgramOnboardingView.swift:246` | Regular group sessions | 常规团队训练 | 常规团课 |
| `Views/Coaching/AddProgramOnboardingView.swift:247` | School Program | 校园课程 | 校园项目 |
| `Views/Coaching/AddProgramOnboardingView.swift:660` | Choose athletes | 选择球员 | 选择学员 |
| `Views/Coaching/AddProgramView.swift:119` | Edit Program | 编辑训练计划 | 编辑项目 |
| `Views/Coaching/AddProgramView.swift:466` | Schedule changed | 排期已变 | 排课已变 |
| `Views/Coaching/AddProgramView.swift:489` | Move \(from) sessions to \(to) | 把 \(from) 的训练移到 \(to) | 把 \(from) 的课程移到 \(to) |
| `Views/Coaching/AddProgramView.swift:494` | Generate \(names) sessions | 生成 \(names) 训练 | 生成 \(names) 的课程 |
| `Views/Coaching/AddProgramView.swift:499` | Cancel \(names) sessions | 取消 \(names) 训练 | 取消 \(names) 的课程 |
| `Views/Coaching/AddSessionOnboardingView.swift:551` | No teams yet. Create one in Hub → Teams first. | 还没有球队。先在 Hub → 球队 中新建一支。 | 还没有球队。先在“中心 → 球队”里新建一支。 |
| `Views/Coaching/AddSessionOnboardingView.swift:561` | \(team.playerIds.count) players | \(team.playerIds.count) 名队员 | \(team.playerIds.count) 名球员 |
| `Views/Coaching/AddSessionOnboardingView.swift:605` | Program | 训练计划 | 项目 |
| `Views/Coaching/CyclePlannerSheet.swift:43` | Plan a cycle | 规划训练周期 | 规划周期 |
| `Views/Coaching/FlightyCreateSessionView.swift:313` | Program | 训练计划 | 项目 |
| `Views/Coaching/FlightyProgramDetailView.swift:245` | Edit Program | 编辑训练计划 | 编辑项目 |
| `Views/Coaching/FlightyProgramDetailView.swift:265` | Delete Program | 删除训练计划 | 删除项目 |
| `Views/Coaching/FlightyProgramDetailView.swift:339` | Delete Program? | 删除训练计划？ | 删除项目？ |
| `Views/Coaching/FlightyProgramDetailView.swift:555` | Recent classes | 近期课堂 | 近几节课 |
| `Views/Coaching/FlightyProgramDetailView.swift:1238` | No sessions scheduled | 尚未排程 | 尚未排课 |
| `Views/Coaching/FlightyProgramDetailView.swift:1241` | Tap to schedule the first one | 点按以创建第一节课 | 点按排第一节课 |
| `Views/Coaching/FlightySessionPageView.swift:1404` | Generate Plan | 自动生成计划 | 生成计划 |
| `Views/Coaching/FlightySessionPageView.swift:2694` | Remove from session | 移出本节课 | 从本节课移除 |
| `Views/Coaching/FlightySessionPageView.swift:2884` | Proof of who was present | 作为出勤证据 | 作为到场证明 |
| `Views/Coaching/FlightySessionPageView.swift:3038` | Attendance Photo | 考勤照片 | 点名照片 |
| `Views/Coaching/FlightySessionRootView.swift:63` | Programs | 训练计划 | 项目 |
| `Views/Coaching/FlightySessionRootView.swift:101` | New Program | 新建计划 | 新建项目 |
| `Views/Coaching/FlightySessionRootView.swift:135` | Programs | 训练计划 | 项目 |
| `Views/Coaching/FlightySessionRootView.swift:219` | New Program | 新建计划 | 新建项目 |
| `Views/Coaching/FlightySessionRootView.swift:406` | Search programs | 搜索训练班 | 搜索项目 |
| `Views/Coaching/FlightySessionRootView.swift:419` | Programs | 训练班 | 项目 |
| `Views/Coaching/GameDashboardView.swift:922` | Player | 队员 | 球员 |
| `Views/Coaching/GameRecapView.swift:119` | Player | 队员 | 球员 |
| `Views/Coaching/ParentProgramSummaryView.swift:271` | Shared by all programs. Leave empty to use the coach's name. | 所有计划共用。留空则使用教练姓名。 | 所有项目共用。留空则使用教练姓名。 |
| `Views/Coaching/ParentProgramSummaryView.swift:278` | About this program | 关于本计划 | 关于本项目 |
| `Views/Coaching/ParentProgramSummaryView.swift:280` | In plain words for parents: what this program is for and who it suits. | 用家长听得懂的话说明这个计划的目的。 | 用家长听得懂的话说明这个项目的目的。 |
| `Views/Coaching/SessionGamesTabView.swift:411` | Game \(game.gameNumber) | 第\(game.gameNumber)场 | 第 \(game.gameNumber) 场 |
| `Views/Coaching/SessionVersionsSheet.swift:134` | \(e.actualAttendeeIds.count) present | 出勤 \(e.actualAttendeeIds.count) | 到场 \(e.actualAttendeeIds.count) |
| `Views/Components/AddAthleteFromAttendanceView.swift:100` | The student's contract sessions will count starting from this session | 学员的合约课时将从本节课开始计算 | 学员的合同课时将从本节课开始计算 |
| `Views/Components/AthleteMediaViews.swift:277` | Remove from vault (stays in Photos) | 从照片库中移出（照片保留） | 从照片库中移除（照片保留） |
| `Views/Components/AthleteMediaViews.swift:283` | Remove from this athlete's media? | 从这位学员的照片中移出？ | 从这位学员的照片中移除？ |
| `Views/Components/AthleteMediaViews.swift:285` | Remove | 移出 | 移除 |
| `Views/Components/AthleteMediaViews.swift:607` | Choose from Library | 从图库选择 | 从相册选择 |
| `Views/Components/VideoPostViews.swift:59` | Remove from vault (stays in Photos) | 从照片库中移出（视频保留） | 从照片库中移除（视频保留） |
| `Views/Components/VideoPostViews.swift:64` | Remove from this athlete's media? | 从这位学员的照片中移出？ | 从这位学员的照片中移除？ |
| `Views/Components/VideoPostViews.swift:66` | Remove | 移出 | 移除 |
| `Views/Dashboard/FlightyActionableDashboard.swift:1575` | Programs | 训练计划 | 项目 |
| `Views/Dashboard/HomeTeamPlayCards.swift:66` | \(summary.members.count) players | \(summary.members.count) 名队员 | \(summary.members.count) 名球员 |
| `Views/Drills/DrillsLibraryView.swift:2707` | New Drill | 新训练 | 新建训练 |
| `Views/Drills/DrillsLibraryView.swift:2862` | One number a zone. Timed results have no attempts, so they stay off the shot chart. | 每个区域记录一次。限时成绩没有出手数，不进入热区图。 | 每个区域记录一次。限时成绩没有出手数，不进入投篮热区图。 |
| `Views/Hub/FlightyHubView.swift:225` | No private bundles running | 没有进行中的私教课包 | 没有进行中的私教课时包 |
| `Views/Hub/FlightyHubView.swift:315` | Lexicon | 术语词典 | 术语 |
| `Views/Hub/FlightyHubView.swift:361` | Organization | 组织 | 机构 |
| `Views/Hub/LexiconViews.swift:62` | Lexicon | 术语词典 | 术语 |
| `Views/Hub/OrganizationView.swift:159` | Organization | 组织 | 机构 |
| `Views/Hub/OrganizationView.swift:367` | Share organization data… | 共享组织数据… | 共享机构数据… |
| `Views/Hub/OrganizationView.swift:533` | Drills | 训练动作 | 训练 |
| `Views/Hub/OrganizationView.swift:538` | Organization | 组织 | 机构 |
| `Views/Hub/OrganizationView.swift:541` | New locations | 新地点 | 新场地 |
| `Views/Hub/OrganizationView.swift:542` | Updated locations | 更新地点 | 更新场地 |
| `Views/Hub/OrganizationView.swift:912` | Courts | 球场数量 | 块球场 |
| `Views/Hub/OrganizationView.swift:992` | Max Capacity | 最大容量 | 最多容纳人数 |
| `Views/Hub/OrganizationView.swift:1031` | Amenities | 设施 | 配套设施 |
| `Views/Hub/SchoolsManagementView.swift:32` | Chinese name (optional) | 中文名称（选填） | 中文名称（可选） |
| `Views/Hub/SchoolsManagementView.swift:40` | Email | 电子邮箱 | 邮箱 |
| `Views/Hub/TeamMediaViews.swift:141` | Remove from the team (stays in Photos) | 从球队照片中移出（照片保留） | 从球队照片中移除（照片保留） |
| `Views/Hub/TeamMediaViews.swift:146` | Remove from the team's media? | 从球队照片中移出？ | 从球队照片中移除？ |
| `Views/Hub/TeamMediaViews.swift:148` | Remove | 移出 | 移除 |
| `Views/Hub/TeamPlayerPage.swift:281` | Deleted drill | 已删除的练习 | 已删除的训练 |
| `Views/Hub/TeamPlayerPage.swift:398` | These roles have no drills yet — you can add some on the session. | 这些号位还没有配练习；课上可以再加。 | 这些号位还没有配训练；课上可以再加。 |
| `Views/Hub/TeamPlayerPage.swift:423` | Drills | 练习 | 训练 |
| `Views/Hub/TeamScreens.swift:143` | \(roster.count) players | \(roster.count) 名队员 | \(roster.count) 名球员 |
| `Views/Hub/TeamScreens.swift:264` | Its players and plays stay in the app; only the team goes. | 队员和战术本身不会被删除，只删除这支球队。 | 球员和战术本身不会被删除，只删除这支球队。 |
| `Views/Hub/TeamScreens.swift:365` | \(roles.count) roles · \(drills) drills | \(roles.count) 个号位 · \(drills) 个练习 | \(roles.count) 个号位 · \(drills) 个训练 |
| `Views/Hub/TeamScreens.swift:541` | Remove from team | 移出球队 | 从球队移除 |
| `Views/Hub/TeamScreens.swift:550` | Add Players | 添加队员 | 添加球员 |
| `Views/Hub/TeamScreens.swift:797` | Add Players | 添加队员 | 添加球员 |
| `Views/Hub/TeamScreens.swift:964` | What each role needs — skills, drills, a standard — and who plays it. | 每个号位需要的技术、练习和标准，以及谁来打。 | 每个号位需要的技术、训练和标准，以及谁来打。 |
| `Views/Hub/TeamScreens.swift:1055` | \(role.drillIds.count) drills | \(role.drillIds.count) 个练习 | \(role.drillIds.count) 个训练 |
| `Views/Hub/TeamScreens.swift:1141` | Deleted drill | 已删除的练习 | 已删除的训练 |
| `Views/Hub/TeamScreens.swift:1149` | Add drills | 添加练习 | 添加训练 |
| `Views/Hub/TeamScreens.swift:1153` | Drills | 练习 | 训练 |
| `Views/Hub/TeamScreens.swift:1155` | Choose skills first and the drill list narrows to them. | 先选技术，练习列表会按技术筛选。 | 先选技术，训练列表会按技术筛选。 |
| `Views/Hub/TeamScreens.swift:1163` | The team has no players yet. | 球队还没有队员。 | 球队还没有球员。 |
| `Views/Hub/TeamScreens.swift:1270` | Search drills | 搜索练习 | 搜索训练 |
| `Views/Hub/TeamScreens.swift:1271` | Add drills | 添加练习 | 添加训练 |
| `Views/Hub/TeamScreens.swift:1597` | \(items.count) drills | \(items.count) 个练习 | \(items.count) 个训练 |
| `Views/Mac/FilmRoomDrag.swift:44` | Added to Skills | 已加入技能 | 已加入技术 |
| `Views/Onboarding/OnboardingView.swift:34` | Tell us your name to get started | 请输入您的姓名 | 请输入你的姓名 |
| `Views/Onboarding/OnboardingView.swift:77` | Your name | 您的姓名 | 你的姓名 |
| `Views/Onboarding/WelcomeTourGate.swift:42` | SESSION · ATTEND | 课程 · 考勤 | 课程 · 出勤 |
| `Views/Plays/PlaySheetDocument.swift:443` | Drills:  | 练习： | 训练： |
| `Views/Profile/FlightyCoachProfileView.swift:371` | Programs | 训练计划 | 项目 |
| `Views/Students/AddEditContractSheet.swift:108` | New Contract | 新合同 | 新建合同 |
| `Views/Students/AddEditContractSheet.swift:195` | Bundle total | 套餐金额 | 课时包金额 |
| `Views/Students/AddEditContractSheet.swift:208` | Bundle | 私教 · 套餐 | 私教 · 课时包 |
| `Views/Students/AddEditContractSheet.swift:218` | Not on any class roster yet. | 尚未加入任何班级。 | 尚未加入任何项目。 |
| `Views/Students/AddEditContractSheet.swift:234` | Classes | 班级 | 项目 |
| `Views/Students/AddEditContractSheet.swift:261` | All their classes (shared) | 所有班级（共用） | 所有项目（共用） |
| `Views/Students/AddEditContractSheet.swift:443` | Attendance & Account Statement | 出席与账户结算单 | 出勤与账户结算单 |
| `Views/Students/AddStudentView.swift:351` | Choose from Library | 从图库选择 | 从相册选择 |
| `Views/Students/AddStudentView.swift:489` | Phone number | 电话 | 电话号码 |
| `Views/Students/AddStudentView.swift:772` | New Athlete | 新学员 | 新建学员 |
| `Views/Students/StudentDetailView.swift:386` | No class | 未加入班级 | 未加入项目 |
| `Views/Students/StudentDetailView.swift:477` | Coach Notes | 教练备注 | 教练笔记 |
| `Views/Students/StudentIntelligenceListView.swift:374` | Search athletes | 搜索运动员 | 搜索学员 |
| `Views/Students/StudentIntelligenceListView.swift:545` | Search athletes... | 搜索运动员... | 搜索学员... |
