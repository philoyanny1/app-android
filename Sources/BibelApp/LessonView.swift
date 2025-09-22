#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore

struct LessonView: View {
    let classItem: ClassInfo
    @Environment(\.presentationMode) private var presentationMode: Binding<PresentationMode>
    @State private var unitDate = Date()
    @State private var topic: String = ""
    @State private var students: [ClassStudent] = []
    @State private var attendance: [String: Bool] = [:]
    @State private var errorMessage: String? = nil
    @EnvironmentObject var userSession: UserSession

    var onSave: () -> Void

    var body: some View {
        VStack {
            Text("Neue Einheit für: \(classItem.name)")
                .font(.largeTitle)
                .padding()

            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .foregroundColor(.red)
                    .padding()
            }

            DatePicker("Datum der Einheit", selection: $unitDate, displayedComponents: .date)
                .padding()

            TextField("Thema der Einheit", text: $topic)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .padding()

            List(students) { student in
                HStack {
                    Text(student.name)
                    Spacer()
                    Toggle(isOn: Binding(
                        get: { attendance[student.id] ?? false },
                        set: { attendance[student.id] = $0 }
                    )) {
                        Text("Anwesend")
                    }.labelsHidden()
                }
            }

            Button("Einheit speichern") {
                saveLesson()
            }
            .padding()
            .foregroundColor(.green)
        }
        .onAppear {
            fetchStudents()
        }
    }

    private func fetchStudents() {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Fehler: Keine Schul-ID verfügbar."
            return
        }

        let db = Firestore.firestore()
        db.collection("students")
            .whereField("classId", isEqualTo: classItem.id)
            .whereField("schoolID", isEqualTo: schoolID)
            .getDocuments { snapshot, error in
                if let error = error {
                    errorMessage = "Fehler beim Abrufen der Schüler: \(error.localizedDescription)"
                    self.students = []
                } else {
                    self.students = snapshot?.documents.compactMap { doc -> ClassStudent? in
                        let data = doc.data()
                        return ClassStudent(
                            id: doc.documentID,
                            name: data["name"] as? String ?? "Unbekannt",
                            schoolID: data["schoolID"] as? String ?? ""
                        )
                    } ?? []
                    if self.students.isEmpty {
                        errorMessage = "Keine Schüler für diese Klasse gefunden."
                    }
                }
            }
    }
    
    private func saveLesson() {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Fehler: Keine Schul-ID verfügbar."
            return
        }

        guard !topic.isEmpty else {
            errorMessage = "Das Thema darf nicht leer sein."
            return
        }

        let db = Firestore.firestore()
        let lessonId = UUID().uuidString

        db.collection("classes")
            .document(classItem.id)
            .collection("lessons")
            .document(lessonId)
            .setData([
                "id": lessonId,
                "topic": topic,
                "date": Timestamp(date: unitDate),
                "classId": classItem.id,
                "schoolID": schoolID
            ]) { error in
                if let error = error {
                    errorMessage = "Fehler beim Speichern der Einheit: \(error.localizedDescription)"
                } else {
                    self.saveAttendance(classId: classItem.id, lessonId: lessonId)
                    self.errorMessage = nil
                    print("Einheit erfolgreich gespeichert!")
                }
            }
    }
    
    private func saveAttendance(classId: String, lessonId: String) {
        let db = Firestore.firestore()
        var successCount = 0

        for student in students {
            let isPresent = attendance[student.id] ?? false
            let status = isPresent ? "present" : "absent"

            db.collection("classes")
                .document(classId)
                .collection("lessons")
                .document(lessonId)
                .collection("attendance")
                .document(student.id)
                .setData([
                    "studentId": student.id,
                    "status": status,
                    "date": Timestamp(date: unitDate),
                    "schoolID": userSession.schoolID ?? ""
                ]) { error in
                    if let error = error {
                        print("Fehler beim Speichern der Anwesenheit: \(error.localizedDescription)")
                    } else {
                        successCount += 1
                        if successCount == self.students.count {
                            print("Anwesenheit für alle Schüler erfolgreich gespeichert.")
                        }
                    }
                }
        }

        onSave()
        presentationMode.wrappedValue.dismiss()
    }
}
#endif
