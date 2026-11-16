import PaulincheEngine
import SwiftUI

/// A searchable, manufacturer-grouped list of discovered AudioUnits. Used to
/// pick both effects (story A) and instruments (story B) — the caller
/// supplies the already-filtered `descriptors` (effects vs. instruments).
struct AudioUnitPickerView: View {
    let title: String
    let descriptors: [AudioUnitDescriptor]
    var onSelect: (AudioUnitDescriptor) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.md) {
            HStack {
                Text(title)
                    .font(.title2.weight(.semibold))
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }

            TextField("Search", text: $searchText)
                .textFieldStyle(.roundedBorder)

            if descriptors.isEmpty {
                ContentUnavailableView(
                    "No AudioUnits Found",
                    systemImage: "puzzlepiece",
                    description: Text("No matching AudioUnits are installed on this system.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(groupedByManufacturer, id: \.manufacturer) { group in
                        Section(group.manufacturer) {
                            ForEach(group.items) { descriptor in
                                Button {
                                    onSelect(descriptor)
                                    dismiss()
                                } label: {
                                    HStack {
                                        Text(descriptor.name)
                                        Spacer()
                                        Text(descriptor.typeName)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .padding(Design.Spacing.lg)
        .frame(minWidth: 380, idealWidth: 420, minHeight: 440, idealHeight: 520)
    }

    private var filteredDescriptors: [AudioUnitDescriptor] {
        guard !searchText.isEmpty else { return descriptors }
        return descriptors.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || $0.manufacturerName.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var groupedByManufacturer: [(manufacturer: String, items: [AudioUnitDescriptor])] {
        Dictionary(grouping: filteredDescriptors, by: \.manufacturerName)
            .map { manufacturer, items in (manufacturer: manufacturer, items: items.sorted { $0.name < $1.name }) }
            .sorted { $0.manufacturer < $1.manufacturer }
    }
}
