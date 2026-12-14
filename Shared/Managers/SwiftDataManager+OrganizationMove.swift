import Foundation

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

/// What moving a record takes with it, worked out before anything moves.
struct OrganizationMovePlan {
    var members: [OrganizationMember]
    var lines: [String]
}

// Lifted verbatim from the iOS views so both apps share it (Mac native rebuild, 14 Dec 2026).

extension SwiftDataManager {
    /// Moving a class: the class, and its athletes who are on no other class
    /// of the organization it leaves (an athlete belongs to one organization).
    func organizationMovePlan(forProgram program: Program, to destination: UUID) -> OrganizationMovePlan {
        let scope = organizationScope
        let from = scope.of(program)
        // Archived classes count too: an athlete still on one stays with it.
        let others = programs.filter { $0.id != program.id && scope.of($0) == from }
        let staying = Set(others.flatMap(\.enrolledStudentIds))
        let movers = students.filter { program.enrolledStudentIds.contains($0.id) && !staying.contains($0.id) && scope.of($0) == from }
        let kept = program.enrolledStudentIds.count - movers.count
        let sessions = sessionEvents.filter { $0.programId == program.id }.count
        var lines = [isChinese ? "训练班「\(program.name)」及其 \(sessions) 节课" : "\(program.name) and its \(sessions) sessions"]
        if !movers.isEmpty {
            lines.append(isChinese ? "\(movers.count) 名只在这个训练班的学员" : "\(movers.count) athletes who are in no other class there")
        }
        if kept > 0 {
            lines.append(isChinese ? "\(kept) 名也在其他训练班的学员留下" : "\(kept) athletes also in another class there stay")
        }
        return OrganizationMovePlan(members: [.program(program.id)] + movers.map { .student($0.id) }, lines: lines)
    }

    func organizationMovePlan(forStudent student: Student) -> OrganizationMovePlan {
        let scope = organizationScope
        let from = scope.of(student)
        let classes = programs.filter { $0.enrolledStudentIds.contains(student.id) && scope.of($0) == from }
        // Their OWN private class (only them on it) goes with them, so their
        // private lessons and bundles follow — it is theirs, not a group's.
        let ownPrivate = SessionCreation.privatePrograms(for: student.id, in: classes)
            .filter { $0.enrolledStudentIds == [student.id] }
        let groupClasses = classes.filter { c in !ownPrivate.contains { $0.id == c.id } }
        var lines = [isChinese ? "学员 \(student.primaryDisplayName)" : student.primaryDisplayName]
        if !ownPrivate.isEmpty {
            let lessons = sessionEvents.filter { s in ownPrivate.contains { $0.id == s.programId } }.count
            lines.append(isChinese ? "他们自己的私教课（\(lessons) 节）和课包一起移动"
                                   : "Their own private lessons (\(lessons)) and bundles move with them")
        }
        if !groupClasses.isEmpty {
            lines.append(isChinese ? "仍在原机构的 \(groupClasses.count) 个训练班名单上（训练班不移动）"
                                   : "Still on \(groupClasses.count) class roster(s) there — those classes do not move")
        }
        return OrganizationMovePlan(members: [.student(student.id)] + ownPrivate.map { .program($0.id) }, lines: lines)
    }

}
