#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore
import FirebaseAuth

// MARK: - YearRolloverView
struct YearRolloverView: View {
    @EnvironmentObject var userSession: UserSession
    
    // Eingaben
    @State private var newSchoolName: String = ""
    @State private var yearLabel: String = ""
    
    // Alt/Neu
    @State private var oldSchoolName: String = ""
    @State private var oldSchoolID: String = ""
    @State private var newSchoolID: String? = nil
    
    // Lehrer (alt) → Auswahl
    @State private var teachers: [TeacherInfo] = []
    @State private var selectedTeacherIDs: Set<String> = []
    
    // Klassen (alt) + Mapping (neu)
    @State private var oldClasses: [ClassInfo] = []
    @State private var newClasses: [ClassInfo] = []
    @State private var classIdMap: [String:String] = [:] // old -> new
    
    // UI
    @State private var isRunning = false
    @State private var stepTitle: String = ""
    @State private var subStatus: String = ""
    @State private var percent: Double = 0
    @State private var errorMessage: String? = nil
    
    // Schüler-Zuordnung
    @State private var showReassignSheet = false
    
    // Abschluss / Erfolg (NEU: direkt als item-Sheet)
    @State private var successSummary: SuccessSummary? = nil
    
    var body: some View {
        ZStack {
            Color(UIColor.systemGroupedBackground).ignoresSafeArea()
            
            ScrollView {
                VStack(spacing: 16) {
                    // Header
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Jahreswechsel")
                            .font(.system(size: 24, weight: .bold))
                        Text("Neue Schule anlegen, Lehrer & Klassen übernehmen, Schüler manuell zuweisen.")
                            .font(.subheadline).foregroundColor(.secondary)
                    }
                    .padding(.horizontal).padding(.top, 8)
                    
                    // Alte Schule Info
                    HStack(spacing: 12) {
                        InfoCard(title: "Alte Schule", value: oldSchoolName.isEmpty ? "—" : oldSchoolName, icon: "building.2")
                        InfoCard(title: "School ID", value: oldSchoolID.isEmpty ? "—" : String(oldSchoolID.prefix(8)) + "…", icon: "number")
                    }.padding(.horizontal)
                    
                    // Neue Schule Eingabe
                    VStack(spacing: 12) {
                        EntryCard(title: "Neue Schule (Name)", placeholder: "z. B. Schule 1 25/26", icon: "pencil", text: $newSchoolName)
                        EntryCard(title: "Schuljahr (Label)", placeholder: "z. B. 2025/26", icon: "calendar", text: $yearLabel)
                    }.padding(.horizontal)
                    
                    // Lehrer Auswahl
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("Lehrer auswählen", systemImage: "person.3").font(.headline)
                            Spacer()
                            if !teachers.isEmpty {
                                Menu {
                                    Button("Alle auswählen") { selectedTeacherIDs = Set(teachers.map{$0.id}) }
                                    Button("Auswahl leeren") { selectedTeacherIDs.removeAll() }
                                } label: {
                                    Image(systemName: "checkmark.circle").foregroundColor(.brown)
                                }
                            }
                        }
                        if teachers.isEmpty {
                            PlaceholderCard(text: "Lehrer werden geladen …")
                        } else {
                            VStack(spacing: 8) {
                                ForEach(teachers, id: \.id) { t in
                                    SelectRow(
                                        title: t.name,
                                        subtitle: t.email.isEmpty ? nil : t.email,
                                        isSelected: selectedTeacherIDs.contains(t.id),
                                        iconLetter: String(t.name.prefix(1)).uppercased(),
                                        onToggle: {
                                            if selectedTeacherIDs.contains(t.id) { selectedTeacherIDs.remove(t.id) }
                                            else { selectedTeacherIDs.insert(t.id) }
                                        }
                                    )
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                    
                    // Klassen alt
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("Klassen (alte Schule)", systemImage: "books.vertical").font(.headline)
                            Spacer()
                            Text("\(oldClasses.count)").font(.subheadline).foregroundColor(.secondary)
                        }
                        if oldClasses.isEmpty {
                            PlaceholderCard(text: "Klassen werden geladen …")
                        } else {
                            FlexibleGrid(oldClasses) { c in TagPill(text: c.name) }
                        }
                    }.padding(.horizontal)
                    
                    // Start-Button
                    Button(action: startRollover) {
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles.rectangle.stack")
                            Text(isRunning ? "Läuft …" : "Neue Schule anlegen & Klassen übernehmen")
                                .fontWeight(.semibold)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 14).fill(isRunning ? Color.gray : Color.brown))
                    }
                    .disabled(isRunning || newSchoolName.trimmed.isEmpty || yearLabel.trimmed.isEmpty || selectedTeacherIDs.isEmpty)
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                    
                    if let e = errorMessage { ErrorCard(text: e).padding(.horizontal) }
                }
            }
            
            // Progress Overlay
            if isRunning {
                ProgressOverlay(stepTitle: stepTitle, subStatus: subStatus, percent: percent)
            }
        }
        .navigationTitle("Jahreswechsel")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: initialLoad)
        // Nach erfolgreichem Schritt 1–4 → Schüler-Zuweisung
        .sheet(isPresented: $showReassignSheet) {
            if let newID = newSchoolID {
                ReassignStudentsSheet(
                    oldClasses: oldClasses,
                    newClasses: newClasses,
                    newSchoolID: newID
                ) { movedCount in
                    // HIER die echten Zahlen puffern. NICHT sofort nil setzen!
                    let teacherCount = selectedTeacherIDs.count
                    let classCount = newClasses.count
                    self.successSummary = SuccessSummary(
                        schoolName: newSchoolName.trimmed,
                        yearLabel: yearLabel.trimmed,
                        newSchoolID: newID,
                        teacherCount: teacherCount,
                        classCount: classCount,
                        movedStudentsCount: movedCount
                    )
                    
                    // Reassign-Sheet geht zu → danach automatisch Success-Sheet anzeigen:
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        self.successHaptic()
                    }
                }
            } else {
                EmptyView()
            }
        }
        // Elegante Erfolgs-Sheet via item-Binding (zeigt nur, wenn successSummary != nil)
        .sheet(item: $successSummary) { summary in
            SuccessSheet(
                summary: summary,
                onClose: {
                    resetAllInputs()   // Eingaben/State leeren
                    successSummary = nil
                }
            )
            .interactiveDismissDisabled()
        }
    }
    
    // MARK: - Initial Load
    private func initialLoad() {
        guard let sid = userSession.schoolID else {
            errorMessage = "Keine Schul-ID in der Session."
            return
        }
        oldSchoolID = sid
        loadOldSchoolName()
        loadTeachers()
        loadOldClasses()
    }
    private func loadOldSchoolName() {
        Firestore.firestore().collection("schools").document(oldSchoolID).getDocument { doc, _ in
            oldSchoolName = (doc?.data()?["name"] as? String) ?? "Schule"
        }
    }
    private func loadTeachers() {
        let db = Firestore.firestore()
        db.collection("users")
            .whereField("schoolIDs", arrayContains: oldSchoolID)
            .whereField("role", in: ["teacher", "admin"])
            .getDocuments { snap, err in
                if let err = err { errorMessage = "Lehrer laden: \(err.localizedDescription)"; return }
                teachers = (snap?.documents ?? []).compactMap { d in
                    let v = d.data()
                    return TeacherInfo(
                        id: d.documentID,
                        name: v["name"] as? String ?? "Unbekannt",
                        email: v["email"] as? String ?? "",
                        schoolID: v["schoolID"] as? String ?? ""
                    )
                }.sorted { $0.name < $1.name }
            }
    }
    private func loadOldClasses() {
        let db = Firestore.firestore()
        db.collection("classes")
            .whereField("schoolID", isEqualTo: oldSchoolID)
            .getDocuments { snap, err in
                if let err = err { errorMessage = "Klassen laden: \(err.localizedDescription)"; return }
                oldClasses = (snap?.documents ?? []).compactMap { doc in
                    let d = doc.data()
                    return ClassInfo(
                        id: doc.documentID,
                        name: d["name"] as? String ?? "Unbenannt",
                        teacherIds: d["teacherIds"] as? [String] ?? [],
                        schoolID: d["schoolID"] as? String ?? oldSchoolID
                    )
                }.sorted { $0.name < $1.name }
            }
    }
    
    // MARK: - Ablauf
    private func startRollover() {
        errorMessage = nil
        isRunning = true
        percent = 0
        
        createNewSchool { result in
            switch result {
            case .failure(let e):
                fail(e.localizedDescription)
            case .success(let newID):
                newSchoolID = newID
                percent = 0.1
                copySettings(from: oldSchoolID, to: newID) { _ in
                    percent = 0.18
                    addTeachers(to: newID) { _ in
                        percent = 0.3
                        copyClasses(to: newID) { mapResult in
                            switch mapResult {
                            case .failure(let e): fail(e.localizedDescription)
                            case .success(let (map, createdClasses)):
                                classIdMap = map
                                newClasses = createdClasses
                                percent = 1.0
                                // Fertig → Sheet für Schüler-Zuweisung öffnen
                                isRunning = false
                                stepTitle = ""
                                subStatus = ""
                                haptic() // kleines Feedback
                                showReassignSheet = true
                            }
                        }
                    }
                }
            }
        }
    }
    
    // 1) Neue Schule
    private func createNewSchool(completion: @escaping (Result<String, Error>) -> Void) {
        step("Neue Schule anlegen", "Erstelle Dokument …")
        let db = Firestore.firestore()
        var ref: DocumentReference? = nil
        let data: [String: Any] = [
            "name": newSchoolName.trimmed,
            "yearLabel": yearLabel.trimmed,
            "createdAt": FieldValue.serverTimestamp()
        ]
        ref = db.collection("schools").addDocument(data: data) { err in
            if let err = err { completion(.failure(err)); return }
            completion(.success(ref!.documentID))
        }
    }
    // 2) Settings kopieren
    private func copySettings(from oldID: String, to newID: String, done: @escaping (Bool) -> Void) {
        step("Einstellungen kopieren", "Fächer & Co. übernehmen …")
        let db = Firestore.firestore()
        db.collection("settings").document(oldID).getDocument { doc, _ in
            let v = doc?.data() ?? [:]
            guard !v.isEmpty else { done(true); return }
            db.collection("settings").document(newID).setData(v) { err in
                done(err == nil)
            }
        }
    }
    // 3) Lehrer hinzufügen (users.schoolIDs arrayUnion)
    private func addTeachers(to newID: String, done: @escaping (Bool) -> Void) {
        step("Lehrer hinzufügen", "Füge \(selectedTeacherIDs.count) Lehrern die neue Schule hinzu …")
        let db = Firestore.firestore()
        let chunkSize = 400
        let ids = Array(selectedTeacherIDs)
        let chunks: [[String]] = stride(from: 0, to: ids.count, by: chunkSize).map {
            Array(ids[$0..<min($0+chunkSize, ids.count)])
        }
        let group = DispatchGroup()
        var failed = false
        for chunk in chunks {
            group.enter()
            let batch = db.batch()
            for uid in chunk {
                let uref = db.collection("users").document(uid)
                batch.updateData(["schoolIDs": FieldValue.arrayUnion([newID])], forDocument: uref)
            }
            batch.commit { err in
                if let _ = err { failed = true }
                group.leave()
            }
        }
        group.notify(queue: .main) { done(!failed) }
    }
    // 4) Klassen kopieren (ohne Einheiten) + Rückgabe: Mapping + neue Klassenliste
    private func copyClasses(to newID: String, completion: @escaping (Result<([String:String],[ClassInfo]), Error>) -> Void) {
        step("Klassen erstellen", "Übernehme \(oldClasses.count) Klassen …")
        let db = Firestore.firestore()
        var map: [String:String] = [:]
        var created: [ClassInfo] = []
        let group = DispatchGroup()
        var firstError: Error?

        for c in oldClasses {
            group.enter()

            generateUniqueAccessCode { accessCode in
                if accessCode == nil {
                    firstError = NSError(domain: "AccessCode", code: -1,
                                         userInfo: [NSLocalizedDescriptionKey: "Konnte keinen Zugangscode erzeugen"])
                    group.leave()
                    return
                }

                var data: [String: Any] = [
                    "name": c.name,
                    "schoolID": newID,
                    "accessCode": accessCode!,
                    "createdAt": FieldValue.serverTimestamp()
                ]
                let filteredTeachers = c.teacherIds.filter { selectedTeacherIDs.contains($0) }
                data["teacherIds"] = filteredTeachers

                let newRef = db.collection("classes").document()
                newRef.setData(data) { err in
                    if let err = err, firstError == nil {
                        firstError = err
                    } else {
                        map[c.id] = newRef.documentID
                        created.append(
                            ClassInfo(
                                id: newRef.documentID,
                                name: c.name,
                                teacherIds: filteredTeachers,
                                schoolID: newID,
                                accessCode: accessCode!
                            )
                        )
                    }
                    group.leave()
                }
            }
        }

        group.notify(queue: .main) {
            if let e = firstError { completion(.failure(e)) }
            else { completion(.success((map, created.sorted{ $0.name < $1.name }))) }
        }
    }

    // Resets / Feedback
    private func resetAllInputs() {
        // Felder & Auswahl wirklich leeren
        self.newSchoolName = ""
        self.yearLabel = ""
        self.selectedTeacherIDs.removeAll()
        self.newSchoolID = nil
        self.classIdMap = [:]
        self.newClasses = []
        // Progress UI aufräumen
        self.isRunning = false
        self.stepTitle = ""
        self.subStatus = ""
        self.percent = 0
        self.errorMessage = nil
        // Option: Alte Daten neu laden (falls Admin gleich nochmal machen will)
        self.loadTeachers()
        self.loadOldClasses()
    }
    private func haptic() {
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.impactOccurred()
    }
    private func successHaptic() {
        let gen = UINotificationFeedbackGenerator()
        gen.notificationOccurred(.success)
    }
    
    // UI Helpers
    private func step(_ title: String, _ sub: String) { stepTitle = title; subStatus = sub }
    private func fail(_ msg: String) { isRunning = false; errorMessage = msg }
}

