import Testing

@testable import Internote

struct TextLengthTests {
    @Test(
        arguments: [
            ("", 0, 0), ("\n\n", 0, 0), ("Milch", 1, 5), ("Käse und Brot\nBier", 4, 17), ("don't – 2 kg", 3, 12), ("a\tb\r\nc", 3, 4)
        ] as [(String, Int, Int)])
    func wordsAndCharactersAreCounted(text: String, words: Int, characters: Int) async {
        let size = TextLength(of: text)
        #expect(size.words == words)
        #expect(size.characters == characters)
        #expect(await TextLength.measured(text) == size)
    }
}
