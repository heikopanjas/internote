import Foundation
import Testing

@testable import Internote

struct NoteFileNameTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .current
        return calendar
    }()
    static let date = Self.calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 15, minute: 27, second: 4)) ?? Date()

    @Test func nameJoinsTheLocalTimeAndTheSlug() {
        let name = NoteFileName(date: Self.date, title: "Wochenendeinkauf", timeZone: Self.calendar.timeZone)
        #expect(name.stem == "20261220T152704-wochenendeinkauf")
        #expect(name.name(attempt: 1) == "20261220T152704-wochenendeinkauf.org")
        #expect(name.name(attempt: 2) == "20261220T152704-wochenendeinkauf-2.org")
        #expect(name.name(attempt: 3) == "20261220T152704-wochenendeinkauf-3.org")
    }

    @Test func titleWithoutLettersGivesOnlyTheTime() {
        #expect(NoteFileName(date: Self.date, title: "!!! ???", timeZone: Self.calendar.timeZone).stem == "20261220T152704")
        #expect(NoteFileName(date: Self.date, title: "", timeZone: Self.calendar.timeZone).name(attempt: 1) == "20261220T152704.org")
    }

    @Test func currentCalendarIsTheDefault() {
        #expect(NoteFileName(date: Self.date, title: "x").stem.hasSuffix("-x") == true)
    }

    @Test(arguments: [
        ("Wochenendeinkauf", "wochenendeinkauf"), ("Größe & Maße", "groesse-masse"), ("Über Äpfel", "ueber-aepfel"), ("Crème brûlée", "creme-brulee"),
        ("  --Hello,   World!--  ", "hello-world"), ("C++ & Swift 6", "c-swift-6"), ("日本語", ""), ("ẞtraße", "sstrasse")
    ])
    func slugsFoldToASCII(title: String, slug: String) {
        #expect(NoteFileName.slug(title) == slug)
    }

    @Test func slugsStopAtFortyCharactersWithoutATrailingDash() {
        let slug = NoteFileName.slug(String(repeating: "a", count: 39) + " bbb")
        #expect(slug == String(repeating: "a", count: 39))
        #expect(NoteFileName.slug(String(repeating: "x", count: 50)).count == 40)
    }
}
