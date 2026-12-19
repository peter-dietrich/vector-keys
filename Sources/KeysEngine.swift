import Foundation

enum Experience: String, CaseIterable, Identifiable {
    case arcade = "Arcade", adaptive = "Adaptive", therapy = "Therapy", senior = "Senior"
    var id: String { rawValue }
    var explanation: String {
        switch self {
        case .arcade: return "Earn points for correct actions and completed missions."
        case .adaptive: return "Practice at your own pace with adjustable visual guidance."
        case .therapy: return "Structured practice with descriptive, in-memory session results."
        case .senior: return "Comfortable pacing, large prompts and optional guidance."
        }
    }
}
enum Activity: String, CaseIterable, Identifiable {
    case discovery = "Key Discovery", navigator = "Vector Navigator", sequence = "Code Breaker", music = "Musical Signals", words = "Word Recovery", typing = "Typing Academy"
    var id: String { rawValue }
    var detail: String {
        switch self {
        case .discovery: return "Find the requested key to activate a station."
        case .navigator: return "Use arrow keys to guide the ship to each beacon."
        case .sequence: return "Enter the displayed code one key at a time."
        case .music: return "Play notes and complete simple melodies."
        case .words: return "Recover words from lost transmissions."
        case .typing: return "Copy exact text with accuracy, then build speed."
        }
    }
}
enum KeyGroup: String, CaseIterable, Identifiable {
    case starter = "F, J, Space", home = "Home row", left = "Left-side letters", right = "Right-side letters", letters = "All letters", numbers = "Numbers"
    var id: String { rawValue }
    var keys: [String] {
        switch self {
        case .starter: return ["F", "J", "SPACE"]
        case .home: return "ASDFGHJKL".map(String.init)
        case .left: return "QWERTASDFGZXCVB".map(String.init)
        case .right: return "YUIOPHJKLNM".map(String.init)
        case .letters: return "ABCDEFGHIJKLMNOPQRSTUVWXYZ".map(String.init)
        case .numbers: return "1234567890".map(String.init)
        }
    }
}
struct PracticeSettings: Equatable {
    var experience: Experience = .adaptive
    var activity: Activity = .discovery
    var group: KeyGroup = .starter
    var showHints = true
    var largeText = false
    var rounds = 12
    var reading: ReadingBand = .words
    var lesson = 0
    var practiceKeys: [String] = []
    var theme: AcademyTheme = .fleet
    var challenge: ChallengeBand = .standard
    var variation: UInt64 = 0
    static func defaults(for mode: Experience) -> PracticeSettings {
        var s = PracticeSettings(); s.experience = mode
        s.showHints = mode != .arcade
        s.largeText = mode == .senior
        s.group = mode == .arcade ? .letters : .starter
        return s
    }
}
struct GridPoint: Hashable { var x: Int; var y: Int }
struct KeyResult: Identifiable, Equatable, Codable {
    let key: String
    var presented = 0
    var correctFirst = 0
    var completed = 0
    var errors = 0
    var responseSeconds = 0.0
    var id: String { key }
    var accuracy: Double? { presented > 0 ? Double(correctFirst) / Double(presented) : nil }
}
struct SessionStats: Equatable {
    var keys: [String:KeyResult] = [:]
    var wrongKeys = 0
    var score = 0
    var streak = 0
    var bestStreak = 0
    var completedMissions = 0
    var moves = 0
    var blocked = 0
    var shortestMoves = 0
    var activeSeconds = 0.0
    var presented: Int { keys.values.reduce(0) { $0 + $1.presented } }
    var completed: Int { keys.values.reduce(0) { $0 + $1.completed } }
    var correctFirst: Int { keys.values.reduce(0) { $0 + $1.correctFirst } }
    var accuracy: Double? { presented > 0 ? Double(correctFirst)/Double(presented) : nil }
    var typingWPM: Double? { activeSeconds >= 10 && completed >= 10 ? Double(completed) / 5 / (activeSeconds / 60) : nil }
    var meanCompletion: Double? { completed > 0 ? keys.values.reduce(0.0){$0+$1.responseSeconds}/Double(completed) : nil }
}
struct KeysEngine {
    private(set) var settings = PracticeSettings()
    private(set) var stats = SessionStats()
    private(set) var running = false
    private(set) var finished = false
    private(set) var paused = false
    private(set) var prompt = ""
    private(set) var sequence: [String] = []
    private(set) var sequenceIndex = 0
    private(set) var ship = GridPoint(x:2,y:2)
    private(set) var beacon = GridPoint(x:4,y:0)
    private(set) var feedback = "Ready"
    private var deck: [String] = []
    private(set) var phrase = ""
    private var phrases: [String] = []
    private var puzzles: [WordPuzzle] = []
    private(set) var wordPuzzle: WordPuzzle?
    private(set) var obstacles: Set<GridPoint> = []
    private var route: [GridPoint] = Self.beacons
    private(set) var songTitle = ""
    private var songTitles: [String] = []
    private(set) var targets: [String] = []
    private var cursor = 0
    private var attempted = false
    private var shownAt = 0.0
    private var beganAt = 0.0
    private var pausedAt = 0.0
    private var totalPaused = 0.0
    private var promptPaused = 0.0
    static let beacons = [GridPoint(x:4,y:0),GridPoint(x:0,y:0),GridPoint(x:0,y:4),GridPoint(x:4,y:4),GridPoint(x:2,y:1),GridPoint(x:1,y:3)]
    var missionTotal: Int { settings.activity == .navigator ? route.count : phrases.isEmpty ? settings.rounds : phrases.count }
    var progress: Double { Double(stats.completedMissions)/Double(max(1,missionTotal)) }
    mutating func start(_ setup: PracticeSettings, now: Double) {
        self = KeysEngine(); settings = setup; settings.rounds = max(1,min(48,setup.rounds)); running = true; beganAt = now
        // Seed zero preserves the repeatable original test fixtures. Varied practice uses a fresh seed; never compare it as a standardized assessment.
        let keys = setup.practiceKeys.isEmpty ? setup.group.keys : setup.practiceKeys
        if setup.activity == .music { phrases = AcademyContent.melodies }
        if setup.activity == .words { phrases = AcademyContent.words(setup.reading) }
        if setup.activity == .typing { phrases = AcademyContent.typing(setup.lesson, reading:setup.reading) }
        var rng = AcademyRandom(seed:setup.variation)
        if setup.variation != 0 {
            if setup.activity == .music {
                let songs = AcademyContent.songbook.shuffled(using:&rng).prefix(setup.challenge == .gentle ? 2 : 3)
                phrases = songs.map(\.notes); songTitles = songs.map(\.name)
            } else if setup.activity == .words {
                let pool = AcademyContent.puzzles(setup.reading,theme:setup.theme).shuffled(using:&rng)
                puzzles = Array(pool.prefix(setup.challenge == .gentle ? 4 : 6))
                phrases = puzzles.map(\.answer)
            } else if setup.activity == .typing {
                phrases = Array(AcademyContent.variedTyping(setup.lesson,reading:setup.reading,theme:setup.theme).shuffled(using:&rng).prefix(3))
            } else if setup.activity == .navigator {
                let cells = (0..<25).map { GridPoint(x:$0%5,y:$0/5) }.filter{$0 != ship}.shuffled(using:&rng)
                route = Array(cells.prefix(6))
                if setup.challenge != .gentle {
                    for cell in cells.dropFirst(6).prefix(setup.challenge == .advanced ? 6 : 3) {
                        var candidate = obstacles; candidate.insert(cell)
                        let path = [ship] + route
                        if zip(path,path.dropFirst()).allSatisfy({Self.distance($0.0,$0.1,blocked:candidate) != nil}) {
                            obstacles = candidate
                        }
                    }
                }
            }
            while deck.count < settings.rounds*4 { deck += keys.shuffled(using:&rng) }
        } else {
            deck = (0..<(settings.rounds*4)).map { keys[$0 % keys.count] }
        }
        if settings.activity == .navigator { startBeacon() }
        else { nextMission(now:now) }
    }
    private mutating func startBeacon() {
        beacon = route[stats.completedMissions % route.count]
        stats.shortestMoves += Self.distance(ship,beacon,blocked:obstacles) ?? 0
        feedback = "Reach the highlighted beacon."
    }
    private mutating func nextMission(now: Double) {
        if !phrases.isEmpty {
            phrase = phrases[stats.completedMissions]
            wordPuzzle = puzzles.isEmpty ? nil : puzzles[stats.completedMissions]
            songTitle = songTitles.isEmpty ? "" : songTitles[stats.completedMissions]
            sequence = phrase.map { $0 == " " ? "SPACE" : String($0) }
            sequenceIndex = 0; prompt = sequence[0]
        } else if settings.activity == .sequence {
            let length = settings.variation == 0 ? min(4,2+stats.completedMissions/4) : min(settings.challenge == .advanced ? 6 : settings.challenge == .gentle ? 3 : 4,2+stats.completedMissions/3)
            sequence = (0..<length).map { deck[(cursor+$0)%deck.count] }; cursor += length; sequenceIndex = 0
            prompt = sequence[0]
        } else { prompt = deck[cursor%deck.count]; cursor += 1 }
        present(now:now)
    }
    private mutating func present(now: Double) {
        attempted = false; shownAt = now; promptPaused = 0
        let pool = Array(Set(settings.group.keys)).sorted().filter{$0 != prompt}
        if settings.variation != 0 && settings.activity == .discovery {
            var rng = AcademyRandom(seed:settings.variation &+ UInt64(stats.presented))
            targets = ([prompt] + pool.shuffled(using:&rng).prefix(settings.challenge == .gentle ? 1 : 3)).shuffled(using:&rng)
        }
        var record = stats.keys[prompt] ?? KeyResult(key:prompt); record.presented += 1; stats.keys[prompt] = record
        feedback = "Find the requested key."
    }
    mutating func handle(_ key: String, now: Double) {
        guard running && !paused else { return }
        if settings.activity == .navigator { navigate(key,now:now); return }
        guard !prompt.isEmpty else { return }
        var record = stats.keys[prompt] ?? KeyResult(key:prompt)
        if key != prompt {
            attempted = true; record.errors += 1; stats.wrongKeys += 1; stats.streak = 0
            feedback = "Try again. Find \(prompt)."; stats.keys[prompt] = record; return
        }
        if !attempted { record.correctFirst += 1; stats.streak += 1; stats.bestStreak = max(stats.bestStreak,stats.streak) }
        record.completed += 1; record.responseSeconds += max(0,now-shownAt-promptPaused); stats.keys[prompt] = record
        stats.score += attempted ? 5 : 10 + min(20,stats.streak/3*2)
        if (settings.activity == .sequence || !phrases.isEmpty) && sequenceIndex+1 < sequence.count {
            sequenceIndex += 1; prompt = sequence[sequenceIndex]; present(now:now); feedback = "Good. Next key."; return
        }
        stats.completedMissions += 1
        if stats.completedMissions >= missionTotal { end(now:now,complete:true) }
        else { nextMission(now:now); feedback = "Station activated. Next mission!" }
    }
    private mutating func navigate(_ key: String, now: Double) {
        var next = ship
        switch key { case "LEFT": next.x -= 1; case "RIGHT": next.x += 1; case "UP": next.y -= 1; case "DOWN": next.y += 1; default: return }
        guard (0...4).contains(next.x), (0...4).contains(next.y) else { stats.blocked += 1; feedback = "Boundary reached. Try another direction."; return }
        guard !obstacles.contains(next) else { stats.blocked += 1; feedback = "Path blocked. Steer around the obstacle."; return }
        ship = next; stats.moves += 1
        if ship == beacon {
            stats.completedMissions += 1; stats.score += 50
            if stats.completedMissions >= missionTotal { end(now:now,complete:true) }
            else { startBeacon(); feedback = "Beacon reached. Find the next one." }
        } else { feedback = "Keep moving toward the beacon." }
    }
    static func distance(_ from:GridPoint,_ to:GridPoint,blocked:Set<GridPoint>) -> Int? {
        var seen:Set<GridPoint> = [from]
        var queue = [(from,0)]
        var head = 0
        while head < queue.count {
            let (p,d) = queue[head]; head += 1
            if p == to { return d }
            for q in [GridPoint(x:p.x-1,y:p.y),GridPoint(x:p.x+1,y:p.y),GridPoint(x:p.x,y:p.y-1),GridPoint(x:p.x,y:p.y+1)] {
                if (0...4).contains(q.x) && (0...4).contains(q.y) && !blocked.contains(q) && seen.insert(q).inserted { queue.append((q,d+1)) }
            }
        }
        return nil
    }
    mutating func togglePause(now: Double) {
        guard running else { return }
        if paused { let interval = max(0,now-pausedAt); totalPaused += interval; promptPaused += interval; paused = false; feedback = "Resumed." }
        else { paused = true; pausedAt = now; feedback = "Paused. Resume when ready." }
    }
    mutating func end(now: Double,complete: Bool = false) {
        guard running else { return }
        let pending = paused ? max(0,now-pausedAt) : 0
        stats.activeSeconds = max(0,now-beganAt-totalPaused-pending)
        running = false; paused = false; finished = true; feedback = complete ? "Mission complete!" : "Practice ended."
    }
}


