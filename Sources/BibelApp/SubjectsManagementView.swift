#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore

struct SubjectsManagementView: View {
    @EnvironmentObject var userSession: UserSession
    @State private var subjects: [String] = []
    @State private var newSubjectName = ""
    @State private var errorMessage: String? = nil
    @State private var isLoading = false
    @State private var showSuccessToast = false
    @State private var successMessage = ""
    @State private var subjectToDelete: String? = nil
    @State private var showDeleteAlert = false
    @FocusState private var isTextFieldFocused: Bool
    
    // Farbschema
    let primaryColor = Color.blue
    let backgroundColor = Color(UIColor.systemBackground)
    let cardColor = Color(UIColor.secondarySystemBackground)
    
    var body: some View {
        ZStack {
            backgroundColor.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header mit Suchfeld
                VStack(spacing: 16) {
                    Text("Fächer verwalten")
                        .font(.system(size: 28, weight: .bold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                    
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(primaryColor)
                            .font(.system(size: 22))
                        
                        TextField("Neues Fach hinzufügen", text: $newSubjectName)
                            .focused($isTextFieldFocused)
                            .font(.system(size: 16))
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(cardColor)
                            )
                            .submitLabel(.done)
                            .onSubmit {
                                if !newSubjectName.isEmpty {
                                    addSubject()
                                }
                            }
                        
                        Button(action: {
                            if !newSubjectName.isEmpty {
                                addSubject()
                            }
                        }) {
                            Image(systemName: "arrow.right.circle.fill")
                                .font(.system(size: 24))
                                .foregroundColor(newSubjectName.isEmpty ? .gray.opacity(0.5) : primaryColor)
                        }
                        .disabled(newSubjectName.isEmpty)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 16)
                
                // Trennlinie
                Rectangle()
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 1)
                    .padding(.horizontal)
                
                if isLoading {
                    Spacer()
                    ProgressView()
                        .scaleEffect(1.5)
                        .padding()
                    Spacer()
                } else if subjects.isEmpty {
                    // Leerer Zustand
                    Spacer()
                    VStack(spacing: 20) {
                        Image(systemName: "book.closed")
                            .font(.system(size: 60))
                            .foregroundColor(.gray.opacity(0.6))
                        
                        Text("Noch keine Fächer vorhanden")
                            .font(.headline)
                            .foregroundColor(.gray)
                        
                        Text("Fügen Sie oben ein neues Fach hinzu")
                            .font(.subheadline)
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                    Spacer()
                } else {
                    // Fächerliste
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(subjects, id: \.self) { subject in
                                SubjectCard(subject: subject, onDelete: {
                                    subjectToDelete = subject
                                    showDeleteAlert = true
                                })
                                .transition(.opacity.combined(with: .move(edge: .leading)))
                            }
                        }
                        .padding()
                        .animation(.spring(), value: subjects)
                    }
                }
            }
            
