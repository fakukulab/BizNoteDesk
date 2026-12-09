import Foundation

struct WorkLogTemplateData: Codable, Equatable {
    var date: Date = Date()
    var workItems: [WorkItem] = []
    var majorEvents: [MajorEvent] = []
    var achievements: String = ""
    var issues: String = ""
    var nextTodos: String = ""

    struct MajorEvent: Codable, Identifiable, Equatable {
        var id = UUID()
        var title = ""
        var startMinute: Int? = nil
        var location: String? = nil
        var endMinute: Int? = nil

        func startTime(on date: Date, calendar: Calendar = .current) -> Date? {
            time(at: startMinute, on: date, calendar: calendar)
        }

        func endTime(on date: Date, calendar: Calendar = .current) -> Date? {
            guard let start = startTime(on: date, calendar: calendar) else { return nil }
            guard let end = time(at: endMinute, on: date, calendar: calendar) else { return start }
            if let startMinute, let endMinute, endMinute < startMinute,
               let nextDay = calendar.date(byAdding: .day, value: 1, to: date) {
                return time(at: endMinute, on: nextDay, calendar: calendar) ?? start
            }
            return max(start, end)
        }

        private func time(at minute: Int?, on date: Date, calendar: Calendar) -> Date? {
            guard let minute, (0..<1440).contains(minute) else { return nil }
            return calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: date)
        }
    }

    func tasksForNextEntry() -> [WorkItem] {
        workItems.compactMap { item in
            guard item.status == .inProgress || item.status == .onHold,
                  !item.task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            var copy = WorkItem(status: item.status)
            copy.task = item.task
            return copy
        }
    }

    struct WorkItem: Codable, Identifiable, Equatable {
        var id: UUID = UUID()
        var task: String = ""
        var status: TaskStatus = .inProgress
        var reminderIdentifier: String? = nil
        var lastSyncedAchievementText: String? = nil

        enum TaskStatus: String, Codable, CaseIterable, Identifiable {
            case todo = "todo"
            case inProgress = "in_progress"
            case done = "done"
            case onHold = "on_hold"

            var id: String { rawValue }

            var localizedName: String {
                switch self {
                case .todo:       return String(localized: "task.status.todo")
                case .inProgress: return String(localized: "task.status.inProgress")
                case .done:       return String(localized: "task.status.done")
                case .onHold:     return String(localized: "task.status.onHold", defaultValue: "보류")
                }
            }
        }

        init(status: TaskStatus = .inProgress) {
            self.status = status
        }

        enum CodingKeys: String, CodingKey {
            case id, task, status, reminderIdentifier, lastSyncedAchievementText
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
            task = (try? c.decode(String.self, forKey: .task)) ?? ""
            status = (try? c.decode(TaskStatus.self, forKey: .status)) ?? .inProgress
            reminderIdentifier = try? c.decodeIfPresent(String.self, forKey: .reminderIdentifier)
            lastSyncedAchievementText = try? c.decodeIfPresent(String.self, forKey: .lastSyncedAchievementText)
        }
    }

    init() {}

    enum CodingKeys: String, CodingKey {
        case date, workItems, majorEvents, achievements, issues, nextTodos
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date         = (try? c.decode(Date.self, forKey: .date)) ?? Date()
        workItems    = (try? c.decode([WorkItem].self, forKey: .workItems)) ?? []
        majorEvents  = (try? c.decode([MajorEvent].self, forKey: .majorEvents)) ?? []
        achievements = (try? c.decode(String.self, forKey: .achievements)) ?? ""
        issues       = (try? c.decode(String.self, forKey: .issues)) ?? ""
        nextTodos    = (try? c.decode(String.self, forKey: .nextTodos)) ?? ""
    }
}

struct MeetingMinutesTemplateData: Codable, Equatable {
    var meetingDate: Date = Date()
    var location: String = ""
    var locationLatitude: Double? = nil
    var locationLongitude: Double? = nil
    var isOnlineMeeting: Bool = false
    var onlineLink: String = ""
    var onlinePhone: String = ""
    var memoRTFData: String = ""
    var participants: [Participant] = []
    var agenda: String = ""
    var discussionPoints: [String] = []
    var decisions: [String] = []
    var actionItems: [ActionItem] = []

    struct Participant: Codable, Identifiable, Equatable {
        var id: UUID = UUID()
        var name: String = ""
        var company: String = ""
        var jobTitle: String = ""
        var phone: String = ""
        var email: String = ""
        var linkedCardID: UUID? = nil

        init() {}

        enum CodingKeys: String, CodingKey {
            case id, name, company, jobTitle, phone, email, linkedCardID
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
            name = (try? c.decode(String.self, forKey: .name)) ?? ""
            company = (try? c.decode(String.self, forKey: .company)) ?? ""
            jobTitle = (try? c.decode(String.self, forKey: .jobTitle)) ?? ""
            phone = (try? c.decode(String.self, forKey: .phone)) ?? ""
            email = (try? c.decode(String.self, forKey: .email)) ?? ""
            linkedCardID = try? c.decodeIfPresent(UUID.self, forKey: .linkedCardID)
        }
    }

