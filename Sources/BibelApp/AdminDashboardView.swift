#if canImport(SwiftUI)
//
//  AdminDashboardView.swift
//  BibelApp
//
//  Created by Philobatir Yanny on 29.01.25.
//


import SwiftUI
import FirebaseFirestore
import FirebaseStorage

struct AdminDashboardView: View {
    @EnvironmentObject var userSession: UserSession
    @StateObject private var viewModel = AdminDashboardViewModel()
    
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
                        Image(systemName: "list.bullet")
                        Text("Tasks")
                    }
                
                PuzzlesTab(viewModel: viewModel)
                    .tabItem {
                        Image(systemName: "questionmark.circle.fill")
                        Text("Rätsel")
                    }
                
                BeRealTab(viewModel: viewModel)
                    .tabItem {
                        Image(systemName: "camera.fill")
                        Text("BeReal")
                    }
                
                CombinedPointsStatsTab(viewModel: viewModel) // Neuer kombinierter Tab
                    .tabItem {
                        Image(systemName: "star.fill")
                        Text("Punkte")
                    }
                
            }
            .navigationTitle("Admin Dashboard")
            .navigationBarTitleDisplayMode(.inline) // Kleinerer Titel
            // TabView Hintergrund explizit setzen
            .background(Color.systemGroupedBackground.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        userSession.logout()
                    }) {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .foregroundColor(.red)
                    }
                }
            }
            .handleLoadingAndErrors(viewModel: viewModel)
            .task {
                await viewModel.loadPuzzleAnswers()
            }
        }
    }
}

// MARK: - Subviews
private struct NewsTab: View {
    @ObservedObject var viewModel: AdminDashboardViewModel
    
