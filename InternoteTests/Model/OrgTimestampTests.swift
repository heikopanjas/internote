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
        #expect(OrgTimestamp.date(from: text, timeZone: self.calendar.timeZone) == self.date(year, month, day, hour, minute))
    }

    @Test(arguments: ["", "2026-12-20", "[2026-12-20", "[yesterday]", "[2026-1-2 Fri]"])
    func otherTextIsNoTimestamp(text: String) {
        #expect(OrgTimestamp.date(from: text, timeZone: self.calendar.timeZone) == nil)
    }

    /// A calendar on its own would take another day or time for these.
    @Test(arguments: [
        "[2026-02-31 Tue]", "[2026-02-29 Sun]", "[2100-02-29 Mon]", "[2026-04-31 Fri]", "[2026-13-01 Fri]", "[2026-00-10 Fri]", "[2026-10-00 Fri]", "[2026-12-32 Fri]",
        "[2026-12-20 Sun 24:00]", "[2026-12-20 Sun 25:10]", "[2026-12-20 Sun 12:60]", "[2026-12-20 Sun 99:99]"
    ])
    func daysAndTimesThatDontExistAreNoDates(text: String) {
        #expect(OrgTimestamp.date(from: text, timeZone: self.calendar.timeZone) == nil)
    }

    @Test func leapDaysExist() {
        for year in [2024, 2028, 2000] {
            #expect(OrgTimestamp.date(from: "[\(year)-02-29]", timeZone: self.calendar.timeZone) == self.date(year, 2, 29))
        }
        #expect(OrgTimestamp.date(from: "[2026-12-31 Thu 23:59]", timeZone: self.calendar.timeZone) == self.date(2026, 12, 31, 23, 59))
    }

    /// The clocks in Berlin skip from 2 to 3 on that day, but not everywhere else.
    @Test func theHourThatIsSkippedInSpringIsADate() throws {
        let text = "[2026-03-29 Sun 02:30]"
        let here = try #require(OrgTimestamp.date(from: text, timeZone: self.calendar.timeZone))
        #expect(here == self.date(2026, 3, 29, 3, 30))
        #expect(NoteTemplate.timestamp(try #require(OrgTimestamp.date(from: text, timeZone: .gmt)), timeZone: .gmt) == text)
        // The hour that comes twice in autumn is there and back the same.
        let twice = "[2026-10-25 Sun 02:30]"
        #expect(NoteTemplate.timestamp(try #require(OrgTimestamp.date(from: twice, timeZone: self.calendar.timeZone)), timeZone: self.calendar.timeZone) == twice)
    }

    /// The calendar of the Mac shows in the app, but never in a file or its name.
    @Test func filesHaveTheGregorianYear() throws {
        #expect(OrgTimestamp.calendar(in: .gmt).identifier == .gregorian)
        let date = try #require(OrgTimestamp.date(from: "[2026-12-20 Sun 15:27]"))
        #expect(
            OrgTimestamp.calendar(in: .current).dateComponents([.year, .month, .day, .hour, .minute], from: date) == DateComponents(year: 2026, month: 12, day: 20, hour: 15, minute: 27))
        #expect(Calendar(identifier: .buddhist).component(.year, from: date) == 2569)
        #expect(NoteTemplate.timestamp(date) == "[2026-12-20 Sun 15:27]")
        let name = NoteFileName(date: date, title: "x").name(attempt: 1)
        #expect(name == "20261220T152700-x.org")
        #expect(name.allSatisfy(\.isASCII) == true)
    }
}
