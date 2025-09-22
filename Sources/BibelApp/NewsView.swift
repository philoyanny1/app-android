#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore
import FirebaseAuth

// MARK: - NewsItem Model
struct NewsItem: Identifiable {
    var id: String
    var title: String
    var content: String
    var createdAt: Date
    var authorId: String
    var schoolID: String
}

struct NewsView: View {
    @State private var news: [NewsItem] = []
    @State private var newTitle = ""
    @State private var newContent = ""
    @State private var errorMessage: String? = nil
    @State private var showAddNews = false
    @State private var isLoading = true
    @State private var selectedNewsItem: NewsItem? = nil
    @State private var isSchoolAdmin = false
    @EnvironmentObject var userSession: UserSession
    @Environment(\.colorScheme) private var colorScheme: ColorScheme   // << typisiert
    
    var userRole: String
    
    // Berechne, ob der Plus-Button angezeigt werden soll
    private var shouldShowPlusButton: Bool {
        if userSession.role == "superadmin" { return true }
        if userSession.role == "admin" && isSchoolAdmin { return true }
        return false
    }
    
    var body: some View {
        ZStack {
            // Hauptinhalt
            VStack(alignment: .leading, spacing: 0) {
                if isLoading {
                    Spacer()
                    HStack {
                        Spacer()
                        ProgressView()
                            .scaleEffect(1.2)
                        Spacer()
                    }
                    Spacer()
                } else if news.isEmpty {
                    Spacer()
                    VStack(spacing: 16) {
                        Image(systemName: "newspaper")
                            .font(.system(size: 50))
                            .foregroundColor(Color.brown.opacity(0.5))
                            .padding()
                            .background(
                                Circle()
                                    .fill(Color.brown.opacity(0.1))
                                    .frame(width: 100, height: 100)
                            )
                        
                        Text("Keine Neuigkeiten")
                            .font(.headline)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    // News-Liste
                    ScrollView {
                        LazyVStack(spacing: 16) {
                            if let errorMessage = errorMessage {
                                Text(errorMessage)
                                    .foregroundColor(.white)
                                    .padding()
                                    .frame(maxWidth: .infinity)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(Color.red.opacity(0.9))
                                    )
                                    .padding(.horizontal)
                            }
                            
                            ForEach(news) { item in
                                Button(action: {
                                    selectedNewsItem = item
                                }) {
                                    NewsCardView(item: item)
                                        .padding(.horizontal)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            
                            // Mehr Platz am Ende der Liste für den Floating-Button
                            Color.clear
                                .frame(height: 80)
                        }
                        .padding(.top, 8)
                    }
                    .refreshable {
                        await refreshNews()
                    }
                }
            }
            
            // Floating Action Button - nur für berechtigte Nutzer
            if shouldShowPlusButton {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: { showAddNews = true }) {
                            Image(systemName: "plus")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 60, height: 60)
                                .background(
                                    Circle()
                                        .fill(Color.brown)
                                        .shadow(color: Color.black.opacity(0.3), radius: 3, x: 0, y: 2)
                                )
                        }
                        .padding(.trailing, 20)
                        .padding(.bottom, 40)
                    }
                }
            }
        }
        .onAppear {
            fetchNews()
            if userSession.role == "admin" {
                checkSchoolAdminAccess()
            } else if userSession.role == "superadmin" {
                isSchoolAdmin = true
            }
        }
        .onChange(of: userSession.schoolID) { _ in
            fetchNews()
            if userSession.role == "admin" { checkSchoolAdminAccess() }
        }
        .sheet(isPresented: $showAddNews) {
            AddNewsView(
                showAddNews: $showAddNews,
                newTitle: $newTitle,
                newContent: $newContent,
                addNews: addNews
            )
        }
        .sheet(item: $selectedNewsItem) { newsItem in
            NewsDetailView(item: newsItem)
        }
    }
    
    // MARK: - Datenoperationen
    
    private func checkSchoolAdminAccess() {
        guard let userId = Auth.auth().currentUser?.uid,
              let schoolID = userSession.schoolID else {
            isSchoolAdmin = false
            return
        }
        
        Firestore.firestore().collection("adminSchoolAccess")
            .whereField("adminUserId", isEqualTo: userId)
            .getDocuments { snapshot, error in
                if let error = error {
                    print("❌ Fehler beim Prüfen der Admin-Schulberechtigungen:", error.localizedDescription)
                    isSchoolAdmin = false
                    return
                }
                
                guard let documents = snapshot?.documents, !documents.isEmpty else {
                    isSchoolAdmin = false
                    return
                }
                
                var foundAccess = false
                for document in documents {
                    if let allowedSchoolIds = document.data()["allowedSchoolIds"] as? [String],
                       allowedSchoolIds.contains(schoolID) {
                        foundAccess = true
                        break
                    }
                }
                
                DispatchQueue.main.async {
                    self.isSchoolAdmin = foundAccess
                }
            }
    }
    
    private func addNews() {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Fehler: Keine Schul-ID gefunden."
            return
        }
        
        let timestamp = Timestamp()
        
        Firestore.firestore().collection("news").addDocument(data: [
            "title": newTitle,
            "content": newContent,
            "createdAt": timestamp,
            "authorId": Auth.auth().currentUser?.uid ?? "",
            "schoolID": schoolID
        ]) { error in
            if let error = error {
                errorMessage = "Fehler: \(error.localizedDescription)"
            } else {
                newTitle = ""
                newContent = ""
                fetchNews()
            }
        }
    }
    
    private func fetchNews() {
        isLoading = true
        errorMessage = nil
        
        guard let schoolID = userSession.schoolID else {
            isLoading = false
            errorMessage = "Fehler: Keine Schul-ID gefunden."
            return
        }
        
        Firestore.firestore().collection("news")
            .whereField("schoolID", isEqualTo: schoolID)
            .getDocuments { snapshot, error in
                isLoading = false
                if let error = error {
                    errorMessage = "Fehler: \(error.localizedDescription)"
                    return
                }
                
                if let documents = snapshot?.documents {
                    self.news = documents.compactMap { doc -> NewsItem? in
                        let data = doc.data()
                        return NewsItem(
                            id: doc.documentID,
                            title: data["title"] as? String ?? "",
                            content: data["content"] as? String ?? "",
                            createdAt: (data["createdAt"] as? Timestamp)?.dateValue() ?? Date(),
                            authorId: data["authorId"] as? String ?? "",
                            schoolID: data["schoolID"] as? String ?? ""
                        )
                    }.sorted(by: { $0.createdAt > $1.createdAt })
                } else {
                    self.news = []
                }
            }
    }
    
    private func refreshNews() async {
        return await withCheckedContinuation { continuation in
            fetchNews()
            if userSession.role == "admin" { checkSchoolAdminAccess() }
            continuation.resume()
        }
    }
}

