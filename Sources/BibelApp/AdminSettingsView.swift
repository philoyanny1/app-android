#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore

struct AdminSettingsView: View {
    @Environment(\.presentationMode) var presentationMode: Binding<PresentationMode>
    @State private var showClearCacheAlert = false
    @State private var showCacheSuccessToast = false
    @State private var cacheSize: String = "Berechnen..."
    @State private var showSchoolDataView = false
    @State private var showSubjectsView = false
    @State private var showTransferStudentsView = false
    @State private var showSuperAdminView = false
    @EnvironmentObject var userSession: UserSession

    private var appVersion: String {
        #if !SKIP
        return Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        #else
        return "–"
        #endif
    }

    var body: some View {
        ZStack {
            Color(UIColor.systemBackground).ignoresSafeArea()

            VStack {
                WaveShape()
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [Color.brown.opacity(0.7), Color.brown.opacity(0.3)]),
                            startPoint: UnitPoint.top,
                            endPoint: UnitPoint.bottom
                        )
                    )
                    .frame(height: 200)
                Spacer()
            }
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Einstellungen")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .foregroundColor(.white)

                        Text("Verwaltung & Organisation")
                            .font(.subheadline)
                            .foregroundColor(Color.white.opacity(0.8))
                    }

                    Spacer()

                    Button(action: { presentationMode.wrappedValue.dismiss() }) {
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
                .padding(Edge.Set.horizontal, 20)
                .padding(Edge.Set.top, 60)
                .padding(Edge.Set.bottom, 20)

                ScrollView {
                    VStack(spacing: 20) {
                        CardSection(title: "SCHULVERWALTUNG") {
                            SettingMenuItem(
                                title: "Schuldaten",
                                subtitle: "Einrichtungs- und Organisationsdaten verwalten",
                                icon: "building.2",
                                iconColor: Color.blue
                            ) { showSchoolDataView = true }

                            Divider()

                            SettingMenuItem(
                                title: "Fächer verwalten",
                                subtitle: "Fächerliste und Kategorien bearbeiten",
                                icon: "book.fill",
                                iconColor: Color.indigo
                            ) { showSubjectsView = true }
                        }
                        .padding(Edge.Set.horizontal)
                        .padding(Edge.Set.top, 20)

                        CardSection(title: "SCHÜLER-MANAGEMENT") {
                            SettingMenuItem(
                                title: "Schüler übertragen",
                                subtitle: "Teilnehmer zwischen Klassen verschieben",
                                icon: "person.2.crop.square.stack",
                                iconColor: Color.green
                            ) { showTransferStudentsView = true }
                        }
                        .padding(Edge.Set.horizontal)

                        if userSession.isSuperAdmin {
                            CardSection(title: "SYSTEM") {
                                SettingMenuItem(
                                    title: "System-Administration",
                                    subtitle: "Admin-Berechtigungen verwalten",
                                    icon: "shield.checkerboard",
                                    iconColor: Color.purple
                                ) { showSuperAdminView = true }
                            }
                            .padding(Edge.Set.horizontal)
                        }

                        CardSection(title: "DATEN & SPEICHER") {
                            HStack {
                                ZStack {
                                    Circle()
                                        .fill(Color.orange.opacity(0.15))
                                        .frame(width: 42, height: 42)

                                    Image(systemName: "internaldrive")
                                        .font(.system(size: 18))
                                        .foregroundColor(.orange)
                                }

                                VStack(alignment: .leading) {
                                    Text("Aktueller Cache")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundColor(.primary)

                                    Text(cacheSize)
                                        .font(.system(size: 14))
                                        .foregroundColor(Color.secondary)
                                }

                                Spacer()

                                Button(action: { calculateCacheSize() }) {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 16))
                                        .foregroundColor(.blue)
                                }
                            }
                            .padding(Edge.Set.horizontal, 16)
                            .padding(Edge.Set.vertical, 12)

                            Divider()

                            Button(action: { showClearCacheAlert = true }) {
                                HStack {
                                    ZStack {
                                        Circle()
                                            .fill(Color.red.opacity(0.15))
                                            .frame(width: 42, height: 42)

                                        Image(systemName: "trash")
                                            .font(.system(size: 18))
                                            .foregroundColor(.red)
                                    }

                                    VStack(alignment: .leading) {
                                        Text("Cache leeren")
                                            .font(.system(size: 17, weight: .semibold))
                                            .foregroundColor(.primary)

                                        Text("Temporäre Dateien und Downloads entfernen")
                                            .font(.system(size: 14))
                                            .foregroundColor(Color.secondary)
                                    }

                                    Spacer()
                                }
                                .padding(Edge.Set.horizontal, 16)
                                .padding(Edge.Set.vertical, 12)
                            }
                        }
                        .padding(Edge.Set.horizontal)

                        CardSection(title: "ÜBER DIESE APP".uppercased()) {
                            HStack {
                                ZStack {
                                    Circle()
                                        .fill(Color.gray.opacity(0.15))
                                        .frame(width: 42, height: 42)

                                    Image(systemName: "info.circle")
                                        .font(.system(size: 18))
                                        .foregroundColor(.gray)
                                }

                                VStack(alignment: .leading) {
                                    Text("Version")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundColor(.primary)

                                    Text(appVersion)
                                        .font(.system(size: 14))
                                        .foregroundColor(Color.secondary)
                                }

                                Spacer()
                            }
                            .padding(Edge.Set.horizontal, 16)
                            .padding(Edge.Set.vertical, 12)
                        }
                        .padding(Edge.Set.horizontal)

                        Spacer(minLength: 40)
                    }
                    .padding(Edge.Set.bottom, 30)
                }
            }

            if showCacheSuccessToast {
                VStack {
                    Spacer()
                    HStack(spacing: 16) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.system(size: 20))
                        Text("Cache erfolgreich geleert")
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundColor(.white)
                    }
                    .padding(Edge.Set.horizontal, 24)
                    .padding(Edge.Set.vertical, 14)
                    .background(
                        Capsule()
                            .fill(Color.green.opacity(0.9))
                            .shadow(color: Color.black.opacity(0.2), radius: 10, x: 0, y: 5)
                    )
                    .padding(Edge.Set.bottom, 32)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(1)
            }
        }
        .onAppear { calculateCacheSize() }
        .alert(isPresented: $showClearCacheAlert) {
            Alert(
                title: Text("Cache leeren"),
                message: Text("Möchten Sie wirklich alle temporären Dateien löschen? Heruntergeladene Materialien müssen neu geladen werden."),
                primaryButton: Alert.Button.destructive(Text("Leeren")) { clearCache() },
                secondaryButton: Alert.Button.cancel(Text("Abbrechen"))
            )
        }
        #if !SKIP
        .fullScreenCover(isPresented: $showSchoolDataView) {
            NavigationView {
                SchoolDataView()
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button { showSchoolDataView = false } label: {
                                HStack { Image(systemName: "chevron.left"); Text("Einstellungen") }
                            }
                        }
                    }
            }
        }
        .fullScreenCover(isPresented: $showSubjectsView) {
            NavigationView {
                SubjectsManagementView()
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button { showSubjectsView = false } label: {
                                HStack { Image(systemName: "chevron.left"); Text("Einstellungen") }
                            }
                        }
                    }
            }
        }
        .fullScreenCover(isPresented: $showTransferStudentsView) {
            NavigationView {
                YearRolloverView()
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button { showTransferStudentsView = false } label: {
                                HStack { Image(systemName: "chevron.left"); Text("Einstellungen") }
                            }
                        }
                    }
            }
        }
        .fullScreenCover(isPresented: $showSuperAdminView) {
            NavigationView {
                SuperAdminView()
                    .environmentObject(userSession)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button { showSuperAdminView = false } label: {
                                HStack { Image(systemName: "chevron.left"); Text("Einstellungen") }
                            }
                        }
                    }
            }
        }
        #endif
    }

    // MARK: - Cache / Dateien

    #if SKIP
    private func calculateCacheSize() {
        cacheSize = "Nicht verfügbar auf Android"
    }
    private func clearCache() {
        showCacheSuccessToast = true
        cacheSize = "–"
        showCacheSuccessToast = false
    }
    #else
    private func calculateCacheSize() {
        cacheSize = "Berechnen..."
        guard let documentsURL = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask).first else {
            cacheSize = "0 B"
            return
        }

        DispatchQueue.global(qos: .background).async {
            var totalSize: Int64 = 0
            if let enumerator = FileManager.default.enumerator(
                at: documentsURL,
                includingPropertiesForKeys: [.fileSizeKey],
                options: [],
                errorHandler: nil
            ) {
                while let fileURL = enumerator.nextObject() as? URL {
                    if let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize {
                        totalSize += Int64(size)
                    }
                }
            }
            DispatchQueue.main.async {
                if totalSize < 1024 {
                    cacheSize = "\(totalSize) B"
                } else if totalSize < 1024 * 1024 {
                    cacheSize = String(format: "%.1f KB", Double(totalSize) / 1024.0)
                } else {
                    cacheSize = String(format: "%.1f MB", Double(totalSize) / (1024.0 * 1024.0))
                }
            }
        }
    }

    private func clearCache() {
        guard let documentsURL = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        do {
            let items = try FileManager.default.contentsOfDirectory(at: documentsURL, includingPropertiesForKeys: nil)
            for url in items { try? FileManager.default.removeItem(at: url) }
            withAnimation { showCacheSuccessToast = true }
            cacheSize = "0 B"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                withAnimation { showCacheSuccessToast = false }
            }
        } catch {
            print("Fehler beim Leeren des Caches: \(error.localizedDescription)")
        }
    }
    #endif
}

