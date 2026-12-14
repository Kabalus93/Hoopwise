import SwiftUI

// GROUP FIT (25 Nov 2026, Luther, after the audit: grades promote themselves
// every September, but nothing noticed a child outgrowing a program — in age
// or in level). On the program page: who is OLDER than the group's age band,
// who is clearly above the group (the skill level's top — "could move up")
// and who is well behind (its bottom). A list to think about, never an alert
// and never shown to a child or parent. Group programs only.


struct GroupFitCard: View {
    @EnvironmentObject private var dataManager: DataManager
    let program: Program

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var signals: [GroupFit.Signal] {
        dataManager.groupFit(of: program)
    }

    var body: some View {
        let signals = signals
        if !signals.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Label {
                        Text(isChinese ? "谁可能该换组" : "GROUP FIT").font(.caption.weight(.bold))
                    } icon: {
                        Image(systemName: "arrow.up.arrow.down.circle").font(.caption).foregroundStyle(Color.accentColor)
                    }
                    Spacer()
                    Text(isChinese ? "仅供教练参考" : "For the coach only").font(.caption).foregroundStyle(.secondary)
                }
                VStack(spacing: 0) {
                    ForEach(signals) { signal in
                        if let student = dataManager.students.first(where: { $0.id == signal.studentId }) {
                            NavigationLink(destination: StudentDetailView(student: student)) {
                                HStack(spacing: 12) {
                                    StudentAvatarView(student: student, size: 38)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(student.primaryDisplayName).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                        Text(signal.reasons.map(text).joined(separator: " · "))
                                            .font(.caption).foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: icon(signal)).font(.subheadline.weight(.bold)).foregroundStyle(tint(signal))
                                }
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("program.groupFit.row")
                            if signal.id != signals.last?.id { Divider().padding(.leading, 50) }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.cardBackground)
            .cornerRadius(16)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("program.groupFit")
        }
    }

    private func text(_ reason: GroupFit.Reason) -> String {
        switch reason {
        case .older(let band):
            return isChinese ? "按年龄已到 \(band.rawValue)，高于本组的 \(program.ageGroup.rawValue)"
                             : "\(band.rawValue) by age — older than this \(program.ageGroup.rawValue) group"
        case .top: return isChinese ? "明显高于本组水平，可以考虑升组" : "Clearly above the group — could move up"
        case .bottom: return isChinese ? "明显落后，可能更适合低一级的组" : "Well behind the group — an easier group may fit better"
        }
    }

    private func icon(_ s: GroupFit.Signal) -> String { s.reasons.contains(.bottom) && s.reasons.count == 1 ? "arrow.down" : "arrow.up" }
    private func tint(_ s: GroupFit.Signal) -> Color { s.reasons.contains(.bottom) && s.reasons.count == 1 ? .purple : .orange }
}
