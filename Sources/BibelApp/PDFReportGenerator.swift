#if canImport(SwiftUI)
import PDFKit

struct PDFReportGenerator {
    static func generateReport(classInfo: ClassInfo, lessons: [Lesson], attendanceData: [AttendanceRecord]) -> URL? {
        let pdfDocument = PDFDocument()
        let firstPage = PDFPage()
        
        let content = NSMutableAttributedString(string: "Bericht für Klasse: \(classInfo.name)\n\n")
        content.append(NSAttributedString(string: "Unterrichtseinheiten:\n"))
        
        for lesson in lessons {
            content.append(NSAttributedString(string: "- \(lesson.date): \(lesson.topic)\n"))
        }

        content.append(NSAttributedString(string: "\nAnwesenheit:\n"))
        for record in attendanceData {
            content.append(NSAttributedString(string: "\(record.studentName): \(record.status)\n"))
        }

        firstPage.setValue(content, forKey: "attributedString")
        pdfDocument.insert(firstPage, at: 0)

        let tempDir = FileManager.default.temporaryDirectory
        let pdfURL = tempDir.appendingPathComponent("Bericht_\(classInfo.name).pdf")

        // Kein 'do-catch' notwendig, da keine Fehler geworfen werden
        if pdfDocument.write(to: pdfURL) {
            print("PDF erfolgreich gespeichert: \(pdfURL)")
            return pdfURL
        } else {
            print("Fehler beim Speichern des PDF.")
            return nil
        }
    }
}
#endif
