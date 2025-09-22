#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore
import FirebaseAuth
import PDFKit
import FirebaseStorage
import UniformTypeIdentifiers

// MARK: - Anhangsmodell
struct TopicAttachment: Identifiable, Codable, Equatable {
    enum FileType: String, Codable { case audio, pdf }
    var id: String
    var url: String
    var type: FileType
    var name: String
}

struct ClassDetailView: View {
    let classItem: ClassInfo

    // Daten
    @State private var lessons: [Lesson] = []
    @State private var students: [ClassStudent] = []
    @State private var attendanceSummaries: [AttendanceSummary] = []
    @State private var topics: [LessonTopic] = []
    @State private var attachmentsMap: [String:[TopicAttachment]] = [:]

    // UI-State
    @State private var showNewLessonSheet = false
    @State private var errorMessage: String? = nil
    @State private var newTopicName: String = ""
    @State private var newTopicText: String = ""
    @State private var selectedFiles: [URL] = []
    @State private var isFilePickerPresented = false
    @State private var isUploading = false
    @State private var uploadProgress: Double = 0.0
    @State private var currentUploadingFile: String = ""
    @State private var showCompletionMessage: Bool = false
    @EnvironmentObject var userSession: UserSession
    @State private var selectedTab: Int = 0
    @State private var showNewTopicSheet = false
    @State private var currentAccessCode: String = ""
    @State private var showToast = false
    @State private var toastMessage = ""
    @State private var isLoading = true
    @State private var presentCountByLesson: [String:Int] = [:]
    @State private var teacherNameByLesson: [String:String] = [:]
    @State private var showNewsSheet = false

    // Admin-Flag (aus users/{uid})
    @State private var isAdminUser: Bool = false

    // Fächer/Filter/Mapping
    @State private var officialSubjects: [String] = []           // settings/{schoolID}.subjects
    @State private var topicSubjects: [String] = []              // settings/{schoolID}.topicSubjects (nur für Themen)
    @State private var subjectFilter: String = "Alle"
    @State private var subjectByTopicId: [String:String] = [:]   // topicId -> subject (aus DB)
    @State private var selectedTopicSubject: String = ""         // Auswahl im AddTopicView

    // Live-Listener auf settings/{schoolID}
    @State private var settingsListener: ListenerRegistration? = nil

    var body: some View {
        ZStack {
            Color(UIColor.systemGroupedBackground).ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                VStack(spacing: 4) {
                    Text(classItem.name)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                        .padding(.top, 12)

                    HStack(spacing: 12) {
                        Text("Zugangscode:")
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        Text(currentAccessCode)
                            .font(.system(size: 16, weight: .medium, design: .monospaced))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.brown.opacity(0.15)))
                            .foregroundColor(.brown)

                        Button {
                            UIPasteboard.general.string = currentAccessCode
                            toast("Zugangscode kopiert")
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .foregroundColor(.brown)
                                .frame(width: 36, height: 36)
                                .background(Circle().fill(Color.brown.opacity(0.15)))
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 8)

                // Tabs
                CustomSegmentedControl(selectedIndex: $selectedTab)
                    .padding(.horizontal)
                    .padding(.bottom, 12)

                TabView(selection: $selectedTab) {
                    UnitsView().tag(0)
                    StatisticsView().tag(1)
                    TopicsView().tag(2)
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
                .animation(.default, value: selectedTab)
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

            if isLoading {
                VStack {
                    ProgressView().scaleEffect(1.5)
                    Text("Daten werden geladen...")
                        .foregroundColor(.secondary)
                        .padding(.top, 16)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.1))
                .edgesIgnoringSafeArea(.all)
                .zIndex(2)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button(action: { showNewsSheet = true }) {
                Image(systemName: "newspaper")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.brown)
                    .padding(12)
                    .background(Circle().fill(Color.brown.opacity(0.15)))
            }
            .padding()
        }
        .sheet(isPresented: $showNewsSheet) {
            ClassNewsView(classID: classItem.id)
        }
        .onAppear {
            isLoading = true
            loadClassDetails()
            startSettingsListener()
            loadAdminFlag()
        }
        .onDisappear {
            settingsListener?.remove()
            settingsListener = nil
        }
    }

    // MARK: - Segmented Control
    struct CustomSegmentedControl: View {
        @Binding var selectedIndex: Int
        let tabs = ["Einheiten", "Statistiken", "Themen"]
        @Namespace private var animation

        var body: some View {
            HStack(spacing: 0) {
                ForEach(0..<tabs.count, id: \.self) { index in
                    Button {
                        withAnimation(.spring()) { selectedIndex = index }
                    } label: {
                        VStack(spacing: 8) {
                            Image(systemName: icon(for: index))
                                .font(.system(size: 16, weight: selectedIndex == index ? .semibold : .regular))
                                .foregroundColor(selectedIndex == index ? .brown : .secondary)
                            Text(tabs[index])
                                .font(.system(size: 12, weight: selectedIndex == index ? .semibold : .regular))
                                .foregroundColor(selectedIndex == index ? .brown : .secondary)
                            ZStack {
                                if selectedIndex == index {
                                    Capsule().fill(Color.brown).frame(height: 3)
                                        .matchedGeometryEffect(id: "ActiveTab", in: animation)
                                } else {
                                    Capsule().fill(Color.clear).frame(height: 3)
                                }
                            }.frame(width: 30)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.secondarySystemBackground)))
        }

        func icon(for index: Int) -> String {
            switch index {
            case 0: return "calendar"
            case 1: return "chart.bar"
            case 2: return "book.fill"
            default: return "questionmark"
            }
        }
    }

