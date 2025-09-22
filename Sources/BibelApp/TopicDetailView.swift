#if canImport(SwiftUI)
import SwiftUI
import AVFoundation
import PDFKit
import FirebaseFirestore
import FirebaseStorage
import UniformTypeIdentifiers

struct TopicDetailView: View {
    let topic: LessonTopic

    // Sichtbarkeit (aus Topic)
    @State private var isVisible: Bool

    // Aktueller Titel/Text (editierbar)
    @State private var currentTopicName: String
    @State private var currentTopicText: String

    // Fach (Subject)
    @State private var currentSubject: String = ""          // aus DB geladen
    @State private var editSubject: String = ""             // Auswahl im Edit-Sheet
    @State private var availableSubjects: [String] = []     // settings/{schoolID}.subjects ∪ topicSubjects

    // Attachments
    @State private var attachments: [TopicAttachment] = []
    @State private var isLoadingAttachments = true

    // Auswahl/Player
    @State private var selectedAttachment: TopicAttachment?
    @State private var player: AVPlayer?
    @State private var isPlaying = false
    @State private var currentTime: Double = 0.0
    @State private var duration: Double = 0.0
    @State private var timer: Timer?

    // UI
    @State private var fontSize: CGFloat = 20
    @State private var showPDF = false
    @State private var showSuccessToast = false
    @State private var isLoading = false
    @EnvironmentObject var userSession: UserSession

    // Edit-Mode
    @State private var isEditing = false
    @State private var editName = ""
    @State private var editText = ""
    @State private var pickedFiles: [URL] = []
    @State private var showFilePicker = false
    @State private var isSavingEdit = false
    @State private var attachmentToDelete: TopicAttachment?

    // Farben
    private let primaryColor = Color.brown
    private let cardBackground = Color(UIColor.secondarySystemBackground)
    private let accentColor = Color.brown

    init(topic: LessonTopic) {
        self.topic = topic
        _isVisible = State(initialValue: topic.isVisible)
        _currentTopicName = State(initialValue: topic.name)
        _currentTopicText = State(initialValue: topic.text)
    }

    // Grid nur zeigen, wenn:
    // - es mehrere Dateien gibt ODER
    // - es genau 1 Datei gibt und diese ein PDF ist.
    private var showGrid: Bool {
        if attachments.count == 0 { return false }
        if attachments.count == 1, let only = attachments.first, only.type == .audio { return false }
        return true
    }

    // Dynamische Spalten: bei genau 1 (PDF) volle Breite, sonst 2 Spalten
    private var gridColumns: [GridItem] {
        if attachments.count == 1 {
            return [GridItem(.flexible(), spacing: 0, alignment: .top)]
        } else {
            return [
                GridItem(.flexible(), spacing: 12, alignment: .top),
                GridItem(.flexible(), spacing: 12, alignment: .top)
            ]
        }
    }

