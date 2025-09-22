#if canImport(SwiftUI)
import SwiftUI
import FirebaseAuth
import FirebaseFirestore
import FirebaseMessaging

// Error item for alert displays
struct ErrorItem: Identifiable {
    let id = UUID()
    let message: String
}

// Simple struct to hold school info inside LoginView
struct SchoolInfo: Identifiable, Hashable {
    let id: String
    let name: String
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
    
    static func == (lhs: SchoolInfo, rhs: SchoolInfo) -> Bool {
        return lhs.id == rhs.id
    }
}

struct SchoolSelectionView: View {
    let schools: [String]
    var onSelect: (String) -> Void
    @Environment(\.presentationMode) var presentationMode
    @State private var animateBackground = false
    @State private var animateContent = false
    
    // Farben passend zur LoginView
    private let accentColor = Color.brown
    
    var body: some View {
        NavigationView {
            ZStack {
                // Dunklerer Hintergrund mit weniger Weiß
                backgroundGradient
                    .edgesIgnoringSafeArea(.all)
                
                VStack(spacing: 20) {
                    // Header mit verbessertem Kontrast
                    VStack(spacing: 10) {
                        Text("Wähle deine Schule")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .shadow(color: Color.black.opacity(0.2), radius: 2, x: 0, y: 1)
                        
                        Text("Mit welcher Schule möchtest du dich verbinden?")
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.9))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                    .padding(.top, 25)
                    .padding(.bottom, 5)
                    
                    // Schulen-Liste
                    ScrollView {
                        LazyVStack(spacing: 14) {
                            // Hier verwenden wir explizit den Index, um sicherzustellen,
                            // dass die richtige Schule ausgewählt wird
                            ForEach(0..<schools.count, id: \.self) { index in
                                let schoolID = schools[index]
                                
                                Button(action: {
                                    hapticFeedback(.light)
                                    // Hier direkt die schoolID aus dem Array verwenden
                                    onSelect(schoolID)
                                }) {
                                    HStack {
                                        Text(schoolID)
                                            .font(.headline)
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        
                                        Spacer()
                                        
                                        Image(systemName: "chevron.right")
                                            .foregroundColor(.white.opacity(0.7))
                                    }
                                    .padding(.vertical, 14)
                                    .padding(.horizontal, 16)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(Color.black.opacity(0.3)) // Dunklerer Hintergrund
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 14)
                                                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
                                            )
                                            .shadow(color: Color.black.opacity(0.15), radius: 6, x: 0, y: 3)
                                    )
                                }
                                .buttonStyle(PlainButtonStyle()) // Einfacher Stil ohne Animationen
                                .padding(.horizontal)
                            }
                        }
                        .padding(.bottom, 20)
                    }
                }
                .padding(.horizontal)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        hapticFeedback(.medium)
                        presentationMode.wrappedValue.dismiss()
                    }) {
                        Text("Abbrechen")
                            .foregroundColor(.white)
                            .fontWeight(.medium)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(Color.black.opacity(0.3))
                                    .overlay(
                                        Capsule()
                                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                                    )
                            )
                    }
                }
            }
            .onAppear {
                // Hintergrundanimation starten
                withAnimation(.linear(duration: 20).repeatForever(autoreverses: true)) {
                    animateBackground = true
                }
            }
        }
    }
    
    // Verbesserter Hintergrund mit weniger Weiß
    var backgroundGradient: some View {
        ZStack {
            // Basis-Gradient (mehr Braun, weniger Weiß)
            LinearGradient(
                gradient: Gradient(colors: [
                    accentColor.opacity(0.8),  // Oben jetzt dunkler (mehr Braun)
                    accentColor.opacity(0.9)   // Unten weiterhin dunkel
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
            
            // Animierte Kreise für Tiefe
            ForEach(0..<3) { i in
                Circle()
                    .fill(
                        RadialGradient(
                            gradient: Gradient(colors: [
                                accentColor.opacity(0.3),
                                Color.clear
                            ]),
                            center: .center,
                            startRadius: 1,
                            endRadius: 250
                        )
                    )
                    .frame(width: 250 + CGFloat(i * 80), height: 250 + CGFloat(i * 80))
                    .offset(
                        x: animateBackground ? 40 + CGFloat(i * 8) : -40 - CGFloat(i * 8),
                        y: animateBackground ? -80 + CGFloat(i * 15) : 80 - CGFloat(i * 15)
                    )
                    .opacity(0.3)
                    .blur(radius: 12)
            }
        }
    }
}





struct LoginView: View {
    // MARK: - Properties
    @EnvironmentObject var userSession: UserSession
    @State private var email = ""
    @State private var password = ""
    @State private var classCode = ""
    @State private var isTeacherLogin = true
    @State private var errorItem: ErrorItem? = nil
    @State private var isLoading = false
    @State private var schoolInfos: [SchoolInfo] = []
    @State private var showSchoolSelection = false
    @State private var showResetPasswordSheet = false
    @State private var showSchoolRegistration = false
    
    // Animation States
    @State private var animateBackground = false
    @State private var showContent = false
    @State private var animateLogin = false
    
    // Theme Colors
    private let primaryColor = Color.brown
    private let accentColor = Color.brown
    private let backgroundColor = Color.white.opacity(0.9)
    private let errorColor = Color.red
    
    // BITTE ERSETZE DEN GESAMTEN BODY DEINER LOGINVIEW HIERMIT

    var body: some View {
        ZStack {
            // Hintergrund bleibt unverändert
            BackgroundView(animateBackground: $animateBackground)
                .edgesIgnoringSafeArea(.all)
            
            // Der ScrollView ist der Container für alle Inhalte
            ScrollView(showsIndicators: false) {
                
                // Dieser VStack enthält ALLE sichtbaren Elemente (Logo, Karte, etc.)
                VStack(spacing: 20) {
                    
                    // Logo und Header
                    VStack(spacing: 20) {
                        Image("Coptic_Cross")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 70, height: 70)
                            .foregroundColor(accentColor)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(0.15))
                                    .frame(width: 90, height: 90)
                                    .blur(radius: 3)
                            )
                            .shadow(color: accentColor.opacity(0.2), radius: 5, x: 0, y: 3)
                        
                        Text("Sonntagschule")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 1)
                    }
                    .padding(.bottom, 20) // Etwas Abstand zur Karte
                    .scaleEffect(showContent ? 1 : 0.8)
                    .opacity(showContent ? 1 : 0)
                    .offset(y: showContent ? 0 : 30)

                    // Main Content Card
                    VStack(spacing: 20) {
                        // Login Type Selector
                        SegmentedSelector(
                            selectedIndex: Binding(
                                get: { self.isTeacherLogin ? 0 : 1 },
                                set: { self.isTeacherLogin = $0 == 0 }
                            ),
                            options: ["Lehrer", "Schüler"],
                            accentColor: accentColor
                        )
                        .padding(.horizontal, 10)
                        .padding(.top, 10)
                        
                        // Login Form (unverändert)
                        VStack(spacing: 20) {
                            if isTeacherLogin {
                                VStack(spacing: 15) {
                                    ModernTextField(placeholder: "E-Mail", text: $email, icon: "envelope.fill", isSecure: false)
                                    ModernSecureField(placeholder: "Passwort", text: $password)
                                }
                                .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity), removal: .move(edge: .trailing).combined(with: .opacity)))
                            } else {
                                VStack(spacing: 15) {
                                    Text("Gib den 6-stelligen Zugangscode ein")
                                        .font(.footnote)
                                        .foregroundColor(Color.white.opacity(0.8))
                                        .multilineTextAlignment(.center)
                                    OTPTextField(code: $classCode)
                                        .frame(height: 50)
                                }
                                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                            }
                            
                            if let errorMessage = errorItem?.message {
                                Text(errorMessage)
                                    .font(.caption)
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.red.opacity(0.8)))
                                    .transition(.scale.combined(with: .opacity))
                            }
                            
                            Button(action: {
                                withAnimation(.spring()) { animateLogin = true }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                    if isTeacherLogin { login() } else { validateClassCode() }
                                }
                            }) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(LinearGradient(gradient: Gradient(colors: [accentColor, accentColor.opacity(0.8)]), startPoint: .leading, endPoint: .trailing))
                                        .frame(height: 45)
                                        .shadow(color: accentColor.opacity(0.3), radius: 5, x: 0, y: 3)
                                    
                                    if isLoading {
                                        ProgressView().progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    } else {
                                        Text(isTeacherLogin ? "Anmelden" : "Beitreten")
                                            .font(.system(size: 16, weight: .bold))
                                            .foregroundColor(.white)
                                    }
                                }
                                .scaleEffect(animateLogin ? 0.95 : 1)
                            }
                            .padding(.top, 5)
                            .disabled(isLoading)
                            .onChange(of: animateLogin) { value in
                                if value {
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { animateLogin = false }
                                }
                            }
                            
                            if isTeacherLogin {
                                HStack(spacing: 15) {
                                    Button(action: { showResetPasswordSheet = true }) {
                                        Text("Passwort vergessen?").font(.system(size: 12)).foregroundColor(Color.white.opacity(0.8)).underline()
                                    }
                                    Spacer()
                                    Button(action: { showSchoolRegistration = true }) {
                                        Text("Schule registrieren").font(.system(size: 12)).foregroundColor(Color.white.opacity(0.8)).underline()
                                    }
                                }
                                .padding(.top, 5)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 15)
                    }
                    .padding(.vertical, 15)
                    .padding(.horizontal, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 25)
                            .fill(Color.black.opacity(0.35))
                            .background(RoundedRectangle(cornerRadius: 25).fill(Color.white.opacity(0.08)).blur(radius: 0.5))
                            .overlay(RoundedRectangle(cornerRadius: 25).stroke(Color.white.opacity(0.2), lineWidth: 1))
                            .shadow(color: Color.black.opacity(0.2), radius: 10, x: 0, y: 5)
                    )
                    .offset(y: showContent ? 0 : 50)
                    .opacity(showContent ? 1 : 0)

                }
                .padding(.top, 60)         // <-- HIER: Abstand von oben
                .padding(.horizontal, 30)  // <-- HIER: Abstand links und rechts
                .padding(.bottom, 30)      // <-- HIER: Abstand nach unten, damit man scrollen kann
            }
        }
        .onAppear {
            withAnimation(.linear(duration: 20).repeatForever(autoreverses: true)) {
                animateBackground = true
            }
            withAnimation(.easeOut(duration: 0.8).delay(0.2)) {
                showContent = true
            }
        }
        .sheet(isPresented: $showSchoolSelection) {
            SchoolSelectionView(schools: schoolInfos.map { $0.name }) { selectedSchoolName in
                // Hier müssen wir die ID finden, die zum ausgewählten Namen gehört
                if let selectedSchool = schoolInfos.first(where: { $0.name == selectedSchoolName }) {
                    userSession.setSchoolID(selectedSchool.id)
                    userSession.isLoggedIn = true
                    showSchoolSelection = false
                }
            }
        }
        .sheet(isPresented: $showResetPasswordSheet) {
            ModernResetPasswordView()
        }
        .sheet(isPresented: $showSchoolRegistration) {
            SchoolRegistrationView()
        }
    }

    
    // MARK: - Functions
    // Alle vorhandenen Funktionen bleiben unverändert...
    private func validateClassCode() {
        guard classCode.count == 6 else {
            errorItem = ErrorItem(message: "Bitte gib einen 6-stelligen Code ein.")
            return
        }
        
        // Event-Codes prüfen
        if classCode == "110500" {
            userSession.isEventMode = true
            userSession.isEventAdmin = false
            userSession.isLoggedIn = true
            return
        } else if classCode == "999999" {
            userSession.isEventMode = true
            userSession.isEventAdmin = true
            userSession.isLoggedIn = true
            return
        }

        isLoading = true
        let db = Firestore.firestore()
        
        print("Debug - Validating class code: \(classCode)")
        
        db.collection("classes")
            .whereField("accessCode", isEqualTo: classCode)
            .getDocuments { querySnapshot, error in
                DispatchQueue.main.async {
                    self.isLoading = false
                    
                    if let error = error {
                        print("Debug - Firestore error: \(error.localizedDescription)")
                        self.errorItem = ErrorItem(message: "Fehler beim Überprüfen des Codes")
                        return
                    }
                    
                    if let document = querySnapshot?.documents.first {
                        print("Debug - Valid code found: \(self.classCode)")
                        let classId = document.documentID
                        
                        // Add class and trigger UI update
                        self.userSession.addClass(id: classId)
                        
                        // If there's a schoolID in the class document, set it
                        if let schoolId = document.data()["schoolID"] as? String {
                            self.userSession.setSchoolID(schoolId)
                        }
                        
                        print("Debug - Successfully joined class: \(classId)")
                        
                        // HIER PUSH-TOKEN REGISTRIEREN
                        if let token = Messaging.messaging().fcmToken {
                            print("✅ Registriere Push-Token für neue Klasse: \(classId)")
                            
                            let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
                            
                            // Token in Firestore speichern
                            db.collection("classes")
                                .document(classId)
                                .collection("studentTokens")
                                .document(deviceID)
                                .setData([
                                    "token": token,
                                    "deviceID": deviceID,
                                    "lastUpdated": FieldValue.serverTimestamp(),
                                    "platform": "iOS",
                                    "appVersion": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown",
                                    "isActive": true
                                ], merge: true) { error in
                                    if let error = error {
                                        print("❌ Fehler beim Speichern des Push-Tokens: \(error.localizedDescription)")
                                    } else {
                                        print("✅ Push-Token für neue Klasse \(classId) erfolgreich gespeichert")
                                        // Für spätere Token-Updates speichern
                                        UserDefaults.standard.setValue(true, forKey: "studentClass-\(classId)")
                                    }
                                }
                        } else {
                            print("⚠️ Kein FCM-Token verfügbar beim Beitreten zur Klasse")
                        }
                        
                        // Force refresh and navigation
                        withAnimation {
                            self.userSession.objectWillChange.send()
                            NotificationCenter.default.post(name: NSNotification.Name("RefreshStudentDashboard"), object: nil)
                            self.userSession.isLoggedIn = true
                        }
                    } else {
                        print("Debug - No matching code found")
                        self.errorItem = ErrorItem(message: "Ungültiger Code")
                    }
                }
            }
    }
    
    func login() {
        guard !email.isEmpty, !password.isEmpty else {
            errorItem = ErrorItem(message: "Bitte E-Mail und Passwort eingeben.")
            return
        }

        isLoading = true
        Auth.auth().signIn(withEmail: email, password: password) { authResult, error in
            if let error = error {
                DispatchQueue.main.async {
                    self.isLoading = false
                    self.errorItem = ErrorItem(message: "Login fehlgeschlagen: \(error.localizedDescription)")
                }
            } else if let user = authResult?.user {
                self.fetchUserSchools(userID: user.uid)
            }
        }
    }

    private func fetchUserSchools(userID: String) {
        let db = Firestore.firestore()
        print("Debug - Fetching schools for user: \(userID)")
        
        db.collection("users").document(userID).getDocument { document, error in
            if let error = error {
                DispatchQueue.main.async {
                    self.isLoading = false
                    self.errorItem = ErrorItem(message: "Fehler beim Abrufen der Schulzuordnung: \(error.localizedDescription)")
                }
                return
            }
            
            guard let document = document, document.exists else {
                DispatchQueue.main.async {
                    self.isLoading = false
                    self.errorItem = ErrorItem(message: "Benutzerdokument nicht gefunden.")
                }
                return
            }
            
            let data = document.data() ?? [:]
            var schoolIDs: [String] = []
            
            // Try to get schoolIDs array first
            if let ids = data["schoolIDs"] as? [String], !ids.isEmpty {
                schoolIDs = ids
                print("Debug - Found multiple schools: \(ids)")
            }
            // Fallback to single schoolID
            else if let singleID = data["schoolID"] as? String {
                schoolIDs = [singleID]
                print("Debug - Found single school: \(singleID)")
            }
            else {
                DispatchQueue.main.async {
                    self.isLoading = false
                    self.errorItem = ErrorItem(message: "Keine Schul-IDs gefunden.")
                }
                return
            }
            
            // Single school - proceed directly
            if schoolIDs.count == 1 {
                DispatchQueue.main.async {
                    self.isLoading = false
                    self.userSession.setSchoolID(schoolIDs[0])
                    self.userSession.isLoggedIn = true
                }
                return
            }
            
            // Multiple schools - fetch names and show selection
            let group = DispatchGroup()
            var tempSchools: [SchoolInfo] = []
            
            for schoolID in schoolIDs {
                group.enter()
                
                db.collection("schools").document(schoolID).getDocument { schoolDoc, error in
                    defer { group.leave() }
                    
                    if let error = error {
                        print("Debug - Error fetching school \(schoolID): \(error.localizedDescription)")
                        // Still add the ID even if there's an error
                        tempSchools.append(SchoolInfo(id: schoolID, name: "Schule \(schoolID)"))
                        return
                    }
                    
                    if let schoolDoc = schoolDoc, schoolDoc.exists {
                        if let name = schoolDoc.data()?["name"] as? String {
                            tempSchools.append(SchoolInfo(id: schoolID, name: name))
                            print("Debug - School name for \(schoolID): \(name)")
                        } else {
                            tempSchools.append(SchoolInfo(id: schoolID, name: "Schule \(schoolID)"))
                            print("Debug - No name found for school \(schoolID)")
                        }
                    } else {
                        tempSchools.append(SchoolInfo(id: schoolID, name: "Schule \(schoolID)"))
                        print("Debug - School document not found for \(schoolID)")
                    }
                }
            }
            
            group.notify(queue: .main) {
                self.isLoading = false
                self.schoolInfos = tempSchools
                print("Debug - Finished loading \(tempSchools.count) schools")
                
                if !tempSchools.isEmpty {
                    self.showSchoolSelection = true
                } else {
                    self.errorItem = ErrorItem(message: "Keine Schulen gefunden.")
                }
            }
        }
    }
}

