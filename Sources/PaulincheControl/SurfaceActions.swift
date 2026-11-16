import Foundation
import PaulincheCore

public struct SurfaceCommandAction: Equatable, Sendable {
    public var commandID: PaulincheCommandID
    public var payload: PaulincheCommandPayload

    public init(commandID: PaulincheCommandID, payload: PaulincheCommandPayload = .none) {
        self.commandID = commandID
        self.payload = payload
    }

    public func execute(state: inout PaulincheAppState) {
        PaulincheCommandExecutor.execute(commandID, payload: payload, state: &state)
    }
}

public enum SurfaceSoftKeyLayer: Equatable, Sendable {
    case base
    case shift
    case command
}

public enum SurfaceSoftKeyResolver {
    public static func action(
        for index: Int,
        layer: SurfaceSoftKeyLayer = .base,
        in scene: SurfaceScene
    ) -> SurfaceCommandAction? {
        switch layer {
            case .base, .shift:
                let softKeys = layer == .shift ? scene.chrome.shiftSoftKeys : scene.chrome.softKeys
                guard let softKey = softKeys.first(where: { $0.index == index && $0.isEnabled }),
                      let commandID = softKey.commandID else {
                    return nil
                }
                let payload = softKey.integerPayload.map(PaulincheCommandPayload.integer) ?? .none
                return SurfaceCommandAction(commandID: commandID, payload: payload)
            case .command:
                guard let command = scene.chrome.heldCommandLayer?.commands.first(where: {
                    $0.index == index && $0.isEnabled
                }) else { return nil }
                let payload = command.integerPayload.map(PaulincheCommandPayload.integer) ?? .none
                return SurfaceCommandAction(commandID: command.commandID, payload: payload)
        }
    }
}
