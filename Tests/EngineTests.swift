import Foundation
@main struct EngineTests {
    static func main() {
        var engine = KeysEngine()
        var setup = PracticeSettings(); setup.rounds = 3
        engine.start(setup,now:0)
        precondition(engine.prompt == "F")
        engine.handle("X",now:1); engine.handle("F",now:2)
        precondition(engine.prompt == "J" && engine.stats.wrongKeys == 1)
        engine.togglePause(now:3); engine.handle("J",now:5); engine.togglePause(now:8); engine.handle("J",now:9)
        precondition(engine.stats.keys["J"]?.responseSeconds == 2)
        engine.handle("SPACE",now:10)
        precondition(engine.finished && engine.stats.completedMissions == 3 && engine.stats.correctFirst == 2 && engine.stats.activeSeconds == 5)
        setup.activity = .sequence; setup.rounds = 6
        engine.start(setup,now:20)
        for i in 1...30 { if engine.running { engine.handle(engine.prompt,now:20+Double(i)) } }
        precondition(engine.finished && engine.stats.completedMissions == 6 && engine.stats.completed == 14 && engine.stats.accuracy == 1)
        setup.activity = .navigator
        engine.start(setup,now:100)
        engine.handle("UP",now:101); engine.handle("UP",now:102); engine.handle("UP",now:103)
        precondition(engine.stats.blocked == 1)
        var t = 104.0
        while engine.running {
            let key: String
            if engine.ship.x < engine.beacon.x { key = "RIGHT" } else if engine.ship.x > engine.beacon.x { key = "LEFT" } else if engine.ship.y < engine.beacon.y { key = "DOWN" } else { key = "UP" }
            engine.handle(key,now:t); t += 1
        }
        precondition(engine.stats.completedMissions == 6 && engine.stats.moves == engine.stats.shortestMoves)
        setup.activity = .discovery; setup.rounds = 12
        engine.start(setup,now:200); engine.end(now:201)
        precondition(engine.stats.presented == 1 && engine.stats.completed == 0 && engine.stats.meanCompletion == nil)
        print("PASS: discovery, correction, pause timing, sequence, navigation, incomplete session")
    }
}