// MARK: - UI Components

// Dynamic Animated Background
struct BackgroundView: View {
    @Binding var animateBackground: Bool
    
    var body: some View {
        ZStack {
            // Base gradient
            LinearGradient(
                gradient: Gradient(colors: [
                    Color.white,
                    Color.brown
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .edgesIgnoringSafeArea(.all)
            
            // Animated overlays for depth - ANGEPASSTE GRÖSSEN
            ForEach(0..<3) { i in
                Circle()
                    .fill(
                        RadialGradient(
                            gradient: Gradient(colors: [
                                Color.brown.opacity(0.2),
                                Color.clear
                            ]),
                            center: .center,
                            startRadius: 1,
                            endRadius: 250
                        )
                    )
                    .frame(width: 250 + CGFloat(i * 80), height: 250 + CGFloat(i * 80))
                    .offset(
                        x: animateBackground ? 40 + CGFloat(i * 8) : -40 - CGFloat(i * 8),
                        y: animateBackground ? -80 + CGFloat(i * 15) : 80 - CGFloat(i * 15)
                    )
                    .opacity(0.25)
                    .blur(radius: 12)
            }
            
            // Optional: Subtle pattern overlay if you have a noise texture
            // Image("noise_pattern")
            //     .resizable()
            //     .renderingMode(.template)
            //     .foregroundColor(Color.white)
            //     .opacity(0.015)
            //     .edgesIgnoringSafeArea(.all)
            //     .blendMode(.overlay)
        }
    }
}

// Modern Text Field with Glass Effect - ANGEPASSTE HÖHE
struct ModernTextField: View {
    var placeholder: String
    @Binding var text: String
    var icon: String
    var isSecure: Bool
    
    var body: some View {
        HStack(spacing: 15) {
            Image(systemName: icon)
                .foregroundColor(Color.white.opacity(0.7))
                .frame(width: 20)
            
            if isSecure {
                SecureField(placeholder, text: $text)
                    .foregroundColor(.white)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
            } else {
                TextField(placeholder, text: $text)
                    .foregroundColor(.white)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .keyboardType(placeholder.lowercased().contains("email") ? .emailAddress : .default)
            }
        }
        .padding(12) // Reduzierte Polsterung
        .background(
            RoundedRectangle(cornerRadius: 12) // Kleinerer Radius
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                )
        )
    }
}

// Modern Secure Field with Visibility Toggle - ANGEPASSTE HÖHE
struct ModernSecureField: View {
    var placeholder: String
    @Binding var text: String
    @State private var isPasswordVisible: Bool = false
    
    var body: some View {
        HStack(spacing: 15) {
            Image(systemName: "lock.fill")
                .foregroundColor(Color.white.opacity(0.7))
                .frame(width: 20)
            
            if isPasswordVisible {
                TextField(placeholder, text: $text)
                    .foregroundColor(.white)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
            } else {
                SecureField(placeholder, text: $text)
                    .foregroundColor(.white)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
            }
            
            Button(action: {
                isPasswordVisible.toggle()
            }) {
                Image(systemName: isPasswordVisible ? "eye.slash.fill" : "eye.fill")
                    .foregroundColor(Color.white.opacity(0.7))
            }
        }
        .padding(12) // Reduzierte Polsterung
        .background(
            RoundedRectangle(cornerRadius: 12) // Kleinerer Radius
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                )
        )
    }
}

// Modern OTP/Code Input Field - ANGEPASSTE GRÖSSE
// --- Neuer OTPTextField (statt deiner bisherigen Version) ---
struct OTPTextField: View {
    @Binding var code: String
    private let maxDigits = 6
    
