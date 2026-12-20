/// The index database's tables. A database with another `user_version` is deleted and rebuilt from the notes.
internal enum NoteIndexSchema {
    internal static let version: Int64 = 1

    /// Per-connection settings: write-ahead logging, which persists in the file, and foreign keys for the cascading deletes.
    internal static let pragmas = "PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL;"

    internal static let tables = """
        CREATE TABLE notes (
          path         TEXT PRIMARY KEY,
          id           TEXT,
          title        TEXT NOT NULL,
          context      TEXT,
          created      INTEGER NOT NULL,
          modified     INTEGER NOT NULL,
          disk_version TEXT NOT NULL,
          open_todos   INTEGER NOT NULL,
          done_todos   INTEGER NOT NULL
        );
        CREATE INDEX notes_modified ON notes(modified DESC);
        CREATE INDEX notes_context ON notes(context, modified DESC);
        CREATE TABLE note_tags (
          path TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE,
          tag  TEXT NOT NULL COLLATE NOCASE,
          PRIMARY KEY (path, tag)
        ) WITHOUT ROWID;
        CREATE INDEX note_tags_tag ON note_tags(tag);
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
