#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore
import FirebaseAuth

// MARK: - Model
struct ClassNewsItem: Identifiable {
    var id: String
    var title: String
    var content: String
    var createdAt: Date
    var authorId: String
}

// MARK: - View
struct ClassNewsView: View {
    let classID: String
    @EnvironmentObject var userSession: UserSession

    @State private var news: [ClassNewsItem] = []
    @State private var newTitle = ""
    @State private var newContent = ""
    @State private var showAdd = false
    @State private var isLoading = true
    @State private var errorMessage: String? = nil

    private var canAdd: Bool { userSession.role == "teacher" || userSession.role == "admin" }
    private let primary = Color.brown

    var body: some View {
        ZStack {
            Color(UIColor.systemGroupedBackground).ignoresSafeArea()

            VStack(spacing: 0) {
                header

                if let error = errorMessage {
                    CNErrorBanner(message: error) { withAnimation { errorMessage = nil } }
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                content
            }

            if canAdd {
                CNFloatingButton(icon: "plus") { showAdd = true }
                    .padding(.trailing, 20)
                    .padding(.bottom, 22)
                    .accessibilityLabel("News hinzufügen")
            }
        }
        .navigationBarHidden(true)
        .sheet(isPresented: $showAdd) {
            CNAddNewsSheet(
                title: $newTitle,
                content: $newContent,
                onCancel: { resetForm() },
                onSave: { addNews() }
            )
        }
        .onAppear(perform: fetchNews)
    }

    // MARK: - Header (ohne Animationen)
    private var header: some View {
        ZStack {
            Rectangle()
                .fill(Color.white)
                .frame(height: 88)
                .shadow(color: Color.black.opacity(0.06), radius: 6, x: 0, y: 4)

            HStack(spacing: 14) {
                CNBackButton(color: primary)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Klassen-News")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    Text("Aktuelles & Ankündigungen")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Button {
                    fetchNews()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(primary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(primary.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .disabled(isLoading)
                .accessibilityLabel("Aktualisieren")
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Content (ohne Shimmer, ohne Badge-Tags)
    @ViewBuilder
    private var content: some View {
        if isLoading {
            VStack(spacing: 14) {
                ProgressView()
                Text("Lade News…")
                    .foregroundColor(.secondary)
                    .font(.subheadline)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if news.isEmpty {
            CNEmptyStateView(
                icon: "text.bubble",
                title: "Noch keine News",
                message: "Hier erscheinen Hinweise und Ankündigungen deiner Lehrkräfte."
            )
            .padding(.horizontal, 24)
            .padding(.top, 40)
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(news) { item in
                        CNNewsCard(item: item)
                    }
                    Color.clear.frame(height: 8)
                }
                .padding(16)
            }
            .refreshable { fetchNews() }
        }
    }

    // MARK: - Firestore
    private func fetchNews() {
        isLoading = true
        errorMessage = nil

        Firestore.firestore()
            .collection("classes")
            .document(classID)
            .collection("news")
            .order(by: "createdAt", descending: true)
            .getDocuments { snapshot, error in
                isLoading = false
                if let error = error {
                    errorMessage = error.localizedDescription
                    news = []
                    return
                }
                news = snapshot?.documents.compactMap { doc in
                    let data = doc.data()
                    return ClassNewsItem(
                        id: doc.documentID,
                        title: data["title"] as? String ?? "",
                        content: data["content"] as? String ?? "",
                        createdAt: (data["createdAt"] as? Timestamp)?.dateValue() ?? Date(),
                        authorId: data["authorId"] as? String ?? ""
                    )
                } ?? []
            }
    }

    private func addNews() {
        guard canAdd else { return }
        guard let uid = Auth.auth().currentUser?.uid else { return }

        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = newContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !content.isEmpty else { return }

        let data: [String: Any] = [
            "title": title,
            "content": content,
            "createdAt": Timestamp(),
            "authorId": uid
        ]
        Firestore.firestore()
            .collection("classes")
            .document(classID)
            .collection("news")
            .addDocument(data: data) { err in
                if let err = err {
                    errorMessage = err.localizedDescription
                } else {
                    resetForm()
                    fetchNews()
                }
            }
    }

    // MARK: - Helpers
    private func resetForm() {
        newTitle = ""
        newContent = ""
        showAdd = false
    }
}

// MARK: - News Card (ein Datum, clean)
private struct CNNewsCard: View {
    let item: ClassNewsItem
    @State private var authorName: String = ""
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(item.title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Color.brown) // Akzentfarbe für Titel
                .lineLimit(2)

            if !item.content.isEmpty {
                Text(item.content)
                    .font(.subheadline)
                    .foregroundColor(.primary)
                    .lineLimit(4)
            }

            HStack(spacing: 8) {
                Image(systemName: "calendar.badge.clock")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(item.createdAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                if !authorName.isEmpty {
                    Text("•").font(.caption).foregroundColor(.secondary)
                    Text(authorName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.top, 2)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white) // Weißer Hintergrund
                .shadow(color: Color.black.opacity(0.08), radius: 6, x: 0, y: 3)
        )
        .onAppear(perform: fetchAuthorName)
    }
    
    private func fetchAuthorName() {
        Firestore.firestore()
            .collection("users")
            .document(item.authorId)
            .getDocument { snapshot, _ in
                if let data = snapshot?.data(),
                   let name = data["name"] as? String {
                    self.authorName = name
                }
            }
    }
}



// MARK: - Empty State
private struct CNEmptyStateView: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().fill(Color.brown.opacity(0.13)).frame(width: 96, height: 96)
                Image(systemName: icon)
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundColor(.brown)
            }
            Text(title).font(.system(size: 20, weight: .bold))
            Text(message)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .padding(.vertical, 24)
    }
}

// MARK: - Error Banner
private struct CNErrorBanner: View {
    let message: String
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.white)
            Text(message).font(.subheadline).foregroundColor(.white)
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark").foregroundColor(.white)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.red)
                .shadow(color: Color.red.opacity(0.25), radius: 6, x: 0, y: 3)
        )
    }
}

