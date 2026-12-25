import BossViewCore

/// Namespace for package-level information about BossViewRender.
///
/// BossViewRender owns displays, output windows, the layer compositor,
/// video playback and text drawing. It is macOS-only.
public enum BossViewRender {
    /// Version of the BossViewCore library this package is built against.
    public static let coreVersion = BossViewCore.version
}
