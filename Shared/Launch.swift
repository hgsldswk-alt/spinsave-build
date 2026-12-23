import Foundation

enum Launch {
    static let freePeriod = false
    static var isFree: Bool {
        guard freePeriod else { return false }
        let args = ProcessInfo.processInfo.arguments
        return !(args.contains("-paid-mode") || args.contains("-paywall"))
    }
}

extension Entitlement {
    func hasPro(at now: Date) -> Bool {
        Launch.isFree || (trialDays > 0 && trialClaimedAt == nil && proStartedAt == nil) || isPremium(at: now)
    }
}