// MARK: - Hilfs-Views

struct SettingMenuItem: View {
    var title: String
    var subtitle: String
    var icon: String
    var iconColor: Color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack { Color.clear
                HStack(spacing: 15) {
                    ZStack {
                        Circle()
                            .fill(iconColor.opacity(0.15))
                            .frame(width: 42, height: 42)
                        Image(systemName: icon)
                            .font(.system(size: 18))
                            .foregroundColor(iconColor)
                    }
                    .padding(Edge.Set.top, 2)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.primary)
                        Text(subtitle)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                    }
                    // .layoutPriority(1)  // ← entfernt, nicht von Skip unterstützt

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.gray)
                }
                .padding(Edge.Set.horizontal, 16)
                .padding(Edge.Set.vertical, 12)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct CardSection<Content: View>: View {
    let title: String
    let content: Content
    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundColor(Color.secondary)
                .padding(Edge.Set.horizontal, 16)
                .padding(Edge.Set.vertical, 12)
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(UIColor.secondarySystemGroupedBackground))
                    .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            )
        }
    }
}

struct SettingsRow: View {
    let title: String
    let subtitle: String
    let icon: String
    let iconColor: Color
    var showChevron: Bool = true
    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(iconColor.opacity(0.15))
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(iconColor)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                Text(subtitle)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color.gray.opacity(0.5))
            }
        }
        // .contentShape(Rectangle()) // bewusst weggelassen (Skip)
    }
}
#endif
