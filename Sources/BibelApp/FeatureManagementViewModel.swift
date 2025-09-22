#if canImport(SwiftUI)
//
//  FeatureManagementViewModel.swift
//  BibelApp
//
//  Created by Philobatir Yanny on 31.07.25.
//

import SwiftUI
import FirebaseFirestore
import Combine

// MARK: - ViewModel für die Funktionsverwaltung
// Dieses ViewModel kümmert sich um die gesamte Logik: Daten von Firestore laden,
// Benutzer hinzufügen und entfernen.
class FeatureManagementViewModel: ObservableObject {
    @Published var authorizedUsers: [String] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    private var db = Firestore.firestore()
    private var featureDocumentRef: DocumentReference

    // Der ViewModel erhält den Namen der Funktion, die er verwalten soll (z.B. "readersGroup")
    init(featureName: String) {
        self.featureDocumentRef = db.collection("special_features").document(featureName)
        fetchAuthorizedUsers()
    }

    func fetchAuthorizedUsers() {
        isLoading = true
        featureDocumentRef.getDocument { [weak self] documentSnapshot, error in
            DispatchQueue.main.async {
                self?.isLoading = false
                if let error = error {
                    self?.errorMessage = "Fehler beim Laden: \(error.localizedDescription)"
                    return
                }

                guard let document = documentSnapshot, document.exists,
                      let data = document.data(),
                      let users = data["authorized_users"] as? [String] else {
                    // Wenn das Dokument oder das Feld nicht existiert, ist die Liste leer.
                    self?.authorizedUsers = []
                    return
                }
                self?.authorizedUsers = users.sorted()
            }
        }
    }

    func addUser(email: String) {
        let cleanedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanedEmail.isEmpty, cleanedEmail.contains("@") else {
            self.errorMessage = "Bitte eine gültige E-Mail-Adresse eingeben."
            return
        }

        // 'arrayUnion' fügt das Element hinzu, falls es noch nicht existiert.
        featureDocumentRef.setData(["authorized_users": FieldValue.arrayUnion([cleanedEmail])], merge: true) { [weak self] error in
            if let error = error {
                DispatchQueue.main.async {
                    self?.errorMessage = "Fehler beim Hinzufügen: \(error.localizedDescription)"
                }
            } else {
                // Erfolgreich, Liste neu laden, um die Änderung anzuzeigen
                self?.fetchAuthorizedUsers()
            }
        }
    }

    func removeUser(at offsets: IndexSet) {
        for index in offsets {
            let userEmail = authorizedUsers[index]
            // 'arrayRemove' entfernt alle Instanzen des Werts aus dem Array.
            featureDocumentRef.updateData(["authorized_users": FieldValue.arrayRemove([userEmail])]) { [weak self] error in
                if let error = error {
                    DispatchQueue.main.async {
                        self?.errorMessage = "Fehler beim Entfernen: \(error.localizedDescription)"
                    }
                } else {
                    // Erfolgreich, Liste neu laden
                    self?.fetchAuthorizedUsers()
                }
            }
        }
    }
}


// MARK: - View für die Funktionsverwaltung
// Diese View ist die Benutzeroberfläche. Sie verwendet das ViewModel, um Daten
// anzuzeigen und Aktionen (Hinzufügen/Löschen) auszulösen.
struct FeatureManagementView: View {
    @StateObject private var viewModel: FeatureManagementViewModel
    
    @State private var showingAddUserAlert = false
    @State private var newUserEmail = ""
    @Environment(\.dismiss) private var dismiss: DismissAction   // << typisiert

    let title: String // Der Anzeigename für die Navigationsleiste (z.B. "Lesungen")

    // Die View wird mit dem Funktionsnamen und dem Anzeigenamen initialisiert.
    init(featureName: String, title: String) {
        self.title = title
        // Das ViewModel wird hier mit dem spezifischen Funktionsnamen erstellt.
        _viewModel = StateObject(wrappedValue: FeatureManagementViewModel(featureName: featureName))
    }

    var body: some View {
        ZStack {
            if viewModel.isLoading {
                ProgressView("Lade Benutzer...")
            } else {
                List {
                    Section(header: Text("Berechtigte Benutzer")) {
                        if viewModel.authorizedUsers.isEmpty {
                            Text("Keine Benutzer mit dieser Berechtigung.")
                                .foregroundColor(.secondary)
                        } else {
                            ForEach(viewModel.authorizedUsers, id: \.self) { email in
                                Text(email)
                            }
                            .onDelete(perform: viewModel.removeUser)
                        }
                    }
                }
                .listStyle(InsetGroupedListStyle())
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: {
                    newUserEmail = ""
                    showingAddUserAlert = true
                }) {
                    Image(systemName: "plus.circle.fill")
                }
            }
        }
        .alert("Benutzer hinzufügen", isPresented: $showingAddUserAlert) {
            TextField("E-Mail des Benutzers", text: $newUserEmail)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)   // << statt .autocapitalization(.none)
                .autocorrectionDisabled(true)
            Button("Hinzufügen") { viewModel.addUser(email: newUserEmail) }
            Button("Abbrechen", role: .cancel) {}
        }
        .alert("Fehler", isPresented: .constant(viewModel.errorMessage != nil), actions: {
            Button("OK", role: .cancel) { viewModel.errorMessage = nil }
        }, message: {
            Text(viewModel.errorMessage ?? "Ein unbekannter Fehler ist aufgetreten.")
        })
    }
}
#endif
