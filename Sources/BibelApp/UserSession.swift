#if canImport(SwiftUI)
import SwiftUI
import FirebaseAuth
import FirebaseFirestore
import FirebaseMessaging
import Combine

class UserSession: ObservableObject {
    // --- Bestehende Properties ---
    @Published var isLoggedIn: Bool = false
    @Published var role: String? = nil
    @Published var schoolID: String? = nil
    @Published var classIDs: [String] = []
    @Published var isEventMode: Bool = false { didSet { savedEventMode = isEventMode } }
    @Published var isEventAdmin: Bool = false { didSet { savedEventAdmin = isEventAdmin } }
    @Published var adminSchoolIDs: [String] = []
    @Published var isSchoolAdmin: Bool = false
    
    // --- NEU: Properties für jede Spezialfunktion ---
    @Published var hasReadersGroupAccess: Bool = false
    @Published var isBetaTester: Bool = false
    
    // --- NEU: Property für Lehrer mit Schülerrolle ---
    @Published var hasStudentRole: Bool = false {
        didSet { UserDefaults.standard.set(hasStudentRole, forKey: "hasStudentRole") }
    }

    // --- Computed Property für SuperAdmin (unverändert) ---
    var isSuperAdmin: Bool {
        if let email = Auth.auth().currentUser?.email {
            return email.lowercased() == "philobatiryanny1@gmail.com"
        }
        return false
    }
    
