import SwiftUI
import AppKit

@main struct VectorKeysApp: App {
    var body: some Scene {
        WindowGroup("Vector Keys") { KeysWindow().frame(minWidth:860,minHeight:670).preferredColorScheme(.dark) }
            .defaultSize(width:1080,height:800)
    }
}
private struct KeyCapture: NSViewRepresentable {
    var enabled: Bool
    var receive: (String) -> Void
    final class Coordinator {
        var enabled = false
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
                let value = (event.charactersIgnoringModifiers ?? "").uppercased()
                if value == " " { key = "SPACE" }
                else if value.count == 1, "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".contains(value) { key = value }
                else { return event }
            }
            if !event.isARepeat { c.receive(key) }
            return nil
        }
        return view
    }
    func updateNSView(_ view: NSView,context: Context) {
        context.coordinator.enabled = enabled
        context.coordinator.receive = receive
    }
    static func dismantleNSView(_ view: NSView,coordinator: Coordinator) { coordinator.stop() }
}
private struct KeysWindow: View {
    @State private var setup = PracticeSettings()
    @State private var game = KeysEngine()
    @State private var showHelp = false
    private let aqua = Color(red:0.38,green:0.86,blue:0.89)
    private let mint = Color(red:0.48,green:0.91,blue:0.72)
    private let panel = Color(red:0.07,green:0.15,blue:0.20)
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private func receive(_ key: String) {
        if key == "ESCAPE" { game.togglePause(now:now) }
        else { game.handle(key,now:now) }
    }
    var body: some View {
        VStack(spacing:14) {
            HStack {
                VStack(alignment:.leading,spacing:3) {
                    Text("VECTOR KEYS").font(.system(.largeTitle,design:.monospaced).bold()).foregroundStyle(aqua)
                    Text("Explore. Practice. Progress.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if game.running {
                    Button(game.paused ? "Resume" : "Pause") { game.togglePause(now:now) }
                    Button("End session") { game.end(now:now) }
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
                Text("2026.12.17a").font(.caption.monospaced()).foregroundStyle(.secondary)
            }
        }.padding(22).frame(maxWidth:.infinity,maxHeight:.infinity)
         .background(Color(red:0.035,green:0.075,blue:0.11))
         .background(KeyCapture(enabled:game.running && !showHelp,receive:receive))
         .sheet(isPresented:$showHelp) { help }
    }
    private var menu: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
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
                Text("Choose your mission").font(.title2.bold())
                HStack(spacing:10) {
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
                VStack(alignment:.leading,spacing:12) {
                    if setup.activity != .navigator {
                        Picker("Keyboard group",selection:$setup.group) { ForEach(KeyGroup.allCases) { Text($0.rawValue).tag($0) } }
                        Stepper("Missions: \(setup.rounds)",value:$setup.rounds,in:3...48,step:3)
                    }
                    Toggle("Show keyboard guidance",isOn:$setup.showHints)
                    Toggle("Large prompts",isOn:$setup.largeText)
                    if setup.activity == .navigator { Text("Navigation uses six fixed beacons.").font(.caption).foregroundStyle(.secondary) }
                    Text("Use your physical keyboard. Untimed practice; no patient data is saved. Keyboard illustration assumes US QWERTY, while letter recognition follows the active macOS layout.").font(.caption).foregroundStyle(.secondary)
                }.padding(14).background(panel,in:RoundedRectangle(cornerRadius:10))
                Button("Start mission") { game.start(setup,now:now) }.buttonStyle(.borderedProminent).tint(aqua).controlSize(.large)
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
            else { discovery }
            Text(game.feedback).font(game.settings.largeText ? .title2 : .headline).foregroundStyle(mint).accessibilityLabel(game.feedback)
            Text("Press Escape to pause • No time limit").font(.caption).foregroundStyle(.secondary)
        }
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
            ForEach(["1234567890","QWERTYUIOP","ASDFGHJKL","ZXCVBNM"],id:\.self) { row in
                HStack(spacing:5) { ForEach(Array(row).map(String.init),id:\.self) { key in keyTile(key) } }
            }
            keyTile("SPACE",width:200)
        }.accessibilityHidden(true)
    }
    private func keyTile(_ key: String,width: CGFloat = 40) -> some View {
        Text(key).font(.system(size:15,weight:.semibold,design:.monospaced)).frame(width:width,height:30)
            .background(game.prompt == key ? mint.opacity(0.28) : Color.white.opacity(0.07),in:RoundedRectangle(cornerRadius:4))
            .overlay(RoundedRectangle(cornerRadius:4).stroke(game.prompt == key ? mint : Color.white.opacity(0.12),lineWidth:1))
            .foregroundStyle(game.prompt == key ? mint : Color.white)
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
                Text("Session-only observations. This prototype does not save personal information or provide clinical assessment.").font(.caption).foregroundStyle(.secondary)
                HStack { Button("Practice again") { game.start(setup,now:now) }.buttonStyle(.borderedProminent); Button("Change settings") { game = KeysEngine() } }
            }
        }
    }
    private var help: some View {
        VStack(alignment:.leading,spacing:14) {
            Text("How to play").font(.title.bold())
            Text("Choose an experience and activity. Press the requested key on your physical keyboard, or use arrow keys to move the ship. Errors are opportunities to retry; there is no countdown. Escape pauses. System shortcuts remain available.")
            Text("Key labels are based on US QWERTY; letters follow your active macOS layout. Native assistive keyboard settings remain available. The first pass uses only foreground in-game key events and never stores raw text or patient records.").foregroundStyle(.secondary)
            Button("Close") { showHelp = false }.buttonStyle(.borderedProminent)
        }.padding(24).frame(width:480)
    }
}
