#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore
import FirebaseAuth
import FirebaseMessaging

struct StudentDashboardView: View {
    @EnvironmentObject var userSession: UserSession
    @State private var classes: [ClassInfo] = []
    @State private var errorMessage: String? = nil
    @State private var showAddClassSheet = false
    @State private var isLoading = false
    @State private var showTooltip = false
    @State private var animateBackground = false
    @State private var showLeaveAlert = false
    @State private var classToLeave: ClassInfo? = nil
    
    // Design-Konstanten - vereinfacht
    private let primaryColor = Color.brown
    private let secondaryColor = Color.brown
    private let accentColor = Color.orange
    
    var body: some View {
        NavigationView {
            ZStack {
                // Hintergrund
                Color(UIColor.systemBackground)
                    .ignoresSafeArea()
                
                // Hauptinhalt
                VStack(spacing: 0) {
                    // Header
                    premiumHeader
                    
                    // Fehlermeldung, falls vorhanden
                    if let errorMessage = errorMessage {
                        errorBanner(message: errorMessage)
                            .padding(.horizontal)
                            .padding(.vertical, 8)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    
                    // Hauptinhalt
                    if isLoading {
                        Spacer()
                        premiumLoadingView
                        Spacer()
                    } else if classes.isEmpty {
                        Spacer()
                        premiumEmptyStateView
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 16) {
                                ForEach(classes) { classInfo in
                                    NavigationLink(destination: StudentClassDetailView(classItem: classInfo)
                                        .onAppear {
                                            // Token registrieren, wenn Klasse geöffnet wird
                                            registerForClassNotifications(classID: classInfo.id)
                                        }
                                    ) {
                                        PremiumClassCard(classInfo: classInfo)
                                            .contextMenu {
                                                Button(role: .destructive, action: {
                                                    classToLeave = classInfo
                                                    showLeaveAlert = true
                                                }) {
                                                    Label("Aus Klasse austreten", systemImage: "rectangle.portrait.and.arrow.right")
                                                }
                                            }
                                            .onLongPressGesture(minimumDuration: 0.5) {
                                                let impactMed = UIImpactFeedbackGenerator(style: .medium)
                                                impactMed.impactOccurred()
                                                
                                                classToLeave = classInfo
                                                showLeaveAlert = true
                                            }
                                    }
                                    .buttonStyle(PressableButtonStyle())
                                }
                                
                                // Platz für FAB
                                Color.clear.frame(height: 90)
                            }
                            .padding()
                        }
                        .refreshable {
                            await loadClassesAsync()
                        }
                    }
                }
                
                // Floating Action Button
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        FloatingActionButton(
                            action: {
                                withAnimation {
                                    showTooltip = false
                                    showAddClassSheet = true
                                }
                            },
                            systemImage: "plus",
                            label: "Klasse hinzufügen",
                            primaryColor: primaryColor
                        )
                        .padding(.trailing,5)
                        .padding(.bottom, 40)
                    }
                }
            }
            .navigationBarHidden(true)
            .sheet(isPresented: $showAddClassSheet) {
                LoginView()
                    .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("RefreshStudentDashboard"))) { _ in
                        showAddClassSheet = false
                        Task {
                            await loadClassesAsync()
                        }
                    }
            }
            .alert("Aus Klasse austreten", isPresented: $showLeaveAlert) {
                Button("Abbrechen", role: .cancel) {
                    classToLeave = nil
                }
                Button("Austreten", role: .destructive) {
                    if let classInfo = classToLeave {
                        leaveClass(classInfo: classInfo)
                    }
                }
            } message: {
                if let classInfo = classToLeave {
                    Text("Möchtest du wirklich aus der Klasse \"\(classInfo.name)\" austreten? Du verlierst damit den Zugriff auf alle Inhalte dieser Klasse.")
                } else {
                    Text("Möchtest du wirklich aus dieser Klasse austreten?")
                }
            }
            .onAppear {
                Task {
                    await loadClassesAsync()
                }
                
                // Push-Tokens für alle vorhandenen Klassen aktualisieren
                refreshPushTokensForAllClasses()
                
                // Zeige Tooltip für neue Nutzer
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    if classes.isEmpty {
                        withAnimation(.spring()) {
                            showTooltip = true
                        }
                        // Verstecke nach 5 Sekunden
                        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                            withAnimation {
                                showTooltip = false
                            }
                        }
                    }
                }
                
                // Starte Hintergrundanimation
                withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                    animateBackground = true
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("RefreshStudentDashboard"))) { _ in
                Task {
                    await loadClassesAsync()
                }
            }
            // NEUE NOTIFICATION LISTENER
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("DeactivateAllPushTokens"))) { notification in
                if let userInfo = notification.userInfo,
                   let classIDs = userInfo["classIDs"] as? [String] {
                    for classID in classIDs {
                        deactivatePushTokenForClass(classID: classID)
                    }
                } else {
                    // Falls keine Klassen-IDs mitgegeben wurden, verwende die lokalen
                    deactivateAllPushTokens()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("RegisterPushTokenForClass"))) { notification in
                if let userInfo = notification.userInfo,
                   let classID = userInfo["classID"] as? String,
                   let token = Messaging.messaging().fcmToken,
                   let appDelegate = UIApplication.shared.delegate as? AppDelegate {
                    print("📱 Registriere Push-Token für neue Klasse: \(classID)")
                    appDelegate.registerStudentToken(classID: classID, token: token)
                }
            }
        }
    }
    
    // MARK: - Navigation & Actions
    
    // Funktion zum Verlassen einer Klasse
    private func leaveClass(classInfo: ClassInfo) {
        // Deaktiviere Push-Token für diese Klasse
        deactivatePushTokenForClass(classID: classInfo.id)
        
        // Entferne Klasse aus UserSession
        var updatedClassIDs = userSession.classIDs
        updatedClassIDs.removeAll(where: { $0 == classInfo.id })
        userSession.classIDs = updatedClassIDs
        
        // In Firestore aktualisieren
        if let uid = Auth.auth().currentUser?.uid {
            let db = Firestore.firestore()
            db.collection("users").document(uid).updateData([
                "classIDs": updatedClassIDs
            ]) { error in
                if let error = error {
                    print("❌ Fehler beim Aktualisieren der Klassenliste: \(error.localizedDescription)")
                } else {
                    print("✅ Benutzer hat Klasse \(classInfo.id) erfolgreich verlassen")
                }
            }
        }
        
        // Aktualisiere die Klassenliste
        Task {
            await loadClassesAsync()
        }
        
        // Zeige Erfolgsmeldung
        withAnimation {
            errorMessage = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                withAnimation {
                    self.errorMessage = "Du hast die Klasse \"\(classInfo.name)\" verlassen."
                }
                
                // Blende Meldung nach 3 Sekunden aus
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    withAnimation {
                        if self.errorMessage == "Du hast die Klasse \"\(classInfo.name)\" verlassen." {
                            self.errorMessage = nil
                        }
                    }
                }
            }
        }
    }
    
    // Deaktiviert Push-Token für eine bestimmte Klasse
    private func deactivatePushTokenForClass(classID: String) {
        let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        
        Firestore.firestore().collection("classes")
            .document(classID)
            .collection("studentTokens")
            .document(deviceID)
            .updateData([
                "isActive": false,
                "deactivatedAt": FieldValue.serverTimestamp()
            ]) { error in
                if let error = error {
                    print("❌ Fehler beim Deaktivieren des Push-Tokens: \(error.localizedDescription)")
                } else {
                    print("✅ Push-Token für Klasse \(classID) erfolgreich deaktiviert")
                }
            }
        
        // Token-Referenz entfernen
        UserDefaults.standard.removeObject(forKey: "studentClass-\(classID)")
    }
    
    // MARK: - Push Notification Functions
    
    // Aktualisiert Push-Token für alle vorhandenen Klassen
    private func refreshPushTokensForAllClasses() {
        if let token = Messaging.messaging().fcmToken,
           let appDelegate = UIApplication.shared.delegate as? AppDelegate {
            for classID in userSession.classIDs {
                print("🔄 Aktualisiere Push-Token für Klasse: \(classID)")
                appDelegate.registerStudentToken(classID: classID, token: token)
            }
        }
    }
    
    // Registriert Push-Token, wenn eine Klasse geöffnet wird
    private func registerForClassNotifications(classID: String) {
        if let token = Messaging.messaging().fcmToken,
           let appDelegate = UIApplication.shared.delegate as? AppDelegate {
            print("📱 Registriere Push-Token für geöffnete Klasse: \(classID)")
            appDelegate.registerStudentToken(classID: classID, token: token)
        }
    }
    
    // Deaktiviert alle Push-Tokens beim Logout
    private func deactivateAllPushTokens() {
        if let appDelegate = UIApplication.shared.delegate as? AppDelegate {
            for classID in userSession.classIDs {
                print("🚫 Deaktiviere Push-Token für Klasse: \(classID)")
                // Verwende direkte Deaktivierung in Firestore falls AppDelegate-Methode nicht verfügbar ist
                let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
                
                Firestore.firestore().collection("classes")
                    .document(classID)
                    .collection("studentTokens")
                    .document(deviceID)
                    .updateData([
                        "isActive": false,
                        "deactivatedAt": FieldValue.serverTimestamp()
                    ])
                
                // Token-Referenz entfernen
                UserDefaults.standard.removeObject(forKey: "studentClass-\(classID)")
            }
        }
    }
    
    // MARK: - Premium UI Components
    
    // Premium Header mit Gradient und Schatten
    var premiumHeader: some View {
        ZStack {
            // Hintergrund - Höhe reduziert von 130 auf 90
            Rectangle()
                .fill(Color.white)
                .frame(height: 90)
                .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
            
            // Inhaltsbereich - optimierte Abstände
            HStack {
                // Titel mit Icon
                HStack(spacing: 12) {
                    // App-Icon mit Gradient
                    ZStack {
                        Circle()
                            .fill(primaryColor)
                            .frame(width: 38, height: 38)
                        
                        Image(systemName: "graduationcap.fill")
                            .font(.system(size: 18))
                            .foregroundColor(.white)
                    }
                    
                    // Titel mit Texteffekt
                    Text("Meine Klassen")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.primary)
                }
                
                Spacer()
                
                // Aktionsbuttons in schwebenden Kreisen
                HStack(spacing: 14) {
                    // Refresh-Button
                    Button(action: {
                        Task {
                            await loadClassesAsync()
                        }
                    }) {
                        Circle()
                            .fill(primaryColor.opacity(0.1))
                            .frame(width: 38, height: 38)
                            .overlay(
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 15))
                                    .foregroundColor(primaryColor)
                                    .rotationEffect(.degrees(isLoading ? 360 : 0))
                                    .animation(
                                        isLoading ?
                                            Animation.linear(duration: 1).repeatForever(autoreverses: false) :
                                            .default,
                                        value: isLoading
                                    )
                            )
                            .shadow(color: Color.black.opacity(0.05), radius: 3, x: 0, y: 2)
                    }
                    .buttonStyle(ScaleButtonStyle())
                    .disabled(isLoading)
                    
                    // Logout-Button
                    if userSession.role == "student" && !userSession.hasStudentRole {
                        Button(action: {
                            withAnimation {
                                userSession.logout()
                            }
                        }) {
                            Circle()
                                .fill(Color.red.opacity(0.1))
                                .frame(width: 38, height: 38)
                                .overlay(
                                    Image(systemName: "rectangle.portrait.and.arrow.right")
                                        .font(.system(size: 15))
                                        .foregroundColor(.red)
                                )
                                .shadow(color: Color.black.opacity(0.05), radius: 3, x: 0, y: 2)
                        }
                        .buttonStyle(ScaleButtonStyle())
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }
    
    // Premium Ladeansicht mit vorherigem Design und garantierter Rotation
    var premiumLoadingView: some View {
        VStack(spacing: 30) {
            // Animierte Kreise mit dem vorherigen Design
            TimerRotatingView(
                primaryColor: primaryColor,
                secondaryColor: secondaryColor,
                animateBackground: animateBackground
            )
            .frame(width: 150, height: 150)
            
            // Text mit leichter Animation
            Text("Lade deine Klassen...")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.secondary)
                .opacity(animateBackground ? 1.0 : 0.7)
                .animation(
                    Animation.easeInOut(duration: 1.2)
                        .repeatForever(autoreverses: true),
                    value: animateBackground
                )
        }
        .onAppear { animateBackground = true }
    }

    // Ausgelagerte Komponente mit Timer-basierter Rotation und vorherigem Design
    struct TimerRotatingView: View {
        let primaryColor: Color
        let secondaryColor: Color
        var animateBackground: Bool
        
        @State private var outerAngle: Double = 0
        @State private var innerAngle: Double = 0
        
        var body: some View {
            ZStack {
                // Äußere pulsierende Kreise (aus dem vorherigen Design)
                ForEach(0..<3) { index in
                    Circle()
                        .stroke(
                            primaryColor.opacity(0.3 - Double(index) * 0.1),
                            lineWidth: 3
                        )
                        .frame(width: 60 + CGFloat(index) * 30, height: 60 + CGFloat(index) * 30)
                        .scaleEffect(animateBackground ? 1.1 : 1.0)
                        .animation(
                            Animation.easeInOut(duration: 1.5)
                                .repeatForever(autoreverses: true)
                                .delay(Double(index) * 0.2),
                            value: animateBackground
                        )
                }
                
                // Rotierende Elemente mit Timer-basierter Rotation
                ZStack {
                    // Äußerer rotierender Bogen
                    Circle()
                        .trim(from: 0, to: 0.7)
                        .stroke(primaryColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .frame(width: 50, height: 50)
                        .rotationEffect(Angle(degrees: outerAngle))
                    
                    // Mittlerer rotierender Bogen (gegenläufig)
                    Circle()
                        .trim(from: 0, to: 0.5)
                        .stroke(secondaryColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .frame(width: 35, height: 35)
                        .rotationEffect(Angle(degrees: innerAngle))
                }
                
                // Zentraler Punkt mit Icon und Farbverlauf
                Circle()
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [primaryColor.opacity(0.8), primaryColor]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 26, height: 26)
                    .shadow(color: primaryColor.opacity(0.3), radius: 4, x: 0, y: 0)
                
                // Buch-Icon mit Pulsieren
                Image(systemName: "book.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                    .scaleEffect(animateBackground ? 1.1 : 0.9)
                    .animation(
                        Animation.easeInOut(duration: 0.7)
                            .repeatForever(autoreverses: true),
                        value: animateBackground
                    )
            }
            .onAppear {
                // Timer für garantierte Rotation des äußeren Kreises
                Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { timer in
                    withAnimation(.linear(duration: 0.02)) {
                        self.outerAngle += 3  // Erhöht den Winkel bei jedem Timer-Tick
                    }
                }
                
                // Timer für garantierte Rotation des inneren Kreises (gegenläufig)
                Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { timer in
                    withAnimation(.linear(duration: 0.02)) {
                        self.innerAngle -= 2  // Verringert den Winkel bei jedem Timer-Tick
                    }
                }
            }
        }
    }
    
    // Premium Empty State
    var premiumEmptyStateView: some View {
        VStack(spacing: 30) {
            // Animiertes Grafikelement
            ZStack {
                // Hintergrundkreise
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
                
                // Hauptkreis mit Gradient
                Circle()
                    .fill(primaryColor)
                    .frame(width: 120, height: 120)
                    .shadow(color: primaryColor.opacity(0.3), radius: 15, x: 0, y: 8)
                
                // Icon
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 50))
                    .foregroundColor(.white)
            }
            
            // Text
            VStack(spacing: 16) {
                Text("Noch keine Klassen")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("Tritt einer Klasse bei, um mit dem Lernen zu beginnen und Zugang zu Materialien zu erhalten.")
                    .font(.system(size: 17))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
                    .lineSpacing(4)
            }
            
            // Aktionsbutton
            Button(action: { showAddClassSheet = true }) {
                HStack(spacing: 12) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 18))
                    
                    Text("Klasse beitreten")
                        .fontWeight(.semibold)
                }
                .foregroundColor(.white)
                .padding(.vertical, 12)
                .padding(.horizontal, 24)
                .background(primaryColor)
                .cornerRadius(30)
                .shadow(color: primaryColor.opacity(0.3), radius: 10, x: 0, y: 5)
            }
            .buttonStyle(ScaleButtonStyle())
        }
        .padding(20)
    }
    
    // Fehlerbanner
    func errorBanner(message: String) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.white)
            
            Text(message)
                .font(.subheadline)
                .foregroundColor(.white)
            
            Spacer()
            
            Button(action: {
                withAnimation {
                    errorMessage = nil
                }
            }) {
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
    
    // MARK: - Data Functions
    
    private func loadClassesAsync() async {
        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }
        
        let db = Firestore.firestore()
        var loadedClasses: [ClassInfo] = []
        
        for classID in userSession.classIDs {
            do {
                let document = try await db.collection("classes").document(classID).getDocument()
                if let data = document.data() {
                    let classInfo = ClassInfo(
                        id: document.documentID,
                        name: data["name"] as? String ?? "Unbenannte Klasse",
                        teacherIds: data["teacherIds"] as? [String] ?? [],
                        schoolID: data["schoolID"] as? String ?? "",
                        accessCode: data["accessCode"] as? String ?? ""
                    )
                    
                    if !loadedClasses.contains(where: { $0.id == classInfo.id }) {
                        loadedClasses.append(classInfo)
                    }
                }
            } catch {
                await MainActor.run {
                    errorMessage = "Fehler beim Laden der Klasse: \(error.localizedDescription)"
                }
            }
        }
        
        await MainActor.run {
            classes = loadedClasses.sorted { $0.name < $1.name }
            isLoading = false
        }
    }
}

