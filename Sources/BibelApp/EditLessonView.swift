#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore

struct EditLessonView: View {
    @Environment(\.presentationMode) private var presentationMode: Binding<PresentationMode>
    @EnvironmentObject var userSession: UserSession
    @State var lesson: Lesson
    let classId: String
    let students: [ClassStudent]
    @State private var editedTopic: String
    @State private var editedDate: Date
    @State private var attendance: [String: Bool] = [:]

    init(lesson: Lesson, classId: String, students: [ClassStudent]) {
        self.lesson = lesson
        self.classId = classId
        self.students = students
        _editedTopic = State(initialValue: lesson.topic)
        _editedDate = State(initialValue: lesson.date)
    }

    var body: some View {
        VStack {
            TextField("Thema", text: $editedTopic)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .padding()

            DatePicker("Datum", selection: $editedDate, displayedComponents: .date)
                .datePickerStyle(WheelDatePickerStyle())
                .padding()

            Text("Anwesenheit:")
            ForEach(students) { student in
                HStack {
                    Text(student.name)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { attendance[student.id] ?? false },
                        set: { attendance[student.id] = $0 }
                    ))
                }
            }

            Button("Änderungen speichern") {
                saveChanges()
            }
            .padding()
        }
        .onAppear {
            loadAttendance()
        }
    }

    private func loadAttendance() {
        let db = Firestore.firestore()
        db.collection("attendance")
            .whereField("lessonId", isEqualTo: lesson.id)
            .getDocuments { snapshot, error in
                if let error = error {
                    print("Fehler beim Laden der Anwesenheitsdaten: \(error.localizedDescription)")
                } else {
                    attendance = snapshot?.documents.reduce(into: [:]) { result, doc in
                        let data = doc.data()
                        result[data["studentId"] as? String ?? ""] = (data["status"] as? String ?? "") == "present"
                    } ?? [:]
                }
            }
    }

    private func saveChanges() {
        guard let schoolID = userSession.schoolID else {
            print("Fehler: Keine Schul-ID verfügbar.")
            return
        }

        let db = Firestore.firestore()
        db.collection("lessons").document(lesson.id).updateData([
            "topic": editedTopic,
            "date": Timestamp(date: editedDate),
            "schoolID": schoolID
        ]) { error in
            if let error = error {
                print("Fehler beim Speichern der Unterrichtseinheit: \(error.localizedDescription)")
            } else {
                print("Unterrichtseinheit erfolgreich aktualisiert.")
            }
        }

        attendance.forEach { (studentId, isPresent) in
            let attendanceRef = db.collection("attendance")
                .document("\(lesson.id)_\(studentId)")

            attendanceRef.setData([
                "lessonId": lesson.id,
                "studentId": studentId,
                "status": isPresent ? "present" : "absent",
                "schoolID": schoolID
            ]) { error in
                if let error = error {
                    print("Fehler beim Speichern der Anwesenheit: \(error.localizedDescription)")
                }
            }
        }

        presentationMode.wrappedValue.dismiss()
    }
}
#endif
