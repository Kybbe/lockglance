import Foundation
import EventKit
import SwiftUI

struct CalEvent: Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let color: Color
}

/// Upcoming events from EventKit. Read-only; nothing leaves the Mac.
@MainActor
final class CalendarSource {
    let store = EKEventStore()

    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }
    var status: EKAuthorizationStatus { EKEventStore.authorizationStatus(for: .event) }

    func requestAccess() async -> Bool {
        let ok = (try? await store.requestFullAccessToEvents()) ?? false
        if ok { store.reset() }
        return ok
    }

    func calendars() -> [EKCalendar] {
        guard hasAccess else { return [] }
        return store.calendars(for: .event).sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    /// Events from the start of this month (for the month view) to eight days ahead.
    func events(calendarIDs: [String]?) -> [CalEvent] {
        guard hasAccess else { return [] }
        let cal = Calendar.current
        let now = Date()
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: now))!
        let monthEnd = cal.date(byAdding: .month, value: 1, to: monthStart)!
        let start = min(monthStart, cal.startOfDay(for: now))
        let end = max(monthEnd, cal.date(byAdding: .day, value: 8, to: now)!)
        var cals = store.calendars(for: .event)
        if let ids = calendarIDs { cals = cals.filter { ids.contains($0.calendarIdentifier) } }
        guard !cals.isEmpty else { return [] }
        let pred = store.predicateForEvents(withStart: start, end: end, calendars: cals)
        return store.events(matching: pred)
            .filter { $0.status != .canceled }
            .map { e in
                CalEvent(id: (e.calendarItemIdentifier) + "\(e.startDate.timeIntervalSince1970)",
                         title: e.title ?? "Event", start: e.startDate, end: e.endDate,
                         isAllDay: e.isAllDay, color: Color(cgColor: e.calendar.cgColor))
            }
            .sorted { $0.start < $1.start }
    }
}
