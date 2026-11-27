import BandalertsCore
import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var newLabel = ""
    @State private var newKey = ""
    @State private var isAdding = false
    @State private var addError: String?
    @State private var pendingRemoval: Account?

    var body: some View {
        Form {
            Section("Accounts") {
                if model.accounts.isEmpty {
                    Text("No accounts yet.").foregroundStyle(.secondary)
                }
                ForEach(model.accounts) { account in
                    AccountSettingsRow(account: account) { pendingRemoval = account }
                }
                .onMove { model.move(from: $0, to: $1) }
            }

            Section {
                TextField("Name", text: $newLabel, prompt: Text("e.g. Main product"))
                SecureField("Restricted key", text: $newKey, prompt: Text("rk_live_…"))
                if let addError {
                    Text(addError)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }
                HStack {
                    Spacer()
                    if isAdding { ProgressView().controlSize(.small) }
                    Button("Check & Add") { add() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(isAdding || newLabel.isEmpty || newKey.isEmpty)
                }
            } header: {
                Text("Add account")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("In Stripe: Developers → API keys → Create restricted key. Set **Balance**, **Charges** and **Subscriptions** to Read, leave everything else as None.")
                    Text("The key is checked against Stripe, then stored only in your Keychain.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .frame(minHeight: 380)
        .confirmationDialog(
            "Remove \(pendingRemoval?.label ?? "account")?",
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            presenting: pendingRemoval
        ) { account in
            Button("Remove", role: .destructive) { model.removeAccount(account.id) }
        } message: { _ in
            Text("Its key is deleted from your Keychain. The key itself stays valid in Stripe until you revoke it there.")
        }
    }

    private func add() {
        isAdding = true
        addError = nil
        let label = newLabel, key = newKey
        Task {
            defer { isAdding = false }
            do {
                try await model.addAccount(label: label, key: key)
                newLabel = ""
                newKey = ""
            } catch {
                addError = Redact.secrets(in: error.localizedDescription)
            }
        }
    }
}

private struct AccountSettingsRow: View {
    @Environment(AppModel.self) private var model
    let account: Account
    let onRemove: () -> Void
    @State private var label = ""

    var body: some View {
        HStack {
            TextField("Name", text: $label)
                .labelsHidden()
                .textFieldStyle(.plain)
                .onSubmit { model.rename(account.id, to: label) }
            if account.isTestMode {
                Text("TEST")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(.orange.opacity(0.2), in: Capsule())
                    .foregroundStyle(.orange)
            }
            if let error = model.readings[account.id]?.net.lastError {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help(error)
            }
            Spacer()
            Button(role: .destructive, action: onRemove) {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help("Remove account")
        }
        .onAppear { label = account.label }
    }
}

/// Settings lives in a plain AppKit window so it can be opened from the menu bar, the panel, and at launch.
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?

    func show(model: AppModel) {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView().environment(model))
            let w = NSWindow(contentViewController: host)
            w.title = "Band Alerts Settings"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
