#if canImport(SwiftUI)
//
//  FirebaseCollections.swift
//  BibelApp
//
//  Created by Philobatir Yanny on 29.01.25.
//


import SwiftUI
import FirebaseFirestore
import FirebaseStorage
import AVFoundation
import FirebaseMessaging // Neuer Import für QR-Code-Scanner

// MARK: - Constants
struct FirebaseCollections {
    static let tasks = "tasks"
    static let news = "news"
    static let puzzles = "puzzles"
    static let eventImages = "event_images"
    static let puzzleAnswers = "puzzle_answers"
    static let berealEvents = "bereal_events"
    static let eventNews = "event_news"
    static let eventPuzzles = "event_puzzles"
    static let eventPuzzleAnswers = "event_puzzle_answers"
    static let groups = "groups" // Add this line
    static let eventUsers = "event_users"
    static let attendance = "attendance"
}

// Keep Group and GroupMember declarations here and remove from AdminDashboardView
struct TeamGroup: Identifiable {
    let id: String
    var name: String
    var members: [GroupMember]
}

struct GroupMember: Identifiable {
    let id: String
    var name: String
    var points: Int
}

// Add near the top where other models are defined
struct DualEventImage: Identifiable {
    let id: String
    let frontUrl: String
    let backUrl: String
    let userName: String
    let timestamp: Date?
}

// MARK: - View
struct EventDashboardView: View {
    @EnvironmentObject var userSession: UserSession
    @StateObject private var viewModel = EventDashboardViewModel()
    @State private var showImagePicker = false
    @AppStorage("eventParticipantName") private var savedName: String = ""
    @State private var showNamePrompt = true
    
    var body: some View {
        NavigationView {
            TabView {
                NewsTab(viewModel: viewModel)
                    .tabItem {
                        Image(systemName: "newspaper.fill")
                        Text("News")
                    }
                TasksTab(viewModel: viewModel)
                    .tabItem {
                        Image(systemName: "calendar")
                        Text("Programm")
                    }
                
                PuzzlesTab(viewModel: viewModel)
                    .tabItem {
                        Image(systemName: "questionmark.circle.fill")
                        Text("Rätsel")
                    }
                
                BeRealTab(viewModel: viewModel, showImagePicker: $showImagePicker)
                    .tabItem {
                        Image(systemName: "camera.fill")
                        Text("BeReal")
                    }
                
                PointsTab(viewModel: viewModel)
                    .tabItem {
                        Image(systemName: "star.fill")
                        Text("Punkte")
                    }
                
            }
            .navigationBarTitleDisplayMode(.inline) // Macht den Titel kleiner
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Ϯⲥ̀ⲙⲏⲓ - Die Stimme")
                        .font(.title3) // Optional: Anpassen der Schriftgröße
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                
                // Hier fügen wir den Logout-Button hinzu
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        userSession.logout()
                    }) {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .foregroundColor(.red)
                    }
                }
            }
            .sheet(isPresented: $showImagePicker) {
                DualImagePicker { dualImage in
                    if let dualImage = dualImage {
                        viewModel.selectedDualImage = dualImage
                    }
                }
            }
            .task {
                await viewModel.loadEventContent()
            }
            .handleLoadingAndErrors(viewModel: viewModel)
        }
        .alert("Willkommen!", isPresented: $showNamePrompt) {
            TextField("Dein Name", text: $savedName)
            Button("OK") {
                if (!savedName.isEmpty) {
                    viewModel.saveUserName(savedName)
                    showNamePrompt = false
                }
            }
            .disabled(savedName.isEmpty)
        } message: {
            Text("Bitte gib deinen Namen ein, um fortzufahren.")
        }
        .onAppear {
            showNamePrompt = savedName.isEmpty
        }
    }
}

// MARK: - Subviews
private struct NewsTab: View {
    @ObservedObject var viewModel: EventDashboardViewModel
    
    var body: some View {
        Group {
            if viewModel.isLoading {
                ProgressView("Lade Inhalte...")
            } else {
                ScrollView {
                    LazyVStack(spacing: 20) {
                        Section(header: SectionHeader(title: "Neuigkeiten")) {
                            if viewModel.news.isEmpty {
                                EmptyNewsView()
                            } else {
                                ForEach(viewModel.news) { item in // Vereinfachte ForEach ohne enumerated
                                    NewsCard(item: item)
                                        .transition(.scale.combined(with: .opacity))
                                }
                            }
                        }
                    }
                    .padding()
                }
                .refreshable { await viewModel.loadEventContent() }
            }
        }
    }
}

private struct PuzzlesTab: View {
    @ObservedObject var viewModel: EventDashboardViewModel
    @AppStorage("eventParticipantName") private var savedName: String = ""
    @FocusState private var focusedField: String?
    
    var body: some View {
        Group {
            if viewModel.isLoading {
                ProgressView("Lade Rätsel...")
            } else {
                ScrollView {
                    VStack(spacing: 24) {
                        // Name section entfernen, da wir den savedName verwenden
                        
                        // Questions Section
                        if viewModel.puzzles.isEmpty {
                            EmptyPuzzlesView()
                        } else {
                            // Nur nicht beantwortete Fragen für diesen Namen anzeigen
                            let unansweredPuzzles = viewModel.puzzles.filter { !viewModel.isPuzzleSubmitted($0.id, for: savedName) }
                            
                            if unansweredPuzzles.isEmpty {
                                AllPuzzlesCompletedView()
                            } else {
                                ForEach(unansweredPuzzles) { item in
                                    let answer = Binding<String>(
                                        get: { viewModel.puzzleAnswers[item.id] ?? "" },
                                        set: { viewModel.puzzleAnswers[item.id] = $0 }
                                    )
                                    
                                    PuzzleQuestionView(item: item, answer: answer)
                                        .focused($focusedField, equals: item.id)
                                }
                            }
                        }
                        
                        // Submit Button
                        if !viewModel.puzzles.filter({ !viewModel.isPuzzleSubmitted($0.id, for: savedName) }).isEmpty {
                            SubmitButton(
                                action: { viewModel.submitPuzzleAnswers(studentName: savedName) },
                                isValid: true
                            )
                        }
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.immediately)
                .refreshable { await viewModel.loadEventContent() }
            }
        }
        .navigationTitle("Rätsel")
    }
}

private struct BeRealTab: View {
    @ObservedObject var viewModel: EventDashboardViewModel
    @Binding var showImagePicker: Bool
    @AppStorage("eventParticipantName") private var userName: String = ""
    @State private var uploadProgress: Double = 0
    
    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Zeige den Aufnahme-Button nur wenn noch kein Bild gemacht wurde
                    if !viewModel.hasPostedBeReal && viewModel.selectedDualImage == nil {
                        Button(action: {
                            if !showImagePicker {
                                showImagePicker = true
                            }
                        }) {
                            Label("BeReal aufnehmen", systemImage: "camera.fill")
                                .frame(maxWidth: .infinity)
                                .padding()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!viewModel.isBeRealSessionActive)
                        
                        Text("Erst Frontkamera, dann Rückkamera")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    // Vorschau und Upload-Button
                    if let dualImage = viewModel.selectedDualImage {
                        VStack(spacing: 20) {
                            DualCameraPreview(frontImage: dualImage.frontImage, backImage: dualImage.backImage)
                            
                            Button(action: {
                                viewModel.uploadDualImage()
                            }) {
                                Label("BeReal hochladen", systemImage: "arrow.up.circle.fill")
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color.blue)
                                    .foregroundColor(.white)
                                    .cornerRadius(10)
                            }
                        }
                        .padding(.horizontal)
                    }
                    
