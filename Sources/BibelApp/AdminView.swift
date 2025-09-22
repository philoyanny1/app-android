#if canImport(SwiftUI)
import SwiftUI
import FirebaseFirestore
import FirebaseAuth
import FirebaseFunctions

// Helper structs for alerts
struct SuccessItem: Identifiable {
    let id = UUID()
    let message: String
}

struct AdminView: View {
    let onLogout: () -> Void
    @State private var teachers: [User] = []
    @State private var classes: [ClassInfo] = []
    @State private var showTeacherList = true

    @State private var newTeacherName = ""
    @State private var newTeacherEmail = ""
    @State private var newClassName = ""
    @State private var selectedTeacherIds: [String] = []
    @State private var errorMessage: String? = nil
    @State private var showEditTeacherSheet = false
    @State private var editingClass: ClassInfo? = nil
    @State private var showAddTeacherSheet = false
    @State private var showAddClassSheet = false
    @State private var showCredentialsAlert = false
    @State private var createdAccountEmail = ""
    @State private var createdAccountPassword = ""
    @State private var successMessage: String? = nil
    @State private var isRefreshing = false
    @State private var classToDelete: ClassInfo? = nil
    @State private var showDeleteConfirmation = false
    @State private var showErrorToast = false
    @State private var showSuccessToast = false
    @State private var adminName = "Administrator"
    @State private var schoolName = "Schule"
    @State private var showLogoutConfirm = false
    @State private var showSettingsSheet = false
    
    @EnvironmentObject var userSession: UserSession
    
    // Farbschema
    private let primaryColor = Color.brown
    private let accentColor = Color(hex: "FF9F1C")
    
