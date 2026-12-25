import SwiftUI
import AppKit

final class ApplicationDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}

@main struct MiXiaApp: App {
    @NSApplicationDelegateAdaptor(ApplicationDelegate.self) var delegate
    @StateObject private var session = Session()
    var body: some Scene {
        Window("密匣", id: "main") {
            RootView(session: session)
                .frame(minWidth: 920, minHeight: 570)
                .tint(session.skin.deep)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1184, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建账号") { session.add() }.keyboardShortcut("n")
                    .disabled(!available)
                Button("新建 API 密钥") { session.add(.apiKey) }.keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(!available)
                Button("搜索记录") { session.menuOpen = false; session.find = UUID() }.keyboardShortcut("f")
                    .disabled(!available)
                Divider()
                Button("锁定密码库") { session.lock() }.keyboardShortcut("l")
                    .disabled(session.vault == nil)
            }
        }
    }
    var available: Bool { session.vault != nil && session.editor == nil && session.deletion == nil }
}

struct RootView: View {
    @ObservedObject var session: Session
    var body: some View {
        Group {
            if session.vault == nil {
                Welcome(session: session).id(session.lockID)
            } else {
                VaultWindow(session: session)
            }
        }
        .ignoresSafeArea()
        .opacity(session.privacyCover ? 0 : 1)
        .accessibilityHidden(session.privacyCover)
        .allowsHitTesting(!session.privacyCover)
        .overlay {
            if session.privacyCover {
                Label("密匣已隐藏", systemImage: "lock.fill").foregroundStyle(Color.muted)
            }
        }
        .onAppear {
            session.startMonitoring()
            for window in NSApp.windows { window.isRestorable = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            session.becameActive()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            session.resignedActive()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            session.lock()
        }
        .onDisappear { session.clipboard.clear() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)) { _ in session.lock() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidSleepNotification)) { _ in session.lock() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidResignActiveNotification)) { _ in session.lock() }
        .onReceive(DistributedNotificationCenter.default().publisher(for: .init("com.apple.screenIsLocked"))) { _ in session.lock() }
    }
}