                    // Bilder-Gallerie oder Platzhalter
                    if viewModel.hasPostedBeReal {
                        if viewModel.isProcessingImages {
                            ProgressView("Bilder werden geladen...")
                        } else if viewModel.dualImages.isEmpty {
                            Text("Noch keine Bilder vorhanden")
                                .foregroundColor(.secondary)
                                .padding()
                        } else {
                            ForEach(viewModel.dualImages) { image in
                                DualCameraPostDisplay(image: image)
                            }
                        }
                    }
                }
                .padding()
            }
            
            // Upload-Overlay
            if viewModel.isUploadingImage {
                UploadOverlay(
                    progress: uploadProgress,
                    onCancel: viewModel.cancelUpload
                )
            }
        }
        .animation(.easeInOut, value: viewModel.isUploadingImage)
        .onAppear {
            viewModel.setupBeRealListener()
        }
        .onChange(of: viewModel.hasPostedBeReal) { hasPosted in
            if hasPosted {
                Task {
                    await viewModel.loadCurrentEventImages()
                }
            }
        }
        .sheet(isPresented: $showImagePicker, onDismiss: {
            // Beim Schließen den dualen Image-Zustand zurücksetzen
            viewModel.selectedDualImage = nil
        }) {
            DualImagePicker { dualImage in
                if let dualImage = dualImage {
                    DispatchQueue.main.async {
                        viewModel.selectedDualImage = dualImage
                    }
                }
            }
        }
    }
}


private struct PointsTab: View {
    @ObservedObject var viewModel: EventDashboardViewModel
    
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 20) {
                if viewModel.groups.isEmpty {
                    // Replace ContentUnavailableView with custom empty state
                    VStack(spacing: 16) {
                        Image(systemName: "star.slash")
                            .font(.system(size: 40))
                            .foregroundColor(.gray)
                        Text("Keine Gruppen vorhanden")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                } else {
                    ForEach(viewModel.groups) { group in
                        GroupPointsCard(group: group)
                    }
                }
            }
            .padding()
        }
        .refreshable {
            await viewModel.loadGroups()
        }
        .onAppear {
            // Lade Gruppen automatisch beim Erscheinen
            Task {
                await viewModel.loadGroups()
            }
        }
    }
}

private struct GroupPointsCard: View {
    let group: TeamGroup
    
    var totalPoints: Int {
        group.members.reduce(0) { $0 + $1.points }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(group.name)
                    .font(.headline)
                Spacer()
                Text("\(totalPoints) Punkte")
                    .font(.headline)
                    .foregroundColor(.blue)
            }
            .padding(.bottom, 4)
            
            ForEach(group.members.sorted(by: { $0.points > $1.points })) { member in
                HStack {
                    Text(member.name)
                    Spacer()
                    Text("\(member.points) Punkte")
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(radius: 2)
        )
    }
}

// MARK: - View Components
private struct SectionHeader: View {
    let title: String
    
    var body: some View {
        Text(title)
            .font(.headline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 8)
    }
}

private struct NewsCard: View {
    let item: EventNewsPost
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                Circle()
                    .fill(Color.blue)
                    .frame(width: 8, height: 8)
                Text(item.timestamp, style: .date)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(item.timestamp, style: .time)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
            }
            
            // Content
            VStack(alignment: .leading, spacing: 8) {
                Text(item.title)
                    .font(.system(.headline, design: .rounded))
                    .foregroundColor(.primary)
                    .fixedSize(horizontal: false, vertical: true) // Verhindert Textabschneidung
                
                Text(item.content)
                    .font(.system(.body))
                    .foregroundColor(.secondary)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true) // Verhindert Textabschneidung
            }
        }
        .frame(maxWidth: .infinity) // Volle Breite
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.blue.opacity(0.1), lineWidth: 1)
        )
    }
}

private struct EmptyNewsView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "newspaper")
                .font(.system(size: 40))
                .foregroundColor(.gray)
            Text("Keine Neuigkeiten")
                .font(.headline)
                .foregroundColor(.secondary)
            Text("Schau später wieder vorbei")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

private struct NameTextField: View {
    @Binding var name: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Dein Name")
                .font(.system(.subheadline, design: .rounded))
                .foregroundColor(.secondary)
            
            TextField("Name eingeben...", text: $name)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .font(.system(.body, design: .rounded))
        }
        .padding(.vertical, 10)
    }
}

private struct PuzzleQuestionView: View {
    let item: PuzzleItem
    @Binding var answer: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "questionmark.circle.fill")
                    .foregroundColor(.blue)
                    .font(.title3)
                Text(item.question)
                    .font(.system(.headline, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            TextField("Deine Antwort...", text: $answer)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .font(.system(.body, design: .rounded))
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.blue.opacity(0.1), lineWidth: 1)
        )
    }
}

private struct SubmitButton: View {
    let action: () -> Void
    let isValid: Bool
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "paperplane.fill")
                Text("Antworten einreichen")
                    .font(.system(.headline, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(isValid ? Color.blue : Color.gray.opacity(0.3))
            )
            .foregroundColor(isValid ? .white : .gray)
            .animation(.easeInOut, value: isValid)
        }
        .disabled(!isValid)
        .padding(.top, 20)
    }
}

private struct EmptyPuzzlesView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 40))
                .foregroundColor(.gray)
            Text("Keine Rätsel verfügbar")
                .font(.headline)
                .foregroundColor(.secondary)
            Text("Schau später wieder vorbei")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

private struct CameraSection: View {
    @Binding var showImagePicker: Bool
    let selectedImage: UIImage?
    let uploadAction: () -> Void
    let isUploading: Bool
    
    var body: some View {
        Section(header: SectionHeader(title: "Bild posten")) {
            Button(action: { showImagePicker = true }) {
                Label("Bild aufnehmen", systemImage: "camera.fill")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(10)
            }
            
            if let selectedImage = selectedImage {
                VStack {
                    Image(uiImage: selectedImage)
                        .resizable()
                        .scaledToFit()
                        .cornerRadius(12)
                        .shadow(radius: 5)
                    
                    if isUploading {
                        ProgressView("Hochladen...")
                    } else {
                        Button(action: uploadAction) {
                            Label("Bild hochladen", systemImage: "arrow.up.circle.fill")
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.green)
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }
                    }
                }
                .padding()
            }
        }
    }
}

private struct GallerySection: View {
    let images: [EventImage]
    let deleteAction: (EventImage) -> Void
    