    // --- Private Properties für die Datenspeicherung (unverändert) ---
    private var savedClassIDs: [String] {
        get { UserDefaults.standard.array(forKey: "savedClassIDs") as? [String] ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "savedClassIDs") }
    }
    private var savedSchoolID: String? {
        get { UserDefaults.standard.string(forKey: "selectedSchoolID") }
        set {
            if let v = newValue {
                UserDefaults.standard.set(v, forKey: "selectedSchoolID")
            } else {
                UserDefaults.standard.removeObject(forKey: "selectedSchoolID")
            }
        }
    }
    private var savedAdminSchoolIDs: [String] {
        get { UserDefaults.standard.array(forKey: "adminSchoolIDs") as? [String] ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "adminSchoolIDs") }
    }
    private var savedEventMode: Bool {
        get { UserDefaults.standard.bool(forKey: "isEventMode") }
        set { UserDefaults.standard.set(newValue, forKey: "isEventMode") }
    }
    private var savedEventAdmin: Bool {
        get { UserDefaults.standard.bool(forKey: "isEventAdmin") }
        set { UserDefaults.standard.set(newValue, forKey: "isEventAdmin") }
    }
    
    init() {
        self.isEventMode = UserDefaults.standard.bool(forKey: "isEventMode")
        self.isEventAdmin = UserDefaults.standard.bool(forKey: "isEventAdmin")
        self.isLoggedIn = isEventMode || UserDefaults.standard.bool(forKey: "isLoggedIn")
        self.classIDs = savedClassIDs
        self.schoolID = savedSchoolID
        self.adminSchoolIDs = savedAdminSchoolIDs
        self.hasStudentRole = UserDefaults.standard.bool(forKey: "hasStudentRole")
        updateSchoolAdminStatus()
        
        if !isEventMode {
            if let currentUser = Auth.auth().currentUser {
                fetchUserDetails(for: currentUser.uid) { success in
                    DispatchQueue.main.async {
                        self.isLoggedIn = success
                        UserDefaults.standard.set(success, forKey: "isLoggedIn")
                    }
                }
            } else {
                self.isLoggedIn = !classIDs.isEmpty
                if self.isLoggedIn { self.role = "student"; UserDefaults.standard.set(true, forKey: "isLoggedIn") }
            }
        }
    }
    
    // MARK: - Berechtigungslogik
    
    private func fetchUserDetails(for userId: String, completion: @escaping (Bool) -> Void) {
        let db = Firestore.firestore()
        db.collection("users").document(userId).getDocument { document, error in
            if let error = error {
                print("Fehler beim Abrufen der Benutzerdaten: \(error.localizedDescription)")
                self.resetSession()
                completion(false)
                return
            }
            guard let document = document, document.exists, let data = document.data() else {
                print("Dokument nicht vorhanden oder Daten unvollständig")
                self.resetSession()
                completion(false)
                return
            }
            
            DispatchQueue.main.async {
                self.role = data["role"] as? String
                
                if let schoolIDs = data["schoolIDs"] as? [String], !schoolIDs.isEmpty {
                    if let savedID = self.savedSchoolID, schoolIDs.contains(savedID) { self.schoolID = savedID }
                    else { self.schoolID = schoolIDs[0]; self.savedSchoolID = self.schoolID }
                } else if let singleSchoolID = data["schoolID"] as? String {
                    self.schoolID = singleSchoolID; self.savedSchoolID = singleSchoolID
                }

                if self.role == "admin" {
                    self.loadAdminSchoolAccess(userId: userId)
                } else {
                    self.updateSchoolAdminStatus()
                }
                
                // ERWEITERT: Ruft die zentrale Prüfung für alle Zusatzfunktionen auf
                if let email = Auth.auth().currentUser?.email {
                    self.checkAllSpecialFeatures(for: email)
                }
                
                completion((self.role != nil && self.schoolID != nil) || self.isSuperAdmin)
            }
        }
    }
    
    private func checkAllSpecialFeatures(for email: String) {
        checkFeatureAccess(for: email, featureName: "readersGroup") { hasAccess in
            self.hasReadersGroupAccess = hasAccess
            print("✅ Lesegruppe-Zugriff für \(email): \(hasAccess)")
        }
        
        checkFeatureAccess(for: email, featureName: "betaTesters") { hasAccess in
            self.isBetaTester = hasAccess
            print("✅ Beta-Tester-Zugriff für \(email): \(hasAccess)")
        }
    }

    private func checkFeatureAccess(for email: String, featureName: String, completion: @escaping (Bool) -> Void) {
        let db = Firestore.firestore()
        let featureDocRef = db.collection("special_features").document(featureName)

        featureDocRef.getDocument { document, error in
            DispatchQueue.main.async {
                if let document = document, document.exists,
                   let data = document.data(),
                   let authorizedUsers = data["authorized_users"] as? [String] {
                    let hasAccess = authorizedUsers.contains(where: { $0.caseInsensitiveCompare(email) == .orderedSame })
                    completion(hasAccess)
                } else {
                    completion(false)
                }
            }
        }
    }
    
    // MARK: - Session Management

    func logout() {
        // NEU: Vor dem Logout alle Push-Tokens deaktivieren
        let classesToDeactivate = classIDs // Speichern, bevor sie zurückgesetzt werden
        
        if !classesToDeactivate.isEmpty {
            deactivateAllPushTokens(for: classesToDeactivate)
            
            // Kurze Verzögerung, um sicherzustellen, dass die Deaktivierung Zeit hat
            let semaphore = DispatchSemaphore(value: 0)
            DispatchQueue.global().async {
                Thread.sleep(forTimeInterval: 0.3)
                semaphore.signal()
            }
            _ = semaphore.wait(timeout: .now() + 0.5)
            
            print("🔔 Push-Token-Deaktivierung für \(classesToDeactivate.count) Klassen abgeschlossen")
        }

        if Auth.auth().currentUser != nil {
            try? Auth.auth().signOut()
        }
        
        DispatchQueue.main.async {
            self.isLoggedIn = false
            self.role = nil
            self.schoolID = nil
            self.classIDs = []
            self.adminSchoolIDs = []
            self.isSchoolAdmin = false
            // NEU: Berechtigungen zurücksetzen
            self.hasReadersGroupAccess = false
            self.isBetaTester = false
            self.hasStudentRole = false
            
            self.savedClassIDs = []
            self.savedAdminSchoolIDs = []
            UserDefaults.standard.removeObject(forKey: "selectedSchoolID")
            UserDefaults.standard.removeObject(forKey: "adminSchoolIDs")
            UserDefaults.standard.removeObject(forKey: "hasStudentRole")
        }
        self.isEventMode = false
        self.isEventAdmin = false
        UserDefaults.standard.removeObject(forKey: "isEventMode")
        UserDefaults.standard.removeObject(forKey: "isEventAdmin")
        UserDefaults.standard.removeObject(forKey: "isLoggedIn")
        UserDefaults.standard.synchronize()
    }
    
    // NEU: Methode zur direkten Deaktivierung aller Push-Tokens
    private func deactivateAllPushTokens(for classIDs: [String]) {
        let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        
        for classID in classIDs {
            print("🚫 Deaktiviere Push-Token für Klasse: \(classID)")
            
            Firestore.firestore().collection("classes")
                .document(classID)
                .collection("studentTokens")
                .document(deviceID)
                .updateData([
                    "isActive": false,
                    "deactivatedAt": FieldValue.serverTimestamp()
                ]) { error in
                    if let error = error {
                        print("❌ Fehler beim Deaktivieren des Push-Tokens für Klasse \(classID): \(error.localizedDescription)")
                    } else {
                        print("✅ Push-Token für Klasse \(classID) erfolgreich deaktiviert")
                    }
                }
            
            // Token-Referenz entfernen
            UserDefaults.standard.removeObject(forKey: "studentClass-\(classID)")
        }
        
        // Benachrichtigung für die StudentDashboardView (für Kompatibilität)
        NotificationCenter.default.post(
            name: NSNotification.Name("DeactivateAllPushTokens"),
            object: nil,
            userInfo: ["classIDs": classIDs]
        )
    }
    
    private func resetSession() {
        DispatchQueue.main.async {
            self.isLoggedIn = false
            self.role = nil
            self.schoolID = nil
            self.adminSchoolIDs = []
            self.isSchoolAdmin = false
            // NEU: Berechtigungen zurücksetzen
            self.hasReadersGroupAccess = false
            self.isBetaTester = false
            self.hasStudentRole = false
            
            if self.role != "student" {
                self.classIDs = []
                self.savedClassIDs = []
            }
        }
    }
    
    func checkAuthState() {
        if let currentUser = Auth.auth().currentUser {
            fetchUserDetails(for: currentUser.uid) { success in
                DispatchQueue.main.async {
                    self.isLoggedIn = success
                    if success {
                        print("Benutzer erfolgreich eingeloggt als \(self.role ?? "unbekannte Rolle")")
                    } else {
                        print("Benutzer konnte nicht vollständig eingeloggt werden")
                    }
                }
            }
        } else {
            if classIDs.isEmpty {
                resetSession()
            }
            print("Kein Firebase Benutzer eingeloggt")
        }
    }
    
    // MARK: - Unveränderte Hilfsfunktionen
    
    private func updateSchoolAdminStatus() {
        if isSuperAdmin {
            isSchoolAdmin = true
            return
        }
        if role != "admin" {
            isSchoolAdmin = false
            return
        }
        guard let currentSchool = schoolID else {
            isSchoolAdmin = false
            return
        }
        isSchoolAdmin = adminSchoolIDs.contains(currentSchool)
    }
    
    func addClass(id: String) {
        let isNewClass = !classIDs.contains(id)
        
        if isNewClass {
            classIDs.append(id)
            savedClassIDs = classIDs
            
            // NEU: Wenn eine neue Klasse hinzugefügt wird, Push-Token direkt registrieren
            registerPushTokenForClass(id)
        }
        
        // Wichtig: Nur den Role-Wechsel ausführen, wenn es kein Lehrer ist
        if role != "teacher" && role != "admin" {
            role = "student"
        }
        
        isLoggedIn = true
    }
    
    // NEU: Methode zur direkten Registrierung des Push-Tokens
    private func registerPushTokenForClass(_ classID: String) {
        guard let token = Messaging.messaging().fcmToken else {
            print("⚠️ Kein FCM-Token verfügbar für Klasse: \(classID)")
            return
        }
        
        print("📱 Registriere Push-Token direkt für Klasse: \(classID)")
        
        let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        let deviceName = UIDevice.current.name
        let deviceModel = UIDevice.current.model
        
        let tokenData: [String: Any] = [
            "token": token,
            "deviceID": deviceID,
            "deviceName": deviceName,
            "deviceModel": deviceModel,
            "createdAt": FieldValue.serverTimestamp(),
            "updatedAt": FieldValue.serverTimestamp(),
            "isActive": true,
            "platform": "iOS"
        ]
        
        // Direkt in Firestore speichern
        Firestore.firestore().collection("classes")
            .document(classID)
            .collection("studentTokens")
            .document(deviceID)
            .setData(tokenData, merge: true) { error in
                if let error = error {
                    print("❌ Fehler beim Registrieren des Push-Tokens: \(error.localizedDescription)")
                } else {
                    print("✅ Push-Token für Klasse \(classID) erfolgreich gespeichert")
                    
                    // Lokale Referenz speichern
                    UserDefaults.standard.set(true, forKey: "studentClass-\(classID)")
                }
            }
        
        // Trotzdem noch die Notification senden (für Kompatibilität)
        NotificationCenter.default.post(
            name: NSNotification.Name("RegisterPushTokenForClass"),
            object: nil,
            userInfo: ["classID": classID]
        )
    }
    
    // NEU: Funktion für Lehrer, die als Schüler beitreten
    func joinClassAsTeacher(withCode code: String) -> Bool {
        guard !classIDs.contains(code) else { return false }
        
        // Class beitreten wie ein Schüler
        classIDs.append(code)
        savedClassIDs = classIDs
        
        // NEU: Direkt Push-Token registrieren
        registerPushTokenForClass(code)
        print("📱 Push-Token-Registrierung für Lehrer-als-Schüler in Klasse \(code) initiiert")
        
        // Aber den Lehrerstatus beibehalten und hasStudentRole aktivieren
        hasStudentRole = true
        isLoggedIn = true
        
        return true
    }
    
    private func loadAdminSchoolAccess(userId: String) {
        let db = Firestore.firestore()
        db.collection("adminSchoolAccess").whereField("adminUserId", isEqualTo: userId).getDocuments { snapshot, error in
            if let error = error {
                print("Fehler beim Laden der Admin-Berechtigungen: \(error.localizedDescription)")
                DispatchQueue.main.async { self.updateSchoolAdminStatus() }
                return
            }
            
            if let document = snapshot?.documents.first, let allowedSchools = document["allowedSchoolIds"] as? [String] {
                DispatchQueue.main.async {
                    self.adminSchoolIDs = allowedSchools
                    self.savedAdminSchoolIDs = allowedSchools
                    self.updateSchoolAdminStatus()
                }
            } else {
                DispatchQueue.main.async {
                    self.adminSchoolIDs = []
                    self.savedAdminSchoolIDs = []
                    self.updateSchoolAdminStatus()
                }
            }
        }
    }
    
    func setSchoolID(_ id: String) {
        DispatchQueue.main.async {
            self.schoolID = id
            self.savedSchoolID = id
            self.updateSchoolAdminStatus()
        }
    }

    func setEventMode(isAdmin: Bool) {
        DispatchQueue.main.async {
            self.isEventMode = true
            self.isEventAdmin = isAdmin
            self.isLoggedIn = true
            
            UserDefaults.standard.set(true, forKey: "isEventMode")
            UserDefaults.standard.set(isAdmin, forKey: "isEventAdmin")
            UserDefaults.standard.synchronize()
        }
    }
}
#endif
