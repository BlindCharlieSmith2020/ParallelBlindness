import Combine
import Foundation

// MARK: - Native Parallel Blindness engine (Joyomon-style, no WKWebView)
// Tile grid, facing, cardinal Manamon sonar, surface footsteps, doors,
// NPCs, objects, chests, pushable blocks, healing, shops, battles,
// pockets, party, quests, scan, save slots. Chapters 1-10 detailed;
// 11-200 generated from the 200-chapter catalogue by act.

enum Direction: String, Codable, CaseIterable {
    case north, east, south, west
    var dx: Int { self == .east ? 1 : self == .west ? -1 : 0 }
    var dy: Int { self == .south ? 1 : self == .north ? -1 : 0 }
    var left: Direction {
        switch self { case .north: return .west; case .west: return .south
        case .south: return .east; case .east: return .north }
    }
    var right: Direction {
        switch self { case .north: return .east; case .east: return .south
        case .south: return .west; case .west: return .north }
    }
    var opposite: Direction {
        switch self { case .north: return .south; case .south: return .north
        case .east: return .west; case .west: return .east }
    }
}

struct NPC: Identifiable { let id = UUID(); let name: String; let line: String; var x: Int; var y: Int }
struct GameObject: Identifiable { let id = UUID(); let name: String; let line: String; let item: String; var x: Int; var y: Int }
struct Door: Identifiable { let id = UUID(); let room: Int; let x: Int; let y: Int; let label: String }
struct Chest: Identifiable { let id = UUID(); var x: Int; var y: Int; let gold: Int; let item: String }
struct PushBlock: Identifiable { let id = UUID(); var x: Int; var y: Int; let name: String }

struct Room {
    var name: String
    var surface: String
    var grid: [String]
    var npcs: [NPC] = []
    var objects: [GameObject] = []
    var doors: [Door] = []
    var chests: [Chest] = []
    var blocks: [PushBlock] = []
    var healPoint: (x: Int, y: Int)? = nil
    var shop: Bool = false
    var encounterRate: Int = 0
    var width: Int { grid.first?.count ?? 0 }
    var height: Int { grid.count }
    func tile(_ x: Int, _ y: Int) -> Character {
        guard y >= 0, y < grid.count else { return "#" }
        let row = Array(grid[y])
        guard x >= 0, x < row.count else { return "#" }
        return row[x]
    }
}

struct ChapterData {
    var number: Int
    var title: String
    var keepsake: String
    var quest: [String]
    var rooms: [Room]
}

struct ItemDef: Identifiable {
    let id: String; let name: String; let pocket: String; let price: Int; let detail: String
}

enum Items {
    static let all: [ItemDef] = [
        ItemDef(id: "eeffoc", name: "Eeffoc Mug", pocket: "Status", price: 5, detail: "Restores body comfort."),
        ItemDef(id: "water", name: "Water Bottle", pocket: "Status", price: 3, detail: "Restores steadiness."),
        ItemDef(id: "gum", name: "Sugar-Free Gum", pocket: "Status", price: 2, detail: "Minty courage."),
        ItemDef(id: "snack", name: "Snack Bar", pocket: "Items", price: 6, detail: "Restores health."),
        ItemDef(id: "blanket", name: "Warm Blanket", pocket: "Items", price: 20, detail: "Rest anywhere, gently."),
        ItemDef(id: "hugtoken", name: "Hug Token", pocket: "Key Items", price: 0, detail: "One hug to the dollar."),
        ItemDef(id: "soundchip", name: "Soundfont Chip", pocket: "Key Items", price: 0, detail: "Instruments for every surface."),
        ItemDef(id: "portalkey", name: "Portal Spark", pocket: "Key Items", price: 0, detail: "Warm note from the hose spool."),
    ]
    static func def(_ id: String) -> ItemDef { all.first { $0.id == id } ?? all[0] }
}

struct PartyMember: Identifiable, Codable {
    var id: String; var name: String; var level: Int; var hp: Int; var maxHP: Int; var xp: Int
}