    var body: some View {
        Section(header: SectionHeader(title: "Gepostete Bilder")) {
            ForEach(images) { image in
                AsyncImage(url: URL(string: image.url)) { phase in
                    Group {
                        switch phase {
                        case .empty:
                            ProgressView()
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFit()
                        case .failure:
                            Image(systemName: "xmark.circle")
                                .resizable()
                                .scaledToFit()
                                .foregroundColor(.red)
                        @unknown default:
                            EmptyView()
                        }
                    }
                    .cornerRadius(12)
                    .shadow(radius: 5)
                    .contextMenu {
                        Button(role: .destructive) {
                            deleteAction(image)
                        } label: {
                            Label("Löschen", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }
}

// MARK: - ViewModel
@MainActor
final class EventDashboardViewModel: ObservableObject {
    @Published var news: [EventNewsPost] = []
    @Published var puzzles: [PuzzleItem] = []
    @Published var images: [EventImage] = []
    @Published var selectedImage: UIImage?
    @Published var isLoading = false
    @Published var isUploadingImage = false
    @Published var errorMessage: String?
    @Published var puzzleAnswers: [String: String] = [:]
    @Published var currentBeRealEventId: String?
    @Published var agendaItems: [EventAgendaItem] = []
    @Published var submittedAnswers: [String: Set<String>] = [:] // [studentName: Set<puzzleIds>]
    @Published var groups: [TeamGroup] = []
    @Published var attendanceFeedback: (message: String, isSuccess: Bool)?
    @Published var showAttendanceAlert = false
    @Published var isBeRealSessionActive = false
    @Published var hasPostedBeReal = false
    @Published var isProcessingImages = false
    @Published var selectedDualImage: DualCameraImage? // Add new property for dual images
    @Published var dualImages: [DualEventImage] = []
    @Published private(set) var uploadProgress: Double = 0
    private var uploadTask: Task<Void, Error>?

    private var listener: ListenerRegistration?
    private var activeEventListener: ListenerRegistration? // Füge diese Zeile hinzu
    
    deinit {
        listener?.remove()
        agendaListener?.remove()
        activeEventListener?.remove() // Entferne den Listener beim Aufräumen
    }
    func deleteTask(id: String) {
        agendaItems.removeAll(where: { $0.id == id })
    }

    
    func loadEventContent() async {
        isLoading = true
        defer { isLoading = false }
        setupAgendaListener()
        
        do {
            await loadGroups()
            
            async let newsTask = fetchNews()
            async let puzzlesTask = fetchPuzzles()
            
            self.news = try await newsTask
            self.puzzles = try await puzzlesTask
            
            if let activeEvent = try await fetchActiveBeRealEvent() {
                self.currentBeRealEventId = activeEvent.id
                self.dualImages = try await fetchImages(forEventId: activeEvent.id)
            }
        } catch {
            errorMessage = "Fehler beim Laden: \(error.localizedDescription)"
        }
    }
    
    func submitPuzzleAnswers(studentName: String) {
        guard !studentName.isEmpty else {
            errorMessage = "Bitte Namen eingeben"
            return
        }
        
        isLoading = true
        defer { isLoading = false }
        
        let db = Firestore.firestore()
        let batch = db.batch()
        
        for (puzzleId, answer) in puzzleAnswers {
            let docRef = db.collection(FirebaseCollections.eventPuzzleAnswers).document()
            batch.setData([
                "studentName": studentName,
                "puzzleId": puzzleId,
                "answer": answer,
                "timestamp": FieldValue.serverTimestamp()
            ], forDocument: docRef)
            
            // Speichere beantwortete Frage-IDs pro Name
            if submittedAnswers[studentName] == nil {
                submittedAnswers[studentName] = []
            }
            submittedAnswers[studentName]?.insert(puzzleId)
        }
        
        batch.commit { [weak self] error in
            if let error = error {
                self?.errorMessage = "Einreichungsfehler: \(error.localizedDescription)"
            } else {
                // Nach erfolgreicher Einreichung neue Antworten laden
                Task {
                    try await self?.loadSubmittedAnswers(for: studentName)
                }
            }
        }
    }
    
    func uploadImage() {
        guard let image = selectedImage else { return }
        guard let userName = UserDefaults.standard.string(forKey: "eventParticipantName") else { return }
        
        isUploadingImage = true
        
        uploadTask = Task {
            do {
                // Hole aktive Session
                let eventSnapshot = try await Firestore.firestore()
                    .collection(FirebaseCollections.berealEvents)
                    .whereField("isActive", isEqualTo: true)
                    .limit(to: 1)
                    .getDocuments()
                
                guard let eventDoc = eventSnapshot.documents.first else {
                    throw NSError(domain: "", code: -1, userInfo: [NSLocalizedDescriptionKey: "Keine aktive Session"])
                }
                
                // Prüfe ob User bereits gepostet hat
                let participants = eventDoc.data()["participants"] as? [String] ?? []
                guard !participants.contains(userName) else {
                    throw NSError(domain: "", code: -1, userInfo: [NSLocalizedDescriptionKey: "Bereits gepostet"])
                }
                
                // Lade Bild hoch
                let imageUrl = try await StorageService.uploadImage(image, to: "bereal_images/\(eventDoc.documentID)")
                
                // Speichere Bild-Referenz und aktualisiere Teilnehmerliste
                let batch = Firestore.firestore().batch()
                
                let imageRef = Firestore.firestore()
                    .collection(FirebaseCollections.eventImages)
                    .document()
                
                batch.setData([
                    "url": imageUrl,
                    "userName": userName,
                    "eventId": eventDoc.documentID,
                    "timestamp": FieldValue.serverTimestamp()
                ], forDocument: imageRef)
                
                batch.updateData([
                    "participants": FieldValue.arrayUnion([userName])
                ], forDocument: eventDoc.reference)
                
                try await batch.commit()
                
                // Nach erfolgreichem Upload UI aktualisieren
                await MainActor.run {
                    self.selectedImage = nil
                    self.hasPostedBeReal = true
                    self.isProcessingImages = true // Zeige Lade-Animation für Bilder
                }
                
                // Lade die aktualisierten Bilder
                await self.loadCurrentEventImages()
                
                await MainActor.run {
                    self.isProcessingImages = false
                }
                
            } catch {
                await MainActor.run {
                    self.errorMessage = "Upload-Fehler: \(error.localizedDescription)"
                }
            }
            
            await MainActor.run {
                self.isUploadingImage = false
            }
        }
    }
    
    func cancelUpload() {
        uploadTask?.cancel()
        selectedImage = nil
        isUploadingImage = false
        uploadProgress = 0
    }
    
    func deleteImage(_ image: EventImage) {
        Task {
            do {
                try await Firestore.firestore()
                    .collection(FirebaseCollections.eventImages)
                    .document(image.id)
                    .delete()
                
                if let index = images.firstIndex(where: { $0.id == image.id }) {
                    images.remove(at: index)
                }
            } catch {
                errorMessage = "Löschfehler: \(error.localizedDescription)"
            }
        }
    }
    
    private func fetchNews() async throws -> [EventNewsPost] {
        let snapshot = try await Firestore.firestore()
            .collection(FirebaseCollections.eventNews)
            .getDocuments()  // Entferne .order(by: "timestamp", descending: true)
        
        let news = snapshot.documents.map { doc in
            EventNewsPost(
                id: doc.documentID,
                title: doc["title"] as? String ?? "",
                content: doc["content"] as? String ?? "",
                timestamp: (doc["timestamp"] as? Timestamp)?.dateValue() ?? Date()
            )
        }
        
        // Sortiere News im Code nach Timestamp
        return news.sorted { $0.timestamp > $1.timestamp }
    }
    
    private func fetchPuzzles() async throws -> [PuzzleItem] {
        let snapshot = try await Firestore.firestore()
            .collection(FirebaseCollections.eventPuzzles)
            .order(by: "timestamp", descending: true)
            .getDocuments()
        
        return snapshot.documents.map { doc in
            PuzzleItem(
                id: doc.documentID,
                question: doc["question"] as? String ?? "",
                answer: doc["answer"] as? String ?? ""
            )
        }
    }
    
    private func fetchImages() async throws -> [EventImage] {
        let snapshot = try await Firestore.firestore()
            .collection(FirebaseCollections.eventImages)
            // Entferne .order(by: "timestamp", descending: true)
            .getDocuments()
        
        let images = snapshot.documents.map { doc in
            EventImage(
                id: doc.documentID,
                url: doc["url"] as? String ?? "",
                timestamp: (doc["timestamp"] as? Timestamp)?.dateValue()
            )
        }
        
        // Sortiere die Bilder im Code nach timestamp
        return images.sorted {
            ($0.timestamp ?? Date()) > ($1.timestamp ?? Date())
        }
    }
    
    private func fetchActiveBeRealEvent() async throws -> BeRealEvent? {
        let snapshot = try await Firestore.firestore()
            .collection(FirebaseCollections.berealEvents)
            .whereField("active", isEqualTo: true)
            .limit(to: 1)
            .getDocuments()
        
        guard let doc = snapshot.documents.first else { return nil }
        return BeRealEvent(
            id: doc.documentID,
            timestamp: (doc["timestamp"] as? Timestamp)?.dateValue() ?? Date()
        )
    }
    
    private func fetchImages(forEventId eventId: String) async throws -> [DualEventImage] {
        let snapshot = try await Firestore.firestore()
            .collection(FirebaseCollections.eventImages)
            .whereField("eventId", isEqualTo: eventId)
            .getDocuments()
        
        return snapshot.documents.compactMap { doc in
            guard let frontUrl = doc["frontUrl"] as? String,
                  let backUrl = doc["backUrl"] as? String,
                  let userName = doc["userName"] as? String else { return nil }
            
            return DualEventImage(
                id: doc.documentID,
                frontUrl: frontUrl,
                backUrl: backUrl,
                userName: userName,
                timestamp: (doc["timestamp"] as? Timestamp)?.dateValue()
            )
        }
        .sorted { ($0.timestamp ?? Date()) > ($1.timestamp ?? Date()) }
    }
    private var agendaListener: ListenerRegistration?


    func setupAgendaListener() {
        agendaListener?.remove()
        agendaListener = Firestore.firestore()
            .collection(FirebaseCollections.tasks)
            .order(by: "dueDate") // Nur nach Datum sortieren
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self, let documents = snapshot?.documents else {
                    self?.errorMessage = error?.localizedDescription
                    return
                }
                
                self.agendaItems = documents.compactMap { doc -> EventAgendaItem? in
                    EventAgendaItem(
                        id: doc.documentID,
                        title: doc["title"] as? String ?? "",
                        scheduledTime: (doc["dueDate"] as? Timestamp)?.dateValue() ?? Date(),
                        description: doc["description"] as? String ?? "",
                        location: doc["location"] as? String ?? "",
                        isCompleted: doc["isCompleted"] as? Bool ?? false,
                        type: EventType(rawValue: doc["type"] as? String ?? "") ?? .teaching,
                        isVisible: doc["isVisible"] as? Bool ?? true
                    )
                }.filter { $0.isVisible } // Filtere unsichtbare Items im Code
            }
    }

    func addTask(title: String, dueDate: Date) async throws {
        try await Firestore.firestore()
            .collection(FirebaseCollections.tasks)
            .addDocument(data: [
                "title": title,
                "dueDate": Timestamp(date: dueDate),
                "isCompleted": false,
                "createdAt": FieldValue.serverTimestamp()
            ])
    }

    func updateTask(id: String, progress: Double? = nil, isCompleted: Bool? = nil) async throws {
        var data: [String: Any] = [:]
        if let isCompleted = isCompleted { data["isCompleted"] = isCompleted }
        
        try await Firestore.firestore()
            .collection(FirebaseCollections.tasks)
            .document(id)
            .updateData(data)
    }

    // Methode zum Prüfen ob eine Frage bereits beantwortet wurde
    func isPuzzleSubmitted(_ puzzleId: String, for studentName: String) -> Bool {
        Task {
            do {
                let submittedPuzzles = try await loadSubmittedAnswers(for: studentName)
                await MainActor.run {
                    submittedAnswers[studentName] = submittedPuzzles
                }
            } catch {
                errorMessage = "Fehler beim Laden der Antworten: \(error.localizedDescription)"
            }
        }
        return submittedAnswers[studentName]?.contains(puzzleId) ?? false
    }

    // Neue Funktion zum Laden der beantworteten Fragen für einen Benutzer
    private func loadSubmittedAnswers(for studentName: String) async throws -> Set<String> {
        let snapshot = try await Firestore.firestore()
            .collection(FirebaseCollections.eventPuzzleAnswers)
            .whereField("studentName", isEqualTo: studentName)
            .getDocuments()
        
        return Set(snapshot.documents.compactMap { doc in
            doc["puzzleId"] as? String
        })
    }
    
    func loadGroups() async {
        do {
            let snapshot = try await Firestore.firestore()
                .collection(FirebaseCollections.groups)
                .getDocuments()
            
            self.groups = try await withThrowingTaskGroup(of: TeamGroup.self) { group in
                for doc in snapshot.documents {
                    group.addTask {
                        let membersSnapshot = try await Firestore.firestore()
                            .collection(FirebaseCollections.groups)
                            .document(doc.documentID)
                            .collection("members")
                            .getDocuments()
                        
                        let members = membersSnapshot.documents.map { memberDoc in
                            GroupMember(
                                id: memberDoc.documentID,
                                name: memberDoc["name"] as? String ?? "",
                                points: memberDoc["points"] as? Int ?? 0
                            )
                        }
                        
                        return TeamGroup(
                            id: doc.documentID,
                            name: doc["name"] as? String ?? "",
                            members: members
                        )
                    }
                }
                
                var groups: [TeamGroup] = []
                for try await group in group {
                    groups.append(group)
                }
                return groups
            }
        } catch {
            errorMessage = "Fehler beim Laden der Gruppen: \(error.localizedDescription)"
        }
    }
    
    func registerAttendance(taskId: String) {
        guard let userName = UserDefaults.standard.string(forKey: "eventParticipantName") else { return }
        
        Task {
            do {
                let existing = try await Firestore.firestore()
                    .collection("attendance")
                    .whereField("taskId", isEqualTo: taskId)
                    .whereField("userName", isEqualTo: userName)
                    .getDocuments()
                
                if !existing.documents.isEmpty {
                    // Bereits eingecheckt
                    self.attendanceFeedback = ("Du hast dich bereits für diesen Programmpunkt eingetragen.", false)
                    self.showAttendanceAlert = true
                    return
                }
                
                try await Firestore.firestore()
                    .collection("attendance")
                    .addDocument(data: [
                        "taskId": taskId,
                        "userName": userName,
                        "timestamp": FieldValue.serverTimestamp()
                    ])
                
                // Erfolgreich eingecheckt
                self.attendanceFeedback = ("Deine Anwesenheit wurde erfolgreich registriert!", true)
                self.showAttendanceAlert = true
            } catch {
                self.attendanceFeedback = ("Fehler bei der Registrierung. Bitte erneut versuchen.", false)
                self.showAttendanceAlert = true
            }
        }
    }

    func saveUserName(_ name: String) {
        Task {
            do {
                // Get current FCM token
                let token = Messaging.messaging().fcmToken ?? ""
                
                try await Firestore.firestore()
                    .collection(FirebaseCollections.eventUsers)
                    .document()
                    .setData([
                        "name": name,
                        "fcmToken": token,  // Add FCM token
                        "joinedAt": FieldValue.serverTimestamp()
                    ])
            } catch {
                errorMessage = "Fehler beim Speichern des Namens"
            }
        }
    }

    func setupBeRealListener() {
        activeEventListener?.remove()
        
        activeEventListener = Firestore.firestore()
            .collection(FirebaseCollections.berealEvents)
            .whereField("isActive", isEqualTo: true)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self else { return }
                
                if let error = error {
                    self.errorMessage = error.localizedDescription
                    return
                }
                
                let isActive = !(snapshot?.documents.isEmpty ?? true)
                
                Task { @MainActor in
                    self.isBeRealSessionActive = isActive
                    if let eventDoc = snapshot?.documents.first,
                       let participants = eventDoc.data()["participants"] as? [String],
                       let userName = UserDefaults.standard.string(forKey: "eventParticipantName") {
                        self.hasPostedBeReal = participants.contains(userName)
                        
                        if isActive {
                            // Lade Bilder nur wenn User bereits gepostet hat
                            if self.hasPostedBeReal {
                                await self.loadCurrentEventImages()
                            }
                        } else {
                            self.dualImages = [] // Change this line from images to dualImages
                        }
                    }
                }
            }
    }

    
    func loadCurrentEventImages() async {
        do {
            let eventSnapshot = try await Firestore.firestore()
                .collection(FirebaseCollections.berealEvents)
                .whereField("isActive", isEqualTo: true)
                .limit(to: 1)
                .getDocuments()
            
            guard let eventId = eventSnapshot.documents.first?.documentID else {
                self.dualImages = []
                return
            }
            
            let imagesSnapshot = try await Firestore.firestore()
                .collection(FirebaseCollections.eventImages)
                .whereField("eventId", isEqualTo: eventId)
                .getDocuments()
            
            await MainActor.run {
                self.dualImages = imagesSnapshot.documents.compactMap { doc in
                    guard let frontUrl = doc["frontUrl"] as? String,
                          let backUrl = doc["backUrl"] as? String,
                          let userName = doc["userName"] as? String else { return nil }
                    
                    return DualEventImage(
                        id: doc.documentID,
                        frontUrl: frontUrl,
                        backUrl: backUrl,
                        userName: userName,
                        timestamp: (doc["timestamp"] as? Timestamp)?.dateValue()
                    )
                }
                .sorted { ($0.timestamp ?? Date()) > ($1.timestamp ?? Date()) }
            }
        } catch {
            await MainActor.run {
                self.errorMessage = "Fehler beim Laden der Bilder: \(error.localizedDescription)"
            }
        }
    }
    
    // Add method to upload dual images
    func uploadDualImage() {
        guard let dualImage = selectedDualImage,
              let userName = UserDefaults.standard.string(forKey: "eventParticipantName") else { return }
        
        isUploadingImage = true
        
        uploadTask = Task {
            do {
                // Hole aktive Session
                let eventSnapshot = try await Firestore.firestore()
                    .collection(FirebaseCollections.berealEvents)
                    .whereField("isActive", isEqualTo: true)
                    .limit(to: 1)
                    .getDocuments()
                
                guard let eventDoc = eventSnapshot.documents.first else {
                    throw NSError(domain: "", code: -1, userInfo: [NSLocalizedDescriptionKey: "Keine aktive Session"])
                }
                
                // Prüfe ob User bereits gepostet hat
                let participants = eventDoc.data()["participants"] as? [String] ?? []
                guard !participants.contains(userName) else {
                    throw NSError(domain: "", code: -1, userInfo: [NSLocalizedDescriptionKey: "Bereits gepostet"])
                }
                
                // Upload both images
                let frontImageUrl = try await StorageService.uploadImage(dualImage.frontImage, to: "bereal_images/\(eventDoc.documentID)/front")
                let backImageUrl = try await StorageService.uploadImage(dualImage.backImage, to: "bereal_images/\(eventDoc.documentID)/back")
                
                // Save references and update participants
                let batch = Firestore.firestore().batch()
                
                let imageRef = Firestore.firestore()
                    .collection(FirebaseCollections.eventImages)
                    .document()
                
                batch.setData([
                    "frontUrl": frontImageUrl,
                    "backUrl": backImageUrl,
                    "userName": userName,
                    "eventId": eventDoc.documentID,
                    "timestamp": FieldValue.serverTimestamp()
                ], forDocument: imageRef)
                
                batch.updateData([
                    "participants": FieldValue.arrayUnion([userName])
                ], forDocument: eventDoc.reference)
                
                // Simuliere Upload-Fortschritt
                for progress in stride(from: 0.0, to: 1.0, by: 0.1) {
                    try await Task.sleep(nanoseconds: 200_000_000)
                    self.uploadProgress = progress
                }
                
                try await batch.commit()
                
                await MainActor.run {
                    self.selectedDualImage = nil
                    self.hasPostedBeReal = true
                    self.isProcessingImages = true
                }
                
                await self.loadCurrentEventImages()
                
                await MainActor.run {
                    self.isProcessingImages = false
                }
                
            } catch {
                await MainActor.run {
                    self.errorMessage = "Upload-Fehler: \(error.localizedDescription)"
                }
            }
            
            await MainActor.run {
                self.isUploadingImage = false
                self.uploadProgress = 0
            }
        }
    }
}

// MARK: - Helper Extensions
extension View {
    func handleLoadingAndErrors(viewModel: EventDashboardViewModel) -> some View {
        self
            .overlay {
                if viewModel.isLoading {
                    ProgressView()
                }
            }
            .alert("Fehler", isPresented: .constant(viewModel.errorMessage != nil)) {
                Button("OK") { viewModel.errorMessage = nil }
                Button("Erneut versuchen") { Task { await viewModel.loadEventContent() } }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
    }
}

struct PuzzleItem: Identifiable {
    let id: String
    let question: String
    let answer: String
}

struct EventImage: Identifiable {
    let id: String
    let url: String
    let timestamp: Date? // Optional timestamp hinzugefügt
}

struct BeRealEvent: Identifiable {
    let id: String
    let timestamp: Date
}

struct EventNewsPost: Identifiable {
    let id: String
    let title: String
    let content: String
    let timestamp: Date
}
struct EventAgendaItem: Identifiable {
    let id: String
    var title: String
    var scheduledTime: Date
    var description: String
    var location: String
    var isCompleted: Bool
    var type: EventType
    var isVisible: Bool // Neue Property für Sichtbarkeit
}

// Neues Model für den Antwort-Status
enum PuzzleAnswers {
    struct Answer: Identifiable {
        let id = UUID().uuidString
        let answerId: String
        let studentName: String
        let puzzleId: String
        let answer: String
        let timestamp: Date
        let submitted: Bool
    }
    
    static func isSubmitted(_ puzzleId: String, for studentName: String, in submittedAnswers: [String: Set<String>]) -> Bool {
        submittedAnswers[studentName]?.contains(puzzleId) ?? false
    }
}

// MARK: - Neue View Components
private struct TaskRow: View {
    let task: EventAgendaItem
    var deleteAction: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(task.title)
                    .font(.headline)
                    .strikethrough(task.isCompleted)
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 4) {
                    Text(task.scheduledTime, style: .date)
                        .font(.caption)
                    Text(task.scheduledTime, style: .time)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            
            HStack {
                Spacer()
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(task.isCompleted ? .green : .gray)
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(radius: 3)
        .swipeActions {
            Button(role: .destructive) {
                deleteAction()
            } label: {
                Label("Löschen", systemImage: "trash")
            }
        }
    }
}

// MARK: - Image Picker
struct ImagePicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = .camera
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: ImagePicker
        
        init(_ parent: ImagePicker) {
            self.parent = parent
        }
        
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            parent.image = info[.originalImage] as? UIImage
            picker.dismiss(animated: true)
        }
    }
}

// MARK: - Storage Service
struct StorageService {
    static func uploadImage(_ image: UIImage, to path: String) async throws -> String {
        guard let imageData = image.jpegData(compressionQuality: 0.8) else {
            throw NSError(domain: "ImageError", code: 0, userInfo: nil)
        }
        
        let ref = Storage.storage().reference().child("\(path)/\(UUID().uuidString).jpg")
        _ = try await ref.putDataAsync(imageData)
        return try await ref.downloadURL().absoluteString
    }
}

private struct TasksTab: View {
    @ObservedObject var viewModel: EventDashboardViewModel
    @State private var isShowingScanner = false
    @State private var lastScannedTask: String?
    
    var body: some View {
        ZStack {
            // Hauptinhalt
            ScrollView {
                VStack(spacing: 16) {
                    LazyVStack(spacing: 24, pinnedViews: [.sectionHeaders]) {
                        ForEach(groupedItems(), id: \.date) { group in
                            Section(header: DateHeaderView(date: group.date)) {
                                VStack(spacing: 16) {
                                    ForEach(group.items) { item in
                                        ModernAgendaItemRow(item: item)
                                    }
                                }
                            }
                        }
                    }
                    .padding()
                }
            }
            
            // Scan-Button als Overlay
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button(action: { isShowingScanner = true }) {
                        Image(systemName: "qrcode.viewfinder")
                            .font(.system(size: 22))
                            .foregroundColor(.white)
                            .frame(width: 60, height: 60)
                            .background(Color.blue)
                            .clipShape(Circle())
                            .shadow(radius: 4)
                    }
                    .padding(.trailing, 20)
                    .padding(.bottom, 20)
                }
            }
        }
        // ...existing code...
        .sheet(isPresented: $isShowingScanner) {
            QRCodeScannerView { result in
                handleScan(result: result)
                // Wichtig: Scanner nach dem Scan schließen
                isShowingScanner = false
            }
        }
        .overlay {
            if viewModel.showAttendanceAlert, let feedback = viewModel.attendanceFeedback {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .overlay {
                        AttendanceAlertView(
                            message: feedback.message,
                            isSuccess: feedback.isSuccess,
                            isPresented: $viewModel.showAttendanceAlert
                        )
                    }
            }
        }
        .navigationTitle("Programm")
    }
    