    var body: some View {
        NavigationView {
            ZStack {
                // Hintergrundfarbe
                Color(UIColor.systemBackground).ignoresSafeArea()
                
                // Wellenhintergrund oben
                VStack {
                    WaveShape()
                        .fill(LinearGradient(
                            gradient: Gradient(colors: [primaryColor.opacity(0.7), primaryColor.opacity(0.3)]),
                            startPoint: .top,
                            endPoint: .bottom
                        ))
                        .frame(height: 200)
                    
                    Spacer()
                }
                .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Modernes Header mit Benutzerinformationen
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center) {
                            // Profilkreis
                            ZStack {
                                Circle()
                                    .fill(LinearGradient(
                                        gradient: Gradient(colors: [primaryColor.opacity(0.7), primaryColor.opacity(0.9)]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ))
                                    .frame(width: 50, height: 50)
                                
                                Text(String(adminName.prefix(1)))
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            
                            VStack(alignment: .leading, spacing: 4) {
                                // Willkommenstext mit Name
                                Text("Willkommen, \(adminName)")
                                    .font(.title3)
                                    .fontWeight(.bold)
                                    .foregroundColor(.primary)
                                
                                // Schule
                                Text(schoolName)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            // Admin-Indikator
                            Text("Admin")
                                .font(.caption)
                                .fontWeight(.medium)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule()
                                        .fill(primaryColor.opacity(0.2))
                                )
                                .foregroundColor(primaryColor)
                            
                            Button(action: {
                                showSettingsSheet = true
                                }) {
                                    Image(systemName: "gearshape")
                                        .font(.system(size: 18))
                                        .foregroundColor(.primary)
                                        .padding(8)
                                        .background(
                                            Circle().fill(Color.gray.opacity(0.13))
                                        )
                                }
                            
                            // Logout-Button
                            Button(action: {
                                showLogoutConfirm = true
                            }) {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                                    .font(.system(size: 18))
                                    .foregroundColor(.red.opacity(0.7))
                                    .padding(8)
                                    .background(
                                        Circle()
                                            .fill(Color.red.opacity(0.1))
                                    )
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 20)
                    .padding(.bottom, 15)
                    
                    // Segmentierter Reiter für Lehrer/Klassen
                    HStack(spacing: 0) {
                        ForEach(0..<2, id: \.self) { index in
                            Button(action: {
                                withAnimation(.spring()) {
                                    showTeacherList = index == 0
                                }
                            }) {
                                Text(index == 0 ? "Lehrer" : "Klassen")
                                    .font(.system(size: 16, weight: showTeacherList == (index == 0) ? .semibold : .regular))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(
                                        ZStack {
                                            if showTeacherList == (index == 0) {
                                                Capsule()
                                                    .fill(primaryColor)
                                                    .matchedGeometryEffect(id: "SegmentHighlight", in: namespace)
                                            }
                                        }
                                    )
                                    .foregroundColor(showTeacherList == (index == 0) ? .white : .primary)
                            }
                        }
                    }
                    .background(
                        Capsule()
                            .fill(Color(UIColor.secondarySystemBackground))
                    )
                    .clipShape(Capsule())
                    .padding(.horizontal, 20)
                    .padding(.bottom, 15)
                    
                    // Inhalt je nach Auswahl
                    if showTeacherList {
                        // Lehrer-Liste
                        ScrollView {
                            LazyVStack(spacing: 15) {
                                ForEach(teachers) { teacher in
                                    ModernTeacherCard(teacher: teacher)
                                }
                                
                                if teachers.isEmpty {
                                    emptyStateView(
                                        icon: "person.2.slash",
                                        title: "Keine Lehrer gefunden",
                                        message: "Füge Lehrer hinzu, um zu beginnen"
                                    )
                                    .padding(.top, 60)
                                }
                                
                                // Extra space at bottom for FAB
                                Color.clear.frame(height: 80)
                            }
                            .padding(.horizontal)
                            .padding(.top, 8)
                        }
                        .refreshable {
                            hapticFeedback(.medium)
                            await refreshDataAsync()
                        }
                        .transition(.opacity.combined(with: .move(edge: .leading)))
                    } else {
                        // Klassen-Liste
                        ScrollView {
                            LazyVStack(spacing: 15) {
                                ForEach(classes) { classItem in
                                    ModernClassCard(
                                        classItem: classItem,
                                        teacherNames: teacherNamesString(for: classItem),
                                        onEdit: { showEditTeachersDialog(for: classItem) },
                                        onDelete: { classToDelete = classItem; showDeleteConfirmation = true }
                                    )
                                }
                                
                                if classes.isEmpty {
                                    emptyStateView(
                                        icon: "building.2.slash",
                                        title: "Keine Klassen gefunden",
                                        message: "Füge Klassen hinzu, um zu beginnen"
                                    )
                                    .padding(.top, 60)
                                }
                                
                                // Extra space at bottom for FAB
                                Color.clear.frame(height: 80)
                            }
                            .padding(.horizontal)
                            .padding(.top, 8)
                        }
                        .refreshable {
                            hapticFeedback(.medium)
                            await refreshDataAsync()
                        }
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                    }
                }
                
                // Floating Action Button
                floatingActionButton
                
                // Error Toast
                if showErrorToast, let errorMessage = errorMessage {
                    VStack {
                        Spacer()
                        
                        HStack(spacing: 12) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.system(size: 20))
                                .foregroundColor(.white)
                            
                            Text(errorMessage)
                                .font(.subheadline)
                                .foregroundColor(.white)
                                .lineLimit(2)
                            
                            Spacer()
                            
                            Button(action: {
                                withAnimation {
                                    showErrorToast = false
                                    self.errorMessage = nil
                                }
                            }) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.white.opacity(0.7))
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.red.opacity(0.9))
                                .shadow(color: Color.black.opacity(0.15), radius: 10, x: 0, y: 5)
                        )
                        .padding(.horizontal, 20)
                        .padding(.bottom, 30)
                    }
                    .transition(.move(edge: .bottom))
                    .animation(.spring(), value: showErrorToast)
                }
                
                // Success Toast
                if showSuccessToast, let successMessage = successMessage {
                    VStack {
                        Spacer()
                        
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 20))
                                .foregroundColor(.white)
                            
                            Text(successMessage)
                                .font(.subheadline)
                                .foregroundColor(.white)
                                .lineLimit(2)
                            
                            Spacer()
                            
