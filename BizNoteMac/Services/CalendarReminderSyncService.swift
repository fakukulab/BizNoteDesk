import EventKit
import Foundation
import SwiftData

@MainActor
final class CalendarReminderSyncService {
    static let shared = CalendarReminderSyncService()

    struct Destination: Identifiable, Equatable {
        let id: String
        let title: String
        let sourceTitle: String
    }

    private let eventStore = EKEventStore()
    private let defaults = UserDefaults.standard
    private let calendarIdentifierKey = "integration.selectedEventCalendarIdentifier"
    private var workLogSyncTasks: [UUID: Task<Void, Never>] = [:]
    private var pendingWorkLogEventRemovals: [UUID: [UUID: Date]] = [:]
    private let reminderListIdentifierKey = "integration.selectedReminderListIdentifier"
    private var taskReminderIDs: [UUID: String] = [:]
    private var reminderSyncQueue: Task<Void, Never>?

    private init() {}

    func eventCalendars(requestAccess: Bool) async -> [Destination] {
        guard await hasEventAccess(requestIfNeeded: requestAccess) else { return [] }
        return destinations(for: .event)
    }

    func reminderLists(requestAccess: Bool) async -> [Destination] {
        guard await hasReminderAccess(requestIfNeeded: requestAccess) else { return [] }
        return destinations(for: .reminder)
    }

    func syncEvent(for preset: ExhibitionPreset) async {
        guard defaults.bool(forKey: "integration.syncEventsWithCalendar"),
              await hasEventAccess(requestIfNeeded: true),
              let calendar = selectedCalendar(for: .event, identifierKey: calendarIdentifierKey) else { return }

        let event = preset.calendarEventIdentifier
            .flatMap { eventStore.event(withIdentifier: $0) }
            ?? EKEvent(eventStore: eventStore)

        event.calendar = calendar
        event.title = preset.name.isEmpty ? String(localized: "note.untitled") : preset.name
        event.startDate = Calendar.current.startOfDay(for: preset.startDate)
        event.endDate = allDayEndDate(for: preset.endDate)
        event.isAllDay = true
        event.location = preset.venue
        event.notes = eventNotes(for: preset)

        do {
            try eventStore.save(event, span: .thisEvent, commit: true)
            preset.calendarEventIdentifier = event.eventIdentifier
        } catch {
            eventStore.reset()
        }
    }

    func removeEvent(for preset: ExhibitionPreset) async {
        guard let identifier = preset.calendarEventIdentifier,
              await hasEventAccess(requestIfNeeded: false),
              let event = eventStore.event(withIdentifier: identifier) else { return }
        do {
            try eventStore.remove(event, span: .thisEvent, commit: true)
        } catch {
            eventStore.reset()
        }
    }

    func scheduleWorkLogSync(for note: Note, previous: WorkLogTemplateData) {
        let noteID = note.id
        let currentIDs = Set(note.workLogTemplate?.majorEvents.map(\.id) ?? [])
        for event in previous.majorEvents where !currentIDs.contains(event.id) {
            pendingWorkLogEventRemovals[noteID, default: [:]][event.id] = previous.date
        }

        workLogSyncTasks[noteID]?.cancel()
        workLogSyncTasks[noteID] = Task { [weak note] in
            do {
                try await Task.sleep(for: .milliseconds(400))
            } catch {
                return
            }
            await syncWorkLogEvents(for: note)
            guard !Task.isCancelled else { return }
            workLogSyncTasks[noteID] = nil
        }
    }