    private func handleScan(result: Result<String, Error>) {
        isShowingScanner = false
        switch result {
        case .success(let code):
            if let data = try? JSONSerialization.jsonObject(with: Data(code.utf8)) as? [String: String],
               let taskId = data["id"],
               data["type"] == "attendance" {
                viewModel.registerAttendance(taskId: taskId)
            }
        case .failure(let error):
            print("Scanning failed: \(error.localizedDescription)")
        }
    }
    
    private func groupedItems() -> [(date: Date, items: [EventAgendaItem])] {
        let visibleItems = viewModel.agendaItems.filter { $0.isVisible } // Filter nur sichtbare Items
        let grouped = Dictionary(grouping: visibleItems) { item in
            Calendar.current.startOfDay(for: item.scheduledTime)
        }
        return grouped.sorted { first, second in
            first.key < second.key
        }
        .map { dict in
            (date: dict.key, items: dict.value.sorted { $0.scheduledTime < $1.scheduledTime })
        }
    }
}

// Neue DateHeaderView
private struct DateHeaderView: View {
    let date: Date
    
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(date, style: .date)
                    .font(.title2.bold())
                Spacer()
            }
            .padding()
            .background(
                Rectangle()
                    .fill(Color.white) // Geändert von .ultraThinMaterial zu .white
                    .edgesIgnoringSafeArea(.horizontal)
            )
            
            Rectangle()
                .frame(height: 1)
                .foregroundColor(.blue.opacity(0.3))
        }
    }
}

