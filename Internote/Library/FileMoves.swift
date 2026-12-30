import Foundation
import IntertextHost

/// How a file gets into a note's place, with everything the old one had. Each returns 0 or the error code of the system.
internal struct FileMoves: Sendable {
    internal static let live = FileMoves()

    /// Exchanges the names of two files in one step, or returns `ENOTSUP` where the volume can't.
    internal var exchange: @Sendable (URL, URL) -> Int32 = Self.exchange
    /// Gives a file another name, only while no file has that one, and returns `EEXIST` when there is one.
    internal var place: @Sendable (URL, URL) -> Int32 = { Self.place($0, at: $1) }

    /// Gives the second file the access control list and the extended attributes of the first, such as Finder tags. A volume without them has none to lose.
    internal var copyMetadata: @Sendable (URL, URL) -> Int32 = { original, copy in
        let result = copyfile(original.path(percentEncoded: false), copy.path(percentEncoded: false), nil, copyfile_flags_t(COPYFILE_ACL | COPYFILE_XATTR))
        let code = errno
        return result == 0 || code == ENOTSUP ? 0 : code
    }

    /// The volume is asked first: FAT reports success and replaces the second file instead.
    private static func exchange(_ first: URL, _ second: URL) -> Int32 {
        let volume = try? second.deletingLastPathComponent().resourceValues(forKeys: [.volumeSupportsSwapRenamingKey])
        guard volume?.volumeSupportsSwapRenaming == true else {
            return ENOTSUP
        }
        return Self.rename(first, second, flags: RENAME_SWAP)
    }

    /// `renaming` renames in one step to a free name, or returns `ENOTSUP`, as on exFAT. There an empty file takes the name first, and only that
    /// one is replaced.
    internal static func place(_ file: URL, at url: URL, renaming: (URL, URL) -> Int32 = { Self.rename($0, $1, flags: RENAME_EXCL) }) -> Int32 {
        let code = renaming(file, url)
        guard code == ENOTSUP || code == EINVAL else {
            return code
        }
        let claim = open(url.path(percentEncoded: false), O_CREAT | O_EXCL | O_WRONLY, 0o600)
        guard claim >= 0 else {
            return errno
        }
        close(claim)
        let result = Self.rename(file, url)
        if result != 0 {
            unlink(url.path(percentEncoded: false))
        }
        return result
    }

    /// Without flags an existing file is replaced.
    internal static func rename(_ file: URL, _ url: URL, flags: Int32 = 0) -> Int32 {
        return renamex_np(file.path(percentEncoded: false), url.path(percentEncoded: false), UInt32(flags)) == 0 ? 0 : errno
    }
}
