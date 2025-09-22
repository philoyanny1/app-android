#if os(Linux)
/// Linux placeholder to allow the package to build without Apple-specific frameworks.
public enum BibelAppLinuxSupport {
    /// No-op helper that mirrors the structure of the iOS application on non-Apple platforms.
    public static func initialize() {}
}
#endif