            // Error oder Success Toast
            VStack {
                Spacer()
                
                if let errorMessage = errorMessage {
                    ToastView(message: errorMessage, isError: true, onDismiss: {
                        self.errorMessage = nil
                    })
                    .transition(.move(edge: .bottom))
                }
                
                if showSuccessToast {
                    ToastView(message: successMessage, isError: false, onDismiss: {
                        self.showSuccessToast = false
                    })
                    .transition(.move(edge: .bottom))
                }
            }
            .animation(.spring(), value: errorMessage != nil)
            .animation(.spring(), value: showSuccessToast)
        }
        .onAppear {
            fetchSubjects()
        }
        .alert("Fach löschen", isPresented: $showDeleteAlert) {
            Button("Abbrechen", role: .cancel) {}
            Button("Löschen", role: .destructive) {
                if let subjectToDelete = subjectToDelete,
                   let index = subjects.firstIndex(of: subjectToDelete) {
                    deleteSubject(at: IndexSet(integer: index))
                }
            }
        } message: {
            Text("Möchten Sie das Fach '\(subjectToDelete ?? "")' wirklich löschen?")
        }
    }
    
    private func fetchSubjects() {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Schul-ID fehlt."
            return
        }
        
        isLoading = true
        let db = Firestore.firestore()
        db.collection("settings")
            .document(schoolID)
            .getDocument { document, error in
                isLoading = false
                if let error = error {
                    errorMessage = "Fehler beim Abrufen der Fächer: \(error.localizedDescription)"
                } else if let data = document?.data(), let fetchedSubjects = data["subjects"] as? [String] {
                    withAnimation {
                        self.subjects = fetchedSubjects.sorted()
                    }
                } else {
                    self.subjects = []
                }
            }
    }
    
    private func addSubject() {
        guard let schoolID = userSession.schoolID, !newSubjectName.isEmpty else {
            errorMessage = "Fachname fehlt."
            return
        }
        
        // Prüfen, ob das Fach bereits existiert
        if subjects.contains(where: { $0.lowercased() == newSubjectName.lowercased() }) {
            errorMessage = "Dieses Fach existiert bereits."
            return
        }
        
        isLoading = true
        let db = Firestore.firestore()
        let docRef = db.collection("settings").document(schoolID)
        
        docRef.getDocument { document, error in
            if let error = error {
                isLoading = false
                errorMessage = "Fehler beim Überprüfen des Dokuments: \(error.localizedDescription)"
                return
            }
            
            if document?.exists == true {
                docRef.updateData([
                    "subjects": FieldValue.arrayUnion([self.newSubjectName])
                ]) { error in
                    isLoading = false
                    if let error = error {
                        errorMessage = "Fehler beim Hinzufügen des Fachs: \(error.localizedDescription)"
                    } else {
                        withAnimation {
                            self.subjects.append(self.newSubjectName)
                            self.subjects.sort()
                        }
                        successMessage = "Fach erfolgreich hinzugefügt"
                        showSuccessToast = true
                        isTextFieldFocused = false
                        newSubjectName = ""
                        
                        // Toast nach 2 Sekunden ausblenden
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                            withAnimation {
                                showSuccessToast = false
                            }
                        }
                    }
                }
            } else {
                docRef.setData([
                    "subjects": [self.newSubjectName]
                ]) { error in
                    isLoading = false
                    if let error = error {
                        errorMessage = "Fehler beim Erstellen des Dokuments: \(error.localizedDescription)"
                    } else {
                        withAnimation {
                            self.subjects.append(self.newSubjectName)
                        }
                        successMessage = "Fach erfolgreich hinzugefügt"
                        showSuccessToast = true
                        isTextFieldFocused = false
                        newSubjectName = ""
                        
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                            withAnimation {
                                showSuccessToast = false
                            }
                        }
                    }
                }
            }
        }
    }
    
    private func deleteSubject(at offsets: IndexSet) {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Schul-ID fehlt."
            return
        }
        
        let db = Firestore.firestore()
        
        // Extrahiere die zu löschenden Fächer
        let subjectsToDelete = offsets.map { subjects[$0] }
        
        isLoading = true
        db.collection("settings")
            .document(schoolID)
            .updateData([
                "subjects": FieldValue.arrayRemove(subjectsToDelete)
            ]) { error in
                isLoading = false
                if let error = error {
                    errorMessage = "Fehler beim Löschen des Fachs: \(error.localizedDescription)"
                } else {
                    withAnimation {
                        offsets.forEach { subjects.remove(at: $0) }
                    }
                    successMessage = "Fach erfolgreich gelöscht"
                    showSuccessToast = true
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        withAnimation {
                            showSuccessToast = false
                        }
                    }
                }
            }
    }
}

// Fachkarte Komponente
struct SubjectCard: View {
    let subject: String
    let onDelete: () -> Void
    
    var body: some View {
        HStack {
            Image(systemName: "book.fill")
                .foregroundColor(.blue)
                .font(.system(size: 20))
                .frame(width: 30)
            
            Text(subject)
                .font(.system(size: 16, weight: .medium))
            
            Spacer()
            
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .foregroundColor(.red.opacity(0.8))
                    .font(.system(size: 18))
            }
            .buttonStyle(BorderlessButtonStyle())
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(UIColor.secondarySystemBackground))
                .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
        )
    }
}

// Toast-Komponente für Meldungen
struct ToastView: View {
    let message: String
    let isError: Bool
    let onDismiss: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .foregroundColor(isError ? .red : .green)
                .font(.system(size: 20))
            
            Text(message)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.primary)
            
            Spacer()
            
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .foregroundColor(.gray)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(UIColor.systemBackground))
                .shadow(color: Color.black.opacity(0.1), radius: 5, x: 0, y: 2)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 30)
    }
}
#endif
