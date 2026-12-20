import Testing

@testable import Internote

struct ListMarkupTests {
    @Test(arguments: [
        ("- ", true), ("- [ ]", true), ("- [", true), ("  1. [X] ", true), ("+ [\u{00A0}", true), ("* ", true), ("** ", true), ("- [ ]\u{00A0}", true),
        ("", false), ("Text", false), ("- Milch", false), ("- [ ] Milch", false), ("2kg", false)
    ])
    func markupIsTheBulletAndTheCheckboxSoFar(before: String, isMarkup: Bool) {
        #expect(ListMarkup.isMarkup(before) == isMarkup)
    }

    @Test func noBreakSpacesInMarkupBecomeSpaces() {
        // The Grünkohl line: a no-break space after the checkbox.
        #expect(ListMarkup.normalized("- [ ]\u{00A0}2kg Grünkohl") == "- [ ] 2kg Grünkohl")
        #expect(ListMarkup.normalized("-\u{00A0}[\u{00A0}]\u{00A0}Milch\n1.\u{00A0}Brot") == "- [ ] Milch\n1. Brot")
        // Elsewhere they stay.
        #expect(ListMarkup.normalized("2\u{00A0}kg\n- 2\u{00A0}kg") == "2\u{00A0}kg\n- 2\u{00A0}kg")
        #expect(ListMarkup.normalized("- [ ] Milch") == "- [ ] Milch")
    }
}