// MARK: - Success types & sheet

struct SuccessSummary: Identifiable {
    let id = UUID()
    let schoolName: String
    let yearLabel: String
    let newSchoolID: String
    let teacherCount: Int
    let classCount: Int
    let movedStudentsCount: Int
}

private struct SuccessSheet: View {
    let summary: SuccessSummary
    let onClose: () -> Void
    
    @State private var animate = false
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(UIColor.systemGroupedBackground).ignoresSafeArea()
                
                VStack(spacing: 20) {
                    // Icon / Animation
                    ZStack {
                        Circle()
                            .fill(Color.green.opacity(0.15))
                            .frame(width: 110, height: 110)
                            .scaleEffect(animate ? 1 : 0.7)
                            .opacity(animate ? 1 : 0.4)
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 56, weight: .semibold))
                            .foregroundColor(.green)
                            .scaleEffect(animate ? 1 : 0.8)
                    }
                    .padding(.top, 16)
                    .onAppear {
                        withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                            animate = true
                        }
                    }
                    
                    // Titel
                    VStack(spacing: 6) {
                        Text("Jahreswechsel abgeschlossen")
                            .font(.title3.bold())
                        Text("\(summary.schoolName) • \(summary.yearLabel)")
                            .foregroundColor(.secondary)
                    }
                    
                    // Infos
                    VStack(spacing: 10) {
                        InfoRow(icon: "person.3", text: "\(summary.teacherCount) Lehrer übernommen")
                        InfoRow(icon: "building.2", text: "\(summary.classCount) Klassen erstellt (mit Zugangscode)")
                        InfoRow(icon: "person.crop.circle.badge.checkmark", text: "\(summary.movedStudentsCount) Schüler zugewiesen")
                        HStack(spacing: 6) {
                            Image(systemName: "number").foregroundColor(.secondary)
                            Text("Neue School ID: ")
                                .foregroundColor(.secondary)
                            Text(summary.newSchoolID.prefix(8) + "…")
                                .font(.system(.body, design: .monospaced)).bold()
                        }
                        .padding(.top, 4)
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.secondarySystemBackground)))
                    .padding(.horizontal)
                    
                    // Nur EIN Button: Fertig
                    Button(action: onClose) {
                        HStack {
                            Image(systemName: "checkmark")
                            Text("Fertig")
                                .fontWeight(.semibold)
                        }
                        .foregroundColor(.brown)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.brown.opacity(0.12)))
                    }
                    .padding(.horizontal)
                    
                    Spacer(minLength: 12)
                }
                .navigationTitle("Erfolg")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }
    
    private struct InfoRow: View {
        let icon: String
        let text: String
        var body: some View {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundColor(.secondary)
                Text(text)
                Spacer()
            }
        }
    }
}