// Local-only, voluntary personalization. These are task preferences, not
// diagnoses, intelligence scores or predictions of a player's potential.
enum AgeBand: String, Codable, CaseIterable, Identifiable {
    case unspecified = "Not specified", child = "Child", teen = "Teen", adult = "Adult", senior = "Senior"
    var id: String { rawValue }
}
enum ReadingBand: String, Codable, CaseIterable, Identifiable {
    case letters = "Letters / early reader", words = "Everyday words", advanced = "Advanced vocabulary"
    var id: String { rawValue }
}
enum ChallengeBand: String, Codable, CaseIterable, Identifiable {
    case gentle = "Gentle", standard = "Standard", advanced = "Advanced"
    var id: String { rawValue }
}
struct AcademyRecord: Codable, Equatable {
    var date: Date
    var level: Int
    var activity: String
    var accuracy: Double?
    var wpm: Double?
    var completed: Bool
}
struct AcademyPlayer: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var age: AgeBand = .unspecified
    var theme: AcademyTheme? = nil
    var reading: ReadingBand = .words
    var challenge: ChallengeBand = .standard
    var hints = true
    var largeText = false
    var sound = true
    var adaptive = true
    var goalWPM = 40
    var unlocked = 1
    var records: [AcademyRecord] = []
    var keys: [String:KeyResult] = [:]

    var effectiveTheme: AcademyTheme { theme ?? (age == .child ? .junior : age == .teen ? .arcade : age == .senior ? .classic : .fleet) }
    var expeditionCount: Int { records.filter(\.completed).count }
    var bestWPM: Double? { records.compactMap(\.wpm).max() }
    mutating func record(_ game: KeysEngine, level: Int, adventure: Bool) {
        let complete = game.stats.completedMissions == game.missionTotal
        let speed = game.settings.activity == .typing && complete ? game.stats.typingWPM : nil
        records.append(.init(date:Date(),level:level,activity:game.settings.activity.rawValue,
            accuracy:game.stats.accuracy,wpm:speed,completed:complete))
        if records.count > 500 { records.removeFirst(records.count-500) }
        // Aggregate prompted-key practice, not arbitrary text or global key events.
        for (key,r) in game.stats.keys {
            var old = keys[key] ?? KeyResult(key:key)
            old.presented += r.presented; old.correctFirst += r.correctFirst
            old.completed += r.completed; old.errors += r.errors; old.responseSeconds += r.responseSeconds
            keys[key] = old
        }
        // Completion, not speed, gates progression. Retrying remains available.
        if adventure && complete && level == unlocked { unlocked = min(AcademyLevel.all.count,unlocked+1) }
    }
    func prioritized(_ group: KeyGroup) -> [String] {
        guard adaptive else { return [] }
        let base = group.keys
        // Preserve coverage; add extra practice for keys with repeated observed errors.
        let extra = base.filter { key in
            guard let r = keys[key], r.presented >= 3, let a = r.accuracy else { return false }
            return a < 0.8
        }.sorted { (keys[$0]?.accuracy ?? 1) < (keys[$1]?.accuracy ?? 1) }
        return base + extra + extra
    }
}
struct AcademyLevel: Identifiable {
    let id: Int
    let name: String
    let detail: String
    let activity: Activity
    let group: KeyGroup
    let lesson: Int
    static let all: [AcademyLevel] = [
        .init(id:1,name:"Power Up",detail:"Find F, J and Space.",activity:.discovery,group:.starter,lesson:0),
        .init(id:2,name:"Keyboard Explorer",detail:"Find keys on the home row.",activity:.discovery,group:.home,lesson:0),
        .init(id:3,name:"Escape the Hangar",detail:"Navigate six beacons with arrows.",activity:.navigator,group:.starter,lesson:0),
        .init(id:4,name:"Launch Sequence",detail:"Enter short access codes.",activity:.sequence,group:.home,lesson:0),
        .init(id:5,name:"Musical Signals",detail:"Play three familiar melodies.",activity:.music,group:.home,lesson:0),
        .init(id:6,name:"Word Recovery",detail:"Restore lost words.",activity:.words,group:.letters,lesson:0),
        .init(id:7,name:"Home Row Academy",detail:"Practice touch-typing patterns.",activity:.typing,group:.home,lesson:0),
        .init(id:8,name:"Communications",detail:"Type words and short phrases.",activity:.typing,group:.letters,lesson:1),
        .init(id:9,name:"Mission Reports",detail:"Use capital letters and punctuation.",activity:.typing,group:.letters,lesson:2),
        .init(id:10,name:"Fleet Commander",detail:"Practice sustained accurate typing.",activity:.typing,group:.letters,lesson:3)
    ]
}
enum AcademyContent {
    // Traditional public-domain melodies; A S D F G H J K map to C D E F G A B C.
    static let melodies = ["DSASS DDD SSS DGG".replacingOccurrences(of:" ",with:""),
                           "AAGGHHGFFDDS SA".replacingOccurrences(of:" ",with:""),
                           "DDFGGFDSAASD DSS".replacingOccurrences(of:" ",with:"")]
    static func words(_ reading: ReadingBand) -> [String] {
        switch reading {
        case .letters: return ["CAT","SUN","MAP","DOG","SKY","JET"]
        case .words: return ["ORBIT","COMET","SIGNAL","PLANET","ROCKET","BEACON"]
        case .advanced: return ["TRAJECTORY","TELEMETRY","NAVIGATION","CONSTELLATION","ATMOSPHERE","PROPULSION"]
        }
    }
    static func typing(_ lesson: Int, reading: ReadingBand) -> [String] {
        switch lesson {
        case 0: return ["asdf jkl; asdf jkl;", "fj fj dk dk sl sl a; a;", "sad lad fall ask flask"]
        case 1: return words(reading).map{$0.lowercased() + " " + $0.lowercased()}
        case 2: return ["Launch at 9:00.", "The signal is clear.", "Ready, set, go!"]
        default: return ["The ship has reached its destination. Send a report to Fleet Command.",
                         "Our next mission is to explore a distant planet. Check the map and prepare the crew.",
                         "Accuracy comes first. With steady practice, typing becomes easier and more natural."]
        }
    }
}


