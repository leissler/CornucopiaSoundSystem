import XCTest
@testable import PaulincheEngine

@MainActor
final class AUChainPresetTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("au-chain-preset-tests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makePreset(name: String, effectCount: Int = 2, withInstrument: Bool = true) -> AUChainPreset {
        let instrument = withInstrument
            ? AUChainPreset.Slot(descriptor: makeDescriptor(name: "Synth"), stateData: Data([1, 2, 3]))
            : nil
        let effects = (0..<effectCount).map { index in
            AUChainPreset.Slot(
                descriptor: makeDescriptor(name: "FX \(index)"),
                stateData: Data([UInt8(index)]),
                isBypassed: index == 1
            )
        }
        return AUChainPreset(name: name, instrument: instrument, effects: effects)
    }

    private func makeDescriptor(name: String) -> AudioUnitDescriptor {
        AudioUnitDescriptor(
            name: name,
            manufacturerName: "Test",
            typeName: "Effect",
            componentType: 0x61756678,
            componentSubType: UInt32(abs(name.hashValue % 100_000)),
            componentManufacturer: 0x54455354
        )
    }

    func testSavedPresetsRoundTripThroughAFreshStore() throws {
        let store = AUChainPresetStore(directory: directory)
        let preset = makePreset(name: "Wide Pad")
        try store.save(preset)

        let reloaded = AUChainPresetStore(directory: directory)
        XCTAssertEqual(reloaded.presets, [preset])
        XCTAssertEqual(reloaded.presets[0].instrument?.stateData, Data([1, 2, 3]))
        XCTAssertTrue(reloaded.presets[0].effects[1].isBypassed)
    }

    func testSavingUnderAnExistingNameReplacesThatPreset() throws {
        let store = AUChainPresetStore(directory: directory)
        try store.save(makePreset(name: "Lead", effectCount: 1))
        try store.save(makePreset(name: "lead", effectCount: 3))

        XCTAssertEqual(store.presets.count, 1)
        XCTAssertEqual(store.presets[0].effects.count, 3)
        XCTAssertEqual(AUChainPresetStore(directory: directory).presets.count, 1)
    }

    func testPresetsAreSortedByNameAndDeleteRemovesTheFile() throws {
        let store = AUChainPresetStore(directory: directory)
        try store.save(makePreset(name: "Zebra Chain"))
        let bass = makePreset(name: "acid bass")
        try store.save(bass)

        XCTAssertEqual(store.presets.map(\.name), ["acid bass", "Zebra Chain"])

        store.delete(bass.id)
        XCTAssertEqual(store.presets.map(\.name), ["Zebra Chain"])
        XCTAssertEqual(AUChainPresetStore(directory: directory).presets.map(\.name), ["Zebra Chain"])
    }

    func testLoaderReportsUninstalledComponentsAsMissing() async {
        let preset = makePreset(name: "Ghost Chain", effectCount: 2)

        let loaded = await AUChainPresetLoader.load(preset, includeInstrument: true)

        XCTAssertNil(loaded.instrument)
        XCTAssertTrue(loaded.effects.isEmpty)
        XCTAssertEqual(loaded.missingPluginNames, ["Synth", "FX 0", "FX 1"])
    }

    func testLoaderRestoresInstalledEffectWithBypassFlag() async throws {
        guard let delayDescriptor = AudioUnitDiscovery.effects().first(where: {
            $0.name.contains("AUDelay") || ($0.name.contains("Delay") && $0.manufacturerName == "Apple")
        }) else {
            throw XCTSkip("No Apple delay AU available on this system")
        }
        let live = try await AudioUnitInstance.instantiate(delayDescriptor)
        let preset = AUChainPreset(
            name: "Real Delay",
            effects: [AUChainPreset.Slot(descriptor: delayDescriptor, stateData: live.stateData(), isBypassed: true)]
        )

        let loaded = await AUChainPresetLoader.load(preset, includeInstrument: false)

        XCTAssertTrue(loaded.missingPluginNames.isEmpty)
        XCTAssertEqual(loaded.effects.count, 1)
        XCTAssertTrue(loaded.effects[0].isBypassed)
        XCTAssertEqual(loaded.effects[0].descriptor, delayDescriptor)
    }
}