// MARK: - Utilities / Models in dieser Datei belassen

/// 6-stelligen Code erzeugen
private func generateAccessCode() -> String {
    String(format: "%06d", Int.random(in: 0...999_999))
}

/// Erzeugt einen eindeutigen Zugangscode (prüft gegen `classes.accessCode`).
/// Versucht bis zu 10x, dann gibt `nil` zurück.
private func generateUniqueAccessCode(attempt: Int = 0, completion: @escaping (String?) -> Void) {
    if attempt >= 10 { completion(nil); return }

    let db = Firestore.firestore()
    let code = generateAccessCode()

    db.collection("classes")
        .whereField("accessCode", isEqualTo: code)
        .limit(to: 1)
        .getDocuments { snap, _ in
            if let count = snap?.documents.count, count == 0 {
                completion(code) // frei
            } else {
                generateUniqueAccessCode(attempt: attempt + 1, completion: completion)
            }
        }
}

// MARK: - ReassignStudentsSheet (Schüler manuell zuweisen)
struct ReassignStudentsSheet: View {
    let oldClasses: [ClassInfo]
    let newClasses: [ClassInfo]
    let newSchoolID: String
    var onComplete: (Int) -> Void   // meldet Anzahl der übertragenen Schüler zurück
    
    @Environment(\.dismiss) private var dismiss
    