    func syncWorkLogEvents(for note: Note?) async {
        guard let note, !note.isDeleted,
              note.categoryRaw == NoteCategory.workLog.rawValue,
              let initial = note.workLogTemplate,
              !initial.majorEvents.isEmpty || pendingWorkLogEventRemovals[note.id] != nil,
              defaults.bool(forKey: "integration.syncEventsWithCalendar"),
              await hasEventAccess(requestIfNeeded: true),
              !Task.isCancelled, !note.isDeleted, note.modelContext != nil,
              let data = note.workLogTemplate,
              let calendar = selectedCalendar(for: .event, identifierKey: calendarIdentifierKey) else { return }

        let currentIDs = Set(data.majorEvents.map(\.id))
        let removed = pendingWorkLogEventRemovals.removeValue(forKey: note.id) ?? [:]
        for (id, date) in removed where !currentIDs.contains(id) {
            if !removeWorkLogEvent(id: id, date: date) {
                pendingWorkLogEventRemovals[note.id, default: [:]][id] = date
            }
        }

        for entry in data.majorEvents {
            let title = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else {
                _ = removeWorkLogEvent(id: entry.id, date: data.date)
                continue
            }
            let event = findWorkLogEvent(id: entry.id, date: data.date) ?? EKEvent(eventStore: eventStore)
            let eventTime = entry.startTime(on: data.date)
            let start = eventTime ?? Calendar.current.startOfDay(for: data.date)
            let end = entry.endTime(on: data.date) ?? allDayEndDate(for: data.date)
            let isAllDay = eventTime == nil
            let location = entry.location?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if event.calendar?.calendarIdentifier == calendar.calendarIdentifier,
               event.title == title, event.startDate == start, event.endDate == end,
               event.isAllDay == isAllDay, (event.location ?? "") == location {
                continue
            }
            event.calendar = calendar
            event.title = title
            event.isAllDay = isAllDay
            event.startDate = start
            event.endDate = end
            event.location = location.isEmpty ? nil : location
            event.url = workLogEventURL(for: entry.id)
            do {
                try eventStore.save(event, span: .thisEvent, commit: true)
                defaults.set(event.eventIdentifier, forKey: workLogEventKey(for: entry.id))
            } catch {
                eventStore.reset()
            }
        }
    }

    func removeWorkLogEvents(noteID: UUID, data: WorkLogTemplateData) async {
        workLogSyncTasks.removeValue(forKey: noteID)?.cancel()
        var removed = pendingWorkLogEventRemovals.removeValue(forKey: noteID) ?? [:]
        for entry in data.majorEvents {
            removed[entry.id] = data.date
        }
        guard !removed.isEmpty, await hasEventAccess(requestIfNeeded: false) else { return }
        for (id, date) in removed {
            _ = removeWorkLogEvent(id: id, date: date)
        }
    }