    var body: some View {
        Form {
            Section {
                TextField("Titel", text: $viewModel.newsTitle)
                TextField("Inhalt", text: $viewModel.newsContent)
                
                Button(action: viewModel.postNews) {
                    Label("News posten", systemImage: "paperplane.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!viewModel.isNewsFormValid)
            } header: {
                Text("Event-News posten")
            }
            
            Section {
                if viewModel.isLoadingNews {
                    ProgressView()
                } else {
                    ForEach(viewModel.postedNews) { news in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(news.title)
                                .font(.headline)
                            Text(news.content)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            } header: {
                Text("Gepostete News")
            }
        }
        .task {
            await viewModel.loadNews()
        }
    }
}

// Zuerst eine neue Hilfsstruktur für gruppierte Antworten
private struct GroupedPuzzleAnswer {
    let studentName: String
    var answers: [(question: String, answer: String)]
}

// Aktualisiere PuzzlesTab
private struct PuzzlesTab: View {
    @ObservedObject var viewModel: AdminDashboardViewModel
    
    var groupedAnswers: [GroupedPuzzleAnswer] {
        // Gruppiere Antworten nach Studenten
        let groupedDict = Dictionary(grouping: viewModel.puzzleAnswers) { $0.studentName }
        return groupedDict.map { studentName, answers in
            GroupedPuzzleAnswer(
                studentName: studentName,
                answers: answers.map { answer in
                    (question: viewModel.getPuzzleQuestion(for: answer.puzzleId) ?? "Unbekannte Frage",
                     answer: answer.answer)
                }
            )
        }
        .sorted { $0.studentName < $1.studentName } // Alphabetisch sortieren
    }
    
    var body: some View {
        Form {
            Section {
                TextField("Frage", text: $viewModel.puzzleQuestion)
                
                Button(action: viewModel.postPuzzle) {
                    Label("Rätsel posten", systemImage: "paperplane.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!viewModel.isPuzzleFormValid)
            } header: {
                Text("Neues Rätsel erstellen")
            }
            
            ForEach(groupedAnswers, id: \.studentName) { group in
                Section(header: Text(group.studentName)) {
                    ForEach(group.answers, id: \.question) { answer in
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Frage: \(answer.question)")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Text("Antwort: \(answer.answer)")
                                .font(.body)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }
}

private struct BeRealTab: View {
    @ObservedObject var viewModel: AdminDashboardViewModel
    
    var body: some View {
        ScrollView {
            VStack {
                // Bestehender Button
                Button(action: viewModel.triggerBeRealEvent) {
                    if viewModel.isLoadingBeReal {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    } else {
                        Label("BeReal Event auslösen", systemImage: "camera.fill")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(viewModel.isLoadingBeReal)
                .padding()
                
                if viewModel.showBeRealSuccess {
                    Text("BeReal Event erfolgreich ausgelöst!")
                        .foregroundColor(.green)
                        .padding()
                }
                
                // Neue Galerie-Ansicht
                if viewModel.isLoadingBeReals {
                    ProgressView()
                } else if viewModel.dualImages.isEmpty {
                    Text("Keine BeReals vorhanden")
                        .foregroundColor(.secondary)
                        .padding()
                } else {
                    LazyVStack(spacing: 20) {
                        ForEach(viewModel.dualImages) { image in
                            BeRealImageCard(image: image) {
                                // Lösch-Funktion
                                Task {
                                    await viewModel.deleteBeReal(image.id)
                                }
                            }
                        }
                    }
                    .padding()
                }
            }
        }
        .task {
            await viewModel.loadCurrentEventImages()
        }
        .refreshable {
            await viewModel.loadCurrentEventImages()
        }
    }
}

// Neue View für BeReal Cards
private struct BeRealImageCard: View {
    let image: DualEventImage
    let onDelete: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(image.userName)
                    .font(.headline)
                Spacer()
                if let timestamp = image.timestamp {
                    Text(timestamp, style: .time)
                        .font(.caption)
                }
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .foregroundColor(.red)
                }
            }
            
            ZStack(alignment: .topLeading) {
                // Rückkamera-Bild
                AsyncImage(url: URL(string: image.backUrl)) { phase in
                    switch phase {
                    case .empty:
                        ProgressView()
                    case .success(let image):
                        image.resizable().scaledToFit()
                    case .failure:
                        Image(systemName: "photo")
                    @unknown default:
                        EmptyView()
                    }
                }
                .frame(maxWidth: .infinity)
                .cornerRadius(10)
                
                // Frontkamera-Bild (Overlay)
                AsyncImage(url: URL(string: image.frontUrl)) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                            .scaleEffect(x: -1, y: 1) // Hier spiegeln wir das Frontbild
                            .frame(width: 100, height: 140)
                            .cornerRadius(8)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white, lineWidth: 2))
                    default:
                        EmptyView()
                    }
                }
                .padding(8)
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(15)
        .shadow(radius: 5)
    }
}

// Neue TasksTab für Admin mit CRUD-Funktionalität
private struct TasksTab: View {
    @ObservedObject var viewModel: AdminDashboardViewModel
    @State private var showingAddTaskSheet = false
    @State private var newTaskTitle = ""
    @State private var newTaskDate = Date()
    @State private var newTaskType: EventType = .teaching
    @State private var newTaskLocation = ""
    @State private var newTaskDescription = ""
    
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Button(action: { showingAddTaskSheet = true }) {
                    Label("Neuen Programmpunkt erstellen", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                }
                .padding(.horizontal)
                
                if viewModel.isLoadingTasks {
                    ProgressView()
                } else {
                    LazyVStack(spacing: 16) {
                        ForEach(viewModel.tasks) { task in
                            TaskRow(
                                task: task,
                                deleteAction: {
                                    viewModel.deleteTask(task.id)
                                },
                                toggleVisibilityAction: {
                                    Task {
                                        await viewModel.toggleTaskVisibility(task.id)
                                    }
                                },
                                viewModel: viewModel  // Correct order
                            )
                        }
                    }
                }
            }
            .padding()
        }
        .sheet(isPresented: $showingAddTaskSheet) {
            NavigationView {
                Form {
                    TextField("Titel", text: $newTaskTitle)
                    DatePicker("Datum & Zeit", selection: $newTaskDate)
                    Picker("Typ", selection: $newTaskType) {
                        ForEach(EventType.allCases) { type in
                            Label(type.rawValue, systemImage: type.icon)
                                .tag(type)
                        }
                    }
                    TextField("Ort", text: $newTaskLocation)
                    TextField("Beschreibung", text: $newTaskDescription)
                }
                .navigationTitle("Neuer Programmpunkt")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") {
                            showingAddTaskSheet = false
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Erstellen") {
                            Task {
                                await viewModel.addTask(
                                    title: newTaskTitle,
                                    date: newTaskDate,
                                    type: newTaskType,
                                    location: newTaskLocation,
                                    description: newTaskDescription
                                )
                                showingAddTaskSheet = false
                                newTaskTitle = ""
                                newTaskLocation = ""
                                newTaskDescription = ""
                            }
                        }
                        .disabled(newTaskTitle.isEmpty)
                    }
                }
            }
        }
        .task {
            await viewModel.loadTasks()
        }
    }
}

// Add new struct for custom point input
private struct PointInputSheet: View {
    let memberName: String
    let currentPoints: Int
    let onConfirm: (Int) -> Void
    let onCancel: () -> Void
    let isAddition: Bool
    
    @State private var isNegative = false // Neuer State für Vorzeichen
    @State private var pointInput = ""
    
    var pointChange: Int? {
        guard let value = Int(pointInput) else { return nil }
        return isNegative ? -value : value
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section {
                    // Toggle für positiv/negativ
                    Toggle("Punkte abziehen", isOn: $isNegative)
                    
                    TextField("Punkte", text: $pointInput)
                        .keyboardType(.numberPad)
                    
                    if let change = pointChange {
                        HStack {
                            Text("Neue Punktzahl:")
                            Spacer()
                            Text("\(currentPoints + change)")
                                .foregroundColor(change >= 0 ? .green : .red)
                        }
                    }
                }
            }
            .navigationTitle("\(isNegative ? "-" : "+") Punkte für \(memberName)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bestätigen") {
                        if let change = pointChange {
                            onConfirm(change)
                        }
                    }
                    .disabled(pointChange == nil)
                }
            }
        }
    }
}

