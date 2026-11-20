import Foundation

/// Names and colours for the Enchanted Land programs, chosen from their
/// sequences and samples, so the transferred song reads like a tracker song.
enum EnchantedLandVoicing {
    private static let table: [HippelProgramKey: HippelSongTransfer.Voicing] = [
        .init(envelope: 0, frequency: 0): .init(name: "Boom Drum", color: .red),
        .init(envelope: 1, frequency: 1): .init(name: "Snare", color: .orange),
        .init(envelope: 12, frequency: 1): .init(name: "Snare Ghost", color: .orange),
        .init(envelope: 3, frequency: 3): .init(name: "Low Boom", color: .magenta),
        .init(envelope: 2, frequency: 2): .init(name: "Glass Line", color: .cyan),
        .init(envelope: 6, frequency: 2): .init(name: "Glass Line Soft", color: .cyan),
        .init(envelope: 13, frequency: 2): .init(name: "Glass Swell", color: .azure),
        .init(envelope: 14, frequency: 2): .init(name: "Glass Swell Slow", color: .azure),
        .init(envelope: 5, frequency: 5): .init(name: "Rising Pad", color: .violet),
        .init(envelope: 7, frequency: 7): .init(name: "Chiff Lead", color: .yellow),
        .init(envelope: 8, frequency: 8): .init(name: "Arp 7-12-15", color: .green),
        .init(envelope: 8, frequency: 9): .init(name: "Arp 7-12-14", color: .green),
        .init(envelope: 8, frequency: 11): .init(name: "Arp 7-12-16", color: .lime),
        .init(envelope: 9, frequency: 10): .init(name: "Swell Lead", color: .blue),
        .init(envelope: 10, frequency: 13): .init(name: "Echo Lead", color: .blue),
    ]

    static func voicing(_ program: HippelProgramKey) -> HippelSongTransfer.Voicing {
        table[program] ?? .init(name: "Hippel \(program)", color: .cyan)
    }
}
