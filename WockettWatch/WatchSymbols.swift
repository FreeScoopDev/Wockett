// Watch-local SF Symbol names. WktSymbol lives in the iPhone app target, so
// the Watch keeps its own short list, like the widget's `WS`. Views use these
// names; no `systemName:` literals. Also compiled into the watch widget
// extension (WockettWatchWidgets) for the complications.
enum WS {
    static let iPhone = "iphone"
    static let notReachable = "iphone.slash"
    static let walk = "figure.walk"
    static let run = "figure.run"
    static let ride = "figure.outdoor.cycle"
    static let indoor = "figure.walk.treadmill"
    static let pause = "pause.fill"
    static let resume = "play.fill"
    static let finish = "stop.fill"
    static let done = "checkmark"
    /// Complications: steps, pets, and the Start launcher (activity-neutral).
    static let steps = "shoeprints.fill"
    static let pets = "pawprint.fill"
    static let start = "play.fill"
    /// The Race complication and the app's Race row (feat/races-watch).
    static let race = "flag.checkered"

    /// A link notice's icon: the crossed-out phone only when it is out of reach.
    static func icon(for notice: WatchLinkNotice) -> String {
        switch notice {
        case .outOfReach: return notReachable
        case .noReply:    return iPhone
        }
    }

    /// The activity's icon, as the iPhone app's `ActivityMode.icon`.
    static func icon(for activity: WatchActivity) -> String {
        switch activity {
        case .walking:    return walk
        case .running:    return run
        case .cycling:    return ride
        case .stationary: return indoor
        }
    }
}