// MARK: - News-Karten-Komponente
struct NewsCardView: View {
    let item: NewsItem
    
    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy"
        return formatter.string(from: item.createdAt)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header mit Icon und Titel
            HStack(spacing: 12) {
                Circle()
                    .fill(Color.brown.opacity(0.15))
                    .frame(width: 44, height: 44)
                    .overlay(
                        Image(systemName: "newspaper.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.brown)
                    )
                
                Text(item.title)
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(.black)
                    .lineLimit(1)
                
                Spacer()
            }
            
            if !item.content.isEmpty {
                Text(item.content)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .padding(.leading, 4)
            }
            
            HStack {
                Text(formattedDate)
                    .font(.footnote)
                    .fontWeight(.medium)
                    .foregroundColor(.brown)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(Color.brown.opacity(0.15))
                    )
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.gray)
                    .font(.caption)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.secondarySystemBackground))
        )
        #if !SKIP
        .contentShape(Rectangle())   // << iOS-only; Skip hat das API noch nicht
        #endif
    }
}

// MARK: - News Detail-Ansicht
struct NewsDetailView: View {
    let item: NewsItem
    @Environment(\.presentationMode) private var presentationMode: Binding<PresentationMode>  // << typisiert
    @Environment(\.colorScheme) private var colorScheme: ColorScheme                           // << typisiert
    
    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        return formatter.string(from: item.createdAt)
    }
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 16) {
                        Circle()
                            .fill(Color.brown.opacity(0.15))
                            .frame(width: 60, height: 60)
                            .overlay(
                                Image(systemName: "newspaper.fill")
                                    .font(.system(size: 30))
                                    .foregroundColor(.brown)
                            )
                        VStack(alignment: .leading, spacing: 4) {
                            Text(formattedDate)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    Text(item.title)
                        .font(.title)
                        .fontWeight(.bold)
                    
                    Divider().padding(.vertical, 4)
                    
                    Text(item.content.isEmpty ? "Keine weiteren Details verfügbar." : item.content)
                        .font(.body)
                        .foregroundColor(item.content.isEmpty ? .secondary : .primary)
                }
                .padding()
            }
            // alte API entfernt, neue API mit explizitem Typ:
            .navigationBarTitleDisplayMode(NavigationBarItem.TitleDisplayMode.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { presentationMode.wrappedValue.dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                            .font(.system(size: 18))
                    }
                }
            }
        }
    }
}

// MARK: - News-Hinzufügen-Ansicht
struct AddNewsView: View {
    @Binding var showAddNews: Bool
    @Binding var newTitle: String
    @Binding var newContent: String
    let addNews: () -> Void
    @FocusState private var focusedField: Field?
    
    enum Field { case title, content }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Form {
                    Section {
                        TextField("Titel", text: $newTitle)
                            .font(.headline)
                            .focused($focusedField, equals: .title)
                        
                        VStack(alignment: .leading) {
                            Text("Inhalt (optional)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .opacity(newContent.isEmpty ? 1 : 0)
                                .padding(.bottom, 4)
                            
                            TextEditor(text: $newContent)
                                .frame(minHeight: 120)
                                .focused($focusedField, equals: .content)
                        }
                    } header: {
                        Text("Neue Nachricht")
                    }
                }
                
                VStack {
                    Button(action: {
                        addNews()
                        showAddNews = false
                    }) {
                        Text("Veröffentlichen")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(height: 50)
                            .frame(maxWidth: .infinity)
                            .background(newTitle.isEmpty ? Color.gray : Color.brown)
                            .cornerRadius(12)
                    }
                    .disabled(newTitle.isEmpty)
                    .padding()
                }
                .background(Color(UIColor.systemGroupedBackground))
            }
            .navigationTitle("News erstellen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Abbrechen") { showAddNews = false }
                }
                
                ToolbarItem(placement: .keyboard) {
                    Button("Fertig") { focusedField = nil }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }
}
#endif
