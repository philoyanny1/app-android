#if canImport(SwiftUI)
import Foundation
import UserNotifications
import FirebaseFirestore

class WeeklyNotificationManager {
    
    static let shared = WeeklyNotificationManager()
    private let db = Firestore.firestore()
    
    private init() {}
    
    func scheduleWeeklyNotifications(for teacherID: String) {
        let notificationCenter = UNUserNotificationCenter.current()
        
        // Request notification permissions
        notificationCenter.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if granted {
                self.fetchClasses(for: teacherID) { classIDs in
                    self.fetchLessonsAndAttendance(for: classIDs) { messages in
                        self.scheduleNotification(messages: messages)
                    }
                }
            } else if let error = error {
                print("Error requesting notification permissions: \(error.localizedDescription)")
            } else {
                print("Notification permission not granted.")
            }
        }
    }
    
    private func fetchClasses(for teacherID: String, completion: @escaping ([String]) -> Void) {
        db.collection("classes")
            .whereField("teacherIds", arrayContains: teacherID)
            .getDocuments { snapshot, error in
                if let error = error {
                    print("Fehler beim Abrufen der Klassen: \(error.localizedDescription)")
                    completion([])
                    return
                }
                
                let classIDs = snapshot?.documents.map { $0.documentID } ?? []
                print("Gefundene Klassen für Lehrer \(teacherID): \(classIDs)")
                completion(classIDs)
            }
    }
    
    private func fetchLessonsAndAttendance(for classIDs: [String], completion: @escaping ([String]) -> Void) {
        var messages: [String] = []
        let dispatchGroup = DispatchGroup()
        
        for classID in classIDs {
            dispatchGroup.enter()
            
            // Abrufen der letzten zwei Lektionen für die Klasse
            db.collection("classes").document(classID).collection("lessons")
                .order(by: "date", descending: true)
                .limit(to: 2)
                .getDocuments { snapshot, error in
                    if let error = error {
                        print("Fehler beim Abrufen der Lektionen für Klasse \(classID): \(error.localizedDescription)")
                        dispatchGroup.leave()
                        return
                    }
                    
                    guard let lessons = snapshot?.documents else {
                        print("Keine Lektionen für Klasse \(classID) gefunden.")
                        dispatchGroup.leave()
                        return
                    }
                    
                    print("Sortierte Lektionen für Klasse \(classID): \(lessons.count)")
                    
                    for lesson in lessons {
                        let lessonID = lesson.documentID
                        dispatchGroup.enter()
                        
                        // Abrufen der Anwesenheitsdaten für die Lektion
                        self.db.collection("classes").document(classID)
                            .collection("lessons").document(lessonID)
                            .collection("attendance")
                            .getDocuments { attendanceSnapshot, attendanceError in
                                if let attendanceError = attendanceError {
                                    print("Fehler beim Abrufen der Anwesenheitsdaten für Lektion \(lessonID): \(attendanceError.localizedDescription)")
                                    dispatchGroup.leave()
                                    return
                                }
                                
                                guard let attendanceDocuments = attendanceSnapshot?.documents else {
                                    print("Keine Anwesenheitsdaten für Lektion \(lessonID) gefunden.")
                                    dispatchGroup.leave()
                                    return
                                }
                                
                                let absentStudentIds = attendanceDocuments
                                    .filter { $0.data()["status"] as? String == "absent" }
                                    .compactMap { $0.data()["studentId"] as? String }
                                
                                print("Abwesende Schüler-IDs für Lektion \(lessonID): \(absentStudentIds)")
                                
                                guard !absentStudentIds.isEmpty else {
                                    print("Keine abwesenden Schüler für Lektion \(lessonID).")
                                    dispatchGroup.leave()
                                    return
                                }
                                
                                // Abrufen der Schülernamen unter der jeweiligen Klasse
                                var absentStudentNames: [String] = []
                                let studentDispatchGroup = DispatchGroup()
                                
                                for studentId in absentStudentIds {
                                    studentDispatchGroup.enter()
                                    
                                    self.db.collection("classes").document(classID)
                                        .collection("students").document(studentId)
                                        .getDocument { studentSnapshot, studentError in
                                            if let studentError = studentError {
                                                print("Fehler beim Abrufen des Schülers mit ID \(studentId): \(studentError.localizedDescription)")
                                            } else if let studentData = studentSnapshot?.data(),
                                                      let studentName = studentData["name"] as? String {
                                                absentStudentNames.append(studentName)
                                                print("Schüler gefunden: \(studentName)")
                                            } else {
                                                print("Kein Schüler mit ID \(studentId) gefunden.")
                                            }
                                            
                                            studentDispatchGroup.leave()
                                        }
                                }
                                
                                studentDispatchGroup.notify(queue: .main) {
                                    if !absentStudentNames.isEmpty {
                                        let message = "In deiner Klasse \(classID) waren folgende Schüler die letzten 2 Wochen nicht da: \(absentStudentNames.joined(separator: ", "))"
                                        
                                        // Nachricht nur hinzufügen, wenn sie sich geändert hat
                                        if let existingMessageIndex = messages.firstIndex(where: { $0.contains("Klasse \(classID)") }) {
                                            // Prüfen, ob die Nachricht bereits identisch ist
                                            if messages[existingMessageIndex] == message {
                                                print("Benachrichtigung für Klasse \(classID) ist aktuell, wird nicht geändert.")
                                            } else {
                                                print("Benachrichtigung für Klasse \(classID) wird aktualisiert.")
                                                messages[existingMessageIndex] = message
                                            }
                                        } else {
                                            // Nachricht existiert nicht, daher hinzufügen
                                            messages.append(message)
                                            print("Neue Benachrichtigung erstellt: \(message)")
                                        }
                                    }
                                    dispatchGroup.leave()
                                }
                            }
                    }
                    
                    dispatchGroup.leave()
                }
        }
        
        dispatchGroup.notify(queue: .main) {
            completion(messages)
        }
    }



    
    private func scheduleNotification(messages: [String]) {
        if messages.isEmpty {
            print("Keine abwesenden Schüler gefunden. Keine Benachrichtigung geplant.")
            return
        }
        
        let content = UNMutableNotificationContent()
        content.title = "Abwesenheitsbenachrichtigung"
        content.body = messages.joined(separator: "\n")
        content.sound = .default
        
        // Planen der Benachrichtigung für Samstag um 18:00 Uhr
        var dateComponents = DateComponents()
        dateComponents.weekday = 5 // Samstag
        dateComponents.hour = 20  // 18:00
        dateComponents.minute = 35
        
        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(identifier: "weekly_absence_notification", content: content, trigger: trigger)
        
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Fehler beim Planen der Benachrichtigung: \(error.localizedDescription)")
            } else {
                print("Benachrichtigung erfolgreich geplant.")
            }
        }
    }
}
#endif
