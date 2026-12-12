extension Array where Element: Equatable {
    /// The element `step` places after `current`, going round at either end. From nil, or from an
    /// element that is not in the array, it is the first going forward and the last going back.
    func cycled(from current: Element?, by step: Int) -> Element? {
        guard !isEmpty else { return nil }
        guard let current, let index = firstIndex(of: current) else {
            return step > 0 ? first : last
        }
        return self[((index + step) % count + count) % count]
    }
}
