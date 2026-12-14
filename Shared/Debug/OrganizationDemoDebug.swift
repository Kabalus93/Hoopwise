import Foundation

#if DEBUG
/// HOOPWISE_DEMO_ORG=1 | clear — DEMO STORE ONLY (ORGANIZATIONS.md): adds a
/// second organization, "Lakeside Hoops", and moves the first active group
/// class (with its athletes in no other class) into it, so two organizations
/// can be looked at on the simulator. `clear` moves everything back home and
/// deletes it. Never runs on a store that syncs.
@MainActor
enum OrganizationDemoDebug {
    static func runIfRequested(dataManager dm: DataManager) {
        guard let mode = ProcessInfo.processInfo.environment["HOOPWISE_DEMO_ORG"],
              ScreenshotStore.url != nil else { return }
        let existing = OrganizationStore.organizations.first { !$0.isHome }
        if mode == "clear" {
            guard let org = existing else { return }
            let scope = dm.organizationScope
            var members: [OrganizationMember] = []
            members += dm.students.filter { scope.of($0) == org.id }.map { .student($0.id) }
            members += dm.programs.filter { scope.of($0) == org.id }.map { .program($0.id) }
            members += dm.teams.filter { scope.of($0) == org.id }.map { .team($0.id) }
            members += dm.locations.filter { scope.of($0) == org.id }.map { .location($0.id) }
            members += dm.staffCoaches.filter { scope.of($0) == org.id }.map { .staffCoach($0.id) }
            members += dm.sessionEvents.filter { $0.programId == nil && scope.of($0) == org.id }.map { .session($0.id) }
            dm.setOrganization(nil, of: members)
            dm.setOrganizationSelection(.all)
            dm.deleteOrganization(org.id)
            return
        }
        guard existing == nil else { return }
        var identity = OrganizationIdentity()
        identity.name = "Lakeside Hoops"
        identity.chineseName = "湖畔篮球"
        identity.shortName = "LH"
        identity.colorHex = "#F5821F"
        let id = dm.addOrganization(identity)
        guard let program = dm.programs.first(where: { $0.status == .active && $0.programType == .group }) else { return }
        dm.setOrganization(id, of: dm.organizationMovePlan(forProgram: program, to: id).members)
    }
}
#endif
