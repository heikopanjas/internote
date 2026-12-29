import Foundation

/// Why a request to a provider failed. Neither it nor its message ever has the key, the user's text, or a response in it.
internal enum AIError: Error, Equatable, Sendable {
    case missingAPIKey
    case subscriptionTokenNotSupported
    case rejectedAPIKey
    /// The key is right, but may not do this, or not from here.
    case notAllowed
    case keychainUnavailable
    case usageLimitReached
    /// With the seconds to wait, when the provider says so.
    case rateLimited(retryAfter: Int?)
    case temporarilyUnavailable
    case networkUnavailable
    case requestFailed
    case unusableResponse
    /// The model no longer exists, or the key may not use it.
    case modelUnavailable
    /// The message and its notes are more than the model can read.
    case tooLong
    case refused
    /// The answer reached the most a model writes at once.
    case answerCutOff
    /// The connection ended before the answer did.
    case interrupted
    /// The user stopped the answer.
    case stopped
    /// The model kept asking for links instead of answering.
    case tooManyLinks
    /// What was attached isn't what the user saw anymore, so nothing was sent.
    case notesChanged

    /// The error an HTTP status stands for when the response names no more specific one.
    internal init(status: Int, retryAfter: String?) {
        switch status {
            case 401:
                self = .rejectedAPIKey
            case 402:
                self = .usageLimitReached
            case 403:
                self = .notAllowed
            case 429:
                self = .rateLimited(retryAfter: retryAfter.flatMap(Int.init))
            case 404:
                self = .modelUnavailable
            case 413:
                self = .tooLong
            case 408, 500...:
                self = .temporarilyUnavailable
            default:
                self = .requestFailed
        }
    }

    internal func message(for provider: ProviderID) -> String {
        let name = provider.displayName
        switch self {
            case .missingAPIKey:
                return String(localized: "Add your \(name) API key in Settings.")
            case .subscriptionTokenNotSupported:
                return String(localized: "This is a token of a Claude subscription, which doesn't work here. Create an API key in the Claude Console.")
            case .rejectedAPIKey:
                return String(localized: "\(name) rejected the API key.")
            case .notAllowed:
                return String(localized: "\(name) doesn't allow this. The API key may lack a permission, or the service isn't available where you are.")
            case .keychainUnavailable:
                return String(localized: "Internote couldn't use the keychain for the \(name) API key.")
            case .usageLimitReached:
                return String(localized: "Your \(name) credit or spending limit is used up.")
            case .rateLimited(let retryAfter):
                guard let seconds = retryAfter else {
                    return String(localized: "\(name) gets too many requests. Try again in a moment.")
                }
                return String(localized: "\(name) gets too many requests. Try again in \(seconds) seconds.")
            case .temporarilyUnavailable:
                return String(localized: "\(name) is unavailable at the moment.")
            case .networkUnavailable:
                return String(localized: "Internote couldn't reach \(name). Check your internet connection.")
            case .requestFailed:
                return String(localized: "\(name) couldn't handle the request.")
            case .unusableResponse:
                return String(localized: "\(name) sent an answer Internote couldn't read.")
            case .modelUnavailable:
                return String(localized: "\(name) doesn't have this model for you. Choose another one in Settings.")
            case .tooLong:
                return String(localized: "This is more than the model from \(name) can read at once. Attach fewer notes.")
            case .refused:
                return String(localized: "\(name) declined to answer this.")
            case .answerCutOff:
                return String(localized: "The answer from \(name) became too long and stops here.")
            case .interrupted:
                return String(localized: "The connection to \(name) broke off. The answer isn't complete.")
            case .stopped:
                return String(localized: "Stopped. The answer from \(name) isn't complete.")
            case .tooManyLinks:
                return String(localized: "\(name) wanted to read more links than one question may have. Ask about fewer of them.")
            case .notesChanged:
                return String(localized: "Your notes changed just now, so nothing was sent. Check what goes along, and send your message again.")
        }
    }
}
