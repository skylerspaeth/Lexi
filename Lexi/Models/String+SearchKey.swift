//
//  String+SearchKey.swift
//  Lexi
//

import Foundation

extension String {
    /// Lowercased, with the combining acute accent that marks stress dropped after a Cyrillic letter ("аспира́нт" = "аспирант").
    /// Not a general accent fold: Spanish "está" and "esta" stay different, and so do "е"/"ё" and "и"/"й".
    /// Used to compare and search text the way a learner types it, without the stress marks cards carry.
    nonisolated var searchKey: String {
        var key = String.UnicodeScalarView()
        var previous: Unicode.Scalar?
        for scalar in lowercased().unicodeScalars {
            defer { previous = scalar }
            if scalar == "\u{301}", let previous, (0x400...0x4FF).contains(previous.value) { continue }
            key.append(scalar)
        }
        return String(key)
    }
}
