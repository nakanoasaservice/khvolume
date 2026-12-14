import OSLog

/// The app's lines in the system log, one category for each part that writes any. Read them with
/// `log show --last 5m --predicate 'subsystem == "com.khvolume.app"'`.
///
/// `Logger` and not `NSLog`: the system log shows a line from `NSLog` as `<private>`. It does the
/// same to a value in a `Logger` line that is not marked `privacy: .public`, and these lines are
/// there to be read from outside the app.
extension Logger {
    private static let subsystem = "com.khvolume.app"

    /// Who has the keyboard's volume keys, each time that changes.
    static let volumeKeys = Logger(subsystem: subsystem, category: "VolumeKeys")
    /// Why a speaker stopped answering, and when it answered again.
    static let ssc = Logger(subsystem: subsystem, category: "SSC")
    /// Each change of the port the speakers are on.
    static let network = Logger(subsystem: subsystem, category: "Network")
    /// Why the login item could not be switched.
    static let loginItem = Logger(subsystem: subsystem, category: "LoginItem")
}
