import SwiftUI
import AppKit
import AVFoundation
import Security

@main struct VectorKeysApp: App {
    var body: some Scene {
        Window("Vector Keys",id:"vector-keys") { KeysWindow().frame(minWidth:860,minHeight:670).preferredColorScheme(.dark) }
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
    @State private var arcade = KeysArcade()
    @State private var arcadeActive = false
    @State private var custom = false
    @State private var arcadeDifficulty: ChallengeBand = .standard
    @State private var arcadeSound = true
    @State private var sharedStatus = ""
    @State private var sharedPlayers: [SharedPlayer] = []
    @AppStorage("VectorKeys.highScore.v1") private var highScore = 0
    private let arcadeClock = Timer.publish(every:1.0/30.0,on:.main,in:.common).autoconnect()
    private func newArcade() {
        game = KeysEngine(); custom = false
        arcade.start(seed:UInt64.random(in:1...UInt64.max),reading:.words,difficulty:arcadeDifficulty)
        arcadeActive = true
    }
    private func arcadeInput(_ key:String) {
        if key == "ESCAPE" { if !arcade.over && !arcade.stageClear { arcade.paused.toggle() }; return }
        if arcade.stageClear && key == "SPACE" { arcade.advance(); return }
        let prior = arcade.correct
        let musical = arcade.stage.mechanic == .music
        arcade.handle(key)
        if musical && arcadeSound && arcade.correct > prior { AcademyTone.shared.play(key.uppercased()) }
        if arcade.score > highScore { highScore = arcade.score }
    }
    private func openCustom() {
        arcadeActive = false; game = KeysEngine(); custom = true
        do {
            sharedPlayers = try SharedPlayer.read()
            sharedStatus = sharedPlayers.isEmpty ? "No existing Vector Barrage players found on this Mac." : "Existing local players available."
        } catch {
            sharedStatus = "Existing player list unavailable: " + error.localizedDescription
        }
    }
    private func selectShared(_ entry:SharedPlayer) {
        if !players.contains(where:{$0.id == entry.id}) {
            var p = AcademyPlayer(name:entry.name); p.id = entry.id
            switch entry.age {
            case "3–5","6–8","9–12": p.age = .child; p.reading = .letters; p.challenge = .gentle
            case "13–17": p.age = .teen
            case "18–64": p.age = .adult
            case "65–79","80+": p.age = .senior; p.largeText = true
            default:break
            }
            players.append(p); persist()
        }
        selectedID = entry.id; level = player?.unlocked ?? 1
    }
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
    @State private var guestTheme: AcademyTheme = .fleet
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var theme: AcademyTheme { player?.effectiveTheme ?? guestTheme }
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
        next.theme = theme; next.challenge = player?.challenge ?? .standard
        next.variation = UInt64.random(in:1...UInt64.max)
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
    private var aqua: Color { theme == .junior ? Color(red:0.99,green:0.76,blue:0.35) : theme == .arcade ? Color(red:0.89,green:0.48,blue:0.99) : theme == .classic ? Color(red:0.68,green:0.83,blue:0.98) : Color(red:0.38,green:0.86,blue:0.89) }
    private var mint: Color { theme == .junior ? Color(red:0.58,green:0.95,blue:0.76) : theme == .arcade ? Color(red:0.43,green:0.95,blue:0.87) : Color(red:0.48,green:0.91,blue:0.72) }
    private var panel: Color { theme == .junior ? Color(red:0.12,green:0.20,blue:0.35) : theme == .arcade ? Color(red:0.15,green:0.07,blue:0.23) : Color(red:0.07,green:0.15,blue:0.20) }
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private func receive(_ key: String) {
        if arcadeActive { arcadeInput(key); return }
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
                    Text("ARCADE / MACOS").font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                Spacer()
                if arcadeActive {
                    Button(arcade.paused ? "Resume" : "Pause") { arcade.paused.toggle() }.disabled(arcade.over || arcade.stageClear)
                    Button("New Game") { newArcade() }
                    Button("Title Screen") { arcadeActive = false; custom = false }
                } else if game.running {
                    Button(game.paused ? "Resume" : "Pause") { game.togglePause(now:now) }
                    Button("End session") { game.end(now:now); saveResult() }
                }
                if !arcadeActive && !game.running {
                    Button(custom ? "Arcade" : "Custom Game") {
                        if custom { custom = false; game = KeysEngine() } else { openCustom() }
                    }
                }
                Button("Help") { if arcadeActive && !arcade.stageClear && !arcade.over { arcade.paused = true }; if game.running && !game.paused { game.togglePause(now:now) }; showHelp = true }
            }
            Divider()
            if arcadeActive { arcadePlay }
            else if game.running { playing }
            else if game.finished { results }
            else if custom { menu }
            else { arcadeTitle }
            HStack {
                Text("FUN CITY • VECTOR KEYS").font(.caption.monospaced()).foregroundStyle(.secondary)
                Spacer()
                Text("2026.12.19d").font(.caption.monospaced()).foregroundStyle(.secondary)
            }
        }.padding(22).frame(maxWidth:.infinity,maxHeight:.infinity)
         .background(LinearGradient(colors:[panel,Color(red:0.025,green:0.035,blue:0.08)],startPoint:.topLeading,endPoint:.bottomTrailing))
         .background(KeyCapture(enabled:(arcadeActive || game.running) && !showHelp,exactText:arcadeActive ? arcade.stage.mechanic == .typing : game.settings.activity == .typing,receive:receive))
         .onReceive(arcadeClock) { _ in
            if arcadeActive && NSApp.isActive && !showHelp { arcade.tick(1.0/30.0) }
         }
         .sheet(isPresented:$showHelp) { help }
         .sheet(isPresented:$editing) { profileEditor }
    }
    private var arcadeTitle: some View {
        ZStack {
            Starfield(seed:9821,tint:.cyan,quiet:false)
            VStack(spacing:18) {
                Image(systemName:"arcade.stick.console.fill").font(.system(size:70)).foregroundStyle(.cyan)
                Text("VECTOR KEYS").font(.system(size:64,weight:.black,design:.monospaced)).foregroundStyle(.white)
                Text("DEFEND • RESCUE • DECODE • TYPE").font(.headline.monospaced()).foregroundStyle(.cyan)
                Text("18 levels. Six gameplay mechanics. Endless waves.").font(.title3)
                Text("HIGH SCORE  \(highScore)").font(.title2.monospacedDigit().bold()).foregroundStyle(.yellow)
                Picker("Difficulty",selection:$arcadeDifficulty) { ForEach(ChallengeBand.allCases){Text($0.rawValue).tag($0)} }.pickerStyle(.segmented).frame(width:360)
                Toggle("Sound",isOn:$arcadeSound).toggleStyle(.checkbox)
                Button("NEW GAME") { newArcade() }.buttonStyle(.borderedProminent).tint(.cyan).controlSize(.large)
                Button("Custom Game") { openCustom() }.buttonStyle(.bordered)
                Text("Press the letters on incoming targets. Arrow keys steer. Space advances levels.").font(.caption).foregroundStyle(.secondary)
            }.padding(22)
        }.clipShape(RoundedRectangle(cornerRadius:16))
    }
    private var arcadePlay: some View {
        VStack(spacing:10) {
            HStack {
                Text("LEVEL \(arcade.stageIndex+1)  •  \(arcade.stage.name.uppercased())").font(.headline.monospaced()).foregroundStyle(.cyan)
                Spacer()
                Text("SCORE \(arcade.score)").font(.headline.monospacedDigit())
                Text("SHIELDS \(arcade.lives)").font(.headline.monospacedDigit()).foregroundStyle(.orange)
                Text("COMBO \(arcade.streak)").font(.headline.monospacedDigit()).foregroundStyle(.green)
            }
            ProgressView(value:Double(arcade.cleared),total:Double(arcade.stage.quota)).tint(.cyan)
            GeometryReader { geo in
                ZStack {
                    Starfield(seed:UInt64(arcade.stageIndex+1)*913,tint:.cyan,quiet:false)
                    if arcade.stage.mechanic == .navigate {
                        arcadeGrid.frame(width:min(geo.size.width,geo.size.height)*0.9,height:min(geo.size.width,geo.size.height)*0.9)
                    } else {
                        arcadeTargets(size:geo.size)
                    }
                    if arcade.paused || arcade.over || arcade.stageClear {
                        VStack(spacing:14) {
                            Text(arcade.over ? "GAME OVER" : arcade.stageClear ? "LEVEL COMPLETE" : "PAUSED").font(.system(size:38,weight:.black,design:.monospaced)).foregroundStyle(.cyan)
                            Text(arcade.over ? "Final score \(arcade.score)" : arcade.stageClear ? "Next: " + ArcadeStage.all[(arcade.stageIndex+1)%ArcadeStage.all.count].name : "Ready when you are.").font(.title2)
                            Button(arcade.over ? "Play Again" : arcade.stageClear ? "Next Level" : "Resume") {
                                if arcade.over { newArcade() } else if arcade.stageClear { arcade.advance() } else { arcade.paused = false }
                            }.buttonStyle(.borderedProminent).tint(.cyan).controlSize(.large)
                            Button("Title Screen") { arcadeActive = false; custom = false }
                        }.padding(35).background(Color.black.opacity(0.92),in:RoundedRectangle(cornerRadius:14))
                    }
                }.clipped()
            }.clipShape(RoundedRectangle(cornerRadius:12))
            Text(arcadeInstruction).font(.headline).foregroundStyle(.cyan)
            Text(arcade.feedback + "  •  Escape pauses").font(.caption).foregroundStyle(.secondary)
        }
    }
    private var arcadeInstruction:String {
        switch arcade.stage.mechanic {
        case .intercept: return "Shoot incoming targets by pressing their keys."
        case .navigate: return "Use arrow keys to rescue cargo. Avoid orange asteroids."
        case .code: return "Enter the access code to open the gate."
        case .word: return "Type each incoming word before it reaches your shields."
        case .music: return "Repeat the musical key sequence."
        case .typing: return "Transmit the exact message, including spaces and punctuation."
        }
    }
    private func arcadeTargets(size:CGSize)->some View {
        ZStack {
            if arcade.stage.mechanic == .intercept || arcade.stage.mechanic == .word {
                ForEach(arcade.targets) { t in
                    VStack(spacing:3) {
                        Image(systemName:"scope").font(.system(size:38)).foregroundStyle(.orange)
                        (Text(String(t.text.prefix(t.entered))).foregroundColor(.green) + Text(String(t.text.dropFirst(t.entered))).foregroundColor(.white))
                            .font(.system(size:24,weight:.heavy,design:.monospaced))
                    }.position(x:CGFloat(t.x)*size.width,y:CGFloat(t.y)*size.height)
                }
                VStack { Spacer(); Rectangle().fill(Color.cyan.opacity(0.6)).frame(height:2); Image(systemName:"paperplane.fill").font(.system(size:40)).rotationEffect(.degrees(-45)).foregroundStyle(.cyan) }.padding(10)
                if arcade.hitSerial > 0 {
                    Image(systemName:"sparkle").font(.system(size:46)).foregroundStyle(.yellow)
                        .position(x:CGFloat(arcade.lastHitX)*size.width,y:CGFloat(arcade.lastHitY)*size.height)
                        .id(arcade.hitSerial)
                }
            } else if let t = arcade.targets.first {
                VStack(spacing:20) {
                    Image(systemName:arcade.stage.mechanic == .music ? "music.note.list" : arcade.stage.mechanic == .code ? "lock.shield" : "antenna.radiowaves.left.and.right")
                        .font(.system(size:78)).foregroundStyle(.cyan)
                    (Text(String(t.text.prefix(t.entered))).foregroundColor(.green) + Text(String(t.text.dropFirst(t.entered))).foregroundColor(.white))
                        .font(.system(size:arcade.stage.mechanic == .typing ? 29 : 44,weight:.bold,design:.monospaced)).multilineTextAlignment(.center)
                    if arcade.stage.mechanic == .music {
                        HStack(spacing:5) {
                            ForEach(Array("ASDFGHJK").map(String.init),id:\.self) { key in
                                Text(key).font(.title2.bold()).frame(width:48,height:95)
                                    .background(t.next == key ? Color.green : Color.white,in:RoundedRectangle(cornerRadius:5)).foregroundStyle(.black)
                            }
                        }
                    }
                }.padding(24)
            }
        }
    }
    private var arcadeGrid: some View {
        Canvas { context,size in
            let cell = min(size.width,size.height)/5
            for y in 0..<5 { for x in 0..<5 {
                let p = GridPoint(x:x,y:y)
                let rect = CGRect(x:CGFloat(x)*cell,y:CGFloat(y)*cell,width:cell,height:cell)
                context.stroke(Path(rect),with:.color(.cyan.opacity(0.25)))
                if arcade.rocks.contains(p) { context.fill(Path(ellipseIn:rect.insetBy(dx:cell*0.18,dy:cell*0.18)),with:.color(.orange)) }
                if p == arcade.cargo { context.fill(Path(roundedRect:rect.insetBy(dx:cell*0.24,dy:cell*0.24),cornerRadius:6),with:.color(.green)) }
                if p == arcade.ship {
                    var ship = Path(); ship.move(to:CGPoint(x:rect.midX,y:rect.minY+cell*0.17))
                    ship.addLine(to:CGPoint(x:rect.maxX-cell*0.15,y:rect.maxY-cell*0.18))
                    ship.addLine(to:CGPoint(x:rect.midX,y:rect.midY+cell*0.1))
                    ship.addLine(to:CGPoint(x:rect.minX+cell*0.15,y:rect.maxY-cell*0.18)); ship.closeSubpath()
                    context.fill(ship,with:.color(.cyan))
                }
            } }
        }.accessibilityLabel("Ship column \(arcade.ship.x+1), row \(arcade.ship.y+1). Cargo column \(arcade.cargo.x+1), row \(arcade.cargo.y+1).")
    }
    private var menu: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Text("CUSTOM GAME").font(.title.bold())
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
                        Picker("Visual world",selection:$guestTheme) { ForEach(AcademyTheme.allCases) { Text($0.rawValue).tag($0) } }
                        Toggle("Show keyboard guidance",isOn:$setup.showHints)
                        Toggle("Large prompts",isOn:$setup.largeText)
                    }
                    if setup.activity == .navigator { Text("Navigation uses varied beacons.").font(.caption).foregroundStyle(.secondary) }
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
            if game.settings.activity != .navigator { missionStatus }
            if game.paused {
                VStack(spacing:15) { Text("PAUSED").font(.largeTitle.bold()); Text("Resume when ready."); Button("Resume") { game.togglePause(now:now) }.buttonStyle(.borderedProminent) }.frame(maxWidth:.infinity,maxHeight:.infinity).background(panel,in:RoundedRectangle(cornerRadius:12))
            } else if game.settings.activity == .navigator { navigator }
            else if game.settings.activity == .typing || game.settings.activity == .words || game.settings.activity == .music { academyActivity }
            else { discovery }
            Text(game.feedback).font(game.settings.largeText ? .title2 : .headline).foregroundStyle(mint).accessibilityLabel(game.feedback)
            Text("Press Escape to pause • No time limit").font(.caption).foregroundStyle(.secondary)
        }
    }
    private var expeditionBanner: some View {
        ZStack(alignment:.leading) {
            Starfield(seed:UInt64(level*13),tint:aqua,quiet:theme == .classic)
            HStack(spacing:24) {
                VStack(alignment:.leading,spacing:7) {
                    Text(theme.title).font(.system(size:theme == .junior ? 32 : 27,weight:.heavy,design:theme == .junior ? .rounded : .monospaced)).foregroundStyle(aqua)
                    Text(theme.objective).font(.headline)
                    Text("EXPEDITION \((player?.expeditionCount ?? 0) + 1)  •  \(currentLevel.name.uppercased())").font(.caption.monospaced()).foregroundStyle(.secondary)
                    Text("Every launch brings a different mission.").font(.caption)
                }
                Spacer()
                Image(systemName:theme == .junior ? "face.smiling.inverse" : theme == .classic ? "globe.americas.fill" : "paperplane.fill")
                    .font(.system(size:76)).foregroundStyle(aqua).padding(.trailing,24).accessibilityHidden(true)
            }.padding(22)
        }.frame(height:150).clipShape(RoundedRectangle(cornerRadius:15))
    }
    private var missionStatus: some View {
        HStack(spacing:16) {
            Label(theme == .junior ? "Stars \(game.stats.completed)" : "Energy \(game.stats.completed)",systemImage:theme.symbol).foregroundStyle(aqua)
            Spacer()
            if game.settings.experience != .therapy && theme != .classic {
                Label("Streak \(game.stats.streak)",systemImage:"bolt.fill").foregroundStyle(mint)
            }
            Text(theme == .junior ? "Robot charge" : "Mission progress").font(.caption)
            ProgressView(value:game.progress).frame(width:110).tint(mint)
        }.font(.headline.monospacedDigit()).padding(10).background(panel,in:RoundedRectangle(cornerRadius:8))
    }
    private var profilePanel: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Picker("Player",selection:$selectedID) {
                    Text("Guest — no saved progress").tag(nil as UUID?)
                    ForEach(players) { p in Text(p.name).tag(Optional(p.id)) }
                }.onChange(of:selectedID) { _ in level = player?.unlocked ?? guestUnlocked }
                if sharedPlayers.isEmpty { Button("New player") { draft = AcademyPlayer(name:""); editing = true } }
                if let p = player { Button("Edit player") { draft = p; editing = true } }
            }
            if !sharedPlayers.isEmpty {
                Menu("Select existing local player") {
                    ForEach(sharedPlayers) { entry in Button(entry.name) { selectShared(entry) } }
                }
            }
            if !sharedStatus.isEmpty { Text(sharedStatus).font(.caption).foregroundStyle(.secondary) }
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
            Picker("Visual world",selection:$draft.theme) {
                Text("Suggested for age group").tag(nil as AcademyTheme?)
                ForEach(AcademyTheme.allCases) { Text($0.rawValue).tag(Optional($0)) }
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
            Text("KEYBOARD SKILL LEVELS").font(.title2.bold()).foregroundStyle(aqua)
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
            Text(game.settings.activity == .music ? "MUSICAL TRANSMISSION" : game.settings.activity == .words ? "DECODE THE MESSAGE" : "TRANSMIT EXACT TEXT").font(.caption.monospaced()).foregroundStyle(aqua)
            if game.settings.activity == .music && !game.songTitle.isEmpty {
                Text(game.songTitle).font(.title2.bold())
            }
            if let puzzle = game.wordPuzzle {
                Text(puzzle.clue).font(game.settings.largeText ? .title2 : .headline)
                Text(puzzle.display).font(.system(size:34,weight:.heavy,design:.monospaced)).foregroundStyle(aqua)
            }
            let before = String(game.phrase.prefix(game.sequenceIndex))
            let remaining = String(game.phrase.dropFirst(game.sequenceIndex))
            if game.wordPuzzle == nil {
                (Text(before).foregroundColor(mint) + Text(remaining).foregroundColor(.white))
                    .font(.system(size:game.settings.largeText ? 34 : 26,weight:.semibold,design:.monospaced))
                    .multilineTextAlignment(.center).padding(16).frame(maxWidth:700)
                Text(game.prompt).font(.system(size:48,weight:.heavy,design:.monospaced)).foregroundStyle(mint)
            } else {
                let progress = String(game.phrase.prefix(game.sequenceIndex))
                Text(progress + String(repeating:"_",count:max(0,game.phrase.count-game.sequenceIndex)))
                    .font(.system(size:36,weight:.bold,design:.monospaced)).foregroundStyle(mint)
                if game.settings.showHints && game.stats.streak == 0 {
                    Text("Hint: " + game.prompt).foregroundStyle(.secondary)
                }
            }
            if game.settings.activity == .music {
                HStack(spacing:5) {
                    ForEach(Array("ASDFGHJK").map(String.init),id:\.self) { k in
                        VStack { Spacer(); Text(k).font(.title2.bold()); Text(AcademyTone.noteName(k)).font(.caption) }
                            .padding(10).frame(width:52,height:130)
                            .background(k == game.prompt ? mint : Color.white,in:RoundedRectangle(cornerRadius:5)).foregroundStyle(.black)
                    }
                }.accessibilityLabel("Piano keys A S D F G H J K")
            } else if game.settings.showHints && (game.wordPuzzle == nil || game.stats.streak == 0) { keyboard }
            Text(game.settings.activity == .typing ? "Match capitalization, spaces and punctuation. Correct a mistake by typing the requested character." : "Press the highlighted key. Take as much time as needed.").font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,maxHeight:.infinity).padding(14).background(panel,in:RoundedRectangle(cornerRadius:12))
    }
    private var discovery: some View {
        VStack(spacing:18) {
            Text(game.settings.activity == .sequence ? "UNLOCK THE AIRLOCK" : theme.objective.uppercased()).font(.caption.monospaced()).foregroundStyle(aqua)
            if game.settings.activity == .sequence {
                HStack(spacing:8) { ForEach(game.sequence.indices,id:\.self) { i in
                    Text(game.sequence[i]).font(.title.bold().monospaced()).padding(12)
                        .background(i == game.sequenceIndex ? aqua.opacity(0.24) : panel,in:RoundedRectangle(cornerRadius:8))
                        .foregroundStyle(i < game.sequenceIndex ? mint.opacity(0.45) : Color.white)
                } }
            }
            if game.settings.activity == .discovery && !game.targets.isEmpty {
                HStack(spacing:14) {
                    ForEach(game.targets,id:\.self) { target in
                        VStack(spacing:9) {
                            Image(systemName:theme == .junior ? "star.circle.fill" : theme == .classic ? "circle.hexagongrid.fill" : "bolt.circle.fill")
                                .font(.system(size:theme == .junior ? 47 : 38))
                            Text(target).font(.system(size:game.settings.largeText ? 30 : 25,weight:.heavy,design:.monospaced))
                        }.frame(minWidth:88,maxWidth:125,minHeight:115)
                         .background(target == game.prompt ? aqua.opacity(0.30) : Color.white.opacity(0.06),in:RoundedRectangle(cornerRadius:15))
                         .overlay(RoundedRectangle(cornerRadius:15).stroke(target == game.prompt ? aqua : Color.white.opacity(0.15),lineWidth:2))
                         .foregroundStyle(target == game.prompt ? mint : Color.white.opacity(0.65))
                    }
                }.animation(reduceMotion || theme == .classic || game.settings.experience == .therapy ? nil : .easeInOut(duration:0.18),value:game.targets)
                .accessibilityLabel("Find and press \(game.prompt)")
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius:20).stroke(aqua.opacity(0.7),lineWidth:2).frame(width:230,height:120)
                    Text(game.prompt).font(.system(size:game.settings.largeText ? 58 : 46,weight:.heavy,design:.monospaced)).foregroundStyle(mint)
                }.accessibilityLabel("Find and press \(game.prompt)")
            }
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
                    if game.obstacles.contains(GridPoint(x:x,y:y)) {
                        let asteroid = Path(ellipseIn:rect.insetBy(dx:cell*0.20,dy:cell*0.20))
                        context.fill(asteroid,with:.color(Color.orange.opacity(0.22)))
                        context.stroke(asteroid,with:.color(Color.orange.opacity(0.8)),lineWidth:2)
                    }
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
            Text(game.obstacles.isEmpty ? "Use the arrow keys to move one square at a time." : "Use the arrow keys to collect beacons. Steer around the orange asteroids.").foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,maxHeight:.infinity).padding(12).background(panel,in:RoundedRectangle(cornerRadius:12))
    }
    private func metric(_ label: String,_ value: String) -> some View {
        VStack(alignment:.leading,spacing:5) { Text(label).font(.caption).foregroundStyle(.secondary); Text(value).font(.title2.monospacedDigit().bold()).foregroundStyle(mint) }.frame(maxWidth:.infinity,alignment:.leading).padding(14).background(panel,in:RoundedRectangle(cornerRadius:8))
    }
    private var results: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                if game.stats.completedMissions == game.missionTotal {
                    HStack {
                        Image(systemName:"medal.fill").font(.system(size:52)).foregroundStyle(aqua)
                        VStack(alignment:.leading) {
                            Text(theme == .junior ? "STAR COLLECTOR!" : "EXPEDITION COMPLETE").font(.title.bold()).foregroundStyle(mint)
                            Text((game.stats.accuracy ?? 0) >= 0.95 ? "Precision medal" : "Explorer medal").font(.headline)
                        }
                        Spacer()
                    }.padding(14).background(panel,in:RoundedRectangle(cornerRadius:12))
                }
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
                if game.settings.activity != .navigator { metric("Best correct-key streak",String(game.stats.bestStreak)) }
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
                    Button("Return to Custom Game") { game = KeysEngine() }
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


