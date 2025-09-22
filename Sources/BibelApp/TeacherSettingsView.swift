#if canImport(SwiftUI)
import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct TeacherSettingsView: View {
    @Environment(\.presentationMode) var presentationMode
    @EnvironmentObject var userSession: UserSession
    @State private var showLogoutConfirm = false
    @State private var showJoinClassSheet = false
    let onLogout: () -> Void
    
    var body: some View {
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
                // Moderner Header mit Benutzerbild und Titel
                HStack(alignment: .center) {
                    // Profilkreis (ähnlich wie in TeacherDashboardView)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Einstellungen")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                        
                        Text("Verwalte dein Konto")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.8))
                    }
                    
                    Spacer()
                    
                    // Schließen-Button
                    Button(action: {
                        presentationMode.wrappedValue.dismiss()
                    }) {
                        ZStack {
                            Circle()
                                .fill(Color.white.opacity(0.2))
                                .frame(width: 38, height: 38)
                            
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 60)
                .padding(.bottom, 20)
                
                // Hauptinhalt mit Abstand vom Header
                ScrollView {
                    VStack(spacing: 20) {
                        // Schülerzugang-Karte
                        VStack(alignment: .leading, spacing: 0) {
                            // Header
                            Text("SCHÜLERZUGANG")
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                            
                            Divider()
                                .padding(.horizontal)
                            
                            if userSession.hasStudentRole {
                                // Bereits beigetreten - Status und Info
                                HStack(spacing: 15) {
                                    // Icon mit Gradient und Häkchen
                                    ZStack {
                                        Circle()
                                            .fill(LinearGradient(
                                                gradient: Gradient(colors: [Color.brown.opacity(0.8), Color.brown.opacity(0.6)]),
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            ))
                                            .frame(width: 42, height: 42)
                                            .shadow(color: Color.brown.opacity(0.3), radius: 3, x: 0, y: 2)
                                        
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 18))
                                            .foregroundColor(.white)
                                    }
                                    
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Als Schüler beigetreten")
                                            .font(.system(size: 17, weight: .semibold))
                                            .foregroundColor(.primary)
                                        
                                        Text("Klasse im Klassen-Tab verfügbar")
                                            .font(.system(size: 14))
                                            .foregroundColor(.secondary)
                                    }
                                    
                                    Spacer()
                                }
                                .padding(.vertical, 12)
                                .padding(.horizontal, 16)
                            } else {
                                // Button zum Beitreten
                                Button(action: {
                                    showJoinClassSheet = true
                                }) {
                                    HStack(spacing: 15) {
                                        // Icon mit Gradient
                                        ZStack {
                                            Circle()
                                                .fill(LinearGradient(
                                                    gradient: Gradient(colors: [Color.brown.opacity(0.8), Color.brown.opacity(0.6)]),
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                ))
                                                .frame(width: 42, height: 42)
                                                .shadow(color: Color.brown.opacity(0.3), radius: 3, x: 0, y: 2)
                                            
                                            Image(systemName: "person.badge.plus")
                                                .font(.system(size: 18))
                                                .foregroundColor(.white)
                                        }
                                        
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text("Als Schüler beitreten")
                                                .font(.system(size: 17, weight: .semibold))
                                                .foregroundColor(.primary)
                                            
                                            Text("Klassen-Code eingeben")
                                                .font(.system(size: 14))
                                                .foregroundColor(.secondary)
                                        }
                                        
                                        Spacer()
                                        
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(.gray)
                                    }
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 16)
                                    .contentShape(Rectangle())
                                }
                            }
                        }
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(UIColor.secondarySystemGroupedBackground))
                                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
                        )
                        .padding(.horizontal)
                        .padding(.top, 20)
                        
                        // Konto-Karte
                        VStack(alignment: .leading, spacing: 0) {
                            // Header
                            Text("KONTO")
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                            
                            Divider()
                                .padding(.horizontal)
                            
                            // Abmelden-Button
                            Button(action: {
                                showLogoutConfirm = true
                            }) {
                                HStack(spacing: 15) {
                                    // Icon
                                    ZStack {
                                        Circle()
                                            .fill(Color.red.opacity(0.15))
                                            .frame(width: 42, height: 42)
                                        
                                        Image(systemName: "rectangle.portrait.and.arrow.right")
                                            .font(.system(size: 18))
                                            .foregroundColor(.red)
                                    }
                                    
                                    Text("Abmelden")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundColor(.red)
                                    
                                    Spacer()
                                }
                                .padding(.vertical, 12)
                                .padding(.horizontal, 16)
                                .contentShape(Rectangle())
                            }
                        }
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(UIColor.secondarySystemGroupedBackground))
                                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
                        )
                        .padding(.horizontal)
                        
                        // App-Version (optional, gibt der Seite mehr Professionalität)
                        Text("Version 1.0.0")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.top, 30)
                    }
                    .padding(.bottom, 30)
                }
            }
        }
        .sheet(isPresented: $showJoinClassSheet) {
            JoinClassSheet()
                .environmentObject(userSession)
        }
        .alert(isPresented: $showLogoutConfirm) {
            Alert(
                title: Text("Ausloggen"),
                message: Text("Möchtest du dich wirklich abmelden?"),
                primaryButton: .destructive(Text("Ausloggen")) {
                    onLogout()
                },
                secondaryButton: .cancel(Text("Abbrechen"))
            )
        }
        .navigationBarHidden(true)
    }
}

