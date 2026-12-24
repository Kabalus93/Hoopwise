import SwiftUI
import PhotosUI

// FIRST RUN (LEDGER ONB-001, APP-002; the iPhone's OnboardingView): "Welcome to
// Hoopsidian" — your photo (from Photos or a file) and your name, Continue. On
// the Mac it opens only when nothing says who the coach is yet: a coach whose
// name already came over from iCloud is welcomed silently (the flag is set).

enum MacWelcome {
    static let key = "hasOnboarded"

    /// Whether to ask; a Mac whose store already names the coach never asks.
    @MainActor static func needed(_ data: DataManager) -> Bool {
        if UserDefaults.standard.bool(forKey: key) { return false }
        if !data.coach.name.trimmingCharacters(in: .whitespaces).isEmpty {
            UserDefaults.standard.set(true, forKey: key)
            return false
        }
        return true
    }
}

struct WelcomeSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var photo: Data?
    @State private var pickerItem: PhotosPickerItem?
    @State private var importing = false
    @FocusState private var nameFocused: Bool

    private var canContinue: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text(tr("Welcome to Hoopsidian", "欢迎来到 Hoopsidian")).font(.system(size: 28, weight: .bold))
                Text(tr("Tell us your name to get started", "请输入您的姓名")).foregroundStyle(.secondary)
            }
            Menu {
                Button(tr("From Photos…", "从照片库…")) { pickerItem = nil; showPicker = true }
                Button(tr("From a File…", "从文件…")) { importing = true }
                if photo != nil { Divider(); Button(tr("Remove Photo", "移除照片")) { photo = nil } }
            } label: {
                ZStack {
                    Circle().fill(Color.accentColor.opacity(0.12)).frame(width: 120, height: 120)
                    if let photo, let image = NSImage(data: photo) {
                        Image(nsImage: image).resizable().scaledToFill().frame(width: 116, height: 116).clipShape(Circle())
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: "camera.fill").font(.system(size: 28)).foregroundStyle(Color.accentColor)
                            Text(tr("Add Photo", "添加照片")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityIdentifier("welcome.photo")
            TextField(tr("Your name", "您的姓名"), text: $name)
                .textFieldStyle(.roundedBorder).font(.title3)
                .focused($nameFocused)
                .onSubmit { if canContinue { complete() } }
                .frame(width: 320)
                .accessibilityIdentifier("welcome.name")
            Button(tr("Continue", "继续"), action: complete)
                .buttonStyle(.borderedProminent).controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(!canContinue)
                .accessibilityIdentifier("welcome.continue")
        }
        .padding(32)
        .frame(width: 480)
        .interactiveDismissDisabled()
        .onAppear { nameFocused = true }
        .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { _, item in
            Task { if let item, let raw = try? await item.loadTransferable(type: Data.self) { photo = raw } }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            photo = try? Data(contentsOf: url)
        }
    }

    @State private var showPicker = false

    private func complete() {
        var coach = data.coach
        coach.name = name.trimmingCharacters(in: .whitespaces)
        if let photo { coach.profileImageData = photo }
        coach.updatedAt = Date()
        data.updateCoach(coach)
        UserDefaults.standard.set(true, forKey: MacWelcome.key)
        dismiss()
    }
}