    @State private var studentsPerOldClass: [String:[ClassStudent]] = [:]
    @State private var targetClassPerStudent: [String:String] = [:]
    @State private var isLoading = true
    @State private var isWriting = false
    @State private var progress: Double = 0
    @State private var errorMessage: String?
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(UIColor.systemGroupedBackground).ignoresSafeArea()
                if isLoading {
                    VStack { ProgressView(); Text("Schüler werden geladen …").foregroundColor(.secondary) }
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            ForEach(oldClasses, id: \.id) { oc in
                                SectionCard(title: oc.name) {
                                    let list = studentsPerOldClass[oc.id] ?? []
                                    if list.isEmpty {
                                        Text("Keine Schüler").font(.footnote).foregroundColor(.secondary)
                                    } else {
                                        ForEach(list, id: \.id) { st in
                                            StudentAssignRow(
                                                student: st,
                                                newClasses: newClasses,
                                                selection: Binding(
                                                    get: { targetClassPerStudent[st.id] ?? "" },
                                                    set: { targetClassPerStudent[st.id] = $0 }
                                                )
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.top, 12)
                        .padding(.bottom, 12)
                    }
                }
                
                if isWriting {
                    Color.black.opacity(0.25).ignoresSafeArea()
                    VStack(spacing: 10) {
                        ProgressView(value: progress)
                            .frame(width: 220)
                        Text("Übertrage Schüler …").font(.footnote).foregroundColor(.secondary)
                    }
                    .padding(18)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.systemBackground)))
                    .shadow(radius: 10)
                }
            }
            .navigationTitle("Schüler zuweisen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") {
                        onComplete(0)   // keine Übertragung
                        dismiss()
                    }.disabled(isWriting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Übertragen") { writeTransfers() }
                        .disabled(isLoading || isWriting || targetClassPerStudent.values.allSatisfy({ $0.isEmpty }))
                }
            }
        }
        .onAppear(perform: loadAllStudents)
    }
    
    private func loadAllStudents() {
        isLoading = true; errorMessage = nil
        let db = Firestore.firestore()
        let group = DispatchGroup()
        var result: [String:[ClassStudent]] = [:]
        for oc in oldClasses {
            group.enter()
            db.collection("classes").document(oc.id).collection("students")
                .getDocuments { snap, err in
                    if let err = err { print("Load students error for \(oc.name): \(err.localizedDescription)") }
                    let arr: [ClassStudent] = (snap?.documents ?? []).compactMap { d in
                        let v = d.data()
                        return ClassStudent(
                            id: d.documentID,
                            name: v["name"] as? String ?? "Unbekannt",
                            schoolID: v["schoolID"] as? String ?? ""
                        )
                    }
                    result[oc.id] = arr.sorted{ $0.name < $1.name }
                    group.leave()
                }
        }
        group.notify(queue: .main) {
            studentsPerOldClass = result
            isLoading = false
        }
    }
    
    private func writeTransfers() {
        isWriting = true
        progress = 0
        let db = Firestore.firestore()
        
        var items: [(student: ClassStudent, sourceClassId: String, targetClassId: String)] = []
        for (oc, list) in studentsPerOldClass {
            for s in list {
                if let tc = targetClassPerStudent[s.id], !tc.isEmpty {
                    items.append((s, oc, tc))
                }
            }
        }
        guard !items.isEmpty else {
            isWriting = false
            onComplete(0)
            dismiss()
            return
        }
        
        let chunkSize = 400
        let chunks: [[(student: ClassStudent, sourceClassId: String, targetClassId: String)]] =
            stride(from: 0, to: items.count, by: chunkSize).map { Array(items[$0..<min($0+chunkSize, items.count)]) }
        
        let outer = DispatchGroup()
        var failed = false
        var doneChunks = 0.0
        
        for chunk in chunks {
            outer.enter()
            let batch = db.batch()
            for item in chunk {
                let target = db.collection("classes").document(item.targetClassId).collection("students").document(item.student.id)
                let data: [String:Any] = [
                    "name": item.student.name,
                    "schoolID": newSchoolID,
                    "classId": item.targetClassId
                ]
                batch.setData(data, forDocument: target, merge: true)
            }
            batch.commit { err in
                if let _ = err { failed = true }
                doneChunks += 1
                progress = doneChunks / Double(chunks.count)
                outer.leave()
            }
        }
        
        outer.notify(queue: .main) {
            isWriting = false
            if failed { errorMessage = "Einige Übertragungen sind fehlgeschlagen." }
            onComplete(items.count)       // Anzahl geplanter Übertragungen
            dismiss()
        }
    }
}

