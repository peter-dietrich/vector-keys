import SwiftUI
import AppKit
import AVFoundation

@main struct VectorKeysApp: App {
    var body: some Scene {
        WindowGroup("Vector Keys") { KeysWindow().frame(minWidth:860,minHeight:670).preferredColorScheme(.dark) }
            .defaultSize(width:1080,height:800)
    }
}
private struct KeyCapture: NSViewRepresentable {
    var enabled: Bool
    var exactText: Bool
    var receive: (String) -> Void
    final class Coordinator {
        var enabled = false
        var exactText = false
        var receive: (String)->Void = {_ in}
        weak var view: NSView?
        var monitor: Any?
        func stop() { if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil } }
        deinit { stop() }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame:.zero)
        let c = context.coordinator
        c.view = view
        c.monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak c] event in
            guard let c, c.enabled, let window = c.view?.window, window.isKeyWindow, event.window === window, window.attachedSheet == nil else { return event }
            guard event.modifierFlags.intersection([.command,.control,.option]).isEmpty else { return event }
            let key: String
            switch event.keyCode {
            case 123: key = "LEFT"; case 124: key = "RIGHT"; case 125: key = "DOWN"; case 126: key = "UP"
            case 53: key = "ESCAPE"
            default:
                let value = c.exactText ? (event.characters ?? "") : (event.charactersIgnoringModifiers ?? "").uppercased()
                if value == " " { key = "SPACE" }
                else if value.count == 1, (c.exactText ? "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789;:,.!?\u{27}\u{22}-" : "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789").contains(value) { key = value }
                else { return event }
            }
            if !event.isARepeat { c.receive(key) }
            return nil
        }
        return view
    }
    func updateNSView(_ view: NSView,context: Context) {
        context.coordinator.enabled = enabled
        context.coordinator.exactText = exactText
        context.coordinator.receive = receive
    }
    static func dismantleNSView(_ view: NSView,coordinator: Coordinator) { coordinator.stop() }
}
private struct KeysWindow: View {
    @State private var setup = PracticeSettings()
    @State private var game = KeysEngine()
    @State private var showHelp = false
    @State private var players = PlayerVault.load()
    @State private var selectedID: UUID? = nil
    @State private var editing = false
    @State private var draft = AcademyPlayer(name:"")
    @State private var adventure = true
    @State private var level = 1
    @State private var guestUnlocked = 1
    @State private var recorded = false
    @State private var profileError = ""
    private var player: AcademyPlayer? { players.first{$0.id == selectedID} }
    private var currentLevel: AcademyLevel { AcademyLevel.all[max(0,min(level-1,AcademyLevel.all.count-1))] }
    private func start() {
        var next = setup
        if adventure {
            next.activity = currentLevel.activity; next.group = currentLevel.group; next.lesson = currentLevel.lesson
        }
        if let p = player {
            next.reading = p.reading
            next.showHints = p.hints; next.largeText = p.largeText
            if next.activity == .discovery || next.activity == .sequence { next.practiceKeys = p.prioritized(next.group) }
            if adventure { next.rounds = p.challenge == .gentle ? 6 : p.challenge == .advanced ? 18 : 12 }
        }
        recorded = false; game.start(next,now:now)
    }
    private func saveResult() {
        guard game.finished, !recorded else { return }
        recorded = true
        if let i = players.firstIndex(where:{$0.id == selectedID}) {
            players[i].record(game,level:level,adventure:adventure)
            persist()
        } else if adventure && game.stats.completedMissions == game.missionTotal && level == guestUnlocked {
            guestUnlocked = min(AcademyLevel.all.count,guestUnlocked+1)
        }
    }
    private func persist() {
        do { try PlayerVault.save(players); profileError = "" }
        catch { profileError = "Could not save profiles: " + error.localizedDescription }
    }
    private let aqua = Color(red:0.38,green:0.86,blue:0.89)
    private let mint = Color(red:0.48,green:0.91,blue:0.72)
    private let panel = Color(red:0.07,green:0.15,blue:0.20)
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private func receive(_ key: String) {
        if key == "ESCAPE" { game.togglePause(now:now) }
        else {
            let note = game.running && !game.paused && game.settings.activity == .music && game.prompt.uppercased() == key
            game.handle(key,now:now)
            if note && (player?.sound ?? true) { AcademyTone.shared.play(key) }
            saveResult()
        }
    }
    var body: some View {
        VStack(spacing:14) {
            HStack {
                VStack(alignment:.leading,spacing:3) {
                    Text("VECTOR KEYS").font(.system(.largeTitle,design:.monospaced).bold()).foregroundStyle(aqua)
                    Text("From your first keystroke to keyboard mastery.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if game.running {
                    Button(game.paused ? "Resume" : "Pause") { game.togglePause(now:now) }
                    Button("End session") { game.end(now:now); saveResult() }
                }
                Button("Help") { if game.running && !game.paused { game.togglePause(now:now) }; showHelp = true }
            }
            Divider()
            if game.running { playing }
            else if game.finished { results }
            else { menu }
            HStack {
                Text("FUNCITY • KEYBOARD PRACTICE").font(.caption.monospaced()).foregroundStyle(.secondary)
                Spacer()
                Text("2026.12.18b").font(.caption.monospaced()).foregroundStyle(.secondary)
            }
        }.padding(22).frame(maxWidth:.infinity,maxHeight:.infinity)
         .background(Color(red:0.035,green:0.075,blue:0.11))
         .background(KeyCapture(enabled:game.running && !showHelp,exactText:game.settings.activity == .typing,receive:receive))
         .sheet(isPresented:$showHelp) { help }
         .sheet(isPresented:$editing) { profileEditor }
    }
    private var menu: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                profilePanel
                Picker("Learning path",selection:$adventure) { Text("Adventure").tag(true); Text("Free practice").tag(false) }.pickerStyle(.segmented)
                Text("Choose your experience").font(.title2.bold())
                HStack(spacing:8) {
                    ForEach(Experience.allCases) { mode in
                        Button {
                            let activity = setup.activity
                            setup = PracticeSettings.defaults(for:mode)
                            setup.activity = activity
                        } label: {
                            Text(mode.rawValue).font(.headline).frame(maxWidth:.infinity).padding(12)
                                .background(setup.experience == mode ? aqua.opacity(0.24) : panel,in:RoundedRectangle(cornerRadius:8))
                        }.buttonStyle(.plain)
                    }
                }
                Text(setup.experience.explanation).foregroundStyle(.secondary)
                if adventure { levelMap }
                if !adventure {
                Text("Choose your mission").font(.title2.bold())
                LazyVGrid(columns:[GridItem(.adaptive(minimum:220))],spacing:10) {
                    ForEach(Activity.allCases) { activity in
                        Button { setup.activity = activity } label: {
                            VStack(alignment:.leading,spacing:8) {
                                Image(systemName:activity == .discovery ? "keyboard" : activity == .navigator ? "location.north.line" : "lock")
                                    .font(.title2).foregroundStyle(aqua)
                                Text(activity.rawValue).font(.headline)
                                Text(activity.detail).font(.caption).foregroundStyle(.secondary)
                            }.frame(maxWidth:.infinity,minHeight:95,alignment:.leading).padding(12)
                             .background(setup.activity == activity ? aqua.opacity(0.18) : panel,in:RoundedRectangle(cornerRadius:8))
                        }.buttonStyle(.plain)
                    }
                }
                }
                VStack(alignment:.leading,spacing:12) {
                    if !adventure && (setup.activity == .discovery || setup.activity == .sequence) {
                        Picker("Keyboard group",selection:$setup.group) { ForEach(KeyGroup.allCases) { Text($0.rawValue).tag($0) } }
                        Stepper("Missions: \(setup.rounds)",value:$setup.rounds,in:3...48,step:3)
                    }
                    if !adventure && setup.activity == .typing {
                        Picker("Typing lesson",selection:$setup.lesson) { Text("Home row").tag(0); Text("Words").tag(1); Text("Sentences").tag(2); Text("Reports").tag(3) }
                    }
                    if player == nil {
                        Toggle("Show keyboard guidance",isOn:$setup.showHints)
                        Toggle("Large prompts",isOn:$setup.largeText)
                    }
                    if setup.activity == .navigator { Text("Navigation uses six fixed beacons.").font(.caption).foregroundStyle(.secondary) }
                    Text("Use your physical keyboard. Untimed practice; named profiles save aggregate results locally. Guest practice saves nothing. Keyboard illustration assumes US QWERTY, while letter recognition follows the active macOS layout.").font(.caption).foregroundStyle(.secondary)
                }.padding(14).background(panel,in:RoundedRectangle(cornerRadius:10))
                Button(adventure ? "Launch level \(level)" : "Start practice") { start() }.disabled(adventure && setup.experience != .therapy && level > (player?.unlocked ?? guestUnlocked)).buttonStyle(.borderedProminent).tint(aqua).controlSize(.large)
            }
        }
    }
    private var playing: some View {
        VStack(spacing:13) {
            HStack {
                Text(game.settings.activity.rawValue).font(.title2.bold())
                Spacer(); Text("\(game.stats.completedMissions) / \(game.missionTotal) missions").monospacedDigit()
                if game.settings.experience == .arcade { Text("SCORE \(game.stats.score)").font(.headline.monospaced()).foregroundStyle(mint) }
            }
            ProgressView(value:game.progress).tint(aqua)
            if game.paused {
                VStack(spacing:15) { Text("PAUSED").font(.largeTitle.bold()); Text("Resume when ready."); Button("Resume") { game.togglePause(now:now) }.buttonStyle(.borderedProminent) }.frame(maxWidth:.infinity,maxHeight:.infinity).background(panel,in:RoundedRectangle(cornerRadius:12))
            } else if game.settings.activity == .navigator { navigator }
            else if game.settings.activity == .typing || game.settings.activity == .words || game.settings.activity == .music { academyActivity }
            else { discovery }
            Text(game.feedback).font(game.settings.largeText ? .title2 : .headline).foregroundStyle(mint).accessibilityLabel(game.feedback)
            Text("Press Escape to pause • No time limit").font(.caption).foregroundStyle(.secondary)
        }
    }
    private var profilePanel: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Picker("Player",selection:$selectedID) {
                    Text("Guest — no saved progress").tag(nil as UUID?)
                    ForEach(players) { p in Text(p.name).tag(Optional(p.id)) }
                }.onChange(of:selectedID) { _ in level = player?.unlocked ?? guestUnlocked }
                Button("New player") { draft = AcademyPlayer(name:""); editing = true }
                if let p = player { Button("Edit player") { draft = p; editing = true } }
            }
            if let p = player {
                HStack {
                    metric("Level unlocked","\(p.unlocked)/\(AcademyLevel.all.count)")
                    metric("Best practice WPM",p.bestWPM.map{String(format:"%.1f",$0)} ?? "—")
                    metric("Personal target","\(p.goalWPM) WPM")
                }
                Text("\(p.records.count) recorded sessions • \(p.age.rawValue) • \(p.reading.rawValue)").font(.caption).foregroundStyle(.secondary)
            }
            if !profileError.isEmpty { Text(profileError).foregroundStyle(.orange) }
        }.padding(14).background(panel,in:RoundedRectangle(cornerRadius:10))
    }
    private var profileEditor: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Player preferences").font(.title2.bold())
            Text("Choose a nickname. Age and learning preferences are optional; no IQ or medical information is required.").font(.caption)
            TextField("Nickname",text:$draft.name)
            Picker("Age group",selection:$draft.age) { ForEach(AgeBand.allCases){Text($0.rawValue).tag($0)} }
                .onChange(of:draft.age) { age in
                    if age == .child { draft.reading = .letters; draft.challenge = .gentle }
                    if age == .senior { draft.largeText = true }
                }
            Picker("Reading comfort",selection:$draft.reading) { ForEach(ReadingBand.allCases){Text($0.rawValue).tag($0)} }
            Picker("Challenge",selection:$draft.challenge) { ForEach(ChallengeBand.allCases){Text($0.rawValue).tag($0)} }
            Stepper("Personal typing goal: \(draft.goalWPM) WPM",value:$draft.goalWPM,in:5...150,step:5)
            Toggle("Keyboard hints",isOn:$draft.hints)
            Toggle("Large prompts",isOn:$draft.largeText)
            Toggle("Musical feedback",isOn:$draft.sound)
            Toggle("Extra practice for challenging keys",isOn:$draft.adaptive)
            Text("Settings guide practice, not clinical or cognitive assessment. Profiles are stored on this Mac without cloud sync.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Cancel"){editing = false}
                Spacer()
                Button("Save profile"){
                    draft.name = draft.name.trimmingCharacters(in:.whitespacesAndNewlines)
                    if let i = players.firstIndex(where:{$0.id == draft.id}) { players[i] = draft }
                    else { players.append(draft) }
                    selectedID = draft.id; level = draft.unlocked; persist(); editing = false
                }.buttonStyle(.borderedProminent).disabled(draft.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }
        }.padding(24).frame(width:520)
    }
    private var levelMap: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("VECTOR FLEET ACADEMY").font(.title2.bold()).foregroundStyle(aqua)
            Text("Complete a level to unlock the next. Speed is never a requirement. Therapy can select any level.").font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns:[GridItem(.adaptive(minimum:240))],spacing:8) {
                ForEach(AcademyLevel.all) { l in
                    let locked = setup.experience != .therapy && l.id > (player?.unlocked ?? guestUnlocked)
                    Button { level = l.id } label: {
                        VStack(alignment:.leading,spacing:5) {
                            HStack { Text("\(l.id) • \(l.name)").font(.headline); Spacer(); Image(systemName:locked ? "lock" : "star") }
                            Text(l.detail).font(.caption).foregroundStyle(.secondary)
                        }.padding(10).frame(maxWidth:.infinity,alignment:.leading)
                         .background(level == l.id ? aqua.opacity(0.22) : panel,in:RoundedRectangle(cornerRadius:8))
                    }.buttonStyle(.plain).disabled(locked)
                }
            }
        }
    }
    private var academyActivity: some View {
        VStack(spacing:15) {
            Text(game.settings.activity == .music ? "PLAY THE MELODY" : game.settings.activity == .words ? "RECOVER THE TRANSMISSION" : "TRANSMIT EXACT TEXT").font(.caption.monospaced()).foregroundStyle(aqua)
            let before = String(game.phrase.prefix(game.sequenceIndex))
            let remaining = String(game.phrase.dropFirst(game.sequenceIndex))
            (Text(before).foregroundColor(mint) + Text(remaining).foregroundColor(.white))
                .font(.system(size:game.settings.largeText ? 34 : 26,weight:.semibold,design:.monospaced))
                .multilineTextAlignment(.center).padding(16).frame(maxWidth:700)
            Text(game.prompt).font(.system(size:48,weight:.heavy,design:.monospaced)).foregroundStyle(mint)
            if game.settings.activity == .music {
                HStack(spacing:5) {
                    ForEach(Array("ASDFGHJK").map(String.init),id:\.self) { k in
                        VStack { Spacer(); Text(k).font(.title2.bold()); Text(AcademyTone.noteName(k)).font(.caption) }
                            .padding(10).frame(width:52,height:130)
                            .background(k == game.prompt ? mint : Color.white,in:RoundedRectangle(cornerRadius:5)).foregroundStyle(.black)
                    }
                }.accessibilityLabel("Piano keys A S D F G H J K")
            } else if game.settings.showHints { keyboard }
            Text(game.settings.activity == .typing ? "Match capitalization, spaces and punctuation. Correct a mistake by typing the requested character." : "Press the highlighted key. Take as much time as needed.").font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,maxHeight:.infinity).padding(14).background(panel,in:RoundedRectangle(cornerRadius:12))
    }
    private var discovery: some View {
        VStack(spacing:18) {
            Text(game.settings.activity == .sequence ? "ENTER ACCESS CODE" : "ACTIVATE THE STATION").font(.caption.monospaced()).foregroundStyle(aqua)
            if game.settings.activity == .sequence {
                HStack(spacing:8) { ForEach(game.sequence.indices,id:\.self) { i in
                    Text(game.sequence[i]).font(.title.bold().monospaced()).padding(12)
                        .background(i == game.sequenceIndex ? aqua.opacity(0.24) : panel,in:RoundedRectangle(cornerRadius:8))
                        .foregroundStyle(i < game.sequenceIndex ? mint.opacity(0.45) : Color.white)
                } }
            }
            ZStack {
                RoundedRectangle(cornerRadius:20).stroke(aqua.opacity(0.7),lineWidth:2).frame(width:230,height:120)
                Text(game.prompt).font(.system(size:game.settings.largeText ? 58 : 46,weight:.heavy,design:.monospaced)).foregroundStyle(mint)
            }.accessibilityLabel("Find and press \(game.prompt)")
            Text("Find and press \(game.prompt)").font(game.settings.largeText ? .title : .title2).bold()
            if game.settings.showHints { keyboard }
            else { Text("Keyboard hint hidden").font(.caption).foregroundStyle(.secondary) }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).padding(14).background(panel,in:RoundedRectangle(cornerRadius:12))
    }
    private var keyboard: some View {
        VStack(spacing:5) {
            Text("US QWERTY").font(.caption2).foregroundStyle(.secondary)
            ForEach(["1234567890","QWERTYUIOP","ASDFGHJKL;","ZXCVBNM,."],id:\.self) { row in
                HStack(spacing:5) { ForEach(Array(row).map(String.init),id:\.self) { key in keyTile(key) } }
            }
            keyTile("SPACE",width:200)
        }.accessibilityHidden(true)
    }
    private func keyTile(_ key: String,width: CGFloat = 40) -> some View {
        Text(key).font(.system(size:15,weight:.semibold,design:.monospaced)).frame(width:width,height:30)
            .background(game.prompt.uppercased() == key ? mint.opacity(0.28) : Color.white.opacity(0.07),in:RoundedRectangle(cornerRadius:4))
            .overlay(RoundedRectangle(cornerRadius:4).stroke(game.prompt.uppercased() == key ? mint : Color.white.opacity(0.12),lineWidth:1))
            .foregroundStyle(game.prompt.uppercased() == key ? mint : Color.white)
    }
    private var navigator: some View {
        VStack(spacing:12) {
            Text("Guide the ship to the beacon").font(game.settings.largeText ? .title : .title2).bold()
            Canvas { context,size in
                let cell = min(size.width,size.height)/5
                let origin = CGPoint(x:(size.width-cell*5)/2,y:(size.height-cell*5)/2)
                for y in 0..<5 { for x in 0..<5 {
                    let rect = CGRect(x:origin.x+CGFloat(x)*cell,y:origin.y+CGFloat(y)*cell,width:cell,height:cell)
                    context.stroke(Path(rect),with:.color(aqua.opacity(0.23)),lineWidth:1)
                    let center = CGPoint(x:rect.midX,y:rect.midY)
                    if game.beacon == GridPoint(x:x,y:y) {
                        let radius = cell*0.23
                        context.fill(Path(ellipseIn:CGRect(x:center.x-radius,y:center.y-radius,width:radius*2,height:radius*2)),with:.color(mint.opacity(0.22)))
                        context.stroke(Path(ellipseIn:CGRect(x:center.x-radius,y:center.y-radius,width:radius*2,height:radius*2)),with:.color(mint),lineWidth:3)
                    }
                    if game.ship == GridPoint(x:x,y:y) {
                        var ship = Path()
                        ship.move(to:CGPoint(x:center.x,y:center.y-cell*0.26))
                        ship.addLine(to:CGPoint(x:center.x-cell*0.23,y:center.y+cell*0.22))
                        ship.addLine(to:CGPoint(x:center.x,y:center.y+cell*0.10))
                        ship.addLine(to:CGPoint(x:center.x+cell*0.23,y:center.y+cell*0.22))
                        ship.closeSubpath()
                        context.fill(ship,with:.color(aqua.opacity(0.25))); context.stroke(ship,with:.color(aqua),lineWidth:2)
                    }
                } }
            }.frame(maxWidth:500,maxHeight:360).accessibilityLabel("Ship column \(game.ship.x+1), row \(game.ship.y+1). Beacon column \(game.beacon.x+1), row \(game.beacon.y+1).")
            if game.settings.showHints {
                VStack(spacing:4) { Text("↑"); Text("←   ↓   →") }.font(.title2.monospaced()).foregroundStyle(aqua).accessibilityHidden(true)
            }
            Text("Use the arrow keys to move one square at a time.").foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,maxHeight:.infinity).padding(12).background(panel,in:RoundedRectangle(cornerRadius:12))
    }
    private func metric(_ label: String,_ value: String) -> some View {
        VStack(alignment:.leading,spacing:5) { Text(label).font(.caption).foregroundStyle(.secondary); Text(value).font(.title2.monospacedDigit().bold()).foregroundStyle(mint) }.frame(maxWidth:.infinity,alignment:.leading).padding(14).background(panel,in:RoundedRectangle(cornerRadius:8))
    }
    private var results: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                Text(game.feedback).font(.largeTitle.bold()).foregroundStyle(mint)
                Text(game.settings.activity.rawValue + " • " + game.settings.experience.rawValue).foregroundStyle(.secondary)
                HStack {
                    metric("Missions", "\(game.stats.completedMissions)/\(game.missionTotal)")
                    metric("Active time",String(format:"%.1f s",game.stats.activeSeconds))
                    if game.settings.experience == .arcade { metric("Score",String(game.stats.score)) }
                }
                if game.settings.activity == .navigator {
                    HStack { metric("Accepted moves",String(game.stats.moves)); metric("Boundary attempts",String(game.stats.blocked)) }
                    Text("Navigation measures describe movement actions, not motor or cognitive ability.").font(.caption).foregroundStyle(.secondary)
                } else {
                    HStack {
                        metric("First-attempt accuracy",game.stats.accuracy.map{String(format:"%.0f%%",$0*100)} ?? "—")
                        metric("Incorrect presses",String(game.stats.wrongKeys))
                        metric("Mean completion",game.stats.meanCompletion.map{String(format:"%.2f s",$0)} ?? "—")
                    }
                    Text("Per-key results").font(.headline)
                    ForEach(game.stats.keys.values.sorted{$0.key<$1.key}) { r in
                        HStack { Text(r.key).font(.headline.monospaced()).frame(width:85,alignment:.leading); Text("\(r.correctFirst)/\(r.presented) first-attempt correct").font(.caption); Spacer(); Text("\(r.errors) incorrect").font(.caption); Text("\(r.completed)/\(r.presented) completed").font(.caption) }.padding(8).background(panel,in:RoundedRectangle(cornerRadius:5))
                    }
                    Text("Accuracy denominator includes all presented prompts, including unfinished prompts. Timing includes time to correct an error, excluding pauses. Physical finger use and effort are not measured.").font(.caption).foregroundStyle(.secondary)
                }
                if game.settings.activity == .typing {
                    HStack {
                        metric("Correct characters / 5 per minute",game.stats.typingWPM.map{String(format:"%.1f",$0)} ?? "—")
                        metric("Goal",player.map{"\($0.goalWPM) WPM"} ?? "Personal pace")
                    }
                    Text("Practice speed includes correction time, excludes pauses, and requires at least 10 seconds and 10 completed characters. Guided practice is not an independent typing test.").font(.caption).foregroundStyle(.secondary)
                }
                Text("Named profiles save aggregate observations locally. Guest sessions are not retained. No clinical assessment.").font(.caption).foregroundStyle(.secondary)
                HStack {
                    if adventure && game.stats.completedMissions == game.missionTotal && level < AcademyLevel.all.count && (setup.experience == .therapy || level < (player?.unlocked ?? guestUnlocked)) {
                        Button("Next level") { level += 1; start() }.buttonStyle(.borderedProminent)
                    }
                    Button("Practice again") { start() }
                    Button("Return to academy") { game = KeysEngine() }
                }
            }
        }
    }
    private var help: some View {
        VStack(alignment:.leading,spacing:14) {
            Text("How to play").font(.title.bold())
            Text("Choose an experience and activity. Press the requested key on your physical keyboard, or use arrow keys to move the ship. Errors are opportunities to retry; there is no countdown. Escape pauses. System shortcuts remain available.")
            Text("Key labels are based on US QWERTY; letters follow your active macOS layout. Native assistive keyboard settings remain available. The game uses only foreground in-game key events. Named profiles save aggregate performance, not raw typed text. No IQ or medical records are required.").foregroundStyle(.secondary)
            Button("Close") { showHelp = false }.buttonStyle(.borderedProminent)
        }.padding(24).frame(width:480)
    }
}


