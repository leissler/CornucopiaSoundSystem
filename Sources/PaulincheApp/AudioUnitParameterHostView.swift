import AppKit
@preconcurrency import AudioToolbox
import PaulincheEngine
import SwiftUI

/// Hosts an AU's own custom view if it has one (`requestViewController`);
/// otherwise falls back to a SwiftUI-built parameter list walking the AU's
/// `parameterTree`. The plugin's UI is simply the better editor whenever it
/// exists, so there is no mode switch — the flat list is the have-to, not an
/// alternative. Shown inside the plugin windows the
/// `AUPluginWindowManager` opens.
struct AudioUnitParameterHostView: View {
    let instance: AudioUnitInstance

    @State private var customViewController: NSViewController?
    @State private var didAttemptCustomView = false

    init(instance: AudioUnitInstance) {
        self.instance = instance
    }

    /// For hosts that already resolved the custom view controller (the plugin
    /// window manager requests it *before* the window exists, to open at the
    /// AU's wish size). Requesting twice would make some AUv3s spin up a
    /// second remote UI, so the resolved result — including "none" — is
    /// passed through instead of re-requested.
    init(instance: AudioUnitInstance, resolvedCustomViewController: NSViewController?) {
        self.instance = instance
        _customViewController = State(initialValue: resolvedCustomViewController)
        _didAttemptCustomView = State(initialValue: true)
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: instance.descriptor.id) {
                guard !didAttemptCustomView else { return }
                customViewController = await instance.requestViewController()
                didAttemptCustomView = true
            }
    }

    @ViewBuilder
    private var content: some View {
        if let customViewController {
            AudioUnitViewControllerHost(viewController: customViewController)
        } else if didAttemptCustomView {
            AudioUnitGenericParameterList(auAudioUnit: instance.auAudioUnit)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct AudioUnitViewControllerHost: NSViewControllerRepresentable {
    let viewController: NSViewController

    func makeNSViewController(context: Context) -> NSViewController {
        viewController
    }

    func updateNSViewController(_ nsViewController: NSViewController, context: Context) {}

    /// Fill any concrete proposal (a plugin window's content), but answer
    /// ideal-size probes with the AU's own wish — preferred size first, then
    /// the view's fitting size or pre-set frame. Without this, SwiftUI knows
    /// no ideal size at all and embedded plugin UIs collapse or get clipped.
    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsViewController: NSViewController,
        context: Context
    ) -> CGSize? {
        if let width = proposal.width, let height = proposal.height {
            return CGSize(width: width, height: height)
        }
        let candidates = [
            nsViewController.preferredContentSize,
            nsViewController.view.fittingSize,
            nsViewController.view.frame.size,
        ]
        return candidates.first(where: AUPluginWindowSizing.isPlausible)
    }
}

private struct AudioUnitGenericParameterList: View {
    let auAudioUnit: AUAudioUnit

    var body: some View {
        let parameters = auAudioUnit.parameterTree?.allParameters ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: Design.Spacing.md) {
                if parameters.isEmpty {
                    Text("This AudioUnit has no adjustable parameters.")
                        .foregroundStyle(.secondary)
                        .padding()
                } else {
                    ForEach(parameters, id: \.address) { parameter in
                        AudioUnitParameterRow(parameter: parameter)
                    }
                }
            }
            .padding(Design.Spacing.lg)
        }
    }
}

private struct AudioUnitParameterRow: View {
    @State private var observer: AUParameterObservable

    init(parameter: AUParameter) {
        _observer = State(wrappedValue: AUParameterObservable(parameter: parameter))
    }

    var body: some View {
        if observer.parameter.minValue < observer.parameter.maxValue {
            ParameterRow(
                title: observer.parameter.displayName,
                value: Double(observer.value),
                range: Double(observer.parameter.minValue)...Double(observer.parameter.maxValue),
                unit: observer.parameter.unitName ?? "",
                fractionDigits: 2,
                setValue: { observer.value = Float($0) }
            )
        } else {
            LabeledContent(observer.parameter.displayName, value: "\(observer.value)")
                .font(.caption)
        }
    }
}

/// Bridges one `AUParameter` into the SwiftUI observation graph: reflects
/// externally-driven changes (the plugin's own UI, if any) and writes UI
/// edits straight back through `parameter.value`.
@MainActor
@Observable
private final class AUParameterObservable {
    let parameter: AUParameter
    var value: Float {
        didSet {
            guard parameter.value != value else { return }
            parameter.value = value
        }
    }

    // Deliberately not unregistered on deinit: `AUParameterObserverToken` is a
    // non-Sendable opaque pointer, so touching it from a nonisolated deinit
    // doesn't type-check under Swift 6 strict concurrency. The token's
    // lifetime is bounded by `parameter`'s own AUAudioUnit, which is released
    // together with this object at the end of an editing session — nothing
    // outlives the plugin instance it observes.
    @ObservationIgnored private var token: AUParameterObserverToken?

    init(parameter: AUParameter) {
        self.parameter = parameter
        self.value = parameter.value
        // AudioToolbox invokes this callback directly from its own
        // `AUParameterTree.observationQueue` — a background dispatch queue,
        // never the main thread — including for changes *this very type*
        // causes via `parameter.value = value` above (the AU re-notifies all
        // observers on every set, itself included). A closure literal written
        // inside a `@MainActor` type's initializer otherwise gets compiled as
        // implicitly MainActor-isolated, and the runtime traps
        // (`dispatch_assert_queue` failure) the moment AudioToolbox calls it
        // from that background queue. The explicit `@Sendable` annotation
        // forces a nonisolated closure; the actual mutation still safely hops
        // onto the main actor via the inner `Task`.
        let observer: @Sendable (AUParameterAddress, AUValue) -> Void = { [weak self] address, newValue in
            guard address == parameter.address else { return }
            Task { @MainActor in
                self?.value = newValue
            }
        }
        self.token = parameter.token(byAddingParameterObserver: observer)
    }
}
