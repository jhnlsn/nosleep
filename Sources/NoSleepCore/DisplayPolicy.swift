/// Preserve the last working desktop across temporary sensor gaps. Only set up
/// mirroring when the built-in panel can supply a live, unlocked desktop.
public enum DisplayPolicy {
    public enum Action: Equatable { case release, hold, prepare }

    public static func action(power: PowerSource, tooHot: Bool, sessionActive: Bool,
                              mirrorEnabled: Bool, closed: Bool?, hasExternal: Bool,
                              builtInAwake: Bool, locked: Bool) -> Action {
        guard power != .battery, !tooHot, sessionActive, mirrorEnabled, !hasExternal else {
            return .release
        }
        guard power == .ac, closed == false, builtInAwake, !locked else { return .hold }
        return .prepare
    }
}
