//
//  UserNotification.swift
//  BibelApp
//
//  Created by Philobatir Yanny on 21.11.24.
//


import UserNotifications

func listAllPendingNotifications() {
    UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
        for request in requests {
            print("Benachrichtigung geplant mit ID: \(request.identifier)")
        }
        print("Anzahl geplanter Benachrichtigungen: \(requests.count)")
    }
}

// Rufe die Funktion an einer passenden Stelle auf:
listAllPendingNotifications()
