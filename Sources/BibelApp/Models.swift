#if canImport(SwiftUI)
import Foundation

struct ClassInfo: Identifiable {
    var id: String
    var name: String
    var teacherIds: [String]
    var schoolID: String
    var accessCode: String
    
    init(id: String, name: String, teacherIds: [String], schoolID: String, accessCode: String = "") {
        self.id = id
        self.name = name
        self.teacherIds = teacherIds
        self.schoolID = schoolID
        self.accessCode = accessCode
    }
}

struct ClassStudent: Identifiable {
    var id: String
    var name: String
    var schoolID: String // Schul-ID für Schüler hinzufügen
}

struct LessonAttachment: Identifiable, Codable {
    var id: String
    var name: String
    var url: String
    var type: String
}

struct Lesson: Identifiable {
    var id: String
    var topic: String
    var date: Date  // Datum als Date-Objekt
    var classId: String
    var schoolID: String // Schul-ID hinzufügen
    var koptisch: String? // Neues Fach
    var theologie: String? // Neues Fach
    var ritus: String? // Neues Fach
    var attachments: [LessonAttachment] = []
}

struct Attendance: Identifiable {
    var id: String
    var date: String
    var status: String // z. B. "Anwesend" oder "Abwesend"
    var studentId: String // Verknüpfung mit einem Schüler
    var lessonId: String // Verknüpfung mit einer Unterrichtseinheit
}

struct User: Identifiable {
    var id: String
    var name: String
    var email: String
    var role: String // z. B. "admin" oder "teacher"
    var schoolIDs: [String] // Liste der Schul-IDs für Lehrer oder Admins mit mehreren Schulen
}

struct AttendanceRecord: Identifiable {
    var id: String
    var studentName: String
    var status: String // "present" oder "absent"
}

struct AttendanceSummary {
    var studentName: String
    var totalPresent: Int
    var attendancePercentage: Int
    var lastAttendanceDate: String
}
struct PDFLink: Identifiable, Codable {
    var id: String
    var title: String
    var url: String
    var classId: String // Verknüpfung mit einer Klasse
    var schoolId: String // Verknüpfung mit einer Schule
}
struct LessonTopic: Identifiable {
    var id: String
    var name: String
    var fileURL: String
    var fileType: FileType
    var text: String
    var classId: String
    var isVisible: Bool // Neues Feld
    
    enum FileType: String, Codable {
        case audio
        case pdf
    }
    
    // Updated initializer with isVisible parameter
    init(id: String, name: String, fileURL: String, fileType: FileType = .audio, text: String, classId: String, isVisible: Bool = false) {
        self.id = id
        self.name = name
        self.fileURL = fileURL
        self.fileType = fileType
        self.text = text
        self.classId = classId
        self.isVisible = isVisible
    }
    
    // Backward compatibility initializer
    init(id: String, name: String, audioURL: String, text: String, classId: String) {
        self.id = id
        self.name = name
        self.fileURL = audioURL
        self.fileType = .audio
        self.text = text
        self.classId = classId
        self.isVisible = false // Default to false for backward compatibility
    }
}
#endif