struct SaveState: Codable {
    var chapter: Int; var room: Int; var x: Int; var y: Int; var facing: String
    var questStep: Int; var gold: Int; var inventory: [String: Int]
    var party: [PartyMember]; var completed: [Int]; var unlocked: Int
    var steadiness: Int; var courage: Int; var love: Int; var body: Int
    var openedChests: [String]; var steps: Int; var hiddenFound: [Int]
}

struct BattleState {
    var enemy: String; var enemyLevel: Int; var enemyHP: Int; var enemyMaxHP: Int
    var log: String
}

final class NativeGame: ObservableObject {
    @Published var chapterNumber = 1
    @Published var roomIndex = 0
    @Published var x = 4
    @Published var y = 3
    @Published var facing: Direction = .east
    @Published var status = "Parallel Blindness native. Choose voices, then Play."
    @Published var panel = "You are Charlie, on the hunt for sanity in frightening days."
    @Published var questStep = 0
    @Published var gold = 50
    @Published var inventory: [String: Int] = ["eeffoc": 2, "water": 1, "hugtoken": 1]
    @Published var party: [PartyMember] = [
        PartyMember(id: "charlie", name: "Charlie", level: 5, hp: 42, maxHP: 42, xp: 0),
        PartyMember(id: "parallel", name: "Parallel Charlie", level: 5, hp: 42, maxHP: 42, xp: 0),
    ]
    @Published var steadiness = 58
    @Published var courage = 45
    @Published var love = 70
    @Published var body = 55
    @Published var completed: Set<Int> = []
    @Published var unlocked = 1
    @Published var steps = 0
    @Published var battle: BattleState? = nil
    @Published var autoSpeak = true
    @Published var sonarOn = true
    @Published var sonarRange = 8
    @Published var descriptionIntensity = "Graphic"
    @Published var hiddenFound: Set<Int> = []
    @Published var encouraged: Set<String> = []
    @Published var encouragementCount = 0
    @Published var chatLog: [String] = []

    private var openedChests: Set<String> = []
    private var blockPositions: [String: (Int, Int)] = [:]
    private var beaconTimer: Timer?
    private let audio = NativeAudio.shared

    private var cachedChapterNumber = -1
    private var cachedChapter: ChapterData?
    var chapter: ChapterData {
        if cachedChapterNumber == chapterNumber, let cachedChapter { return cachedChapter }
        let built = ChapterBuilder.chapter(chapterNumber)
        cachedChapterNumber = chapterNumber
        cachedChapter = built
        return built
    }
    var room: Room {
        let rooms = chapter.rooms
        return rooms[min(max(roomIndex, 0), rooms.count - 1)]
    }
    var questText: String {
        let q = chapter.quest
        return questStep < q.count ? q[questStep] : "Chapter complete. \(chapter.keepsake) earned."
    }
    var musicTheme: String {
        switch chapterNumber {
        case 1: return "portal"
        case 2: return "meeting"
        case 3: return "park"
        case 4, 8: return "shops"
        case 16...45: return "ministry"
        case 61...90: return "persecution"
        case 91...105: return "meeting"
        case 106...150: return "resurrection"
        case 151...180: return "thousand"
        case 181...195: return "final"
        case 196...200: return "everlasting"
        default: return "home"
        }
    }

    func announce(_ text: String, speak: Bool = true, character: String = "Narrator") {
        panel = text
        status = text
        if speak && autoSpeak {
            VoiceStudio.shared.speak(text, character: character, interrupt: true)
        }
    }

