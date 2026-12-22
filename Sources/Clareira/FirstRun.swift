import Foundation

struct SetupOffer: Identifiable, Equatable {
    let brew: URL?
    var id: String { brew?.path ?? "homebrew" }
}

// Kept in memory so postponing lasts until the next app launch. If Homebrew
// becomes available while the app is open, offer Mole on the next activation.
struct FirstRun {
    private var offered = Set<String>()

    mutating func offer(hasMole: Bool, brew: URL?) -> SetupOffer? {
        let step = SetupOffer(brew: brew)
        guard !hasMole, offered.insert(step.id).inserted else { return nil }
        return step
    }
}