    struct WorkLogCalendarEvent: Identifiable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let location: String?
    }

    func calendarEvents(forWorkLogDate date: Date) async -> [WorkLogCalendarEvent] {
        guard defaults.bool(forKey: "integration.syncEventsWithCalendar"),
              await hasEventAccess(requestIfNeeded: false), !Task.isCancelled else {
            return []
        }

        // Every calendar the person can edit, so events entered directly in Calendar show up
        // whichever calendar they went to; subscribed calendars such as holidays are left out.
        let calendars = eventStore.calendars(for: .event).filter(\.allowsContentModifications)
        guard !calendars.isEmpty else { return [] }
        let start = Calendar.current.startOfDay(for: date)
        let predicate = eventStore.predicateForEvents(withStart: start, end: allDayEndDate(for: date),
                                                     calendars: calendars)
        return eventStore.events(matching: predicate)
            .filter { event in
                // Work-log events are already displayed from their editable source.
                event.url?.scheme != "biznote" || event.url?.host != "work-log"
            }
            .sorted { $0.compareStartDate(with: $1) == .orderedAscending }
            .map { event in
                WorkLogCalendarEvent(
                    id: "\(event.calendarItemIdentifier)-\(event.startDate.timeIntervalSinceReferenceDate)",
                    title: event.title ?? "", start: event.startDate, end: event.endDate,
                    isAllDay: event.isAllDay, location: event.location
                )
            }
    }

    private func removeWorkLogEvent(id: UUID, date: Date) -> Bool {
        if let event = findWorkLogEvent(id: id, date: date) {
            do {
                try eventStore.remove(event, span: .thisEvent, commit: true)
            } catch {
                eventStore.reset()
                return false
            }
        }
        defaults.removeObject(forKey: workLogEventKey(for: id))
        return true
    }

    private func findWorkLogEvent(id: UUID, date: Date) -> EKEvent? {
        let url = workLogEventURL(for: id)
        if let identifier = defaults.string(forKey: workLogEventKey(for: id)),
           let event = eventStore.event(withIdentifier: identifier), event.url == url {
            return event
        }
        let predicate = eventStore.predicateForEvents(withStart: Calendar.current.startOfDay(for: date),
                                                     end: allDayEndDate(for: date), calendars: nil)
        let event = eventStore.events(matching: predicate).first { $0.url == url }
        if let event {
            defaults.set(event.eventIdentifier, forKey: workLogEventKey(for: id))
        }
        return event
    }

    private func workLogEventKey(for id: UUID) -> String {
        "integration.workLogEvent.\(id.uuidString)"
    }

    private func workLogEventURL(for id: UUID) -> URL? {
        URL(string: "biznote://work-log/event/\(id.uuidString)")
    }

    /// Work log tasks that are still open are copied into each new day's log as new items,
    /// so they are matched by task name instead of by item: each task has one reminder, and it
    /// shows the state from the most recent work log. Older logs never overwrite a newer state,
    /// and copies made by earlier versions of the app are removed.
    func syncWorkLogReminder(
        itemID: UUID,
        task: String,
        statusText: String,
        logDate: Date,
        isCompleted: Bool,
        existingIdentifier: String?,
        createsMissing: Bool = true
    ) async -> String? {
        let title = task.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty,
              defaults.bool(forKey: "integration.syncTasksWithReminders"),
              await hasReminderAccess(requestIfNeeded: true),
              let list = selectedCalendar(for: .reminder, identifierKey: reminderListIdentifierKey),
              let url = workLogReminderURL(for: title) else {
            return existingIdentifier
        }

        return await serializedReminderSync {
            await self.applyWorkLogReminder(
                itemID: itemID, title: title, statusText: statusText, logDate: logDate,
                isCompleted: isCompleted, existingIdentifier: existingIdentifier, list: list, url: url,
                createsMissing: createsMissing
            )
        }
    }

    /// Meeting and exhibition tasks: one reminder per task item, found through a link stored
    /// in the reminder, which (unlike the reminder's identifier) is the same on every device.
    func syncReminder(
        itemID: UUID,
        title: String,
        detail: String,
        assignees: [String],
        dueDate: Date,
        isCompleted: Bool,
        existingIdentifier: String?,
        createsMissing: Bool = true
    ) async -> String? {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty,
              defaults.bool(forKey: "integration.syncTasksWithReminders"),
              await hasReminderAccess(requestIfNeeded: true),
              let list = selectedCalendar(for: .reminder, identifierKey: reminderListIdentifierKey),
              let url = URL(string: "biznote://task/\(itemID.uuidString)") else {
            return existingIdentifier
        }

        return await serializedReminderSync {
            let due = self.minuteDate(dueDate)
            let infos = await self.reminderInfos(in: list)
            let matches = infos.filter { $0.url == url }
            // Copies made by earlier versions carry no link: same name and same due time.
            let legacy = infos.filter { $0.url == nil && $0.title == trimmedTitle && $0.due == due }
            let existing = self.reminder(withIdentifier: self.taskReminderIDs[itemID] ?? existingIdentifier)

            let candidates = self.reminders(for: matches) + (existing.map { [$0] } ?? []) + self.reminders(for: legacy)
            guard createsMissing || !candidates.isEmpty else { return existingIdentifier }
            let reminder = candidates.first ?? EKReminder(eventStore: self.eventStore)
            var duplicates = candidates.filter { $0 !== reminder }
            if let existing, existing !== reminder, existing.url != nil, existing.url != url {
                duplicates.removeAll { $0 === existing }
            }

            reminder.calendar = list
            reminder.title = trimmedTitle
            reminder.notes = self.reminderNotes(detail: detail, assignees: assignees)
            reminder.dueDateComponents = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute], from: dueDate
            )
            reminder.isCompleted = isCompleted
            reminder.url = url

            guard let identifier = self.commit(reminder, removing: duplicates) else { return existingIdentifier }
            self.taskReminderIDs[itemID] = identifier
            return identifier
        }
    }

    /// Runs reminder updates one at a time, so a save that follows another (one per keystroke,
    /// or one per item during a full sync) sees the reminder the previous one created.
    private func serializedReminderSync(
        _ operation: @escaping @MainActor () async -> String?
    ) async -> String? {
        let previous = reminderSyncQueue
        let current = Task { @MainActor () -> String? in
            await previous?.value
            return await operation()
        }
        reminderSyncQueue = Task { _ = await current.value }
        return await current.value
    }

    private func applyWorkLogReminder(
        itemID: UUID,
        title: String,
        statusText: String,
        logDate: Date,
        isCompleted: Bool,
        existingIdentifier: String?,
        list: EKCalendar,
        url: URL,
        createsMissing: Bool
    ) async -> String? {
        let key = WorkLogLink.taskKey(title)
        let infos = await reminderInfos(in: list)
        let matches = reminders(for: infos.filter { $0.url == url })
        // Copies made by earlier versions carry no link: same task name, status as the note.
        let legacy = reminders(for: infos.filter {
            $0.url == nil && WorkLogLink.taskKey($0.title) == key && Self.workLogStatusNames.contains($0.notes)
        })
        let existing = reminder(withIdentifier: taskReminderIDs[itemID] ?? existingIdentifier)

        let reminder: EKReminder
        if let newest = (matches.isEmpty ? legacy : matches).max(by: { reminderDueDate($0) < reminderDueDate($1) }) {
            reminder = newest
        } else if let existing, reminderDueDate(existing) <= logDate {
            // The task was renamed: keep its reminder under the new name.
            reminder = existing
        } else if createsMissing {
            reminder = EKReminder(eventStore: eventStore)
        } else {
            return existingIdentifier
        }

        var duplicates = (matches + legacy).filter { $0 !== reminder }
        if let existing, existing !== reminder, existing.url == nil || existing.url == url,
           !duplicates.contains(where: { $0 === existing }) {
            duplicates.append(existing)
        }

        if reminder.calendar == nil || reminderDueDate(reminder) <= logDate {
            reminder.calendar = list
            reminder.title = title
            reminder.notes = statusText
            reminder.dueDateComponents = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute], from: logDate
            )
            reminder.isCompleted = isCompleted
            reminder.url = url
        }

        guard let identifier = commit(reminder, removing: duplicates) else { return existingIdentifier }
        taskReminderIDs[itemID] = identifier
        return identifier
    }

    /// How earlier versions filled a work log reminder's notes (the task status, Korean or English).
    private static let workLogStatusNames: Set<String> = [
        "할 일", "진행중", "진행 중", "완료", "보류", "To-Do", "To Do", "In Progress", "Done", "On Hold"
    ]

    private func commit(_ reminder: EKReminder, removing duplicates: [EKReminder]) -> String? {
        do {
            if reminder.hasChanges {
                try eventStore.save(reminder, commit: false)
            }
            for duplicate in duplicates {
                try eventStore.remove(duplicate, commit: false)
            }
            try eventStore.commit()
            return reminder.calendarItemIdentifier
        } catch {
            eventStore.reset()
            return nil
        }
    }

    private struct ReminderInfo: Sendable {
        let identifier: String
        let url: URL?
        let title: String
        let notes: String
        let due: Date?
    }

    private func reminderInfos(in list: EKCalendar) async -> [ReminderInfo] {
        let predicate = eventStore.predicateForReminders(in: [list])
        return await withCheckedContinuation { continuation in
            eventStore.fetchReminders(matching: predicate) { reminders in
                let infos = (reminders ?? []).map { reminder in
                    ReminderInfo(
                        identifier: reminder.calendarItemIdentifier,
                        url: reminder.url,
                        title: (reminder.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                        notes: (reminder.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                        due: reminder.dueDateComponents.flatMap { Calendar.current.date(from: $0) }
                    )
                }
                continuation.resume(returning: infos)
            }
        }
    }

    private func reminders(for infos: [ReminderInfo]) -> [EKReminder] {
        infos.compactMap { reminder(withIdentifier: $0.identifier) }
    }

    private func reminder(withIdentifier identifier: String?) -> EKReminder? {
        identifier.flatMap { eventStore.calendarItem(withIdentifier: $0) as? EKReminder }
    }

    private func minuteDate(_ date: Date) -> Date? {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date))
    }

    private func reminderDueDate(_ reminder: EKReminder) -> Date {
        reminder.dueDateComponents.flatMap { Calendar.current.date(from: $0) } ?? .distantPast
    }

    /// Identifies a work log task by its name, ignoring case and extra spaces.
    private func workLogReminderURL(for title: String) -> URL? {
        var components = URLComponents()
        components.scheme = "biznote"
        components.host = "work-log"
        components.path = "/task"
        components.queryItems = [URLQueryItem(name: "name", value: WorkLogLink.taskKey(title))]
        return components.url
    }

    private func destinations(for entityType: EKEntityType) -> [Destination] {
        let calendars = eventStore.calendars(for: entityType)
            .filter(\.allowsContentModifications)
            .filter { isICloudSource($0.source) }

        return calendars
            .sorted {
                let sourceCompare = $0.source.title.localizedStandardCompare($1.source.title)
                if sourceCompare != .orderedSame { return sourceCompare == .orderedAscending }
                return $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
            .map { Destination(id: $0.calendarIdentifier, title: $0.title, sourceTitle: $0.source.title) }
    }

    private func selectedCalendar(for entityType: EKEntityType, identifierKey: String) -> EKCalendar? {
        let selectedIdentifier = defaults.string(forKey: identifierKey) ?? ""
        if !selectedIdentifier.isEmpty,
           let calendar = eventStore.calendar(withIdentifier: selectedIdentifier),
           calendar.allowsContentModifications {
            return calendar
        }

        let calendars = eventStore.calendars(for: entityType)
            .filter(\.allowsContentModifications)
            .filter { isICloudSource($0.source) }

        return calendars.first
    }

    private func hasEventAccess(requestIfNeeded: Bool) async -> Bool {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess, .authorized:
            return true
        case .notDetermined where requestIfNeeded:
            return await withCheckedContinuation { continuation in
                eventStore.requestFullAccessToEvents { granted, _ in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }

    private func hasReminderAccess(requestIfNeeded: Bool) async -> Bool {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess, .authorized:
            return true
        case .notDetermined where requestIfNeeded:
            return await withCheckedContinuation { continuation in
                eventStore.requestFullAccessToReminders { granted, _ in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }

    private func isICloudSource(_ source: EKSource) -> Bool {
        source.sourceType == .calDAV && source.title.localizedCaseInsensitiveContains("iCloud")
    }

    private func allDayEndDate(for endDate: Date) -> Date {
        let startOfEndDate = Calendar.current.startOfDay(for: endDate)
        return Calendar.current.date(byAdding: .day, value: 1, to: startOfEndDate) ?? startOfEndDate
    }

    private func eventNotes(for preset: ExhibitionPreset) -> String {
        [
            preset.introduction.isEmpty ? nil : "\(String(localized: "exhibitions.introduction", defaultValue: "행사소개")): \(preset.introduction)",
            preset.exhibitItems.isEmpty ? nil : "\(String(localized: "exhibitions.exhibitItems", defaultValue: "전시품목")): \(preset.exhibitItems)",
            preset.organizer.isEmpty ? nil : "\(String(localized: "exhibitions.organizer", defaultValue: "주최")): \(preset.organizer)",
            preset.supervisor.isEmpty ? nil : "\(String(localized: "exhibitions.supervisor", defaultValue: "주관")): \(preset.supervisor)",
            preset.contact.isEmpty ? nil : "\(String(localized: "exhibitions.contact", defaultValue: "연락처")): \(preset.contact)",
            preset.homepage.isEmpty ? nil : "\(String(localized: "exhibitions.homepage", defaultValue: "홈페이지")): \(preset.homepage)"
        ]
        .compactMap { $0 }
        .joined(separator: "\n")
    }

    private func reminderNotes(detail: String, assignees: [String]) -> String {
        [
            detail.isEmpty ? nil : detail,
            assignees.isEmpty ? nil : "\(String(localized: "template.taskForm.assignee")): \(assignees.joined(separator: ", "))"
        ]
        .compactMap { $0 }
        .joined(separator: "\n")
    }
}

extension CalendarReminderSyncService {
    /// Sends every note's tasks to Reminders. Also run once after an update, so reminders
    /// duplicated by earlier versions are merged without editing each note.
    /// Merges reminders that earlier versions duplicated, once per device after the update.
    /// It only merges and relinks; reminders the person deleted are not created again.
    func mergeDuplicateRemindersOnce(in context: ModelContext) async {
        let doneKey = "integration.reminderDuplicatesMerged.v1"
        guard defaults.bool(forKey: "integration.syncTasksWithReminders"),
              !defaults.bool(forKey: doneKey),
              await hasReminderAccess(requestIfNeeded: false) else { return }
        await syncAllTasks(in: context, createsMissing: false)
        defaults.set(true, forKey: doneKey)
    }

    func syncAllTasks(in context: ModelContext, createsMissing: Bool = true) async {
        guard let notes = try? context.fetch(FetchDescriptor<Note>()) else { return }
        var changed = false

        for note in notes where !note.isCustomCategory {
            switch note.category {
            case .workLog:
                guard var data = note.workLogTemplate else { continue }
                let synced = await syncWorkLogItems(data.workItems, dueDate: data.date, createsMissing: createsMissing)
                if synced != data.workItems {
                    data.workItems = synced
                    note.templateData = TemplateCoder.encode(data)
                    changed = true
                }
            case .meetingMinutes:
                guard var data = note.meetingTemplate else { continue }
                let synced = await syncMeetingItems(data.actionItems, createsMissing: createsMissing)
                if synced != data.actionItems {
                    data.actionItems = synced
                    note.templateData = TemplateCoder.encode(data)
                    changed = true
                }
            case .exhibition:
                guard var data = note.exhibitionTemplate else { continue }
                let synced = await syncExhibitionItems(data.tasks, createsMissing: createsMissing)
                if synced != data.tasks {
                    data.tasks = synced
                    note.templateData = TemplateCoder.encode(data)
                    changed = true
                }
            }
        }

        if changed {
            try? context.save()
        }
    }

    private func syncWorkLogItems(
        _ items: [WorkLogTemplateData.WorkItem],
        dueDate: Date,
        createsMissing: Bool
    ) async -> [WorkLogTemplateData.WorkItem] {
        var synced = items
        for index in synced.indices {
            let item = synced[index]
            let reminderID = await syncWorkLogReminder(
                itemID: item.id,
                task: item.task,
                statusText: item.status.localizedName,
                logDate: dueDate,
                isCompleted: item.status == .done,
                existingIdentifier: item.reminderIdentifier,
                createsMissing: createsMissing
            )
            synced[index].reminderIdentifier = reminderID
        }
        return synced
    }

    private func syncMeetingItems(
        _ items: [MeetingMinutesTemplateData.ActionItem],
        createsMissing: Bool
    ) async -> [MeetingMinutesTemplateData.ActionItem] {
        var synced = items
        for index in synced.indices {
            let item = synced[index]
            let reminderID = await syncReminder(
                itemID: item.id,
                title: item.task,
                detail: item.detail,
                assignees: item.assignees,
                dueDate: item.dueDate,
                isCompleted: item.isCompleted,
                existingIdentifier: item.reminderIdentifier,
                createsMissing: createsMissing
            )
            synced[index].reminderIdentifier = reminderID
        }
        return synced
    }

    private func syncExhibitionItems(
        _ items: [ExhibitionTemplateData.TaskItem],
        createsMissing: Bool
    ) async -> [ExhibitionTemplateData.TaskItem] {
        var synced = items
        for index in synced.indices {
            let item = synced[index]
            let reminderID = await syncReminder(
                itemID: item.id,
                title: item.title,
                detail: item.detail,
                assignees: item.assignees,
                dueDate: item.dueDate,
                isCompleted: item.isCompleted,
                existingIdentifier: item.reminderIdentifier,
                createsMissing: createsMissing
            )
            synced[index].reminderIdentifier = reminderID
        }
        return synced
    }
}

/// Opens the work log a calendar event or reminder link points to. Links look like
/// `biznote://work-log/<note>/<event>` (iPhone/iPad), `biznote://work-log/event/<event>`
/// (Mac) or `biznote://work-log/task?name=<task>` (reminders).
enum WorkLogLink {
    @MainActor
    static func note(for url: URL, in context: ModelContext) -> Note? {
        guard url.scheme == "biznote", url.host == "work-log" else { return nil }
        let category = NoteCategory.workLog.rawValue
        let descriptor = FetchDescriptor<Note>(predicate: #Predicate { $0.categoryRaw == category })
        guard let notes = try? context.fetch(descriptor) else { return nil }
        let logs = notes.compactMap { note in workLog(of: note).map { (note: note, data: $0) } }
            .sorted { $0.data.date > $1.data.date }

        let parts = url.pathComponents.filter { $0 != "/" }
        if parts.first == "task" {
            let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "name" }?.value ?? ""
            guard !name.isEmpty else { return nil }
            return logs.first { log in log.data.workItems.contains { taskKey($0.task) == name } }?.note
        }
        if parts.count == 2, let noteID = UUID(uuidString: parts[0]),
           let note = notes.first(where: { $0.id == noteID }) {
            return note
        }
        guard let eventID = parts.last.flatMap(UUID.init(uuidString:)) else { return nil }
        return logs.first { log in log.data.majorEvents.contains { $0.id == eventID } }?.note
    }

    /// A task's name compared without case or extra spaces.
    static func taskKey(_ task: String) -> String {
        task.lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func workLog(of note: Note) -> WorkLogTemplateData? {
        note.workLogTemplate
    }
}