    /// Build/cache a chapter off the main thread during boot/menu.
    func preloadChapter(_ n: Int) {
        guard cachedChapterNumber != n else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let built = ChapterBuilder.chapter(n)
            DispatchQueue.main.async {
                guard let self, self.cachedChapterNumber != n else { return }
                self.cachedChapterNumber = n
                self.cachedChapter = built
            }
        }
    }

    func startChapter(_ n: Int, playLoading: Bool = true) {
        // Immediate disc sound + spoken progress before any building.
        if playLoading { audio.disc(.loading) }
        VoiceStudio.shared.speak("Loading chapter \(n). Disc seeking. Preparing rooms, voices and sonar.",
                                 character: "Parallel Charlie", interrupt: true)
        guard n <= unlocked else {
            announce("Chapter \(n) is locked. Finish chapter \(unlocked) first.", character: "Parallel Charlie")
            audio.earcon("error")
            return
        }
        chapterNumber = n
        roomIndex = 0
        x = 4; y = 3; facing = .east; questStep = 0
        battle = nil
        audio.start()
        audio.playMusic(theme: musicTheme)
        startBeacons()
        updateSonar()
        let c = chapter
        announce("Loaded. Chapter \(n): \(c.title). \(room.name). Quest: \(questText). Facing east. \(wallSummary())")
        Haptics.play("success")
    }

    func continueGame(playLoading: Bool = true) {
        if playLoading { audio.disc(.loading) }
        VoiceStudio.shared.speak("Loading your game. Disc seeking. Reading save, chapter, voices and sonar.",
                                 character: "Parallel Charlie", interrupt: true)
        if let save = loadSlot(1) {
            apply(save)
            announce("Loaded. Continued. Chapter \(chapterNumber): \(chapter.title). \(room.name). Quest: \(questText).")
        } else {
            startChapter(1, playLoading: false)
        }
        audio.playMusic(theme: musicTheme)
        startBeacons()
        updateSonar()
    }

    // MARK: Movement

    func turn(left: Bool) {
        facing = left ? facing.left : facing.right
        audio.playTone(freq: left ? 440 : 554, seconds: 0.12, gain: 0.2, pan: left ? -0.6 : 0.6)
        Haptics.play("button")
        announce("Turned \(left ? "left" : "right"). Facing \(facing.rawValue). \(wallSummary())")
        updateSonar()
    }

    func move(_ dir: Direction) {
        facing = dir
        let nx = x + dir.dx
        let ny = y + dir.dy
        let r = room
        // Pushable block?
        if let block = currentBlocks().first(where: { $0.x == nx && $0.y == ny }) {
            push(block, dir: dir)
            updateSonar()
            return
        }
        let tile = r.tile(nx, ny)
        if tile == "#" {
            bump(material: tile == "#" ? "wall" : "water")
            updateSonar()
            return
        }
        if let npc = r.npcs.first(where: { $0.x == nx && $0.y == ny }) {
            bump(material: "person")
            announce("\(npc.name) is there. \(npc.line)", character: npc.name)
            updateSonar()
            return
        }
        x = nx; y = ny; steps += 1
        let surface = surfaceAt(x, y)
        audio.footstep(surface: surface)
        Haptics.play("footstep-\(surface)")
        // Door?
        if let door = r.doors.first(where: { $0.x == x && $0.y == y }) {
            enterDoor(door)
            return
        }
        let panelBeforeSpecial = panel
        // Heal point?
        if let heal = r.healPoint, heal.x == x, heal.y == y {
            healParty()
        }
        // Hidden item: one per chapter at a fixed secret tile.
        checkHidden()
        // Random encounter
        if r.encounterRate > 0 && steps % 7 == 0 && Int.random(in: 1...100) <= r.encounterRate {
            startBattle()
            updateSonar()
            return
        }
        status = "\(room.name). Facing \(facing.rawValue). Surface \(surface). \(nearestSummary())"
        if panel == panelBeforeSpecial {
            announce("\(dir.rawValue.capitalized). \(status)")
        } else {
            panel = status
        }
        updateSonar()
    }

    private func bump(material: String) {
        let earcon: String
        switch material {
        case "person": earcon = "person"
        case "stone": earcon = "stone"
        case "metal": earcon = "metalbump"
        case "glass": earcon = "glass"
        case "wood": earcon = "woodbump"
        default: earcon = "wall"
        }
        audio.earcon(earcon)
        Haptics.play("wall")
        announce("Bump. \(material == "person" ? "Someone" : "Wall") to the \(facing.rawValue) in \(room.name).")
    }

    private func enterDoor(_ door: Door) {
        // Major doors get a PS1-style disc seek, like loading the next area.
        let majorWords = ["portal", "kingdom hall", "supermarket", "woolworths", "noel leeming",
                          "hospital", "school", "gate", "garage", "station", "ferry", "airport",
                          "library", "museum", "theatre", "stadium"]
        let doorText = (door.label + " " + room.name).lowercased()
        if majorWords.contains(where: { doorText.contains($0) }) { audio.disc(.majorDoor) }
        audio.earcon(room.name.lowercased().contains("portal") || door.label.lowercased().contains("portal") ? "portal" : "door")
        Haptics.play("door")
        let from = room.name
        roomIndex = door.room
        // Arrive just inside the matching door of the new room.
        let doors = room.doors
        if let back = doors.first(where: { $0.label.lowercased().contains("back") }) ?? doors.first {
            x = min(max(back.x + (back.x == 0 ? 1 : -1), 1), room.width - 2)
            y = back.y
        } else {
            x = 4; y = 3
        }
        audio.footstep(surface: room.surface)
        advanceQuestIfRoomMatches()
        announce("Left \(from). Entered \(room.name) through \(door.label). Surface \(room.surface). Quest: \(questText). \(nearestSummary())")
        updateSonar()
    }

    private func advanceQuestIfRoomMatches() {
        // Quest steps advance as rooms are entered in order; final room
        // completion is via Interact/Complete button.
        if questStep < chapter.quest.count - 1 {
            questStep = min(questStep + 1, roomIndex)
        }
    }

    func completeChapter() {
        audio.disc(.cutscene)
        VoiceStudio.shared.speak("Chapter complete. Disc seeking. Saving progress and unlocking the next chapter.",
                                 character: "Parallel Charlie", interrupt: true)
        completed.insert(chapterNumber)
        unlocked = max(unlocked, min(200, chapterNumber + 1))
        questStep = chapter.quest.count
        inventory["portalkey", default: 0] += 1
        audio.earcon("success")
        Haptics.play("success")
        announce("Chapter \(chapterNumber) complete. Keepsake earned: \(chapter.keepsake). Chapter \(min(200, chapterNumber + 1)) unlocked.", character: "Parallel Charlie")
        saveSlot(1)
    }

    // MARK: Interaction

    func currentBlocks() -> [PushBlock] {
        room.blocks.map { block in
            var b = block
            if let pos = blockPositions[blockKey(block)] { b.x = pos.0; b.y = pos.1 }
            return b
        }
    }

    private func blockKey(_ block: PushBlock) -> String {
        "\(chapterNumber)-\(roomIndex)-\(block.name)"
    }

    private func push(_ block: PushBlock, dir: Direction) {
        let bx = block.x + dir.dx
        let by = block.y + dir.dy
        if room.tile(bx, by) == "#" {
            bump(material: "stone")
            announce("\(block.name) will not move that way. Wall behind it.")
            return
        }
        blockPositions[blockKey(block)] = (bx, by)
        x += dir.dx; y += dir.dy; steps += 1
        audio.earcon("push")
        audio.footstep(surface: room.surface)
        Haptics.play("push")
        announce("Pushed \(block.name) \(dir.rawValue). It scrapes and settles.")
    }

    /// Roster NPCs present in this room, positioned on free tiles.
    func rosterHere() -> [(npc: RosterNPC, x: Int, y: Int)] {
        NPCRoster.npcs(chapter: chapterNumber, room: roomIndex).enumerated().map { i, npc in
            (npc: npc, x: 2 + i * 3, y: 6)
        }
    }

    func encourage() {
        let here = rosterHere()
        guard let target = here.min(by: { distance($0.x, $0.y) < distance($1.x, $1.y) }) else { announce("No one here to encourage right now. \(nearestSummary())", character: "Parallel Charlie"); return }
        let npc = target.npc
        if encouraged.contains(npc.id) {
            announce("\(npc.name) is already encouraged today. \(npc.thanks)", character: npc.name)
            return
        }
        encouraged.insert(npc.id)
        encouragementCount += 1
        gold += npc.rewardGold
        love = min(100, love + 2)
        for i in party.indices { party[i].xp += 10 }
        audio.earcon("success")
        Haptics.play("hug")
        var text = "Charlie and Parallel Charlie encourage \(npc.name), who was feeling \(npc.mood) and needed \(npc.need). \(npc.name): \(npc.thanks) Reward \(npc.rewardGold) gold, 10 XP. Encouraged \(encouragementCount) people."
        if encouragementCount % 10 == 0 {
            gold += 50
            text += " Encouragement quest milestone: \(encouragementCount) people encouraged, bonus 50 gold!"
        }
        announce(text, character: "Parallel Charlie")
    }

    func chat(_ topic: String) {
        let here = rosterHere().map { $0.npc.name }.joined(separator: ", ")
        let reply: String
        switch topic.lowercased() {
        case let t where t.contains("encourage"):
            reply = "Parallel Charlie: Encouragement is our superpower, Charlie. Nearby: \(here). Tap Encourage and watch moods lift."
        case let t where t.contains("portal"):
            reply = "Parallel Charlie: The portal hums near the hose spool, always. Home is one wooden gate away."
        case let t where t.contains("eeffoc") || t.contains("coffee"):
            reply = "Parallel Charlie: Eeffoc round coming up. Kitchen, not supermarket — I have learned."
        case let t where t.contains("sad") || t.contains("worried") || t.contains("scared"):
            reply = "Parallel Charlie: I am your love for life in human form, Charlie. We face frightening days together, one hug at a time."
        case let t where t.contains("saralee") || t.contains("tatare"):
            reply = "Parallel Charlie: Welcome home is coming. No empty chairs, not one. Revelation 21:3-4."
        case let t where t.contains("voice"):
            reply = "Parallel Charlie: More than 53 voices to play with. Settings, Voice selections — cast us all."
        default:
            reply = "Parallel Charlie: Tell me everything, Charlie. Nearby friends \(here) are listening too. Quest: \(questText)."
        }
        chatLog.append("Charlie: \(topic)")
        chatLog.append(reply)
        announce(reply, character: "Parallel Charlie")
    }

    func interact() {
        let r = room
        let fx = x + facing.dx
        let fy = y + facing.dy
        if let npc = r.npcs.first(where: { abs($0.x - x) + abs($0.y - y) <= 1 }) {
            audio.earcon("npc")
            Haptics.play("hug")
            announce("\(npc.name): \(npc.line)", character: npc.name)
            return
        }
        if let chest = r.chests.first(where: { abs($0.x - x) + abs($0.y - y) <= 1 }) {
            openChest(chest)
            return
        }
        if let object = r.objects.first(where: { abs($0.x - x) + abs($0.y - y) <= 1 }) {
            audio.earcon("object")
            if !object.item.isEmpty {
                let id = Items.all.first { $0.name == object.item }?.id ?? "hugtoken"
                inventory[id, default: 0] += 1
            }
            announce("\(object.name). \(object.line)")
            return
        }
        if let heal = r.healPoint, abs(heal.x - x) + abs(heal.y - y) <= 1 {
            healParty()
            return
        }
        if r.shop {
            announce("Shop counter. Open Menu, then Shop, to buy and sell. Gold: \(gold).", character: "Tash")
            return
        }
        _ = fx; _ = fy
        announce("Nothing to interact with here. \(nearestSummary())")
    }

    private func openChest(_ chest: Chest) {
        let key = "\(chapterNumber)-\(roomIndex)-\(chest.x)-\(chest.y)"
        if openedChests.contains(key) {
            announce("Chest is open and empty.")
            return
        }
        openedChests.insert(key)
        gold += chest.gold
        if !chest.item.isEmpty { inventory[chest.item, default: 0] += 1 }
        audio.earcon("chest")
        Haptics.play("success")
        announce("Chest opened. Obtained \(chest.gold) gold\(chest.item.isEmpty ? "" : " and \(Items.def(chest.item).name)"). Gold now \(gold).")
    }

    func healParty() {
        for i in party.indices { party[i].hp = party[i].maxHP }
        body = min(100, body + 20)
        steadiness = min(100, steadiness + 15)
        audio.earcon("heal")
        Haptics.play("hug")
        announce("All healed. Party rested, eeffoc warm, bodies thanked.", character: "Parallel Charlie")
    }

    private func checkHidden() {
        // Secret tile per chapter, deterministic.
        let hx = 2 + (chapterNumber * 3) % max(1, room.width - 4)
        let hy = 2 + (chapterNumber * 5) % max(1, room.height - 4)
        if x == hx && y == hy && !hiddenFound.contains(chapterNumber) {
            hiddenFound.insert(chapterNumber)
            gold += 25
            audio.earcon("success")
            announce("Hidden treasure found in chapter \(chapterNumber)! \(hiddenFound.count) of 200. Plus 25 gold.", character: "Parallel Charlie")
        }
    }

    // MARK: Scan / listen / examine

    func distance(_ ex: Int, _ ey: Int) -> Int { abs(ex - x) + abs(ey - y) }

    func bearing(_ ex: Int, _ ey: Int) -> String {
        let dx = ex - x, dy = ey - y
        if dx == 0 && dy == 0 { return "here" }
        var parts: [String] = []
        if dy < 0 { parts.append("north") }
        if dy > 0 { parts.append("south") }
        if dx > 0 { parts.append("east") }
        if dx < 0 { parts.append("west") }
        return parts.joined(separator: "-")
    }

    func scan() -> String {
        let r = room
        var lines: [(Int, String)] = []
        for npc in r.npcs { lines.append((distance(npc.x, npc.y), "\(npc.name), person, \(distance(npc.x, npc.y)) steps \(bearing(npc.x, npc.y))")) }
        for entry in rosterHere() { lines.append((distance(entry.x, entry.y), "\(entry.npc.name), feeling \(entry.npc.mood), needs \(entry.npc.need), \(distance(entry.x, entry.y)) steps \(bearing(entry.x, entry.y))")) }
        for door in r.doors { lines.append((distance(door.x, door.y), "\(door.label), door, \(distance(door.x, door.y)) steps \(bearing(door.x, door.y))")) }
        for object in r.objects { lines.append((distance(object.x, object.y), "\(object.name), object, \(distance(object.x, object.y)) steps \(bearing(object.x, object.y))")) }
        for chest in r.chests { lines.append((distance(chest.x, chest.y), "Chest, \(distance(chest.x, chest.y)) steps \(bearing(chest.x, chest.y))")) }
        for block in currentBlocks() { lines.append((distance(block.x, block.y), "\(block.name), pushable, \(distance(block.x, block.y)) steps \(bearing(block.x, block.y))")) }
        if let heal = r.healPoint { lines.append((distance(heal.x, heal.y), "Healing point, \(distance(heal.x, heal.y)) steps \(bearing(heal.x, heal.y))")) }
        let sorted = lines.sorted { $0.0 < $1.0 }.map { $0.1 }
        let text = sorted.isEmpty ? "Scan: nothing nearby in \(r.name)." : "Scan, nearest first. " + sorted.joined(separator: ". ") + "."
        announce(text)
        return text
    }

    func nearestSummary() -> String {
        let r = room
        var bits: [String] = []
        if let npc = r.npcs.min(by: { distance($0.x, $0.y) < distance($1.x, $1.y) }) {
            bits.append("\(npc.name) \(distance(npc.x, npc.y)) steps \(bearing(npc.x, npc.y))")
        }
        if let door = r.doors.min(by: { distance($0.x, $0.y) < distance($1.x, $1.y) }) {
            bits.append("Door \(door.label) \(distance(door.x, door.y)) steps \(bearing(door.x, door.y))")
        }
        return bits.isEmpty ? "" : bits.joined(separator: ". ") + "."
    }

    func examine() {
        announce("\(room.name). Surface \(room.surface). Facing \(facing.rawValue). \(wallSummary()) \(nearestSummary()) Quest: \(questText).")
    }

    func listen() {
        audio.earcon("doorbeacon")
        announce("Listening. \(wallSummary()) Door beacon \(nearestDoorText()). Surface \(room.surface).")
    }

    private func nearestDoorText() -> String {
        guard let door = room.doors.min(by: { distance($0.x, $0.y) < distance($1.x, $1.y) }) else { return "none" }
        return "\(door.label), \(distance(door.x, door.y)) steps \(bearing(door.x, door.y))"
    }

    func surfaceAt(_ px: Int, _ py: Int) -> String {
        let tile = room.tile(px, py)
        switch tile {
        case ",": return "wood"
        case ":": return "tiles"
        case "~": return "grass"
        case "%": return "bark chips"
        case "=": return "concrete"
        case "-": return "metal plate"
        case "r": return "ramp boards"
        case "W": return "water"
        default: return room.surface
        }
    }

    // MARK: Sonar

    func wallDistance(_ dir: Direction) -> Int {
        for d in 1...20 {
            if room.tile(x + dir.dx * d, y + dir.dy * d) == "#" { return d }
        }
        return 99
    }

    func wallSummary() -> String {
        func one(_ dir: Direction, _ label: String) -> String {
            let d = wallDistance(dir)
            return "\(label) \(d > sonarRange ? "beyond \(sonarRange) steps" : "\(d) step\(d == 1 ? "" : "s")")"
        }
        return "Manamon sonar: north wall 220 hertz \(one(.north, "north")); east wall 880 hertz right ear \(one(.east, "east")); south wall 147 hertz \(one(.south, "south")); west wall 440 hertz left ear \(one(.west, "west"))."
    }

    func updateSonar() {
        audio.updateSonar(north: wallDistance(.north), east: wallDistance(.east),
                          south: wallDistance(.south), west: wallDistance(.west),
                          surface: room.surface, range: sonarRange, enabled: sonarOn)
    }

    private func startBeacons() {
        beaconTimer?.invalidate()
        beaconTimer = Timer.scheduledTimer(withTimeInterval: 2.2, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if let door = self.room.doors.min(by: { self.distance($0.x, $0.y) < self.distance($1.x, $1.y) }) {
                let d = self.distance(door.x, door.y)
                if d <= 6 {
                    self.audio.playTone(freq: 1046, seconds: 0.1,
                                        gain: Float(0.16 / Double(max(1, d))),
                                        pan: Float(max(-1, min(1, door.x - self.x))) * 0.7)
                }
            }
        }
    }

    // MARK: Battle (gentle, compassionate: worries, not monsters)

    func startBattle() {
        let enemies = ["Frightening News", "Cyber Worry", "Queue Grumble", "Sleepless Night", "Old Lie in New Words"]
        let enemy = enemies[chapterNumber % enemies.count]
        let level = 3 + chapterNumber / 10
        battle = BattleState(enemy: enemy, enemyLevel: level,
                             enemyHP: 20 + level * 4, enemyMaxHP: 20 + level * 4,
                             log: "A wild \(enemy) appeared, level \(level). Charlie and Parallel Charlie stand together.")
        audio.disc(.cutscene)
        audio.earcon("battle")
        Haptics.play("battle")
        announce(battle!.log, character: "Parallel Charlie")
    }

    func battleMove(_ move: String) {
        guard var b = battle else { return }
        if move == "Flee" {
            battle = nil
            audio.earcon("door")
            announce("Makes a break for it. Escaped safely, hug intact.", character: "Parallel Charlie")
            return
        }
        let power: Int
        switch move {
        case "Hug": power = 10 + love / 10
        case "Eeffoc Splash": power = 8 + body / 10
        case "Steady Breath": power = 7 + steadiness / 10
        default: power = 9 + courage / 10
        }
        let damage = power + Int.random(in: 0...6)
        b.enemyHP -= damage
        audio.earcon("hit")
        Haptics.play("hit")
        if b.enemyHP <= 0 {
            let xp = 20 + b.enemyLevel * 5
            let won = 10 + b.enemyLevel * 3
            gold += won
            for i in party.indices {
                party[i].xp += xp
                if party[i].xp >= party[i].level * 50 {
                    party[i].level += 1
                    party[i].maxHP += 6
                    party[i].hp = party[i].maxHP
                }
            }
            battle = nil
            audio.earcon("success")
            announce("Victory. \(move) did \(damage). \(b.enemy) melted into a small, manageable thought. Gained \(xp) XP and \(won) gold.", character: "Parallel Charlie")
            return
        }
        let counter = Int.random(in: 2...7)
        if party.indices.contains(0) { party[0].hp = max(1, party[0].hp - counter) }
        b.log = "\(move) did \(damage). \(b.enemy) HP \(b.enemyHP) of \(b.enemyMaxHP). It worries back for \(counter). Charlie HP \(party.first?.hp ?? 0)."
        battle = b
        announce(b.log, character: "Parallel Charlie")
    }

    // MARK: Shop / items

    func buy(_ item: ItemDef) {
        guard gold >= item.price else {
            audio.earcon("error")
            announce("Not enough gold for \(item.name). Gold \(gold), price \(item.price).", character: "Tash")
            return
        }
        gold -= item.price
        inventory[item.id, default: 0] += 1
        audio.earcon("object")
        announce("Bought \(item.name) for \(item.price) gold. Gold now \(gold).", character: "Tash")
    }

    func sell(_ item: ItemDef) {
        guard (inventory[item.id] ?? 0) > 0, item.price > 0 else {
            announce("Cannot sell \(item.name).", character: "Tash")
            return
        }
        inventory[item.id, default: 0] -= 1
        gold += item.price / 2
        announce("Sold \(item.name) for \(item.price / 2) gold. Gold now \(gold).", character: "Tash")
    }

    func useItem(_ item: ItemDef) {
        guard (inventory[item.id] ?? 0) > 0 else { announce("You do not have \(item.name)."); return }
        inventory[item.id, default: 0] -= 1
        switch item.id {
        case "eeffoc": body = min(100, body + 15); love = min(100, love + 5)
        case "water": steadiness = min(100, steadiness + 15)
        case "gum": courage = min(100, courage + 10)
        case "snack":
            for i in party.indices { party[i].hp = min(party[i].maxHP, party[i].hp + 15) }
        case "blanket": healParty(); return
        default: break
        }
        audio.earcon("heal")
        announce("Used \(item.name). \(item.detail) Steadiness \(steadiness), courage \(courage), love for life \(love), body comfort \(body).")
    }

    // MARK: Save slots

    func saveSlot(_ slot: Int) {
        let save = SaveState(chapter: chapterNumber, room: roomIndex, x: x, y: y,
                             facing: facing.rawValue, questStep: questStep, gold: gold,
                             inventory: inventory, party: party,
                             completed: Array(completed), unlocked: unlocked,
                             steadiness: steadiness, courage: courage, love: love, body: body,
                             openedChests: Array(openedChests), steps: steps,
                             hiddenFound: Array(hiddenFound))
        if let data = try? JSONEncoder().encode(save) {
            UserDefaults.standard.set(data, forKey: "pb-native-save-\(slot)")
        }
announce("Saved in slot \(slot). Chapter \(chapterNumber), \(room.name).", character: "Parallel Charlie")
    }

    func loadSlot(_ slot: Int) -> SaveState? {
        guard let data = UserDefaults.standard.data(forKey: "pb-native-save-\(slot)") else { return nil }
        return try? JSONDecoder().decode(SaveState.self, from: data)
    }

    func apply(_ save: SaveState) {
        chapterNumber = save.chapter; roomIndex = save.room; x = save.x; y = save.y
        facing = Direction(rawValue: save.facing) ?? .east
        questStep = save.questStep; gold = save.gold; inventory = save.inventory
        party = save.party; completed = Set(save.completed); unlocked = save.unlocked
        steadiness = save.steadiness; courage = save.courage; love = save.love; body = save.body
        openedChests = Set(save.openedChests); steps = save.steps; hiddenFound = Set(save.hiddenFound)
        battle = nil
        audio.playMusic(theme: musicTheme)
        startBeacons()
        updateSonar()
    }

    func slotSummary(_ slot: Int) -> String {
        guard let save = loadSlot(slot) else { return "Slot \(slot): empty" }
        return "Slot \(slot): chapter \(save.chapter), gold \(save.gold), steps \(save.steps)"
    }
}
