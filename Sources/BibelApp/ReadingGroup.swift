#if canImport(SwiftUI)
// DATEI: ChurchReadingAppView.swift

import SwiftUI
import Firebase
import FirebaseFirestore

// MARK: - Modelle (unverändert)
// Deine Datenmodelle und Enums bleiben exakt gleich.

enum ReadingGroup: String, CaseIterable, Identifiable, Codable {
    case morning = "Morgenweihrauch"
    case service = "Messe"
    case evening = "Abendweihrauch"
    
    var id: String { self.rawValue }
    
    var readings: [ReadingType] {
        switch self {
        case .morning:
            return [.evangelium]
        case .service:
            return [.zabiha, .Altardienst, .evangelium3, .evangelium6, .paulusBrief, .katholischerBrief, .apostelgeschichte, .synexarium, .evangelium]
        case .evening:
            return [.evangelium]
        }
    }
}

enum ReadingType: String, CaseIterable, Identifiable, Codable {
    case zabiha = "Zabiha"
    case Altardienst = "Altardienst"
    case evangelium3 = "Evangelium 3.Stunde"
    case evangelium6 = "Evangelium 6.Stunde"
    case paulusBrief = "Paulusbrief"
    case katholischerBrief = "Katholischer Brief"
    case apostelgeschichte = "Apostelgeschichte"
    case synexarium = "Synexarium"
    case evangelium = "Evangelium"
    
    var id: String { self.rawValue }
}

extension ReadingType {
    static var orderedCases: [ReadingType] {
        return [.zabiha, .Altardienst, .evangelium3, .evangelium6, .paulusBrief, .katholischerBrief, .apostelgeschichte, .synexarium, .evangelium]
    }
}

struct Reading: Identifiable, Codable {
    var id: String?
    var date: Date
    var group: ReadingGroup
    var readingType: ReadingType
    var readers: [String]
    
    init(id: String? = nil, date: Date, group: ReadingGroup, readingType: ReadingType, readers: [String]) {
        self.id = id; self.date = date; self.group = group; self.readingType = readingType; self.readers = readers
    }
}

struct ReaderStats: Identifiable {
    let id: String
    let name: String
    let readingCount: Int
    let detailedStats: [ReadingType: Int]
    
    var formattedCount: String { "\(readingCount) Lesung\(readingCount == 1 ? "" : "en")" }
}

let dateFormatter: DateFormatter = {
    let formatter = DateFormatter(); formatter.dateStyle = .medium; return formatter
}()

// MARK: - ViewModel (Vollständig)
class ReadingViewModel: ObservableObject {
    @Published var readings: [Reading] = []
    private var db = Firestore.firestore()
    
    init() {
        fetchReadings()
    }
    
    func addReader(date: Date, group: ReadingGroup, readingType: ReadingType, reader: String) {
        if var existing = readings.first(where: {
            Calendar.current.isDate($0.date, inSameDayAs: date) &&
            $0.group == group &&
            $0.readingType == readingType
        }) {
            if !existing.readers.contains(reader) {
                existing.readers.append(reader)
                updateReading(existing)
            }
        } else {
            let newReading = Reading(date: date, group: group, readingType: readingType, readers: [reader])
            addReading(newReading)
        }
    }
    
    func addReading(_ reading: Reading) {
        let data: [String: Any] = [
            "date": Timestamp(date: reading.date),
            "group": reading.group.rawValue,
            "readingType": reading.readingType.rawValue,
            "readers": reading.readers
        ]
        db.collection("readings").addDocument(data: data)
    }
    
    func updateReading(_ reading: Reading) {
        guard let id = reading.id else { return }
        let data: [String: Any] = ["readers": reading.readers]
        db.collection("readings").document(id).updateData(data)
    }
    
    func deleteReading(_ reading: Reading) {
        if let documentId = reading.id {
            db.collection("readings").document(documentId).delete { error in
                if let error = error { print("Error removing reading: \(error)") }
            }
        }
    }
    
