import SwiftUI

// RECLASSIFY CONTRACTS (LEDGER REV-012…015): tick the athletes who really are
// private clients; every other private contract becomes group billing (no
// bundle, no price, nothing charged). Asked before it happens — it cannot be
// undone from inside the app.

struct ReclassifySheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var keeping: Set<UUID> = []
    @State private var query = ""
    @State private var confirming = false

    private var candidates: [Student] {
        let ids = Set(data.contracts.filter { $0.kind.isPrivate }.map(\.studentId))
        return data.students.filter { ids.contains($0.id) }
            .filter { query.isEmpty || $0.matchesSearch(query) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var flips: [Contract] { data.contractsToReclassify(keeping: keeping) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                stat("\(Set(data.contracts.filter { $0.kind.isPrivate }.map(\.studentId)).count)", tr("Private now", "目前私教"), .primary)
                stat("\(keeping.count)", tr("Keeping", "保留"), .green)
                stat("\(flips.count)", tr("Will become group", "将改为团体"), flips.isEmpty ? .secondary : .orange)
            }
            .padding(.vertical, 12)
            Divider()
            TextField(tr("Search athletes", "搜索学员"), text: $query).textFieldStyle(.roundedBorder).padding(12)
            List(candidates) { s in
                Toggle(isOn: Binding(get: { keeping.contains(s.id) }, set: { on in
                    if on { keeping.insert(s.id) } else { keeping.remove(s.id) }
                })) {
                    HStack(spacing: 8) {
                        AthleteAvatar(student: s, size: 24)
                        Text(s.primaryDisplayName)
                        if let second = s.secondaryNameLine { Text(second).foregroundStyle(.secondary) }
                    }
                }
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("reclassify.keep")
            }
            .listStyle(.inset)
            Text(tr("Tick the athletes who really are private clients. Every other private contract becomes a group contract.",
                    "勾选真正的私教学员。其他私教合同都会改为团体合同。"))
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12).padding(.top, 6)
            Divider().padding(.top, 6)
            HStack {
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Apply…", "应用…")) { confirming = true }
                    .keyboardShortcut(.defaultAction)
                    .disabled(flips.isEmpty)
                    .accessibilityIdentifier("reclassify.apply")
            }
            .padding(14)
        }
        .frame(width: 520, height: 600)
        .confirmationDialog(tr("Reclassify \(flips.count) contracts?", "重新归类 \(flips.count) 份合同？"),
                            isPresented: $confirming, titleVisibility: .visible) {
            Button(tr("Reclassify", "重新归类"), role: .destructive) {
                data.reclassifyPrivateContracts(keeping: keeping)
                dismiss()
            }
        } message: {
            Text(tr("\(Set(flips.map(\.studentId)).count) athletes move to group billing. Bundle counts and per-session prices on those contracts are cleared. This cannot be undone.",
                    "\(Set(flips.map(\.studentId)).count) 名学员改为团体计费，这些合同的套餐课时和单价会被清除。无法撤销。"))
        }
    }

    private func stat(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(tint)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
