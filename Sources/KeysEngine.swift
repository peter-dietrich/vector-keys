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
    static func defaults(for mode: Experience) -> PracticeSettings {
        var s = PracticeSettings(); s.experience = mode
        s.showHints = mode != .arcade
        s.largeText = mode == .senior
        s.group = mode == .arcade ? .letters : .starter
        return s
    }
}
struct GridPoint: Equatable { var x: Int; var y: Int }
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
    private var cursor = 0
    private var attempted = false
    private var shownAt = 0.0
    private var beganAt = 0.0
    private var pausedAt = 0.0
    private var totalPaused = 0.0
    private var promptPaused = 0.0
    static let beacons = [GridPoint(x:4,y:0),GridPoint(x:0,y:0),GridPoint(x:0,y:4),GridPoint(x:4,y:4),GridPoint(x:2,y:1),GridPoint(x:1,y:3)]
    var missionTotal: Int { settings.activity == .navigator ? Self.beacons.count : phrases.isEmpty ? settings.rounds : phrases.count }
    var progress: Double { Double(stats.completedMissions)/Double(max(1,missionTotal)) }
    mutating func start(_ setup: PracticeSettings, now: Double) {
        self = KeysEngine(); settings = setup; settings.rounds = max(1,min(48,setup.rounds)); running = true; beganAt = now
        // Balanced deterministic cycle, no random difficulty changes. Not a validated measurement protocol.
        let keys = setup.practiceKeys.isEmpty ? setup.group.keys : setup.practiceKeys
        if setup.activity == .music { phrases = AcademyContent.melodies }
        if setup.activity == .words { phrases = AcademyContent.words(setup.reading) }
        if setup.activity == .typing { phrases = AcademyContent.typing(setup.lesson, reading:setup.reading) }
        deck = (0..<(settings.rounds*4)).map { keys[$0 % keys.count] }
        if settings.activity == .navigator { startBeacon() }
        else { nextMission(now:now) }
    }
    private mutating func startBeacon() {
        beacon = Self.beacons[stats.completedMissions % Self.beacons.count]
        stats.shortestMoves += abs(beacon.x-ship.x)+abs(beacon.y-ship.y)
        feedback = "Reach the highlighted beacon."
    }
    private mutating func nextMission(now: Double) {
        if !phrases.isEmpty {
            phrase = phrases[stats.completedMissions]
            sequence = phrase.map { $0 == " " ? "SPACE" : String($0) }
            sequenceIndex = 0; prompt = sequence[0]
        } else if settings.activity == .sequence {
            let length = min(4,2+stats.completedMissions/4)
            sequence = (0..<length).map { deck[(cursor+$0)%deck.count] }; cursor += length; sequenceIndex = 0
            prompt = sequence[0]
        } else { prompt = deck[cursor%deck.count]; cursor += 1 }
        present(now:now)
    }
    private mutating func present(now: Double) {
        attempted = false; shownAt = now; promptPaused = 0
        var record = stats.keys[prompt] ?? KeyResult(key:prompt); record.presented += 1; stats.keys[prompt] = record
        feedback = "Find the requested key."
    }
    mutating func handle(_ key: String, now: Double) {
        guard running && !paused else { return }
        if settings.activity == .navigator { navigate(key,now:now); return }
        guard !prompt.isEmpty else { return }
        var record = stats.keys[prompt] ?? KeyResult(key:prompt)
        if key != prompt {
            attempted = true; record.errors += 1; stats.wrongKeys += 1
            feedback = "Try again. Find \(prompt)."; stats.keys[prompt] = record; return
        }
        if !attempted { record.correctFirst += 1 }
        record.completed += 1; record.responseSeconds += max(0,now-shownAt-promptPaused); stats.keys[prompt] = record
        stats.score += attempted ? 5 : 10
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
        ship = next; stats.moves += 1
        if ship == beacon {
            stats.completedMissions += 1; stats.score += 50
            if stats.completedMissions >= missionTotal { end(now:now,complete:true) }
            else { startBeacon(); feedback = "Beacon reached. Find the next one." }
        } else { feedback = "Keep moving toward the beacon." }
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