// Update PointsTab to use PointInputSheet
private struct PointsTab: View {
    @ObservedObject var viewModel: AdminDashboardViewModel
    @State private var showingAddGroupSheet = false
    @State private var showingAddMemberSheet = false
    @State private var selectedGroup: TeamGroup? // Update type
    @State private var newGroupName = ""
    @State private var newMemberName = ""
    @State private var showingPointSelection = false
    @State private var selectedMember: (id: String, groupId: String, name: String, points: Int)?
    @State private var isAddingPoints = true
    
    var body: some View {
        Form {
            Section {
                Button(action: { showingAddGroupSheet = true }) {
                    Label("Neue Gruppe erstellen", systemImage: "plus.circle.fill")
                }
            }
            
            ForEach(viewModel.groups) { group in
                Section(header: HStack {
                    Text(group.name)
                    Spacer()
                    Text("\(group.members.reduce(0) { $0 + $1.points }) Punkte")
                        .foregroundColor(.secondary)
                }) {
                    ForEach(group.members) { member in
                        HStack {
                            Text(member.name)
                            Spacer()
                            Text("\(member.points) Punkte")
                            
                            HStack(spacing: 20) {
                                Button(action: {
                                    selectedMember = (member.id, group.id, member.name, member.points)
                                    isAddingPoints = false
                                    showingPointSelection = true
                                }) {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundColor(.red)
                                }
                                
                                Button(action: {
                                    selectedMember = (member.id, group.id, member.name, member.points)
                                    isAddingPoints = true
                                    showingPointSelection = true
                                }) {
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundColor(.green)
                                }
                            }
                        }
                    }
                    
                    Button(action: {
                        selectedGroup = group
                        showingAddMemberSheet = true
                    }) {
                        Label("Mitglied hinzufügen", systemImage: "person.badge.plus")
                    }
                }
            }
        }
        .sheet(isPresented: $showingPointSelection) {
            if let member = selectedMember {
                PointInputSheet(
                    memberName: member.name,
                    currentPoints: member.points,
                    onConfirm: { points in
                        viewModel.updatePoints(groupId: member.groupId, memberId: member.id, change: points)
                        showingPointSelection = false
                    },
                    onCancel: { showingPointSelection = false },
                    isAddition: isAddingPoints
                )
            }
        }
        .sheet(isPresented: $showingAddGroupSheet) {
            NavigationView {
                Form {
                    TextField("Gruppenname", text: $newGroupName)
                }
                .navigationTitle("Neue Gruppe")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") {
                            showingAddGroupSheet = false
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Erstellen") {
                            viewModel.addGroup(name: newGroupName)
                            newGroupName = ""
                            showingAddGroupSheet = false
                        }
                        .disabled(newGroupName.isEmpty)
                    }
                }
            }
        }
        .sheet(isPresented: $showingAddMemberSheet) {
            NavigationView {
                Form {
                    TextField("Name", text: $newMemberName)
                }
                .navigationTitle("Neues Mitglied")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") {
                            showingAddMemberSheet = false
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Hinzufügen") {
                            if let group = selectedGroup {
                                viewModel.addMember(name: newMemberName, toGroupId: group.id)
                                newMemberName = ""
                                showingAddMemberSheet = false
                            }
                        }
                        .disabled(newMemberName.isEmpty)
                    }
                }
            }
        }
        .task {
            await viewModel.loadGroups()
        }
    }
}

// Neue Strukturen für die Anwesenheitsverfolgung
struct EventUser: Identifiable {
    let id: String
    let name: String
    let joinedAt: Date
}

struct AttendanceInfo {
    let presentUsers: [String] // Namen der anwesenden Nutzer
    let absentUsers: [String] // Namen der nicht anwesenden Nutzer
    let totalUsers: Int
    let presentCount: Int
    
    var presentPercentage: Double {
        guard totalUsers > 0 else { return 0 }
        return Double(presentCount) / Double(totalUsers) * 100
    }
}