    struct ActionItem: Codable, Identifiable, Equatable {
        var id: UUID = UUID()
        var task: String = ""
        var detail: String = ""
        var category: ExhibitionTemplateData.TaskItem.TaskCategory = .call
        var assignees: [String] = []
        var dueDate: Date = Date()
        var isCompleted: Bool = false
        var reminderIdentifier: String? = nil

        init() {}

        enum CodingKeys: String, CodingKey {
            case id, task, detail, category, assignees, dueDate, isCompleted, reminderIdentifier
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
            task = (try? c.decode(String.self, forKey: .task)) ?? ""
            detail = (try? c.decode(String.self, forKey: .detail)) ?? ""
            let decodedCategory = try? c.decode(ExhibitionTemplateData.TaskItem.TaskCategory.self, forKey: .category)
            category = decodedCategory == .followUp ? .call : (decodedCategory ?? .call)
            assignees = (try? c.decode([String].self, forKey: .assignees)) ?? []
            dueDate = (try? c.decode(Date.self, forKey: .dueDate)) ?? Date()
            isCompleted = (try? c.decode(Bool.self, forKey: .isCompleted)) ?? false
            reminderIdentifier = try? c.decodeIfPresent(String.self, forKey: .reminderIdentifier)
        }
    }

    init() {}

    enum CodingKeys: String, CodingKey {
        case meetingDate, location, locationLatitude, locationLongitude,
             isOnlineMeeting, onlineLink, onlinePhone, participants, agenda,
             discussionPoints, decisions, actionItems, memoRTFData
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        meetingDate       = (try? c.decode(Date.self, forKey: .meetingDate)) ?? Date()
        location          = (try? c.decode(String.self, forKey: .location)) ?? ""
        locationLatitude  = try? c.decodeIfPresent(Double.self, forKey: .locationLatitude)
        locationLongitude = try? c.decodeIfPresent(Double.self, forKey: .locationLongitude)
        isOnlineMeeting   = (try? c.decode(Bool.self, forKey: .isOnlineMeeting)) ?? false
        onlineLink        = (try? c.decode(String.self, forKey: .onlineLink)) ?? ""
        onlinePhone       = (try? c.decode(String.self, forKey: .onlinePhone)) ?? ""
        memoRTFData       = (try? c.decode(String.self, forKey: .memoRTFData)) ?? ""
        participants      = (try? c.decode([Participant].self, forKey: .participants)) ?? []
        agenda            = (try? c.decode(String.self, forKey: .agenda)) ?? ""
        discussionPoints  = (try? c.decode([String].self, forKey: .discussionPoints)) ?? []
        decisions         = (try? c.decode([String].self, forKey: .decisions)) ?? []
        actionItems       = (try? c.decode([ActionItem].self, forKey: .actionItems)) ?? []
    }
}

struct ExhibitionTemplateData: Codable, Equatable {
    var exhibitionName: String = ""
    var eventStartDate: Date = Date()
    var eventEndDate: Date = Date()
    var venue: String = ""
    var organizer: String = ""
    var participationType: ParticipationType = .visitor
    var participatingDate: Date = Date()
    var visitedBooths: [VisitedBooth] = []
    var contacts: [Contact] = []
    var tasks: [TaskItem] = []
    var presetID: UUID? = nil

    enum ParticipationType: String, Codable, CaseIterable, Identifiable {
        case visitor  = "visitor"
        case exhibitor = "exhibitor"

        var id: String { rawValue }

        var localizedName: String {
            switch self {
            case .visitor:  return String(localized: "template.exhibition.type.visitor")
            case .exhibitor: return String(localized: "template.exhibition.type.exhibitor")
            }
        }
    }

    struct VisitedBooth: Codable, Identifiable, Equatable {
        var id: UUID = UUID()
        var boothNumber: String = ""
        var companyName: String = ""
        var contactPerson: String = ""
        var jobTitle: String = ""
        var contactPhone: String = ""
        var contactEmail: String = ""
        var productsServices: String = ""
        var interestLevel: Int = 3
        var notes: String = ""
        var linkedCardID: UUID? = nil

        init() {}

