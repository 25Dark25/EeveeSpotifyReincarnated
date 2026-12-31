import Foundation

extension UserDefaults {
    @UserDefault(
        key: "karaokeOptions",
        defaultValue: KaraokeOptions()
    )
    static var karaokeOptions

    /// Set with the button of the view, not in the settings page, whose copy of the options above would undo it.
    @UserDefault(
        key: "karaokeTranslationEnabled",
        defaultValue: false
    )
    static var karaokeTranslationEnabled
}
