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
        // Verify exact case, punctuation, space, and correction behavior.
        setup.activity = .typing; setup.lesson = 2
        engine.start(setup,now:300)
        precondition(engine.prompt == "L")
        engine.handle("l",now:301)
        precondition(engine.prompt == "L" && engine.stats.wrongKeys == 1)
        var clock = 302.0
        while engine.running { engine.handle(engine.prompt,now:clock); clock += 1 }
        precondition(engine.finished && engine.stats.completedMissions == 3 && engine.stats.typingWPM != nil)
        var player = AcademyPlayer(name:"Test")
        player.record(engine,level:1,adventure:true)
        precondition(player.unlocked == 2 && player.records.count == 1 && player.bestWPM != nil)
        let data = try! JSONEncoder().encode(player)
        precondition(try! JSONDecoder().decode(AcademyPlayer.self,from:data) == player)
        setup.activity = .music
        engine.start(setup,now:500)
        while engine.running { engine.handle(engine.prompt,now:clock+500); clock += 1 }
        precondition(engine.stats.completedMissions == 3)
        setup.activity = .words; setup.reading = .letters
        engine.start(setup,now:800)
        precondition(engine.phrase == "CAT")
        engine.end(now:801)
        player.record(engine,level:2,adventure:true)
        precondition(player.unlocked == 2)
        // Replay variation remains deterministic for a given seed and all routes are solvable.
        setup.activity = .navigator; setup.challenge = .advanced
        for seed in 1...40 {
            setup.variation = UInt64(seed)
            engine.start(setup,now:1000)
            var steps = 0
            while engine.running {
                let current = engine.ship
                let distance = KeysEngine.distance(current,engine.beacon,blocked:engine.obstacles)!
                let options = [("LEFT",GridPoint(x:current.x-1,y:current.y)),("RIGHT",GridPoint(x:current.x+1,y:current.y)),("UP",GridPoint(x:current.x,y:current.y-1)),("DOWN",GridPoint(x:current.x,y:current.y+1))]
                let move = options.first { option in
                    let point = option.1
                    return (0...4).contains(point.x) && (0...4).contains(point.y) && !engine.obstacles.contains(point) && KeysEngine.distance(point,engine.beacon,blocked:engine.obstacles) == distance-1
                }
                precondition(move != nil)
                steps += 1
                precondition(steps < 200)
                engine.handle(move!.0,now:1000+Double(steps))
            }
            precondition(engine.stats.completedMissions == 6 && engine.stats.moves == engine.stats.shortestMoves)
        }
        setup.activity = .discovery; setup.variation = 7
        engine.start(setup,now:2000)
        precondition(engine.targets.contains(engine.prompt))
        engine.handle(engine.prompt,now:2001)
        precondition(engine.stats.streak == 1)
        engine.handle("INVALID",now:2002)
        precondition(engine.stats.streak == 0)
        setup.activity = .words; setup.reading = .advanced
        engine.start(setup,now:3000)
        precondition(engine.wordPuzzle != nil && engine.wordPuzzle?.answer == engine.phrase)
        setup.activity = .music
        engine.start(setup,now:4000)
        precondition(!engine.songTitle.isEmpty && engine.phrase.allSatisfy{"ASDFGHJK".contains($0)})
        player.age = .child
        precondition(player.effectiveTheme == .junior)
        player.theme = .classic
        precondition(player.effectiveTheme == .classic)
        // Arcade progression: complete every stage, then enter the next wave.
        var arcade = KeysArcade()
        arcade.start(seed:123,difficulty:.gentle)
        for stage in 0..<ArcadeStage.all.count {
            precondition(arcade.stageIndex == stage)
            var steps = 0
            while !arcade.stageClear {
                steps += 1; precondition(steps < 2000)
                if arcade.stage.mechanic == .navigate {
                    let p = arcade.ship
                    let d = KeysEngine.distance(p,arcade.cargo,blocked:arcade.rocks)!
                    let options = [("LEFT",GridPoint(x:p.x-1,y:p.y)),("RIGHT",GridPoint(x:p.x+1,y:p.y)),("UP",GridPoint(x:p.x,y:p.y-1)),("DOWN",GridPoint(x:p.x,y:p.y+1))]
                    let move = options.first { item in
                        let q = item.1
                        return (0...4).contains(q.x) && (0...4).contains(q.y) && !arcade.rocks.contains(q) && KeysEngine.distance(q,arcade.cargo,blocked:arcade.rocks) == d-1
                    }
                    precondition(move != nil); arcade.handle(move!.0)
                } else {
                    let key = arcade.nextKey!
                    arcade.handle(key == " " ? "SPACE" : key)
                }
            }
            arcade.advance()
        }
        precondition(arcade.wave == 2 && arcade.lives == 3 && arcade.score > 0)
        arcade.start(seed:7)
        arcade.paused = true
        for _ in 0..<1000 { arcade.tick(0.1) }
        precondition(arcade.lives == 3 && arcade.elapsed == 0)
        arcade.paused = false
        for _ in 0..<2000 { arcade.tick(0.1) }
        precondition(arcade.over && arcade.lives == 0)
        print("PASS: practice engine and all 18 arcade stages, next wave, pause and shield loss")
    }
}