    func fetchReadings() {
        db.collection("readings").order(by: "date").addSnapshotListener { [weak self] (querySnapshot, error) in
            guard let self = self, let documents = querySnapshot?.documents else {
                print("Error fetching documents: \(error?.localizedDescription ?? "Unknown error")")
                return
            }
            
            DispatchQueue.main.async {
                self.readings = documents.compactMap { doc in
                    let data = doc.data()
                    guard let timestamp = data["date"] as? Timestamp else { return nil }
                    let date = timestamp.dateValue()
                    guard let groupString = data["group"] as? String,
                          let group = ReadingGroup(rawValue: groupString),
                          let readingTypeString = data["readingType"] as? String,
                          let readingType = ReadingType(rawValue: readingTypeString),
                          let readers = data["readers"] as? [String] else { return nil }
                    
                    return Reading(id: doc.documentID, date: date, group: group, readingType: readingType, readers: readers)
                }
            }
        }
    }
    
    func readingsFor(date: Date, group: ReadingGroup) -> [Reading] {
        let filtered = readings.filter { Calendar.current.isDate($0.date, inSameDayAs: date) && $0.group == group }
        return filtered.sorted { (r1, r2) in
            let order = ReadingType.orderedCases
            guard let index1 = order.firstIndex(of: r1.readingType),
                  let index2 = order.firstIndex(of: r2.readingType) else { return false }
            return index1 < index2
        }
    }
    
    func removeReader(from reading: Reading, at index: Int) {
        guard let id = reading.id else { return }
        var updatedReaders = reading.readers
        guard index < updatedReaders.count else { return }
        
        updatedReaders.remove(at: index)
        
        if updatedReaders.isEmpty {
            deleteReading(reading)
        } else {
            let data: [String: Any] = ["readers": updatedReaders]
            db.collection("readings").document(id).updateData(data)
        }
    }
    
    func calculateReaderStats() -> [ReaderStats] {
        var statsDict: [String: (total: Int, details: [ReadingType: Int])] = [:]
        for reading in readings {
            for reader in reading.readers {
                if statsDict[reader] == nil { statsDict[reader] = (0, [:]) }
                statsDict[reader]!.total += 1
                statsDict[reader]!.details[reading.readingType, default: 0] += 1
            }
        }
        return statsDict.map { reader, stats in
            ReaderStats(id: reader, name: reader, readingCount: stats.total, detailedStats: stats.details)
        }.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }
}


// MARK: - Hauptansicht (NEUES DESIGN)
struct ChurchReadingAppView: View {
    @StateObject private var viewModel = ReadingViewModel()
    @State private var selectedDate: Date = Date()
    @State private var showingStats = false
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    CalendarHeaderView(selectedDate: $selectedDate)
                        .padding(.top)

                    Text("Lesungen für \(selectedDate, formatter: dateFormatter)")
                        .font(.title2.bold())
                        .padding(.horizontal)
                    
                    ForEach(ReadingGroup.allCases) { group in
                        ReadingGroupCard(group: group, date: selectedDate, viewModel: viewModel)
                    }
                }
                .padding(.bottom)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Kirchen Lesungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showingStats = true } label: { Image(systemName: "chart.bar.xaxis") }
                }
            }
            .sheet(isPresented: $showingStats) {
                ReaderStatsView(viewModel: viewModel)
            }
        }
        .tint(.brown)
    }
    
}

// MARK: - ReadingGroupCard (NEU)
struct ReadingGroupCard: View {
    let group: ReadingGroup
    let date: Date
    @ObservedObject var viewModel: ReadingViewModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(group.rawValue)
                .font(.headline)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.systemGray5))
            
            ForEach(group.readings, id: \.self) { readingType in
                ReadingRowView(date: date, group: group, readingType: readingType, viewModel: viewModel)
                if readingType != group.readings.last {
                    Divider().padding(.horizontal)
                }
            }
        }
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
        .padding(.horizontal)
    }
}

// MARK: - ReadingRowView (NEUES DESIGN)
// MARK: - ReadingRowView (KORRIGIERT & VERBESSERT MIT AUTO-CLOSE)
struct ReadingRowView: View {
    let date: Date
    let group: ReadingGroup
    let readingType: ReadingType
    @ObservedObject var viewModel: ReadingViewModel
    
