import Foundation


@main
struct FirstRunTests {
    static func main() {
        let tests = FirstRunTests()
        tests.installedMoleSkipsPrompt()
        tests.missingMolePromptsOncePerLaunch()
        tests.returningFromHomebrewOffersInstallation()
        print("Primeira abertura • 3 testes passaram")
    }

    let brew = URL(fileURLWithPath: "/opt/homebrew/bin/brew")

    func installedMoleSkipsPrompt() {
        var launch = FirstRun()
        precondition(launch.offer(hasMole: true, brew: brew) == nil)
        precondition(launch.offer(hasMole: true, brew: nil) == nil)
    }

    func missingMolePromptsOncePerLaunch() {
        var launch = FirstRun()
        precondition(launch.offer(hasMole: false, brew: brew)?.brew == brew)
        precondition(launch.offer(hasMole: false, brew: brew) == nil)
        var nextLaunch = FirstRun()
        precondition(nextLaunch.offer(hasMole: false, brew: brew) != nil)
    }

    func returningFromHomebrewOffersInstallation() {
        var launch = FirstRun()
        precondition(launch.offer(hasMole: false, brew: nil) == SetupOffer(brew: nil))
        precondition(launch.offer(hasMole: false, brew: nil) == nil)
        precondition(launch.offer(hasMole: false, brew: brew) == SetupOffer(brew: brew))
        precondition(launch.offer(hasMole: true, brew: brew) == nil)
    }
}
