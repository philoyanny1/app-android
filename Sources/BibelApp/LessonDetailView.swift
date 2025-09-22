#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore
import FirebaseAuth
import FirebaseStorage
import QuickLook
import UniformTypeIdentifiers

struct LessonDetailView: View {
    let lesson: Lesson
    let classId: String
    
    @State private var attendanceRecords: [AttendanceRecord] = []
    @State private var errorMessage: String? = nil
    @State private var isEditing = false
    @State private var topic: String
    @State private var date: Date
    @State private var isLoading = true
    @State private var showToast = false
    @State private var toastMessage = ""
    
    // Dynamische Fächer
    @State private var subjects: [String] = []
    @State private var subjectValues: [String: String] = [:]
    
    // Anhänge (bestehend)
    @State private var attachments: [LessonAttachment] = []
    @State private var attachmentsToDelete = Set<String>()               // IDs der zu löschenden bestehenden Anhänge
    
    // Anhänge (neu hinzuzufügen, lokal)
    @State private var newAttachmentURLs: [URL] = []
    @State private var showDocumentPicker = false
    
    // Anzeige
    @State private var selectedFileURL: URL? = nil
    @State private var showAttachment = false
    
    // Lehrer
    @State private var selectedTeacher: TeacherInfo?
    @State private var teachers: [TeacherInfo] = []
    @State private var showTeacherPicker = false
    
    @EnvironmentObject var userSession: UserSession
    @Environment(\.colorScheme) var colorScheme
    
    init(lesson: Lesson, classId: String) {
        self.lesson = lesson
        self.classId = classId
        _topic = State(initialValue: lesson.topic)
        _date  = State(initialValue: lesson.date)
    }
    