    @State private var newReader: String = ""
    @State private var suggestedReaders: [String] = []
    @State private var isAddingReader = false
    @FocusState private var isTextFieldFocused: Bool

    @State private var autoCloseTask: Task<Void, Never>?

    var currentReading: Reading? {
        viewModel.readings.first {
            Calendar.current.isDate($0.date, inSameDayAs: date) &&
            $0.group == group && $0.readingType == readingType
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(readingType.rawValue).font(.headline)
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                        isAddingReader.toggle()
                    }
                    isTextFieldFocused = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundColor(.accentColor)
                        .rotationEffect(.degrees(isAddingReader ? 45 : 0))
                }
            }
            
            if isAddingReader {
                HStack {
                    TextField("Leser hinzufügen...", text: $newReader)
                        .textFieldStyle(.plain)
                        .focused($isTextFieldFocused)
                        .submitLabel(.done)
                        .onSubmit(addReader)
                        .onChange(of: newReader) { _ in
                            autoCloseTask?.cancel()
                            updateSuggestedReaders()
                        }
                    
                    if !newReader.isEmpty {
                        Button(action: addReader) {
                            Image(systemName: "arrow.up.circle.fill").foregroundColor(.accentColor)
                        }
                    }
                }
                .padding(8).background(Color(.systemGray5)).cornerRadius(8)
                .transition(.asymmetric(insertion: .scale(scale: 0.9, anchor: .top).combined(with: .opacity), removal: .opacity))
            }
            
            // KORRIGIERT: Der Code für die Vorschläge wurde wieder eingefügt.
            if !suggestedReaders.isEmpty && isAddingReader {
                FlowLayout(spacing: 6) {
                    ForEach(suggestedReaders, id: \.self) { reader in
                        Text(reader)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.accentColor.opacity(0.2))
                            .foregroundColor(.accentColor)
                            .cornerRadius(10)
                            .onTapGesture {
                                newReader = reader
                                addReader()
                            }
                    }
                }
                .transition(.opacity)
            }

            // KORRIGIERT: Der Code, der die zugewiesenen Leser anzeigt, wurde wieder eingefügt.
            if let reading = currentReading, !reading.readers.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(Array(reading.readers.enumerated()), id: \.element) { index, reader in
                        ReaderChipView(name: reader) {
                            viewModel.removeReader(from: reading, at: index)
                        }
                    }
                }
            } else if !isAddingReader {
                Text("Noch kein Leser zugewiesen").font(.caption).foregroundColor(.secondary)
            }
        }
        .padding()
        .onChange(of: isAddingReader) { shouldBeOpen in
            autoCloseTask?.cancel()

            if shouldBeOpen {
                autoCloseTask = Task {
                    do {
                        try await Task.sleep(for: .seconds(5))
                        withAnimation(.spring()) { isAddingReader = false }
                    } catch { /* Task wurde abgebrochen, alles gut. */ }
                }
            }
        }
    }

    private func addReader() {
        autoCloseTask?.cancel()
        guard !newReader.isEmpty else { return }
        viewModel.addReader(date: date, group: group, readingType: readingType, reader: newReader)
        newReader = ""
        suggestedReaders = []
        isAddingReader = false
    }

    private func updateSuggestedReaders() {
        guard !newReader.isEmpty else {
            suggestedReaders = []; return
        }
        let allReaders = Set(viewModel.readings.flatMap { $0.readers })
        suggestedReaders = allReaders.filter { $0.lowercased().hasPrefix(newReader.lowercased()) }
    }
}


// MARK: - ReaderChipView (NEUES DESIGN)
struct ReaderChipView: View {
    let name: String
    let onDelete: () -> Void
    
    var body: some View {
        HStack(spacing: 6) {
            Text(name).font(.subheadline).lineLimit(1)
            Button(action: onDelete) {
                Image(systemName: "xmark").font(.caption.bold()).foregroundColor(.white.opacity(0.7))
            }.buttonStyle(BorderlessButtonStyle())
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Color.accentColor).foregroundColor(.white)
        .cornerRadius(20)
    }
}

