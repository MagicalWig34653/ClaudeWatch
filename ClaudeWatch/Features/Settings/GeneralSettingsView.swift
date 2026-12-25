import AppKit
import ServiceManagement
import SwiftUI

struct GeneralSettingsView: View {
    @Environment(AppState.self) private var appState
    @AppStorage(Preferences.Key.showMenuBarItem) private var showMenuBarItem = true
    @AppStorage(Preferences.Key.historyRetentionDays) private var retentionDays = Preferences.defaultRetentionDays
    @AppStorage(Preferences.Key.listenerPort) private var listenerPort = Preferences.defaultListenerPort
    @AppStorage(Preferences.Key.cswapPathOverride) private var cswapPath = ""

    @State private var portText = ""

    var body: some View {
        Form {
            Section("General") {
                Toggle("Launch ClaudeWatch at login", isOn: Binding(
                    get: { appState.launchAtLogin.isEnabled },
                    set: { appState.launchAtLogin.setEnabled($0) }
                ))
                launchAtLoginStatus
                Toggle("Show menu bar item", isOn: $showMenuBarItem)
                Picker("History retention", selection: $retentionDays) {
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                    Text("90 days").tag(90)
                    Text("1 year").tag(365)
                    Text("Forever").tag(0)
                }
                .onChange(of: retentionDays) { appState.runRetention() }
            }

            Section("Local Listener") {
                LabeledContent("Status") { ListenerStatusLabel(state: appState.listener.state) }
                LabeledContent("Port") {
                    HStack {
                        TextField("Port", text: $portText)
                            .labelsHidden()
                            .frame(width: 80)
                            .onSubmit(applyPort)
                        Button("Apply", action: applyPort)
                            .disabled(parsedPort == nil || (parsedPort == listenerPort && appState.listener.isRunning))
                    }
                }
                if parsedPort == nil {
                    Text("Enter a port between 1024 and 65535.").font(.callout).foregroundStyle(.statusFailed)
                }
                LabeledContent("Events received") {
                    Text(verbatim: "\(appState.listener.acceptedCount) accepted, \(appState.listener.rejectedCount) rejected")
                        .foregroundStyle(.secondaryText)
                }
                HStack {
                    Button("Send Test Event") { Task { await appState.sendTestEvent() } }
                    testEventStatus
                }
            }

            ClaudeCodeSection(port: listenerPort)

            Section("cswap") {
                TextField("cswap path", text: $cswapPath, prompt: Text("Detect automatically").foregroundStyle(.secondaryText))
                Text("Leave empty to search ~/.local/bin, Homebrew and your login shell’s PATH.")
                    .font(.callout)
                    .foregroundStyle(.secondaryText)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .onAppear {
            portText = String(listenerPort)
            appState.launchAtLogin.refresh()
        }
    }

    private var parsedPort: Int? {
        guard let value = Int(portText.trimmingCharacters(in: .whitespaces)), (1024...65535).contains(value) else { return nil }
        return value
    }

    private func applyPort() {
        guard let port = parsedPort else { return }
        listenerPort = port
        appState.startListener()
    }

    @ViewBuilder
    private var launchAtLoginStatus: some View {
        let service = appState.launchAtLogin
        if let error = service.lastError {
            Text(verbatim: error).font(.callout).foregroundStyle(.statusFailed)
        }
        if service.status == .requiresApproval {
            HStack {
                Text(service.statusDescription).font(.callout).foregroundStyle(.secondaryText)
                Button("Open Login Items…") { service.openLoginItemsSettings() }
            }
        }
    }

    @ViewBuilder
    private var testEventStatus: some View {
        switch appState.testEventStatus {
        case .idle:
            EmptyView()
        case .sending:
            ProgressView().controlSize(.small)
        case .sent:
            Label("Test event accepted by the listener", systemImage: "checkmark.circle.fill").foregroundStyle(.statusFinished)
        case .failed(let message):
            Label {
                Text(verbatim: message)
            } icon: {
                Image(systemName: "xmark.octagon.fill")
            }
            .foregroundStyle(.statusFailed)
        }
    }
}

private struct ClaudeCodeSection: View {
    @Environment(AppState.self) private var appState
    let port: Int
    @AppStorage(Preferences.Key.nativeNotificationsEnabled) private var nativeEnabled = true
    @State private var confirmDisconnect = false

    var body: some View {
        Section {
            if HookConnection.isSandboxed {
                Text("This App Store version cannot set up Claude Code itself. Use the DMG from GitHub, or follow the manual steps in the online guide.")
                Link("Open the Setup Guide", destination: URL(string: "https://github.com/MagicalWig34653/ClaudeWatch#connect-claude-code")!)
            } else {
                LabeledContent("Status") { status }
                if appState.hookState != .installed {
                    Button(appState.hookState == .outdated ? "Update Connection" : "Connect Claude Code") {
                        Task { await appState.connectClaudeCode() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                if appState.hookState != .notInstalled {
                    if nativeEnabled {
                        NotificationPermissionNotice()
                    }
                    Button("Disconnect Claude Code…", role: .destructive) { confirmDisconnect = true }
                        .confirmationDialog("Disconnect Claude Code?", isPresented: $confirmDisconnect) {
                            Button("Disconnect", role: .destructive) { appState.disconnectClaudeCode() }
                        } message: {
                            Text("ClaudeWatch is removed from your Claude Code settings and sessions no longer report here. Your other settings and the recorded history stay.")
                        }
                }
                if let error = appState.hookError {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.statusFailed)
                }
            }
        } header: {
            Text("Claude Code")
        } footer: {
            Text("Connecting adds ClaudeWatch to your Claude Code settings so that sessions report here. Your other settings stay as they are, and a backup copy is saved next to the file.")
                .foregroundStyle(.secondaryText)
        }
        .onAppear { appState.refreshHookState() }
        .onChange(of: port) { appState.refreshHookState() }
    }

    @ViewBuilder
    private var status: some View {
        switch appState.hookState {
        case .installed:
            Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.statusFinished)
        case .outdated:
            Label("Needs an update", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.statusWaiting)
        case .notInstalled:
            Label("Not connected", systemImage: "circle.dashed").foregroundStyle(.secondaryText)
        }
    }
}
