#if canImport(SwiftUI)
import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct SchoolRegistrationView: View {
    // MARK: - Properties
    @Environment(\.dismiss) var dismiss

    @State private var schoolName = ""
    @State private var schoolAddress = ""
    @State private var adminEmail = ""
    @State private var adminPassword = ""
    @State private var adminName = ""
    @State private var errorMessage: String? = nil
    @State private var isLoading = false
    @State private var showContent = false
    @State private var registrationSuccess = false
    @FocusState private var focusedField: Field?

    enum Field {
        case schoolName, schoolAddress, adminName, adminEmail, adminPassword
    }

    var body: some View {
        NavigationView {
            ZStack {
                // Hintergrund
                LinearGradient(
                    gradient: Gradient(colors: [Color.white, Color.brown]),
                    startPoint: UnitPoint.top,
                    endPoint: UnitPoint.bottom
                )
                .ignoresSafeArea()

                // Erfolgsbildschirm
                if registrationSuccess {
                    SuccessView(
                        schoolName: schoolName,
                        adminEmail: adminEmail,
                        adminPassword: adminPassword,
                        onDismiss: { dismiss() }
                    )
                    #if !SKIP
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    #endif
                } else {
                    // Inhalt
                    ScrollView {
                        VStack(spacing: 20) {
                            // Header
                            VStack(spacing: 15) {
                                Image(systemName: "building.2.fill")
                                    .font(.system(size: 35))
                                    .foregroundColor(Color.white)
                                    .padding(20)
                                    .background(
                                        Circle()
                                            .fill(Color.white.opacity(0.15))
                                            .frame(width: 90, height: 90)
                                    )
                                    .shadow(color: Color.brown.opacity(0.3), radius: 5)

                                Text("Neue Schule registrieren")
                                    .font(.title2.bold())
                                    .foregroundColor(Color.white)
                                    .padding(.top, 5)

                                Text("Erstelle eine neue Schule und einen Administrator-Account")
                                    .font(.subheadline)
                                    .foregroundColor(Color.white.opacity(0.8))
                                    .multilineTextAlignment(.center)
                                    .padding(Edge.Set.horizontal)
                            }
                            .padding(Edge.Set.top, 20)
                            .padding(Edge.Set.bottom, 10)
                            #if !SKIP
                            .offset(y: showContent ? 0 : 20)
                            .opacity(showContent ? 1 : 0)
                            #endif

                            // Hauptinhalt
                            VStack(spacing: 20) {
                                // Schulinformationen
                                GlassGroupBox(title: "Schulinformationen") {
                                    VStack(spacing: 15) {
                                        ModernTextField(
                                            placeholder: "Schulname",
                                            text: $schoolName,
                                            icon: "building.2",
                                            isSecure: false
                                        )
                                        #if !SKIP
                                        .focused($focusedField, equals: .schoolName)
                                        .submitLabel(SubmitLabel.next)
                                        .onSubmit { focusedField = .schoolAddress }
                                        #endif

                                        ModernTextField(
                                            placeholder: "Schuladresse",
                                            text: $schoolAddress,
                                            icon: "mappin.and.ellipse",
                                            isSecure: false
                                        )
                                        #if !SKIP
                                        .focused($focusedField, equals: .schoolAddress)
                                        .submitLabel(SubmitLabel.next)
                                        .onSubmit { focusedField = .adminName }
                                        #endif
                                    }
                                }

                                // Administrator-Account
                                GlassGroupBox(title: "Administrator-Account") {
                                    VStack(spacing: 15) {
                                        ModernTextField(
                                            placeholder: "Name",
                                            text: $adminName,
                                            icon: "person.fill",
                                            isSecure: false
                                        )
                                        #if !SKIP
                                        .focused($focusedField, equals: .adminName)
                                        .submitLabel(SubmitLabel.next)
                                        .onSubmit { focusedField = .adminEmail }
                                        #endif

                                        ModernTextField(
                                            placeholder: "E-Mail",
                                            text: $adminEmail,
                                            icon: "envelope.fill",
                                            isSecure: false
                                        )
                                        // ⇣ explizite Typen, damit Skip die Owner erkennt
                                        #if !SKIP
                                        .autocapitalization(UITextAutocapitalizationType.none)
                                        .keyboardType(UIKeyboardType.emailAddress)
                                        .focused($focusedField, equals: .adminEmail)
                                        .submitLabel(SubmitLabel.next)
                                        .onSubmit { focusedField = .adminPassword }
                                        #endif

                                        ModernSecureField(
                                            placeholder: "Passwort",
                                            text: $adminPassword
                                        )
                                        #if !SKIP
                                        .focused($focusedField, equals: .adminPassword)
                                        .submitLabel(SubmitLabel.done)
                                        .onSubmit {
                                            if isFormValid { registerSchoolAndAdmin() }
                                        }
                                        #endif
                                    }
                                }

                                // Fehlermeldung
                                if let errorText = errorMessage {
                                    Text(errorText)
                                        .font(.caption)
                                        .foregroundColor(Color.white)
                                        .padding(Edge.Set.horizontal, 10)
                                        .padding(Edge.Set.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8)
                                                .fill(Color.red.opacity(0.8))
                                        )
                                        .padding(Edge.Set.horizontal)
                                }

                                // Registrieren-Button
                                Button(action: registerSchoolAndAdmin) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(
                                                LinearGradient(
                                                    gradient: Gradient(colors: [Color.brown, Color.brown.opacity(0.8)]),
                                                    startPoint: UnitPoint.leading,
                                                    endPoint: UnitPoint.trailing
                                                )
                                            )
                                            .frame(height: 50)
                                            .shadow(color: Color.brown.opacity(0.3), radius: 5, x: 0, y: 3)

                                        if isLoading {
                                            // Keep it simple (kein .tint nötig)
                                            ProgressView()
                                                .scaleEffect(1.0)
                                        } else {
                                            HStack {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.system(size: 16))
                                                Text("Schule registrieren")
                                                    .font(.headline)
                                            }
                                            .foregroundColor(Color.white)
                                        }
                                    }
                                }
                                .padding(Edge.Set.horizontal)
                                .padding(Edge.Set.top, 10)
                                .disabled(isLoading || !isFormValid)
                                .opacity(isFormValid ? 1.0 : 0.6)
                            }
                            .padding(Edge.Set.vertical, 25)
                            .padding(Edge.Set.horizontal, 20)
                            .background(
                                RoundedRectangle(cornerRadius: 25)
                                    .fill(Color.black.opacity(0.35))
                                    .background(
                                        RoundedRectangle(cornerRadius: 25)
                                            .fill(Color.white.opacity(0.08))
                                            #if !SKIP
                                            .blur(radius: 0.5)
                                            #endif
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 25)
                                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                                    )
                                    .shadow(color: Color.black.opacity(0.2), radius: 10, x: 0, y: 5)
                            )
                            .padding(Edge.Set.horizontal)
                            #if !SKIP
                            .offset(y: showContent ? 0 : 30)
                            .opacity(showContent ? 1 : 0)
                            #endif

                            Spacer(minLength: 30)
                        }
                    }
                    .onTapGesture { focusedField = nil } // Tastatur schließen
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                            .foregroundColor(Color.white)
                            .padding(8)
                            .background(Color.black.opacity(0.3))
                            .clipShape(Circle())
                    }
                }
            }
            .onAppear {
                #if !SKIP
                withAnimation(.easeOut(duration: 0.8)) { showContent = true }
                #else
                showContent = true
                #endif
            }
        }
    }

    // MARK: - Computed
    private var isFormValid: Bool {
        !schoolName.isEmpty &&
        !schoolAddress.isEmpty &&
        !adminName.isEmpty &&
        !adminEmail.isEmpty &&
        !adminPassword.isEmpty &&
        adminPassword.count >= 6
    }

    // MARK: - Methods
    private func registerSchoolAndAdmin() {
        isLoading = true
        errorMessage = nil

        // 1) Admin-Account
        Auth.auth().createUser(withEmail: adminEmail, password: adminPassword) { authResult, error in
            if let error = error {
                isLoading = false
                errorMessage = "Fehler bei der Registrierung: \(error.localizedDescription)"
                return
            }

            guard let userId = authResult?.user.uid else {
                isLoading = false
                errorMessage = "Fehler beim Erstellen des Accounts"
                return
            }

            let db = Firestore.firestore()

            // 2) Schule (ID vorab)
            let schoolRef = db.collection("schools").document()
            let schoolId = schoolRef.documentID

            let schoolData: [String: Any] = [
                "name": schoolName,
                "address": schoolAddress,
                "createdAt": FieldValue.serverTimestamp(),
                "adminId": userId,
                "authorizedUsers": [userId],
                "status": "active"
            ]

            schoolRef.setData(schoolData) { error in
                if let error = error {
                    isLoading = false
                    errorMessage = "Fehler beim Erstellen der Schule: \(error.localizedDescription)"
                    authResult?.user.delete()
                    return
                }

                // 3) Benutzerprofil mit bekannter schoolId
                let userData: [String: Any] = [
                    "email": adminEmail,
                    "name": adminName,
                    "role": "admin",
                    "schoolIDs": [schoolId],
                    "createdAt": FieldValue.serverTimestamp()
                ]

                db.collection("users").document(userId).setData(userData) { error in
                    if let error = error {
                        isLoading = false
                        errorMessage = "Fehler beim Erstellen des Benutzerprofils: \(error.localizedDescription)"
                        schoolRef.delete()
                        authResult?.user.delete()
                        return
                    }

                    // 4) Admin-Berechtigung
                    let adminAccessData: [String: Any] = [
                        "adminUserId": userId,
                        "adminName": adminName,
                        "allowedSchoolIds": [schoolId],
                        "updatedAt": FieldValue.serverTimestamp()
                    ]

                    db.collection("adminSchoolAccess").document().setData(adminAccessData) { error in
                        isLoading = false
                        if let error = error {
                            errorMessage = "Fehler beim Einrichten der Admin-Berechtigungen: \(error.localizedDescription)"
                            return
                        }
                        #if !SKIP
                        withAnimation { registrationSuccess = true }
                        #else
                        registrationSuccess = true
                        #endif
                    }
                }
            }
        }
    }
}

