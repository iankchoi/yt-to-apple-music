import Foundation

public enum LucyError: Error, Equatable, Sendable {
    case notYouTube
    case videoUnavailable
    case offline
    case downloadFailed(String)
    case musicNotAllowed
    case musicRefused(URL)
    case coverFailed
    case cantSave(String)

    public var message: String {
        switch self {
        case .notYouTube: "That isn’t a YouTube video link."
        case .videoUnavailable: "This video can’t be downloaded. It may be private, removed or age-restricted."
        case .offline: "Lucy can’t connect. Check your internet connection and try again."
        case .downloadFailed: "The download didn’t work. YouTube may have changed something, so try again later."
        case .musicNotAllowed: "Lucy isn’t allowed to control Music. Turn it on in System Settings, then try again."
        case .musicRefused: "The song downloaded, but Music didn’t add it. It’s saved in your Music folder, inside Lucy."
        case .coverFailed: "That image couldn’t be used. Choose another."
        case .cantSave: "Lucy couldn’t save the song. Check that your Mac has free space and try again."
        }
    }
}
