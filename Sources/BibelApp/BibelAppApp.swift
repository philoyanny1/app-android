#if canImport(SwiftUI)
import SwiftUI

#if !SKIP
import UIKit
import UserNotifications
import FirebaseCore
import FirebaseAuth
import FirebaseMessaging
import FirebaseFirestore
#endif

// =========================
// ANDROID (Skip) APP ENTRY
// =========================
#if SKIP
@main
struct BibelAppApp: App {
    @StateObject private var userSession = UserSession()

    var body: some Scene {
        WindowGroup {
            // Kein AppDelegate, kein preferredColorScheme, nur pures SwiftUI
            if userSession.isEventMode || userSession.isLoggedIn {
                ContentView()
            } else {
                LoginView()
            }
            .environmentObject(userSession)
        }
    }
}
#else
// =========================
// iOS APP ENTRY
// =========================
@main
struct BibelAppApp: App {
    @StateObject private var userSession = UserSession()
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            if userSession.isEventMode || userSession.isLoggedIn {
                ContentView()
            } else {
                LoginView()
            }
            .environmentObject(userSession)
            .preferredColorScheme(.light)   // iOS only
        }
    }
}

// iOS AppDelegate (Push/Firebase)
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    var orientationLock: UIInterfaceOrientationMask = .all
    private let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        FirebaseApp.configure()
        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().delegate = self
        requestNotificationPermission()
        return true
    }

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
            if granted {
                DispatchQueue.main.async {
                    UIApplication.shared.registerForRemoteNotifications()
                }
            }
        }
    }

    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .badge, .sound])
    }

    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let token = fcmToken else { return }

        if let userId = Auth.auth().currentUser?.uid {
            Firestore.firestore().collection("users").document(userId).setData([
                "fcmToken": token,
                "lastTokenUpdate": FieldValue.serverTimestamp()
            ], merge: true)
        }

        updateStudentTokens(token: token)
    }

    private func updateStudentTokens(token: String) {
        let defaults = UserDefaults.standard
        for (key, _) in defaults.dictionaryRepresentation() where key.hasPrefix("studentClass-") {
            let classID = String(key.dropFirst("studentClass-".count))
            registerStudentToken(classID: classID, token: token)
        }
    }

    private func registerStudentToken(classID: String, token: String) {
        Firestore.firestore()
            .collection("classes").document(classID)
            .collection("studentTokens").document(deviceID)
            .setData([
                "token": token,
                "deviceID": deviceID,
                "lastUpdated": FieldValue.serverTimestamp(),
                "platform": "iOS",
                "appVersion": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown",
                "isActive": true
            ], merge: true) { error in
                if let error = error {
                    print("Token-Registrierung fehlgeschlagen: \(error.localizedDescription)")
                } else {
                    print("✅ Token registriert für Klasse \(classID)")
                    UserDefaults.standard.setValue(true, forKey: "studentClass-\(classID)")
                }
            }
    }

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        orientationLock
    }
}
#endif
#endif