    // Steuert, ob das versteckte TextField den Focus (und somit die Tastatur) hat
    @FocusState private var isKeyboardActive: Bool
    
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<maxDigits, id: \.self) { index in
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )
                        .frame(width: 38, height: 45)
                    
                    if index < code.count {
                        let digit = String(code[code.index(code.startIndex, offsetBy: index)])
                        Text(digit)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
            }
        }
        .contentShape(Rectangle())          // stellt sicher, dass der ganze Bereich tappbar ist
        .onTapGesture {                     // Tipp holt die Tastatur
            isKeyboardActive = true
        }
        .overlay(
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)   // erlaubt auch Copy/Paste aus SMS u. Ä.
                .focused($isKeyboardActive)      // ← Focus‑Binding
                .frame(width: 0, height: 0)
                .opacity(0.001)                  // unsichtbar, aber interaktiv
        )
        .onChange(of: code) { newValue in        // nur Ziffern & max. 6 Zeichen
            code = String(newValue
                          .filter(\.isNumber)
                          .prefix(maxDigits))
        }
    }
}


// Custom Segmented Control - ANGEPASSTE GRÖSSE
struct SegmentedSelector: View {
    @Binding var selectedIndex: Int
    let options: [String]
    let accentColor: Color
    
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                Button(action: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        selectedIndex = index
                    }
                }) {
                    Text(options[index])
                        .font(.system(size: 15, weight: .medium)) // Kleinere Schrift
                        .padding(.vertical, 10) // Weniger Abstand
                        .frame(maxWidth: .infinity)
                        .foregroundColor(selectedIndex == index ? .white : Color.white.opacity(0.5))
                        .background(
                            ZStack {
                                if selectedIndex == index {
                                    RoundedRectangle(cornerRadius: 10) // Kleinerer Radius
                                        .fill(accentColor)
                                        .matchedGeometryEffect(id: "SegmentHighlight", in: namespace)
                                        .shadow(color: accentColor.opacity(0.3), radius: 4, x: 0, y: 2)
                                }
                            }
                        )
                }
            }
        }
        .padding(3) // Weniger Padding
        .background(
            RoundedRectangle(cornerRadius: 14) // Kleinerer Radius
                .fill(Color.black.opacity(0.2))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        )
    }
    
    @Namespace private var namespace
}