// Neue ModernAgendaItemRow
private struct ModernAgendaItemRow: View {
    let item: EventAgendaItem
    
    var body: some View {
        HStack(spacing: 12) {
            // Zeitleiste
            VStack(spacing: 4) {
                Text(item.scheduledTime, style: .time)
                    .font(.system(.headline, design: .rounded))
                    .foregroundColor(item.type.color)
                
                Circle()
                    .fill(item.type.color)
                    .frame(width: 8, height: 8)
            }
            .frame(width: 60)
            
            // Vertikale Linie
            Rectangle()
                .fill(item.type.color.opacity(0.3))
                .frame(width: 2)
            
            // Inhalt
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: item.type.icon)
                        .foregroundColor(item.type.color)
                    Text(item.title)
                        .font(.headline)
                }
                
                if !item.description.isEmpty {
                    Text(item.description)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                if !item.location.isEmpty {
                    Label(item.location, systemImage: "mappin.circle.fill")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.vertical, 8)
            
            Spacer()
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: item.type.color.opacity(0.1), radius: 5, x: 0, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(item.type.color.opacity(0.2), lineWidth: 1)
        )
    }
}

// Neues EventType-Enum hinzufügen
enum EventType: String, CaseIterable, Identifiable {  // Füge Identifiable hinzu
    case worship = "Lobpreis"
    case prayer = "Gebet"
    case meal = "Mahlzeit"
    case teaching = "Lehre"
    case fellowship = "Gemeinschaft"
    case pause = "Pause"  // Neuer Typ
    
