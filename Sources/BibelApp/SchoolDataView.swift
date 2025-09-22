#if canImport(SwiftUI)
//
//  SchoolDataView.swift
//  BibelApp
//
//  Created by Philobatir Yanny on 30.11.24.
//

import SwiftUI
import FirebaseFirestore
import FirebaseStorage
#if !SKIP
import UIKit
#endif

struct SchoolDataView: View {
    // MARK: - State
    @Environment(\.presentationMode) private var presentationMode: Binding<PresentationMode>
    @State private var schoolName: String = ""
    @State private var schoolAddress: String = ""
    @State private var schoolPhone: String = ""
    @State private var schoolEmail: String = ""
    @State private var schoolType: String = ""
    @State private var logoURL: String = ""
    #if !SKIP
    @State private var selectedImage: UIImage? = nil
    #endif
    @State private var isShowingImagePicker = false
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var showSuccessMessage = false
    @State private var errorMessage: String? = nil
    @State private var hasChanges = false
    @EnvironmentObject var userSession: UserSession

    // MARK: - Body
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // MARK: - Header
                headerView

                // MARK: - School Logo
                logoSection
                    .padding(.bottom, 24)

                // MARK: - School Details Form
                schoolDetailsSection

                // MARK: - Contact Information
                contactSection
                    .padding(.top, 24)

                // MARK: - Save Button
                saveButtonSection
                    .padding(.top, 32)

