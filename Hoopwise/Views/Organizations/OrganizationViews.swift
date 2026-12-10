import SwiftUI

// MARK: - Two organizations on screen (11 Dec 2026, ORGANIZATIONS.md)
//
// Nothing here appears until there is a SECOND organization: with one, the
// app looks exactly as before. The switch only chooses what the screens
// show (a device setting); it never writes a record.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
private func t(_ en: String, _ zh: String) -> String { isChinese ? zh : en }

// MARK: - The switch

/// "Both · A · B" — a chip for page headers. Hidden with one organization.
struct OrganizationSwitcher: View {
    @EnvironmentObject var dataManager: DataManager
    var compact = false

    var body: some View {
        let orgs = OrganizationStore.organizations
        if orgs.count > 1 {
            Menu {
                Picker(t("Show", "显示"), selection: Binding(
                    get: { dataManager.organizationSelection },
                    set: { dataManager.setOrganizationSelection($0) })) {
                    Text(t("Both organizations", "全部机构")).tag(OrganizationSelection.all)
                    ForEach(orgs) { org in
                        Text(org.identity.displayName(chinese: isChinese)).tag(OrganizationSelection.only(org.id))
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    if let id = dataManager.organizationSelection.organization {
                        Circle().fill(OrganizationStyle.color(for: id)).frame(width: 8, height: 8)
                        Text(compact ? OrganizationStore.entry(for: id).tag(chinese: isChinese)
                                     : OrganizationStore.identity(for: id).displayName(chinese: isChinese))
                            .lineLimit(1)
                    } else {
                        Image(systemName: "square.stack.fill").font(.caption2)
                        Text(t("Both", "全部"))
                    }
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().fill(Color(.tertiarySystemFill)))
                .contentShape(Capsule())
            }
            .accessibilityIdentifier("organization.switcher")
            .accessibilityLabel(t("Organization shown", "显示的机构"))
        }
    }
}

/// Colours and tags for telling organizations apart in lists.
enum OrganizationStyle {
    /// The organization's brand colour, else a fixed one by its place.
    static func color(for id: UUID) -> Color {
        let entry = OrganizationStore.entry(for: id)
        if let brand = entry.identity.brandColor { return brand }
        let palette: [Color] = [.blue, .orange, .teal, .pink, .purple]
        let index = OrganizationStore.organizations.firstIndex { $0.id == id } ?? 0
        return palette[index % palette.count]
    }
}

/// A small tag naming a row's organization — only while Both are shown and
/// there are several, so with one organization rows look as before.
struct OrganizationRowTag: View {
    @EnvironmentObject var dataManager: DataManager
    let organization: UUID?

    var body: some View {
        if let organization, OrganizationStore.hasSeveral, dataManager.organizationSelection == .all {
            Text(OrganizationStore.entry(for: organization).tag(chinese: isChinese))
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 5).padding(.vertical, 1.5)
                .background(Capsule().fill(OrganizationStyle.color(for: organization)))
                .accessibilityLabel(OrganizationStore.identity(for: organization).displayName(chinese: isChinese))
                .accessibilityIdentifier("organization.tag")
        }
    }
}

// MARK: - Choosing the organization of something new

/// A form row asking which organization a new record goes in. Shown only
/// with several organizations; starts on the one shown (else nothing, so
/// the coach must pick when Both are shown).
struct OrganizationPickerRow: View {
    @Binding var organization: UUID?

    var body: some View {
        if OrganizationStore.hasSeveral {
            Picker(t("Organization", "机构"), selection: $organization) {
                if organization == nil {
                    Text(t("Choose…", "请选择…")).tag(UUID?.none)
                }
                ForEach(OrganizationStore.organizations) { org in
                    Text(org.identity.displayName(chinese: isChinese)).tag(UUID?.some(org.id))
                }
            }
            .accessibilityIdentifier("organization.picker")
        }
    }

    /// Whether a form may save: one organization, or one chosen.
    static func isChosen(_ organization: UUID?) -> Bool {
        !OrganizationStore.hasSeveral || organization != nil
    }
}

// MARK: - Settings → Organizations