    // Implementiere id Property für Identifiable
    var id: Self { self }
    
    var icon: String {
        switch self {
        case .worship: return "music.note"
        case .prayer: return "hands.sparkles"
        case .meal: return "fork.knife"
        case .teaching: return "book.fill"
        case .fellowship: return "person.3.fill"
        case .pause: return "cup.and.saucer.fill"  // Icon für Pause
        }
    }
    
    var color: Color {
        switch self {
        case .worship: return .black
        case .prayer: return .blue
        case .meal: return .orange
        case .teaching: return .blue
        case .fellowship: return .teal
        case .pause: return .gray  // Farbe für Pause
        }
    }
}

// Neue View für alle beantworteten Fragen
private struct AllPuzzlesCompletedView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 40))
                .foregroundColor(.green)
            Text("Alle Rätsel beantwortet!")
                .font(.headline)
                .foregroundColor(.secondary)
            Text("Schau später wieder vorbei für neue Rätsel")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// Neue View für die Namenseingabe-Aufforderung
private struct EnterNamePromptView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.fill.questionmark")
                .font(.system(size: 40))
                .foregroundColor(.blue)
            Text("Bitte gib deinen Namen ein")
                .font(.headline)
                .foregroundColor(.secondary)
            Text("Um die Rätsel zu sehen und zu beantworten")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

