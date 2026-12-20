import Foundation

/// Maps one range of the editor's text, counted in UTF-16 units, to the note's source, counted in UTF-8 bytes.
///
/// The text is the source from the body on, unchanged, so a location's source offset is the body's start plus the UTF-8
/// length of the text before it. A map holds the offset of every location in its range, so many source ranges, such as a
/// block's runs, map into the range at once.
internal struct SourceMap {
    /// The first location the map covers.
    internal let location: Int
    /// The source offset of each location from `location` on, then of the range's end. Both halves of a surrogate pair have
    /// the offset of the pair's start.
    internal let offsets: [Int]

    /// The map of `range` of `text`, whose first location is at `sourceStart` in the source.
    internal init(text: NSString, range: NSRange, sourceStart: Int) {
        var units = [unichar](repeating: 0, count: range.length)
        text.getCharacters(&units, range: range)
        var offsets: [Int] = []
        offsets.reserveCapacity(range.length + 1)
        var offset = sourceStart
        for unit in units {
            offsets.append(offset)
            switch unit {
                case 0 ..< 0x80:
                    offset += 1
                case 0x80 ..< 0x800:
                    offset += 2
                case 0xD800 ..< 0xDC00:
                    // The pair's four bytes count at its second half.
                    break
                case 0xDC00 ..< 0xE000:
                    offset += 4
                default:
                    offset += 3
            }
        }
        offsets.append(offset)
        self.location = range.location
        self.offsets = offsets
    }

    /// The source the map covers.
    internal var source: ClosedRange<Int> {
        return self.offsets[0] ... self.offsets[self.offsets.count - 1]
    }

    /// The first location at or after a source offset, kept inside the map's range.
    internal func location(forSource offset: Int) -> Int {
        var low = 0
        var high = self.offsets.count - 1
        while low < high {
            let middle = (low + high) / 2
            if self.offsets[middle] < offset {
                low = middle + 1
            }
            else {
                high = middle
            }
        }
        return self.location + low
    }

    /// The text range showing a source range, cut to the map's range.
    internal func range(forSource range: Range<Int>) -> NSRange {
        let start = self.location(forSource: range.lowerBound)
        return NSRange(location: start, length: self.location(forSource: range.upperBound) - start)
    }

    /// The UTF-8 length of `range` of `text`.
    internal static func utf8Length(of text: NSString, in range: NSRange) -> Int {
        var length = 0
        _ = CFStringGetBytes(text as CFString, CFRange(location: range.location, length: range.length), CFStringBuiltInEncodings.UTF8.rawValue, 0, false, nil, 0, &length)
        return length
    }
}
