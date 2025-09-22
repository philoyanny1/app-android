#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore

struct StudentLessonDetailView: View {
    let student: ClassStudent
    let classId: String
    
    @State private var lessonAttendances: [(Lesson, String)] = [] // Lesson und Status
    @State private var errorMessage: String? = nil
    @State private var isLoading = true
    @State private var showErrorToast = false
    @State private var selectedFilter = 0 // 0: Alle, 1: Anwesend, 2: Abwesend
    @State private var searchText = ""
    @Environment(\.colorScheme) var colorScheme
    
    private var filteredAttendances: [(Lesson, String)] {
        let filtered = lessonAttendances.filter { lesson, status in
            if searchText.isEmpty || lesson.topic.localizedCaseInsensitiveContains(searchText) {
                switch selectedFilter {
                case 1: return status == "present" || status == "anwesend"
                case 2: return status == "absent" || status == "abwesend"
                default: return true
                }
            }
            return false
        }
        return filtered
    }
    
    // Statistiken berechnen
    private var attendanceStats: (total: Int, present: Int, absent: Int, percentage: Int) {
        let total = lessonAttendances.count
        let present = lessonAttendances.filter { $0.1 == "present" || $0.1 == "anwesend" }.count
        let absent = total - present
        let percentage = total > 0 ? (present * 100) / total : 0
        
        return (total, present, absent, percentage)
    }
    