private enum PlayerVault {
    static func location() throws -> URL {
        let base = try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
        let folder = base.appendingPathComponent("VectorKeys",isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        return folder.appendingPathComponent("academy-profiles-v1.json")
    }
    static func load() -> [AcademyPlayer] {
        guard let url = try? location(), let data = try? Data(contentsOf:url) else { return [] }
        return (try? JSONDecoder().decode([AcademyPlayer].self,from:data)) ?? []
    }
    static func save(_ players:[AcademyPlayer]) throws {
        let url = try location()
        try JSONEncoder().encode(players).write(to:url,options:.atomic)
        try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
    }
}
private final class AcademyTone {
    static let shared = AcademyTone()
    private var sound: NSSound?
    private static let keys = Array("ASDFGHJK").map(String.init)
    static func noteName(_ key:String) -> String {
        guard let i = keys.firstIndex(of:key) else { return "" }
        return ["C","D","E","F","G","A","B","C"][i]
    }
    func play(_ key:String) {
        guard let i = Self.keys.firstIndex(of:key) else { return }
        let rate = 22050
        let count = rate/4
        let frequency = [261.63,293.66,329.63,349.23,392.00,440.00,493.88,523.25][i]
        var data = Data()
        func u16(_ n:UInt16) { var v = n.littleEndian; withUnsafeBytes(of:&v){data.append(contentsOf:$0)} }
        func u32(_ n:UInt32) { var v = n.littleEndian; withUnsafeBytes(of:&v){data.append(contentsOf:$0)} }
        data.append(contentsOf:"RIFF".utf8); u32(UInt32(36+count*2))
        data.append(contentsOf:"WAVEfmt ".utf8); u32(16); u16(1); u16(1); u32(UInt32(rate)); u32(UInt32(rate*2)); u16(2); u16(16)
        data.append(contentsOf:"data".utf8); u32(UInt32(count*2))
        for n in 0..<count {
            let t = Double(n)/Double(rate)
            let envelope = min(1,t*80)*max(0,1-t*4)
            let value = Int16(sin(2*Double.pi*frequency*t)*envelope*6500)
            u16(UInt16(bitPattern:value))
        }
        sound?.stop(); sound = NSSound(data:data); sound?.play()
    }
}
