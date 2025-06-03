import Cocoa
import FlutterMacOS
import UserNotifications

@main
class AppDelegate: FlutterAppDelegate, UNUserNotificationCenterDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)
    // Request authorization for notifications (alerts, badge, sound)
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
      if let error = error {
        NSLog("Notification authorization error: \(error)")
      }
      NSLog("Notification permission granted: \(granted)")
    }
    // Set UNUserNotificationCenter delegate to show notifications when app is in foreground
    UNUserNotificationCenter.current().delegate = self
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  // Show notification even if app is running in foreground
  func userNotificationCenter(_ center: UNUserNotificationCenter,
                              willPresent notification: UNNotification,
                              withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    #if os(macOS)
    let options: UNNotificationPresentationOptions
    if #available(macOS 11.0, *) {
      options = [.banner, .list, .sound]
    } else {
      options = [.alert, .sound]
    }
    completionHandler(options)
    #else
    completionHandler([.alert, .sound])
    #endif
  }
}
