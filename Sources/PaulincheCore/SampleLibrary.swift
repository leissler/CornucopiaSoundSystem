import Foundation

public struct SampleLibrary: Codable, Equatable, Sendable {
    public var banks: [SampleBank]

    public init(banks: [SampleBank] = []) {
        self.banks = banks
    }

    public func bank(id: String) -> SampleBank? {
        banks.first { $0.id == id }
    }

    public func samples(matching query: SampleLibraryQuery) -> [SampleLibraryEntry] {
        banks.flatMap { bank in
            bank.samples.filter { entry in
                query.matches(bank: bank, entry: entry)
            }
        }
    }
}

public struct SampleBank: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var category: String
    public var samples: [SampleLibraryEntry]

    public init(id: String, name: String, category: String, samples: [SampleLibraryEntry] = []) {
        self.id = id
        self.name = name
        self.category = category
        self.samples = samples
    }
}

public struct SampleLibraryEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var relativePath: String
    public var tags: [String]
    public var rootNote: Note?
    public var loop: SampleLoop?
    public var license: String?

    public init(
        id: String,
        name: String,
        relativePath: String,
        tags: [String] = [],
        rootNote: Note? = nil,
        loop: SampleLoop? = nil,
        license: String? = nil
    ) {
        self.id = id
        self.name = name
        self.relativePath = relativePath
        self.tags = tags
        self.rootNote = rootNote
        self.loop = loop
        self.license = license
    }
}

public struct SampleLibraryQuery: Equatable, Sendable {
    public var bankID: String?
    public var tag: String?
    public var text: String?

    public init(bankID: String? = nil, tag: String? = nil, text: String? = nil) {
        self.bankID = bankID
        self.tag = tag?.lowercased()
        self.text = text?.lowercased()
    }

    func matches(bank: SampleBank, entry: SampleLibraryEntry) -> Bool {
        if let bankID, bank.id != bankID {
            return false
        }
        if let tag, !entry.tags.map({ $0.lowercased() }).contains(tag) {
            return false
        }
        if let text {
            let haystack = ([entry.name, bank.name, bank.category] + entry.tags).joined(separator: " ").lowercased()
            if !haystack.contains(text) {
                return false
            }
        }
        return true
    }
}

public enum BuiltInSampleBanks {
    public static let importedMODBankID = "imported-mod"
    public static let importedXMBankID = "imported-xm"
    public static let importedModuleBankID = "imported-module"

    public static var emptyDefaults: SampleLibrary {
        SampleLibrary(banks: [
            SampleBank(id: "amiga-drums", name: "Amiga Drums", category: "Drums"),
            SampleBank(id: "chip-percussion", name: "Chip Percussion", category: "Drums"),
            SampleBank(id: "bass-hits", name: "Bass Hits", category: "Bass"),
            SampleBank(id: "stabs-and-chords", name: "Stabs And Chords", category: "Harmony"),
            SampleBank(id: "noise-and-fx", name: "Noise And FX", category: "FX"),
            SampleBank(id: importedMODBankID, name: "Imported From MOD", category: "Imported"),
            SampleBank(id: importedXMBankID, name: "Imported From XM", category: "Imported"),
            SampleBank(id: importedModuleBankID, name: "Imported From Module", category: "Imported"),
        ])
    }
}
