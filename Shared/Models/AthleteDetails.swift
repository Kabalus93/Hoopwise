import Foundation

/// The rules behind Add / Edit Athlete that both apps follow (lifted from the
/// iPhone's form, 14 Dec 2026).
enum AthleteNaming {
    /// The name field holds pinyin: hanzi typed there, or a Chinese name
    /// alone, becomes pinyin (the convention the class-list import follows).
    static func finalName(name: String, chineseName: String) -> String {
        let n = name.trimmingCharacters(in: .whitespaces)
        let zh = chineseName.trimmingCharacters(in: .whitespaces)
        if n.isEmpty && !zh.isEmpty { return PinyinConverter.toPinyin(zh) }
        if !zh.isEmpty && PinyinConverter.isPurelyChinese(n) { return PinyinConverter.toPinyin(n) }
        return n
    }
}

extension Player {
    /// The second guardian (name and phone) and the health note, as typed.
    mutating func setSecondGuardianAndHealth(name: String, phone: String, medical: String) {
        let name2 = name.trimmingCharacters(in: .whitespaces), phone2 = phone.trimmingCharacters(in: .whitespaces)
        if name2.isEmpty && phone2.isEmpty {
            secondaryParentInfo = nil
        } else {
            var second = secondaryParentInfo ?? ParentInfo(relationship: "Guardian")
            second.name = name2; second.phone = phone2
            secondaryParentInfo = second
        }
        let note = medical.trimmingCharacters(in: .whitespacesAndNewlines)
        medicalNotes = note.isEmpty ? nil : note
    }
}

extension SwiftDataManager {
    /// What deleting an athlete takes with it, said plainly — contracts carry
    /// the money.
    func athleteDeletionMessage(for studentId: UUID, chinese isChinese: Bool) -> String {
        let contractCount = contracts.filter { $0.studentId == studentId }.count
        let paid = contracts.filter { $0.studentId == studentId }.reduce(0.0) { $0 + $1.amountPaid }
        var parts: [String] = []
        if isChinese {
            parts.append("此操作不可撤销。资料、照片和家长信息会被删除。")
            if contractCount > 0 {
                parts.append("\(contractCount) 份合同及其付款记录也会删除" + (paid > 0 ? "，过去的收入统计会相应减少。" : "。"))
            }
            parts.append("学员会从训练班、球队、之后的课程名单和提醒中移除；过去课程的考勤记录保留。")
        } else {
            parts.append("This can't be undone. Their profile, photo and guardian details are removed.")
            if contractCount > 0 {
                parts.append("\(contractCount) \(contractCount == 1 ? "contract and its payments go" : "contracts and their payments go") too" + (paid > 0 ? ", so past revenue from them leaves the Revenue page." : "."))
            }
            parts.append("They leave their classes, teams, upcoming session rosters and reminders; past sessions keep their attendance.")
        }
        return parts.joined(separator: " ")
    }

}