                // MARK: - Error Message
                if let errorMessage = errorMessage {
                    errorMessageView(message: errorMessage)
                }
            }
            .padding(.horizontal)
        }
        .background(Color(.systemGroupedBackground))
        .onAppear { loadSchoolData() }
        #if !SKIP
        .sheet(isPresented: $isShowingImagePicker) {
            SchoolImagePicker(selectedImage: $selectedImage) {
                hasChanges = true
            }
        }
        #endif
        .overlay(
            // Success message overlay
            ZStack {
                if showSuccessMessage {
                    successMessageView
                    #if !SKIP
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .zIndex(1)
                    #endif
                }
            }
            #if !SKIP
            .animation(.spring(), value: showSuccessMessage)
            #endif
        )
    }

    // MARK: - Header View
    private var headerView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Schuldaten verwalten")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundColor(.primary)

            Text("Hier können Sie die grundlegenden Informationen Ihrer Einrichtung anpassen.")
                .font(.system(size: 15))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 24)
    }

    // MARK: - Logo Section
    private var logoSection: some View {
        VStack(alignment: .center, spacing: 16) {
            Text("Schullogo")
                .font(.system(size: 17, weight: .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                #if !SKIP
                if let selectedImage = selectedImage {
                    Image(uiImage: selectedImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 120, height: 120)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                        )
                } else if !logoURL.isEmpty {
                    AsyncImage(url: URL(string: logoURL)) { phase in
                        switch phase {
                        case .empty:
                            ProgressView()
                                .frame(width: 120, height: 120)
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(width: 120, height: 120)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        case .failure:
                            placeholderLogoView
                        @unknown default:
                            placeholderLogoView
                        }
                    }
                } else {
                    placeholderLogoView
                }
                #else
                if !logoURL.isEmpty {
                    AsyncImage(url: URL(string: logoURL)) { phase in
                        switch phase {
                        case .empty:
                            ProgressView()
                                .frame(width: 120, height: 120)
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(width: 120, height: 120)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        case .failure:
                            placeholderLogoView
                        @unknown default:
                            placeholderLogoView
                        }
                    }
                } else {
                    placeholderLogoView
                }
                #endif

                #if !SKIP
                // Kamera-Button nur auf iOS
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: { isShowingImagePicker = true }) {
                            ZStack {
                                Circle()
                                    .fill(Color.blue)
                                    .frame(width: 36, height: 36)
                                    .shadow(color: Color.black.opacity(0.2), radius: 4, x: 0, y: 2)

                                Image(systemName: "camera.fill")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundColor(Color.white)
                            }
                        }
                        .offset(x: 8, y: 8)
                    }
                }
                .frame(width: 120, height: 120)
                #endif
            }
            .frame(maxWidth: .infinity)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    // MARK: - Placeholder Logo View
    private var placeholderLogoView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.gray.opacity(0.1))
                .frame(width: 120, height: 120)

            VStack(spacing: 8) {
                Image(systemName: "building.2.fill")
                    .font(.system(size: 36))
                    .foregroundColor(.gray.opacity(0.5))

                Text("Kein Logo")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.gray.opacity(0.7))
            }
        }
    }

    // MARK: - School Details Section
    private var schoolDetailsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Grundinformationen")
                .font(.system(size: 17, weight: .semibold))

            // School name field
            VStack(alignment: .leading, spacing: 8) {
                Text("Name der Einrichtung")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)

                TextField("", text: $schoolName)
                    .font(.system(size: 16))
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                            .background(Color(.systemBackground).cornerRadius(8))
                    )
                    .onChange(of: schoolName) { _ in hasChanges = true }
                    .overlay(
                        ZStack {
                            if schoolName.isEmpty {
                                HStack {
                                    Text("z.B. Martinsschule Bonn")
                                        .font(.system(size: 16))
                                        .foregroundColor(.gray.opacity(0.6))
                                    Spacer()
                                }
                                .padding(.leading, 12)
                                .allowsHitTesting(false)
                            }
                        }
                    )
            }

            // School type field
            VStack(alignment: .leading, spacing: 8) {
                Text("Art der Einrichtung")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)

                TextField("", text: $schoolType)
                    .font(.system(size: 16))
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                            .background(Color(.systemBackground).cornerRadius(8))
                    )
                    .onChange(of: schoolType) { _ in hasChanges = true }
                    .overlay(
                        ZStack {
                            if schoolType.isEmpty {
                                HStack {
                                    Text("z.B. Grundschule, Gymnasium, Gemeinde")
                                        .font(.system(size: 16))
                                        .foregroundColor(.gray.opacity(0.6))
                                    Spacer()
                                }
                                .padding(.leading, 12)
                                .allowsHitTesting(false)
                            }
                        }
                    )
            }

            // School address field
            VStack(alignment: .leading, spacing: 8) {
                Text("Adresse")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)

                TextEditor(text: $schoolAddress)
                    .font(.system(size: 16))
                    .frame(height: 80)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    )
                    .onChange(of: schoolAddress) { _ in hasChanges = true }
                    .overlay(
                        ZStack(alignment: .topLeading) {
                            if schoolAddress.isEmpty {
                                Text("z.B. Martinstraße 123, 53175 Bonn")
                                    .font(.system(size: 16))
                                    .foregroundColor(.gray.opacity(0.6))
                                    .padding(.top, 14)
                                    .padding(.leading, 12)
                                    .allowsHitTesting(false)
                            }
                        }
                    )
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    // MARK: - Contact Section
    private var contactSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Kontaktdaten")
                .font(.system(size: 17, weight: .semibold))

            // Phone field
            VStack(alignment: .leading, spacing: 8) {
                Text("Telefonnummer")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)

                var phoneField = TextField("", text: $schoolPhone)
                    .font(.system(size: 16))
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                            .background(Color(.systemBackground).cornerRadius(8))
                    )

                #if !SKIP
                phoneField = phoneField.keyboardType(UIKeyboardType.phonePad)
                #endif

                phoneField
                    .onChange(of: schoolPhone) { _ in hasChanges = true }
                    .overlay(
                        ZStack {
                            if schoolPhone.isEmpty {
                                HStack {
                                    Text("z.B. 0228 123456")
                                        .font(.system(size: 16))
                                        .foregroundColor(.gray.opacity(0.6))
                                    Spacer()
                                }
                                .padding(.leading, 12)
                                .allowsHitTesting(false)
                            }
                        }
                    )
            }

            // Email field
            VStack(alignment: .leading, spacing: 8) {
                Text("E-Mail")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)

                var emailField = TextField("", text: $schoolEmail)
                    .font(.system(size: 16))
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                            .background(Color(.systemBackground).cornerRadius(8))
                    )

                #if !SKIP
                emailField = emailField
                    .keyboardType(UIKeyboardType.emailAddress)
                    .autocapitalization(UITextAutocapitalizationType.none)
                #endif

                emailField
                    .onChange(of: schoolEmail) { _ in hasChanges = true }
                    .overlay(
                        ZStack {
                            if schoolEmail.isEmpty {
                                HStack {
                                    Text("z.B. info@martinsschule.de")
                                        .font(.system(size: 16))
                                        .foregroundColor(.gray.opacity(0.6))
                                    Spacer()
                                }
                                .padding(.leading, 12)
                                .allowsHitTesting(false)
                            }
                        }
                    )
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    // MARK: - Save Button Section
    private var saveButtonSection: some View {
        Button(action: { saveSchoolData() }) {
            ZStack {
                if isSaving {
                    // Kein .progressViewStyle(tint:) → vermeidet Skip-Error
                    ProgressView()
                        .scaleEffect(1.0)
                } else {
                    Text("Änderungen speichern")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Color.white)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(hasChanges ? Color.blue : Color.gray.opacity(0.5))
            )
        }
        .disabled(!hasChanges || isSaving)
    }

    // MARK: - Error Message View
    private func errorMessageView(message: String) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.red)

            Text(message)
                .font(.system(size: 14))
                .foregroundColor(.red)
                .multilineTextAlignment(.leading)

            Spacer()
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.red.opacity(0.1))
        )
        .padding(.top, 16)
    }

    // MARK: - Success Message View
    private var successMessageView: some View {
        VStack {
            Spacer()

            HStack(spacing: 16) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                    .font(.system(size: 20))

                Text("Daten erfolgreich gespeichert")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(
                Capsule()
                    .fill(Color(.systemBackground))
                    .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: 5)
            )
            .padding(.bottom, 32)
        }
    }

    // MARK: - Methods
    private func loadSchoolData() {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Keine gültige Schul-ID gefunden."
            return
        }

        isLoading = true
        let db = Firestore.firestore()
        db.collection("schools").document(schoolID).getDocument { document, error in
            isLoading = false
            if let error = error {
                errorMessage = "Fehler beim Laden der Schuldaten: \(error.localizedDescription)"
            } else if let data = document?.data() {
                self.schoolName = data["name"] as? String ?? ""
                self.schoolAddress = data["address"] as? String ?? ""
                self.schoolPhone = data["phone"] as? String ?? ""
                self.schoolEmail = data["email"] as? String ?? ""
                self.schoolType = data["type"] as? String ?? ""
                self.logoURL = data["logoURL"] as? String ?? ""
                self.hasChanges = false
            } else {
                errorMessage = "Keine Schuldaten gefunden."
            }
        }
    }

    private func saveSchoolData() {
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Keine gültige Schul-ID gefunden."
            return
        }

        isSaving = true
        errorMessage = nil

        #if !SKIP
        // Wenn neues Bild gewählt, zuerst hochladen
        if let _ = selectedImage {
            uploadLogo(schoolID: schoolID) { result in
                switch result {
                case .success(let url):
                    self.logoURL = url
                    self.saveDataToFirestore(schoolID: schoolID)
                case .failure(let error):
                    DispatchQueue.main.async {
                        self.isSaving = false
                        self.errorMessage = "Fehler beim Hochladen des Logos: \(error.localizedDescription)"
                    }
                }
            }
            return
        }
        #endif

        // Ohne Bild-Upload fortfahren
        saveDataToFirestore(schoolID: schoolID)
    }

    #if !SKIP
    private func uploadLogo(schoolID: String, completion: @escaping (Result<String, Error>) -> Void) {
        guard let imageData = selectedImage?.jpegData(compressionQuality: 0.8) else {
            completion(.failure(NSError(domain: "SchoolDataView", code: 100, userInfo: [NSLocalizedDescriptionKey: "Konnte Bilddaten nicht verarbeiten"])))
            return
        }

        let storageRef = Storage.storage().reference()
        let logoRef = storageRef.child("schools/\(schoolID)/logo.jpg")

        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"

        logoRef.putData(imageData, metadata: metadata) { _, error in
            if let error = error {
                completion(.failure(error))
                return
            }

            logoRef.downloadURL { url, error in
                if let error = error {
                    completion(.failure(error))
                } else if let downloadURL = url {
                    completion(.success(downloadURL.absoluteString))
                } else {
                    completion(.failure(NSError(domain: "SchoolDataView", code: 101, userInfo: [NSLocalizedDescriptionKey: "Konnte Download-URL nicht abrufen"])))
                }
            }
        }
    }
    #endif

    private func saveDataToFirestore(schoolID: String) {
        let db = Firestore.firestore()
        db.collection("schools").document(schoolID).updateData([
            "name": schoolName.trimmingCharacters(in: .whitespacesAndNewlines),
            "address": schoolAddress.trimmingCharacters(in: .whitespacesAndNewlines),
            "phone": schoolPhone.trimmingCharacters(in: .whitespacesAndNewlines),
            "email": schoolEmail.trimmingCharacters(in: .whitespacesAndNewlines),
            "type": schoolType.trimmingCharacters(in: .whitespacesAndNewlines),
            "logoURL": logoURL,
            "updatedAt": Timestamp(date: Date())
        ]) { error in
            DispatchQueue.main.async {
                self.isSaving = false

                if let error = error {
                    self.errorMessage = "Fehler beim Speichern der Schuldaten: \(error.localizedDescription)"
                } else {
                    self.hasChanges = false
                    self.showSuccessMessage = true

                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                        #if !SKIP
                        withAnimation { self.showSuccessMessage = false }
                        #else
                        self.showSuccessMessage = false
                        #endif
                    }
                }
            }
        }
    }
}

#if !SKIP
// MARK: - School Image Picker (iOS only)
struct SchoolImagePicker: UIViewControllerRepresentable {
    @Binding var selectedImage: UIImage?
    var didSelectImage: () -> Void
    @Environment(\.presentationMode) private var presentationMode: Binding<PresentationMode>

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.allowsEditing = true
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: SchoolImagePicker
        init(_ parent: SchoolImagePicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]
        ) {
            if let editedImage = info[.editedImage] as? UIImage {
                parent.selectedImage = editedImage
                parent.didSelectImage()
            } else if let originalImage = info[.originalImage] as? UIImage {
                parent.selectedImage = originalImage
                parent.didSelectImage()
            }
            parent.presentationMode.wrappedValue.dismiss()
        }
    }
}
#endif

// MARK: - Preview
struct SchoolDataView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            SchoolDataView()
                .environmentObject(UserSession())
        }
    }
}
#endif