struct OrganizationsSettingsView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var editing: EditTarget?
    @State private var deleting: OrganizationEntry?
    @State private var refusal: String?

    private enum EditTarget: Identifiable {
        case existing(UUID), new
        var id: String { switch self { case .existing(let id): return id.uuidString; case .new: return "new" } }
    }

    var body: some View {
        let orgs = OrganizationStore.organizations
        List {
            if orgs.count > 1 {
                Section {
                    Picker(t("Show", "显示"), selection: Binding(
                        get: { dataManager.organizationSelection },
                        set: { dataManager.setOrganizationSelection($0) })) {
                        Text(t("Both organizations", "全部机构")).tag(OrganizationSelection.all)
                        ForEach(orgs) { org in
                            Text(org.identity.displayName(chinese: isChinese)).tag(OrganizationSelection.only(org.id))
                        }
                    }
                    .accessibilityIdentifier("organizations.show")
                } footer: {
                    Text(t("What this device shows. Alerts, Live Activities, widgets and your calendar always include both, so no session is missed.",
                           "这台设备显示的内容。提醒、实时活动、小组件和日历始终包含全部机构，不会漏掉任何一节课。"))
                }
            }
            Section {
                ForEach(orgs) { org in
                    Button { editing = .existing(org.id) } label: { row(org) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("organizations.row")
                        .swipeActions {
                            if !org.isHome {
                                Button(role: .destructive) { askDelete(org) } label: {
                                    Label(t("Delete", "删除"), systemImage: "trash")
                                }
                            }
                        }
                        .contextMenu {
                            if !org.isHome {
                                Button(role: .destructive) { askDelete(org) } label: {
                                    Label(t("Delete", "删除"), systemImage: "trash")
                                }
                            }
                        }
                }
                Button { editing = .new } label: {
                    Label(t("Add an organization", "添加机构"), systemImage: "plus")
                }
                .accessibilityIdentifier("organizations.add")
            } header: {
                Text(t("Organizations", "机构"))
            } footer: {
                Text(t("Each organization has its own athletes, classes, sessions, coaches, venues and money. The drills library and plays are shared. Everything from before belongs to the first one.",
                       "每个机构有各自的学员、训练班、课程、教练、场馆和收入。训练库和战术共享。之前的所有内容都属于第一个机构。"))
            }
        }
        .navigationTitle(t("Organizations", "机构"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { target in
            switch target {
            case .existing(let id): OrganizationIdentitySheet(organizationId: id).environmentObject(dataManager)
            case .new: OrganizationIdentitySheet(organizationId: nil).environmentObject(dataManager)
            }
        }
        .confirmationDialog(t("Delete this organization?", "删除这个机构？"),
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            presenting: deleting) { org in
            Button(t("Delete \(org.identity.displayName(chinese: false))", "删除\(org.identity.displayName(chinese: true))"),
                   role: .destructive) {
                if !dataManager.deleteOrganization(org.id) {
                    refusal = t("Something still belongs to it.", "仍有内容属于它。")
                }
            }
        } message: { _ in
            Text(t("Only its name and logo go. Nothing belongs to it.", "只删除名称和标志，没有内容属于它。"))
        }
        .alert(t("Not deleted", "未删除"), isPresented: Binding(get: { refusal != nil }, set: { if !$0 { refusal = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(refusal ?? "") }
    }

    private func askDelete(_ org: OrganizationEntry) {
        let n = dataManager.organizationMemberCount(org.id)
        if n > 0 {
            refusal = t("\(n) athletes, classes, teams, venues or coaches still belong to it. Move them first.",
                        "仍有 \(n) 个学员、训练班、球队、场馆或教练属于它，请先移走。")
        } else {
            deleting = org
        }
    }

    private func row(_ org: OrganizationEntry) -> some View {
        HStack(spacing: 12) {
            OrganizationLogoTile(size: 44, logo: OrganizationStore.logo(for: org.id))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(org.identity.isEmpty ? t("Your organization", "你的机构") : org.identity.displayName(chinese: isChinese))
                        .font(.body.weight(.semibold))
                    if org.isHome && OrganizationStore.hasSeveral {
                        Text(t("FIRST", "第一个")).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    }
                }
                Text(summary(org.id)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Circle().fill(OrganizationStyle.color(for: org.id)).frame(width: 10, height: 10)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }

    private func summary(_ id: UUID) -> String {
        let scope = dataManager.organizationScope
        let athletes = dataManager.students.filter { scope.of($0) == id }.count
        let classes = dataManager.programs.filter { scope.of($0) == id && $0.status != .archived }.count
        return t("\(athletes) athletes · \(classes) classes", "\(athletes) 名学员 · \(classes) 个训练班")
    }
}

// MARK: - Move to another organization

/// What moving a record takes with it, worked out before anything moves.
struct OrganizationMovePlan {
    var members: [OrganizationMember]
    var lines: [String]
}

/// Asks first, then moves through `setOrganization` only. Moving back is the
/// same sheet.
struct OrganizationMoveSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let title: String
    let current: UUID
    /// Builds the plan for a destination.
    let plan: (UUID) -> OrganizationMovePlan
    @State private var destination: UUID?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(OrganizationStore.organizations.filter { $0.id != current }) { org in
                        Button { destination = org.id } label: {
                            HStack {
                                Circle().fill(OrganizationStyle.color(for: org.id)).frame(width: 10, height: 10)
                                Text(org.identity.displayName(chinese: isChinese)).foregroundStyle(.primary)
                                Spacer()
                                if destination == org.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                        .accessibilityIdentifier("organization.move.to")
                    }
                } header: { Text(t("Move to", "移到")) }
                if let destination {
                    let p = plan(destination)
                    Section {
                        ForEach(p.lines, id: \.self) { Text($0).font(.subheadline) }
                    } header: { Text(t("What moves", "移动的内容")) } footer: {
                        Text(t("Nothing is deleted and nothing about money changes. Sessions, contracts and phases follow their class. You can move it back the same way.",
                               "不会删除任何内容，也不改变任何收费。课程、合同和阶段跟随所属训练班。可以用同样方法移回。"))
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(t("Cancel", "取消")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("Move", "移动")) {
                        if let destination { dataManager.setOrganization(destination, of: plan(destination).members) }
                        dismiss()
                    }
                    .disabled(destination == nil)
                    .accessibilityIdentifier("organization.move.confirm")
                }
            }
        }
    }
}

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
