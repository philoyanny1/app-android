#if canImport(SwiftUI)
//
//  NewsNotificationManager.swift
//  BibelApp
//
//  Created by Philobatir Yanny on 06.01.25.
//

import Foundation
import UserNotifications
import FirebaseFirestore

class NewsNotificationManager {
    static let shared = NewsNotificationManager()
    private let db = Firestore.firestore()
    
    private init() {}
    
    func requestNotificationPermissions() {
        // Explizite Typangabe für Skip
        let opts: UNAuthorizationOptions = [.alert, .sound, .badge]
        UNUserNotificationCenter.current().requestAuthorization(options: opts) { granted, error in
            if granted {
                print("Notification permissions granted")
            } else if let error = error {
                print("Error requesting notification permissions: \(error.localizedDescription)")
            }
        }
    }
    
    func sendNewsNotification(title: String, content: String) {
        // Create notification content
        let notificationContent = UNMutableNotificationContent()
        notificationContent.title = "Neue Nachricht"
        notificationContent.body = "\(title): \(content)"
        notificationContent.sound = UNNotificationSound.default  // expliziter Typ
        
        // Create immediate trigger
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        
        // Create request
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: notificationContent,
            trigger: trigger
        )
        
        // Add notification request
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Error scheduling notification: \(error.localizedDescription)")
            }
        }
    }
    
    func notifyTeachers(schoolID: String, newsTitle: String, newsContent: String) {
        db.collection("users")
            .whereField("schoolID", isEqualTo: schoolID)
            .whereField("role", isEqualTo: "teacher")
            .getDocuments { snapshot, error in
                if let error = error {
                    print("Error fetching teachers: \(error.localizedDescription)")
                    return
                }
                self.sendNewsNotification(title: newsTitle, content: newsContent)
            }
    }
}
#endif
