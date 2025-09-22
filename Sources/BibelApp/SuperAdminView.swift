#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore

struct SuperAdminView: View {
    @EnvironmentObject var userSession: UserSession
    @State private var errorMessage: String? = nil
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink(destination: SpecialFeaturesListView()) {
                        SettingsRow(
                            title: "Zusatzfunktionen verwalten",
                            subtitle: "Berechtigungen für Spezialmodule",
                            icon: "sparkles",
                            iconColor: .yellow
                        )
                    }
                    
                    NavigationLink(destination: AdminSchoolAccessView()) {
                        SettingsRow(
                            title: "Admin-Schulzugriff verwalten",
                            subtitle: "Berechtigungen für Schulzugriffe zuweisen",
                            icon: "building.2",
                            iconColor: .blue
                        )
                    }
                } header: {
                    Text("Globale Berechtigungen")
                }
                
                if let error = errorMessage {
                    Section { Text(error).foregroundColor(.red) }
                }
            }
            .navigationTitle("System-Administration")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// Neue separate View für die Admin-Schulzuweisung
struct AdminSchoolAccessView: View {
    @EnvironmentObject var userSession: UserSession
    @State private var schools: [SchoolData] = []
    @State private var admins: [AdminData] = []
    @State private var selectedAdmin: AdminData? = nil
    @State private var selectedSchoolIds: [String] = []
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    @State private var showSuccessAlert = false
    
    // Interne Datenmodelle
    struct SchoolData: Identifiable, Hashable { let id: String, name: String }
    struct AdminData: Identifiable, Hashable { let id: String, name: String, email: String }
    