// MARK: - Add Sheet
private struct CNAddNewsSheet: View {
    @Binding var title: String
    @Binding var content: String

    let onCancel: () -> Void
    let onSave: () -> Void

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Titel")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        TextField("Kurzer, prägnanter Titel…", text: $title)
                            .textInputAutocapitalization(.sentences)
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color(UIColor.secondarySystemBackground)))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Inhalt")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(content.count)/1000")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        ZStack(alignment: .topLeading) {
                            if content.isEmpty {
                                Text("Schreibe hier die Neuigkeit…")
                                    .foregroundColor(.secondary.opacity(0.6))
                                    .padding(.top, 14)
                                    .padding(.leading, 20)
                            }
                            TextEditor(text: $content)
                                .frame(minHeight: 160)
                                .padding(10)
                        }
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(UIColor.secondarySystemBackground)))
                    }
                }
                .padding(16)
            }
            .navigationTitle("News hinzufügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Abbrechen") { onCancel() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Speichern") { onSave() }
                        .disabled(!canSave)
                }
            }
        }
    }
}

// MARK: - Floating Action Button
private struct CNFloatingButton: View {
    let icon: String
    let action: () -> Void

    var body: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button(action: action) {
                    Image(systemName: icon)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 60, height: 60)
                        .background(
                            Circle()
                                .fill(LinearGradient(
                                    gradient: Gradient(colors: [Color.brown, Color.brown.opacity(0.85)]),
                                    startPoint: .topLeading, endPoint: .bottomTrailing
                                ))
                                .shadow(color: Color.brown.opacity(0.35), radius: 8, x: 0, y: 4)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Back Button (optional)
private struct CNBackButton: View {
    var color: Color = .accentColor
    @Environment(\.presentationMode) private var presentation: Binding<PresentationMode>

    var body: some View {
        Button {
            presentation.wrappedValue.dismiss()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(color)
                .frame(width: 36, height: 36)
                .background(Circle().fill(color.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Zurück")
    }
}
#endif