    // MARK: - Einheiten
    func UnitsView() -> some View {
        ZStack(alignment: .bottomTrailing) {
            if lessons.isEmpty {
                EmptyStateView(icon: "calendar.badge.plus", title: "Keine Einheiten", description: "Erstellen Sie eine neue Unterrichtseinheit")
            } else {
                ScrollView {
                    LazyVStack(spacing: 16) {
                        ForEach(lessons.sorted(by: { $0.date > $1.date })) { lesson in
                            LessonCard(
                                lesson: lesson,
                                present: presentCountByLesson[lesson.id] ?? 0,
                                teacherName: teacherNameByLesson[lesson.id] ?? "Lehrer"
                            )
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 16)
                }
            }

            FloatingActionButton(icon: "plus") { showNewLessonSheet = true }
                .padding(.trailing, 20)
                .padding(.bottom, 30)
        }
        .sheet(isPresented: $showNewLessonSheet) {
            NewLessonView(classItem: classItem) {
                fetchLessons { }
            }
        }
    }

    // MARK: - Statistik
    func StatisticsView() -> some View {
        VStack {
            if students.isEmpty {
                EmptyStateView(icon: "person.3", title: "Keine Schüler", description: "Fügen Sie Schüler hinzu, um Statistiken zu sehen")
            } else {
                VStack(spacing: 8) {
                    SummaryCard()
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(students.sorted(by: { $0.name < $1.name })) { student in
                                StudentStatisticsCard(student: student)
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 80)
                    }
                }

                Button {
                    prepareAttendanceData { attendanceData in
                        handleAttendanceData(attendanceData)
                    }
                } label: {
                    HStack {
                        Image(systemName: "chart.bar.doc.horizontal").font(.system(size: 16, weight: .semibold))
                        Text("Anwesenheitsbericht erstellen").font(.system(size: 16, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(LinearGradient(gradient: Gradient(colors: [Color.brown, Color.brown.opacity(0.8)]),
                                                 startPoint: .leading, endPoint: .trailing))
                    )
                    .shadow(color: Color.brown.opacity(0.3), radius: 8, x: 0, y: 4)
                    .padding(.horizontal)
                    .padding(.bottom, 45)
                }
            }
        }
    }

    // MARK: - Themen
    func TopicsView() -> some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // Filterleiste (kombiniert)
                SubjectFilterBar()

                if topics.isEmpty {
                    EmptyStateView(icon: "doc.text.magnifyingglass", title: "Keine Materialien", description: "Fügen Sie Unterrichtsmaterialien für Ihre Schüler hinzu")
                } else {
                    let filtered = topics.filter { t in
                        let s = subjectByTopicId[t.id] ?? ""
                        let options = combinedSubjectsSorted()
                        if options.isEmpty { return true }                  // keine Fächer → kein Filter
                        if subjectFilter == "Alle" { return true }
                        return s.caseInsensitiveCompare(subjectFilter) == .orderedSame
                    }
                    ScrollView {
                        LazyVStack(spacing: 16) {
                            ForEach(filtered) { topic in
                                TopicCard(topic: topic)
                            }
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 16)
                        .padding(.bottom, 80)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            if isUploading {
                UploadProgressView(progress: uploadProgress, fileName: currentUploadingFile)
                    .padding(.bottom)
                    .zIndex(1)
            } else {
                FloatingActionButton(icon: "plus") { showNewTopicSheet = true }
                    .padding(.bottom, 30)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showNewTopicSheet) {
            AddTopicView(
                newTopicName: $newTopicName,
                newTopicText: $newTopicText,
                selectedFiles: $selectedFiles,
                isFilePickerPresented: $isFilePickerPresented,
                isUploading: $isUploading,
                uploadProgress: $uploadProgress,
                errorMessage: $errorMessage,
                officialSubjects: officialSubjects,
                topicSubjects: topicSubjects,
                selectedSubject: $selectedTopicSubject,
                isAdmin: isAdminUser,
                onCreateTopicSubject: { name in
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    addTopicSubjectToSchool(trimmed) {
                        // Auswahl direkt auf das neue Themen-Fach setzen
                        selectedTopicSubject = trimmed
                    }
                },
                onUpload: {
                    guard !selectedFiles.isEmpty else {
                        errorMessage = "Bitte wähle Dateien aus."
                        return
                    }
                    createTopicAndUpload()
                }
            )
        }
        .onAppear { fetchTopics { } }
        .overlay(
            Group {
                if showCompletionMessage {
                    VStack {
                        Text("Upload erfolgreich abgeschlossen!")
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(Color.green)
                            )
                    }
                    .transition(.scale.combined(with: .opacity))
                    .animation(.spring(), value: showCompletionMessage)
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                            withAnimation {
                                showCompletionMessage = false
                            }
                        }
                    }
                }
            }
        )
    }

    // MARK: - Karten + Hilfen
    private func LessonCard(lesson: Lesson, present: Int, teacherName: String) -> some View {
        NavigationLink(destination: LessonDetailView(lesson: lesson, classId: classItem.id)) {
            HStack(spacing: 16) {
                VStack(spacing: 0) {
                    let c = Calendar.current.dateComponents([.day, .month], from: lesson.date)
                    Text("\(c.day ?? 0)").font(.system(size: 24, weight: .bold)).foregroundColor(.brown)
                    Text(monthAbbreviation(c.month ?? 0)).font(.system(size: 14, weight: .medium)).foregroundColor(.secondary)
                }
                .frame(width: 50)

                VStack(alignment: .leading, spacing: 8) {
                    Text(lesson.topic).font(.system(size: 16, weight: .semibold))

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "person.3")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                            Text("\(present) Teilnehmer")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                        HStack(spacing: 6) {
                            Image(systemName: "person.text.rectangle")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                            Text(teacherName)
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Spacer()
                Image(systemName: "chevron.right").foregroundColor(.gray).font(.caption)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.secondarySystemBackground)))
        }
        .buttonStyle(PlainButtonStyle())
        .contextMenu {
            Button(role: .destructive) {
                if let idx = lessons.firstIndex(where: { $0.id == lesson.id }) {
                    deleteLesson(at: IndexSet(integer: idx))
                }
            } label: { Label("Löschen", systemImage: "trash") }
        }
    }

    private func TopicCard(topic: LessonTopic) -> some View {
        NavigationLink(destination: TopicDetailView(topic: topic)) {
            HStack(spacing: 16) {
                let atts = attachmentsMap[topic.id] ?? []
                let firstType: TopicAttachment.FileType = atts.first?.type ?? (topic.fileType.rawValue == "pdf" ? .pdf : .audio)

                ZStack {
                    Circle()
                        .fill(firstType == .audio ? Color.brown.opacity(0.15) : Color.orange.opacity(0.15))
                        .frame(width: 50, height: 50)
                    Image(systemName: firstType == .audio ? "waveform" : "doc.text.fill")
                        .font(.system(size: 20))
                        .foregroundColor(firstType == .audio ? .brown : .orange)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(topic.name)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primary)
                        Spacer()
                        let subj = subjectByTopicId[topic.id] ?? ""
                        if !subj.isEmpty {
                            Text(subj)
                                .font(.caption)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(Color.brown.opacity(0.15)))
                                .foregroundColor(.brown)
                        }
                    }

                    if !topic.text.isEmpty {
                        Text(topic.text).font(.system(size: 14)).foregroundColor(.secondary).lineLimit(2)
                    }

                    let audioCount = atts.filter { $0.type == .audio }.count
                    let pdfCount = atts.filter { $0.type == .pdf }.count
                    if audioCount + pdfCount > 0 {
                        HStack(spacing: 10) {
                            if pdfCount > 0 { Label("\(pdfCount) PDF", systemImage: "doc").font(.caption).foregroundColor(.secondary) }
                            if audioCount > 0 { Label("\(audioCount) Audio", systemImage: "waveform").font(.caption).foregroundColor(.secondary) }
                        }
                    } else {
                        Text(topic.fileType.rawValue == "pdf" ? "PDF-Dokument" : "Audiomaterial")
                            .font(.system(size: 14)).foregroundColor(.secondary)
                    }
                }

