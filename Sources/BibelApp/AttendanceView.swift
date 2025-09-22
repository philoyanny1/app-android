#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore

struct AttendanceView: View {
    let classItem: ClassInfo  // Verwendet die zentrale Definition von Models.swift
    @State private var students: [ClassStudent] = []
    @State private var attendance: [String: Bool] = [:]
    @EnvironmentObject var userSession: UserSession
    
    var body: some View {
        VStack {
            Text("Anwesenheit für: \(classItem.name)")
                .font(.largeTitle)
                .padding()
            
            List(students) { student in
                HStack {
                    Text(student.name)
                    Spacer()
                    Toggle("Anwesend", isOn: Binding(
                        get: { attendance[student.id] ?? false },
                        set: { attendance[student.id] = $0 }
                    ))
                    .labelsHidden()
                }
            }
            
            Button("Anwesenheit speichern") {
                saveAttendance()
            }
            .padding()
            .foregroundColor(.blue)
        }
        .onAppear {
            fetchStudents()
        }
    }
    
    func fetchStudents() {
        let db = Firestore.firestore()
        
        db.collection("classes")
            .document(classItem.id)
            .collection("students")
            .getDocuments { snapshot, error in
                if let error = error {
                    print("Fehler beim Abrufen der Schüler: \(error.localizedDescription)")
                } else {
                    guard let documents = snapshot?.documents else {
                        print("Keine Schüler gefunden.")
                        return
                    }
                    
                    self.students = documents.compactMap { doc -> ClassStudent? in
                        let data = doc.data()
                        return ClassStudent(
                            id: doc.documentID,
                            name: data["name"] as? String ?? "Unbekannt",
                            schoolID: data["schoolID"] as? String ?? "Keine ID"
                        )
                    }
                    print("Schüler erfolgreich geladen: \(self.students.map(\.name))")
                }
            }
    }
    
    func saveAttendance() {
        let db = Firestore.firestore()
        let date = DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .none)
        
        for (studentId, isPresent) in attendance {
            db.collection("classes")
                .document(classItem.id)
                .collection("lessons")
                .document("lessonId") // Hier durch die aktuelle lessonId ersetzen
                .collection("attendance")
                .addDocument(data: [
                    "studentId": studentId,
                    "date": date,
                    "status": isPresent ? "present" : "absent"
                ]) { error in
                    if let error = error {
                        print("Fehler beim Speichern der Anwesenheit: \(error.localizedDescription)")
                    } else {
                        print("Anwesenheit für Schüler \(studentId) gespeichert.")
                    }
                }
        }
    }
}
#endif
