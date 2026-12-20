import Foundation
import Testing

@testable import Internote

struct OrgTimestampTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .current
        return calendar
    }()

    func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date? {
        return self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
    }

    @Test(arguments: [
        ("[2026-12-20 Sun 15:27]", 2026, 12, 20, 15, 27), ("<2026-12-20 Sun 9:05>", 2026, 12, 20, 9, 5), ("[2026-01-02 Fri]", 2026, 1, 2, 0, 0),
        ("  [2026-03-04]  ", 2026, 3, 4, 0, 0), ("[2026-12-20 So. 15:27]", 2026, 12, 20, 15, 27)
    ])
    func timestampsAreRead(text: String, year: Int, month: Int, day: Int, hour: Int, minute: Int) {
        #expect(OrgTimestamp.date(from: text, calendar: self.calendar) == self.date(year, month, day, hour, minute))
    }

    @Test(arguments: ["", "2026-12-20", "[2026-12-20", "[yesterday]", "[2026-1-2 Fri]"])
    func otherTextIsNoTimestamp(text: String) {
        #expect(OrgTimestamp.date(from: text, calendar: self.calendar) == nil)
    }

    @Test func theCurrentCalendarIsTheDefault() {
        #expect(OrgTimestamp.date(from: "[2026-12-20 Sun 15:27]") == Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 15, minute: 27)))
    }
}
