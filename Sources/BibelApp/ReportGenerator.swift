#if canImport(SwiftUI)
import UIKit
import PDFKit

class ReportGenerator {
    // Metadaten
    private let pdfMetaData: [String: Any] = [
        String(kCGPDFContextCreator): "BibelApp",
        String(kCGPDFContextAuthor): "Dein Name",
        String(kCGPDFContextTitle): "Anwesenheitsbericht"
    ]
    private let pageSize = CGSize(width: 612, height: 792) // A4-Größe

    // Design-Farben
    private let titleGreen = UIColor(red: 0.2, green: 0.8, blue: 0.2, alpha: 1.0)
    private let checkmarkGreen = UIColor(red: 0.3, green: 0.8, blue: 0.3, alpha: 1.0)
    private let absenceGray = UIColor(red: 0.7, green: 0.7, blue: 0.7, alpha: 1.0)
    private let tableHeaderBackground = UIColor(red: 0.9, green: 0.9, blue: 0.9, alpha: 1.0)
    private let rowBackground = UIColor(red: 0.95, green: 0.95, blue: 0.95, alpha: 1.0)
    
    // Titel des Berichts
    private var reportTitle: String
    
    // Einheitliche Ausrichtung der Werte
    private let valueXPosition: CGFloat = 170
    
    init(reportTitle: String = "Anwesenheitsbericht") {
        self.reportTitle = reportTitle
    }

