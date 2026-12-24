import SwiftUI
import SwiftData
import ClaudeWatchCore

struct NotificationSettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query private var rules: [NotificationRule]

    @AppStorage(Preferences.Key.pushoverEnabled) private var pushoverEnabled = false
    @AppStorage(Preferences.Key.nativeNotificationsEnabled) private var nativeEnabled = true
    @AppStorage(Preferences.Key.notificationSoundEnabled) private var soundEnabled = true
    @AppStorage(Preferences.Key.notificationsPausedUntil) private var pausedUntil = 0.0
    @AppStorage(Preferences.Key.notificationGroupingWindow) private var groupingWindow = Preferences.defaultGroupingWindow

    @State private var nativeTestError: String?

    private var orderedRules: [NotificationRule] {
        let order = ClaudeEventType.notifiable
        return rules
            .filter { $0.eventType != nil && $0.eventType != .activity }
            .sorted { (order.firstIndex(of: $0.eventType!) ?? .max) < (order.firstIndex(of: $1.eventType!) ?? .max) }
    }

    var body: some View {
        Form {
            Section("Channels") {
                Toggle(isOn: $pushoverEnabled) {
                    Text("Pushover")
                    if !appState.pushover.hasStoredCredentials {
                        Text("Add your Pushover keys below to use this channel.")
                    }
                }
                .disabled(!appState.pushover.hasStoredCredentials)
                Toggle("Native macOS notifications", isOn: $nativeEnabled)
                permissionNotice
                Toggle("Sound", isOn: $soundEnabled)
                Picker(selection: $groupingWindow) {
                    Text("Off").tag(0.0)
                    Text("5 seconds").tag(5.0)
                    Text("10 seconds").tag(10.0)
                    Text("30 seconds").tag(30.0)
                    Text("1 minute").tag(60.0)
                } label: {
                    Text("Group notifications")
                    Text("Notifications arriving within this time are combined into one, e.g. “10 sessions finished”.")
                }
                pauseControls
            }

            Section("Events") {
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 10) {
                    GridRow {
                        Text("Event").fontWeight(.medium)
                        Text("macOS").fontWeight(.medium).gridColumnAlignment(.center)
                        Text("Pushover").fontWeight(.medium).gridColumnAlignment(.center)
                        Text("Pushover Priority").fontWeight(.medium)
                        Text("")
                    }
                    Divider().gridCellUnsizedAxes(.horizontal)
                    ForEach(orderedRules) { rule in
                        RuleRow(rule: rule, availability: availability) { try? modelContext.save() }
                    }
                }
            }

            PushoverSettingsSection()

            Section("macOS Test") {
                Button("Send Test Notification") {
                    Task {
                        do {
                            try await appState.nativeNotifications.sendTestNotification()
                            nativeTestError = nil
                        } catch {
                            nativeTestError = error.localizedDescription
                        }
                    }
                }
                .disabled(!availability.permitted)
                if let nativeTestError {
                    Text(verbatim: nativeTestError).foregroundStyle(.statusFailed).font(.callout)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Notifications")
        .task { await appState.nativeNotifications.refreshAuthorization() }
    }

    private var availability: ChannelAvailability {
        ChannelAvailability(authorization: appState.nativeNotifications.authorization,
                            nativeEnabled: nativeEnabled,
                            pushoverEnabled: pushoverEnabled,
                            hasPushoverCredentials: appState.pushover.hasStoredCredentials)
    }

    @ViewBuilder
    private var permissionNotice: some View {
        switch appState.nativeNotifications.authorization {
        case .notDetermined:
            LabeledContent {
                Button("Allow Notifications…") {
                    Task { await appState.nativeNotifications.requestAuthorizationIfNeeded() }
                }
            } label: {
                Label("macOS has not allowed notifications yet.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.statusWaiting)
            }
        case .denied:
            LabeledContent {
                Button("Open System Settings…") { appState.nativeNotifications.openSystemNotificationSettings() }
            } label: {
                Label("Notifications are turned off in System Settings.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.statusWaiting)
            }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var pauseControls: some View {
        if Preferences.isPaused(pausedUntil: pausedUntil) {
            HStack {
                PausedLabel(pausedUntil: pausedUntil)
                Spacer()
                Button("Resume") { appState.resumeNotifications() }
            }
        } else {
            LabeledContent("Pause") {
                Menu("Pause Notifications") {
                    Button("For 1 Hour") { appState.pauseNotifications(for: 3600) }
                    Button("For 4 Hours") { appState.pauseNotifications(for: 4 * 3600) }
                    Button("Until Resumed") { appState.pauseNotifications(for: nil) }
                }
                .fixedSize()
            }
        }
    }
}

private struct RuleRow: View {
    @Bindable var rule: NotificationRule
    let availability: ChannelAvailability
    let onChange: () -> Void
    @State private var showOptions = false

    var body: some View {
        GridRow {
            Text(eventName)
            Toggle("\(eventName): macOS notification", isOn: $rule.sendNativeNotification).labelsHidden()
                .disabled(!availability.native)
                .accessibilityLabel("\(eventName): macOS notification")
                .onChange(of: rule.sendNativeNotification) { changed() }
            Toggle("\(eventName): Pushover notification", isOn: $rule.sendPushover).labelsHidden()
                .disabled(!availability.pushover)
                .accessibilityLabel("\(eventName): Pushover notification")
                .onChange(of: rule.sendPushover) { changed() }
            Picker("\(eventName): Pushover priority", selection: $rule.pushoverPriority) {
                Text("Lowest").tag(-2)
                Text("Low").tag(-1)
                Text("Normal").tag(0)
                Text("High").tag(1)
            }
            .labelsHidden()
            .fixedSize()
            .disabled(!rule.sendPushover || !availability.pushover)
            .accessibilityLabel("\(eventName): Pushover priority")
            .onChange(of: rule.pushoverPriority) { onChange() }
            Button {
                showOptions.toggle()
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .buttonStyle(.borderless)
            .help("Content options")
            .accessibilityLabel("\(eventName): content options")
            .popover(isPresented: $showOptions, arrowEdge: .trailing) {
                Form {
                    Toggle("Include project name", isOn: $rule.includeProjectName)
                    Toggle("Include account alias", isOn: $rule.includeAccountAlias)
                    Toggle("Include message preview", isOn: $rule.includeMessagePreview)
                    Toggle("Play sound", isOn: $rule.playNativeSound)
                }
                .padding()
                .frame(width: 260)
                .onDisappear { onChange() }
            }
        }
    }

    private var eventName: String { rule.eventType?.displayName ?? rule.eventTypeRaw }

    private func changed() {
        rule.updateEnabledFromChannels()
        onChange()
    }
}

/// Whether the per-event switches of a channel can have any effect.
struct ChannelAvailability: Equatable {
    /// macOS allows ClaudeWatch to post notifications.
    let permitted: Bool
    let native: Bool
    let pushover: Bool

    init(authorization: NativeNotificationService.Authorization, nativeEnabled: Bool,
         pushoverEnabled: Bool, hasPushoverCredentials: Bool) {
        permitted = authorization == .authorized || authorization == .provisional
        native = permitted && nativeEnabled
        pushover = pushoverEnabled && hasPushoverCredentials
    }
}