// MARK: - Erfolgsansicht
struct SuccessView: View {
    let schoolName: String
    let adminEmail: String
    let adminPassword: String
    let onDismiss: () -> Void

    @State private var showContent = false

    var body: some View {
        ScrollView {
            VStack(spacing: 25) {
                // Erfolgssymbol
                ZStack {
                    Circle()
                        .fill(Color.green.opacity(0.2))
                        .frame(width: 110, height: 110)

                    Circle()
                        .fill(Color.green.opacity(0.4))
                        .frame(width: 90, height: 90)

                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 60))
                        .foregroundColor(Color.green)
                }
                #if !SKIP
                .scaleEffect(showContent ? 1.0 : 0.5)
                .opacity(showContent ? 1.0 : 0)
                #endif

                Text("Herzlichen Glückwunsch!")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(Color.white)
                    .multilineTextAlignment(.center)
                    .padding(Edge.Set.top, 10)
                    #if !SKIP
                    .opacity(showContent ? 1.0 : 0)
                    .offset(y: showContent ? 0 : 20)
                    #endif

                VStack(spacing: 15) {
                    Text("Ihre Schule wurde erfolgreich registriert!")
                        .font(.headline)
                        .foregroundColor(Color.white)

                    Text(schoolName)
                        .font(.title3)
                        .fontWeight(.bold)
                        .foregroundColor(Color.white)
                        .padding(Edge.Set.vertical, 5)

                    // Infos
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Administrator-Zugangsdaten:")
                            .font(.subheadline)
                            .foregroundColor(Color.secondary)

                        HStack {
                            Text("E-Mail:")
                                .font(.subheadline)
                                .foregroundColor(Color.secondary)

                            Spacer()

                            Text(adminEmail)
                                .font(.subheadline)
                                .foregroundColor(Color.primary)
                                .lineLimit(1)
                                .truncationMode(Text.TruncationMode.middle)
                        }

                        HStack {
                            Text("Passwort:")
                                .font(.subheadline)
                                .foregroundColor(Color.secondary)

                            Spacer()

                            Text("••••••••")
                                .font(.subheadline)
                                .foregroundColor(Color.primary)
                        }
                    }
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.white.opacity(0.1))
                    )
                    .padding(Edge.Set.vertical, 5)

                    Text("Sie können sich jetzt mit diesen Zugangsdaten anmelden und Ihre Schule verwalten.")
                        .font(.subheadline)
                        .foregroundColor(Color.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(Edge.Set.horizontal)
                        .padding(Edge.Set.top, 5)
                }
                .frame(maxWidth: .infinity)
                .padding(Edge.Set.horizontal, 25)
                .padding(Edge.Set.vertical, 30)
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color.black.opacity(0.3))
                        .background(
                            RoundedRectangle(cornerRadius: 20)
                                .fill(Color.white.opacity(0.08))
                                #if !SKIP
                                .blur(radius: 0.5)
                                #endif
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 20)
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )
                )
                #if !SKIP
                .opacity(showContent ? 1.0 : 0)
                .offset(y: showContent ? 0 : 30)
                #endif

                // Button
                VStack(spacing: 15) {
                    Button(action: { onDismiss() }) {
                        Text("Jetzt anmelden")
                            .font(.headline)
                            .foregroundColor(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color.green)
                                    .shadow(color: Color.green.opacity(0.3), radius: 5, x: 0, y: 3)
                            )
                    }
                    .padding(Edge.Set.top, 5)
                }
                .padding(Edge.Set.horizontal, 30)
                .padding(Edge.Set.top, 10)
                #if !SKIP
                .opacity(showContent ? 1.0 : 0)
                .offset(y: showContent ? 0 : 20)
                #endif
            }
            .padding(Edge.Set.horizontal)
            .padding(Edge.Set.vertical, 40)
        }
        .onAppear {
            #if !SKIP
            withAnimation(.easeOut(duration: 0.8).delay(0.3)) { showContent = true }
            #else
            showContent = true
            #endif
        }
    }
}

// MARK: - Glasmorphismus Gruppenbeschriftung
struct GlassGroupBox<Content: View>: View {
    var title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(title)
                .font(.headline)
                .foregroundColor(Color.white)
            content
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 15)
                .fill(Color.white.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 15)
                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                )
        )
    }
}
#endif
