import AppKit
import SwiftUI
import ClaudeWatchCore

extension SessionStatus {
    var symbol: String {
        switch self {
        case .running: return "circle.dotted.circle"
        case .needsInput: return "questionmark.bubble.fill"
        case .waitingForPermission: return "lock.fill"
        case .waitingForPlanApproval: return "list.clipboard.fill"
        case .finished: return "checkmark.circle.fill"
        case .failed: return "xmark.octagon.fill"
        case .unknown: return "circle.dashed"
        }
    }

    var tint: Color {
        switch self {
        case .running: return .statusRunning
        case .needsInput, .waitingForPermission, .waitingForPlanApproval: return .statusWaiting
        case .finished: return .statusFinished
        case .failed: return .statusFailed
        case .unknown: return .secondaryText
        }
    }
}

extension ClaudeEventType {
    var symbol: String {
        switch self {
        case .sessionStarted: return "play.circle"
        case .activity: return "bolt.horizontal.circle"
        case .needsInput: return "questionmark.bubble"
        case .permissionRequired: return "lock"
        case .planApprovalRequired: return "list.clipboard"
        case .finished: return "checkmark.circle"
        case .failed: return "xmark.octagon"
        case .sessionEnded: return "stop.circle"
        case .idle: return "moon.zzz"
        }
    }
}

struct StatusLabel: View {
    let status: SessionStatus

    var body: some View {
        Label(status.displayName, systemImage: status.symbol)
            .foregroundStyle(status.tint)
    }
}

struct SessionRow: View {
    let session: ClaudeSession
    /// Explicit colors do not adapt to the selection highlight (`backgroundProminence`
    /// stays standard here), so a selected row uses the system's label color instead.
    let isSelected: Bool

    private func style(_ color: Color) -> AnyShapeStyle {
        isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(color)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: session.status.symbol)
                .foregroundStyle(style(session.status.tint))
                .frame(width: 16)
                .accessibilityLabel(session.status.displayName)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(verbatim: session.projectName)
                        .fontWeight(session.requiresAttention ? .semibold : .regular)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(session.projectName)
                    Spacer()
                    Text(session.updatedAt, style: .relative)
                        .font(.caption)
                        .foregroundStyle(style(.secondaryText))
                        .monospacedDigit()
                }
                HStack(spacing: 4) {
                    Text(verbatim: session.displayAccount)
                    Text("·")
                    Text(session.status.displayName)
                        .foregroundStyle(style(session.status.tint))
                    if session.source != .local {
                        Text("·")
                        Text(session.source.displayName)
                    }
                }
                .font(.caption)
                .foregroundStyle(style(.secondaryText))
                .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Title of an empty state. The system renders it gray, below 4.5:1 in light mode.
struct EmptyStateLabel: View {
    let title: LocalizedStringKey
    let systemImage: String

    var body: some View {
        Label {
            Text(title).foregroundStyle(Color.primary)
        } icon: {
            Image(systemName: systemImage)
        }
    }
}

/// Warns where it matters that macOS will not show notifications, with the way to fix it.
struct NotificationPermissionNotice: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        switch appState.nativeNotifications.authorization {
        case .notDetermined:
            LabeledContent {
                Button("Allow Notifications…") {
                    Task { await appState.nativeNotifications.requestAuthorizationIfNeeded() }
                }
            } label: {
                warning("macOS has not allowed notifications yet.")
            }
        case .denied:
            LabeledContent {
                Button("Open System Settings…") { appState.nativeNotifications.openSystemNotificationSettings() }
            } label: {
                warning("Notifications are turned off in System Settings.")
            }
        default:
            EmptyView()
        }
    }

    private func warning(_ text: LocalizedStringKey) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.statusWaiting)
    }
}

/// Listener and pause status shown at the bottom of the sidebar.
struct StatusFooter: View {
    @Environment(AppState.self) private var appState
    @AppStorage(Preferences.Key.notificationsPausedUntil) private var pausedUntil = 0.0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ListenerStatusLabel(state: appState.listener.state)
            if Preferences.isPaused(pausedUntil: pausedUntil) {
                PausedLabel(pausedUntil: pausedUntil)
            }
        }
        .font(.caption)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PausedLabel: View {
    let pausedUntil: Double

    var body: some View {
        if pausedUntil >= Preferences.pausedIndefinitely {
            Label("Notifications paused", systemImage: "bell.slash.fill")
                .foregroundStyle(.statusWaiting)
        } else {
            Label {
                Text("Paused until \(Date(timeIntervalSince1970: pausedUntil), style: .time)")
            } icon: {
                Image(systemName: "bell.slash.fill")
            }
            .foregroundStyle(.statusWaiting)
        }
    }
}

struct ListenerStatusLabel: View {
    let state: ClaudeEventListener.State

    var body: some View {
        switch state {
        case .running(let port):
            Label {
                Text(verbatim: "Running on 127.0.0.1:\(port)")
            } icon: {
                Image(systemName: "circle.fill").foregroundStyle(.statusFinished)
            }
        case .starting(let port):
            Label {
                Text(verbatim: "Starting on port \(port)…")
            } icon: {
                Image(systemName: "circle.fill").foregroundStyle(.yellow)
            }
        case .stopped:
            Label {
                Text("Listener stopped")
            } icon: {
                Image(systemName: "circle.fill").foregroundStyle(.secondaryText)
            }
        case .failed(_, let message):
            Label {
                Text(verbatim: message)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.statusFailed)
            }
        }
    }
}