private struct QRCodeScannerView: UIViewControllerRepresentable {
    let completionHandler: (Result<String, Error>) -> Void
    
    func makeUIViewController(context: Context) -> UIViewController {
        let viewController = UIViewController()
        let captureSession = AVCaptureSession()
        
        // Start session in background
        DispatchQueue.global(qos: .userInitiated).async {
            guard let videoCaptureDevice = AVCaptureDevice.default(for: .video) else {
                completionHandler(.failure(NSError(domain: "", code: -1, userInfo: [NSLocalizedDescriptionKey: "No camera available"])))
                return
            }
            
            let videoInput: AVCaptureDeviceInput
            
            do {
                videoInput = try AVCaptureDeviceInput(device: videoCaptureDevice)
            } catch {
                completionHandler(.failure(error))
                return
            }
            
            if (captureSession.canAddInput(videoInput)) {
                captureSession.addInput(videoInput)
            } else {
                completionHandler(.failure(NSError(domain: "", code: -1, userInfo: [NSLocalizedDescriptionKey: "Could not add video input"])))
                return
            }
            
            let metadataOutput = AVCaptureMetadataOutput()
            
            if (captureSession.canAddOutput(metadataOutput)) {
                captureSession.addOutput(metadataOutput)
                
                metadataOutput.setMetadataObjectsDelegate(context.coordinator, queue: DispatchQueue.main)
                metadataOutput.metadataObjectTypes = [.qr]
            } else {
                completionHandler(.failure(NSError(domain: "", code: -1, userInfo: [NSLocalizedDescriptionKey: "Could not add metadata output"])))
                return
            }
            
            DispatchQueue.main.async {
                let previewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
                previewLayer.frame = viewController.view.layer.bounds
                previewLayer.videoGravity = .resizeAspectFill
                viewController.view.layer.addSublayer(previewLayer)
            }
            
            captureSession.startRunning()
        }
        
        return viewController
    }
    
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(completionHandler: completionHandler)
    }
    
    class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        let completionHandler: (Result<String, Error>) -> Void
        private var hasScanned = false  // Verhindert mehrfaches Scannen
        
        init(completionHandler: @escaping (Result<String, Error>) -> Void) {
            self.completionHandler = completionHandler
        }
        
        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
            // Prüfe ob bereits gescannt wurde
            guard !hasScanned else { return }
            
            if let metadataObject = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
               let stringValue = metadataObject.stringValue {
                hasScanned = true  // Markiere als gescannt
                completionHandler(.success(stringValue))
            }
        }
    }
}

// Füge diese neue View für den Alert hinzu
private struct AttendanceAlertView: View {
    let message: String
    let isSuccess: Bool
    @Binding var isPresented: Bool
    
    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 15) {
                Image(systemName: isSuccess ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.title)
                    .foregroundColor(isSuccess ? .green : .orange)
                
                VStack(alignment: .leading) {
                    Text(isSuccess ? "Anwesenheit erfasst" : "Bereits eingecheckt")
                        .font(.headline)
                    Text(message)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            
            Button("OK") {
                withAnimation {
                    isPresented = false
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 15)
                .fill(Color(.systemBackground))
                .shadow(color: isSuccess ? .green.opacity(0.3) : .orange.opacity(0.3), radius: 10)
        )
        .padding()
    }
}

// Add these new structs for dual camera images
struct DualCameraImage {
    let frontImage: UIImage
    let backImage: UIImage
}

// New camera controller for dual capture
// New camera controller for dual capture
class DualCameraViewController: UIViewController {
    private var captureSession: AVCaptureSession?
    private var frontCamera: AVCaptureDevice?
    private var backCamera: AVCaptureDevice?
    private var currentCameraInput: AVCaptureDeviceInput?
    private var photoOutput: AVCapturePhotoOutput?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var frontImage: UIImage?
    private var completion: ((DualCameraImage?) -> Void)?
    
    // Speichere den Button und den Hinweistext als Properties,
    // damit wir sie später bei Layout-Änderungen aktualisieren können.
    private var captureButton: UIButton!
    private var instructionLabel: UILabel!
    
    init(completion: @escaping (DualCameraImage?) -> Void) {
        self.completion = completion
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupCaptureSession()
        setupUI()
    }
    
    // Damit die Kameraansicht bei Drehung korrekt aktualisiert wird
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        // Passe das Preview-Layer an die aktuelle View-Größe an
        previewLayer?.frame = view.bounds
        if let connection = previewLayer?.connection, connection.isVideoOrientationSupported {
            switch UIDevice.current.orientation {
            case .landscapeLeft:
                connection.videoOrientation = .landscapeRight
            case .landscapeRight:
                connection.videoOrientation = .landscapeLeft
            case .portraitUpsideDown:
                connection.videoOrientation = .portraitUpsideDown
            default:
                connection.videoOrientation = .portrait
            }
        }
        
        // Prüfe, ob die Ansicht im Querformat ist
        let isLandscape = view.bounds.width > view.bounds.height
        if isLandscape {
            // Im Querformat: Positioniere den Button beispielsweise in der rechten unteren Ecke.
            // Passe die Werte (hier: 100 und 100) nach deinen Wünschen an.
            captureButton.frame = CGRect(x: view.bounds.width - 100, y: view.bounds.height - 100, width: 70, height: 70)
            // Optional: Passe den Hinweistext ebenfalls an – z. B. rechtsbündig
            instructionLabel.frame = CGRect(x: view.bounds.width - 250, y: captureButton.frame.minY - 40, width: 240, height: 30)
            instructionLabel.textAlignment = .right
        } else {
            // Im Hochformat: Zentriere den Button horizontal in der Nähe des unteren Rands.
            captureButton.center = CGPoint(x: view.bounds.midX, y: view.bounds.maxY - 100)
            instructionLabel.frame = CGRect(x: 0, y: captureButton.frame.minY - 40, width: view.bounds.width, height: 30)
            instructionLabel.textAlignment = .center
        }
        