private struct Starfield: View {
    let seed:UInt64
    let tint:Color
    let quiet:Bool
    var body: some View {
        Canvas { context,size in
            context.fill(Path(CGRect(origin:.zero,size:size)),with:.color(Color(red:0.035,green:0.055,blue:0.12)))
            var rng = AcademyRandom(seed:seed)
            for _ in 0..<(quiet ? 16 : 90) {
                let x = CGFloat(rng.next()%10000)/10000*size.width
                let y = CGFloat(rng.next()%10000)/10000*size.height
                let r = CGFloat(rng.next()%3+1)*0.5
                context.fill(Path(ellipseIn:CGRect(x:x,y:y,width:r*2,height:r*2)),with:.color(.white.opacity(0.36)))
            }
            let radius = size.height*0.55
            let planet = CGRect(x:size.width-radius*2.4,y:size.height*0.22,width:radius*2,height:radius*2)
            context.fill(Path(ellipseIn:planet),with:.color(tint.opacity(0.12)))
            context.stroke(Path(ellipseIn:planet),with:.color(tint.opacity(0.45)),lineWidth:1.5)
        }.accessibilityHidden(true)
    }
}


// Read-only interoperability with the previously shipped Barrage registry.
// macOS can require explicit Keychain authorization. Never overwrite this item,
// copy its medical fields, or bypass a denied access request.
private struct SharedPlayer: Codable, Identifiable {
    let id:UUID
    let name:String
    let age:String
    static func read() throws -> [SharedPlayer] {
        let query:[String:Any] = [kSecClass as String:kSecClassGenericPassword,
            kSecAttrService as String:"io.vectorbarrage.game.local-players",
            kSecAttrAccount as String:"profiles-v1",kSecAttrSynchronizable as String:false,
            kSecReturnData as String:true,kSecMatchLimit as String:kSecMatchLimitOne]
        var result:CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary,&result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess,let data = result as? Data else {
            throw NSError(domain:NSOSStatusErrorDomain,code:Int(status))
        }
        return try JSONDecoder().decode([SharedPlayer].self,from:data).sorted{$0.name.localizedStandardCompare($1.name) == .orderedAscending}
    }
}
