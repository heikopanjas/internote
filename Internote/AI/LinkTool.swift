/// The one tool a model has: Internote reads a link for it, since models can't open anything themselves.
internal enum LinkTool {
    internal static let name = "read_link"
    internal static let parameter = "link"
    internal static let description = """
        Reads what a link leads to: a web page or another note. Takes a link from the message, from an attached note, or from something this tool \
        returned, exactly as it is written there. On the websites your instructions name, if any, it takes the address of any page. Other addresses \
        are refused. The user may refuse a link.
        """

    /// What the tool takes, as a JSON schema.
    internal static let schema: JSONValue = [
        "type": "object",
        "properties": [
            LinkTool.parameter: [
                "type": "string", "description": "The link's address, such as https://example.com/page, id:3b6f0c2e-9a41, or file:other.org"
            ]
        ], "required": [.string(LinkTool.parameter)], "additionalProperties": false
    ]
}