// MARK: - CalendarHeaderView (NEUES DESIGN)
struct CalendarHeaderView: View {
    @Binding var selectedDate: Date
    let calendar = Calendar.current

    var allDates: [Date] {
        guard let startDate = calendar.date(byAdding: .month, value: -2, to: Date()),
              let endDate = calendar.date(byAdding: .month, value: 2, to: Date()) else { return [] }
        var dates: [Date] = []; var currentDate = calendar.startOfDay(for: startDate)
        let finalDate = calendar.startOfDay(for: endDate)
        while currentDate <= finalDate {
            dates.append(currentDate)
            guard let nextDate = calendar.date(byAdding: .day, value: 1, to: currentDate) else { break }
            currentDate = nextDate
        }
        return dates
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(monthAndYearString(for: selectedDate)).font(.headline)
                    Spacer()
                    Button("Heute") {
                        withAnimation(.spring()) {
                            selectedDate = Date()
                            proxy.scrollTo(calendar.startOfDay(for: Date()), anchor: .center)
                        }
                    }
                }.padding(.horizontal)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(allDates, id: \.self) { date in
                            VStack(spacing: 8) {
                                Text(shortWeekdayString(for: date).uppercased()).font(.caption2).foregroundColor(.secondary)
                                Text("\(calendar.component(.day, from: date))").font(.system(size: 18, weight: .semibold, design: .rounded))
                                    .frame(width: 36, height: 36)
                                    .background( ZStack {
                                        if calendar.isDate(date, inSameDayAs: selectedDate) {
                                            Circle().fill(Color.accentColor).shadow(color: .accentColor.opacity(0.4), radius: 5, y: 3)
                                        } else if calendar.isDateInToday(date) { Circle().stroke(Color.accentColor, lineWidth: 1.5) }
                                    })
                                    .foregroundColor(calendar.isDate(date, inSameDayAs: selectedDate) ? .white : .primary)
                            }
                            .id(date).padding(.vertical, 4)
                            .onTapGesture { withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { selectedDate = date } }
                        }
                    }.padding(.horizontal)
                }
            }
            .onAppear { proxy.scrollTo(calendar.startOfDay(for: selectedDate), anchor: .center) }
        }
    }

    func shortWeekdayString(for date: Date) -> String {
        let formatter = DateFormatter(); formatter.dateFormat = "EEE"; return formatter.string(from: date)
    }
    
    func monthAndYearString(for date: Date) -> String {
        let formatter = DateFormatter(); formatter.dateFormat = "MMMM yyyy"; return formatter.string(from: date)
    }
}

// MARK: - FlowLayout (Vollständig)
struct FlowLayout: Layout {
    var spacing: CGFloat = 4
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return arrangeSubviews(sizes: sizes, proposal: proposal)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var currentX = bounds.minX; var currentY = bounds.minY; var rowHeight: CGFloat = 0
        
        for (index, subview) in subviews.enumerated() {
            let size = sizes[index]
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentX = bounds.minX; currentY += rowHeight + spacing; rowHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), anchor: .topLeading, proposal: ProposedViewSize(width: size.width, height: size.height))
            currentX += size.width + spacing; rowHeight = max(rowHeight, size.height)
        }
    }
    
    private func arrangeSubviews(sizes: [CGSize], proposal: ProposedViewSize) -> CGSize {
        var currentX: CGFloat = 0; var currentY: CGFloat = 0; var rowHeight: CGFloat = 0; var maxWidth: CGFloat = 0
        for size in sizes {
            if currentX + size.width > (proposal.width ?? .infinity) && currentX > 0 {
                currentX = 0; currentY += rowHeight + spacing; rowHeight = 0
            }
            currentX += size.width + spacing; rowHeight = max(rowHeight, size.height); maxWidth = max(maxWidth, currentX)
        }
        return CGSize(width: maxWidth, height: currentY + rowHeight)
    }
}