    var body: some View {
        Form {
            Section {
                if isLoading {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                } else {
                    Picker("Admin", selection: $selectedAdmin) {
                        Text("Bitte wählen").tag(nil as AdminData?)
                        ForEach(admins) { admin in
                            Text(admin.name + " (" + admin.email + ")").tag(admin as AdminData?)
                        }
                    }
                    .onChange(of: selectedAdmin) { newValue in
                        if let admin = newValue { loadAdminSchools(adminId: admin.id) }
                        else { selectedSchoolIds = [] }
                    }
                }
            } header: {
                Text("Admin auswählen")
            }
            
            if selectedAdmin != nil {
                Section {
                    ForEach(schools) { school in
                        HStack {
                            Text(school.name)
                            Spacer()
                            Image(systemName: selectedSchoolIds.contains(school.id) ? "checkmark.square.fill" : "square")
                                .foregroundColor(.blue)
                                .onTapGesture { toggleSchoolSelection(schoolId: school.id) }
                        }
                    }
                } header: {
                    Text("Schulen für \(selectedAdmin?.name ?? "")")
                }
                
                Section {
                    Button(action: saveAdminSchoolAccess) {
                        HStack {
                            Spacer()
                            Text("Admin-Berechtigungen speichern")
                                .bold()
                            Spacer()
                        }
                    }
                    .disabled(selectedAdmin == nil)
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .listRowInsets(EdgeInsets())
                    .padding()
                }
            }
            
            if let error = errorMessage {
                Section { Text(error).foregroundColor(.red) }
            }
        }
        .navigationTitle("Admin-Schulzugriff")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadData)
        .alert("Erfolgreich gespeichert", isPresented: $showSuccessAlert) {
            Button("OK", role: .cancel) { }
        }
    }
    
    // Die bestehenden Funktionen hierhin verschieben
    private func loadData() {
        isLoading = true
        errorMessage = nil
        let group = DispatchGroup()
        group.enter()
        loadSchools { group.leave() }
        group.enter()
        loadAdmins { group.leave() }
        group.notify(queue: .main) {
            self.isLoading = false
        }
    }
    
    private func loadSchools(completion: @escaping () -> Void) {
        let db = Firestore.firestore()
        db.collection("schools").getDocuments { snapshot, error in
            if let error = error {
                self.errorMessage = "Fehler beim Laden der Schulen: \(error.localizedDescription)"
                completion()
                return
            }
            
            var loadedSchools: [SchoolData] = []
            for document in snapshot?.documents ?? [] {
                if let name = document.data()["name"] as? String {
                    loadedSchools.append(SchoolData(id: document.documentID, name: name))
                }
            }
            
            DispatchQueue.main.async {
                self.schools = loadedSchools.sorted(by: { $0.name < $1.name })
                completion()
            }
        }
    }
    
    private func loadAdmins(completion: @escaping () -> Void) {
        let db = Firestore.firestore()
        db.collection("users")
            .whereField("role", isEqualTo: "admin")
            .getDocuments { snapshot, error in
                if let error = error {
                    self.errorMessage = "Fehler beim Laden der Admins: \(error.localizedDescription)"
                    completion()
                    return
                }
                
                var loadedAdmins: [AdminData] = []
                for document in snapshot?.documents ?? [] {
                    let data = document.data()
                    if let name = data["name"] as? String,
                       let email = data["email"] as? String {
                        loadedAdmins.append(AdminData(id: document.documentID, name: name, email: email))
                    }
                }
                
                DispatchQueue.main.async {
                    self.admins = loadedAdmins.sorted(by: { $0.name < $1.name })
                    completion()
                }
            }
    }
    
    private func loadAdminSchools(adminId: String) {
        isLoading = true
        let db = Firestore.firestore()
        db.collection("adminSchoolAccess")
            .whereField("adminUserId", isEqualTo: adminId)
            .getDocuments { snapshot, error in
                DispatchQueue.main.async {
                    self.isLoading = false
                    
                    if let error = error {
                        self.errorMessage = "Fehler beim Laden der Admin-Berechtigungen: \(error.localizedDescription)"
                        return
                    }
                    
                    if let document = snapshot?.documents.first,
                       let allowedSchools = document["allowedSchoolIds"] as? [String] {
                        self.selectedSchoolIds = allowedSchools
                    } else {
                        self.selectedSchoolIds = []
                    }
                }
            }
    }
    
    private func toggleSchoolSelection(schoolId: String) {
        if selectedSchoolIds.contains(schoolId) {
            selectedSchoolIds.removeAll { $0 == schoolId }
        } else {
            selectedSchoolIds.append(schoolId)
        }
    }
    
    private func saveAdminSchoolAccess() {
        guard let admin = selectedAdmin else { return }
        
        isLoading = true
        errorMessage = nil
        
        let db = Firestore.firestore()
        
        db.collection("adminSchoolAccess")
            .whereField("adminUserId", isEqualTo: admin.id)
            .getDocuments { snapshot, error in
                if let error = error {
                    DispatchQueue.main.async {
                        self.isLoading = false
                        self.errorMessage = "Fehler beim Überprüfen der Admin-Berechtigungen: \(error.localizedDescription)"
                    }
                    return
                }
                
                let data: [String: Any] = [
                    "adminUserId": admin.id,
                    "adminName": admin.name,
                    "allowedSchoolIds": self.selectedSchoolIds,
                    "updatedAt": Timestamp(date: Date())
                ]
                
                if let document = snapshot?.documents.first {
                    document.reference.updateData(data) { error in
                        DispatchQueue.main.async {
                            self.isLoading = false
                            if let error = error {
                                self.errorMessage = "Fehler beim Aktualisieren der Admin-Berechtigungen: \(error.localizedDescription)"
                            } else {
                                self.showSuccessAlert = true
                            }
                        }
                    }
                } else {
                    db.collection("adminSchoolAccess").addDocument(data: data) { error in
                        DispatchQueue.main.async {
                            self.isLoading = false
                            if let error = error {
                                self.errorMessage = "Fehler beim Speichern der Admin-Berechtigungen: \(error.localizedDescription)"
                            } else {
                                self.showSuccessAlert = true
                            }
                        }
                    }
                }
            }
    }
}
#endif
