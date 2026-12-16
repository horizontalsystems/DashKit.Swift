import Foundation

extension Data: Comparable {
    public static func < (lhs: Data, rhs: Data) -> Bool {
        // `lexicographicallyPrecedes` iterates the bytes, so a slice with a non-zero `startIndex` is safe, and equal values are not `<`
        lhs.count != rhs.count ? lhs.count < rhs.count : lhs.lexicographicallyPrecedes(rhs)
    }
}
