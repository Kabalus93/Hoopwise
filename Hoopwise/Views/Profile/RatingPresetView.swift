import SwiftUI

// RATING PRESETS (5 Dec 2026, Luther, phase 4: "rating presets in Settings, one
// per organization. Three named profiles built from the same evidence model …
// Switching recalculates all history so trends stay comparable, shows a preview
// of which athletes change level first … No free sliders").
//
// Profile → Coaching → Rating preset. Three choices; picking another shows who
// changes level BEFORE anything is switched; "Use …" switches the organization
// (the choice rides in the organization record, so the other devices follow).
// Nothing blended is stored: every level, graph, team balance, focus suggestion
// and insight is read again under the new preset, history included.

struct RatingPresetView: View {
    @EnvironmentObject private var dataManager: DataManager
    @State private var candidate = SkillBlend.Preset.current
    @State private var changes: [SkillLevel.LevelChange] = []
    @State private var working = false

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var current: SkillBlend.Preset { SkillBlend.Preset.current }

    var body: some View {
        Form {
            Section {
                ForEach(SkillBlend.Preset.allCases) { preset in
                    Button { candidate = preset } label: { row(preset) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("ratingPreset.\(preset.rawValue)")
                }
            } footer: {
                Text(zh ? "整个机构用同一种评定方式，会同步到你的其他设备。你的评分不会被改动：每个水平、技能图、分队、练习重点和洞察都按所选方式重新计算，历史也一样，所以趋势前后可比。球员卡和 A4 打印页会印上评定方式。"
                        : "One preset for the whole organization; it follows to your other devices. Your ratings are never rewritten: every level, skill graph, team balance, focus suggestion and insight is read again under the preset, history included, so trends stay comparable. Cards and the A4 sheet print the preset's name.")
            }

            if candidate != current {
                Section {
                    if working {
                        HStack { ProgressView(); Text(zh ? "正在计算…" : "Working it out…").foregroundStyle(.secondary) }
                    } else if changes.isEmpty {
                        Text(zh ? "没有学员的水平会变化。" : "No athlete changes level.")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("ratingPreset.noChange")
                    } else {
                        ForEach(changes) { change in changeRow(change) }
                    }
                } header: {
                    Text(zh ? "切换到「\(candidate.title(chinese: true))」后水平会变的学员（\(changes.count)）"
                            : "Who changes level under \(candidate.title(chinese: false)) (\(changes.count))")
                }

                Section {
                    Button {
                        dataManager.setRatingPreset(candidate)
                        HapticFeedback.impact(.medium)
                    } label: {
                        Text(zh ? "使用「\(candidate.title(chinese: true))」" : "Use \(candidate.title(chinese: false))")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(working)
                    .accessibilityIdentifier("ratingPreset.use")
                }
            }

            // WHAT "DATA" IS (5 Dec 2026, Luther: "say explicitly what are the
            // data that the app actually uses"), with the weights of the
            // preset picked above.
            Section {
                ForEach(SkillBlend.sources(candidate, chinese: zh)) { source in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(source.title).font(.subheadline.weight(.semibold))
                        Text(source.detail).font(.footnote).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 2)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("ratingPreset.source.\(source.id)")
                }
            } header: {
                Text(zh ? "「数据」指什么" : "What \"data\" is")
            } footer: {
                Text(SkillBlend.notUsed(chinese: zh))
            }

            Section {
                ForEach(DrillAttribute.allCases) { axis in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(axis.title(chinese: zh)).font(.subheadline.weight(.semibold))
                        Text(SkillBlend.feeds(axis, chinese: zh)).font(.footnote).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 2)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("ratingPreset.feeds.\(axis.rawValue)")
                }
            } header: {
                Text(zh ? "每项技能读哪些数据" : "What speaks for each skill")
            }

            Section {
                ForEach(Array(SkillBlend.floors(chinese: zh).enumerated()), id: \.offset) { _, line in
                    Text(line).font(.footnote).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text(zh ? "什么时候才计入" : "When it counts")
            } footer: {
                Text(zh ? "每名学员每项技能背后的具体数字，在学员页的「为什么是这张图」里，点一行即可看到。"
                        : "The exact numbers behind each athlete's skill are on their page, under Why this graph — tap a row.")
            }
        }
        .navigationTitle(zh ? "评定方式" : "Rating Preset")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: candidate) { await preview() }
    }

    private func row(_ preset: SkillBlend.Preset) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: preset == candidate ? "largecircle.fill.circle" : "circle")
                .font(.title3)
                .foregroundStyle(preset == candidate ? Color.accentColor : Color.secondary)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(preset.title(chinese: zh)).font(.body.weight(.semibold))
                    if preset == current {
                        Text(zh ? "使用中" : "IN USE")
                            .font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.5), lineWidth: 0.75))
                    }
                }
                Text(preset.summary(chinese: zh))
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(preset == candidate ? [.isButton, .isSelected] : .isButton)
    }

    private func level(_ tier: SkillTier?) -> some View {
        HStack(spacing: 5) {
            Circle().fill(Color(hex: tier?.hex ?? PhotoPalette.unranked)).frame(width: 8, height: 8)
            Text(tier?.title(chinese: zh) ?? (zh ? "无" : "None")).font(.footnote)
        }
    }

    private func changeRow(_ change: SkillLevel.LevelChange) -> some View {
        let student = dataManager.students.first { $0.id == change.studentId }
        let program = dataManager.programs.first { $0.id == change.programId }
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(student?.primaryDisplayName ?? "—").font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text(program?.name ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            HStack(spacing: 8) {
                level(change.from)
                Image(systemName: "arrow.right").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                level(change.to)
                Spacer(minLength: 8)
                if let a = change.valueFrom, let b = change.valueTo {
                    Text("\(String(format: "%.1f", a)) → \(String(format: "%.1f", b))")
                        .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ratingPreset.change")
    }

    private func preview() async {
        guard candidate != current else { changes = []; return }
        working = true
        let evaluations = Dictionary(dataManager.players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a })
        changes = SkillLevel.levelChanges(programs: dataManager.programs, evaluations: evaluations,
                                          sessions: dataManager.sessionEvents, from: current, to: candidate)
        working = false
    }
}
