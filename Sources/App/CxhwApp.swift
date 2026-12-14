import SwiftUI
import UserNotifications

@main
struct CxhwApp: App {
    @State private var store = AppStore.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                MainView()
                    .toolbar(.hidden, for: .navigationBar)
            }
            .environment(store)
            .task {
                NotificationDelegate.register()
                await store.rescheduleRemindersOnForeground()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task {
                        await store.rescheduleRemindersOnForeground()
                    }
                }
            }
        }
    }
}

private final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    private static let shared = NotificationDelegate()

    static func register() {
        UNUserNotificationCenter.current().delegate = shared
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}