// Modern Reset Password View - ANGEPASSTE GRÖSSEN
struct ModernResetPasswordView: View {
    @State private var email = ""
    @State private var errorItem: ErrorItem? = nil
    @State private var showSuccessAlert = false
    @State private var isLoading = false
    @Environment(\.presentationMode) var presentationMode
    private let accentColor = Color.brown
    
    var body: some View {
        NavigationView {
            ZStack {
                // Background
                LinearGradient(
                    gradient: Gradient(colors: [Color.white, Color.brown]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .edgesIgnoringSafeArea(.all)
                
                // Content
                VStack(spacing: 20) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 40))
                        .foregroundColor(accentColor)
                        .padding()
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.05))
                                .frame(width: 100, height: 100)
                        )
                        .padding(.top, 30)
                    
                    Text("Passwort zurücksetzen")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.white)
                    
                    Text("Gib deine E-Mail-Adresse ein, um einen Link zum Zurücksetzen des Passworts zu erhalten.")
                        .font(.subheadline)
                        .foregroundColor(Color.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                    
                    VStack(spacing: 20) {
                        ModernTextField(
                            placeholder: "E-Mail",
                            text: $email,
                            icon: "envelope.fill",
                            isSecure: false
                        )
                        .padding(.horizontal, 20)
                        
                        if let errorMessage = errorItem?.message {
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundColor(Color.red)
                                .padding(.horizontal)
                        }
                        
                        Button(action: {
                            resetPassword()
                        }) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(
                                        LinearGradient(
                                            gradient: Gradient(colors: [accentColor, accentColor.opacity(0.8)]),
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(height: 45)
                                    .shadow(color: accentColor.opacity(0.3), radius: 5, x: 0, y: 3)
                                
                                if isLoading {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                } else {
                                    Text("Zurücksetzen")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(.white)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .disabled(isLoading)
                    }
                    
                    Spacer()
                }
                .frame(maxWidth: 340) // Begrenze die maximale Breite
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        presentationMode.wrappedValue.dismiss()
                    }) {
                        Image(systemName: "xmark")
                            .foregroundColor(.white)
                    }
                }
            }
            .alert(isPresented: $showSuccessAlert) {
                Alert(
                    title: Text("E-Mail gesendet"),
                    message: Text("Eine E-Mail zum Zurücksetzen deines Passworts wurde gesendet. Bitte überprüfe deinen Posteingang."),
                    dismissButton: .default(Text("OK")) {
                        presentationMode.wrappedValue.dismiss()
                    }
                )
            }
        }
    }
    
    private func resetPassword() {
        guard !email.isEmpty else {
            errorItem = ErrorItem(message: "Bitte gib deine E-Mail-Adresse ein.")
            return
        }
        
        isLoading = true
        Auth.auth().sendPasswordReset(withEmail: email) { error in
            DispatchQueue.main.async {
                isLoading = false
                
                if let error = error {
                    errorItem = ErrorItem(message: "Fehler: \(error.localizedDescription)")
                } else {
                    showSuccessAlert = true
                }
            }
        }
    }
}
#endif