                Spacer()
                Image(systemName: "chevron.right").foregroundColor(.gray).font(.caption)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.secondarySystemBackground)))
        }
        .buttonStyle(PlainButtonStyle())
        .contextMenu {
            Button(role: .destructive) {
                if let index = topics.firstIndex(where: { $0.id == topic.id }) {
                    deleteTopicWithAttachments(topic: topic, index: index)
                }
            } label: { Label("Löschen", systemImage: "trash") }
        }
    }

    private func SummaryCard() -> some View {
        let totalLessons = lessons.count
        let averageAttendance = attendanceSummaries.isEmpty ? 0 :
            attendanceSummaries.reduce(0) { $0 + $1.attendancePercentage } / attendanceSummaries.count

        return VStack(spacing: 16) {
            HStack {
                Text("Klassenübersicht").font(.headline).foregroundColor(.primary)
                Spacer()
            }.padding(.horizontal)

            HStack(spacing: 20) {
                VStack(spacing: 6) {
                    Text("\(totalLessons)").font(.system(size: 24, weight: .bold)).foregroundColor(.brown)
                    Text("Einheiten").font(.caption).foregroundColor(.secondary)
                }.frame(maxWidth: .infinity)
                VStack(spacing: 6) {
                    Text("\(students.count)").font(.system(size: 24, weight: .bold)).foregroundColor(.orange)
                    Text("Schüler").font(.caption).foregroundColor(.secondary)
                }.frame(maxWidth: .infinity)
                VStack(spacing: 6) {
                    Text("\(averageAttendance)%").font(.system(size: 24, weight: .bold)).foregroundColor(.green)
                    Text("Anwesenheit").font(.caption).foregroundColor(.secondary)
                }.frame(maxWidth: .infinity)
            }.padding(.horizontal, 8)
        }
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.secondarySystemBackground)))
        .padding(.horizontal)
        .padding(.top, 16)
    }

    private func StudentStatisticsCard(student: ClassStudent) -> some View {
        let summary = attendanceSummaries.first(where: { $0.studentName == student.name })

        return NavigationLink(destination: StudentLessonDetailView(student: student, classId: classItem.id)) {
            HStack(spacing: 16) {
                Circle()
                    .fill(LinearGradient(gradient: Gradient(colors: [Color.brown.opacity(0.6), Color.brown.opacity(0.2)]),
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 50, height: 50)
                    .overlay(Text(student.name.prefix(1).uppercased()).font(.system(size: 20, weight: .bold)).foregroundColor(.white))

                VStack(alignment: .leading, spacing: 4) {
                    Text(student.name).font(.system(size: 16, weight: .semibold)).foregroundColor(.primary)

                    if let summary = summary {
                        HStack(spacing: 4) {
                            Text("\(summary.totalPresent) von \(lessons.count) Einheiten")
                                .font(.system(size: 14)).foregroundColor(.secondary)
                            Text("(\(summary.attendancePercentage)%)")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(attendanceColor(summary.attendancePercentage))
                        }
                    } else {
                        Text("Keine Anwesenheitsdaten").font(.system(size: 14)).foregroundColor(.secondary)
                    }

                    if let summary = summary, summary.lastAttendanceDate != "Keine Daten" {
                        Text("Zuletzt: \(summary.lastAttendanceDate)").font(.system(size: 13)).foregroundColor(.secondary)
                    }
                }

                Spacer()
                Image(systemName: "chevron.right").foregroundColor(.gray).font(.caption)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.secondarySystemBackground)))
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func attendanceColor(_ percentage: Int) -> Color {
        if percentage >= 80 { return .green }
        else if percentage >= 50 { return .orange }
        else { return .red }
    }

    // MARK: - Empty, FAB, Progress
    struct EmptyStateView: View {
        let icon: String
        let title: String
        let description: String
        var body: some View {
            VStack(spacing: 20) {
                Image(systemName: icon).font(.system(size: 70))
                    .foregroundColor(Color.brown.opacity(0.5)).padding()
                Text(title).font(.system(size: 20, weight: .semibold, design: .rounded))
                Text(description).font(.system(size: 16)).foregroundColor(.secondary)
                    .multilineTextAlignment(.center).padding(.horizontal, 40)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(UIColor.systemGroupedBackground))
        }
    }

    struct FloatingActionButton: View {
        let icon: String; let action: () -> Void
        var body: some View {
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button(action: action) {
                        Image(systemName: icon)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 60, height: 60)
                            .background(
                                Circle()
                                    .fill(LinearGradient(
                                        gradient: Gradient(colors: [Color.brown, Color.brown.opacity(0.8)]),
                                        startPoint: .topLeading, endPoint: .bottomTrailing
                                    ))
                                    .shadow(color: Color.brown.opacity(0.4), radius: 8, x: 0, y: 4)
                            )
                    }
                    .padding(.trailing, 20)
                    .padding(.bottom, 20)
                }
            }
        }
    }

    // MARK: - Themen anlegen + Upload (Subcollection "attachments")
    private func createTopicAndUpload() {
        let topicId = UUID().uuidString
        let topicRef = Firestore.firestore()
            .collection("classes").document(classItem.id)
            .collection("topics").document(topicId)

        // Close the sheet immediately so we can see the progress view
        showNewTopicSheet = false

        // Basisdaten
        var data: [String:Any] = [
            "name": newTopicName,
            "text": newTopicText,
            "classId": classItem.id,
            "isVisible": true,
            "fileURL": "",
            "fileType": "pdf"
        ]

        let trimmedSubject = selectedTopicSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSubject.isEmpty {
            data["subject"] = trimmedSubject
        }

        topicRef.setData(data) { err in
            if let err = err {
                self.errorMessage = "Fehler beim Anlegen des Themas: \(err.localizedDescription)"
                return
            }
            self.uploadFiles(self.selectedFiles) { result in
                switch result {
                case .success(let attachments):
                    let group = DispatchGroup()
                    for att in attachments {
                        group.enter()
                        topicRef.collection("attachments").document(att.id).setData([
                            "id": att.id,
                            "url": att.url,
                            "type": att.type.rawValue,
                            "name": att.name
                        ]) { _ in group.leave() }
                    }
                    group.notify(queue: .main) {
                        if let first = attachments.first {
                            topicRef.updateData(["fileURL": first.url, "fileType": first.type.rawValue])
                        }
                        // Mapping aktualisieren
                        if !trimmedSubject.isEmpty {
                            self.subjectByTopicId[topicId] = trimmedSubject
                        }
                        self.fetchTopics {
                            self.toast("Thema erfolgreich hinzugefügt")
                            self.resetTopicForm()
                        }
                    }
                case .failure(let e):
                    self.errorMessage = "Upload-Fehler: \(e.localizedDescription)"
                }
            }
        }
    }

    private func uploadFiles(_ fileURLs: [URL], completion: @escaping (Result<[TopicAttachment], Error>) -> Void) {
        let storageRef = Storage.storage().reference()
        var uploaded: [TopicAttachment] = []
        var remaining = fileURLs.count

        DispatchQueue.main.async {
            isUploading = true
            uploadProgress = 0
            currentUploadingFile = fileURLs.first?.lastPathComponent ?? ""
        }

        func finishIfDone() {
            if remaining == 0 {
                DispatchQueue.main.async {
                    isUploading = false
                    uploadProgress = 1.0
                    withAnimation { showCompletionMessage = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        showCompletionMessage = false
                    }
                }
                completion(.success(uploaded))
            }
        }

        for (index, originalURL) in fileURLs.enumerated() {
            guard originalURL.startAccessingSecurityScopedResource() else {
                completion(.failure(NSError(domain: "FileError", code: -1,
                                            userInfo: [NSLocalizedDescriptionKey: "Zugriff verweigert: \(originalURL.lastPathComponent)"])))
                return
            }
            defer { originalURL.stopAccessingSecurityScopedResource() }

            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString + "-" + originalURL.lastPathComponent)
            do {
                if FileManager.default.fileExists(atPath: tmp.path) { try FileManager.default.removeItem(at: tmp) }
                try FileManager.default.copyItem(at: originalURL, to: tmp)
            } catch { completion(.failure(error)); return }

            let fileType: TopicAttachment.FileType = originalURL.pathExtension.lowercased() == "pdf" ? .pdf : .audio
            let remotePath = "class_files/\(UUID().uuidString)-\(originalURL.lastPathComponent)"
            let fileRef = storageRef.child(remotePath)
            let task = fileRef.putFile(from: tmp, metadata: nil)

            DispatchQueue.main.async {
                currentUploadingFile = originalURL.lastPathComponent
            }

            task.observe(.progress) { snap in
                if let p = snap.progress {
                    DispatchQueue.main.async {
                        let fileProgress = p.fractionCompleted
                        let baseProgress = Double(index) / Double(fileURLs.count)
                        let fileContribution = fileProgress / Double(fileURLs.count)
                        uploadProgress = min(0.99, baseProgress + fileContribution)
                    }
                }
            }
            task.observe(.success) { _ in
                fileRef.downloadURL { url, err in
                    remaining -= 1
                    if let err = err { completion(.failure(err)); return }
                    guard let url = url else {
                        completion(.failure(NSError(domain: "URL", code: -1, userInfo: [NSLocalizedDescriptionKey: "Keine Download-URL"])))
                        return
                    }
                    let att = TopicAttachment(
                        id: UUID().uuidString,
                        url: url.absoluteString,
                        type: fileType,
                        name: originalURL.lastPathComponent
                    )
                    uploaded.append(att)

                    if index < fileURLs.count - 1 && remaining > 0 {
                        DispatchQueue.main.async {
                            currentUploadingFile = fileURLs[index + 1].lastPathComponent
                        }
                    }
                    finishIfDone()
                }
            }
            task.observe(.failure) { snap in
                remaining -= 1
                if let error = snap.error { completion(.failure(error)) } else { finishIfDone() }
            }
        }
    }

    private func resetTopicForm() {
        selectedFiles.removeAll()
        newTopicName = ""
        newTopicText = ""
        selectedTopicSubject = ""
        isFilePickerPresented = false
    }

    // MARK: - Löschen inkl. Subcollection + Storage
    private func deleteTopicWithAttachments(topic: LessonTopic, index: Int) {
        let db = Firestore.firestore()
        let topicRef = db.collection("classes").document(classItem.id)
            .collection("topics").document(topic.id)

        topicRef.collection("attachments").getDocuments { snap, _ in
            let atts = snap?.documents ?? []
            let group = DispatchGroup()

            for d in atts {
                let data = d.data()
                if let url = data["url"] as? String {
                    let ref = Storage.storage().reference(forURL: url)
                    group.enter()
                    ref.delete { _ in group.leave() }
                }
                group.enter()
                d.reference.delete { _ in group.leave() }
            }

            let legacyURL = topic.fileURL
            if !legacyURL.isEmpty {
                let ref = Storage.storage().reference(forURL: legacyURL)
                group.enter()
                ref.delete { _ in group.leave() }
            }

            group.notify(queue: .main) {
                topicRef.delete { err in
                    if let err = err {
                        self.errorMessage = "Fehler beim Löschen: \(err.localizedDescription)"
                    } else {
                        self.topics.remove(at: index)
                        self.attachmentsMap[topic.id] = nil
                        self.subjectByTopicId[topic.id] = nil
                    }
                }
            }
        }
    }

    // MARK: - Laden
    private func loadClassDetails() {
        let group = DispatchGroup()
        let db = Firestore.firestore()

        group.enter()
        db.collection("classes").document(classItem.id).getDocument { snapshot, error in
            if let error = error {
                print("❌ Klassendaten: \(error.localizedDescription)")
            } else if let data = snapshot?.data(),
                      let accessCode = data["accessCode"] as? String {
                self.currentAccessCode = accessCode
            }
            group.leave()
        }

        group.enter(); fetchLessons { group.leave() }
        group.enter(); fetchStudents { group.leave() }
        group.enter(); fetchSubjectsFromSettings { group.leave() }
        group.enter(); fetchTopics { group.leave() }

        group.notify(queue: .main) {
            fetchAttendanceSummary()
            isLoading = false
        }
    }

    private func fetchLessons(completion: @escaping () -> Void) {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Fehler: Keine Schul-ID verfügbar."
            completion(); return
        }
        Firestore.firestore().collection("classes")
            .document(classItem.id)
            .collection("lessons")
            .getDocuments { snapshot, error in
                if let error = error {
                    errorMessage = "Fehler beim Abrufen der Unterrichtseinheiten: \(error.localizedDescription)"
                } else {
                    self.lessons = snapshot?.documents.compactMap { doc in
                        let data = doc.data()
                        return Lesson(
                            id: doc.documentID,
                            topic: data["topic"] as? String ?? "",
                            date: (data["date"] as? Timestamp)?.dateValue() ?? Date(),
                            classId: classItem.id,
                            schoolID: schoolID
                        )
                    } ?? []
                }
                self.computePresentCountsAndTeacherNames()
                completion()
            }
    }

    private func computePresentCountsAndTeacherNames() {
        let db = Firestore.firestore()
        let group = DispatchGroup()
        var presentTmp: [String:Int] = [:]
        var teacherTmp: [String:String] = [:]

        for lesson in lessons {
            // Anwesenheit zählen
            group.enter()
            db.collection("classes").document(classItem.id)
                .collection("lessons").document(lesson.id)
                .collection("attendance")
                .whereField("status", isEqualTo: "present")
                .getDocuments { snap, _ in
                    presentTmp[lesson.id] = snap?.documents.count ?? 0
                    group.leave()
                }

            // Lehrername
            group.enter()
            db.collection("classes").document(classItem.id)
                .collection("lessons").document(lesson.id)
                .getDocument { doc, _ in
                    let data = doc?.data() ?? [:]
                    if let tn = data["teacherName"] as? String, !tn.isEmpty {
                        teacherTmp[lesson.id] = tn
                        group.leave()
                    } else if let tid = data["teacherId"] as? String, !tid.isEmpty {
                        Firestore.firestore().collection("users").document(tid).getDocument { udoc, _ in
                            if let name = udoc?.data()?["name"] as? String { teacherTmp[lesson.id] = name }
                            group.leave()
                        }
                    } else {
                        group.leave()
                    }
                }
        }

        group.notify(queue: .main) {
            self.presentCountByLesson = presentTmp
            self.teacherNameByLesson = teacherTmp
        }
    }

    private func fetchStudents(completion: @escaping () -> Void) {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Fehler: Keine Schul-ID verfügbar."
            completion(); return
        }
        Firestore.firestore().collection("classes")
            .document(classItem.id)
            .collection("students")
            .getDocuments { snapshot, error in
                if let error = error {
                    errorMessage = "Fehler beim Abrufen der Schüler: \(error.localizedDescription)"
                } else {
                    self.students = snapshot?.documents.compactMap { doc in
                        let data = doc.data()
                        return ClassStudent(
                            id: doc.documentID,
                            name: data["name"] as? String ?? "Unbekannt",
                            schoolID: schoolID
                        )
                    } ?? []
                }
                completion()
            }
    }

    private func fetchTopics(completion: @escaping () -> Void) {
        let db = Firestore.firestore()
        db.collection("classes").document(classItem.id).collection("topics")
            .getDocuments { snapshot, error in
                if let error = error {
                    errorMessage = "Fehler beim Laden der Themen: \(error.localizedDescription)"
                    completion(); return
                }
                let docs = snapshot?.documents ?? []

                var subjMap: [String:String] = [:]
                let loaded: [LessonTopic] = docs.compactMap { doc in
                    let data = doc.data()
                    let subj = (data["subject"] as? String) ?? ""
                    subjMap[doc.documentID] = subj
                    return LessonTopic(
                        id: doc.documentID,
                        name: data["name"] as? String ?? "Unbenannt",
                        fileURL: data["fileURL"] as? String ?? "",
                        fileType: LessonTopic.FileType(rawValue: data["fileType"] as? String ?? "audio") ?? .audio,
                        text: data["text"] as? String ?? "",
                        classId: classItem.id,
                        isVisible: data["isVisible"] as? Bool ?? true
                    )
                }

                self.topics = loaded
                self.subjectByTopicId = subjMap

                self.fetchAllAttachments(for: loaded) { completion() }
            }
    }

    private func fetchAllAttachments(for topics: [LessonTopic], done: @escaping () -> Void) {
        let db = Firestore.firestore()
        let group = DispatchGroup()
        var map: [String:[TopicAttachment]] = [:]

        for t in topics {
            group.enter()
            db.collection("classes").document(classItem.id)
                .collection("topics").document(t.id)
                .collection("attachments")
                .getDocuments { snap, _ in
                    let atts = snap?.documents.compactMap { d -> TopicAttachment? in
                        let v = d.data()
                        guard let id = v["id"] as? String,
                              let url = v["url"] as? String,
                              let typeStr = v["type"] as? String,
                              let type = TopicAttachment.FileType(rawValue: typeStr),
                              let name = v["name"] as? String else { return nil }
                        return TopicAttachment(id: id, url: url, type: type, name: name)
                    } ?? []
                    map[t.id] = atts
                    group.leave()
                }
        }

        group.notify(queue: .main) {
            self.attachmentsMap = map
            done()
        }
    }

    // MARK: - Anwesenheit
    private func fetchAttendanceSummary() {
        let db = Firestore.firestore()
        var attendanceMap: [String: (totalPresent: Int, lastDate: Date?)] = [:]
        let group = DispatchGroup()

        for student in students {
            if attendanceMap[student.id] == nil {
                attendanceMap[student.id] = (totalPresent: 0, lastDate: nil)
            }
            group.enter()
            db.collection("classes").document(classItem.id).collection("lessons").getDocuments { snapshot, _ in
                let lessonDocs = snapshot?.documents ?? []
                let inner = DispatchGroup()
                for doc in lessonDocs {
                    inner.enter()
                    db.collection("classes").document(classItem.id)
                        .collection("lessons").document(doc.documentID)
                        .collection("attendance")
                        .whereField("studentId", isEqualTo: student.id)
                        .getDocuments { attendanceSnapshot, _ in
                            self.processAttendance(attendanceSnapshot?.documents ?? [], into: &attendanceMap)
                            inner.leave()
                        }
                }
                inner.notify(queue: .main) { group.leave() }
            }
        }

        group.notify(queue: .main) {
            self.attendanceSummaries = self.students.map { student in
                let data = attendanceMap[student.id] ?? (totalPresent: 0, lastDate: nil)
                let percentage = self.lessons.isEmpty ? 0 : Int((Double(data.totalPresent) / Double(self.lessons.count)) * 100)
                let lastDateFormatted = data.lastDate?.formatted(date: .abbreviated, time: .omitted) ?? "Keine Daten"
                return AttendanceSummary(studentName: student.name, totalPresent: data.totalPresent, attendancePercentage: percentage, lastAttendanceDate: lastDateFormatted)
            }.sorted { $0.studentName < $1.studentName }
        }
    }

    private func processAttendance(_ documents: [QueryDocumentSnapshot], into attendanceMap: inout [String: (totalPresent: Int, lastDate: Date?)]) {
        for document in documents {
            guard let studentId = document.data()["studentId"] as? String,
                  let status = document.data()["status"] as? String,
                  let date = (document.data()["date"] as? Timestamp)?.dateValue() else { continue }
            if status == "present" {
                attendanceMap[studentId]?.totalPresent += 1
                if let existing = attendanceMap[studentId]?.lastDate {
                    attendanceMap[studentId]?.lastDate = max(existing, date)
                } else {
                    attendanceMap[studentId]?.lastDate = date
                }
            }
        }
    }

    // MARK: - Bericht
    private func prepareAttendanceData(completion: @escaping ([String: [String: String]]) -> Void) {
        var attendanceData: [String: [String: String]] = [:]
        let group = DispatchGroup()

        for student in students {
            attendanceData[student.id] = [:]
            for lesson in lessons {
                group.enter()
                let db = Firestore.firestore()
                db.collection("classes")
                    .document(classItem.id)
                    .collection("lessons")
                    .document(lesson.id)
                    .collection("attendance")
                    .whereField("studentId", isEqualTo: student.id)
                    .getDocuments { snapshot, error in
                        if let error = error {
                            print("Fehler beim Abrufen der Anwesenheitsdaten: \(error.localizedDescription)")
                        } else {
                            let status = snapshot?.documents.first?["status"] as? String ?? "❌"
                            attendanceData[student.id]?[lesson.id] = status == "present" ? "✔️" : "❌"
                        }
                        group.leave()
                    }
            }
        }

        group.notify(queue: .main) { completion(attendanceData) }
    }

    private func handleAttendanceData(_ attendanceData: [String: [String: String]]) {
        let startDate = formattedDate(from: lessons.first?.date ?? Date())
        let endDate = formattedDate(from: lessons.last?.date ?? Date())
        let totalDates = lessons.count
        let totalPeople = students.count

        let totalPresenceCount = attendanceData.values.flatMap { $0.values }.filter { $0 == "✔️" }.count
        let avgVisitors = Double(totalPresenceCount) / Double(max(lessons.count, 1))
        let avgAttendancePercent = lessons.isEmpty ? 0 : Int((Double(totalPresenceCount) / (Double(lessons.count) * Double(max(students.count, 1)))) * 100)
        let avgDatesPerPerson = lessons.isEmpty ? 0 : Double(attendanceData.map { $0.value.values.filter { $0 == "✔️" }.count }.reduce(0, +)) / Double(max(students.count, 1))

        let attendanceCounts = lessons.map { lesson in attendanceData.values.filter { $0[lesson.id] == "✔️" }.count }
        let bestAttendance = attendanceCounts.max() ?? 0
        let worstAttendance = attendanceCounts.min() ?? 0

        let bestDate = formattedDate(from: lessons.max { a, b in
            attendanceData.values.filter { $0[a.id] == "✔️" }.count < attendanceData.values.filter { $0[b.id] == "✔️" }.count
        }?.date ?? Date())

        let worstDate = formattedDate(from: lessons.min { a, b in
            attendanceData.values.filter { $0[a.id] == "✔️" }.count < attendanceData.values.filter { $0[b.id] == "✔️" }.count
        }?.date ?? Date())

        let reportInfo = ReportInfo(
            startDate: startDate,
            endDate: endDate,
            totalDates: totalDates,
            totalPeople: totalPeople,
            avgVisitors: avgVisitors,
            avgAttendancePercent: avgAttendancePercent,
            avgDatesPerPerson: avgDatesPerPerson,
            bestAttendance: bestAttendance,
            bestDate: bestDate,
            worstAttendance: worstAttendance,
            worstDate: worstDate
        )

        let attendanceSummary = lessons.map { lesson in attendanceData.values.filter { $0[lesson.id] == "✔️" }.count }

        let reportGenerator = ReportGenerator()
        if let pdfData = reportGenerator.generatePDF(
            reportInfo: reportInfo,
            students: students,
            lessons: lessons,
            attendanceData: attendanceData,
            attendanceSummary: attendanceSummary
        ) {
            saveAndSharePDF(pdfData)
        }
    }

    private func formattedDate(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy"
        return formatter.string(from: date)
    }

    private func saveAndSharePDF(_ pdfData: Data) {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("AttendanceReport.pdf")
        do {
            try pdfData.write(to: tempURL)
            let activityVC = UIActivityViewController(activityItems: [tempURL], applicationActivities: nil)
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let rootViewController = windowScene.windows.first?.rootViewController {
                rootViewController.present(activityVC, animated: true, completion: nil)
            }
        } catch {
            print("Fehler beim Speichern der PDF-Datei: \(error.localizedDescription)")
        }
    }

    // MARK: - Sonstiges
    private func deleteLesson(at offsets: IndexSet) {
        let db = Firestore.firestore()
        offsets.forEach { index in
            let lesson = lessons[index]
            db.collection("classes").document(classItem.id).collection("lessons")
                .document(lesson.id).delete { err in
                    if let err = err {
                        errorMessage = "Fehler beim Löschen der Unterrichtseinheit: \(err.localizedDescription)"
                    } else {
                        self.lessons.remove(at: index)
                        self.fetchAttendanceSummary()
                    }
                }
        }
    }

    private func monthAbbreviation(_ month: Int) -> String {
        let df = DateFormatter(); df.dateFormat = "MMM"
        if let date = Calendar.current.date(from: DateComponents(year: 2023, month: month, day: 1)) {
            return df.string(from: date)
        }
        return ""
    }

    private func toast(_ text: String) {
        toastMessage = text; showToast = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withAnimation { showToast = false } }
    }

    // MARK: - Fach-Filterleiste
    @ViewBuilder
    private func SubjectFilterBar() -> some View {
        let options = combinedSubjectsSorted()
        if !options.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    let all = ["Alle"] + options
                    ForEach(all, id: \.self) { s in
                        Button {
                            subjectFilter = s
                        } label: {
                            Text(s)
                                .font(.system(size: 14, weight: subjectFilter == s ? .semibold : .regular))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(
                                    Capsule().fill(subjectFilter == s
                                                   ? Color.brown.opacity(0.2)
                                                   : Color(UIColor.secondarySystemBackground))
                                )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.horizontal)
                .padding(.top, 4)
            }
        }
    }

    // MARK: - Subjects laden + live hören
    private func fetchSubjectsFromSettings(completion: @escaping () -> Void) {
        guard let schoolID = userSession.schoolID else { completion(); return }
        Firestore.firestore().collection("settings").document(schoolID).getDocument { doc, _ in
            let data = doc?.data() ?? [:]
            let off = (data["subjects"] as? [String]) ?? []
            let top = (data["topicSubjects"] as? [String]) ?? []
            self.officialSubjects = off.sorted()
            self.topicSubjects = uniqueSorted(top)
            if combinedSubjectsSorted().isEmpty { self.subjectFilter = "Alle" }
            completion()
        }
    }

    private func startSettingsListener() {
        guard settingsListener == nil, let schoolID = userSession.schoolID else { return }
        settingsListener = Firestore.firestore()
            .collection("settings").document(schoolID)
            .addSnapshotListener { snapshot, _ in
                let data = snapshot?.data() ?? [:]
                let off = (data["subjects"] as? [String]) ?? []
                let top = (data["topicSubjects"] as? [String]) ?? []
                self.officialSubjects = off.sorted()
                self.topicSubjects = uniqueSorted(top)
            }
    }

    // MARK: - Admin-Flag laden
    private func loadAdminFlag() {
        guard let uid = Auth.auth().currentUser?.uid else {
            self.isAdminUser = false
            return
        }
        Firestore.firestore().collection("users").document(uid).getDocument { doc, _ in
            // Variante A: role == "admin"
            let role = (doc?.data()?["role"] as? String ?? "").lowercased()
            self.isAdminUser = (role == "admin")

            // Variante B (falls du Bool verwendest):
            // let isAdmin = (doc?.data()?["isAdmin"] as? Bool) ?? false
            // self.isAdminUser = isAdmin
        }
    }

    // MARK: - Themen-Fach hinzufügen (nur Admin)
    private func addTopicSubjectToSchool(_ name: String, completion: @escaping () -> Void = {}) {
        guard isAdminUser else {
            toast("Nur Admins dürfen Themen-Fächer anlegen.")
            completion(); return
        }
        guard let schoolID = userSession.schoolID else {
            toast("Schul-ID fehlt."); completion(); return
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { completion(); return }

        let db = Firestore.firestore()
        let docRef = db.collection("settings").document(schoolID)

        docRef.getDocument { snap, err in
            if let err = err {
                self.toast("Fehler: \(err.localizedDescription)")
                completion(); return
            }
            var data = snap?.data() ?? [:]
            var current = (data["topicSubjects"] as? [String]) ?? []
            // Duplikate (case-insensitive) vermeiden
            if current.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                completion(); return
            }
            current.append(trimmed)
            current = self.uniqueSorted(current)
            docRef.setData(["topicSubjects": current], merge: true) { error in
                if let error = error {
                    self.toast("Fehler beim Speichern: \(error.localizedDescription)")
                } else {
                    self.toast("Kategorie hinzugefügt")
                }
                completion()
            }
        }
    }

    // MARK: - Helpers
    private func combinedSubjectsSorted() -> [String] {
        uniqueSorted(officialSubjects + topicSubjects)
    }

    private func uniqueSorted(_ arr: [String]) -> [String] {
        // Case-insensitive unique + sort
        var set = Set<String>()
        var res: [String] = []
        for s in arr {
            let key = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { continue }
            let lower = key.lowercased()
            if !set.contains(lower) {
                set.insert(lower)
                res.append(key)
            }
        }
        return res.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}

