import SwiftUI

// The Guide's small shared pieces, drawn the same on iPhone, iPad and the Mac:
// the draft badge, the group's standing bar, the 8-stage bar, and the lookups
// from a coach's age category to the Guide.

private var zhGuide: Bool { LocalizationManager.shared.currentLanguage == .chinese }
private var guideChinese: Bool { zhGuide }

extension Guide {
    /// The Guide age group a coach's age category stands for: its short name
    /// ("U10"), else "Under 10" in its name, else the same ages. Nil when the
    /// Guide has no rules for that age (U18, Adult).
    func ageId(for category: CustomAgeCategory) -> String? {
        let short = category.shortName.trimmingCharacters(in: .whitespaces).uppercased()
        if ageGroup(short) != nil { return short }
        let digits = category.name.filter(\.isNumber)
        if !digits.isEmpty, ageGroup("U\(digits)") != nil,
           category.name.localizedCaseInsensitiveContains("under") || category.name.uppercased().hasPrefix("U") {
            return "U\(digits)"
        }
        return ages.groups.first { $0.ages.first == category.minAge && $0.ages.last == category.maxAge }?.id
    }

    /// Slots of `age` whose technical work names a library item, and all slots.
    func slotCounts(age: String) -> (named: Int, total: Int) {
        let map = slots.first { $0.age == age }?.slots ?? []
        return (map.filter { !$0.technical.libraryKeys.isEmpty }.count, map.count)
    }

    /// "Level C · Beginner" (the words a coach reads for a track).
    func levelTitle(_ track: String, chinese: Bool) -> String {
        let meaning = ages.trackTitles.first { $0.id == track }?.meaning(chinese: chinese) ?? ""
        return chinese ? "\(track)级 · \(meaning)" : "Level \(track) · \(meaning)"
    }
}

/// A drafted pathway or rung map (2 Dec 2026): not yet reviewed by Luther.
struct GuideDraftBadge: View {
    var body: some View {
        Label(guideChinese ? "草稿 · 尚未审核" : "Draft · not yet reviewed", systemImage: "pencil.and.outline")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Color.orange.opacity(0.14), in: Capsule())
            .foregroundStyle(.orange)
            .accessibilityIdentifier("guide.draft")
    }
}

/// One skill's standing in the group: a stacked bar (most · sometimes · not
/// yet · not rated), the counts, and "ready to move on" when it is.
struct GuideStandingBar: View {
    let title: String
    var learns: String? = nil
    let standing: GuideGroupStanding
    private var zh: Bool { guideChinese }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                if standing.ready {
                    Label(zh ? "全组可以往前走" : "Group ready to move on", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(.green)
                        .accessibilityIdentifier("guide.standing.ready")
                }
            }
            if let learns {
                Text(learns).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            GeometryReader { geo in
                let total = max(standing.total, 1)
                HStack(spacing: 2) {
                    segment(standing.mostOfTheTime, total, geo.size.width, .green)
                    segment(standing.sometimes, total, geo.size.width, .blue)
                    segment(standing.notYet, total, geo.size.width, .orange)
                    segment(standing.unrated, total, geo.size.width, Color.primary.opacity(0.12))
                }
            }
            .frame(height: 8)
            Text(zh ? "大多数时候 \(standing.mostOfTheTime) · 有时 \(standing.sometimes) · 还不会 \(standing.notYet) · 未评 \(standing.unrated)"
                    : "Most of the time \(standing.mostOfTheTime) · Sometimes \(standing.sometimes) · Not yet \(standing.notYet) · Not rated \(standing.unrated)")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("guide.standing")
    }

    @ViewBuilder
    private func segment(_ n: Int, _ total: Int, _ width: CGFloat, _ color: Color) -> some View {
        if n > 0 {
            Capsule().fill(color).frame(width: max(4, width * CGFloat(n) / CGFloat(total) - 2))
        }
    }
}

/// The 8-stage ladder with a span lit: where a level starts and ends.
struct GuideStageBar: View {
    let low: Int
    let high: Int
    var tint: Color = .accentColor
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 3) {
                ForEach(1...8, id: \.self) { s in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(s >= low && s <= high ? tint : Color.primary.opacity(0.08))
                        .frame(height: 8)
                }
            }
            HStack {
                Text(zhGuide ? "阶段 1" : "Stage 1").font(.caption2).foregroundStyle(.tertiary)
                Spacer()
                Text(zhGuide ? "第 \(low)–\(high) 阶段" : (low == high ? "Stage \(low)" : "Stages \(low)–\(high)"))
                    .font(.caption2.weight(.semibold)).foregroundStyle(tint)
                Spacer()
                Text("8").font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(zhGuide ? "第 \(low) 到 \(high) 阶段，共 8 阶段" : "Stages \(low) to \(high) of 8")
    }
}