// In der TaskRow die Anwesenheitsübersicht hinzufügen:
private struct TaskRow: View {
    let task: EventAgendaItem
    let deleteAction: () -> Void
    let toggleVisibilityAction: () -> Void // Neue Action
    let viewModel: AdminDashboardViewModel  // Reorder parameters
    @State private var showingQRCode = false
    @State private var showingAttendance = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading) {
                    HStack {
                        Text(task.title)
                            .font(.headline)
                        
                        Image(systemName: task.isVisible ? "eye.fill" : "eye.slash.fill")
                            .foregroundColor(task.isVisible ? .blue : .gray)
                            .onTapGesture {
                                toggleVisibilityAction()
                            }
                    }
                    
                    if (!task.location.isEmpty) {
                        Text(task.location)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
                
                VStack(alignment: .trailing) {
                    Text(task.scheduledTime, style: .date)
                        .font(.caption)
                    Text(task.scheduledTime, style: .time)
                        .font(.caption2)
                }
            }
            
            if (!task.description.isEmpty) {
                Text(task.description)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            
            HStack {
                Label(task.type.rawValue, systemImage: task.type.icon)
                    .font(.caption)
                    .foregroundColor(task.type.color)
                Spacer()
            }
            
            Button(action: { showingQRCode = true }) {
                Label("Anwesenheit QR-Code", systemImage: "qrcode")
                    .foregroundColor(.blue)
            }
            
            Button(action: {
                Task {
                    await viewModel.loadAttendanceForTask(task.id)
                    showingAttendance = true
                }
            }) {
                Label("Anwesenheit", systemImage: "person.2.fill")
                    .foregroundColor(.blue)
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(radius: 3)
        .swipeActions {
            Button(role: .destructive, action: deleteAction) {
                Label("Löschen", systemImage: "trash")
            }
        }
        .opacity(task.isVisible ? 1 : 0.6)
        .sheet(isPresented: $showingQRCode) {
            NavigationView {
                QRCodeView(data: [
                    "id": task.id,
                    "title": task.title,
                    "type": "attendance"
                ])
                .navigationTitle("Anwesenheits-QR")
            }
        }
        .sheet(isPresented: $showingAttendance) {
            NavigationView {
                if let info = viewModel.attendanceByTask[task.id] {
                    AttendanceDetailsView(taskTitle: task.title, info: info)
                }
            }
        }
    }
}

// Neue View für die Anwesenheitsdetails
private struct AttendanceDetailsView: View {
    let taskTitle: String
    let info: AttendanceInfo
    
    var body: some View {
        List {
            Section("Anwesenheitsstatistik") {
                HStack {
                    Text("Anwesend:")
                    Spacer()
                    Text("\(info.presentCount) von \(info.totalUsers)")
                }
                HStack {
                    Text("Quote:")
                    Spacer()
                    Text(String(format: "%.1f%%", info.presentPercentage))
                }
            }
            
            Section("Anwesend (\(info.presentUsers.count))") {
                ForEach(info.presentUsers, id: \.self) { name in
                    Text(name)
                        .foregroundColor(.green)
                }
            }
            
            Section("Fehlt (\(info.absentUsers.count))") {
                ForEach(info.absentUsers, id: \.self) { name in
                    Text(name)
                        .foregroundColor(.red)
                }
            }
        }
        .navigationTitle(taskTitle)
    }
}

// Neue QRCodeView für die Anzeige des QR-Codes
private struct QRCodeView: View {
    let data: [String: String]
    @State private var qrImage: UIImage?
    
    var body: some View {
        VStack {
            if let qrCode = qrImage {
                Image(uiImage: qrCode)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 200, height: 200)
            } else {
                ProgressView()
            }
            Text(data["title"] ?? "")
                .font(.headline)
        }
        .padding()
        .onAppear {
            generateQRCode()
        }
    }
    
    private func generateQRCode() {
        guard let jsonData = try? JSONSerialization.data(withJSONObject: data) else { return }
        
        guard let qrFilter = CIFilter(name: "CIQRCodeGenerator") else { return }
        qrFilter.setValue(jsonData, forKey: "inputMessage")
        
        guard let qrImage = qrFilter.outputImage else { return }
        
        // Skalieren und in UIImage umwandeln
        let transform = CGAffineTransform(scaleX: 10, y: 10)
        let scaledQrImage = qrImage.transformed(by: transform)
        
        // Context für die Rendering-Qualität
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaledQrImage, from: scaledQrImage.extent) else { return }
        
        self.qrImage = UIImage(cgImage: cgImage)
    }
}

// Neue Struktur für die Benutzerstatistik
struct UserAttendanceStats {
    let name: String
    let totalTasks: Int
    let attendedTasks: Int
    let missedTasks: [EventAgendaItem]
    
    var attendancePercentage: Double {
        guard totalTasks > 0 else { return 0 }
        return Double(attendedTasks) / Double(totalTasks) * 100
    }
}

// Neuer Tab für die Anwesenheitsstatistik
private struct StatsTab: View {
    @ObservedObject var viewModel: AdminDashboardViewModel
    
