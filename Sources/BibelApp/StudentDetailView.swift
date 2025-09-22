#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore

struct StudentDetailView: View {
    let student: ClassStudent
    let classId: String

    @State private var attendance: [Attendance] = []
    @State private var errorMessage: String? = nil
    @EnvironmentObject var userSession: UserSession // SchoolID aus der UserSession

    var body: some View {
        VStack {
            Text("Schüler: \(student.name)")
                .font(.largeTitle)
                .padding()

            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .foregroundColor(.red)
                    .padding()
            }

            List(attendance) { record in
                Text("Datum: \(record.date), Status: \(record.status)")
            }
        }
        .navigationTitle("Schülerdetails")
        .onAppear {
            fetchAttendance()
        }
    }

    private func fetchAttendance() {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Fehler: Keine Schul-ID in der Session verfügbar."
            return
        }

        let db = Firestore.firestore()
        db.collection("classes")
            .document(classId)
            .collection("lessons")
            .whereField("schoolID", isEqualTo: schoolID) // Filter für die Schule
            .getDocuments { snapshot, error in
                if let error = error {
                    errorMessage = "Fehler beim Abrufen der Unterrichtseinheiten: \(error.localizedDescription)"
                    return
                }

                let lessonDocuments = snapshot?.documents ?? []
                let group = DispatchGroup()
                var fetchedAttendance: [Attendance] = []

                for lessonDoc in lessonDocuments {
                    group.enter()
                    let lessonId = lessonDoc.documentID
                    db.collection("classes")
                        .document(classId)
                        .collection("lessons")
                        .document(lessonId)
                        .collection("attendance")
                        .whereField("schoolID", isEqualTo: schoolID) // Filter für Anwesenheit
                        .whereField("studentId", isEqualTo: student.id)
                        .getDocuments { attendanceSnapshot, error in
                            if let error = error {
                                print("Fehler beim Abrufen der Anwesenheit für Lesson \(lessonId): \(error.localizedDescription)")
                            } else {
                                let attendanceRecords = attendanceSnapshot?.documents.compactMap { doc -> Attendance? in
                                    let data = doc.data()
                                    return Attendance(
                                        id: doc.documentID,
                                        date: (data["date"] as? Timestamp)?.dateValue().formatted() ?? "",
                                        status: data["status"] as? String ?? "",
                                        studentId: data["studentId"] as? String ?? "",
                                        lessonId: lessonId
                                    )
                                } ?? []
                                fetchedAttendance.append(contentsOf: attendanceRecords)
                            }
                            group.leave()
                        }
                }

                group.notify(queue: DispatchQueue.main) {
                    self.attendance = fetchedAttendance.sorted(by: { $0.date < $1.date })
                }
            }
    }
}
#endif