// MARK: - ReaderStatsView (Vollständig)
// MARK: - ReaderStatsView (kompakt, Karten statt List)
struct ReaderStatsView: View {
    @ObservedObject var viewModel: ReadingViewModel
    @Environment(\.dismiss) var dismiss
    @State private var expandedReader: String?
    @State private var searchText: String = ""
    @State private var sortOption: SortOption = .count

    private enum SortOption: String, CaseIterable, Identifiable {
        case alphabetical = "Alphabetisch"
        case count = "Anzahl"
        var id: String { rawValue }
    }

    private var filteredStats: [ReaderStats] {
        let stats = viewModel.calculateReaderStats()
        guard !searchText.isEmpty else { return stats }
        return stats.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    private var sortedStats: [ReaderStats] {
        switch sortOption {
        case .alphabetical: return filteredStats.sorted { $0.name.lowercased() < $1.name.lowercased() }
        case .count:        return filteredStats.sorted { $0.readingCount > $1.readingCount }
        }
    }

    private func readingsFor(reader name: String) -> [Reading] {
        viewModel.readings
            .filter { $0.readers.contains(name) }
            .sorted { $0.date > $1.date } // neu: jüngste zuerst
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {

                    // Suche + Sortierung
                    HStack(spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").foregroundColor(.gray)
                            TextField("Leser suchen", text: $searchText)
                                .textFieldStyle(.plain)
                                .autocapitalization(.none)
                            if !searchText.isEmpty {
                                Button { searchText = "" } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundColor(.gray)
                                }
                            }
                        }
                        .padding(10)
                        .background(Color(.systemBackground))
                        .cornerRadius(12)
                        .shadow(color: .black.opacity(0.06), radius: 6, y: 3)

                        Picker("", selection: $sortOption) {
                            ForEach(SortOption.allCases) { opt in
                                Text(opt.rawValue).tag(opt)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(width: 160)
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)

                    // Kartenliste der Leser
                    VStack(spacing: 12) {
                        ForEach(sortedStats, id: \.id) { stat in
                            ReaderStatCard(
                                stat: stat,
                                isExpanded: expandedReader == stat.id,
                                onToggle: {
                                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                        expandedReader = (expandedReader == stat.id ? nil : stat.id)
                                    }
                                },
                                readings: readingsFor(reader: stat.name)
                            )
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 12)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Leser Statistik")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Fertig") { dismiss() } } }
        }
    }
}

// MARK: - Karten-UI für einzelnen Leser
struct ReaderStatCard: View {
    let stat: ReaderStats
    let isExpanded: Bool
    let onToggle: () -> Void
    let readings: [Reading]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Color.accentColor.opacity(0.15)).frame(width: 42, height: 42)
                    Image(systemName: "person.fill").foregroundColor(.accentColor)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(stat.name).font(.headline)
                    Text(stat.formattedCount).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Button(action: onToggle) {
                    Image(systemName: isExpanded ? "chevron.up.circle.fill" : "chevron.down.circle.fill")
                        .font(.title3)
                        .foregroundColor(.secondary)
                }
            }

            if isExpanded {
                Divider().padding(.vertical, 2)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Einsätze").font(.subheadline).foregroundColor(.secondary)
                    ForEach(readings.prefix(10), id: \.id) { r in
                        HStack {
                            Text(dateFormatter.string(from: r.date)).font(.caption)
                            Spacer()
                            Text(r.readingType.rawValue).font(.caption)
                        }
                        .padding(6)
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                    }
                    if readings.isEmpty {
                        Text("Keine Einträge").font(.caption).foregroundColor(.secondary)
                    }
                }
            }
        }
        .padding(12)
        .cardBackground()
    }
}

// MARK: - Card Background Modifier (für einheitlichen Karten-Look)
fileprivate struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Color(.systemBackground))
            .cornerRadius(14)
            .shadow(color: .black.opacity(0.06), radius: 8, y: 4)
    }
}
fileprivate extension View {
    func cardBackground() -> some View { self.modifier(CardBackground()) }
}
#endif
