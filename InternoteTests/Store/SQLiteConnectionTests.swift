import Foundation
import Testing

@testable import Internote

struct SQLiteConnectionTests {
    let folder: TemporaryFolder
    let connection: SQLiteConnection

    init() throws {
        self.folder = try TemporaryFolder()
        self.connection = try SQLiteConnection(url: self.folder.url.appending(path: "test.sqlite"))
        try self.connection.execute("CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT NOT NULL, note TEXT)")
    }

    func names() throws -> [String] {
        return try self.connection.query("SELECT name FROM items ORDER BY id") { $0.text(0) }
    }

    @Test func valuesAreBoundAndRead() throws {
        try self.connection.run("INSERT INTO items (id, name, note) VALUES (?, ?, ?)", [.integer(7), .text("Grüße"), .text(nil)])
        try self.connection.run("INSERT INTO items (name, note) VALUES (?, ?)", [.text("second"), .text("set")])
        #expect(self.connection.lastInsertRowID == 8)
        let rows = try self.connection.query("SELECT id, name, note FROM items ORDER BY id") { row in
            return "\(row.integer(0)) \(row.text(1)) \(row.optionalText(2) ?? "-")"
        }
        #expect(rows == ["7 Grüße -", "8 second set"])
        #expect(try self.connection.query("SELECT note FROM items WHERE id = 7") { $0.text(0) } == [""])
        try self.connection.run("UPDATE items SET note = ? WHERE id = ?", [.null, .integer(8)])
        #expect(try self.connection.query("SELECT count(*) FROM items WHERE note IS NULL") { $0.integer(0) } == [2])
    }

    @Test func textKeepsItsNULCharacters() throws {
        try self.connection.run("INSERT INTO items (name) VALUES (?)", [.text("vor\u{0}nach")])
        #expect(try self.names() == ["vor\u{0}nach"])
        #expect(try self.connection.query("SELECT length(CAST(name AS BLOB)) FROM items") { $0.integer(0) } == [8])
    }

    @Test func aValueThatCannotBeBoundRollsTheTransactionBack() throws {
        let error = #expect(throws: SQLiteError.self) {
            try self.connection.transaction {
                try self.connection.run("INSERT INTO items (name) VALUES ('dropped')")
                try self.connection.run("INSERT INTO items (name) VALUES (?)", [.text("a"), .text("b")])
            }
        }
        #expect(error?.code == 25)
        #expect(error?.isDamage == false)
        #expect(try self.names().isEmpty == true)
    }

    @Test func preparedStatementsAreReused() throws {
        for name in ["a", "b", "c"] {
            try self.connection.run("INSERT INTO items (name) VALUES (?)", [.text(name)])
        }
        #expect(try self.names() == ["a", "b", "c"])
    }

    /// The ones used last stay prepared, and an old one still works, prepared anew.
    @Test func onlySoManyStatementsAreKept() throws {
        try self.connection.run("INSERT INTO items (name) VALUES ('a')")
        for number in 0 ..< 1_000 {
            #expect(try self.connection.query("SELECT name, \(number) FROM items") { $0.integer(1) } == [Int64(number)])
            #expect(try self.names() == ["a"])
            #expect(self.connection.statementCount <= SQLiteConnection.statementLimit)
        }
        #expect(self.connection.statementCount == SQLiteConnection.statementLimit)
        #expect(try self.connection.query("SELECT name, 0 FROM items") { $0.text(0) } == ["a"])
        #expect(self.connection.runCount > 2_000)
    }

    @Test func transactionsCommitOrRollBack() throws {
        try self.connection.transaction {
            try self.connection.run("INSERT INTO items (name) VALUES ('kept')")
        }
        #expect(throws: SQLiteError.self) {
            try self.connection.transaction {
                try self.connection.run("INSERT INTO items (name) VALUES ('dropped')")
                try self.connection.run("INSERT INTO items (name) VALUES (NULL)")
            }
        }
        #expect(try self.names() == ["kept"])
    }

    @Test func errorsCarryCodeAndMessage() throws {
        let invalid = #expect(throws: SQLiteError.self) {
            try self.connection.run("SELECT nonsense FROM nowhere")
        }
        #expect(invalid?.code == 1)
        #expect(invalid?.message.contains("nowhere") == true)
        let constraint = #expect(throws: SQLiteError.self) {
            try self.connection.run("INSERT INTO items (name) VALUES (NULL)")
        }
        #expect(constraint?.code == 1_299)
        #expect(throws: SQLiteError.self) {
            try self.connection.execute("CREATE TABLE")
        }
    }

    @Test func userVersionRoundTrips() throws {
        #expect(try self.connection.userVersion() == 0)
        try self.connection.setUserVersion(3)
        #expect(try self.connection.userVersion() == 3)
    }

    @Test func openingAnImpossiblePathFails() {
        let error = #expect(throws: SQLiteError.self) {
            _ = try SQLiteConnection(url: self.folder.url.appending(path: "missing/folder/test.sqlite"))
        }
        #expect(error?.code == 14)
        #expect(error?.message.isEmpty == false)
    }

    @Test func textOrNullHelper() {
        #expect(SQLiteValue.text(nil as String?) == .null)
        #expect(SQLiteValue.text("a" as String?) == .text("a"))
    }
}
