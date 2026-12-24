/// The index database's tables. Contexts and tags are stored with the key they are compared by (`Mention.key`), since SQLite's
/// `NOCASE` only knows A to Z. A database with another `user_version` is deleted and rebuilt from the notes.
internal enum NoteIndexSchema {
    internal static let version: Int64 = 4

    /// Per-connection settings: write-ahead logging, which persists in the file, and foreign keys for the cascading deletes.
    internal static let pragmas = "PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL;"

    /// Reads one row of each table with every column, which fails when one is missing or damaged.
    internal static let checks = [
        "SELECT path, id, title, created, modified, disk_version, open_todos, done_todos, is_trashed FROM notes LIMIT 1",
        "SELECT path, key, name FROM note_tags LIMIT 1", "SELECT path, key, name FROM note_contexts LIMIT 1", "SELECT path, offset, text, state FROM todos LIMIT 1",
        "SELECT path, title, body, tags FROM notes_fts LIMIT 1"
    ]

    internal static let tables = """
        CREATE TABLE notes (
          path         TEXT PRIMARY KEY,
          id           TEXT,
          title        TEXT NOT NULL,
          created      INTEGER NOT NULL,
          modified     INTEGER NOT NULL,
          disk_version TEXT NOT NULL,
          open_todos   INTEGER NOT NULL,
          done_todos   INTEGER NOT NULL,
          is_trashed   INTEGER NOT NULL
        );
        CREATE INDEX notes_modified ON notes(modified DESC);
        CREATE TABLE note_tags (
          path TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE,
          key  TEXT NOT NULL,
          name TEXT NOT NULL,
          PRIMARY KEY (path, key)
        ) WITHOUT ROWID;
        CREATE INDEX note_tags_key ON note_tags(key);
        CREATE TABLE note_contexts (
          path TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE,
          key  TEXT NOT NULL,
          name TEXT NOT NULL,
          PRIMARY KEY (path, key)
        ) WITHOUT ROWID;
        CREATE INDEX note_contexts_key ON note_contexts(key);
        CREATE TABLE todos (
          path   TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE,
          offset INTEGER NOT NULL,
          text   TEXT NOT NULL,
          state  INTEGER NOT NULL,
          PRIMARY KEY (path, offset)
        ) WITHOUT ROWID;
        CREATE VIRTUAL TABLE notes_fts USING fts5(
          path UNINDEXED, title, body, tags,
          tokenize = 'unicode61 remove_diacritics 2'
        );
        """
}
