#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore

struct StudentClassDetailView: View {
    // MARK: - Properties
    let classItem: ClassInfo
    @State private var topics: [LessonTopic] = []
    @State private var errorMessage: String? = nil
    @State private var isLoading = false
    @State private var animateBackground = false
    @State private var refreshSpin = false

    @Environment(\.presentationMode) var presentationMode
    @EnvironmentObject var userSession: UserSession

    private let primaryColor = Color.brown
    private let accentColor = Color.orange

    // Fächer / Filter
    @State private var officialSubjects: [String] = []         // settings/{schoolID}.subjects
    @State private var topicSubjects: [String] = []            // settings/{schoolID}.topicSubjects
    @State private var subjectFilter: String = "Alle"          // aktive Filterauswahl
    @State private var subjectByTopicId: [String:String] = [:] // topicId -> subject (aus DB)

    // Optional: Live-Listener auf settings
    @State private var settingsListener: ListenerRegistration? = nil

    // News
    @State private var showNewsSheet = false
    @State private var unreadNewsCount: Int = 0
    private var lastReadKey: String { "lastRead_news_\(classItem.id)" }

    // MARK: - View
    var body: some View {
        ZStack {
            Color(UIColor.systemBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                customNavigationBar

                // Filterleiste (nur anzeigen, wenn es überhaupt Fächer gibt)
                SubjectFilterBar()

                if let errorMessage = errorMessage {
                    errorBanner(message: errorMessage)
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                if isLoading {
                    Spacer()
                    loadingView
                    Spacer()
                } else {
                    // Gefilterte Liste
                    let filteredTopics: [LessonTopic] = topics.filter { t in
                        let subj = subjectByTopicId[t.id] ?? ""
                        let hasSubjects = !combinedSubjectsSorted().isEmpty
                        if !hasSubjects { return true }                 // keine Fächer → kein Filter aktiv
                        if subjectFilter == "Alle" { return true }
                        return subj.caseInsensitiveCompare(subjectFilter) == .orderedSame
                    }

                    if filteredTopics.isEmpty {
                        Spacer()
                        emptyStateView
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 16) {
                                ForEach(filteredTopics) { topic in
                                    NavigationLink(destination: TopicDetailView(topic: topic)) {
                                        ModernTopicCard(
                                            topic: topic,
                                            subject: subjectByTopicId[topic.id] ?? ""
                                        )
                                    }
                                    .buttonStyle(PressableButtonStyle())
                                }
                                Color.clear.frame(height: 20)
                            }
                            .padding()
                        }
                        .scrollIndicators(.hidden)
                    }
                }
            }
            .navigationBarHidden(true)
        }
        // News-Sheet + onDismiss -> als gelesen markieren & Badge aktualisieren
        .sheet(isPresented: $showNewsSheet, onDismiss: {
            markAllNewsAsRead()
            refreshUnreadCount()
        }) {
            ClassNewsView(classID: classItem.id)
        }
        .onAppear {
            isLoading = true
            refreshSpin = true
            fetchSettings()          // Fächer laden
            startSettingsListener()  // optional live updates
            fetchTopics()
            refreshUnreadCount()     // Unread-Badge initial laden

            withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                animateBackground = true
            }
        }
        .onDisappear {
            settingsListener?.remove()
            settingsListener = nil
        }
        .onChange(of: isLoading) { loading in
            refreshSpin = loading
        }
    }

    // MARK: - Custom Navigation Bar
    var customNavigationBar: some View {
        ZStack {
            Rectangle()
                .fill(Color.white)
                .frame(height: 90)
                .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)

            HStack(spacing: 16) {
                // Back
                Button {
                    presentationMode.wrappedValue.dismiss()
                } label: {
                    ZStack {
                        Circle()
                            .fill(primaryColor.opacity(0.1))
                            .frame(width: 38, height: 38)
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(primaryColor)
                    }
                }
                .buttonStyle(ScaleButtonStyle())

                // Class info
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(primaryColor)
                            .frame(width: 38, height: 38)
                        Text(classItem.name.prefix(1).uppercased())
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(classItem.name)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        Text("Unterrichtsmaterial")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                // NEWS button (links vom Refresh) mit Badge
                Button {
                    showNewsSheet = true
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Circle()
                            .fill(primaryColor.opacity(0.1))
                            .frame(width: 38, height: 38)
                            .overlay(
                                Image(systemName: "newspaper")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(primaryColor)
                            )

                        if unreadNewsCount > 0 {
                            Text("\(unreadNewsCount)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.red))
                                .offset(x: 8, y: -8)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                }
                .buttonStyle(ScaleButtonStyle())
                .accessibilityLabel("News anzeigen")

                // REFRESH button
                Button {
                    isLoading = true
                    fetchSettings()
                    fetchTopics()
                    refreshUnreadCount()
                } label: {
                    Circle()
                        .fill(primaryColor.opacity(0.1))
                        .frame(width: 38, height: 38)
                        .overlay(
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(primaryColor)
                                .rotationEffect(.degrees(refreshSpin ? 360 : 0))
                                .animation(
                                    refreshSpin
                                    ? .linear(duration: 1).repeatForever(autoreverses: false)
                                    : .default,
                                    value: refreshSpin
                                )
                                .drawingGroup()
                        )
                }
                .buttonStyle(ScaleButtonStyle())
                .disabled(isLoading)
                .accessibilityLabel("Aktualisieren")
            }
            .padding(.horizontal, 20)
        }
    }

    // MARK: - Filterleiste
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
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 4)
            }
        }
    }

    // MARK: - Loading View
    var loadingView: some View {
        VStack(spacing: 30) {
            ZStack {
                Circle()
                    .stroke(primaryColor.opacity(0.3), lineWidth: 3)
                    .frame(width: 60, height: 60)
                    .scaleEffect(animateBackground ? 1.1 : 1.0)
                Circle()
                    .stroke(primaryColor.opacity(0.2), lineWidth: 3)
                    .frame(width: 90, height: 90)
                    .scaleEffect(animateBackground ? 1.1 : 1.0)
                Circle()
                    .stroke(primaryColor.opacity(0.1), lineWidth: 3)
                    .frame(width: 120, height: 120)
                    .scaleEffect(animateBackground ? 1.1 : 1.0)
                Circle()
                    .trim(from: 0, to: 0.7)
                    .stroke(primaryColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .frame(width: 50, height: 50)
                    .rotationEffect(.degrees(refreshSpin ? 360 : 0))
                    .animation(.linear(duration: 1).repeatForever(autoreverses: false), value: refreshSpin)
                Image(systemName: "doc.text.fill")
                    .font(.system(size: 18))
                    .foregroundColor(primaryColor)
            }
            Text("Lade Unterrichtsmaterial…")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.secondary)
        }
    }

    // MARK: - Empty State
    var emptyStateView: some View {
        VStack(spacing: 30) {
            ZStack {
                Circle()
                    .stroke(primaryColor.opacity(0.2), lineWidth: 4)
                    .frame(width: 140, height: 140)
                    .scaleEffect(animateBackground ? 1.05 : 1.0)
                Circle()
                    .stroke(primaryColor.opacity(0.15), lineWidth: 4)
                    .frame(width: 180, height: 180)
                    .scaleEffect(animateBackground ? 1.05 : 1.0)
                Circle()
                    .stroke(primaryColor.opacity(0.1), lineWidth: 4)
                    .frame(width: 220, height: 220)
                    .scaleEffect(animateBackground ? 1.05 : 1.0)
                Circle()
                    .fill(primaryColor)
                    .frame(width: 120, height: 120)
                    .shadow(color: primaryColor.opacity(0.3), radius: 15, x: 0, y: 8)
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 50))
                    .foregroundColor(.white)
            }
            VStack(spacing: 16) {
                Text("Keine Materialien gefunden")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(.primary)
                Text("Prüfe eine andere Filterauswahl oder versuche es später erneut.")
                    .font(.system(size: 17))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
                    .lineSpacing(4)
            }
        }
        .padding(20)
    }

    // MARK: - Error Banner
    func errorBanner(message: String) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.white)
            Text(message)
                .font(.subheadline)
                .foregroundColor(.white)
            Spacer()
            Button {
                withAnimation { errorMessage = nil }
            } label: {
                Image(systemName: "xmark")
                    .foregroundColor(.white)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.red)
                .shadow(color: Color.red.opacity(0.3), radius: 5, x: 0, y: 3)
        )
    }

    // MARK: - Firestore: Settings (Subjects)
    private func fetchSettings() {
        guard let schoolID = userSession.schoolID else { return }
        Firestore.firestore().collection("settings").document(schoolID).getDocument { doc, _ in
            let data = doc?.data() ?? [:]
            let off = (data["subjects"] as? [String]) ?? []
            let top = (data["topicSubjects"] as? [String]) ?? []
            self.officialSubjects = off.sorted()
            self.topicSubjects = uniqueSorted(top)
            if combinedSubjectsSorted().isEmpty { self.subjectFilter = "Alle" }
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

    // MARK: - Firestore: Topics
    private func fetchTopics() {
        let db = Firestore.firestore()
        var query: Query = db.collection("classes")
            .document(classItem.id)
            .collection("topics")

        if userSession.role == "student" {
            query = query.whereField("isVisible", isEqualTo: true)
        }

        query.getDocuments { snapshot, error in
            if let error = error {
                self.errorMessage = "Fehler beim Laden: \(error.localizedDescription)"
                self.isLoading = false
                return
            }

            let documents = snapshot?.documents ?? []
            var subjMap: [String:String] = [:]

            self.topics = documents.compactMap { doc -> LessonTopic? in
                let data = doc.data()
                guard
                    let name = data["name"] as? String,
                    let text = data["text"] as? String,
                    let fileTypeString = data["fileType"] as? String,
                    let fileURL = data["fileURL"] as? String
                else { return nil }

                // subject (optional) einlesen
                if let s = data["subject"] as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    subjMap[doc.documentID] = s
                } else {
                    subjMap[doc.documentID] = ""
                }

                let fileType: LessonTopic.FileType
                switch fileTypeString.lowercased() {
                case "pdf":   fileType = .pdf
                case "audio": fileType = .audio
                default:      return nil
                }

                return LessonTopic(
                    id: doc.documentID,
                    name: name,
                    fileURL: fileURL,
                    fileType: fileType,
                    text: text,
                    classId: classItem.id,
                    isVisible: data["isVisible"] as? Bool ?? false
                )
            }

            self.subjectByTopicId = subjMap

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                self.isLoading = false
            }
        }
    }

    // MARK: - News Badge Helpers
    private func safeFirestoreDate(_ date: Date?) -> Date {
        // Firestore mag keine extrem alten Daten; 1970 ist safe
        let minAllowed = Date(timeIntervalSince1970: 0)
        guard let d = date else { return minAllowed }
        return max(d, minAllowed)
    }

    private func refreshUnreadCount() {
        // „Zuletzt gelesen“ aus UserDefaults lesen und clampen
        let raw = UserDefaults.standard.object(forKey: lastReadKey) as? Date
        let lastRead = safeFirestoreDate(raw)

        Firestore.firestore()
            .collection("classes").document(classItem.id)
            .collection("news")
            .whereField("createdAt", isGreaterThan: Timestamp(date: lastRead))
            .getDocuments { snapshot, _ in
                let count = snapshot?.documents.count ?? 0
                withAnimation(.spring()) {
                    self.unreadNewsCount = count
                }
            }
    }

    private func markAllNewsAsRead() {
        let now = Date()
        UserDefaults.standard.set(now, forKey: lastReadKey)
        UserDefaults.standard.synchronize()
        withAnimation(.easeInOut) {
            self.unreadNewsCount = 0
        }
    }

    // MARK: - Helpers (Subjects)
    private func combinedSubjectsSorted() -> [String] {
        uniqueSorted(officialSubjects + topicSubjects)
    }

    private func uniqueSorted(_ arr: [String]) -> [String] {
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

// MARK: - FileType Theme Color
extension LessonTopic.FileType {
    var themeColor: Color {
        switch self {
        case .pdf:   return .brown
        case .audio: return .green
        }
    }
}

// MARK: - Topic Card
struct ModernTopicCard: View {
    let topic: LessonTopic
    let subject: String

    @State private var isPressed = false

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(topic.fileType.themeColor.opacity(0.15))
                    .frame(width: 60, height: 60)
                    .shadow(color: topic.fileType.themeColor.opacity(0.2), radius: 4, x: 0, y: 2)
                Image(systemName: topic.fileType == .pdf ? "doc.fill" : "headphones.circle.fill")
                    .font(.system(size: 26))
                    .foregroundColor(topic.fileType.themeColor)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(topic.name)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.primary)
                        .lineLimit(2)
                    Spacer()
                    if !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(subject)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.brown.opacity(0.15)))
                            .foregroundColor(.brown)
                            .lineLimit(1)
                    }
                }
                Text(topic.text)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                HStack {
                    Text(topic.fileType.rawValue.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(topic.fileType.themeColor)
                        .cornerRadius(8)
                }
                .padding(.top, 4)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.secondary)
                .padding(12)
                .background(Color(UIColor.systemGray6))
                .clipShape(Circle())
                .opacity(isPressed ? 0.8 : 1.0)
                .offset(x: isPressed ? 5 : 0)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.systemBackground))
                .shadow(
                    color: Color.black.opacity(isPressed ? 0.05 : 0.1),
                    radius: isPressed ? 4 : 8,
                    x: 0,
                    y: isPressed ? 2 : 4
                )
        )
        .scaleEffect(isPressed ? 0.98 : 1)
        .contentShape(Rectangle())
    }
}
#endif
