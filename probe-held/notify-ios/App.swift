import SwiftUI
import UserNotifications

final class Shows: NSObject, UNUserNotificationCenterDelegate {
  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
    done([.list, .banner])
  }
}

let shows = Shows()

@main struct NotePctApp: App {
  @State private var state = "waiting"
  var body: some Scene {
    WindowGroup {
      Text(state).accessibilityIdentifier("state").task {
        let center = UNUserNotificationCenter.current()
        center.delegate = shows
        var errors: [String] = []
        let granted = (try? await center.requestAuthorization(options: [.alert, .provisional])) ?? false
        let texts = ["5% off", "a %d b %1$@ c %", "100%% %%@ %%s %%%% done", "50%% done", "100% %@ %s %% done", "50% done"]
        for (at, text) in texts.enumerated() {
          let content = UNMutableNotificationContent()
          content.title = "T\(at)"
          content.body = "B\(at): " + text
          content.threadIdentifier = "t\(at)"
          do { try await center.add(UNNotificationRequest(identifier: "n\(at)", content: content, trigger: nil)) } catch { errors.append("\(error)") }
        }
        try? await Task.sleep(for: .seconds(4))
        let list = await center.deliveredNotifications().map(\.request.content.body).sorted().joined(separator: " / ")
        state = "granted \(granted); delivered \(list); errors \(errors)"
      }
    }
  }
}