// Schlichtes Sheet zum Beitreten
struct JoinClassSheet: View {
    @Environment(\.presentationMode) var presentationMode
    @EnvironmentObject var userSession: UserSession
    @State private var classCode = ""
    @State private var errorMessage: String? = nil
    @State private var isJoining = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 30) {
                // Icon mit Titel
                VStack(spacing: 15) {
                    Image(systemName: "person.badge.plus")
                        .font(.system(size: 40))
                        .foregroundColor(.brown)
                    
                    Text("Als Schüler beitreten")
                        .font(.title2)
                        .fontWeight(.bold)
                }
                .padding(.top, 20)
                
                // Beschreibung
                Text("Gib deinen Klassencode ein, um auf Lernmaterialien zuzugreifen")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
                
                // Fehleranzeige
                if let errorMessage = errorMessage {
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundColor(.white)
                        .padding()
                        .background(Color.red)
                        .cornerRadius(8)
                }
                
                // Code-Eingabe
                VStack(spacing: 15) {
                    // Verbesserte OTP-Eingabe mit sichtbaren Zahlen
                    VisibleOTPTextField(code: $classCode)
                        .frame(height: 50)
                        .padding(.horizontal)
                    
                    Button(action: {
                        validateClassCode()
                    }) {
                        ZStack {
                            Rectangle()
                                .fill(classCode.count == 6 ? Color.brown : Color.gray.opacity(0.3))
                                .cornerRadius(10)
                                .frame(height: 50)
                            
                            if isJoining {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                Text("Beitreten")
                                    .font(.headline)
                                    .foregroundColor(.white)
                            }
                        }
                        .padding(.horizontal)
                    }
                    .disabled(classCode.count != 6 || isJoining)
                }
                
                Spacer()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Schließen") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
    }
    
    private func validateClassCode() {
        guard classCode.count == 6 else {
            errorMessage = "Bitte gib einen 6-stelligen Code ein."
            return
        }
        
        isJoining = true
        errorMessage = nil
        
        let db = Firestore.firestore()
        
        db.collection("classes")
            .whereField("accessCode", isEqualTo: classCode)
            .getDocuments { querySnapshot, error in
                DispatchQueue.main.async {
                    isJoining = false
                    
                    if let error = error {
                        self.errorMessage = "Fehler beim Überprüfen des Codes"
                        return
                    }
                    
                    if let document = querySnapshot?.documents.first {
                        let classId = document.documentID
                        
                        // Spezieller Fall: Lehrer tritt als Schüler bei
                        if self.userSession.joinClassAsTeacher(withCode: classId) {
                            // UI aktualisieren
                            NotificationCenter.default.post(
                                name: NSNotification.Name("RefreshStudentDashboard"),
                                object: nil
                            )
                            
                            // Settings-Sheet schließen nach erfolgreichem Beitritt
                            self.presentationMode.wrappedValue.dismiss()
                        } else {
                            self.errorMessage = "Du bist dieser Klasse bereits beigetreten"
                        }
                    } else {
                        self.errorMessage = "Ungültiger Klassencode"
                    }
                }
            }
    }
}

// Verbesserte OTP Textfeld-Komponente mit sichtbaren Zahlen
struct VisibleOTPTextField: View {
    @Binding var code: String
    @FocusState private var isTextFieldFocused: Bool
    
    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<6, id: \.self) { index in
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(getColor(for: index), lineWidth: 2)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color(UIColor.systemBackground))
                        )
                        .frame(width: 45, height: 55)
                    
                    if index < code.count {
                        // Die Textfarbe auf schwarz oder dunkelgrau setzen
                        Text(String(Array(code)[index]))
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.primary) // Wichtig: Verwende .primary statt .white!
                    }
                }
            }
        }
        .overlay(
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .focused($isTextFieldFocused)
                .opacity(0.01) // Fast unsichtbar, aber immer noch aktiv
                .onChange(of: code) { newValue in
                    // Begrenze auf 6 Ziffern und filtere Nicht-Ziffern heraus
                    code = String(newValue.filter { "0123456789".contains($0) }.prefix(6))
                }
        )
        .onTapGesture {
            isTextFieldFocused = true
        }
    }
    
    private func getColor(for index: Int) -> Color {
        if index < code.count {
            return Color.brown // Hervorgehobene Farbe für ausgefüllte Felder
        } else if index == code.count {
            return Color.gray.opacity(0.5) // Aktives Feld
        } else {
            return Color.gray.opacity(0.3) // Inaktives Feld
        }
    }
}
#endif
