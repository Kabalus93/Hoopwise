import SwiftUI

// TWO ORGANIZATIONS ON THE MAC (LEDGER MOR-002/003/007, CLS-010, TEM-015,
// NCL-003; ORGANIZATIONS.md): a small tag on rows while every organization is
// shown, a picker in the forms that make something new when it is not clear
// where it goes, and Move to Another Organization… (says what moves first;
// nothing is deleted, nothing about money changes). With one organization
// none of this shows — the app looks as before.

enum MacOrganizationStyle {
    /// The organization's brand colour, else a fixed one by its place.
    static func color(for id: UUID) -> Color {
        if let brand = OrganizationStore.entry(for: id).identity.brandColor { return brand }
        let palette: [Color] = [.blue, .orange, .teal, .pink, .purple]
        let index = OrganizationStore.organizations.firstIndex { $0.id == id } ?? 0
        return palette[index % palette.count]
    }
}

/// A row's organization, only while every organization is shown and there are several.
struct MacOrganizationTag: View {
    @EnvironmentObject private var data: DataManager
    let organization: UUID?

    var body: some View {
        if let organization, OrganizationStore.hasSeveral, data.organizationSelection == .all {
            Text(OrganizationStore.entry(for: organization).tag(chinese: LocalizationManager.shared.currentLanguage == .chinese))
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 5).padding(.vertical, 1.5)
                .background(Capsule().fill(MacOrganizationStyle.color(for: organization)))
                .help(OrganizationStore.identity(for: organization).displayName(chinese: LocalizationManager.shared.currentLanguage == .chinese))
                .accessibilityIdentifier("organization.tag")
        }
    }
}

/// Which organization a new record goes in — shown only with several; starts
/// on the one shown (nil with every organization shown: the coach must pick).
struct MacOrganizationPicker: View {
    @Binding var organization: UUID?

    var body: some View {
        if OrganizationStore.hasSeveral {
            Picker(tr("Organization", "机构"), selection: $organization) {
                if organization == nil { Text(tr("Choose…", "请选择…")).tag(UUID?.none) }
                ForEach(OrganizationStore.organizations) { org in
                    Text(org.identity.displayName(chinese: LocalizationManager.shared.currentLanguage == .chinese)).tag(UUID?.some(org.id))
                }
            }
            .accessibilityIdentifier("organization.picker")
        }
    }

    /// Whether a form may save: one organization, or one chosen.
    static func isChosen(_ organization: UUID?) -> Bool { !OrganizationStore.hasSeveral || organization != nil }
}

/// Move a class, a team or an athlete to another organization: where to, then
/// what moves with it (the shared plan), then Move.
struct MacOrganizationMoveSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let title: String
    let current: UUID
    let plan: (UUID) -> OrganizationMovePlan
    @State private var destination: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("Move \(title)", "移动「\(title)」")).font(.mac(.title2)).padding([.horizontal, .top], 18)
            Form {
                Picker(tr("Move to", "移到"), selection: $destination) {
                    Text(tr("Choose…", "请选择…")).tag(UUID?.none)
                    ForEach(OrganizationStore.organizations.filter { $0.id != current }) { org in
                        Text(org.identity.displayName(chinese: LocalizationManager.shared.currentLanguage == .chinese)).tag(UUID?.some(org.id))
                    }
                }
                .pickerStyle(.radioGroup)
                .accessibilityIdentifier("organization.move.to")
                if let destination {
                    Section {
                        ForEach(plan(destination).lines, id: \.self) { Text($0) }
                    } header: { Text(tr("What moves", "移动的内容")) } footer: {
                        Text(tr("Nothing is deleted and nothing about money changes. Sessions, contracts and phases follow their class. You can move it back the same way.",
                                "不会删除任何内容，也不改变任何收费。课程、合同和阶段跟随所属训练班。可以用同样方法移回。"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Move", "移动")) {
                    if let destination { data.setOrganization(destination, of: plan(destination).members) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(destination == nil)
                .accessibilityIdentifier("organization.move.confirm")
            }
            .padding(14)
        }
        .frame(width: 480, height: 420)
    }
}
