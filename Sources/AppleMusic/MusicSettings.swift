import Foundation

/// The Music app's own settings.
public enum MusicSettings {
    /// Whether Music's Dolby Atmos setting is Always On. Streamed songs then reach any output Music
    /// doesn't know as a two-channel headphone mix; on Automatic they come with all their channels.
    public static var forcesHeadphoneMix: Bool {
        let app = MusicRemote.bundleID as CFString
        CFPreferencesAppSynchronize(app)
        return CFPreferencesCopyAppValue("preferredDolbyAtmosPlaySetting" as CFString, app) as? Int == 20
    }
}