        // Stelle sicher, dass Button und Label immer im Vordergrund sind
        view.bringSubviewToFront(captureButton)
        view.bringSubviewToFront(instructionLabel)
    }

    
    // Erlaubt alle Orientierungen in diesem Controller
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .all
    }
    
    private func setupCaptureSession() {
        captureSession = AVCaptureSession()
        
        // Setup Kameras
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) {
            frontCamera = device
        }
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) {
            backCamera = device
        }
        
        // Setup Photo-Output
        photoOutput = AVCapturePhotoOutput()
        
        if let captureSession = captureSession,
           let frontCamera = frontCamera,
           let photoOutput = photoOutput {
            do {
                let frontInput = try AVCaptureDeviceInput(device: frontCamera)
                if captureSession.canAddInput(frontInput) && captureSession.canAddOutput(photoOutput) {
                    captureSession.addInput(frontInput)
                    captureSession.addOutput(photoOutput)
                    currentCameraInput = frontInput
                }
            } catch {
                print("Error setting up camera: \(error.localizedDescription)")
            }
        }
        
        // Setup Preview-Layer und füge ihn als unterste Schicht ein
        previewLayer = AVCaptureVideoPreviewLayer(session: captureSession!)
        previewLayer?.videoGravity = .resizeAspectFill
    }
    
    private func setupUI() {
        // Füge den Preview-Layer als unterste Schicht hinzu
        if let previewLayer = previewLayer {
            view.layer.insertSublayer(previewLayer, at: 0)
            previewLayer.frame = view.layer.bounds
        }
        
        // Erstelle den Aufnahme-Button und speichere ihn als Property
        captureButton = UIButton(frame: CGRect(x: 0, y: 0, width: 70, height: 70))
        captureButton.center = CGPoint(x: view.bounds.midX, y: view.bounds.maxY - 100)
        captureButton.backgroundColor = .white
        captureButton.layer.cornerRadius = 35
        captureButton.addTarget(self, action: #selector(startCaptureSequence), for: .touchUpInside)
        view.addSubview(captureButton)
        
        // Erstelle den Hinweistext (Label) und speichere ihn als Property
        instructionLabel = UILabel(frame: CGRect(x: 0, y: captureButton.frame.minY - 40, width: view.bounds.width, height: 30))
        instructionLabel.textAlignment = .center
        instructionLabel.textColor = .white
        view.addSubview(instructionLabel)
    }
    
    @objc private func startCaptureSequence() {
        // Deaktiviere den Button während der Aufnahme
        view.isUserInteractionEnabled = false
        
        // 1. Frontkamera-Foto aufnehmen
        let settings = AVCapturePhotoSettings()
        photoOutput?.capturePhoto(with: settings, delegate: self)
    }
}

extension DualCameraViewController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let imageData = photo.fileDataRepresentation(),
              let image = UIImage(data: imageData) else { return }
        
        if frontImage == nil {
            // Erstes Bild (Front) wurde aufgenommen
            frontImage = image
            
            // Kurzer "Blitz"-Effekt
            let flashView = UIView(frame: view.bounds)
            flashView.backgroundColor = .white
            flashView.alpha = 0.8
            view.addSubview(flashView)
            
            UIView.animate(withDuration: 0.2, animations: {
                flashView.alpha = 0
            }) { _ in
                flashView.removeFromSuperview()
                
                // Wechsel zur Rückkamera und Aufnahme des zweiten Fotos
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.switchCamera()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        let settings = AVCapturePhotoSettings()
                        self.photoOutput?.capturePhoto(with: settings, delegate: self)
                    }
                }
            }
        } else {
            // Zweites Bild (Back) wurde aufgenommen
            DispatchQueue.main.async {
                self.completion?(DualCameraImage(frontImage: self.frontImage!, backImage: image))
                self.dismiss(animated: true)
            }
        }
    }
    
    private func switchCamera() {
        guard let captureSession = captureSession,
              let currentInput = currentCameraInput,
              let backCamera = backCamera else { return }
        
        captureSession.beginConfiguration()
        captureSession.removeInput(currentInput)
        
        do {
            let backInput = try AVCaptureDeviceInput(device: backCamera)
            if captureSession.canAddInput(backInput) {
                captureSession.addInput(backInput)
                currentCameraInput = backInput
            }
        } catch {
            print("Error switching cameras: \(error.localizedDescription)")
        }
        
        captureSession.commitConfiguration()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        captureSession?.startRunning()
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        captureSession?.stopRunning()
    }
}


// Update DualImagePicker to use new controller
struct DualImagePicker: UIViewControllerRepresentable {
    let completion: (DualCameraImage?) -> Void
    
    func makeUIViewController(context: Context) -> DualCameraViewController {
        return DualCameraViewController(completion: completion)
    }
    
    func updateUIViewController(_ uiViewController: DualCameraViewController, context: Context) {}
}

// New view for displaying dual camera images
struct DualCameraPreview: View {
    let frontImage: UIImage
    let backImage: UIImage
    
    var body: some View {
        ZStack(alignment: .topLeading) {
            // Back camera image (main/large)
            Image(uiImage: backImage)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 500)
                .cornerRadius(10)
            
            // Front camera image (small overlay)
            Image(uiImage: frontImage)
                .resizable()
                .scaledToFill()
                // Hier wird das Spiegelbild korrigiert:
                .scaleEffect(x: -1, y: 1)
                .frame(width: 130, height: 180)
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(.black, lineWidth: 3)
                )
                .padding(14)
        }
    }
}


// New view for displaying dual camera images
struct DualCameraPostDisplay: View {
    let image: DualEventImage

    var body: some View {
        VStack(spacing: 8) {
            Text(image.userName)
                .font(.headline)

            ZStack(alignment: .topLeading) {
                // Rückkamera-Bild (groß)
                AsyncImage(url: URL(string: image.backUrl)) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        Image(systemName: "photo")
                            .foregroundColor(.red)
                    @unknown default:
                        EmptyView()
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 500)
                .cornerRadius(10)

                // Frontkamera-Bild (kleine Overlay-Anzeige)
                AsyncImage(url: URL(string: image.frontUrl)) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            // Hier wird das Bild horizontal geflippt:
                            .scaleEffect(x: -1, y: 1)
                            .frame(width: 130, height: 180)
                            .cornerRadius(10)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(.black, lineWidth: 3)
                            )
                    case .failure:
                        Image(systemName: "photo")
                            .foregroundColor(.red)
                    @unknown default:
                        EmptyView()
                    }
                }
                .padding(14)
            }

            if let timestamp = image.timestamp {
                Text(timestamp, style: .relative)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical)
    }
}


// Füge diese neue View für den Upload-Status hinzu
private struct UploadOverlay: View {
    var progress: Double
    var onCancel: () -> Void
    
    var body: some View {
        ZStack {
            // Hintergrund-Blur
            Color.black.opacity(0.7)
                .edgesIgnoringSafeArea(.all)
            
            // Upload Status Card
            VStack(spacing: 20) {
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Color.white, lineWidth: 4)
                    .frame(width: 60, height: 60)
                    .rotationEffect(.degrees(-90))
                    .animation(.linear, value: progress)
                
                Text("BeReal wird hochgeladen...")
                    .font(.headline)
                    .foregroundColor(.white)
                
                Button(action: onCancel) {
                    Text("Abbrechen")
                        .foregroundColor(.red)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .stroke(Color.red, lineWidth: 1)
                        )
                }
            }
            .padding(30)
        }
    }
}
#endif
