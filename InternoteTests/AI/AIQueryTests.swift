import Testing

@testable import Internote

struct AIQueryTests {
    @Test func notesComeBeforeTheMessage() {
        let query = AIQuery(
            message: "What is missing?", attachments: [AIAttachment(title: "Shop \"A\"\nlist", text: "- [ ] milk"), AIAttachment(title: "B", text: "* b")], choice: .standard)
        #expect(query.input == "<note title=\"Shop 'A' list\">\n- [ ] milk\n</note>\n\n<note title=\"B\">\n* b\n</note>\n\nWhat is missing?")
        #expect(AIQuery(message: "Hello", attachments: [], choice: .standard).input == "Hello")
    }

    @Test func theInstructionsAskForOrg() {
        #expect(AIQuery.instructions.contains("org-mode syntax, never Markdown") == true)
        #expect(AIQuery.instructions.contains("Answer in the language of the user's message") == true)
        #expect(AIQuery.instructions.contains("no #+TITLE") == true)
        #expect(AIQuery.instructions.contains("Use tables wherever they help") == true)
        #expect(AIQuery.instructions.contains("|------+-------| below the header") == true)
        #expect(AIQuery.instructions.contains("write \\vert{} for one") == true)
    }
}
