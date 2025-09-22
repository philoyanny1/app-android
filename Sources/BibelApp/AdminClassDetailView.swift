#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore
import Foundation
import PDFKit
import FirebaseStorage

struct AdminClassDetailView: View {
    let classItem: ClassInfo
    @State private var lessons: [Lesson] = []
    @State private var students: [ClassStudent] = []
    @State private var pdfLinks: [PDFLink] = []
    @State private var newStudentName: String = ""
    @State private var errorMessage: String? = nil
    @State private var showDeleteStudentConfirm: Bool = false
    @State private var showDeleteLessonConfirm: Bool = false
    @State private var itemToDelete: String? = nil
    @State private var isLoading: Bool = true
    @State private var showSuccessToast: Bool = false
    @State private var toastMessage: String = ""
    @State private var selectedSegment = 0
    @State private var refreshTrigger: Bool = false
    @Environment(\.colorScheme) private var colorScheme: ColorScheme
    @EnvironmentObject var userSession: UserSession
    
    var body: some View {
        ZStack {
            // Hintergrund
            Color(UIColor.systemGroupedBackground)
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header
                ClassHeaderView()
                    .padding(.bottom, 8)
                
                // Segment Control
                CustomSegmentedControl()
                    .padding(.horizontal)
                    .padding(.bottom, 16)
                
                // Content based on segment
                if isLoading {
                    LoadingView()
                } else if selectedSegment == 0 {
                    LessonsView()
                } else {
                    StudentsView()
                }
            }
            
            // Success Toast
            if showSuccessToast {
                VStack {
                    Spacer()
                    
                    Text(toastMessage)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            Capsule()
                                .fill(Color.green.opacity(0.9))
                                .shadow(color: Color.black.opacity(0.1), radius: 5, x: 0, y: 2)
                        )
                        .padding(.bottom, 20)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.spring(), value: showSuccessToast)
                .zIndex(1)
            }
            