// MARK: - Komponenten

// Premium Klassenkarte
struct PremiumClassCard: View {
    let classInfo: ClassInfo
    @State private var isPressed = false
    @State private var schoolName: String = ""
    
    var body: some View {
        HStack(spacing: 16) {
            // Icon mit Klasseninitialen
            ZStack {
                Circle()
                    .fill(Color.brown)
                    .frame(width: 60, height: 60)
                    .shadow(color: Color.brown.opacity(0.3), radius: 5, x: 0, y: 3)
                
                Text(classInfo.name.prefix(1).uppercased())
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(.white)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                // Klassenname
                Text(classInfo.name)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
                
                // Schulname, falls vorhanden
                if !schoolName.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "building.2.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.gray)
                        
                        Text(schoolName)
                            .font(.system(size: 13))
                            .foregroundColor(.gray)
                    }
                }
                
                // Zugangscode
                HStack(spacing: 6) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.orange)
                    
                    Text(classInfo.accessCode)
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundColor(.orange)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.orange.opacity(0.1))
                        )
                }
            }
            
            Spacer()
            
            // Pfeil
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
        .onAppear {
            loadSchoolName()
        }
    }
    
    // Funktion zum Laden des Schulnamens
    private func loadSchoolName() {
        guard !classInfo.schoolID.isEmpty else { return }
        
        let db = Firestore.firestore()
        db.collection("schools").document(classInfo.schoolID).getDocument { snapshot, error in
            if let error = error {
                print("Fehler beim Laden der Schule: \(error.localizedDescription)")
                return
            }
            
            if let data = snapshot?.data(), let name = data["name"] as? String {
                self.schoolName = name
            }
        }
    }
}

