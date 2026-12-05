import SwiftUI

extension Binding where Value == [String] {
    /// One element of an editable list, by index — safe after the list
    /// shrinks (audit, index-bound fields): SwiftUI can read a deleted row's
    /// binding once more, and `$list[i]` then traps out of range. Reads ""
    /// and ignores writes once the index is gone.
    func safe(_ index: Int) -> Binding<String> {
        Binding<String>(
            get: { wrappedValue.indices.contains(index) ? wrappedValue[index] : "" },
            set: { if wrappedValue.indices.contains(index) { wrappedValue[index] = $0 } })
    }
}
