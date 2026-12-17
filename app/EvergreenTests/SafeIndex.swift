/// One failed check must never end the whole run, so a test reads a list by position with `[safe:]`: nil past its end.
extension Array {
    subscript(safe index: Int) -> Element? {
        get { indices.contains(index) ? self[index] : nil }
        set { if let newValue, indices.contains(index) { self[index] = newValue } }
    }
}