    func generatePDF(
        reportInfo: ReportInfo,
        students: [ClassStudent],
        lessons: [Lesson],
        attendanceData: [String: [String: String]],
        attendanceSummary: [Int]
    ) -> Data? {
        let pdfRenderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))
        
        // Sortiere Lektionen nach Datum
        let sortedLessons = lessons.sorted(by: { $0.date < $1.date })
        
        // Teile die Lektionen in Gruppen zu je 6 für die Seitenumbrüche auf
        let lessonsPerPage = 6
        let lessonGroups = stride(from: 0, to: sortedLessons.count, by: lessonsPerPage).map {
            Array(sortedLessons[$0..<min($0 + lessonsPerPage, sortedLessons.count)])
        }
        
        // Vorberechne die Gesamtanwesenheiten für jeden Studenten
        let totalAttendances = students.reduce(into: [String: Int]()) { result, student in
            // Zähle alle Anwesenheiten des Studenten
            let attendances = sortedLessons.filter { lesson in
                let attendance = attendanceData[student.id]?[lesson.id]
                return attendance == "✔️" || attendance == "✓"
            }.count
            
            result[student.id] = attendances
        }
        
        // Berechne die Anwesenheit pro Termin
        let attendancesByLesson = sortedLessons.map { lesson in
            let attendees = students.filter { student in
                let attendance = attendanceData[student.id]?[lesson.id]
                return attendance == "✔️" || attendance == "✓"
            }.count
            
            return (lesson, attendees)
        }
        
        // Finde den besten und schlechtesten Termin
        var bestLessons: [(Lesson, Int)] = []
        var worstLessons: [(Lesson, Int)] = []
        
        if let maxAttendance = attendancesByLesson.map({ $0.1 }).max(), maxAttendance > 0 {
            bestLessons = attendancesByLesson.filter { $0.1 == maxAttendance }
        }
        
        // Für den schlechtesten Termin nehmen wir den mit der niedrigsten, aber positiven Anwesenheit
        let nonZeroAttendances = attendancesByLesson.filter { $0.1 > 0 }.map { $0.1 }
        if let minAttendance = nonZeroAttendances.min(), minAttendance > 0 {
            worstLessons = attendancesByLesson.filter { $0.1 == minAttendance }
        }
        
        return pdfRenderer.pdfData { context in
            // Erste Seite mit Übersicht
            context.beginPage()
            var yOffset: CGFloat = 30
            
            // Header mit Titel zeichnen
            yOffset = drawHeader(at: yOffset)
            
            // Übersichtsinformationen zeichnen
            yOffset = drawOverview(
                at: yOffset + 10,
                reportInfo: reportInfo,
                bestLessons: bestLessons,
                worstLessons: worstLessons
            )
            
            // Für jede Gruppe von Lektionen eine Seite erstellen
            for (pageIndex, lessonGroup) in lessonGroups.enumerated() {
                if pageIndex > 0 {
                    context.beginPage()
                    yOffset = 50
                }
                
                // Anwesenheitstabelle zeichnen
                yOffset = drawAttendanceTable(
                    at: yOffset + 20,
                    students: students,
                    lessons: lessonGroup,
                    allLessons: sortedLessons,
                    attendanceData: attendanceData,
                    totalAttendances: totalAttendances
                )
            }
        }
    }
    
    private func drawHeader(at yOffset: CGFloat) -> CGFloat {
        // Zeichne den Titel in Grün
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: 26),
            .foregroundColor: titleGreen
        ]
        
        self.reportTitle.draw(at: CGPoint(x: 30, y: yOffset), withAttributes: titleAttributes)
        
        return yOffset + 40
    }
    
    private func drawOverview(
        at yOffset: CGFloat,
        reportInfo: ReportInfo,
        bestLessons: [(Lesson, Int)],
        worstLessons: [(Lesson, Int)]
    ) -> CGFloat {
        var currentOffset = yOffset
        
        // Linke Spalte - Beschriftungen
        let labels = [
            "Zeitraum",
            "Termine",
            "Personen",
            "ø Besucher pro Termin",
            "ø Termine pro Person",
            "Bester Termin",
            "Schlechtester Termin"
        ]
        
        // Formatiere Prozente mit einer Nachkommastelle
        let formattedAvgVisitors = String(format: "%.1f", reportInfo.avgVisitors)
        let formattedAvgAttendancePercent = String(format: "%.1f", Double(reportInfo.avgAttendancePercent))
        let formattedAvgDatesPerPerson = String(format: "%.1f", reportInfo.avgDatesPerPerson)
        
        // Formatiere den besten Termin Text
        var bestTermText = "Keine Anwesenheiten erfasst"
        if !bestLessons.isEmpty {
            let attendeeCount = bestLessons.first!.1
            let datesFormatted = bestLessons.map { formatDate(from: $0.0.date) }.joined(separator: ", ")
            bestTermText = "\(attendeeCount) Personen anwesend am \(datesFormatted)"
        }
        
        // Formatiere den schlechtesten Termin Text
        var worstTermText = "Keine Anwesenheiten erfasst"
        if !worstLessons.isEmpty {
            let attendeeCount = worstLessons.first!.1
            let datesFormatted = worstLessons.map { formatDate(from: $0.0.date) }.joined(separator: ", ")
            worstTermText = "\(attendeeCount) Personen anwesend am \(datesFormatted)"
        }
        
        // Werte für jede Zeile
        let values = [
            "\(reportInfo.startDate) – \(reportInfo.endDate)",
            "\(reportInfo.totalDates)",
            "\(reportInfo.totalPeople)",
            "\(formattedAvgVisitors) / \(formattedAvgAttendancePercent) %",
            "\(formattedAvgDatesPerPerson) / \(formattedAvgAttendancePercent) %",
            bestTermText,
            worstTermText,
            "Alle"
        ]
        
        // Attribute für Labels und Werte
        let labelAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 12),
            .foregroundColor: UIColor.darkGray
        ]
        
        let valueAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 12),
            .foregroundColor: UIColor.black
        ]
        
        // Zeichne alle Zeilen mit einheitlicher Ausrichtung
        for i in 0..<labels.count {
            labels[i].draw(at: CGPoint(x: 30, y: currentOffset), withAttributes: labelAttributes)
            
            // Für die längeren Werte (Bester/Schlechtester Termin) genug Platz vorsehen
            let maxWidth = pageSize.width - valueXPosition - 30 // Rechten Rand berücksichtigen
            let valueRect = CGRect(x: valueXPosition, y: currentOffset, width: maxWidth, height: 20)
            
            values[i].draw(in: valueRect, withAttributes: valueAttributes)
            currentOffset += 22
        }
        
        return currentOffset + 10
    }
    
    private func drawAttendanceTable(
        at yOffset: CGFloat,
        students: [ClassStudent],
        lessons: [Lesson],
        allLessons: [Lesson],
        attendanceData: [String: [String: String]],
        totalAttendances: [String: Int]
    ) -> CGFloat {
        var currentOffset = yOffset
        
        // Spaltentitel
        let headers = ["Name", "Total", "%"] + lessons.map { formattedDate(from: $0.date) }
        
        // Breitere Datumsspalten
        var columnWidths: [CGFloat] = [100, 40, 40] // Name, Total, %
        
        // Mehr Platz für die Datumsspalten
        let remainingWidth = pageSize.width - 70 - columnWidths.reduce(0, +)
        let dateColumnWidth = max(50, remainingWidth / CGFloat(lessons.count)) // Mindestens 50 Punkte breit
        
        // Fülle die restlichen Spaltenbreiten mit der Datumsbreite
        columnWidths += Array(repeating: dateColumnWidth, count: lessons.count)
        
        // Tabellenkopf mit grauem Hintergrund
        let headerRect = CGRect(x: 30, y: currentOffset, width: pageSize.width - 60, height: 30)
        tableHeaderBackground.setFill()
        UIRectFill(headerRect)
        
        let headerAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: 12),
            .foregroundColor: UIColor.darkGray
        ]
        
        var xOffset: CGFloat = 35
        for (index, header) in headers.enumerated() {
            let columnWidth = columnWidths[index]
            header.draw(in: CGRect(x: xOffset, y: currentOffset + 8, width: columnWidth, height: 15),
                       withAttributes: headerAttributes)
            xOffset += columnWidth
        }
        
        currentOffset += 30
        
        // Zeilen mit alternierenden Hintergründen
        for (index, student) in students.enumerated() {
            // Zeilenhintergrund
            let rowRect = CGRect(x: 30, y: currentOffset, width: pageSize.width - 60, height: 30)
            if index % 2 != 0 {
                rowBackground.setFill()
                UIRectFill(rowRect)
            }
            
            // Name mit speziellem Styling für bestimmte Studenten
            var nameColor = UIColor.black
            if student.name.contains("Monika Tawdros") {
                nameColor = titleGreen
            } else if student.name.contains("Lisa Tawdros") {
                nameColor = UIColor.red
            }
            
            let nameAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 12),
                .foregroundColor: nameColor
            ]
            
            let textAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 12),
                .foregroundColor: UIColor.black
            ]
            
            xOffset = 35
            
            // Name
            student.name.draw(in: CGRect(x: xOffset, y: currentOffset + 8, width: columnWidths[0], height: 15),
                            withAttributes: nameAttributes)
            xOffset += columnWidths[0]
            
            // Verwende die vorberechnete Gesamtanwesenheit
            let totalAttendance = totalAttendances[student.id] ?? 0
            
            // Total (für ALLE Termine)
            "\(totalAttendance)".draw(
                in: CGRect(x: xOffset, y: currentOffset + 8, width: columnWidths[1], height: 15),
                withAttributes: textAttributes
            )
            xOffset += columnWidths[1]
            
            // Prozentsatz mit einer Nachkommastelle (für ALLE Termine)
            let totalPercentage = allLessons.isEmpty ? 0.0 : (Double(totalAttendance) / Double(allLessons.count)) * 100
            String(format: "%.1f %%", totalPercentage).draw(
                in: CGRect(x: xOffset, y: currentOffset + 8, width: columnWidths[2], height: 15),
                withAttributes: textAttributes
            )
            xOffset += columnWidths[2]
            
            // Anwesenheitsmarkierungen nur für die aktuell angezeigten Termine
            for lesson in lessons {
                let attendance = attendanceData[student.id]?[lesson.id]
                
                if student.name == "Mona Rowies" {
                    // Strich für "nicht anwendbar"
                    "–".draw(in: CGRect(x: xOffset + 15, y: currentOffset + 8, width: 10, height: 15),
                           withAttributes: textAttributes)
                } else if attendance == "✓" || attendance == "✔️" {
                    // Grünes Häkchen zeichnen
                    drawCheckmark(at: CGPoint(x: xOffset + 15, y: currentOffset + 10))
                } else {
                    // Graues Symbol für Abwesenheit
                    drawAbsenceMark(at: CGPoint(x: xOffset + 15, y: currentOffset + 10))
                }
                
                xOffset += columnWidths[3]
            }
            
            currentOffset += 30
        }
        
        // Summenzeile
        let summaryRect = CGRect(x: 30, y: currentOffset, width: pageSize.width - 60, height: 25)
        tableHeaderBackground.setFill()
        UIRectFill(summaryRect)
        
        xOffset = 35 + columnWidths[0] + columnWidths[1] + columnWidths[2]
        
        for lesson in lessons {
            let attendeesCount = students.filter { student in
                let attendance = attendanceData[student.id]?[lesson.id]
                return attendance == "✓" || attendance == "✔️"
            }.count
            
            let percentage = students.isEmpty ? 0.0 : (Double(attendeesCount) / Double(students.count)) * 100
            
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.alignment = NSTextAlignment.center
            
            let summaryAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 11),
                .foregroundColor: UIColor.darkGray,
                .paragraphStyle: paragraphStyle
            ]
            
            let text = "\(attendeesCount)\n(\(String(format: "%.1f", percentage)) %)"
            text.draw(in: CGRect(x: xOffset - 10, y: currentOffset + 2, width: columnWidths[3], height: 20),
                     withAttributes: summaryAttributes)
            
            xOffset += columnWidths[3]
        }
        
        return currentOffset + 30
    }
    
    // Hilfsmethode zum Zeichnen eines grünen Häkchens
    private func drawCheckmark(at point: CGPoint) {
        let checkmarkPath = UIBezierPath()
        checkmarkPath.move(to: CGPoint(x: point.x - 5, y: point.y))
        checkmarkPath.addLine(to: CGPoint(x: point.x, y: point.y + 5))
        checkmarkPath.addLine(to: CGPoint(x: point.x + 8, y: point.y - 5))
        checkmarkPath.lineWidth = 1.5
        checkmarkGreen.setStroke()
        checkmarkPath.stroke()
    }
    
    // Hilfsmethode zum Zeichnen eines grauen Kreises mit Schrägstrich
    private func drawAbsenceMark(at point: CGPoint) {
        let circlePath = UIBezierPath(ovalIn: CGRect(x: point.x - 7, y: point.y - 7, width: 14, height: 14))
        absenceGray.setStroke()
        circlePath.lineWidth = 1.5
        circlePath.stroke()
        
        let slashPath = UIBezierPath()
        slashPath.move(to: CGPoint(x: point.x - 5, y: point.y - 5))
        slashPath.addLine(to: CGPoint(x: point.x + 5, y: point.y + 5))
        slashPath.lineWidth = 1.5
        absenceGray.setStroke()
        slashPath.stroke()
    }
    
    // Hilfsmethode für die Datumsformatierung
    private func formattedDate(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM."
        return formatter.string(from: date)
    }
    
    // Hilfsmethode für kurze Datumsformatierung
    private func formatDate(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy"
        return formatter.string(from: date)
    }
}
#endif
