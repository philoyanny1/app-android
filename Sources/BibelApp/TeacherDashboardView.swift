#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore
import FirebaseAuth

struct TeacherDashboardView: View {
    @Binding var selectedClassItem: ClassInfo?
    let onLogout: () -> Void
    @State private var classes: [ClassInfo] = []
    @State private var errorMessage: String? = nil
    @State private var userRole: String? = nil
    @EnvironmentObject var userSession: UserSession
    @State private var showSchoolSelection = false
    @State private var availableSchools: [(id: String, name: String)] = []
    @State private var hasMultipleSchools: Bool = false
    @State private var isLoadingSchools: Bool = true
    @State private var showNews: Bool = true
    @State private var userName: String = "Lehrer"
    @State private var schoolName: String = "Schule"
    @State private var showErrorToast: Bool = false
    @State private var showLogoutConfirm = false
    // Neue State-Variable für Settings-Sheet
    @State private var showSettings = false
    
    var body: some View {
        NavigationView {
            ZStack {
                // Hintergrundfarbe
                Color(UIColor.systemBackground).ignoresSafeArea()
                
                // Wellenhintergrund oben
                VStack {
                    WaveShape()
                        .fill(LinearGradient(
                            gradient: Gradient(colors: [Color.brown.opacity(0.7), Color.brown.opacity(0.3)]),
                            startPoint: .top,
                            endPoint: .bottom
                        ))
                        .frame(height: 200)
                    
                    Spacer()
                }
                .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Modernes Header mit Benutzerinformationen und Logout
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center) {
                            // Profilkreis
                            ZStack {
                                Circle()
                                    .fill(LinearGradient(
                                        gradient: Gradient(colors: [Color.brown.opacity(0.7), Color.brown.opacity(0.9)]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ))
                                    .frame(width: 50, height: 50)
                                
                                Text(String(userName.prefix(1)))
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            
                            VStack(alignment: .leading, spacing: 4) {
                                // Willkommenstext mit Name
                                Text("Willkommen, \(userName)")
                                    .font(.title3)
                                    .fontWeight(.bold)
                                    .foregroundColor(.primary)
                                
                                // Schule mit Pfeilindikator bei mehreren Schulen
                                Button(action: {
                                    if hasMultipleSchools {
                                        showSchoolSelection = true
                                        checkForMultipleSchools()
                                    }
                                }) {
                                    HStack(spacing: 4) {
                                        Text(schoolName)
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                        
                                        if hasMultipleSchools {
                                            Image(systemName: "chevron.down")
                                                .font(.caption)
                                                .foregroundColor(.brown)
                                        }
                                    }
                                }
                                .disabled(!hasMultipleSchools)
                            }
                            
                            Spacer()
                            
                            // Rollenindikator (nur Admin wenn auch Admin-Rechte vorhanden)
                            if userRole == "admin" && userSession.isSchoolAdmin {
                                Text("Admin")
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(
                                        Capsule()
                                            .fill(Color.brown.opacity(0.2))
                                    )
                                    .foregroundColor(.brown)
                            }
                            
                            // Settings-Button statt Logout-Button
                            Button(action: {
                                showSettings = true
                            }) {
                                Image(systemName: "gearshape.fill")
                                    .font(.system(size: 18))
                                    .foregroundColor(.brown.opacity(0.7))
                                    .padding(8)
                                    .background(
                                        Circle()
                                            .fill(Color.brown.opacity(0.1))
                                    )
                            }
                            .sheet(isPresented: $showSettings) {
                                TeacherSettingsView(onLogout: onLogout)
                                    .environmentObject(userSession)
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 20)
                    .padding(.bottom, 15)
                    
                    // Segmentierter Reiter für News/Klassen
                    HStack(spacing: 0) {
                        ForEach(0..<2, id: \.self) { index in
                            Button(action: {
                                withAnimation(.spring()) {
                                    showNews = index == 0
                                }
                            }) {
                                Text(index == 0 ? "News" : "Klassen")
                                    .font(.system(size: 16, weight: showNews == (index == 0) ? .semibold : .regular))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(
                                        ZStack {
                                            if showNews == (index == 0) {
                                                Capsule()
                                                    .fill(Color.brown)
                                                    .matchedGeometryEffect(id: "SegmentHighlight", in: namespace)
                                            }
                                        }
                                    )
                                    .foregroundColor(showNews == (index == 0) ? .white : .primary)
                            }
                        }
                    }
                    .background(
                        Capsule()
                            .fill(Color(UIColor.secondarySystemBackground))
                    )
                    .clipShape(Capsule())
                    .padding(.horizontal, 20)
                    .padding(.bottom, 15)
                    
                    // Inhalt je nach Auswahl
                    if showNews {
                        NewsView(userRole: userRole ?? "teacher")
                            .padding(.horizontal)
                            .transition(.opacity.combined(with: .move(edge: .leading)))
                    } else {
                        // Klassen-Ansicht
                        ZStack {
                            if classes.isEmpty && errorMessage == nil {
                                VStack {
                                    ProgressView()
                                        .scaleEffect(1.2)
                                        .padding()
                                    
                                    Text("Klassen werden geladen...")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }
                            } else if let errorMessage = errorMessage {
                                VStack {
                                    Image(systemName: "exclamationmark.triangle")
                                        .font(.largeTitle)
                                        .foregroundColor(.orange)
                                        .padding()
                                    
                                    Text(errorMessage)
                                        .font(.headline)
                                        .multilineTextAlignment(.center)
                                        .foregroundColor(.secondary)
                                        .padding()
                                }
                                .padding()
                            } else if classes.isEmpty {
                                VStack(spacing: 20) {
                                    Image(systemName: "books.vertical")
                                        .font(.system(size: 50))
                                        .foregroundColor(.gray.opacity(0.6))
                                    
                                    Text("Noch keine Klassen vorhanden")
                                        .font(.headline)
                                        .foregroundColor(.gray)
                                    
                                    Text("Erstellen Sie eine neue Klasse mit dem + Button")
                                        .font(.subheadline)
                                        .foregroundColor(.gray)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal)
                                }
                                .padding()
                            } else {
                                ScrollView {
                                    LazyVStack(spacing: 15) {
                                        ForEach(classes) { classItem in
                                            NavigationLink(destination: ClassDetailView(classItem: classItem)) {
                                                // Verbesserte Klassen-Karte
                                                VStack(alignment: .leading, spacing: 12) {
                                                    HStack {
                                                        // Icon
                                                        ZStack {
                                                            Circle()
                                                                .fill(Color.brown.opacity(0.15))
                                                                .frame(width: 46, height: 46)
                                                            
                                                            Image(systemName: "book.closed")
                                                                .font(.system(size: 20))
                                                                .foregroundColor(.brown)
                                                        }
                                                        
                                                        VStack(alignment: .leading, spacing: 4) {
                                                            // Klassenname
                                                            Text(classItem.name)
                                                                .font(.headline)
                                                                .foregroundColor(.primary)
                                                            
                                                            // Lehrer-Info
                                                            HStack {
                                                                Image(systemName: "person.2")
                                                                    .font(.caption)
                                                                    .foregroundColor(.secondary)
                                                                
                                                                Text("\(classItem.teacherIds.count) Lehrer")
                                                                    .font(.caption)
                                                                    .foregroundColor(.secondary)
                                                            }
                                                        }
                                                        
                                                        Spacer()
                                                        
                                                        // Pfeil
                                                        Image(systemName: "chevron.right")
                                                            .font(.system(size: 14, weight: .medium))
                                                            .foregroundColor(.gray.opacity(0.7))
                                                    }
                                                }
                                                .padding()
                                                .background(
                                                    RoundedRectangle(cornerRadius: 15)
                                                        .fill(Color(UIColor.secondarySystemBackground))
                                                        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
                                                )
                                            }
                                            .buttonStyle(PlainButtonStyle())
                                            .padding(.horizontal)
                                        }
                                    }
                                    .padding(.vertical)
                                    .padding(.bottom, 60) // Platz für den FAB
                                }
                            }
                        }
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                    }
                    
                    Spacer()
                }
                
                
                // Error Toast
                if showErrorToast, let errorMessage = errorMessage {
                    VStack {
                        Spacer()
                        
                        HStack(spacing: 12) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.system(size: 20))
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
                }
            }
            .onAppear {
                fetchUserName()
                fetchSchoolName()
                fetchUserRole()
                checkForMultipleSchools()
                
                if let teacherID = Auth.auth().currentUser?.uid {
                    WeeklyNotificationManager.shared.scheduleWeeklyNotifications(for: teacherID)
                } else {
                    print("Fehler: Kein Lehrer angemeldet.")
                }
            }
            .onChange(of: errorMessage) { newValue in
                withAnimation {
                    showErrorToast = newValue != nil
                }
                
                if newValue != nil {
                    // Auto-hide after 3 seconds
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        withAnimation {
                            showErrorToast = false
                        }
                    }
                }
            }
            .navigationBarHidden(true)
            .alert(isPresented: $showLogoutConfirm) {
                Alert(
                    title: Text("Ausloggen"),
                    message: Text("Möchten Sie sich wirklich abmelden?"),
                    primaryButton: .destructive(Text("Ausloggen")) {
                        onLogout()
                    },
                    secondaryButton: .cancel(Text("Abbrechen"))
                )
            }
        }
        .sheet(isPresented: $showSchoolSelection) {
            SchoolSelectionView(schools: availableSchools.map { $0.name }) { selectedSchoolName in
                if let selectedSchool = availableSchools.first(where: { $0.name == selectedSchoolName }) {
                    // Setze die Schul-ID
                    userSession.setSchoolID(selectedSchool.id)
                    
                    // Setze den Schulnamen SOFORT, ohne auf Firestore zu warten
                    self.schoolName = selectedSchool.name
                    
                    // WICHTIG: Sheet explizit schließen
                    self.showSchoolSelection = false
                    
                    // Hintergrundaktualisierung
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        fetchSchoolName()
                        fetchUserRole()
                    }
                }
            }
        }
    }
    
    // Neue Methode zum Abrufen des Benutzernamens
    private func fetchUserName() {
        guard let userId = Auth.auth().currentUser?.uid else { return }
        
        let db = Firestore.firestore()
        db.collection("users").document(userId).getDocument { document, error in
            if let data = document?.data(), let name = data["name"] as? String {
                self.userName = name
            }
        }
    }
    
    // Neue Methode zum Abrufen des Schulnamens
    private func fetchSchoolName() {
        guard let schoolID = userSession.schoolID else { return }
        
        let db = Firestore.firestore()
        db.collection("schools").document(schoolID).getDocument { document, error in
            if let data = document?.data(), let name = data["name"] as? String {
                self.schoolName = name
            }
        }
    }
    
    // Prüfen, ob der Benutzer mehreren Schulen zugeordnet ist
    private func checkForMultipleSchools() {
        guard let userId = Auth.auth().currentUser?.uid else {
            self.errorMessage = "Benutzer nicht eingeloggt."
            return
        }

        let db = Firestore.firestore()
        db.collection("users").document(userId).getDocument { document, error in
            DispatchQueue.main.async {
                self.isLoadingSchools = false
            }
            
            if let error = error {
                self.errorMessage = "Fehler beim Abrufen der Schulen: \(error.localizedDescription)"
                return
            }

            guard let schoolIDs = document?.data()?["schoolIDs"] as? [String] else {
                self.errorMessage = "Keine Schulen gefunden."
                return
            }

            DispatchQueue.main.async {
                self.hasMultipleSchools = schoolIDs.count > 1
                self.fetchAvailableSchools(schoolIDs: schoolIDs) // Schulen für Auswahl laden
            }
        }
    }

    // Schulen basierend auf den IDs abrufen
    private func fetchAvailableSchools(schoolIDs: [String]) {
        let db = Firestore.firestore()
        let dispatchGroup = DispatchGroup()
        var schools: [(id: String, name: String)] = []

        for schoolID in schoolIDs {
            dispatchGroup.enter()
            db.collection("schools").document(schoolID).getDocument { schoolDoc, error in
                if let schoolData = schoolDoc?.data(), let schoolName = schoolData["name"] as? String {
                    schools.append((id: schoolID, name: schoolName))
                } else {
                    print("Fehler beim Abrufen der Schul-Dokumente: \(error?.localizedDescription ?? "Unbekannt")")
                }
                dispatchGroup.leave()
            }
        }

        dispatchGroup.notify(queue: .main) {
            self.availableSchools = schools
            if schools.isEmpty {
                self.errorMessage = "Keine verfügbaren Schulen gefunden."
            }
        }
    }

    // Benutzerrolle abrufen
    private func fetchUserRole() {
        guard let userId = Auth.auth().currentUser?.uid else {
            errorMessage = "Benutzer nicht eingeloggt."
            return
        }

        let db = Firestore.firestore()
        db.collection("users").document(userId).getDocument { document, error in
            if let error = error {
                self.errorMessage = "Fehler beim Abrufen der Benutzerrolle: \(error.localizedDescription)"
            } else if let data = document?.data(), let role = data["role"] as? String {
                self.userRole = role
                self.fetchClasses(for: role, userId: userId) // Klassen basierend auf der Rolle abrufen
            } else {
                self.errorMessage = "Benutzerrolle konnte nicht abgerufen werden."
            }
        }
    }

    // Klassen abrufen
    private func fetchClasses(for role: String, userId: String) {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Fehler: Keine Schul-ID in der Session verfügbar."
            return
        }

        let db = Firestore.firestore()

        if role == "admin" {
            db.collection("classes")
                .whereField("schoolID", isEqualTo: schoolID)
                .getDocuments { snapshot, error in
                    if let error = error {
                        errorMessage = "Fehler beim Laden der Klassen: \(error.localizedDescription)"
                    } else {
                        self.classes = snapshot?.documents.compactMap { doc -> ClassInfo? in
                            let data = doc.data()
                            return ClassInfo(
                                id: doc.documentID,
                                name: data["name"] as? String ?? "Unbenannte Klasse",
                                teacherIds: data["teacherIds"] as? [String] ?? [],
                                schoolID: schoolID
                            )
                        } ?? []
                        errorMessage = nil
                    }
                }
        } else if role == "teacher" {
            db.collection("classes")
                .whereField("schoolID", isEqualTo: schoolID)
                .whereField("teacherIds", arrayContains: userId)
                .getDocuments { snapshot, error in
                    if let error = error {
                        errorMessage = "Fehler beim Laden der Klassen: \(error.localizedDescription)"
                    } else {
                        self.classes = snapshot?.documents.compactMap { doc -> ClassInfo? in
                            let data = doc.data()
                            return ClassInfo(
                                id: doc.documentID,
                                name: data["name"] as? String ?? "Unbenannte Klasse",
                                teacherIds: data["teacherIds"] as? [String] ?? [],
                                schoolID: schoolID
                            )
                        } ?? []
                        errorMessage = nil
                    }
                }
        }
    }
    
    @Namespace private var namespace
}

// Definition der Wellenform
struct WaveShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: rect.width, y: 0))
        path.addLine(to: CGPoint(x: rect.width, y: rect.height * 0.5))
        
        // Wellenform
        path.addCurve(
            to: CGPoint(x: 0, y: rect.height * 0.8),
            control1: CGPoint(x: rect.width * 0.75, y: rect.height * 0.7),
            control2: CGPoint(x: rect.width * 0.25, y: rect.height * 0.9)
        )
        
        path.addLine(to: CGPoint(x: 0, y: 0))
        return path
    }
}
#endif