// MARK: - UI Bausteine

private struct InfoCard: View {
    let title: String, value: String, icon: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) { Image(systemName: icon).foregroundColor(.brown); Text(title).font(.footnote).foregroundColor(.secondary) }
            Text(value).font(.system(size: 16, weight: .semibold))
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.secondarySystemBackground)))
    }
}

private struct EntryCard: View {
    let title: String, placeholder: String, icon: String
    @Binding var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) { Image(systemName: icon).foregroundColor(.brown); Text(title).font(.footnote).foregroundColor(.secondary) }
            TextField(placeholder, text: $text)
                .textInputAutocapitalization(.words)
                .padding(.horizontal, 12).frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(UIColor.secondarySystemBackground)))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.secondarySystemBackground)))
    }
}

private struct PlaceholderCard: View {
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle")
            Text(text)
        }
        .foregroundColor(.secondary)
        .padding()
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.2)))
    }
}

private struct ErrorCard: View {
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
            Text(text)
        }
        .foregroundColor(.secondary)
        .padding()
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(UIColor.secondarySystemBackground)))
    }
}

private struct SelectRow: View {
    let title: String
    let subtitle: String?
    let isSelected: Bool
    let iconLetter: String
    let onToggle: () -> Void
    
    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(Color.brown.opacity(0.12)).frame(width: 40, height: 40)
                    Text(iconLetter).font(.system(size: 16, weight: .bold)).foregroundColor(.brown)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundColor(.primary)
                    if let s = subtitle, !s.isEmpty {
                        Text(s).font(.footnote).foregroundColor(.secondary)
                    }
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isSelected ? .brown : .secondary).font(.system(size: 20, weight: .semibold))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(UIColor.secondarySystemBackground)))
        }.buttonStyle(.plain)
    }
}

