import SwiftUI

/// QUICK PEEP (LEDGER ATT-005; Space on a roster row): an athlete at a glance —
/// who they are, their class and grade, level, balance, focus, health note,
/// attendance and the coach's eight ratings. Read-only; Space or Esc closes.
struct QuickPeepPanel: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let student: Student
    var program: UUID? = nil

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let player = data.player(for: student.id)
        let entries = AthleteAttendance.entries(for: student.id, sessions: data.sessionEvents, programs: data.programs)
        let totals = AthleteAttendance.totals(entries)
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        AthleteAvatar(student: student, program: program, size: 64)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(student.primaryDisplayName).font(.title2.weight(.semibold)).textSelection(.enabled)
                            if let second = student.secondaryNameLine { Text(second).foregroundStyle(.secondary) }
                            Text(subtitle).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }

                    if let note = player?.medicalNotes?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                        Label(note, systemImage: "cross.case.fill")
                            .foregroundStyle(.red)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                    }

                    Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
                        if let tier = data.skillTier(for: student.id, program: program) {
                            GridRow {
                                Text(tr("Level", "水平")).foregroundStyle(.secondary)
                                HStack(spacing: 6) {
                                    Circle().fill(Color(hex: tier.hex)).frame(width: 8, height: 8)
                                    Text(tier.title(chinese: zh))
                                }
                            }
                        }
                        if let line = data.headlineLine(for: student.id) {
                            GridRow {
                                Text(tr("Balance", "课时")).foregroundStyle(.secondary)
                                Text(line.headline(chinese: zh)).foregroundStyle(line.needsRenewal ? Color.orange : Color.primary)
                            }
                        }
                        let focus = data.athleteFocus(student.id)
                        if !focus.isEmpty {
                            GridRow {
                                Text(tr("Focus", "练习重点")).foregroundStyle(.secondary)
                                Text(focus.map { $0.title(chinese: zh) }.joined(separator: ", "))
                            }
                        }
                        GridRow {
                            Text(tr("Attendance", "出勤")).foregroundStyle(.secondary)
                            Text(tr("\(totals.present) present · \(totals.excused) excused · \(totals.absent) absent",
                                    "到场 \(totals.present) · 请假 \(totals.excused) · 缺席 \(totals.absent)")
                                 + (totals.rate.map { " · \($0)%" } ?? ""))
                                .monospacedDigit()
                        }
                        if let last = entries.first(where: { $0.mark == .present }) {
                            GridRow {
                                Text(tr("Last here", "最近到场")).foregroundStyle(.secondary)
                                Text(last.session.startTime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                            }
                        }
                    }

                    if let skills = player?.skills, skills.isEvaluated {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(tr("Skills", "技能")).font(.headline)
                            ForEach(DrillAttribute.allCases) { axis in
                                HStack(spacing: 10) {
                                    Text(axis.title(chinese: zh)).frame(width: 150, alignment: .leading)
                                    if let value = skills.rating(axis) {
                                        ProgressView(value: Double(value), total: 10).frame(maxWidth: .infinity)
                                        Text("\(value)").monospacedDigit().frame(width: 22, alignment: .trailing)
                                    } else {
                                        Text("—").foregroundStyle(.tertiary)
                                        Spacer()
                                    }
                                }
                                .font(.callout)
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
                .padding(20)
            }
            Divider()
            HStack {
                Spacer()
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 440, height: 560)
        .onKeyPress(.space) { dismiss(); return .handled }
    }

    private var subtitle: String {
        var parts: [String] = []
        if let id = student.programId, let p = data.programs.first(where: { $0.id == id }) { parts.append(p.name) }
        if let grade = student.currentSchoolGrade() { parts.append(grade.shortName(chinese: zh)) }
        return parts.joined(separator: " · ")
    }
}