    var body: some View {
        List {
            Group {
                Text("Stand: \(Date(), style: .date) \(Date(), style: .time)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    .padding(.horizontal)
                
                ForEach(viewModel.userStats, id: \.name) { stat in
                    Section(header: Text(stat.name)) {
                        HStack {
                            Text("Anwesenheit:")
                            Spacer()
                            Text("\(stat.attendedTasks) von \(stat.totalTasks) Events")
                        }
                        
                        HStack {
                            Text("Quote:")
                            Spacer()
                            Text(String(format: "%.1f%%", stat.attendancePercentage))
                                .foregroundColor(stat.attendancePercentage >= 80 ? .green : .red)
                        }
                        
                        if !stat.missedTasks.isEmpty {
                            DisclosureGroup("Verpasste Events (\(stat.missedTasks.count))") {
                                ForEach(stat.missedTasks) { task in
                                    VStack(alignment: .leading) {
                                        Text(task.title)
                                            .font(.headline)
                                        Text(task.scheduledTime, style: .date)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .task {
            await viewModel.loadUserStats()
        }
        .refreshable {
            await viewModel.loadUserStats()
        }
    }
}

// Neue kombinierte View für Punkte und Statistiken
private struct CombinedPointsStatsTab: View {
    @ObservedObject var viewModel: AdminDashboardViewModel
    @State private var selectedTab = 0
    
    var body: some View {
        VStack(spacing: 0) { // Spacing auf 0 setzen
            Picker("Ansicht", selection: $selectedTab) {
                Text("Punkte").tag(0)
                Text("Anwesenheit").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8) // Reduzierter vertikaler Abstand
            .background(Color.systemGroupedBackground) // Picker Hintergrund anpassen
            
            if selectedTab == 0 {
                PointsTab(viewModel: viewModel)
            } else {
                StatsTab(viewModel: viewModel)
            }
        }
        .background(Color.systemGroupedBackground) // Gesamter Tab Hintergrund
        .onChange(of: selectedTab) { newValue in
            if newValue == 1 {
                Task {
                    await viewModel.loadUserStats()
                }
            } else {
                Task {
                    await viewModel.loadGroups()
                }
            }
        }
    }
}

// MARK: - ViewModel
@MainActor
final class AdminDashboardViewModel: ObservableObject {
    @Published var newsTitle = ""
    @Published var newsContent = ""
    @Published var puzzleQuestion = ""
    @Published var puzzleAnswers: [PuzzleAnswer] = []
    @Published var postedNews: [EventNewsPost] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var isLoadingNews = false
    @Published var isLoadingBeReal = false
    @Published var showBeRealSuccess = false
    @Published var tasks: [EventAgendaItem] = []
    @Published var isLoadingTasks = false
    @Published var groups: [TeamGroup] = [] // Update type
    @Published var eventUsers: [EventUser] = []
    @Published var attendanceByTask: [String: AttendanceInfo] = [:] // [taskId: AttendanceInfo]
    @Published var userStats: [UserAttendanceStats] = []
    @Published private var puzzleQuestions: [String: String] = [:] // [puzzleId: question]
    @Published var currentBeRealEventId: String? = nil
    @Published var isLoadingBeReals = false
    @Published var dualImages: [DualEventImage] = []
    
    var isNewsFormValid: Bool {
        !newsTitle.isEmpty && !newsContent.isEmpty
    }
    
    var isPuzzleFormValid: Bool {
        !puzzleQuestion.isEmpty
    }
    
    func postNews() {
        guard isNewsFormValid else { return }
        
        isLoading = true
        Task {
            do {
                try await FirestoreService.postNews(
                    title: newsTitle,
                    content: newsContent
                )
                await MainActor.run {
                    newsTitle = ""
                    newsContent = ""
                }
                await loadNews()  // Reload news after posting
            } catch {
                errorMessage = "News-Post Fehler: \(error.localizedDescription)"
            }
            isLoading = false
        }
    }
    
    func postPuzzle() {
        guard isPuzzleFormValid else { return }
        
        isLoading = true
        Task {
            do {
                try await FirestoreService.postPuzzle(
                    question: puzzleQuestion
                )
                await MainActor.run {
                    puzzleQuestion = ""
                }
            } catch {
                errorMessage = "Rätsel-Post Fehler: \(error.localizedDescription)"
            }
            isLoading = false
        }
    }
    
    func getPuzzleQuestion(for puzzleId: String) -> String? {
        return puzzleQuestions[puzzleId]
    }
    
    func loadPuzzleAnswers() async {
        isLoading = true
        do {
            // Lade zuerst alle Fragen
            let questionsSnapshot = try await Firestore.firestore()
                .collection(FirebaseCollections.eventPuzzles)
                .getDocuments()
            
            puzzleQuestions = Dictionary(uniqueKeysWithValues: questionsSnapshot.documents.map {
                ($0.documentID, $0["question"] as? String ?? "")
            })
            
            // Dann lade die Antworten
            let snapshot = try await Firestore.firestore()
                .collection(FirebaseCollections.eventPuzzleAnswers)
                .getDocuments()
            
            puzzleAnswers = snapshot.documents.map { doc in
                PuzzleAnswer(
                    id: doc.documentID,
                    studentName: doc["studentName"] as? String ?? "",
                    puzzleId: doc["puzzleId"] as? String ?? "",
                    answer: doc["answer"] as? String ?? ""
                )
            }
        } catch {
            errorMessage = "Lade-Fehler: \(error.localizedDescription)"
        }
        isLoading = false
    }
    
    func loadNews() async {
        isLoadingNews = true
        do {
            postedNews = try await FirestoreService.fetchEventNews()
        } catch {
            errorMessage = "News-Lade-Fehler: \(error.localizedDescription)"
        }
        isLoadingNews = false
    }
    
    func triggerBeRealEvent() {
        isLoadingBeReal = true
        showBeRealSuccess = false
        
        Task {
            do {
                try await FirestoreService.triggerBeRealEvent()
                showBeRealSuccess = true
                // Nach 3 Sekunden Success-Message ausblenden
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    self.showBeRealSuccess = false
                }
            } catch {
                errorMessage = "Event-Fehler: \(error.localizedDescription)"
            }
            isLoadingBeReal = false
        }
    }
    
    func loadTasks() async {
        isLoadingTasks = true
        defer { isLoadingTasks = false }
        
        do {
            let snapshot = try await Firestore.firestore()
                .collection(FirebaseCollections.tasks)
                .order(by: "dueDate")
                .getDocuments()
            
            tasks = snapshot.documents.map { doc in
                EventAgendaItem(
                    id: doc.documentID,
                    title: doc["title"] as? String ?? "",
                    scheduledTime: (doc["dueDate"] as? Timestamp)?.dateValue() ?? Date(),
                    description: doc["description"] as? String ?? "",
                    location: doc["location"] as? String ?? "",
                    isCompleted: doc["isCompleted"] as? Bool ?? false,
                    type: EventType(rawValue: doc["type"] as? String ?? "") ?? .teaching,
                    isVisible: doc["isVisible"] as? Bool ?? true // Standardmäßig sichtbar
                )
            }
        } catch {
            errorMessage = "Fehler beim Laden der Tasks: \(error.localizedDescription)"
        }
    }
    
    func addTask(title: String, date: Date, type: EventType, location: String, description: String) async {
        do {
            try await Firestore.firestore()
                .collection(FirebaseCollections.tasks)
                .addDocument(data: [
                    "title": title,
                    "dueDate": Timestamp(date: date),
                    "type": type.rawValue,
                    "location": location,
                    "description": description,
                    "isCompleted": false,
                    "isVisible": true, // Standardmäßig sichtbar
                    "createdAt": FieldValue.serverTimestamp()
                ])
            await loadTasks()
        } catch {
            errorMessage = "Fehler beim Erstellen: \(error.localizedDescription)"
        }
    }
    
    func deleteTask(_ id: String) {
        Task {
            do {
                try await Firestore.firestore()
                    .collection(FirebaseCollections.tasks)
                    .document(id)
                    .delete()
                await loadTasks()
            } catch {
                errorMessage = "Fehler beim Löschen: \(error.localizedDescription)"
            }
        }
    }
    
    func toggleTaskVisibility(_ id: String) async {
        do {
            if let task = tasks.first(where: { $0.id == id }) {
                // Erstelle die Daten innerhalb des MainActor
                let data: [String: Any] = ["isVisible": !task.isVisible]
                
                // Führe die Firestore-Operation aus
                try await Firestore.firestore()
                    .collection(FirebaseCollections.tasks)
                    .document(id)
                    .updateData(data)
                
                await loadTasks()
            }
        } catch {
            errorMessage = "Fehler beim Ändern der Sichtbarkeit: \(error.localizedDescription)"
        }
    }
    
    func loadGroups() async {
        do {
            let snapshot = try await Firestore.firestore()
                .collection("groups")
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
    
    func addGroup(name: String) {
        Task {
            do {
                try await Firestore.firestore()
                    .collection("groups")
                    .addDocument(data: ["name": name])
                await loadGroups()
            } catch {
                errorMessage = "Fehler beim Erstellen der Gruppe: \(error.localizedDescription)"
            }
        }
    }
    
    func addMember(name: String, toGroupId groupId: String) {
        Task {
            do {
                try await FirestoreService.addMember(name: name, toGroupId: groupId)
                await loadGroups()
            } catch {
                errorMessage = "Fehler beim Hinzufügen des Mitglieds: \(error.localizedDescription)"
            }
        }
    }
    
    func updatePoints(groupId: String, memberId: String, change: Int) {
        Task {
            do {
                try await FirestoreService.updatePoints(groupId: groupId, memberId: memberId, change: change)
                await loadGroups()
            } catch {
                errorMessage = "Fehler beim Aktualisieren der Punkte: \(error.localizedDescription)"
            }
        }
    }
    
    func loadEventUsers() async {
        do {
            let snapshot = try await Firestore.firestore()
                .collection(FirebaseCollections.eventUsers)
                .getDocuments()
            
            eventUsers = snapshot.documents.map { doc in
                EventUser(
                    id: doc.documentID,
                    name: doc["name"] as? String ?? "",
                    joinedAt: (doc["joinedAt"] as? Timestamp)?.dateValue() ?? Date()
                )
            }
        } catch {
            errorMessage = "Fehler beim Laden der Teilnehmer"
        }
    }
    
    func loadAttendanceForTask(_ taskId: String) async {
        do {
            // Zuerst eventUsers laden
            await loadEventUsers()
            
            let attendanceSnapshot = try await Firestore.firestore()
                .collection(FirebaseCollections.attendance)
                .whereField("taskId", isEqualTo: taskId)
                .getDocuments()
            
            let presentUsers = attendanceSnapshot.documents.compactMap { doc in
                doc["userName"] as? String
            }
            
            // Alle registrierten User als Fehlend markieren
            let allUserNames = Set(eventUsers.map { $0.name })
            let presentSet = Set(presentUsers)
            let absentUsers = Array(allUserNames.subtracting(presentSet))
                .sorted() // Alphabetisch sortieren
            
            attendanceByTask[taskId] = AttendanceInfo(
                presentUsers: presentUsers.sorted(), // Auch anwesende sortieren
                absentUsers: absentUsers,
                totalUsers: allUserNames.count,
                presentCount: presentUsers.count
            )
        } catch {
            errorMessage = "Fehler beim Laden der Anwesenheit"
        }
    }
    
    func loadUserStats() async {
        do {
            await loadEventUsers()
            
            let snapshot = try await Firestore.firestore()
                .collection(FirebaseCollections.tasks)
                .getDocuments()
            
            let now = Date()
            // Nur vergangene Tasks berücksichtigen
            let pastTasks = snapshot.documents.map { doc -> EventAgendaItem in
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
            }.filter { $0.scheduledTime <= now } // Nur Events bis jetzt
            
            let attendanceSnapshot = try await Firestore.firestore()
                .collection(FirebaseCollections.attendance)
                .getDocuments()
            
            var attendanceByUser: [String: Set<String>] = [:]
            for doc in attendanceSnapshot.documents {
                let userName = doc["userName"] as? String ?? ""
                let taskId = doc["taskId"] as? String ?? ""
                attendanceByUser[userName, default: []].insert(taskId)
            }
            
            userStats = eventUsers.map { user in
                let attendedTaskIds = attendanceByUser[user.name] ?? []
                let missedTasks = pastTasks.filter { !attendedTaskIds.contains($0.id) }
                    .sorted { $0.scheduledTime > $1.scheduledTime } // Neueste verpasste zuerst
                
                return UserAttendanceStats(
                    name: user.name,
                    totalTasks: pastTasks.count,
                    attendedTasks: attendedTaskIds.intersection(pastTasks.map { $0.id }).count,
                    missedTasks: missedTasks
                )
            }
            .sorted { $0.attendancePercentage > $1.attendancePercentage }
            
        } catch {
            errorMessage = "Fehler beim Laden der Statistiken: \(error.localizedDescription)"
        }
    }
    
    func loadCurrentEventImages() async {
        isLoadingBeReals = true
        defer { isLoadingBeReals = false }
        
        do {
            // Zuerst aktive Session finden
            let eventSnapshot = try await Firestore.firestore()
                .collection(FirebaseCollections.berealEvents)
                .whereField("isActive", isEqualTo: true)
                .limit(to: 1)
                .getDocuments()
            
            // Aktuelle Event-ID setzen
            self.currentBeRealEventId = eventSnapshot.documents.first?.documentID
            
            // Dann Bilder laden
            let snapshot = try await Firestore.firestore()
                .collection(FirebaseCollections.eventImages)
                .whereField("eventId", isEqualTo: currentBeRealEventId ?? "")
                .getDocuments()
            
            // Rest der Funktion bleibt gleich
            dualImages = snapshot.documents.compactMap { doc in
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
            
        } catch {
            errorMessage = "Fehler beim Laden der BeReals: \(error.localizedDescription)"
        }
    }
    
    func deleteBeReal(_ id: String) async {
        do {
            // Lösche das Dokument
            try await Firestore.firestore()
                .collection(FirebaseCollections.eventImages)
                .document(id)
                .delete()
            
            // Aktualisiere die UI
            await loadCurrentEventImages()
        } catch {
            errorMessage = "Fehler beim Löschen: \(error.localizedDescription)"
        }
    }
}

// MARK: - Firebase Service
struct FirestoreService {
    static func postNews(title: String, content: String) async throws {
        // Add news to Firestore
        try await Firestore.firestore()
            .collection(FirebaseCollections.eventNews)
            .addDocument(data: [
                "title": title,
                "content": content,
                "timestamp": FieldValue.serverTimestamp()
            ])

        // Die Cloud Function sendEventNewsNotificationV2 wird automatisch getriggert
        // und sendet die Push-Benachrichtigungen an alle Event-User
    }
    
    static func postPuzzle(question: String) async throws {
        try await Firestore.firestore()
            .collection(FirebaseCollections.eventPuzzles)  // Geändert zu eventPuzzles
            .addDocument(data: [
                "question": question,
                "timestamp": FieldValue.serverTimestamp()
            ])
    }
    
    static func fetchPuzzleAnswers() async throws -> [PuzzleAnswer] {
        let snapshot = try await Firestore.firestore()
            .collection(FirebaseCollections.eventPuzzleAnswers)  // Geändert zu eventPuzzleAnswers
            .order(by: "timestamp", descending: true)  // Sortierung hinzugefügt
            .getDocuments()
        
        return snapshot.documents.map { doc in
            PuzzleAnswer(
                id: doc.documentID,
                studentName: doc["studentName"] as? String ?? "",
                puzzleId: doc["puzzleId"] as? String ?? "",
                answer: doc["answer"] as? String ?? ""
            )
        }
    }
    
    static func fetchEventNews() async throws -> [EventNewsPost] {
        let snapshot = try await Firestore.firestore()
            .collection(FirebaseCollections.eventNews)
            .order(by: "timestamp", descending: true)
            .getDocuments()
        
        return snapshot.documents.map { doc in
            EventNewsPost(  // Geändert zu EventNewsPost
                id: doc.documentID,
                title: doc["title"] as? String ?? "",
                content: doc["content"] as? String ?? "",
                timestamp: (doc["timestamp"] as? Timestamp)?.dateValue() ?? Date()
            )
        }
    }
    
    static func triggerBeRealEvent() async throws {
        let batch = Firestore.firestore().batch()
        
        // 1. Finde alte Sessions
        let oldSessions = try await Firestore.firestore()
            .collection(FirebaseCollections.berealEvents)
            .whereField("isActive", isEqualTo: true)
            .getDocuments()
        
        // 2. Alte Sessions deaktivieren und Bilder löschen
        for doc in oldSessions.documents {
            // Session deaktivieren
            batch.updateData(["isActive": false], forDocument: doc.reference)
            
            // Alle Bilder der Session finden und löschen
            let oldImages = try await Firestore.firestore()
                .collection(FirebaseCollections.eventImages)
                .whereField("eventId", isEqualTo: doc.documentID)
                .getDocuments()
            
            // Bilder in Storage und Firestore löschen
            for imageDoc in oldImages.documents {
                if let imageUrl = imageDoc["url"] as? String,
                   let url = URL(string: imageUrl) {
                    try await Storage.storage().reference(forURL: url.absoluteString).delete()
                }
                batch.deleteDocument(imageDoc.reference)
            }
        }
        
        // 3. Neue Session erstellen
        let newEventRef = Firestore.firestore()
            .collection(FirebaseCollections.berealEvents)
            .document()
        
        batch.setData([
            "timestamp": FieldValue.serverTimestamp(),
            "isActive": true,
            "participants": []
        ], forDocument: newEventRef)
        
        try await batch.commit()
    }
    
    static func fetchGroups() async throws -> [TeamGroup] { // Update return type
        let snapshot = try await Firestore.firestore()
            .collection(FirebaseCollections.groups)
            .getDocuments()
        
        var groups: [TeamGroup] = [] // Update type
        
        for doc in snapshot.documents {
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
            
            groups.append(TeamGroup(
                id: doc.documentID,
                name: doc["name"] as? String ?? "",
                members: members
            ))
        }
        
        return groups
    }
    
    static func addGroup(name: String) async throws {
        try await Firestore.firestore()
            .collection(FirebaseCollections.groups)
            .addDocument(data: [
                "name": name
            ])
    }
    
    static func addMember(name: String, toGroupId groupId: String) async throws {
        try await Firestore.firestore()
            .collection(FirebaseCollections.groups)
            .document(groupId)
            .collection("members")
            .addDocument(data: [
                "name": name,
                "points": 0
            ])
    }
    
    static func updatePoints(groupId: String, memberId: String, change: Int) async throws {
        let memberRef = Firestore.firestore()
            .collection(FirebaseCollections.groups)
            .document(groupId)
            .collection("members")
            .document(memberId)
        
        try await memberRef.updateData([
            "points": FieldValue.increment(Int64(change))
        ])
    }
}

// MARK: - Data Models
struct PuzzleAnswer: Identifiable {
    let id: String
    let studentName: String
    let puzzleId: String // Neu hinzugefügt
    let answer: String
}

// Remove EventNewsPost struct as it's now in shared Models.swift

// MARK: - Extensions
extension View {
    func handleLoadingAndErrors(viewModel: AdminDashboardViewModel) -> some View {
        self
            .overlay {
                if viewModel.isLoading {
                    ProgressView()
                }
            }
            .alert("Fehler", isPresented: .constant(viewModel.errorMessage != nil)) {
                Button("OK") { viewModel.errorMessage = nil }
                Button("Erneut versuchen") { Task { await viewModel.loadPuzzleAnswers() } }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
    }
}

extension Color {
    static let systemGroupedBackground = Color(.systemGroupedBackground)
}
#endif
