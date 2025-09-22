#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore
import FirebaseAuth
import Foundation
import FirebaseStorage
#if !SKIP
import UniformTypeIdentifiers
#endif

// Struktur für Lehrerinformationen
struct TeacherInfo: Identifiable, Equatable, Hashable {
    let id: String
    let name: String
    let email: String
    let schoolID: String

    static func == (lhs: TeacherInfo, rhs: TeacherInfo) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct NewLessonView: View {
    let classItem: ClassInfo
    @State private var students: [ClassStudent] = []
    @State private var newLessonTopic = ""
    @State private var newLessonDate = Date()
    @State private var attendance: [String: Bool] = [:]
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var errorMessage: String? = nil

    // Lehrerauswahl
    @State private var selectedTeacher: TeacherInfo?
    @State private var teachers: [TeacherInfo] = []
    @State private var showTeacherPicker = false

    // Anhänge
    @State private var attachmentURLs: [URL] = []
    @State private var showDocumentPicker = false

    @Environment(\.presentationMode) private var presentationMode: Binding<PresentationMode>
    @EnvironmentObject var userSession: UserSession
    @Environment(\.colorScheme) var colorScheme

    var onSave: () -> Void

    var body: some View {
        NavigationView {
            ZStack {
                Color(UIColor.systemGroupedBackground).ignoresSafeArea()

                if isLoading {
                    VStack {
                        ProgressView().scaleEffect(1.5)
                        Text("Daten werden geladen...")
                            .foregroundColor(.secondary)
                            .padding(.top, 16)
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 20) {
                            if let errorMessage = errorMessage {
                                ErrorBanner(message: errorMessage)
                                    .padding(.top, 8)
                            }

                            LessonDetailsCard()
                            AttendanceCard()

                            Button(action: {
                                if !isSaving {
                                    isSaving = true
                                    saveLesson()
                                }
                            }) {
                                HStack {
                                    if isSaving {
                                        // Kein tinted ProgressView (Skip)
                                        ProgressView()
                                            .scaleEffect(0.9)
                                            .padding(.trailing, 8)
                                    }
                                    Text(isSaving ? "Speichern..." : "Speichern")
                                        .font(.headline)
                                        .foregroundColor(Color.white)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(
                                    RoundedRectangle(cornerRadius: 16)
                                        .fill(
                                            newLessonTopic.isEmpty
                                            ? LinearGradient(
                                                gradient: Gradient(colors: [Color.gray, Color.gray]),
                                                startPoint: .leading, endPoint: .trailing
                                              )
                                            : LinearGradient(
                                                gradient: Gradient(colors: [Color.brown, Color.brown.opacity(0.8)]),
                                                startPoint: .leading, endPoint: .trailing
                                              )
                                        )
                                )
                                .opacity(newLessonTopic.isEmpty ? 0.6 : 1)
                            }
                            .disabled(newLessonTopic.isEmpty || isSaving)
                            .padding(.horizontal)
                            .padding(.bottom, 20)
                        }
                        .padding(.top, 16)
                    }
                }
            }
            .navigationTitle("Neue Einheit")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                leading: Button("Abbrechen") {
                    presentationMode.wrappedValue.dismiss()
                }
                .disabled(isSaving)
            )
            .onAppear {
                loadStudents()
                loadTeachers()
            }
            .sheet(isPresented: $showTeacherPicker) {
                TeacherPickerView(teachers: teachers, selectedTeacher: $selectedTeacher)
            }
            #if !SKIP
            .sheet(isPresented: $showDocumentPicker) {
                AttachmentPicker(selectedURLs: $attachmentURLs)
            }
            #endif
        }
    }

    // MARK: - Komponenten