        enum CodingKeys: String, CodingKey {
            case id, boothNumber, companyName, contactPerson, jobTitle,
                 contactPhone, contactEmail, productsServices, interestLevel,
                 notes, linkedCardID
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
            boothNumber = (try? c.decode(String.self, forKey: .boothNumber)) ?? ""
            companyName = (try? c.decode(String.self, forKey: .companyName)) ?? ""
            contactPerson = (try? c.decode(String.self, forKey: .contactPerson)) ?? ""
            jobTitle = (try? c.decode(String.self, forKey: .jobTitle)) ?? ""
            contactPhone = (try? c.decode(String.self, forKey: .contactPhone)) ?? ""
            contactEmail = (try? c.decode(String.self, forKey: .contactEmail)) ?? ""
            productsServices = (try? c.decode(String.self, forKey: .productsServices)) ?? ""
            interestLevel = (try? c.decode(Int.self, forKey: .interestLevel)) ?? 3
            notes = (try? c.decode(String.self, forKey: .notes)) ?? ""
            linkedCardID = try? c.decodeIfPresent(UUID.self, forKey: .linkedCardID)
        }
    }

    struct Contact: Codable, Identifiable, Equatable {
        var id: UUID = UUID()
        var country: String = ""
        var name: String = ""
        var company: String = ""
        var jobTitle: String = ""
        var email: String = ""
        var phone: String = ""
        var memo: String = ""
        var linkedCardID: UUID? = nil
    }

    struct TaskItem: Codable, Identifiable, Equatable {
        var id: UUID = UUID()
        var title: String = ""
        var detail: String = ""
        var category: TaskCategory = .call
        var assignees: [String] = []
        var dueDate: Date = Date()
        var isCompleted: Bool = false
        var reminderIdentifier: String? = nil

        init() {}

        enum CodingKeys: String, CodingKey {
            case id, title, detail, category, assignees, dueDate, isCompleted, reminderIdentifier
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
            title = (try? c.decode(String.self, forKey: .title)) ?? ""
            detail = (try? c.decode(String.self, forKey: .detail)) ?? ""
            let decodedCategory = try? c.decode(TaskCategory.self, forKey: .category)
            category = decodedCategory == .followUp ? .call : (decodedCategory ?? .call)
            assignees = (try? c.decode([String].self, forKey: .assignees)) ?? []
            dueDate = (try? c.decode(Date.self, forKey: .dueDate)) ?? Date()
            isCompleted = (try? c.decode(Bool.self, forKey: .isCompleted)) ?? false
            reminderIdentifier = try? c.decodeIfPresent(String.self, forKey: .reminderIdentifier)
        }

        enum TaskCategory: String, Codable, CaseIterable, Identifiable {
            case call     = "call"
            case email    = "email"
            case message  = "message"
            case followUp = "follow_up"
            case meeting  = "meeting"

            var id: String { rawValue }

            static var selectableCases: [TaskCategory] {
                [.call, .message, .email, .meeting]
            }

            var localizedName: String {
                switch self {
                case .call:     return String(localized: "task.category.call")
                case .email:    return String(localized: "task.category.email")
                case .message:  return String(localized: "task.category.message", defaultValue: "메시지")
                case .followUp: return String(localized: "task.category.followUp")
                case .meeting:  return String(localized: "task.category.meeting")
                }
            }

            var systemImage: String {
                switch self {
                case .call:     return "phone.fill"
                case .email:    return "envelope.fill"
                case .message:  return "message.fill"
                case .followUp: return "arrow.triangle.2.circlepath"
                case .meeting:  return "person.2.fill"
                }
            }
        }
    }

    init() {}

    enum CodingKeys: String, CodingKey {
        case exhibitionName, eventStartDate, eventEndDate, venue, organizer,
             participationType, participatingDate, visitedBooths, contacts, tasks, presetID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        exhibitionName    = (try? c.decode(String.self, forKey: .exhibitionName)) ?? ""
        eventStartDate    = (try? c.decode(Date.self, forKey: .eventStartDate)) ?? Date()
        eventEndDate      = (try? c.decode(Date.self, forKey: .eventEndDate)) ?? Date()
        venue             = (try? c.decode(String.self, forKey: .venue)) ?? ""
        organizer         = (try? c.decode(String.self, forKey: .organizer)) ?? ""
        participationType = (try? c.decode(ParticipationType.self, forKey: .participationType)) ?? .visitor
        participatingDate = (try? c.decode(Date.self, forKey: .participatingDate)) ?? Date()
        visitedBooths     = (try? c.decode([VisitedBooth].self, forKey: .visitedBooths)) ?? []
        contacts          = (try? c.decode([Contact].self, forKey: .contacts)) ?? []
        tasks             = (try? c.decode([TaskItem].self, forKey: .tasks)) ?? []
        presetID          = try? c.decodeIfPresent(UUID.self, forKey: .presetID)
    }
}

enum TemplateCoder {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static func encode<T: Codable>(_ value: T) -> String {
        (try? encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    static func decode<T: Codable>(_ type: T.Type, from string: String) -> T? {
        guard let data = string.data(using: .utf8) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    /// Whether the stored JSON object actually contains `key` (as opposed to the
    /// decoder filling in a default value for a missing field).
    static func containsKey(_ key: String, in string: String) -> Bool {
        guard let data = string.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return object[key] != nil
    }
}
