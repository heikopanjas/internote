import Foundation
import Testing

@testable import Internote

struct SourceMapTests {
    @Test func mapsUTF16LocationsToUTF8Offsets() {
        let text = "xaä€😀b" as NSString
        let map = SourceMap(text: text, range: NSRange(location: 1, length: text.length - 1), sourceStart: 10)
        #expect(map.offsets == [10, 11, 13, 16, 16, 20, 21])
        #expect(map.source == 10 ... 21)
        #expect(map.location(forSource: 10) == 1)
        #expect(map.location(forSource: 12) == 3)
        #expect(map.location(forSource: 16) == 4)
        #expect(map.location(forSource: 20) == 6)
        #expect(map.location(forSource: 99) == 7)
        #expect(map.location(forSource: 0) == 1)
        #expect(map.range(forSource: 16 ..< 20) == NSRange(location: 4, length: 2))
        #expect(SourceMap.utf8Length(of: text, in: NSRange(location: 0, length: text.length)) == 12)
        #expect(SourceMap.utf8Length(of: text, in: NSRange(location: 2, length: 0)) == 0)
    }
}