    var body: some View {
        ZStack {
            Color(UIColor.systemGroupedBackground).ignoresSafeArea()
            
            if isLoading {
                VStack {
                    ProgressView().scaleEffect(1.5)
                    Text("Daten werden geladen...").foregroundColor(.secondary).padding(.top, 16)
                }
            } else {
                ScrollView {
                    VStack(spacing: 20) {
                        if let errorMessage = errorMessage { ErrorBanner(message: errorMessage) }
                        LessonDetailsCard()
                        if !subjects.isEmpty { SubjectsCard() }
                        AttendanceCard()
                        Spacer(minLength: 40)
                    }
                    .padding(.horizontal)
                    .padding(.top, 16)
                }
                .refreshable { await refreshData() }
            }
            
            if showToast {
                VStack {
                    Spacer()
                    Text(toastMessage)
                        .font(.subheadline)
                        .foregroundColor(.white)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 16)
                        .background(Capsule().fill(Color.black.opacity(0.7)))
                        .shadow(color: Color.black.opacity(0.1), radius: 5, x: 0, y: 2)
                        .transition(.move(edge: .bottom))
                        .padding(.bottom, 20)
                }
                .animation(.spring(), value: showToast)
                .zIndex(1)
            }
        }
        .navigationTitle("Einheit")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarItems(trailing: Button(action: {
            if isEditing {
                saveLesson() // speichert Topic/Datum/Fächer + verarbeitet Anhänge
            }
            isEditing.toggle()
        }) {
            Text(isEditing ? "Speichern" : "Bearbeiten").foregroundColor(.brown)
        })
        .onAppear {
            loadSubjects { loadLessonDetails() }
            loadTeachers()
            fetchAttendance()
        }
        .sheet(isPresented: $showTeacherPicker) {
            TeacherPickerView(teachers: teachers, selectedTeacher: $selectedTeacher)
        }
        .sheet(isPresented: $showAttachment) {
            if let url = selectedFileURL { QuickLookPreview(url: url) }
        }
        .sheet(isPresented: $showDocumentPicker) {
            AttachmentPicker(selectedURLs: $newAttachmentURLs)
        }
    }
    
    // MARK: - UI Bausteine
    
    private func ErrorBanner(message: String) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.white)
            Text(message).foregroundColor(.white).font(.system(size: 15, weight: .medium))
            Spacer()
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.red.opacity(0.9)).shadow(color: Color.black.opacity(0.15), radius: 5, x: 0, y: 2))
    }
    
    private func LessonDetailsCard() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Details").font(.headline).foregroundColor(.primary)
                Spacer()
                if isEditing {
                    Text("Bearbeitungsmodus")
                        .font(.caption).foregroundColor(.brown)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color.brown.opacity(0.1)))
                }
            }
            Divider().padding(.bottom, 4)
            
            // Thema
            VStack(alignment: .leading, spacing: 6) {
                Text("Thema").font(.footnote).foregroundColor(.secondary)
                if isEditing {
                    TextField("Thema eingeben", text: $topic)
                        .font(.system(size: 16, weight: .medium))
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 8).fill(colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground)))
                } else {
                    Text(topic).font(.system(size: 16, weight: .medium)).foregroundColor(.primary).padding(.vertical, 4)
                }
            }
            
            // Datum
            VStack(alignment: .leading, spacing: 6) {
                Text("Datum").font(.footnote).foregroundColor(.secondary)
                if isEditing {
                    DatePicker("", selection: $date, displayedComponents: .date)
                        .datePickerStyle(CompactDatePickerStyle())
                        .labelsHidden()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground)))
                } else {
                    Text(formattedDate(date)).font(.system(size: 16)).foregroundColor(.primary).padding(.vertical, 4)
                }
            }
            
            // Unterrichtet von
            VStack(alignment: .leading, spacing: 6) {
                Text("Unterrichtet von").font(.footnote).foregroundColor(.secondary)
                if isEditing {
                    Button(action: { showTeacherPicker = true }) {
                        HStack {
                            if let teacher = selectedTeacher {
                                Circle().fill(Color.brown.opacity(0.15)).frame(width: 24, height: 24)
                                    .overlay(Text(teacher.name.prefix(1).uppercased()).font(.system(size: 12, weight: .medium)).foregroundColor(.brown))
                                Text(teacher.name).foregroundColor(.primary)
                            } else {
                                Text("Lehrer auswählen").foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 14)).foregroundColor(.gray)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 8).fill(colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground)))
                    }
                } else {
                    if let teacher = selectedTeacher {
                        HStack(spacing: 8) {
                            Circle().fill(Color.brown.opacity(0.15)).frame(width: 24, height: 24)
                                .overlay(Text(teacher.name.prefix(1).uppercased()).font(.system(size: 12, weight: .medium)).foregroundColor(.brown))
                            Text(teacher.name).font(.system(size: 16)).foregroundColor(.primary)
                        }.padding(.vertical, 4)
                    } else {
                        Text("Nicht angegeben").font(.system(size: 16)).foregroundColor(.secondary).padding(.vertical, 4)
                    }
                }
            }
            
            // Anhänge
            VStack(alignment: .leading, spacing: 8) {
                Text("Anhänge").font(.footnote).foregroundColor(.secondary)
                
                // vorhandene Anhänge
                if attachments.isEmpty && newAttachmentURLs.isEmpty {
                    Text(isEditing ? "Keine Anhänge. Füge welche hinzu." : "Keine Anhänge vorhanden.")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .padding(.vertical, 4)
                }
                
                ForEach(attachments) { att in
                    HStack {
                        Button(action: { openAttachment(att) }) {
                            Text(att.name)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 8).fill(colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground)))
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        if isEditing {
                            Button(role: .destructive) {
                                attachmentsToDelete.insert(att.id)
                            } label: {
                                Image(systemName: attachmentsToDelete.contains(att.id) ? "trash.fill" : "trash")
                                    .padding(8)
                            }
                            .foregroundColor(.red)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.red.opacity(0.08)))
                        }
                    }
                }
                
                // neu gewählte Dateien (lokal, noch nicht hochgeladen)
                if isEditing && !newAttachmentURLs.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Neu hinzuzufügen (lokal)").font(.caption).foregroundColor(.secondary)
                        ForEach(Array(newAttachmentURLs.enumerated()), id: \.offset) { (idx, url) in
                            HStack {
                                Text(url.lastPathComponent)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground)))
                                Button {
                                    newAttachmentURLs.remove(at: idx)
                                } label: {
                                    Image(systemName: "xmark.circle")
                                        .padding(8)
                                }
                                .foregroundColor(.secondary)
                            }
                        }
                    }
                }
                
                if isEditing {
                    Button(action: { showDocumentPicker = true }) {
                        HStack {
                            Image(systemName: "paperclip")
                            Text("Anhang hinzufügen")
                        }
                        .frame(maxWidth: .infinity)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 8).stroke(Color.brown))
                    }
                    .padding(.top, 6)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(colorScheme == .dark ? Color(UIColor.secondarySystemBackground) : .white).shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2))
    }
    
    private func SubjectsCard() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { Text("Fächer").font(.headline).foregroundColor(.primary); Spacer() }
            Divider().padding(.bottom, 4)
            ForEach(subjects, id: \.self) { subject in
                VStack(alignment: .leading, spacing: 6) {
                    Text(subject).font(.footnote).foregroundColor(.secondary)
                    if isEditing {
                        TextField("Inhalt eingeben", text: Binding(
                            get: { self.subjectValues[subject] ?? "" },
                            set: { self.subjectValues[subject] = $0 }
                        ))
                        .font(.system(size: 16))
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 8).fill(colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground)))
                    } else {
                        Text(subjectValues[subject] ?? "")
                            .font(.system(size: 16))
                            .foregroundColor(.primary)
                            .padding(.vertical, 4)
                    }
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(colorScheme == .dark ? Color(UIColor.secondarySystemBackground) : .white).shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2))
    }
    
    private func AttendanceCard() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Anwesenheit").font(.headline).foregroundColor(.primary)
                Spacer()
                if !attendanceRecords.isEmpty {
                    let presentCount = attendanceRecords.filter { $0.status == "present" }.count
                    let total = attendanceRecords.count
                    Text("\(presentCount)/\(total)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.green.opacity(0.1)))
                }
            }
            Divider().padding(.bottom, 4)
            
            if attendanceRecords.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "person.slash").font(.system(size: 36)).foregroundColor(.gray.opacity(0.5))
                    Text("Keine Anwesenheitsdaten verfügbar").font(.system(size: 16)).foregroundColor(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 30)
            } else {
                VStack(spacing: 2) {
                    ForEach(attendanceRecords) { record in
                        HStack {
                            Text(record.studentName).font(.system(size: 16)).foregroundColor(.primary)
                            Spacer()
                            if isEditing {
                                Toggle("", isOn: Binding(
                                    get: { record.status == "present" },
                                    set: { newValue in updateAttendance(record: record, isPresent: newValue) }
                                ))
                                .labelsHidden()
                            } else {
                                HStack(spacing: 6) {
                                    Circle().fill(record.status == "present" ? Color.green : Color.red).frame(width: 8, height: 8)
                                    Text(record.status == "present" ? "Anwesend" : "Abwesend")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(record.status == "present" ? .green : .red)
                                }
                                .padding(.vertical, 8)
                            }
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 4)
                        
                        if record.id != attendanceRecords.last?.id {
                            Divider().padding(.leading, 4)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(colorScheme == .dark ? Color(UIColor.secondarySystemBackground) : .white).shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2))
    }
    
    // MARK: - Helpers
    
    private func formattedDate(_ date: Date) -> String {
        let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .none; return f.string(from: date)
    }
    
    private func refreshData() async {
        return await withCheckedContinuation { cont in
            loadSubjects()
            loadLessonDetails()
            loadTeachers()
            fetchAttendance()
            cont.resume()
        }
    }
    
    private func showToastMessage(_ message: String) {
        toastMessage = message; showToast = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation { showToast = false } }
    }
    
    // MARK: - Datenoperationen
    
    private func loadTeachers() {
        guard let schoolID = userSession.schoolID else { errorMessage = "Fehler: Keine Schul-ID verfügbar."; isLoading = false; return }
        let db = Firestore.firestore()
        db.collection("classes").document(classId).getDocument { snapshot, error in
            if let _ = error { self.loadAllTeachers(schoolID: schoolID); return }
            if let data = snapshot?.data(), let teacherIds = data["teacherIds"] as? [String], !teacherIds.isEmpty {
                self.loadSpecificTeachers(teacherIds: teacherIds, schoolID: schoolID)
            } else { self.loadAllTeachers(schoolID: schoolID) }
        }
    }
    
    private func loadSpecificTeachers(teacherIds: [String], schoolID: String) {
        let db = Firestore.firestore(); let group = DispatchGroup(); var loaded: [TeacherInfo] = []
        for tid in teacherIds {
            group.enter()
            db.collection("users").document(tid).getDocument { snap, _ in
                defer { group.leave() }
                if let data = snap?.data(), let name = data["name"] as? String {
                    loaded.append(TeacherInfo(id: snap!.documentID, name: name, email: data["email"] as? String ?? "", schoolID: data["schoolID"] as? String ?? "" ))
                }
            }
        }
        group.notify(queue: .main) { self.teachers = loaded.sorted{ $0.name < $1.name } }
    }
    
    private func loadAllTeachers(schoolID: String) {
        let db = Firestore.firestore()
        db.collection("users")
            .whereField("schoolID", isEqualTo: schoolID)
            .whereField("role", in: ["teacher", "admin"])
            .getDocuments { snap, err in
                if let err = err { self.errorMessage = "Fehler: \(err.localizedDescription)"; return }
                self.teachers = snap?.documents.compactMap { d in
                    let data = d.data()
                    return TeacherInfo(id: d.documentID, name: data["name"] as? String ?? "Unbekannt", email: data["email"] as? String ?? "", schoolID: data["schoolID"] as? String ?? "")
                }.sorted{ $0.name < $1.name } ?? []
            }
    }
    
    private func loadSubjects(completion: (() -> Void)? = nil) {
        isLoading = true
        guard let schoolID = userSession.schoolID else { errorMessage = "Fehler: Keine Schul-ID verfügbar."; isLoading = false; completion?(); return }
        let db = Firestore.firestore()
        db.collection("settings").document(schoolID).getDocument { doc, err in
            if let err = err { self.errorMessage = "Fehler beim Laden der Fächer: \(err.localizedDescription)" }
            else if let data = doc?.data(), let loaded = data["subjects"] as? [String] {
                self.subjects = loaded; self.subjectValues = Dictionary(uniqueKeysWithValues: loaded.map{ ($0, "") })
            } else { self.subjects = [] }
            completion?()
        }
    }
    
    private func saveLesson() {
        guard let schoolID = userSession.schoolID else { errorMessage = "Fehler: Keine Schul-ID verfügbar."; return }
        
        var lessonData: [String: Any] = [
            "topic": topic,
            "date": Timestamp(date: date),
            "schoolID": schoolID
        ]
        if let teacher = selectedTeacher {
            lessonData["teacherId"] = teacher.id
            lessonData["teacherName"] = teacher.name
        }
        for (subject, value) in subjectValues { lessonData[subject] = value }
        
        // 1) Bestehende Anhänge entfernen (falls markiert)
        deleteRemovedAttachments { _ in
            // 2) Neue Dateien hochladen
            uploadNewAttachments(for: lesson.id) { uploadedNew in
                // 3) Firestore attachments neu schreiben (bestehend minus gelöschte + neu hochgeladene)
                let kept = self.attachments.filter { !self.attachmentsToDelete.contains($0.id) }
                let finalAttachments = kept + uploadedNew
                if !finalAttachments.isEmpty {
                    lessonData["attachments"] = finalAttachments.map { ["id": $0.id, "name": $0.name, "url": $0.url, "type": $0.type] }
                } else {
                    lessonData["attachments"] = FieldValue.delete()
                }
                
                let db = Firestore.firestore()
                db.collection("classes").document(classId).collection("lessons").document(lesson.id)
                    .updateData(lessonData) { err in
                        if let err = err {
                            self.errorMessage = "Fehler beim Speichern: \(err.localizedDescription)"
                        } else {
                            // lokalen Zustand aktualisieren
                            self.attachments = finalAttachments
                            self.attachmentsToDelete.removeAll()
                            self.newAttachmentURLs.removeAll()
                            self.errorMessage = nil
                            showToastMessage("Änderungen gespeichert")
                        }
                    }
            }
        }
    }
    
    private func loadLessonDetails() {
        guard let schoolID = userSession.schoolID else { errorMessage = "Fehler: Keine Schul-ID verfügbar."; isLoading = false; return }
        let db = Firestore.firestore()
        db.collection("classes").document(classId).collection("lessons").document(lesson.id)
            .getDocument { doc, err in
                if let err = err { self.errorMessage = "Fehler beim Abrufen der Einheit: \(err.localizedDescription)"; isLoading = false; return }
                guard let data = doc?.data(), data["schoolID"] as? String == schoolID else { self.errorMessage = "Ungültige Einheit für die aktuelle Schule."; isLoading = false; return }
                
                self.topic = data["topic"] as? String ?? ""
                if let ts = data["date"] as? Timestamp { self.date = ts.dateValue() }
                if let tid = data["teacherId"] as? String {
                    let tname = data["teacherName"] as? String ?? "Unbekannt"
                    self.selectedTeacher = TeacherInfo(id: tid, name: tname, email: "", schoolID: schoolID)
                }
                for subject in self.subjects { self.subjectValues[subject] = (data[subject] as? String) ?? "" }
                
                if let attData = data["attachments"] as? [[String: Any]] {
                    self.attachments = attData.compactMap { dict in
                        guard let id = dict["id"] as? String,
                              let name = dict["name"] as? String,
                              let url = dict["url"] as? String,
                              let type = dict["type"] as? String else { return nil }
                        return LessonAttachment(id: id, name: name, url: url, type: type)
                    }
                } else {
                    self.attachments = []
                }
                isLoading = false
            }
    }
    
    private func openAttachment(_ att: LessonAttachment) {
        guard let remoteURL = URL(string: att.url) else { return }
        #if SKIP
        // Android/Skip: (vorerst) keine In-App-Vorschau.
        // Zeig dem Nutzer einen Hinweis mit dem direkten Link.
        self.errorMessage = "Anhang-Vorschau ist auf Android noch nicht verfügbar. Öffne den Link im Browser: \(remoteURL.absoluteString)"
        self.showToastMessage("Link bereitgestellt")
        // Optional (wenn du später magst): Eine eigene WebView/Downloader-View für Android implementieren.
        #else
        // iOS: Datei laden und mit QuickLook anzeigen
        let task = URLSession.shared.downloadTask(with: remoteURL) { tempURL, _, _ in
            guard let tempURL = tempURL else { return }
            let fm = FileManager.default
            let dest = fm.temporaryDirectory.appendingPathComponent(remoteURL.lastPathComponent)
            try? fm.removeItem(at: dest)
            do {
                try fm.copyItem(at: tempURL, to: dest)
                DispatchQueue.main.async {
                    self.selectedFileURL = dest
                    self.showAttachment = true
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Anhang konnte nicht geöffnet werden."
                    self.showToastMessage("Anhang konnte nicht geöffnet werden.")
                }
            }
        }
        task.resume()
        #endif
    }
    
    private func fetchAttendance() {
        let db = Firestore.firestore()
        db.collection("classes").document(classId).collection("lessons").document(lesson.id).collection("attendance")
            .getDocuments { snap, err in
                if let err = err { errorMessage = "Fehler beim Abrufen der Anwesenheit: \(err.localizedDescription)"; isLoading = false }
                else { let docs = snap?.documents ?? []; self.fetchStudentNames(for: docs) }
            }
    }
    
    private func fetchStudentNames(for attendanceData: [QueryDocumentSnapshot]) {
        guard let schoolID = userSession.schoolID else { errorMessage = "Fehler: Keine Schul-ID verfügbar."; isLoading = false; return }
        let db = Firestore.firestore(); var updated: [AttendanceRecord] = []; let group = DispatchGroup()
        for doc in attendanceData {
            let data = doc.data(); let sid = data["studentId"] as? String ?? ""; let status = data["status"] as? String ?? "absent"
            group.enter()
            db.collection("classes").document(classId).collection("students").document(sid).getDocument { sdoc, _ in
                defer { group.leave() }
                if let sdata = sdoc?.data(), (sdata["schoolID"] as? String) == schoolID {
                    let name = sdata["name"] as? String ?? "Unbekannt"
                    updated.append(AttendanceRecord(id: doc.documentID, studentName: name, status: status))
                }
            }
        }
        group.notify(queue: .main) {
            self.attendanceRecords = updated.sorted{ $0.studentName < $1.studentName }
            isLoading = false
        }
    }
    
    private func updateAttendance(record: AttendanceRecord, isPresent: Bool) {
        guard let schoolID = userSession.schoolID else { errorMessage = "Fehler: Keine Schul-ID verfügbar."; return }
        let db = Firestore.firestore(); let newStatus = isPresent ? "present" : "absent"
        db.collection("classes").document(classId).collection("lessons").document(lesson.id).collection("attendance").document(record.id)
            .updateData(["status": newStatus, "schoolID": schoolID]) { err in
                if err == nil, let idx = attendanceRecords.firstIndex(where: { $0.id == record.id }) {
                    attendanceRecords[idx].status = newStatus
                }
            }
    }
    
    // MARK: - Anhänge: Upload + Delete
    
    private func uploadNewAttachments(for lessonId: String, completion: @escaping ([LessonAttachment]) -> Void) {
        guard !newAttachmentURLs.isEmpty else { completion([]); return }
        let storageRef = Storage.storage().reference()
        var uploaded: [LessonAttachment] = []
        let group = DispatchGroup()
        
        for url in newAttachmentURLs {
            guard let data = try? Data(contentsOf: url) else { continue }
            group.enter()
            let attachId = UUID().uuidString
            let fileRef = storageRef.child("lessons/\(lessonId)/\(attachId)_\(url.lastPathComponent)")
            let meta = StorageMetadata()
            meta.contentType = contentType(for: url)
            fileRef.putData(data, metadata: meta) { _, err in
                if let err = err {
                    print("Fehler beim Hochladen des Anhangs: \(err.localizedDescription)")
                    group.leave(); return
                }
                fileRef.downloadURL { dl, _ in
                    if let dl = dl {
                        uploaded.append(LessonAttachment(id: attachId, name: url.lastPathComponent, url: dl.absoluteString, type: meta.contentType ?? "application/octet-stream"))
                    }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) { completion(uploaded) }
    }
    
    private func deleteRemovedAttachments(completion: @escaping (Bool) -> Void) {
        guard !attachmentsToDelete.isEmpty else { completion(true); return }
        let toDelete = attachments.filter { attachmentsToDelete.contains($0.id) }
        let group = DispatchGroup(); var allOK = true
        for att in toDelete {
            group.enter()
            // über https-DownloadURL referenzieren und löschen
            let ref = Storage.storage().reference(forURL: att.url)
            ref.delete { err in
                if let err = err {
                    allOK = false
                    print("Fehler beim Löschen aus Storage: \(err.localizedDescription)")
                }
                group.leave()
            }
        }
        group.notify(queue: .main) { completion(allOK) }
    }
    
    private func contentType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "pdf": return "application/pdf"
        case "doc", "docx": return "application/msword"
        case "ppt", "pptx": return "application/vnd.openxmlformats-officedocument.presentationml.presentation"
        case "xls", "xlsx": return "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "mp3", "m4a", "aac": return "audio/mpeg"
        default: return "application/octet-stream"
        }
    }
}

// MARK: - Helper Views (falls nicht bereits im Projekt vorhanden)

struct QuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            return url as NSURL
        }
    }
}
#endif