    var body: some View {
        ZStack {
            Color(UIColor.systemBackground).ignoresSafeArea()

            ScrollView {
                VStack(alignment: .center, spacing: 16) {
                    // Titel
                    Text(currentTopicName)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(primaryColor)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)

                    // Materialien-Grid (abhängig von showGrid)
                    if showGrid {
                        attachmentsGridSection
                            .padding(.top, 4)
                    }

                    // AUDIO-PLAYER (einzeln)
                    if let att = selectedAttachment, att.type == .audio {
                        mediaCard(for: att)
                            .padding(.horizontal)
                    }

                    // Textbereich
                    textSection
                }
                .padding(.bottom, 24)
            }
            // PDF Sheet
            .fullScreenCover(isPresented: $showPDF) {
                if let att = selectedAttachment,
                   let localURL = localFileURL(for: att) {
                    ModernPDFView(url: URL(string: att.url)!, localURL: localURL)
                } else {
                    VStack(spacing: 16) {
                        Text("Fehler beim Öffnen der PDF-Datei")
                            .foregroundColor(.red)
                            .font(.headline)
                        Button("Schließen") { showPDF = false }
                    }
                    .padding()
                }
            }
            // Edit Sheet
            .sheet(isPresented: $isEditing) {
                EditTopicSheet(
                    name: $editName,
                    text: $editText,
                    topicSubject: $editSubject,            // ← Fach-Binding
                    subjectOptions: availableSubjects,     // ← Auswahloptionen
                    attachments: $attachments,
                    pickedFiles: $pickedFiles,
                    showFilePicker: $showFilePicker,
                    isSaving: $isSavingEdit,
                    onSave: saveEdits,
                    onDeleteAttachment: { att in
                        attachmentToDelete = att
                    }
                )
                .fileImporter(
                    isPresented: $showFilePicker,
                    allowedContentTypes: [UTType.pdf, UTType.audio],
                    allowsMultipleSelection: true
                ) { result in
                    switch result {
                    case .success(let urls):
                        let unique = urls.filter { u in !pickedFiles.contains(where: { $0 == u }) }
                        pickedFiles.append(contentsOf: unique)
                    case .failure(let e):
                        print("File picker error: \(e.localizedDescription)")
                    }
                }
            }
            // Delete confirm
            .alert("Datei löschen?", isPresented: Binding(get: { attachmentToDelete != nil }, set: { if !$0 { attachmentToDelete = nil } })) {
                Button("Abbrechen", role: .cancel) { attachmentToDelete = nil }
                Button("Löschen", role: .destructive) {
                    if let att = attachmentToDelete { deleteAttachment(att) }
                    attachmentToDelete = nil
                }
            } message: {
                Text(attachmentToDelete?.name ?? "")
            }

            // Toast
            if showSuccessToast {
                VStack {
                    Spacer()
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(.white)
                        Text("Sichtbarkeit wurde aktualisiert")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.green))
                    .padding(.bottom, 40)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                .zIndex(100)
                .animation(.spring(), value: showSuccessToast)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                if userSession.role == "teacher" || userSession.role == "admin" {
                    Button(action: toggleVisibility) {
                        Image(systemName: isVisible ? "eye.fill" : "eye.slash.fill")
                            .foregroundColor(isVisible ? accentColor : .gray)
                    }
                    Button {
                        // Edit-Werte setzen und Sheet öffnen
                        editName = currentTopicName
                        editText = currentTopicText
                        editSubject = currentSubject       // ← Fach ins Edit-Sheet übernehmen
                        pickedFiles.removeAll()
                        isEditing = true
                    } label: {
                        Image(systemName: "pencil")
                            .foregroundColor(accentColor)
                    }
                }
            }
        }
        .onAppear {
            // Sichtbarkeit laden
            Firestore.firestore()
                .collection("classes").document(topic.classId)
                .collection("topics").document(topic.id)
                .getDocument { snap, _ in
                    if let val = snap?.data()?["isVisible"] as? Bool {
                        self.isVisible = val
                    }
                    // Fach laden
                    self.currentSubject = (snap?.data()?["subject"] as? String) ?? ""
                }

            // Fachliste laden (settings/{schoolID})
            if let schoolID = userSession.schoolID {
                Firestore.firestore().collection("settings").document(schoolID)
                    .getDocument { doc, _ in
                        let data = doc?.data() ?? [:]
                        let official = (data["subjects"] as? [String]) ?? []
                        let topicSubs = (data["topicSubjects"] as? [String]) ?? []
                        self.availableSubjects = uniqueCaseInsensitive(official + topicSubs)
                    }
            }

            // Attachments laden
            fetchAttachments {
                // Fallback: Legacy single file
                if self.attachments.isEmpty, !self.topic.fileURL.isEmpty {
                    let legacyType: TopicAttachment.FileType =
                        (topic.fileType.rawValue == "pdf") ? .pdf : .audio
                    let name = URL(string: topic.fileURL)?.lastPathComponent
                        ?? (legacyType == .pdf ? "Dokument.pdf" : "Audio")
                    self.attachments = [TopicAttachment(id: "legacy-\(topic.id)",
                                                        url: topic.fileURL,
                                                        type: legacyType,
                                                        name: name)]
                }

                // Einzel-Audio vorbereiten (kein Autoplay)
                if self.attachments.count == 1,
                   let only = self.attachments.first,
                   only.type == .audio {
                    self.selectedAttachment = only
                    self.setupAudio(for: only, autoplay: false)
                }
            }
        }
        .onDisappear {
            cleanupAudio()
        }
    }

    // MARK: - Materialien Grid
    private var attachmentsGridSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Materialien")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Spacer()
                if isLoadingAttachments {
                    ProgressView().padding(.trailing, 4)
                }
            }
            .padding(.horizontal)

            if attachments.isEmpty && !isLoadingAttachments {
                Text("Keine Dateien vorhanden.")
                    .foregroundColor(.secondary)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
            } else {
                LazyVGrid(
                    columns: gridColumns,
                    alignment: .center,
                    spacing: 12
                ) {
                    ForEach(attachments) { att in
                        AttachmentGridCard(
                            att: att,
                            isSelected: att.id == selectedAttachment?.id,
                            fullWidth: attachments.count == 1
                        )
                        .frame(height: attachments.count == 1 ? 118 : 108)
                        .onTapGesture {
                            if att.type == .pdf {
                                openPDF(att)
                            } else {
                                selectedAttachmentChanged(to: att)
                            }
                        }
                        .contextMenu {
                            if userSession.role == "teacher" || userSession.role == "admin" {
                                Button(role: .destructive) {
                                    attachmentToDelete = att
                                } label: {
                                    Label("Löschen", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private struct AttachmentGridCard: View {
        let att: TopicAttachment
        let isSelected: Bool
        let fullWidth: Bool

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10)
                            .fill((att.type == .pdf ? Color.orange : Color.brown).opacity(0.12))
                            .frame(width: 30, height: 30)
                        Image(systemName: att.type == .pdf ? "doc.text.fill" : "waveform")
                            .foregroundColor(att.type == .pdf ? .orange : .brown)
                            .font(.system(size: 15, weight: .semibold))
                    }
                    Spacer()
                    Text(att.type == .pdf ? "PDF" : "Audio")
                        .font(.caption2)
                        .padding(.vertical, 2.5)
                        .padding(.horizontal, 6)
                        .background(Capsule().fill(Color(UIColor.tertiarySystemBackground)))
                        .foregroundColor(.secondary)
                }

                Text(att.name)
                    .font(.system(size: fullWidth ? 14 : 13, weight: .semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 0)

                HStack(spacing: 5) {
                    Image(systemName: att.type == .pdf ? "eye" : "play.fill")
                    Text(att.type == .pdf ? "Ansehen" : "Abspielen")
                        .font(.caption).foregroundColor(.secondary)
                    Spacer()
                }
            }
            .padding(fullWidth ? 11 : 9)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(UIColor.secondarySystemBackground))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isSelected ? Color.brown.opacity(0.6) : Color.clear, lineWidth: 1.1)
                    )
                    .shadow(color: Color.black.opacity(0.05), radius: 3, x: 0, y: 2)
            )
        }
    }

    // MARK: - Textbereich
    private var textSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Text")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Spacer()
                HStack(spacing: 12) {
                    Button(action: { withAnimation { fontSize = max(fontSize - 2, 10) } }) {
                        Image(systemName: "textformat.size.smaller")
                            .foregroundColor(fontSize > 10 ? .primary : .gray)
                    }.disabled(fontSize <= 10)
                    Text("\(Int(fontSize))")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(width: 28)
                    Button(action: { withAnimation { fontSize = min(fontSize + 2, 30) } }) {
                        Image(systemName: "textformat.size.larger")
                            .foregroundColor(fontSize < 30 ? .primary : .gray)
                    }.disabled(fontSize >= 30)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8)
                    .fill(Color(UIColor.tertiarySystemBackground)))
            }

            Rectangle().fill(Color.gray.opacity(0.2)).frame(height: 1)

            Text(currentTopicText)
                .font(.system(size: fontSize))
                .foregroundColor(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(cardBackground)
                .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
        )
        .padding(.horizontal)
    }

    // MARK: - Media (Audio-Card)
    @ViewBuilder
    private func mediaCard(for att: TopicAttachment) -> some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "waveform")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(accentColor)
                Text("Audio")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)

            Rectangle().fill(Color.gray.opacity(0.15))
                .frame(height: 1)
                .padding(.horizontal, 16)

            audioControls
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.secondarySystemBackground))
                .shadow(color: Color.black.opacity(0.07), radius: 12, x: 0, y: 6)
        )
    }

    private var audioControls: some View {
        VStack(spacing: 16) {
            if isLoading {
                VStack(spacing: 8) {
                    ProgressView().scaleEffect(1.1)
                    Text("Audio wird geladen...").foregroundColor(.secondary)
                }
                .frame(height: 120)
                .padding(.vertical, 8)
            } else {
                WaveformView().frame(height: 50).padding(.top, 12)
                VStack(spacing: 8) {
                    CustomSlider(value: $currentTime,
                                 in: 0...max(duration, 0.1),
                                 onEditingChanged: sliderChanged,
                                 accentColor: accentColor)
                        .padding(.horizontal, 4)
                    HStack {
                        Text(formatTime(seconds: currentTime))
                            .font(.system(size: 14, weight: .medium, design: .monospaced))
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(formatTime(seconds: duration))
                            .font(.system(size: 14, weight: .medium, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 4)
                }
                HStack(spacing: 20) {
                    Spacer()
                    Button {
                        if currentTime > 10 {
                            player?.seek(to: CMTime(seconds: currentTime - 10, preferredTimescale: 1))
                        } else {
                            player?.seek(to: .zero)
                        }
                    } label: {
                        Image(systemName: "gobackward.10").font(.system(size: 28))
                    }
                    Button(action: togglePlayPause) {
                        ZStack {
                            Circle().fill(accentColor)
                                .frame(width: 60, height: 60)
                                .shadow(color: accentColor.opacity(0.3), radius: 8, x: 0, y: 4)
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(.white)
                                .offset(x: isPlaying ? 0 : 2)
                        }
                    }
                    Button {
                        if currentTime + 30 < duration {
                            player?.seek(to: CMTime(seconds: currentTime + 30, preferredTimescale: 1))
                        } else {
                            player?.seek(to: CMTime(seconds: duration, preferredTimescale: 1))
                        }
                    } label: {
                        Image(systemName: "goforward.30").font(.system(size: 28))
                    }
                    Spacer()
                }
                .padding(.bottom, 12)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Öffnen
    private func openPDF(_ att: TopicAttachment) {
        if let local = localFileURL(for: att),
           FileManager.default.fileExists(atPath: local.path) {
            selectedAttachment = att
            showPDF = true
        } else {
            isLoading = true
            download(attachment: att) { success in
                DispatchQueue.main.async {
                    isLoading = false
                    if success {
                        selectedAttachment = att
                        showPDF = true
                    }
                }
            }
        }
    }

    // MARK: - Auswahl/Wechsel
    private func selectedAttachmentChanged(to new: TopicAttachment) {
        guard new.id != selectedAttachment?.id else { return }
        cleanupAudio()
        selectedAttachment = new
        if new.type == .audio {
            setupAudio(for: new) // bei Tap: Autoplay
        }
    }

    // MARK: - Visibility
    private func toggleVisibility() {
        isVisible.toggle()
        let db = Firestore.firestore()
        db.collection("classes").document(topic.classId)
            .collection("topics").document(topic.id)
            .updateData(["isVisible": isVisible]) { err in
                if err == nil {
                    withAnimation { showSuccessToast = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                        withAnimation { showSuccessToast = false }
                    }
                }
            }
    }

    // MARK: - Attachments laden
    private func fetchAttachments(done: @escaping () -> Void) {
        isLoadingAttachments = true
        Firestore.firestore()
            .collection("classes").document(topic.classId)
            .collection("topics").document(topic.id)
            .collection("attachments")
            .getDocuments { snap, _ in
                defer { isLoadingAttachments = false; done() }
                guard let docs = snap?.documents else { return }
                self.attachments = docs.compactMap { d in
                    let v = d.data()
                    guard let id = v["id"] as? String,
                          let url = v["url"] as? String,
                          let typeStr = v["type"] as? String,
                          let type = TopicAttachment.FileType(rawValue: typeStr),
                          let name = v["name"] as? String
                    else { return nil }
                    return TopicAttachment(id: id, url: url, type: type, name: name)
                }
            }
    }

    // MARK: - Edit speichern / Dateien hochladen / löschen
    private func saveEdits() {
        isSavingEdit = true
        let db = Firestore.firestore()
        let ref = db.collection("classes").document(topic.classId)
            .collection("topics").document(topic.id)

        // 1) Titel/Text/Fach aktualisieren
        ref.updateData([
            "name": editName,
            "text": editText,
            "subject": editSubject     // ← Fach speichern
        ]) { err in
            if let err = err {
                print("Update Fehler: \(err.localizedDescription)")
                isSavingEdit = false
                return
            }
            self.currentTopicName = editName
            self.currentTopicText = editText
            self.currentSubject   = editSubject

            // 2) neue Dateien hochladen (falls vorhanden)
            if pickedFiles.isEmpty {
                isSavingEdit = false
                isEditing = false
            } else {
                uploadNewAttachments(pickedFiles) { result in
                    self.isSavingEdit = false
                    switch result {
                    case .success(let newAtts):
                        self.attachments.append(contentsOf: newAtts)
                        // legacy-Felder optional setzen, wenn vorher leer
                        if self.topic.fileURL.isEmpty, let first = newAtts.first {
                            ref.updateData(["fileURL": first.url, "fileType": first.type.rawValue])
                        }
                        self.pickedFiles.removeAll()
                        self.isEditing = false
                    case .failure(let e):
                        print("Upload Fehler: \(e.localizedDescription)")
                    }
                }
            }
        }
    }

    private func uploadNewAttachments(_ urls: [URL], completion: @escaping (Result<[TopicAttachment], Error>) -> Void) {
        let storageRef = Storage.storage().reference()
        var uploaded: [TopicAttachment] = []
        var remaining = urls.count

        func finish() {
            if remaining == 0 {
                completion(.success(uploaded))
            }
        }

        for originalURL in urls {
            guard originalURL.startAccessingSecurityScopedResource() else {
                completion(.failure(NSError(domain: "File", code: -1, userInfo: [NSLocalizedDescriptionKey: "Zugriff verweigert: \(originalURL.lastPathComponent)"])))
                return
            }
            defer { originalURL.stopAccessingSecurityScopedResource() }

            // tmp Kopie
            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString + "-" + originalURL.lastPathComponent)
            do {
                if FileManager.default.fileExists(atPath: tmp.path) { try FileManager.default.removeItem(at: tmp) }
                try FileManager.default.copyItem(at: originalURL, to: tmp)
            } catch { completion(.failure(error)); return }

            let fileType: TopicAttachment.FileType = originalURL.pathExtension.lowercased() == "pdf" ? .pdf : .audio
            let remotePath = "class_files/\(topic.classId)/topics/\(topic.id)/\(UUID().uuidString)-\(originalURL.lastPathComponent)"
            let fileRef = storageRef.child(remotePath)
            let task = fileRef.putFile(from: tmp, metadata: nil)

            task.observe(.success) { _ in
                fileRef.downloadURL { url, err in
                    remaining -= 1
                    if let err = err { completion(.failure(err)); return }
                    guard let url = url else {
                        completion(.failure(NSError(domain: "URL", code: -1, userInfo: [NSLocalizedDescriptionKey: "Keine Download-URL"])))
                        return
                    }
                    let att = TopicAttachment(
                        id: UUID().uuidString,
                        url: url.absoluteString,
                        type: fileType,
                        name: originalURL.lastPathComponent
                    )
                    // in Firestore Subcollection speichern
                    Firestore.firestore()
                        .collection("classes").document(topic.classId)
                        .collection("topics").document(topic.id)
                        .collection("attachments").document(att.id)
                        .setData([
                            "id": att.id,
                            "url": att.url,
                            "type": att.type.rawValue,
                            "name": att.name
                        ]) { err in
                            if let err = err { completion(.failure(err)); return }
                            uploaded.append(att)
                            finish()
                        }
                }
            }
            task.observe(.failure) { snap in
                remaining -= 1
                if let e = snap.error { completion(.failure(e)) } else { finish() }
            }
        }
    }

    private func deleteAttachment(_ att: TopicAttachment) {
        // 1) Storage löschen
        let storageRef = Storage.storage().reference(forURL: att.url)
        storageRef.delete(completion: nil)

        // 2) Firestore löschen
        let db = Firestore.firestore()
        let attRef = db.collection("classes").document(topic.classId)
            .collection("topics").document(topic.id)
            .collection("attachments").document(att.id)
        attRef.delete { _ in
            // 3) lokal entfernen
            if let idx = self.attachments.firstIndex(where: { $0.id == att.id }) {
                self.attachments.remove(at: idx)
            }
            // 4) wenn aktuell ausgewählt (Audio) → Player stoppen
            if self.selectedAttachment?.id == att.id {
                self.cleanupAudio()
                self.selectedAttachment = nil
            }
            // 5) Legacy-Felder ggf. bereinigen
            let ref = db.collection("classes").document(topic.classId)
                .collection("topics").document(topic.id)
            ref.getDocument { snap, _ in
                let currentLegacyURL = (snap?.data()?["fileURL"] as? String) ?? ""
                if !currentLegacyURL.isEmpty, currentLegacyURL == att.url {
                    let newFirst = self.attachments.first
                    let newURL: String = newFirst?.url ?? ""
                    let newType: String = newFirst?.type.rawValue ?? "pdf"
                    ref.updateData([
                        "fileURL": newURL,
                        "fileType": newType
                    ])
                }
            }
        }
    }

    // MARK: - Audio
    private func configureAudioSession() {
        do {
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.playback, mode: .default, options: [.defaultToSpeaker, .allowBluetooth, .allowAirPlay])
            try s.setActive(true, options: [])
        } catch {
            print("AudioSession Fehler: \(error.localizedDescription)")
        }
    }

    private func setupAudio(for att: TopicAttachment, autoplay: Bool = true) {
        guard att.type == .audio else { return }
        configureAudioSession()

        func preparePlayer(with url: URL) {
            player = AVPlayer(url: url)
            loadDurationForCurrentItem()
            currentTime = 0
            if autoplay {
                isPlaying = true
                startTimer()
                player?.play()
            } else {
                isPlaying = false
            }
        }

        if let local = localFileURL(for: att),
           FileManager.default.fileExists(atPath: local.path) {
            preparePlayer(with: local)
        } else {
            isLoading = true
            download(attachment: att) { success in
                DispatchQueue.main.async {
                    self.isLoading = false
                    guard success, let local = self.localFileURL(for: att) else { return }
                    preparePlayer(with: local)
                }
            }
        }
    }

    private func loadDurationForCurrentItem() {
        guard let item = player?.currentItem else { return }
        Task {
            do {
                let d = try await item.asset.load(.duration)
                self.duration = CMTimeGetSeconds(d)
            } catch {
                print("Dauer laden fehlgeschlagen: \(error.localizedDescription)")
            }
        }
    }

    private func togglePlayPause() {
        guard let player else { return }
        isPlaying ? player.pause() : player.play()
        if isPlaying {
            timer?.invalidate(); timer = nil
        } else {
            startTimer()
        }
        isPlaying.toggle()
    }

    private func sliderChanged(editingStarted: Bool) {
        guard let player else { return }
        if !editingStarted {
            player.seek(to: CMTime(seconds: currentTime, preferredTimescale: 1))
        }
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            guard let player = self.player else { return }
            self.currentTime = CMTimeGetSeconds(player.currentTime())
        }
    }

    private func cleanupAudio() {
        timer?.invalidate(); timer = nil
        player?.pause(); player = nil
        isPlaying = false
        currentTime = 0
        duration = 0
    }

    // MARK: - Files
    private func localFileURL(for att: TopicAttachment) -> URL? {
        let fileName = "\(topic.id)-\(att.id)-\(att.name)"
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        return documentsURL?.appendingPathComponent(fileName)
    }

    private func download(attachment att: TopicAttachment, completion: @escaping (Bool) -> Void) {
        guard let remote = URL(string: att.url) else { completion(false); return }
        URLSession.shared.downloadTask(with: remote) { tmp, _, err in
            guard let tmp, err == nil, let dest = self.localFileURL(for: att) else {
                completion(false); return
            }
            do {
                let fm = FileManager.default
                if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
                try fm.moveItem(at: tmp, to: dest)
                completion(true)
            } catch {
                print("Speichern fehlgeschlagen: \(error.localizedDescription)")
                completion(false)
            }
        }.resume()
    }

    private func formatTime(seconds: Double) -> String {
        guard seconds.isFinite else { return "00:00" }
        let m = Int(seconds) / 60
        let s = Int(seconds) % 60
        return String(format: "%02d:%02d", m, s)
    }

    // Helper: unique + sort (case-insensitive)
    private func uniqueCaseInsensitive(_ arr: [String]) -> [String] {
        var set = Set<String>(); var res: [String] = []
        for s in arr {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { continue }
            let k = t.lowercased()
            if !set.contains(k) { set.insert(k); res.append(t) }
        }
        return res.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}

// MARK: - Edit Sheet (mit Fach-Picker + sauberem Schließen)
struct EditTopicSheet: View {
    @Binding var name: String
    @Binding var text: String

    // Fach
    @Binding var topicSubject: String
    let subjectOptions: [String]

    @Binding var attachments: [TopicAttachment]
    @Binding var pickedFiles: [URL]
    @Binding var showFilePicker: Bool
    @Binding var isSaving: Bool

    let onSave: () -> Void
    let onDeleteAttachment: (TopicAttachment) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section("Titel & Text") {
                    TextField("Titel", text: $name)
                    TextEditor(text: $text)
                        .frame(minHeight: 120)
                }

                if !subjectOptions.isEmpty {
                    Section("Fach") {
                        Picker("Fach", selection: $topicSubject) {
                            Text("— Kein Fach —").tag("")
                            ForEach(subjectOptions, id: \.self) { s in
                                Text(s).tag(s)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                }

                Section {
                    Button {
                        showFilePicker = true
                    } label: {
                        Label("Dateien hinzufügen (PDF/Audio)", systemImage: "plus")
                    }

                    if !pickedFiles.isEmpty {
                        ForEach(Array(pickedFiles.enumerated()), id: \.offset) { i, url in
                            HStack {
                                Image(systemName: url.pathExtension.lowercased() == "pdf" ? "doc.text.fill" : "waveform")
                                Text(url.lastPathComponent).lineLimit(1)
                                Spacer()
                                Button {
                                    pickedFiles.remove(at: i)
                                } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                            }
                        }
                    }
                } header: {
                    Text("Hinzufügen")
                }

                Section("Vorhandene Dateien") {
                    if attachments.isEmpty {
                        Text("Keine Dateien").foregroundColor(.secondary)
                    } else {
                        ForEach(attachments) { att in
                            HStack {
                                Image(systemName: att.type == .pdf ? "doc.text.fill" : "waveform")
                                    .foregroundColor(att.type == .pdf ? .orange : .brown)
                                Text(att.name).lineLimit(1)
                                Spacer()
                                Button(role: .destructive) {
                                    onDeleteAttachment(att)
                                } label: {
                                    Image(systemName: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Material bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") { if !isSaving { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onSave()
                    } label: {
                        if isSaving { ProgressView() } else { Text("Speichern") }
                    }
                    .disabled(isSaving || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .interactiveDismissDisabled(isSaving)
    }
}

// MARK: - Waveform (optisch)
struct WaveformView: View {
    let bars: Int = 30
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<bars, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.brown.opacity(Double.random(in: 0.3...0.8)))
                    .frame(width: 3, height: CGFloat.random(in: 10...50))
            }
        }
    }
}

// MARK: - Slider
struct CustomSlider: View {
    @Binding var value: Double
    let bounds: ClosedRange<Double>
    let onEditingChanged: (Bool) -> Void
    let accentColor: Color

    init(value: Binding<Double>, in bounds: ClosedRange<Double>, onEditingChanged: @escaping (Bool) -> Void, accentColor: Color) {
        self._value = value
        self.bounds = bounds
        self.onEditingChanged = onEditingChanged
        self.accentColor = accentColor
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3).fill(Color.gray.opacity(0.2)).frame(height: 6)
                RoundedRectangle(cornerRadius: 3).fill(accentColor)
                    .frame(width: max(0, min(geo.size.width, geo.size.width * CGFloat((value - bounds.lowerBound) / (bounds.upperBound - bounds.lowerBound)))), height: 6)
                Circle().fill(Color.white).frame(width: 18, height: 18)
                    .shadow(color: Color.black.opacity(0.15), radius: 4, x: 0, y: 2)
                    .offset(x: max(0, min(geo.size.width - 18, geo.size.width * CGFloat((value - bounds.lowerBound) / (bounds.upperBound - bounds.lowerBound)) - 9)))
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { g in
                                onEditingChanged(true)
                                let t = Double(max(0, min(g.location.x / geo.size.width, 1.0)))
                                value = bounds.lowerBound + t * (bounds.upperBound - bounds.lowerBound)
                            }
                            .onEnded { _ in onEditingChanged(false) }
                    )
            }
        }
        .frame(height: 30)
    }
}

// MARK: - PDF
struct ModernPDFView: View {
    @Environment(\.dismiss) private var dismiss   // <— hinzufügen
    let url: URL
    let localURL: URL

    var body: some View {
        NavigationView {
            ZStack {
                Color(UIColor.systemBackground).ignoresSafeArea()
                EnhancedPDFKitView(url: localURL)
                    .ignoresSafeArea() // <— sicherstellen, dass es wirklich vollflächig ist
            }
            .navigationTitle("PDF-Dokument")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Schließen") { dismiss() }     // <— neuer Close-Button
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    ShareLink(item: localURL) { Image(systemName: "square.and.arrow.up") }
                }
            }
        }
        .navigationViewStyle(.stack) // iPad: kompaktere Darstellung erzwingen
    }
}


struct EnhancedPDFKitView: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.displayMode = .singlePageContinuous
        v.autoScales = true
        v.displayDirection = .vertical
        v.backgroundColor = UIColor.systemBackground
        if let doc = PDFDocument(url: url) { v.document = doc }
        return v
    }
    func updateUIView(_ uiView: PDFView, context: Context) {}
}
#endif
