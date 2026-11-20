import PaulincheEngine
import SwiftUI

/// Target → Audio: the device Cornucopia plays through, rebuilt whenever
/// devices appear, disappear or the system default changes.
struct AudioOutputMenu: View {
    let model: PaulincheAppModel

    private var output: AudioOutputController { model.audioOutput }

    var body: some View {
        Menu("Audio") {
            Picker("Audio Output", selection: Binding(
                get: { output.preferredUID },
                set: { model.selectAudioOutput(uid: $0) }
            )) {
                Text(systemDefaultTitle).tag(String?.none)
                Divider()
                ForEach(output.catalog.devices) { device in
                    Text(device.name).tag(Optional(device.uid))
                }
                if output.isPreferredDeviceMissing, let uid = output.preferredUID {
                    Text("\(output.preferredName ?? uid) (not connected)").tag(Optional(uid))
                }
            }
            .pickerStyle(.inline)
        }
    }

    private var systemDefaultTitle: String {
        guard let name = output.catalog.systemDefault?.name else { return "System Default" }
        return "System Default (\(name))"
    }
}