    var body: some View {
        ZStack {
            // Hintergrund
            Color(UIColor.systemGroupedBackground)
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                if isLoading {
                    LoadingView()
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            // Schülerinfo und Statistiken
                            StudentInfoCard()
                            
                            // Suchleiste
                            SearchBar()
                            
                            // Filter für Anwesenheitsstatus
                            FilterButtons()
                            
                            // Liste der Unterrichtseinheiten
                            AttendanceListView()
                            
                            // Abstand am Ende der Liste
                            Spacer(minLength: 30)
                        }
                        .padding(.horizontal)
                        .padding(.top, 16)
                    }
                    .refreshable {
                        await refreshData()
                    }
                }
            }
            
            // Error Toast
            if showErrorToast, let errorMessage = errorMessage {
                VStack {
                    Spacer()
                    
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundColor(.white)
                        
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundColor(.white)
                            .lineLimit(2)
                        
                        Spacer()
                        
                        Button(action: {
                            withAnimation {
                                showErrorToast = false
                            }
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white.opacity(0.7))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.red.opacity(0.9))
                            .shadow(color: Color.black.opacity(0.15), radius: 10, x: 0, y: 5)
                    )
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
                }
                .transition(.move(edge: .bottom))
                .animation(.spring(), value: showErrorToast)
                .zIndex(1)
            }
        }
        .navigationTitle("Anwesenheitsübersicht")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            fetchLessonAttendances()
        }
        .onChange(of: errorMessage) { newValue in
            withAnimation {
                showErrorToast = newValue != nil
            }
        }
    }
    
    // MARK: - Components
    
    @ViewBuilder
    private func LoadingView() -> some View {
        VStack {
            Spacer()
            ProgressView()
                .scaleEffect(1.5)
                .padding()
            Text("Anwesenheitsdaten werden geladen...")
                .font(.subheadline)
                .foregroundColor(.secondary)
            Spacer()
        }
    }
    
    @ViewBuilder
    private func StudentInfoCard() -> some View {
        VStack(spacing: 16) {
            // Schülerinfo
            HStack(spacing: 16) {
                // Avatar mit Initialen
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            gradient: Gradient(colors: [.brown.opacity(0.7), .brown]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 60, height: 60)
                        .shadow(color: .brown.opacity(0.2), radius: 4, x: 0, y: 2)
                    
                    Text(String(student.name.prefix(1).uppercased()))
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(student.name)
                        .font(.title3)
                        .fontWeight(.bold)
                    
                    Text("\(attendanceStats.total) Einheiten insgesamt")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
            }
            
            // Anwesenheitsstatistiken
            HStack(spacing: 12) {
                // Anwesenheiten
                StatCard(
                    value: "\(attendanceStats.present)",
                    label: "Anwesend",
                    iconName: "checkmark.circle",
                    color: .green
                )
                
                // Abwesenheiten
                StatCard(
                    value: "\(attendanceStats.absent)",
                    label: "Abwesend",
                    iconName: "xmark.circle",
                    color: .red
                )
                
                // Prozent
                StatCard(
                    value: "\(attendanceStats.percentage)%",
                    label: "Quote",
                    iconName: "percent",
                    color: .brown
                )
            }
            
            // Anwesenheitsbalken
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Anwesenheitsrate")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    
                    Spacer()
                    
                    Text("\(attendanceStats.present)/\(attendanceStats.total)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        // Hintergrund
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.gray.opacity(0.2))
                            .frame(height: 12)
                        
                        // Fortschritt
                        RoundedRectangle(cornerRadius: 6)
                            .fill(
                                LinearGradient(
                                    gradient: Gradient(colors: [.green.opacity(0.7), .green]),
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: attendanceStats.total > 0 ? CGFloat(attendanceStats.present) / CGFloat(attendanceStats.total) * geometry.size.width : 0, height: 12)
                    }
                }
                .frame(height: 12)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(colorScheme == .dark ? Color(UIColor.secondarySystemBackground) : .white)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        )
    }
    
    @ViewBuilder
    private func StatCard(value: String, label: String, iconName: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: iconName)
                .font(.system(size: 16))
                .foregroundColor(color)
                .frame(width: 32, height: 32)
                .background(
                    Circle()
                        .fill(color.opacity(0.1))
                )
            
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.primary)
            
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground))
        )
    }
    
    @ViewBuilder
    private func SearchBar() -> some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            
            TextField("Nach Thema suchen", text: $searchText)
                .font(.system(size: 16))
            
            if !searchText.isEmpty {
                Button(action: {
                    searchText = ""
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(colorScheme == .dark ? Color(UIColor.secondarySystemBackground) : Color(UIColor.secondarySystemBackground))
        )
    }
    
    @ViewBuilder
    private func FilterButtons() -> some View {
        HStack(spacing: 10) {
            ForEach(0..<3) { index in
                Button(action: {
                    withAnimation {
                        selectedFilter = index
                    }
                }) {
                    Text(["Alle", "Anwesend", "Abwesend"][index])
                        .font(.system(size: 14, weight: selectedFilter == index ? .semibold : .regular))
                        .foregroundColor(selectedFilter == index ? .white : .primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(selectedFilter == index
                                     ? [Color.brown, Color.green, Color.red][index]
                                     : (colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground)))
                        )
                }
            }
        }
    }
    
    @ViewBuilder
    private func AttendanceListView() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Text("Unterrichtseinheiten")
                    .font(.headline)
                
                Spacer()
                
                if !lessonAttendances.isEmpty {
                    Text("\(filteredAttendances.count) Einträge")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            if lessonAttendances.isEmpty {
                // Leerzustand
                EmptyStateView(message: "Keine Unterrichtsdaten gefunden")
            } else if filteredAttendances.isEmpty {
                // Keine Suchergebnisse
                EmptyStateView(message: "Keine Einheiten entsprechen deinen Filterkriterien")
            } else {
                // Liste der Einheiten
                VStack(spacing: 0) {
                    ForEach(filteredAttendances, id: \.0.id) { (lesson, status) in
                        AttendanceRow(lesson: lesson, status: status)
                        
                        if lesson.id != filteredAttendances.last?.0.id {
                            Divider()
                                .padding(.leading, 60)
                        }
                    }
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(colorScheme == .dark ? Color(UIColor.secondarySystemBackground) : .white)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        )
    }
    
    @ViewBuilder
    private func AttendanceRow(lesson: Lesson, status: String) -> some View {
        HStack(spacing: 16) {
            // Datum
            VStack {
                Text(formattedDateDay(from: lesson.date))
                    .font(.system(size: 16, weight: .bold))
                Text(formattedDateMonth(from: lesson.date))
                    .font(.caption)
                    .fontWeight(.medium)
            }
            .foregroundColor(.white)
            .frame(width: 40, height: 40)
            .background(
                Circle()
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [Color.brown.opacity(0.7), Color.brown]),
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            
            // Thema
            VStack(alignment: .leading, spacing: 4) {
                Text(lesson.topic)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                
                Text(formattedDate(from: lesson.date))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Status
            HStack(spacing: 6) {
                Circle()
                    .fill(status == "anwesend" || status == "present" ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                
                Text(status == "anwesend" || status == "present" ? "Anwesend" : "Abwesend")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(status == "anwesend" || status == "present" ? .green : .red)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(status == "anwesend" || status == "present"
                         ? Color.green.opacity(0.1)
                         : Color.red.opacity(0.1))
            )
        }
        .padding(.vertical, 12)
    }
    
    @ViewBuilder
    private func EmptyStateView(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.system(size: 40))
                .foregroundColor(.gray.opacity(0.6))
            
            Text(message)
                .font(.system(size: 16))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }
    
    // MARK: - Helper Methods
    
    private func formattedDate(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy"
        return formatter.string(from: date)
    }
    
    private func formattedDateDay(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd"
        return formatter.string(from: date)
    }
    
    private func formattedDateMonth(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM"
        return formatter.string(from: date)
    }
    
    private func refreshData() async {
        return await withCheckedContinuation { continuation in
            isLoading = true
            fetchLessonAttendances()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                continuation.resume()
            }
        }
    }
    
    // MARK: - Data Operations
    
    private func fetchLessonAttendances() {
        let db = Firestore.firestore()
        db.collection("classes")
            .document(classId)
            .collection("lessons")
            .getDocuments { snapshot, error in
                guard let lessonDocs = snapshot?.documents, error == nil else {
                    self.errorMessage = "Fehler beim Laden der Daten: \(error?.localizedDescription ?? "Unbekannter Fehler")"
                    self.isLoading = false
                    return
                }

                let group = DispatchGroup()
                var tempLessonAttendances: [(Lesson, String)] = []

                for lessonDoc in lessonDocs {
                    let lessonData = lessonDoc.data()
                    let lesson = Lesson(
                        id: lessonDoc.documentID,
                        topic: lessonData["topic"] as? String ?? "",
                        date: (lessonData["date"] as? Timestamp)?.dateValue() ?? Date(),
                        classId: classId,
                        schoolID: lessonData["schoolID"] as? String ?? ""
                    )

                    group.enter()
                    db.collection("classes")
                        .document(classId)
                        .collection("lessons")
                        .document(lesson.id)
                        .collection("attendance")
                        .whereField("studentId", isEqualTo: student.id)
                        .getDocuments { attendanceSnapshot, error in
                            if let attendanceDoc = attendanceSnapshot?.documents.first {
                                let status = attendanceDoc.data()["status"] as? String ?? "abwesend"
                                tempLessonAttendances.append((lesson, status))
                            } else {
                                tempLessonAttendances.append((lesson, "abwesend"))
                            }
                            group.leave()
                        }
                }

                group.notify(queue: .main) {
                    if tempLessonAttendances.isEmpty {
                        self.errorMessage = "Keine Unterrichtsdaten gefunden."
                    }
                    // Sortiere nach Datum (neueste zuerst)
                    self.lessonAttendances = tempLessonAttendances.sorted { $0.0.date > $1.0.date }
                    self.isLoading = false
                }
            }
    }
}
#endif