// MARK: - AddTopicView (Mehrfachauswahl + Fächer + Admin-Add)
struct AddTopicView: View {
    @Binding var newTopicName: String
    @Binding var newTopicText: String
    @Binding var selectedFiles: [URL]
    @Binding var isFilePickerPresented: Bool
    @Binding var isUploading: Bool
    @Binding var uploadProgress: Double
    @Binding var errorMessage: String?

    // Fächer
    let officialSubjects: [String]
    let topicSubjects: [String]
    @Binding var selectedSubject: String

    // Admin
    let isAdmin: Bool
    let onCreateTopicSubject: (String) -> Void

    @Environment(\.presentationMode) var presentationMode
    let onUpload: () -> Void

    // UI intern
    @State private var showAddTopicSubjectSheet = false
    @State private var newTopicSubjectName: String = ""

    var combinedSubjects: [String] {
        var all = officialSubjects + topicSubjects
        // unique (case-insensitive)
        var set = Set<String>(); var res: [String] = []
        for s in all {
            let k = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !k.isEmpty else { continue }
            let l = k.lowercased()
            if !set.contains(l) { set.insert(l); res.append(k) }
        }
        return res.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Name des Materials")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                        TextField("", text: $newTopicName)
                            .placeholder(when: newTopicName.isEmpty) {
                                Text("Name eingeben...").foregroundColor(.gray.opacity(0.5))
                            }
                            .padding()
                            .background(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.3), lineWidth: 1))
                    }

                    // Fach-Auswahl: nur anzeigen, wenn es mind. ein Fach gibt
                    if !combinedSubjects.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Fach")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.secondary)

                            Menu {
                                if !officialSubjects.isEmpty {
                                    ForEach(officialSubjects, id: \.self) { s in
                                        Button(s) { selectedSubject = s }
                                    }
                                }
                                if !officialSubjects.isEmpty && !topicSubjects.isEmpty { Divider() }
                                if !topicSubjects.isEmpty {
                                    ForEach(topicSubjects, id: \.self) { s in
                                        Button(s) { selectedSubject = s }
                                    }
                                }
                                if isAdmin {
                                    Divider()
                                    Button {
                                        showAddTopicSubjectSheet = true
                                    } label: {
                                        Label("Neue Kategorie hinzufügen", systemImage: "plus")
                                    }
                                }
                            } label: {
                                HStack {
                                    Text(selectedSubject.isEmpty ? "Bitte Fach wählen" : selectedSubject)
                                    Spacer()
                                    Image(systemName: "chevron.down")
                                }
                                .padding()
                                .background(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.3), lineWidth: 1))
                            }
                        }
                    } else if isAdmin {
                        // Keine Fächer vorhanden: Admin kann direkt ein Themen-Fach anlegen
                        Button {
                            showAddTopicSubjectSheet = true
                        } label: {
                            HStack {
                                Image(systemName: "plus.circle.fill")
                                Text("Neue Kategorie anlegen")
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption)
                            }
                            .foregroundColor(.brown)
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.brown.opacity(0.5), lineWidth: 1)
                                    .background(Color.brown.opacity(0.05))
                                    .cornerRadius(12)
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Dateien auswählen")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                        Button { isFilePickerPresented = true } label: {
                            HStack {
                                Image(systemName: "arrow.up.doc").font(.system(size: 18))
                                Text("PDF- und Audiodateien auswählen (Mehrfachauswahl)")
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundColor(.gray)
                            }
                            .foregroundColor(.brown)
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.brown.opacity(0.5), lineWidth: 1)
                                    .background(Color.brown.opacity(0.05))
                                    .cornerRadius(12)
                            )
                        }

                        if !selectedFiles.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(Array(selectedFiles.enumerated()), id: \.offset) { idx, url in
                                    HStack {
                                        Image(systemName: url.pathExtension.lowercased() == "pdf" ? "doc.text.fill" : "waveform")
                                            .foregroundColor(url.pathExtension.lowercased() == "pdf" ? .orange : .brown)
                                        Text(url.lastPathComponent).lineLimit(1)
                                        Spacer()
                                        Button { selectedFiles.remove(at: idx) } label: {
                                            Image(systemName: "xmark.circle.fill").foregroundColor(.gray)
                                        }.buttonStyle(PlainButtonStyle())
                                    }
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(UIColor.secondarySystemBackground)))
                                }
                            }
                        }
                    }
                    .fileImporter(
                        isPresented: $isFilePickerPresented,
                        allowedContentTypes: [UTType.pdf, UTType.audio],
                        allowsMultipleSelection: true
                    ) { result in
                        switch result {
                        case .success(let urls):
                            let newOnes = urls.filter { u in !selectedFiles.contains(where: { $0 == u }) }
                            selectedFiles.append(contentsOf: newOnes)
                        case .failure(let error):
                            errorMessage = "Fehler: \(error.localizedDescription)"
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notizen (optional)").font(.system(size: 14, weight: .medium)).foregroundColor(.secondary)
                        ZStack(alignment: .topLeading) {
                            if newTopicText.isEmpty {
                                Text("Hinweise für Schüler...")
                                    .padding(.top, 12).padding(.leading, 8)
                                    .foregroundColor(.gray.opacity(0.5))
                            }
                            TextEditor(text: $newTopicText).frame(minHeight: 100).padding(4)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.3), lineWidth: 1))
                    }

                    if let error = errorMessage, !error.isEmpty {
                        Text(error).font(.footnote).foregroundColor(.red).padding(.top, -10)
                    }
                }
                .padding()
            }
            .navigationBarTitle("Neues Material", displayMode: .inline)
            .navigationBarItems(
                leading: Button("Abbrechen") { presentationMode.wrappedValue.dismiss() },
                trailing: Button("Hochladen") { onUpload() }
                    .disabled(newTopicName.isEmpty || selectedFiles.isEmpty)
            )
            .sheet(isPresented: $showAddTopicSubjectSheet) {
                NavigationView {
                    Form {
                        Section(header: Text("Kategorie")) {
                            TextField("z. B. Hymnen", text: $newTopicSubjectName)
                                .autocapitalization(.words)
                        }
                    }
                    .navigationBarTitle("Neue Kategorie", displayMode: .inline)
                    .navigationBarItems(
                        leading: Button("Abbrechen") { showAddTopicSubjectSheet = false },
                        trailing: Button("Speichern") {
                            let name = newTopicSubjectName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !name.isEmpty else { return }
                            onCreateTopicSubject(name)
                            selectedSubject = name
                            newTopicSubjectName = ""
                            showAddTopicSubjectSheet = false
                        }
                    )
                }
            }
        }
    }
}