    private func ErrorBanner(message: String) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Color.white)
            Text(message)
                .foregroundColor(Color.white)
                .font(.system(size: 15, weight: .medium))
            Spacer()
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.red.opacity(0.9))
                .shadow(color: Color.black.opacity(0.15), radius: 5, x: 0, y: 2)
        )
        .padding(.horizontal)
    }

    private func LessonDetailsCard() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Einheit erstellen").font(.headline).foregroundColor(.primary)
                Spacer()
            }
            Divider().padding(.bottom, 4)

            // Thema
            VStack(alignment: .leading, spacing: 6) {
                Text("Thema").font(.footnote).foregroundColor(.secondary)
                TextField("Thema der Einheit eingeben", text: $newLessonTopic)
                    .font(.system(size: 16))
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground))
                    )
            }

            // Datum
            VStack(alignment: .leading, spacing: 6) {
                Text("Datum").font(.footnote).foregroundColor(.secondary)
                DatePicker("", selection: $newLessonDate, displayedComponents: .date)
                    .datePickerStyle(CompactDatePickerStyle())
                    .labelsHidden()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground))
                    )
            }

            // Lehrer
            VStack(alignment: .leading, spacing: 6) {
                Text("Unterrichtet von").font(.footnote).foregroundColor(.secondary)
                Button(action: { showTeacherPicker = true }) {
                    HStack {
                        if let teacher = selectedTeacher {
                            Circle()
                                .fill(Color.brown.opacity(0.15))
                                .frame(width: 24, height: 24)
                                .overlay(
                                    Text(teacher.name.prefix(1).uppercased())
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.brown)
                                )
                            Text(teacher.name).foregroundColor(.primary)
                        } else {
                            Text("Lehrer auswählen").foregroundColor(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 14)).foregroundColor(.gray)
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground))
                    )
                }
            }

            // Anhänge
            VStack(alignment: .leading, spacing: 6) {
                Text("Anhänge").font(.footnote).foregroundColor(.secondary)

                ForEach(attachmentURLs, id: \.self) { url in
                    HStack {
                        Text(url.lastPathComponent).foregroundColor(.primary)
                        Spacer()
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground))
                    )
                }

                #if !SKIP
                Button(action: { showDocumentPicker = true }) {
                    HStack {
                        Image(systemName: "paperclip")
                        Text("Anhang hinzufügen")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.brown)
                    )
                }
                #endif
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(colorScheme == .dark ? Color(UIColor.secondarySystemBackground) : Color.white)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        )
        .padding(.horizontal)
    }

    private func AttendanceCard() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Anwesenheit").font(.headline).foregroundColor(.primary)
                Spacer()
                HStack(spacing: 12) {
                    Button(action: {
                        for student in students { attendance[student.id] = true }
                    }) {
                        Text("Alle")
                            .font(.caption).fontWeight(.medium)
                            .foregroundColor(.brown)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Capsule().fill(Color.brown.opacity(0.1)))
                    }
                    Button(action: {
                        for student in students { attendance[student.id] = false }
                    }) {
                        Text("Keiner")
                            .font(.caption).fontWeight(.medium)
                            .foregroundColor(.red)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Capsule().fill(Color.red.opacity(0.1)))
                    }
                }
            }
            Divider().padding(.bottom, 4)

            if students.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "person.slash").font(.system(size: 36)).foregroundColor(.gray.opacity(0.5))
                    Text("Keine Schüler verfügbar").font(.system(size: 16)).foregroundColor(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 30)
            } else {
                VStack(spacing: 2) {
                    ForEach(students) { student in
                        HStack {
                            Circle()
                                .fill(Color.brown.opacity(0.15))
                                .frame(width: 36, height: 36)
                                .overlay(
                                    Text(student.name.prefix(1).uppercased())
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.brown)
                                )
                            Text(student.name).font(.system(size: 16)).foregroundColor(.primary)
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { attendance[student.id] ?? false },
                                set: { attendance[student.id] = $0 }
                            ))
                            .labelsHidden()
                        }
                        .padding(.vertical, 8).padding(.horizontal, 4)

                        if student.id != students.last?.id {
                            Divider().padding(.leading, 44)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(colorScheme == .dark ? Color(UIColor.secondarySystemBackground) : Color.white)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        )
        .padding(.horizontal)
    }

    // MARK: - Datenoperationen

    private func loadStudents() {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Fehler: Keine Schul-ID in der Session verfügbar."
            isLoading = false
            return
        }

        let db = Firestore.firestore()
        db.collection("classes")
            .document(classItem.id)
            .collection("students")
            .whereField("schoolID", isEqualTo: schoolID)
            .getDocuments { snapshot, error in
                if let error = error {
                    errorMessage = "Fehler: \(error.localizedDescription)"
                } else {
                    self.students = snapshot?.documents.compactMap { doc -> ClassStudent? in
                        let data = doc.data()
                        return ClassStudent(
                            id: doc.documentID,
                            name: data["name"] as? String ?? "Unbekannt",
                            schoolID: data["schoolID"] as? String ?? "Unbekannt"
                        )
                    } ?? []
                    for student in self.students { self.attendance[student.id] = true }
                }
            }
    }

    private func loadTeachers() {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Fehler: Keine Schul-ID in der Session verfügbar."
            isLoading = false
            return
        }

        let db = Firestore.firestore()
        db.collection("classes")
            .document(classItem.id)
            .getDocument { snapshot, error in
                if let error = error {
                    print("Fehler beim Laden der Klasseninformationen: \(error.localizedDescription)")
                    self.loadAllTeachers(schoolID: schoolID)
                    return
                }

                if let data = snapshot?.data(),
                   let teacherIds = data["teacherIds"] as? [String], !teacherIds.isEmpty {
                    self.loadSpecificTeachers(teacherIds: teacherIds, schoolID: schoolID)
                } else {
                    self.loadAllTeachers(schoolID: schoolID)
                }
            }
    }

    private func loadSpecificTeachers(teacherIds: [String], schoolID: String) {
        let db = Firestore.firestore()
        let group = DispatchGroup()
        var loadedTeachers: [TeacherInfo] = []

        for teacherId in teacherIds {
            group.enter()
            db.collection("users").document(teacherId).getDocument { snapshot, error in
                defer { group.leave() }
                if let data = snapshot?.data(),
                   let name = data["name"] as? String {
                    loadedTeachers.append(TeacherInfo(
                        id: snapshot!.documentID,
                        name: name,
                        email: data["email"] as? String ?? "",
                        schoolID: data["schoolID"] as? String ?? ""
                    ))
                }
            }
        }

        group.notify(queue: DispatchQueue.main) {
            if loadedTeachers.isEmpty {
                self.loadAllTeachers(schoolID: schoolID)
            } else {
                self.finishLoadingTeachers(loadedTeachers: loadedTeachers)
            }
        }
    }

    private func loadAllTeachers(schoolID: String) {
        let db = Firestore.firestore()
        db.collection("users")
            .whereField("schoolID", isEqualTo: schoolID)
            .whereField("role", in: ["teacher", "admin"])
            .getDocuments { snapshot, error in
                if let error = error {
                    self.errorMessage = "Fehler: \(error.localizedDescription)"
                    self.isLoading = false
                    return
                }

                let loadedTeachers = snapshot?.documents.compactMap { doc -> TeacherInfo? in
                    let data = doc.data()
                    return TeacherInfo(
                        id: doc.documentID,
                        name: data["name"] as? String ?? "Unbekannt",
                        email: data["email"] as? String ?? "",
                        schoolID: data["schoolID"] as? String ?? ""
                    )
                } ?? []

                self.finishLoadingTeachers(loadedTeachers: loadedTeachers)
            }
    }

    private func finishLoadingTeachers(loadedTeachers: [TeacherInfo]) {
        self.teachers = loadedTeachers.sorted { $0.name < $1.name }

        if let currentUserId = Auth.auth().currentUser?.uid {
            self.selectedTeacher = self.teachers.first(where: { $0.id == currentUserId })
            if self.selectedTeacher == nil {
                let currentUser = TeacherInfo(
                    id: currentUserId,
                    name: Auth.auth().currentUser?.displayName ?? "Aktueller Benutzer",
                    email: Auth.auth().currentUser?.email ?? "",
                    schoolID: userSession.schoolID ?? ""
                )
                self.selectedTeacher = currentUser
                self.teachers.append(currentUser)
                self.teachers.sort { $0.name < $1.name }
            }
        }

        self.isLoading = false
    }

    private func saveLesson() {
        guard !newLessonTopic.isEmpty else { isSaving = false; return }
        guard let schoolID = userSession.schoolID else { errorMessage = "Fehler: Keine Schul-ID in der Session verfügbar."; isSaving = false; return }
        guard let teacher = selectedTeacher else { errorMessage = "Fehler: Bitte wähle einen Lehrer aus."; isSaving = false; return }

        let db = Firestore.firestore()
        let newLessonId = UUID().uuidString
        let currentUserId = Auth.auth().currentUser?.uid ?? ""

        uploadAttachments(for: newLessonId) { uploaded in
            var lessonData: [String: Any] = [
                "id": newLessonId,
                "topic": newLessonTopic,
                "date": Timestamp(date: newLessonDate),
                "classId": classItem.id,
                "schoolID": schoolID,
                "teacherId": teacher.id,
                "teacherName": teacher.name,
                "createdAt": Timestamp(date: Date()),
                "createdBy": currentUserId
            ]
            if !uploaded.isEmpty {
                lessonData["attachments"] = uploaded.map { ["id": $0.id, "name": $0.name, "url": $0.url, "type": $0.type] }
            }

            db.collection("classes")
                .document(classItem.id)
                .collection("lessons")
                .document(newLessonId)
                .setData(lessonData) { error in
                    if let error = error {
                        errorMessage = "Fehler: \(error.localizedDescription)"
                        isSaving = false
                    } else {
                        saveAttendance(classId: classItem.id, lessonId: newLessonId)
                    }
                }
        }
    }

    private func uploadAttachments(for lessonId: String, completion: @escaping ([LessonAttachment]) -> Void) {
        guard !attachmentURLs.isEmpty else { completion([]); return }

        let storageRef = Storage.storage().reference()
        var uploaded: [LessonAttachment] = []
        let group = DispatchGroup()

        for url in attachmentURLs {
            guard let data = try? Data(contentsOf: url) else { continue }
            group.enter()
            let attachId = UUID().uuidString
            let fileRef = storageRef.child("lessons/\(lessonId)/\(attachId)_\(url.lastPathComponent)")
            let meta = StorageMetadata()
            meta.contentType = contentType(for: url)
            fileRef.putData(data, metadata: meta) { _, error in
                if let error = error {
                    print("Fehler beim Hochladen des Anhangs: \(error.localizedDescription)")
                    group.leave()
                    return
                }
                fileRef.downloadURL { dl, _ in
                    if let dl = dl {
                        uploaded.append(LessonAttachment(id: attachId, name: url.lastPathComponent, url: dl.absoluteString, type: meta.contentType ?? ""))
                    }
                    group.leave()
                }
            }
        }

        group.notify(queue: DispatchQueue.main) { completion(uploaded) }
    }

    private func contentType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "pdf": return "application/pdf"
        case "doc", "docx": return "application/msword"
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        default: return "application/octet-stream"
        }
    }

    private func saveAttendance(classId: String, lessonId: String) {
        let db = Firestore.firestore()
        let group = DispatchGroup()

        for student in students {
            group.enter()
            let isPresent = attendance[student.id] ?? false

            db.collection("classes")
                .document(classId)
                .collection("lessons")
                .document(lessonId)
                .collection("attendance")
                .document(student.id)
                .setData([
                    "studentId": student.id,
                    "status": isPresent ? "present" : "absent",
                    "date": Timestamp(date: newLessonDate),
                    "schoolID": userSession.schoolID ?? ""
                ]) { _ in group.leave() }
        }

        group.notify(queue: DispatchQueue.main) {
            self.onSave()
            self.presentationMode.wrappedValue.dismiss()
        }
    }
}

