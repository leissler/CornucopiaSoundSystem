import Foundation
import PaulincheControl

/// Resolves which product-bound daemon endpoints the app attaches at launch.
/// Single-surface development flows stay untouched: with `KK_DAEMON_SOCKET`
/// set (simulator/widget-lab style) the KONTROL adapter keeps its historical
/// auto-discovery and no MASCHINE endpoint is added.
public enum CompleteControlEndpoints {
    public static let maschineDaemonSocketPath = "/var/run/kompletekontrol-maschine.sock"

    /// Nil keeps the adapter's auto-discovery (stock hardware socket with
    /// simulator fallback), which remains the right behavior for the primary
    /// surface. `PAULINCHE_KONTROL_SOCKET` pins it explicitly for mixed
    /// real/simulated matrices.
    public static func kontrolSocket(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> String? {
        guard let override = environment["PAULINCHE_KONTROL_SOCKET"], !override.isEmpty else {
            return nil
        }
        return override
    }

    /// The MASCHINE endpoint joins the fleet only when it is deliberately
    /// available: an explicit `PAULINCHE_MASCHINE_SOCKET` (empty disables), or
    /// the installed product-bound daemon's socket on disk. Auto-discovery is
    /// never used for the second surface — a composite configuration must
    /// address exact endpoints.
    public static func maschineSocket(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        socketExists: (String) -> Bool = { path in
            FileManager.default.fileExists(atPath: path)
        }
    ) -> String? {
        if let override = environment["PAULINCHE_MASCHINE_SOCKET"] {
            return override.isEmpty ? nil : override
        }
        guard environment["KK_DAEMON_SOCKET"] == nil else {
            return nil
        }
        return socketExists(maschineDaemonSocketPath) ? maschineDaemonSocketPath : nil
    }
}
