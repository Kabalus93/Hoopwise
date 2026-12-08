import Foundation

// MARK: - Name Index
//
// Collation and search keys for a bilingual roster, Contacts-style: 蔡一明
// sorts under C (by pinyin initial), interleaved with latin names, and is
// findable by typing "cai". One derivation feeds sorting, the A–Z index rail,
// and search — three consumers of one key can never disagree about where a
// name lives.
struct NameIndex {
    /// Romanized, diacritic-stripped, lowercased key used for ordering and
    /// type-to-select. Latin names keep themselves; Chinese names become
    /// plain pinyin. (Roster latin names often carry tone marks — Zhāng —
    /// so stripping diacritics here is what makes them collate as ASCII.)
    let sortKey: String
    /// "A"–"Z" from the sort key's first letter, else "#".
    let section: String
    /// Everything search may match against, lowercased and diacritic-free:
    /// latin name, hanzi, full plain pinyin, and pinyin initials (so "cym"
    /// finds 蔡一明 too, like Contacts).
    let searchBlob: String
    /// The same lines with everything but letters and digits taken out, so a
    /// name typed in one piece ("qidong") is found.
    let compactBlob: String

    init(name: String, secondary: String?) {
        let romanName: String
        if PinyinConverter.containsChinese(name) {
            romanName = PinyinConverter.toPinyinPlain(name)
        } else {
            romanName = name
        }
        var roman = Self.fold(romanName)
        // A latin field that is empty falls back to the secondary name's
        // pinyin, so a hanzi-only record still sorts by initial, not "#".
        if roman.isEmpty, let secondary, PinyinConverter.containsChinese(secondary) {
            roman = Self.fold(PinyinConverter.toPinyinPlain(secondary))
        }
        sortKey = roman

        if let first = roman.unicodeScalars.first,
           first.value >= 97, first.value <= 122 {   // a-z
            section = String(Character(first)).uppercased()
        } else {
            section = "#"
        }

        var blob: [String] = [roman]
        if let secondary, !secondary.isEmpty {
            blob.append(Self.fold(secondary))
            if PinyinConverter.containsChinese(secondary) {
                let pinyin = Self.fold(PinyinConverter.toPinyinPlain(secondary))
                blob.append(pinyin)
                let initials = pinyin.split(separator: " ").compactMap { $0.first }
                blob.append(String(initials))
            }
        }
        if PinyinConverter.containsChinese(name) {
            blob.append(Self.fold(name))
            let initials = roman.split(separator: " ").compactMap { $0.first }
            blob.append(String(initials))
        }
        searchBlob = blob.joined(separator: "\n")
        compactBlob = blob.map(SearchText.compact).joined(separator: "\n")
    }

    /// Whether a query matches: any line of the blob containing the folded
    /// query — "cai" hits "cai yi ming" — or, with the spaces and marks taken
    /// out of both, "qidong" hits "Qí Dōng Dōng" (Luther, 8 Dec 2026: a name
    /// typed without tones or spaces must still be found).
    func matches(_ query: String) -> Bool {
        let folded = Self.fold(query)
        guard !folded.isEmpty else { return true }
        if searchBlob.contains(folded) { return true }
        let compact = SearchText.compact(query)
        return !compact.isEmpty && compactBlob.contains(compact)
    }

    /// The full A–Z rail plus the overflow bucket, in display order.
    static let railSections: [String] =
        (65...90).map { String(UnicodeScalar($0)!) } + ["#"]

    /// Memoized lookup — CFStringTransform is not free and the directory
    /// derives keys on every render. Keyed by both names so an edit
    /// invalidates naturally. Kuxun-scale rosters (800+) stay well under a
    /// megabyte of keys.
    @MainActor private static var cache: [String: NameIndex] = [:]

    @MainActor
    static func cached(name: String, secondary: String?) -> NameIndex {
        let key = name + "\u{1}" + (secondary ?? "")
        if let hit = cache[key] { return hit }
        let fresh = NameIndex(name: name, secondary: secondary)
        cache[key] = fresh
        return fresh
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive],
                     locale: Locale(identifier: "en_US"))
            .lowercased()
            .trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - Search text
//
// ONE rule for every search bar that can hold a person's name (Luther, 8 Dec
// 2026: "search bars should ignore the tones and spaces when searching for
// Pinyin names — writing qidong should still show Qí Dōng Dōng"): case and
// tone marks never matter, and a query also matches when the spaces (and
// dots, hyphens, apostrophes) are taken out of both sides.
enum SearchText {
    /// Lowercased, tone marks and width folded.
    nonisolated static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "en_US"))
            .lowercased()
    }

    /// Folded, letters and digits only: "Qí Dōng Dōng" → "qidongdong".
    nonisolated static func compact(_ text: String) -> String {
        String(String.UnicodeScalarView(fold(text).unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0)
        }))
    }

    /// Whether `query` is found in `text`: as typed (folded), or in one piece.
    nonisolated static func matches(_ text: String, _ query: String) -> Bool {
        let folded = fold(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !folded.isEmpty else { return true }
        if fold(text).contains(folded) { return true }
        let piece = compact(query)
        return !piece.isEmpty && compact(text).contains(piece)
    }
}

extension Student {
    /// Name search: name, Chinese name, pinyin, initials — tones and spaces
    /// ignored (NameIndex).
    @MainActor
    func matchesSearch(_ query: String) -> Bool {
        NameIndex.cached(name: name, secondary: chineseName).matches(query)
    }
}

extension StaffCoach {
    @MainActor
    func matchesSearch(_ query: String) -> Bool {
        NameIndex.cached(name: name, secondary: chineseName).matches(query)
    }
}