// Auswahl eines Lehrers
struct TeacherPickerView: View {
    let teachers: [TeacherInfo]
    @Binding var selectedTeacher: TeacherInfo?
    @Environment(\.presentationMode) private var presentationMode: Binding<PresentationMode>
    @State private var searchText = ""

    var filteredTeachers: [TeacherInfo] {
        searchText.isEmpty ? teachers : teachers.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        NavigationView {
            VStack {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.gray)
                    TextField("Nach Namen suchen", text: $searchText)
                        .disableAutocorrection(true)
                }
                .padding(10)
                .background(Color(.systemGray6))
                .cornerRadius(10)
                .padding(.horizontal)
                .padding(.top)

                List {
                    ForEach(filteredTeachers) { teacher in
                        Button(action: {
                            selectedTeacher = teacher
                            presentationMode.wrappedValue.dismiss()
                        }) {
                            HStack {
                                Circle()
                                    .fill(Color.brown.opacity(0.15))
                                    .frame(width: 36, height: 36)
                                    .overlay(
                                        Text(teacher.name.prefix(1).uppercased())
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundColor(.brown)
                                    )

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(teacher.name)
                                        .fontWeight(selectedTeacher?.id == teacher.id ? .bold : .regular)
                                    if !teacher.email.isEmpty {
                                        Text(teacher.email)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }

                                Spacer()

                                if selectedTeacher?.id == teacher.id {
                                    Image(systemName: "checkmark").foregroundColor(.blue)
                                }
                            }
                        }
                        .contentShape(Rectangle())
                    }
                }
            }
            .navigationTitle("Lehrer auswählen")
            .navigationBarItems(trailing: Button("Schließen") { presentationMode.wrappedValue.dismiss() })
        }
    }
}

#if !SKIP
// iOS: Dokumenten-Picker (UIKit)
struct AttachmentPicker: UIViewControllerRepresentable {
    @Binding var selectedURLs: [URL]

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let types: [UTType] = [.item]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = true
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: AttachmentPicker
        init(_ parent: AttachmentPicker) { self.parent = parent }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            parent.selectedURLs.append(contentsOf: urls)
        }
    }
}
#endif
#endif
