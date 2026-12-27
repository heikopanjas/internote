import Testing

@testable import Internote

struct CustomSpacingTests {
    @Test(arguments: [[], [1.0], [1, 0, 0, -1], [1, 0, 0, 21]])
    func otherNumbersAreNoSpacing(numbers: [Double]) {
        #expect(CustomLineSpacing(numbers: numbers) == nil)
        #expect(CustomParagraphSpacing(numbers: numbers) == nil)
    }

    @Test func numbersComeBack() {
        let lines = CustomLineSpacing(multiple: 1.5, minimum: 1, maximum: 2, between: 0.1)
        #expect(CustomLineSpacing(numbers: lines.numbers) == lines)
        let paragraphs = CustomParagraphSpacing(before: 0.2, after: 0.4)
        #expect(CustomParagraphSpacing(numbers: paragraphs.numbers) == paragraphs)
    }
}