private struct TagPill: View {
    let text: String
    var body: some View {
        Text(text).font(.footnote).foregroundColor(.brown)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Capsule().fill(Color.brown.opacity(0.12)))
    }
}

private struct FlexibleGrid<Data: RandomAccessCollection, Content: View>: View where Data.Element: Identifiable {
    private let data: Data; private let content: (Data.Element) -> Content
    private let columns: [GridItem] = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
    init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content) { self.data = data; self.content = content }
    var body: some View { LazyVGrid(columns: columns, alignment: .leading, spacing: 8) { ForEach(data) { content($0) } } }
}

private struct ProgressOverlay: View {
    let stepTitle: String; let subStatus: String; let percent: Double
    var body: some View {
        Color.black.opacity(0.25).ignoresSafeArea()
        VStack(spacing: 12) {
            Text(stepTitle.isEmpty ? "Arbeite…" : stepTitle).font(.headline)
            if !subStatus.isEmpty { Text(subStatus).font(.footnote).foregroundColor(.secondary) }
            ProgressView(value: percent).frame(width: 220)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.systemBackground)))
        .shadow(radius: 10)
    }
}

private struct SectionCard<Content: View>: View {
    let title: String; @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(UIColor.secondarySystemBackground)))
    }
}

private struct StudentAssignRow: View {
    let student: ClassStudent
    let newClasses: [ClassInfo]
    @Binding var selection: String
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color.brown.opacity(0.12)).frame(width: 36, height: 36)
                Text(student.name.prefix(1).uppercased()).font(.system(size: 14, weight: .bold)).foregroundColor(.brown)
            }
            Text(student.name).lineLimit(1)
            Spacer()
            Menu {
                Picker("Zielklasse", selection: $selection) {
                    Text("—").tag("")
                    ForEach(newClasses, id: \.id) { c in Text(c.name).tag(c.id) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(selectionName).foregroundColor(selection.isEmpty ? .secondary : .primary)
                    Image(systemName: "chevron.down").foregroundColor(.secondary)
                }
                .padding(.horizontal, 10).frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(UIColor.tertiarySystemBackground)))
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(UIColor.secondarySystemBackground)))
    }
    private var selectionName: String {
        newClasses.first(where: { $0.id == selection })?.name ?? "Zielklasse"
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
#endif