// MARK: - Placeholder-Erweiterung
extension View {
    func placeholder<Content: View>(
        when shouldShow: Bool,
        alignment: Alignment = .leading,
        @ViewBuilder placeholder: () -> Content
    ) -> some View {
        ZStack(alignment: alignment) {
            placeholder().opacity(shouldShow ? 1 : 0)
            self
        }
    }
}

// MARK: - ReportInfo
struct ReportInfo {
    let startDate: String
    let endDate: String
    let totalDates: Int
    let totalPeople: Int
    let avgVisitors: Double
    let avgAttendancePercent: Int
    let avgDatesPerPerson: Double
    let bestAttendance: Int
    let bestDate: String
    let worstAttendance: Int
    let worstDate: String
}

// MARK: - UploadProgressView
struct UploadProgressView: View {
    let progress: Double
    let fileName: String

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Image(systemName: "arrow.up.doc.fill")
                    .font(.system(size: 24))
                    .foregroundColor(.brown)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Datei wird hochgeladen...")
                        .font(.headline)
                        .foregroundColor(.primary)

                    if !fileName.isEmpty {
                        Text(fileName)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                Text("\(Int(progress * 100))%")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.brown)
            }

            VStack(spacing: 6) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 10)

                    RoundedRectangle(cornerRadius: 8)
                        .fill(LinearGradient(
                            gradient: Gradient(colors: [Color.brown.opacity(0.7), Color.brown]),
                            startPoint: .leading,
                            endPoint: .trailing
                        ))
                        .frame(width: max(CGFloat(progress) * UIScreen.main.bounds.width - 48, 0), height: 10)
                        .animation(.linear(duration: 0.2), value: progress)
                }

                if progress < 1.0 {
                    Text("Bitte warten Sie, bis der Upload abgeschlossen ist...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Text("Upload abgeschlossen!")
                        .font(.caption)
                        .foregroundColor(.green)
                }
            }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.secondarySystemBackground))
                .shadow(color: Color.black.opacity(0.1), radius: 5, x: 0, y: 2)
        )
        .padding()
        .transition(.opacity)
    }
}
#endif