// Spezieller ButtonStyle für die Klassen-Karten
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { isPressed in
                if isPressed {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                }
            }
    }
}

// Button-Stil für interaktives Feedback
struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

// Moderner Floating Action Button
struct FloatingActionButton: View {
    var action: () -> Void
    var systemImage: String
    var label: String
    var primaryColor: Color
    @State private var showLabel = false
    @State private var isPressed = false
    
    var body: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                
                // Label-Hintergrund
                if showLabel {
                    Text(label)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(primaryColor)
                                .shadow(color: primaryColor.opacity(0.3), radius: 5, x: 0, y: 3)
                        )
                        .transition(.scale.combined(with: .opacity))
                        .padding(.trailing, 10)
                }
                
                // Button
                Button(action: {
                    let impactMed = UIImpactFeedbackGenerator(style: .medium)
                    impactMed.impactOccurred()
                    
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                        isPressed = true
                    }
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        withAnimation(.spring()) {
                            isPressed = false
                        }
                        action()
                    }
                }) {
                    Image(systemName: systemImage)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 60, height: 60)
                        .background(
                            Circle()
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [primaryColor, primaryColor.opacity(0.8)]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .shadow(color: primaryColor.opacity(0.4), radius: 8, x: 0, y: 4)
                        )
                        .scaleEffect(isPressed ? 0.9 : 1.0)
                }
                .accessibilityLabel(label)
                .padding(.trailing, 24)
                .padding(.bottom, 32)
                .onHover { hovering in
                    withAnimation(.spring()) {
                        showLabel = hovering
                    }
                }
            }
        }
    }
}
#endif