            // Error Message
            if let errorMessage = errorMessage {
                VStack {
                    Spacer()
                    
                    HStack {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundColor(.white)
                        
                        Text(errorMessage)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundColor(.white)
                        
                        Spacer()
                        
                        Button(action: {
                            withAnimation {
                                self.errorMessage = nil
                            }
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white.opacity(0.8))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color.red.opacity(0.9))
                            .shadow(color: Color.black.opacity(0.1), radius: 5, x: 0, y: 2)
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, showSuccessToast ? 70 : 20)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.spring(), value: errorMessage != nil)
                .zIndex(2)
            }
        }
        .navigationTitle("Klassendetails")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            loadClassDetails()
        }
        .alert(isPresented: $showDeleteStudentConfirm) {
            Alert(
                title: Text("Schüler löschen"),
                message: Text("Möchten Sie den Schüler wirklich löschen?"),
                primaryButton: Alert.Button.destructive(Text("Löschen")) {
                    if let studentId = itemToDelete {
                        deleteStudentById(studentId)
                    }
                },
                secondaryButton: Alert.Button.cancel()
            )
        }
        .alert(isPresented: $showDeleteLessonConfirm) {
            Alert(
                title: Text("Einheit löschen"),
                message: Text("Möchten Sie diese Unterrichtseinheit wirklich löschen?"),
                primaryButton: Alert.Button.destructive(Text("Löschen")) {
                    if let lessonId = itemToDelete {
                        deleteLessonById(lessonId)
                    }
                },
                secondaryButton: Alert.Button.cancel()
            )
        }
    }
    
    // MARK: - Components
    
    @ViewBuilder
    private func ClassHeaderView() -> some View {
        VStack(spacing: 8) {
            // Class icon and name
            HStack(spacing: 15) {
                // Icon
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            gradient: Gradient(colors: [Color.brown.opacity(0.7), Color.brown.opacity(0.9)]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 56, height: 56)
                        .shadow(color: Color.brown.opacity(0.3), radius: 3, x: 0, y: 2)
                    
                    Image(systemName: "graduationcap.fill")
                        .font(.system(size: 24))
                        .foregroundColor(.white)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(classItem.name)
                        .font(.title2)
                        .fontWeight(.bold)
                    
                    Text("\(students.count) Schüler · \(lessons.count) Einheiten")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
            }
            .padding(.horizontal)
            .padding(.top, 8)
        }
    }
    
    @ViewBuilder
    private func CustomSegmentedControl() -> some View {
        HStack(spacing: 0) {
            ForEach(0..<2) { index in
                Button(action: {
                    withAnimation(.spring()) {
                        selectedSegment = index
                    }
                }) {
                    Text(index == 0 ? "Einheiten" : "Schüler")
                        .font(.system(size: 15, weight: selectedSegment == index ? .semibold : .regular))
                        .foregroundColor(selectedSegment == index ? .white : .primary)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(
                            ZStack {
                                if selectedSegment == index {
                                    Capsule()
                                        .fill(Color.brown)
                                        .matchedGeometryEffect(id: "SegmentBackground", in: namespace)
                                }
                            }
                        )
                }
            }
        }
        .padding(3)
        .background(
            Capsule()
                .fill(Color(UIColor.secondarySystemBackground))
        )
        .clipShape(Capsule())
    }
    
    @ViewBuilder
    private func LoadingView() -> some View {
        VStack {
            Spacer()
            ProgressView()
                .scaleEffect(1.5)
                .padding()
            Text("Daten werden geladen...")
                .font(.subheadline)
                .foregroundColor(.secondary)
            Spacer()
        }
    }
    
    @ViewBuilder
    private func LessonsView() -> some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                if lessons.isEmpty {
                    EmptyStateView(
                        icon: "book.closed",
                        title: "Keine Einheiten",
                        description: "Fügen Sie Unterrichtseinheiten für diese Klasse hinzu"
                    )
                    .padding(.top, 40)
                } else {
                    ForEach(lessons) { lesson in
                        LessonCard(lesson: lesson)
                    }
                    .padding(.horizontal)
                }
                
                Spacer(minLength: 80)
            }
            .padding(.top)
        }
        .refreshable {
            await refreshData()
        }
    }
    
    @ViewBuilder
    private func LessonCard(lesson: Lesson) -> some View {
        NavigationLink(destination: LessonDetailView(lesson: lesson, classId: classItem.id)) {
            HStack(spacing: 16) {
                // Date circle
                VStack {
                    Text(formatDateDay(lesson.date))
                        .font(.system(size: 18, weight: .bold))
                    Text(formatDateMonth(lesson.date))
                        .font(.caption)
                        .fontWeight(.medium)
                }
                .foregroundColor(.white)
                .frame(width: 50, height: 50)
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
                
                VStack(alignment: .leading, spacing: 3) {
                    Text(lesson.topic)
                        .font(.headline)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text(formatDate(lesson.date))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                // Delete button
                Button(action: {
                    itemToDelete = lesson.id
                    showDeleteLessonConfirm = true
                }) {
                    Image(systemName: "trash")
                        .font(.system(size: 14))
                        .foregroundColor(.red.opacity(0.7))
                        .padding(8)
                        .background(
                            Circle()
                                .fill(Color.red.opacity(0.1))
                        )
                }
                .buttonStyle(BorderlessButtonStyle())
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(colorScheme == .dark ? Color(UIColor.secondarySystemBackground) : .white)
                    .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    @ViewBuilder
    private func StudentsView() -> some View {
        VStack(spacing: 16) {
            // Add new student card
            AddStudentCard()
                .padding(.horizontal)
            
            // Student list
            ScrollView {
                LazyVStack(spacing: 12) {
                    if students.isEmpty {
                        EmptyStateView(
                            icon: "person.slash",
                            title: "Keine Schüler",
                            description: "Fügen Sie Schüler zu dieser Klasse hinzu"
                        )
                        .padding(.top, 40)
                    } else {
                        ForEach(students, id: \.id) { student in
                            StudentCard(student: student)
                        }
                        .padding(.horizontal)
                    }
                    
                    Spacer(minLength: 80)
                }
                .padding(.top, 8)
            }
            .refreshable {
                await refreshData()
            }
        }
    }
    
    @ViewBuilder
    private func AddStudentCard() -> some View {
        VStack(spacing: 16) {
            HStack {
                Text("Neuen Schüler hinzufügen")
                    .font(.headline)
                    .foregroundColor(.primary)
                
                Spacer()
            }
            
            HStack {
                TextField("Name des Schülers", text: $newStudentName)
                    .font(.system(size: 16))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(colorScheme == .dark ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.secondarySystemBackground))
                    )
                
                Button(action: addStudent) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .padding(12)
                        .background(
                            Circle()
                                .fill(newStudentName.isEmpty ? Color.gray : Color.brown)
                        )
                }
                .disabled(newStudentName.isEmpty)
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
    private func StudentCard(student: ClassStudent) -> some View {
        HStack {
            // Student avatar
            ZStack {
                Circle()
                    .fill(Color.brown.opacity(0.15))
                    .frame(width: 40, height: 40)
                
                Text(String(student.name.prefix(1).uppercased()))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.brown)
            }
            
            // Student name
            Text(student.name)
                .font(.system(size: 16))
                .foregroundColor(.primary)
            
            Spacer()
            
            // Delete button
            Button(action: {
                itemToDelete = student.id
                showDeleteStudentConfirm = true
            }) {
                Image(systemName: "trash")
                    .font(.system(size: 14))
                    .foregroundColor(.red.opacity(0.7))
                    .padding(8)
                    .background(
                        Circle()
                            .fill(Color.red.opacity(0.1))
                    )
            }
            .buttonStyle(BorderlessButtonStyle())
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(colorScheme == .dark ? Color(UIColor.secondarySystemBackground) : .white)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        )
    }
    
    @ViewBuilder
    private func EmptyStateView(icon: String, title: String, description: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 40))
                .foregroundColor(.gray.opacity(0.6))
            
            Text(title)
                .font(.headline)
                .foregroundColor(.gray)
            
            Text(description)
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
    
    // MARK: - Helpers
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
    
    private func formatDateDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd"
        return formatter.string(from: date)
    }
    
    private func formatDateMonth(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM"
        return formatter.string(from: date)
    }
    
    private func refreshData() async {
        return await withCheckedContinuation { continuation in
            isLoading = true
            loadClassDetails()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                continuation.resume()
            }
        }
    }
    
    private func showToast(message: String) {
        self.toastMessage = message
        withAnimation {
            self.showSuccessToast = true
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            withAnimation {
                self.showSuccessToast = false
            }
        }
    }
    
    // MARK: - Data Operations
    
    private func loadClassDetails() {
        let group = DispatchGroup()
        
        group.enter()
        fetchLessons {
            group.leave()
        }
        
        group.enter()
        fetchStudents {
            group.leave()
        }
        
        group.notify(queue: DispatchQueue.main) {
            self.isLoading = false
        }
    }
    
    private func fetchLessons(completion: @escaping () -> Void) {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Fehler: Keine Schul-ID verfügbar."
            completion()
            return
        }
        
        let db = Firestore.firestore()
        db.collection("classes")
            .document(classItem.id)
            .collection("lessons")
            .order(by: "date", descending: true)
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
                completion()
            }
    }
    
    private func fetchStudents(completion: @escaping () -> Void) {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Fehler: Keine Schul-ID verfügbar."
            completion()
            return
        }
        
        let db = Firestore.firestore()
        db.collection("classes")
            .document(classItem.id)
            .collection("students")
            .order(by: "name")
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
                    errorMessage = nil
                }
                completion()
            }
    }
    
    private func addStudent() {
        guard !newStudentName.isEmpty else {
            errorMessage = "Name des Schülers darf nicht leer sein."
            return
        }
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Fehler: Keine Schul-ID verfügbar."
            return
        }
        
        let newStudentId = UUID().uuidString
        let newStudent = ClassStudent(id: newStudentId, name: newStudentName, schoolID: schoolID)
        let db = Firestore.firestore()
        
        db.collection("classes")
            .document(classItem.id)
            .collection("students")
            .document(newStudentId)
            .setData([
                "name": newStudent.name,
                "classId": classItem.id,
                "schoolID": schoolID
            ]) { error in
                if let error = error {
                    errorMessage = "Fehler beim Hinzufügen des Schülers: \(error.localizedDescription)"
                } else {
                    students.append(newStudent)
                    showToast(message: "Schüler \(newStudentName) hinzugefügt")
                    newStudentName = ""
                    errorMessage = nil
                }
            }
    }
    
    private func deleteStudentById(_ studentId: String) {
        guard let studentIndex = students.firstIndex(where: { $0.id == studentId }) else { return }
        let studentToDelete = students[studentIndex]
        
        let db = Firestore.firestore()
        db.collection("classes")
            .document(classItem.id)
            .collection("students")
            .document(studentId)
            .delete { error in
                if let error = error {
                    self.errorMessage = "Fehler beim Löschen des Schülers: \(error.localizedDescription)"
                } else {
                    students.remove(at: studentIndex)
                    showToast(message: "Schüler \(studentToDelete.name) gelöscht")
                }
            }
    }
    
    private func deleteLessonById(_ lessonId: String) {
        guard let lessonIndex = lessons.firstIndex(where: { $0.id == lessonId }) else { return }
        let lessonToDelete = lessons[lessonIndex]
        
        let db = Firestore.firestore()
        db.collection("classes")
            .document(classItem.id)
            .collection("lessons")
            .document(lessonId)
            .delete { error in
                if let error = error {
                    self.errorMessage = "Fehler beim Löschen der Einheit: \(error.localizedDescription)"
                } else {
                    lessons.remove(at: lessonIndex)
                    showToast(message: "Einheit gelöscht")
                }
            }
    }
    
    @Namespace private var namespace: Namespace.ID
}
#endif
