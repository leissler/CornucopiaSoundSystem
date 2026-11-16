import Foundation

public enum Arranger {
    public static func insertOrder(patternID: Pattern.ID, at index: Int, in song: inout PaulincheSong) {
        let insertionIndex = min(max(0, index), song.orders.count)
        song.orders.insert(OrderEntry(patternID: patternID), at: insertionIndex)
    }

    public static func deleteOrder(at index: Int, in song: inout PaulincheSong) {
        guard song.orders.count > 1, song.orders.indices.contains(index) else { return }
        song.orders.remove(at: index)
    }

    public static func moveOrder(from source: Int, to destination: Int, in song: inout PaulincheSong) {
        guard song.orders.indices.contains(source) else { return }
        let entry = song.orders.remove(at: source)
        let target = min(max(0, destination), song.orders.count)
        song.orders.insert(entry, at: target)
    }

    /// Copies the pattern referenced by `orderIndex` into the first free pattern slot
    /// and inserts a new order entry for the copy directly behind the source order.
    /// The source order keeps pointing at the original pattern.
    public static func duplicatePatternReferencedByOrder(at orderIndex: Int, in song: inout PaulincheSong) -> Pattern.ID? {
        guard song.orders.indices.contains(orderIndex) else { return nil }
        let sourceID = song.orders[orderIndex].patternID
        guard let source = song.patterns.first(where: { $0.id == sourceID }) else { return nil }
        let newID = firstFreePatternID(in: song)
        var copy = source
        copy.id = newID
        copy.name = "Pattern \(newID)"
        song.patterns.append(copy)
        insertOrder(patternID: newID, at: orderIndex + 1, in: &song)
        return newID
    }

    public static func appendEmptyPattern(afterOrder orderIndex: Int, in song: inout PaulincheSong) -> Pattern.ID {
        let newID = firstFreePatternID(in: song)
        song.patterns.append(Pattern(id: newID, channelCount: song.channelCount))
        insertOrder(patternID: newID, at: orderIndex + 1, in: &song)
        return newID
    }

    /// Copies pattern `id` into the first free slot without touching the
    /// arrangement — the pattern-manager duplicate. A custom name gains a
    /// " Copy" suffix; a default "Pattern N" name follows the new id.
    public static func duplicatePattern(id: Pattern.ID, in song: inout PaulincheSong) -> Pattern.ID? {
        guard let source = song.patterns.first(where: { $0.id == id }) else { return nil }
        let newID = firstFreePatternID(in: song)
        var copy = source
        copy.id = newID
        copy.name = source.name == "Pattern \(id)" ? "Pattern \(newID)" : "\(source.name) Copy"
        song.patterns.append(copy)
        return newID
    }

    /// Removes pattern `id` and every arrangement position referencing it.
    /// Callers own the empty-arrangement and cursor fixup.
    public static func deletePattern(id: Pattern.ID, in song: inout PaulincheSong) {
        song.patterns.removeAll { $0.id == id }
        song.orders.removeAll { $0.patternID == id }
    }

    /// The lowest non-negative pattern id not currently in use — fills gaps left by
    /// deleted patterns rather than always climbing past the maximum.
    private static func firstFreePatternID(in song: PaulincheSong) -> Pattern.ID {
        let used = Set(song.patterns.map(\.id))
        var candidate: Pattern.ID = 0
        while used.contains(candidate) { candidate += 1 }
        return candidate
    }
}
