/// The special context of deleted notes. A deleted note keeps its file and gets the file tag `@Trash`, so it is listed under
/// that context only; Emacs and other apps see an ordinary note.
internal enum NoteTrash {
    internal static let mention = Mention(kind: .context, name: "Trash")
    internal static let key = Mention.key(NoteTrash.mention.name)
}