                            Button(action: {
                                withAnimation {
                                    showSuccessToast = false
                                    self.successMessage = nil
                                }
                            }) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.white.opacity(0.7))
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.green.opacity(0.9))
                                .shadow(color: Color.black.opacity(0.15), radius: 10, x: 0, y: 5)
                        )
                        .padding(.horizontal, 20)
                        .padding(.bottom, 30)
                    }
                    .transition(.move(edge: .bottom))
                    .animation(.spring(), value: showSuccessToast)
                }
            }
            .onAppear {
                fetchAdminName()
                fetchSchoolName()
                fetchTeachers()
                fetchClasses()
                checkUserClaims()
            }
            .onChange(of: errorMessage) { newValue in
                withAnimation {
                    showErrorToast = newValue != nil
                }
                
                if newValue != nil {
                    // Auto-hide after 3 seconds
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        withAnimation {
                            showErrorToast = false
                            errorMessage = nil
                        }
                    }
                }
            }
            .onChange(of: successMessage) { newValue in
                withAnimation {
                    showSuccessToast = newValue != nil
                }
                
                if newValue != nil {
                    // Auto-hide after 3 seconds
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        withAnimation {
                            showSuccessToast = false
                            successMessage = nil
                        }
                    }
                }
            }
            .navigationBarHidden(true)
            .alert(isPresented: $showLogoutConfirm) {
                Alert(
                    title: Text("Ausloggen"),
                    message: Text("Möchten Sie sich wirklich abmelden?"),
                    primaryButton: .destructive(Text("Ausloggen")) {
                        onLogout()
                    },
                    secondaryButton: .cancel(Text("Abbrechen"))
                )
            }
            .sheet(isPresented: $showEditTeacherSheet) {
                if let classItem = editingClass {
                    editTeacherSheet(classItem: classItem)
                }
            }
            .sheet(isPresented: $showAddTeacherSheet) {
                addTeacherSheet
            }
            .sheet(isPresented: $showSettingsSheet) {
                AdminSettingsView()
            }
            .sheet(isPresented: $showAddClassSheet) {
                addClassSheet
            }
            .confirmationDialog(
                "Klasse wirklich löschen?",
                isPresented: $showDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Löschen", role: .destructive) {
                    hapticFeedback(.medium)
                    if let classToDelete = classToDelete,
                       let index = classes.firstIndex(where: { $0.id == classToDelete.id }) {
                        deleteClass(at: IndexSet([index]))
                    }
                }
                Button("Abbrechen", role: .cancel) {
                    classToDelete = nil
                }
            } message: {
                if let classToDelete = classToDelete {
                    Text("Sind Sie sicher, dass Sie die Klasse \"\(classToDelete.name)\" löschen möchten? Dies kann nicht rückgängig gemacht werden.")
                } else {
                    Text("")
                }
            }
        }
    }
    
    // MARK: - UI Components
    
    var floatingActionButton: some View {
        VStack {
            Spacer()
            
            HStack {
                Spacer()
                
                Button(action: {
                    hapticFeedback(.medium)
                    if showTeacherList {
                        showAddTeacherSheet = true
                    } else {
                        showAddClassSheet = true
                    }
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .bold))
                        
                        Text(showTeacherList ? "Lehrer hinzufügen" : "Klasse hinzufügen")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.vertical, 14)
                    .padding(.horizontal, 20)
                    .background(
                        Capsule()
                            .fill(
                                LinearGradient(
                                    gradient: Gradient(colors: [primaryColor, primaryColor.opacity(0.8)]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                    .shadow(color: primaryColor.opacity(0.4), radius: 8, x: 0, y: 4)
                }
                .padding(.trailing, 20)
                .padding(.bottom, 50)
            }
        }
    }
    
    func emptyStateView(icon: String, title: String, message: String) -> some View {
        VStack(spacing: 20) {
            Image(systemName: icon)
                .font(.system(size: 50))
                .foregroundColor(.gray.opacity(0.6))
            
            Text(title)
                .font(.headline)
                .foregroundColor(.gray)
            
            Text(message)
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .padding(.top, 50)
    }
    
    struct ModernTeacherCard: View {
        let teacher: User
        @State private var isPressed = false
        
        var body: some View {
            HStack(spacing: 15) {
                // Avatar mit Initialen
                ZStack {
                    Circle()
                        .fill(Color.brown.opacity(0.15))
                        .frame(width: 50, height: 50)
                    
                    Text(teacher.name.prefix(1).uppercased())
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.brown)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(teacher.name)
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    HStack(spacing: 5) {
                        Image(systemName: "envelope.fill")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Text(teacher.email)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 15)
                    .fill(Color(UIColor.secondarySystemBackground))
                    .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            )
            .scaleEffect(isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
            .onTapGesture {
                hapticFeedback(.light)
                
                withAnimation {
                    isPressed = true
                }
                
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    withAnimation {
                        isPressed = false
                    }
                }
            }
        }
    }
    
    struct ModernClassCard: View {
        let classItem: ClassInfo
        let teacherNames: String
        let onEdit: () -> Void
        let onDelete: () -> Void
        
        var body: some View {
            NavigationLink(destination: AdminClassDetailView(classItem: classItem)) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        // Icon
                        ZStack {
                            Circle()
                                .fill(Color.brown.opacity(0.15))
                                .frame(width: 46, height: 46)
                            
                            Image(systemName: "building.2")
                                .font(.system(size: 20))
                                .foregroundColor(.brown)
                        }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            // Klassenname
                            Text(classItem.name)
                                .font(.headline)
                                .foregroundColor(.primary)
                            
                            // Lehrer-Info
                            HStack {
                                Image(systemName: "person.2")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                
                                Text(teacherNames)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        
                        Spacer()
                        
                        // Aktionsbuttons
                        HStack(spacing: 10) {
                            Button(action: {
                                hapticFeedback(.light)
                                onEdit()
                            }) {
                                Image(systemName: "pencil")
                                    .font(.system(size: 14))
                                    .foregroundColor(.white)
                                    .frame(width: 32, height: 32)
                                    .background(Color.brown)
                                    .cornerRadius(8)
                            }
                            
                            Button(action: {
                                hapticFeedback(.medium)
                                onDelete()
                            }) {
                                Image(systemName: "trash")
                                    .font(.system(size: 14))
                                    .foregroundColor(.white)
                                    .frame(width: 32, height: 32)
                                    .background(Color.red)
                                    .cornerRadius(8)
                            }
                        }
                    }
                    
                    Divider()
                    
                    // Zugangscode
                    HStack {
                        HStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill(Color(hex: "FF9F1C").opacity(0.2))
                                    .frame(width: 36, height: 36)
                                
                                Image(systemName: "key.fill")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "FF9F1C"))
                            }
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Zugangscode")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                
                                Text(classItem.accessCode)
                                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                                    .foregroundColor(Color(hex: "FF9F1C"))
                            }
                        }
                        
                        Spacer()
                        
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.gray.opacity(0.7))
                    }
                }
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 15)
                        .fill(Color(UIColor.secondarySystemBackground))
                        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
                )
            }
            .buttonStyle(PlainButtonStyle())
        }
    }
    
    func editTeacherSheet(classItem: ClassInfo) -> some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 8) {
                HStack {
                    Button(action: { showEditTeacherSheet = false }) {
                        Text("Abbrechen")
                            .foregroundColor(.red)
                    }
                    
                    Spacer()
                    
                    Text("Lehrer zuordnen")
                        .font(.headline)
                    
                    Spacer()
                    
                    Button(action: {
                        updateClassTeachers(
                            classId: classItem.id,
                            updatedTeacherIds: selectedTeacherIds
                        )
                        showEditTeacherSheet = false
                    }) {
                        Text("Speichern")
                            .foregroundColor(primaryColor)
                            .fontWeight(.semibold)
                    }
                }
                
                // Class info
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(primaryColor.opacity(0.15))
                            .frame(width: 40, height: 40)
                        
                        Image(systemName: "building.2")
                            .foregroundColor(primaryColor)
                    }
                    
                    Text("Klasse: \(classItem.name)")
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    Spacer()
                }
            }
            .padding()
            
            // Teacher list
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(teachers, id: \.id) { teacher in
                        ModernSelectionCell(
                            title: teacher.name,
                            subtitle: teacher.email,
                            isSelected: selectedTeacherIds.contains(teacher.id),
                            action: {
                                hapticFeedback(.light)
                                
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    if selectedTeacherIds.contains(teacher.id) {
                                        selectedTeacherIds.removeAll { $0 == teacher.id }
                                    } else {
                                        selectedTeacherIds.append(teacher.id)
                                    }
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal)
            }
        }
        .presentationDetents([.large])
    }
    
    var addTeacherSheet: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button(action: { showAddTeacherSheet = false }) {
                    Text("Abbrechen")
                        .foregroundColor(.red)
                }
                
                Spacer()
                
                Text("Neuen Lehrer hinzufügen")
                    .font(.headline)
                
                Spacer()
                
                Button(action: {
                    addTeacher()
                    showAddTeacherSheet = false
                }) {
                    Text("Hinzufügen")
                        .foregroundColor(primaryColor)
                        .fontWeight(.semibold)
                }
                .disabled(newTeacherName.isEmpty || !isValidEmail(newTeacherEmail))
                .opacity(newTeacherName.isEmpty || !isValidEmail(newTeacherEmail) ? 0.5 : 1)
            }
            .padding()
            
            ScrollView {
                VStack(spacing: 20) {
                    // Name field
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Name des Lehrers")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        
                        TextField("Name eingeben", text: $newTeacherName)
                            .padding()
                            .background(Color(UIColor.secondarySystemBackground))
                            .cornerRadius(10)
                    }
                    
                    // Email field
                    VStack(alignment: .leading, spacing: 8) {
                        Text("E-Mail des Lehrers")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        
                        TextField("E-Mail eingeben", text: $newTeacherEmail)
                            .padding()
                            .background(Color(UIColor.secondarySystemBackground))
                            .cornerRadius(10)
                            .keyboardType(.emailAddress)
                            .autocapitalization(.none)
                    }
                    
                    // Info box
                    VStack(spacing: 10) {
                        HStack {
                            Image(systemName: "info.circle.fill")
                                .foregroundColor(primaryColor)
                            
                            Text("Hinweis zur Einrichtung")
                                .font(.headline)
                                .foregroundColor(primaryColor)
                            
                            Spacer()
                        }
                        
                        Text("Ein temporäres Passwort wird automatisch erstellt und dem Lehrer per E-Mail zugesendet. Bei der ersten Anmeldung wird der Lehrer aufgefordert, ein neues Passwort zu vergeben.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(primaryColor.opacity(0.1))
                    )
                }
                .padding()
            }
        }
        .presentationDetents([.medium, .large])
    }
    
    var addClassSheet: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button(action: { showAddClassSheet = false }) {
                    Text("Abbrechen")
                        .foregroundColor(.red)
                }
                
                Spacer()
                
                Text("Neue Klasse hinzufügen")
                    .font(.headline)
                
                Spacer()
                
                Button(action: {
                    addClass()
                    showAddClassSheet = false
                }) {
                    Text("Hinzufügen")
                        .foregroundColor(primaryColor)
                        .fontWeight(.semibold)
                }
                .disabled(newClassName.isEmpty || selectedTeacherIds.isEmpty)
                .opacity(newClassName.isEmpty || selectedTeacherIds.isEmpty ? 0.5 : 1)
            }
            .padding()
            
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Class name field
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Name der Klasse")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        
                        TextField("Klassenname eingeben", text: $newClassName)
                            .padding()
                            .background(Color(UIColor.secondarySystemBackground))
                            .cornerRadius(10)
                    }
                    
                    // Teacher selection
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Lehrer auswählen")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            
                            Spacer()
                            
                            if !selectedTeacherIds.isEmpty {
                                Text("\(selectedTeacherIds.count) ausgewählt")
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        Capsule()
                                            .fill(primaryColor.opacity(0.1))
                                    )
                                    .foregroundColor(primaryColor)
                            }
                        }
                        
                        ForEach(teachers, id: \.id) { teacher in
                            ModernSelectionCell(
                                title: teacher.name,
                                subtitle: teacher.email,
                                isSelected: selectedTeacherIds.contains(teacher.id),
                                action: {
                                    hapticFeedback(.light)
                                    
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                        if selectedTeacherIds.contains(teacher.id) {
                                            selectedTeacherIds.removeAll { $0 == teacher.id }
                                        } else {
                                            selectedTeacherIds.append(teacher.id)
                                        }
                                    }
                                }
                            )
                        }
                    }
                    
                    // Info box
                    if !newClassName.isEmpty {
                        VStack(spacing: 10) {
                            HStack {
                                Image(systemName: "info.circle.fill")
                                    .foregroundColor(primaryColor)
                                
                                Text("Nach dem Erstellen der Klasse")
                                    .font(.headline)
                                    .foregroundColor(primaryColor)
                                
                                Spacer()
                            }
                            
                            Text("Ein 6-stelliger Zugangscode wird automatisch generiert. Lehrer können diesen an Schüler weitergeben, um der Klasse beizutreten.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding()
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(primaryColor.opacity(0.1))
                        )
                        .transition(.opacity)
                    }
                }
                .padding()
                .animation(.spring(), value: newClassName)
            }
        }
        .presentationDetents([.large])
    }
    
    struct ModernSelectionCell: View {
        var title: String
        var subtitle: String? = nil
        var isSelected: Bool
        var action: () -> Void

        var body: some View {
            Button(action: action) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .stroke(isSelected ? Color.brown : Color.gray.opacity(0.3), lineWidth: 2)
                            .frame(width: 24, height: 24)
                        
                        if isSelected {
                            Circle()
                                .fill(Color.brown)
                                .frame(width: 16, height: 16)
                        }
                    }
                    .animation(.spring(response: 0.2), value: isSelected)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(.system(size: 16))
                            .foregroundColor(.primary)
                        
                        if let subtitle = subtitle {
                            Text(subtitle)
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    Spacer()
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(isSelected ? Color.brown.opacity(0.1) : Color(UIColor.tertiarySystemBackground))
                )
            }
            .buttonStyle(PlainButtonStyle())
        }
    }
    
    // MARK: - Helper Functions
    
    private func fetchAdminName() {
        guard let userId = Auth.auth().currentUser?.uid else { return }
        
        let db = Firestore.firestore()
        db.collection("users").document(userId).getDocument { document, error in
            if let data = document?.data(), let name = data["name"] as? String {
                self.adminName = name
            }
        }
    }
    
    private func fetchSchoolName() {
        guard let schoolID = userSession.schoolID else { return }
        
        let db = Firestore.firestore()
        db.collection("schools").document(schoolID).getDocument { document, error in
            if let data = document?.data(), let name = data["name"] as? String {
                self.schoolName = name
            }
        }
    }
    
    func refreshDataAsync() async {
        withAnimation {
            isRefreshing = true
        }
        
        fetchTeachers()
        fetchClasses()
        
        // Simulate some loading time
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        
        withAnimation {
            isRefreshing = false
        }
    }
    
    /// Returns teacher names for a class as a comma-separated string
    private func teacherNamesString(for classItem: ClassInfo) -> String {
        let names = classItem.teacherIds.compactMap { id in
            teachers.first(where: { $0.id == id })?.name
        }
        return names.isEmpty ? "–" : names.joined(separator: ", ")
    }
    
    func isValidEmail(_ email: String) -> Bool {
        let emailRegEx = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}"
        let emailPred = NSPredicate(format:"SELF MATCHES %@", emailRegEx)
        return emailPred.evaluate(with: email)
    }
    
    // MARK: - Data Functions
    
    func fetchTeachers() {
        guard let schoolID = userSession.schoolID else {
            self.errorMessage = "Schul-ID fehlt."
            return
        }

        let db = Firestore.firestore()
        db.collection("users")
            .whereField("role", isEqualTo: "teacher")
            .whereField("schoolIDs", arrayContains: schoolID)
            .getDocuments { snapshot, error in
                if let error = error {
                    print("Fehler beim Abrufen der Lehrer: \(error.localizedDescription)")
                    self.errorMessage = "Fehler beim Abrufen der Lehrer: \(error.localizedDescription)"
                } else {
                    self.teachers = snapshot?.documents.compactMap { doc -> User? in
                        let data = doc.data()
                        return User(
                            id: doc.documentID,
                            name: data["name"] as? String ?? "",
                            email: data["email"] as? String ?? "",
                            role: data["role"] as? String ?? "teacher",
                            schoolIDs: data["schoolIDs"] as? [String] ?? []
                        )
                    } ?? []
                }
                
                // Always update after fetching teachers
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    withAnimation {
                        isRefreshing = false
                    }
                }
            }
    }
    
    func deleteClass(at offsets: IndexSet) {
        guard let index = offsets.first else { return }
        
        let classToDelete = classes[index]
        let db = Firestore.firestore()
        
        withAnimation {
            isRefreshing = true
        }
        
        db.collection("classes").document(classToDelete.id).delete { error in
            withAnimation {
                isRefreshing = false
            }
            
            if let error = error {
                self.errorMessage = "Fehler beim Löschen der Klasse: \(error.localizedDescription)"
            } else {
                withAnimation {
                    self.classes.remove(at: index)
                }
                self.errorMessage = nil
                self.successMessage = "Klasse \(classToDelete.name) erfolgreich gelöscht"
            }
        }
    }

    func fetchClasses() {
        guard let schoolID = userSession.schoolID else {
            self.errorMessage = "Schul‑ID fehlt."
            return
        }

        let db = Firestore.firestore()
        db.collection("classes")
            .whereField("schoolID", isEqualTo: schoolID)
            .getDocuments { snapshot, error in
                if let error = error {
                    self.errorMessage = "Fehler beim Abrufen der Klassen: \(error.localizedDescription)"
                    print(errorMessage ?? "")
                } else {
                    self.classes = snapshot?.documents.compactMap { doc -> ClassInfo? in
                        let data = doc.data()
                        return ClassInfo(
                            id: doc.documentID,
                            name: data["name"] as? String ?? "",
                            teacherIds: data["teacherIds"] as? [String] ?? [],
                            schoolID: data["schoolID"] as? String ?? "",
                            accessCode: data["accessCode"] as? String ?? ""
                        )
                    } ?? []
                }
            }
    }

    func addTeacher() {
        guard !newTeacherName.isEmpty else {
            errorMessage = "Name des Lehrers fehlt."
            return
        }
        guard !newTeacherEmail.isEmpty else {
            errorMessage = "E‑Mail des Lehrers fehlt."
            return
        }
        guard let schoolID = userSession.schoolID else {
            errorMessage = "Schul‑ID fehlt."
            return
        }

        withAnimation {
            isRefreshing = true
        }

        let payload: [String: Any] = [
            "name": newTeacherName,
            "email": newTeacherEmail,
            "schoolID": schoolID
        ]

        Functions.functions(region: "us-central1")
            .httpsCallable("createTeacher")
            .call(payload) { result, error in
                withAnimation {
                    self.isRefreshing = false
                }
                
                if let error = error as NSError? {
                    self.errorMessage = error.localizedDescription
                    return
                }

                guard
                    let data = result?.data as? [String: Any],
                    let teacherId = data["id"] as? String
                else {
                    self.errorMessage = "Unerwartetes Antwortformat."
                    return
                }

                let newTeacher = User(
                    id: teacherId,
                    name: self.newTeacherName,
                    email: self.newTeacherEmail,
                    role: "teacher",
                    schoolIDs: [schoolID]
                )
                
                withAnimation {
                    self.teachers.append(newTeacher)
                    self.newTeacherName = ""
                    self.newTeacherEmail = ""
                    self.errorMessage = nil
                    self.successMessage = "Lehrer \(newTeacher.name) erfolgreich hinzugefügt"
                }
            }
    }

    func addClass() {
        guard !newClassName.isEmpty, !selectedTeacherIds.isEmpty else {
            errorMessage = "Klassenname oder Lehrer-IDs fehlen."
            return
        }

        guard let schoolID = userSession.schoolID else {
            errorMessage = "Schul-ID fehlt."
            return
        }

        withAnimation {
            isRefreshing = true
        }
        
        let db = Firestore.firestore()
        let classID = UUID().uuidString
        let accessCode = String(format: "%06d", Int.random(in: 0...999999))
        
        let data: [String: Any] = [
            "name": newClassName,
            "teacherIds": selectedTeacherIds,
            "schoolID": schoolID,
            "accessCode": accessCode
        ]

        db.collection("classes").document(classID).setData(data) { error in
            withAnimation {
                self.isRefreshing = false
            }
            
            if let error = error {
                self.errorMessage = "Fehler beim Hinzufügen der Klasse: \(error.localizedDescription)"
            } else {
                let newClass = ClassInfo(
                    id: classID,
                    name: self.newClassName,
                    teacherIds: self.selectedTeacherIds,
                    schoolID: schoolID,
                    accessCode: accessCode
                )
                
                withAnimation {
                    self.classes.append(newClass)
                    self.successMessage = "Klasse \(self.newClassName) erstellt. Zugangscode: \(accessCode)"
                    self.newClassName = ""
                    self.selectedTeacherIds = []
                }
            }
        }
    }

    func checkUserClaims() {
        if let user = Auth.auth().currentUser {
            user.getIDTokenResult { (result, error) in
                if let error = error {
                    print("Fehler beim Abrufen der Token-Claims: \(error.localizedDescription)")
                } else if let claims = result?.claims {
                    if let role = claims["role"] as? String {
                        print("Rolle des Benutzers: \(role)")
                    } else {
                        print("Keine Rolle vorhanden.")
                    }
                }
            }
        }
    }
    
    func showEditTeachersDialog(for classItem: ClassInfo) {
        editingClass = classItem
        
        guard let schoolID = userSession.schoolID else { return }
        
        withAnimation {
            isRefreshing = true
        }
        
        let db = Firestore.firestore()
        db.collection("classes").document(classItem.id).getDocument { snapshot, error in
            withAnimation {
                self.isRefreshing = false
            }
            
            if let error = error {
                print("Fehler beim Abrufen der Klasse: \(error.localizedDescription)")
                self.errorMessage = "Fehler beim Abrufen der Klasse"
                return
            }
            
            if let data = snapshot?.data(),
               let teacherIds = data["teacherIds"] as? [String] {
                self.selectedTeacherIds = teacherIds
                self.fetchTeachers()
                self.showEditTeacherSheet = true
            }
        }
    }
    
    func updateClassTeachers(classId: String, updatedTeacherIds: [String]) {
        withAnimation {
            isRefreshing = true
        }
        
        let db = Firestore.firestore()
        db.collection("classes").document(classId).updateData([
            "teacherIds": updatedTeacherIds
        ]) { error in
            if let error = error {
                withAnimation {
                    self.isRefreshing = false
                    self.errorMessage = "Fehler beim Aktualisieren der Lehrer: \(error.localizedDescription)"
                }
            } else {
                self.fetchTeachers()
                
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    db.collection("classes")
                        .whereField("schoolID", isEqualTo: self.userSession.schoolID ?? "")
                        .getDocuments { snapshot, error in
                            withAnimation {
                                self.isRefreshing = false
                            }
                            
                            if let error = error {
                                self.errorMessage = "Fehler beim Aktualisieren: \(error.localizedDescription)"
                            } else {
                                self.classes = snapshot?.documents.compactMap { doc -> ClassInfo? in
                                    let data = doc.data()
                                    return ClassInfo(
                                        id: doc.documentID,
                                        name: data["name"] as? String ?? "",
                                        teacherIds: data["teacherIds"] as? [String] ?? [],
                                        schoolID: data["schoolID"] as? String ?? "",
                                        accessCode: data["accessCode"] as? String ?? ""
                                    )
                                } ?? []
                                
                                if let className = self.classes.first(where: { $0.id == classId })?.name {
                                    self.successMessage = "Lehrer für Klasse \(className) aktualisiert"
                                }
                            }
                        }
                }
            }
        }
    }
    
    @Namespace private var namespace
}

// MARK: - Helper Extensions & Structs

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

func hapticFeedback(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
    let generator = UIImpactFeedbackGenerator(style: style)
    generator.impactOccurred()
}
#endif
