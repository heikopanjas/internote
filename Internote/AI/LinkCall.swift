/// A model's request to read a link.
internal struct LinkCall: Equatable, Sendable {
    /// The provider's name for this call, which its result repeats.
    internal let id: String
    /// Nil when the model called the tool wrongly.
    internal let link: String?

    /// Reads which link the model gave the tool.
    internal init(id: String, tool: String?, input: JSONValue?) {
        self.id = id
        self.link = tool == LinkTool.name ? input?[LinkTool.parameter]?.text : nil
    }
}