enum AcademyTheme: String, CaseIterable, Codable, Identifiable {
    case junior = "Junior Explorer", arcade = "Neon Arcade", fleet = "Fleet Command", classic = "Classic Explorer"
    var id:String { rawValue }
    var title:String {
        switch self { case .junior:return "ROBOT RESCUE"; case .arcade:return "NEON FRONTIER"; case .fleet:return "VECTOR FLEET"; case .classic:return "EXPLORER'S LOG" }
    }
    var objective:String {
        switch self { case .junior:return "Help your robot collect star power."; case .arcade:return "Charge the reactor and build your combo."; case .fleet:return "Restore the ship's systems."; case .classic:return "Restore power to the research station." }
    }
    var symbol:String {
        switch self {case .junior:return "star.fill"; case .arcade:return "bolt.fill"; case .fleet:return "antenna.radiowaves.left.and.right"; case .classic:return "sun.max"}
    }
}
struct AcademyRandom: RandomNumberGenerator {
    var seed:UInt64
    mutating func next()->UInt64 {
        seed = seed &+ 0x9E3779B97F4A7C15
        var z = seed
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
struct WordPuzzle {
    let clue:String
    let display:String
    let answer:String
}
extension AcademyContent {
    static let songbook:[(name:String,notes:String)] = [
        ("Mary Had a Little Lamb","DSASDDDSSSDGGDSASDDDDSSDSA"),
        ("Twinkle, Twinkle, Little Star","AAGGHHGFFDDSSA" + "GGFFDDSGGFFDDSAAGGHHGFFDDSSA".replacingOccurrences(of:" ",with:"")),
        ("Ode to Joy","DDFGGFDSAASD DSS".replacingOccurrences(of:" ",with:"") + "DDFGGFDSAASDSAA"),
        ("Fleet Signal (original)","AFGHGFAASDGFSA"),
        ("Star Waltz (original)","ADGADGSHFSHFA"),
        ("Beacon Echo (original)","AASSDDGGDDSSAA")
    ]
    static func puzzles(_ reading:ReadingBand,theme:AcademyTheme)->[WordPuzzle] {
        let easy:[(String,String)] = [("A pet that purrs","CAT"),("Bright in the daytime sky","SUN"),("Shows you where to go","MAP"),("A pet that barks","DOG"),("Above your head outdoors","SKY"),("A fast aircraft","JET"),("You wear it on your head","HAT"),("Water that falls from clouds","RAIN"),("A place to sleep","BED"),("A small green plant","LEAF"),("A bright point in the night sky","STAR"),("A place to keep things","BOX")]
        let regular:[(String,String)] = [("The path around a planet","ORBIT"),("Icy object with a tail","COMET"),("A transmitted message","SIGNAL"),("Earth is one","PLANET"),("Vehicle launched into space","ROCKET"),("A guiding light","BEACON"),("A place to land","HANGAR"),("A tool to view distant objects","TELESCOPE"),("The force that pulls things down","GRAVITY"),("An energy source for a vehicle","FUEL"),("A natural object orbiting Earth","MOON"),("A protective covering","SHIELD")]
        let advanced:[(String,String)] = [("Path of a moving object","TRAJECTORY"),("Measurements sent from a distance","TELEMETRY"),("Determining position and direction","NAVIGATION"),("A named pattern of stars","CONSTELLATION"),("Gases surrounding a planet","ATMOSPHERE"),("Force that moves a spacecraft","PROPULSION"),("A precise adjustment of an instrument","CALIBRATION"),("The transfer of heat through empty space","RADIATION"),("Equipment that repeats radio signals","REPEATER"),("A device that changes energy into a signal","TRANSDUCER")]
        let list = reading == .letters ? easy : reading == .words ? regular : advanced
        return list.enumerated().map { i,item in
            let chars = Array(item.1)
            if i%3 == 0 {
                let pos = min(chars.count-1,1+i%max(1,chars.count-1))
                var mask = chars.map(String.init); mask[pos] = "_"
                return WordPuzzle(clue:item.0 + " — missing letter",display:mask.joined(separator:" "),answer:String(chars[pos]))
            }
            if i%3 == 1 && reading != .letters {
                return WordPuzzle(clue:item.0 + " — unscramble",display:String(chars.reversed()),answer:item.1)
            }
            return WordPuzzle(clue:item.0,display:reading == .letters ? item.1 : String(repeating:"_ ",count:chars.count),answer:item.1)
        }
    }
    static func variedTyping(_ lesson:Int,reading:ReadingBand,theme:AcademyTheme)->[String] {
        if lesson == 0 { return typing(0,reading:reading) + ["asdf ;lkj asdf ;lkj", "fall lads ask dad", "a sad lad asks dad", "jkl; fdsa jkl; fdsa"] }
        if lesson == 1 { return words(reading).map{$0.lowercased()} + puzzles(reading,theme:theme).filter{$0.answer.count>1}.map{$0.answer.lowercased()} }
        if reading == .letters {
            return ["The cat is on the mat.","Look at the bright star.","We can fly to the moon.","I see a red ship.","A little robot says hello.","Can you find the sun?"]
        }
        if theme == .junior {return ["Our robot found a new planet.","Help the crew find the lost star.","The little ship needs fuel.","We made a map of the moon.","The team is ready to fly.","Send a message to our robot friend."]}
        if theme == .classic {return ["The weather is clear, and the garden is ready for planting.","Please send the report before the next meeting.","The research team recorded the results of the expedition.","A map and a compass are useful tools for exploring.","We will meet at the station at 10:30.","The next train arrives shortly. Check the schedule."]}
        return typing(lesson,reading:reading) + ["The crew has repaired the antenna and restored communications.","Check the fuel level before departure.","At 08:30, the station will transmit a new set of coordinates.","Our sensors detected a signal beyond the asteroid belt.","The landing team is ready. Confirm the navigation plan.","The stars were bright as the ship crossed the quiet frontier."]
    }
}


// Arcade campaign is independent of the untimed teaching curriculum.
// All simulation time is supplied by the caller, so pause/focus loss cannot
// silently consume lives. Targets are always derived from playable key sets.
enum ArcadeMechanic: String, CaseIterable {
    case intercept = "Intercept", navigate = "Navigate", code = "Unlock", word = "Word storm", music = "Signal echo", typing = "Transmission"
}
struct ArcadeStage {
    let name:String
    let mechanic:ArcadeMechanic
    let keys:String
    let quota:Int
    static let all:[ArcadeStage] = [
        .init(name:"First contact",mechanic:.intercept,keys:"FJ",quota:6),
        .init(name:"Cargo rescue",mechanic:.navigate,keys:"",quota:4),
        .init(name:"Security gate",mechanic:.code,keys:"ASDFJKL",quota:4),
        .init(name:"Meteor shower",mechanic:.intercept,keys:"ASDFGHJKL",quota:10),
        .init(name:"Distress signal",mechanic:.music,keys:"ASDFGHJK",quota:3),
        .init(name:"Word storm",mechanic:.word,keys:"",quota:5),
        .init(name:"Asteroid belt",mechanic:.navigate,keys:"",quota:6),
        .init(name:"Reactor breach",mechanic:.code,keys:"QWERTYUIOP",quota:5),
        .init(name:"Outer rim",mechanic:.intercept,keys:"ABCDEFGHIJKLMNOPQRSTUVWXYZ",quota:12),
        .init(name:"Signal relay",mechanic:.music,keys:"ASDFGHJK",quota:4),
        .init(name:"Cargo manifest",mechanic:.typing,keys:"",quota:3),
        .init(name:"Numeric blockade",mechanic:.intercept,keys:"1234567890",quota:12),
        .init(name:"Deep space",mechanic:.navigate,keys:"",quota:8),
        .init(name:"Cipher vault",mechanic:.code,keys:"ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789",quota:6),
        .init(name:"Comet swarm",mechanic:.word,keys:"",quota:8),
        .init(name:"Emergency dispatch",mechanic:.typing,keys:"",quota:4),
        .init(name:"Final approach",mechanic:.intercept,keys:"ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789",quota:16),
        .init(name:"Last transmission",mechanic:.typing,keys:"",quota:5)
    ]
}
struct ArcadeTarget:Identifiable {
    let id:Int
    let text:String
    var entered = 0
    var x:Double
    var y:Double = 0
    var next:String { String(Array(text)[min(entered,text.count-1)]) }
}
struct KeysArcade {
    var stageIndex = 0
    var score = 0
    var lives = 3
    var streak = 0
    var cleared = 0
    var targets:[ArcadeTarget] = []
    var ship = GridPoint(x:2,y:2)
    var cargo = GridPoint(x:4,y:0)
    var rocks:Set<GridPoint> = []
    var paused = false
    var over = false
    var stageClear = false
    var elapsed = 0.0
    var feedback = "Ready"
    var lastHitX = 0.5
    var lastHitY = 0.5
    var hitSerial = 0
    var presses = 0
    var correct = 0
    private var spawnClock = 0.0
    private var serial = 0
    private var rng = AcademyRandom(seed:1)
    private var selected:Int?
    var stage:ArcadeStage { ArcadeStage.all[stageIndex % ArcadeStage.all.count] }
    var wave:Int { stageIndex / ArcadeStage.all.count + 1 }
    var speed:Double { min(0.25,0.055 + Double(stageIndex)*0.005) }
    var nextKey:String? { targets.first(where:{$0.id == selected})?.next ?? targets.first?.next }
    var reading:ReadingBand = .words
    var difficulty:ChallengeBand = .standard
    var gentle:Bool { difficulty == .gentle }
    mutating func start(seed:UInt64,reading:ReadingBand = .words,difficulty:ChallengeBand = .standard) {
        self = KeysArcade(); rng = AcademyRandom(seed:seed); self.reading = reading; self.difficulty = difficulty
        prepare()
    }
    mutating func prepare() {
        targets = []; cleared = 0; stageClear = false; selected = nil; spawnClock = 0; elapsed = 0; ship = GridPoint(x:2,y:2); rocks = []
        feedback = stage.name
        if stage.mechanic == .navigate { nextCargo() } else { spawn() }
    }
    mutating func advance() {
        guard stageClear && !over else { return }
        stageIndex += 1; prepare()
    }
    private mutating func nextCargo() {
        let cells = (0..<25).map{GridPoint(x:$0%5,y:$0/5)}.filter{$0 != ship}.shuffled(using:&rng)
        cargo = cells[0]; rocks = []
        if !gentle {
            for p in cells.dropFirst().prefix(min(7,2+stageIndex/3)) {
                var candidate = rocks; candidate.insert(p)
                if KeysEngine.distance(ship,cargo,blocked:candidate) != nil { rocks = candidate }
            }
        }
    }
    private mutating func spawn() {
        let keyPool = Array(stage.keys)
        let text:String
        switch stage.mechanic {
        case .intercept: text = String(keyPool[Int(rng.next()%UInt64(keyPool.count))])
        case .code:
            text = String((0..<(gentle ? 2 : min(6,3+stageIndex/5))).map{_ in keyPool[Int(rng.next()%UInt64(keyPool.count))]})
        case .word:
            let pool = AcademyContent.words(reading); text = pool[Int(rng.next()%UInt64(pool.count))]
        case .music:
            let pool = AcademyContent.songbook; let notes = pool[Int(rng.next()%UInt64(pool.count))].notes
            let count = min(notes.count,gentle ? 4 : 6+stageIndex/4)
            let offset = Int(rng.next()%UInt64(notes.count-count+1))
            text = String(notes.dropFirst(offset).prefix(count))
        case .typing:
            let pool = AcademyContent.variedTyping(stageIndex < 15 ? 1 : 2,reading:reading,theme:.fleet)
            text = pool[Int(rng.next()%UInt64(pool.count))]
        case .navigate:return
        }
        let x = Double(rng.next()%700)/1000+0.15
        targets.append(ArcadeTarget(id:serial,text:text,x:x,y:0.08)); serial += 1
    }
    mutating func tick(_ delta:Double) {
        guard !paused && !over && !stageClear else { return }
        let dt = max(0,min(0.1,delta)); elapsed += dt
        guard !gentle && (stage.mechanic == .intercept || stage.mechanic == .word) else { return }
        for i in targets.indices { targets[i].y += dt*speed*(stage.mechanic == .word ? 0.65 : 1) }
        let missed = targets.filter{$0.y >= 0.92}.map(\.id)
        if !missed.isEmpty {
            targets.removeAll{missed.contains($0.id)}
            if let id = selected, missed.contains(id) { selected = nil }
            lives = max(0,lives-missed.count); streak = 0; feedback = "Shield hit!"
            if lives == 0 { over = true; return }
        }
        spawnClock += dt
        if cleared+targets.count < stage.quota && targets.count < 3 && (targets.isEmpty || spawnClock > max(1.2,3.5-Double(stageIndex)*0.08)) {
            spawn(); spawnClock = 0
        }
    }
    mutating func handle(_ raw:String) {
        guard !paused && !over && !stageClear else { return }
        if stage.mechanic == .navigate {
            var next = ship
            switch raw {case "UP":next.y -= 1;case "DOWN":next.y += 1;case "LEFT":next.x -= 1;case "RIGHT":next.x += 1;default:return}
            guard (0...4).contains(next.x),(0...4).contains(next.y),!rocks.contains(next) else { feedback = "Route blocked";return }
            ship = next
            if ship == cargo { score += 100; cleared += 1; feedback = "Cargo rescued"; if cleared < stage.quota {nextCargo()} }
            checkClear();return
        }
        let key = raw == "SPACE" ? " " : stage.mechanic == .typing ? raw : raw.uppercased()
        presses += 1
        let index = selected.flatMap{id in targets.firstIndex{$0.id == id}} ?? targets.indices.filter{targets[$0].next == key}.max{targets[$0].y < targets[$1].y}
        guard let i = index, targets[i].next == key else { streak = 0; feedback = "Try another key";return }
        correct += 1; streak += 1; score += 10 + min(20,streak/3*2)
        targets[i].entered += 1
        if targets[i].entered >= targets[i].text.count {
            lastHitX = targets[i].x; lastHitY = targets[i].y; hitSerial += 1
            targets.remove(at:i); selected = nil; cleared += 1; score += 50; feedback = "Target cleared!"
            if cleared < stage.quota && targets.isEmpty {spawn();spawnClock = 0}
        } else { selected = targets[i].id; feedback = "Keep going" }
        checkClear()
    }
    private mutating func checkClear() {
        if cleared >= stage.quota { stageClear = true; targets = []; selected = nil; score += 200; feedback = "Level complete!" }
    }
}
