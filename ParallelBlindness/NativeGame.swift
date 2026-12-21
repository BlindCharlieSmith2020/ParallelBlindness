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
    private let audio = NativeAudio.shared
    /// Joyomon-style navigation settings, persisted. Quiet steps is
    /// the default: footsteps, sonar and beacons carry ordinary
    /// walking, speech only for useful changes.
    @Published var stepAnnouncements: String = UserDefaults.standard.string(forKey: "pb-step-announcements") ?? "Quiet Joyomon" {
        didSet { UserDefaults.standard.set(stepAnnouncements, forKey: "pb-step-announcements") }
    }
    @Published var beaconsOn: Bool = UserDefaults.standard.object(forKey: "pb-beacons-on") as? Bool ?? true {
        didSet { UserDefaults.standard.set(beaconsOn, forKey: "pb-beacons-on"); refreshNavigationAudio() }
    }
    @Published var beaconVolume: Double = UserDefaults.standard.object(forKey: "pb-beacon-volume") as? Double ?? 0.8 {
        didSet { UserDefaults.standard.set(beaconVolume, forKey: "pb-beacon-volume"); refreshNavigationAudio() }
    }
    @Published var beaconRange: Int = UserDefaults.standard.object(forKey: "pb-beacon-range") as? Int ?? 10 {
        didSet { UserDefaults.standard.set(beaconRange, forKey: "pb-beacon-range"); refreshNavigationAudio() }
    }
    var navigationActive = false
    private var lastSurface = ""
    private var lastNearbyKey = ""
    private var lastBumpText = ""
    private var lastBumpAt = Date.distantPast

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

    func startChapter(_ n: Int, playLoading: Bool = true, completion: (() -> Void)? = nil) {
        guard n <= unlocked else {
            announce("Chapter \(n) is locked. Finish chapter \(unlocked) first.", character: "Parallel Charlie")
            audio.earcon("error")
            return
        }
        let perform = { [weak self] in
            guard let self else { return }
            self.chapterNumber = n
            self.roomIndex = 0
            self.x = 4; self.y = 3; self.facing = .east; self.questStep = 0
            self.battle = nil
            self.navigationActive = true
            self.audio.start()
            self.audio.playMusic(theme: self.musicTheme)
            self.refreshNavigationAudio()
            let c = self.chapter
            self.announce("Chapter \(n): \(c.title). \(self.room.name). Quest: \(self.questText). Facing east. \(self.wallSummary())")
            Haptics.play("success")
            completion?()
        }
        // Every load as slow as a PS1: the chapter only appears
        // when the disc load finishes (pace in Settings).
        if playLoading {
            let title = ChapterCatalogue.all.first { $0.number == n }?.title ?? ""
            DiscLoader.shared.run(moment: .loading,
                                  label: "Loading chapter \(n)\(title.isEmpty ? "" : ", \(title)"). Preparing rooms, voices and sonar.",
                                  completion: perform)
        } else {
            perform()
        }
    }

    func continueGame(playLoading: Bool = true, completion: (() -> Void)? = nil) {
        let perform = { [weak self] in
            guard let self else { return }
            if let save = self.loadSlot(1) {
                self.apply(save)
                self.announce("Continued. Chapter \(self.chapterNumber): \(self.chapter.title). \(self.room.name). Quest: \(self.questText).")
                self.audio.playMusic(theme: self.musicTheme)
                self.refreshNavigationAudio()
                completion?()
            } else {
                self.startChapter(1, playLoading: false, completion: completion)
            }
        }
        if playLoading {
            DiscLoader.shared.run(moment: .loading,
                                  label: "Loading your game. Reading save, chapter, voices and sonar.",
                                  completion: perform)
        } else {
            perform()
        }
    }

    // MARK: Movement

    func turn(left: Bool) {
        if DiscLoader.shared.rejectIfLoading(source: "Turn") { return }
        facing = left ? facing.left : facing.right
        audio.playTone(freq: left ? 440 : 554, seconds: 0.12, gain: 0.2, pan: left ? -0.6 : 0.6)
        Haptics.play("button")
        let ahead = wallDistance(facing)
        announce("Facing \(facing.rawValue). Wall ahead \(ahead > sonarRange ? "beyond \(sonarRange) steps" : "\(ahead) step\(ahead == 1 ? "" : "s")").")
        refreshNavigationAudio()
    }

    /// One stride. Returns true when the step happened (including
    /// through a door or into battle), false on a bump, so hold-to-
    /// walk input stops cleanly instead of grinding into a wall.
    @discardableResult
    func move(_ dir: Direction) -> Bool {
        if DiscLoader.shared.rejectIfLoading(source: "Move \(dir.rawValue)") { return false }
        facing = dir
        let nx = x + dir.dx
        let ny = y + dir.dy
        let r = room
        // Pushable block?
        if let block = currentBlocks().first(where: { $0.x == nx && $0.y == ny }) {
            let moved = push(block, dir: dir)
            refreshNavigationAudio()
            return moved
        }
        let tile = r.tile(nx, ny)
        if tile == "#" {
            bump(material: wallMaterial(), what: "Wall")
            refreshNavigationAudio()
            return false
        }
        if let npc = r.npcs.first(where: { $0.x == nx && $0.y == ny }) {
            bump(material: "person", what: npc.name, hint: "Press Interact to talk.")
            refreshNavigationAudio()
            return false
        }
        if let entry = rosterHere().first(where: { $0.x == nx && $0.y == ny }) {
            bump(material: "person", what: entry.npc.name,
                 hint: "Feeling \(entry.npc.mood), needs \(entry.npc.need). Press Encourage.")
            refreshNavigationAudio()
            return false
        }
        if let chest = r.chests.first(where: { $0.x == nx && $0.y == ny }) {
            _ = chest
            bump(material: "wood", what: "Chest", hint: "Press Interact to open it.")
            refreshNavigationAudio()
            return false
        }
        if let object = r.objects.first(where: { $0.x == nx && $0.y == ny }) {
            bump(material: material(forName: object.name), what: object.name,
                 hint: "Press Interact.")
            refreshNavigationAudio()
            return false
        }
        if let heal = r.healPoint, heal.x == nx, heal.y == ny {
            bump(material: "glass", what: "Healing point", hint: "Press Interact to rest and heal.")
            refreshNavigationAudio()
            return false
        }
        if r.shop, nx == shopCounter.x, ny == shopCounter.y {
            bump(material: "wood", what: "Shop counter", hint: "Press Interact, or Menu then Shop.")
            refreshNavigationAudio()
            return false
        }
        let previousSurface = surfaceAt(x, y)
        x = nx; y = ny; steps += 1
        let surface = surfaceAt(x, y)
        audio.footstep(surface: surface)
        Haptics.play("footstep-\(surface)")
        // Door?
        if let door = r.doors.first(where: { $0.x == x && $0.y == y }) {
            enterDoor(door)
            return true
        }
        let panelBeforeSpecial = panel
        checkHidden()
        if r.encounterRate > 0 && steps % 7 == 0 && Int.random(in: 1...100) <= r.encounterRate {
            startBattle()
            refreshNavigationAudio()
            return true
        }
        status = "\(room.name). Facing \(facing.rawValue). Surface \(surface). \(nearestSummary())"
        if panel != panelBeforeSpecial {
            panel = status
        } else if stepAnnouncements == "Every step" {
            announce("\(dir.rawValue.capitalized). \(status)")
        } else {
            // Quiet Joyomon steps: the footstep, sonar and beacons
            // answer every stride; speech only when something useful
            // changed — a new surface underfoot, or someone/something
            // newly beside you.
            panel = status
            let nearby = nearbyInteractable()
            if surface != previousSurface && surface != lastSurface {
                announce("\(surface.capitalized) underfoot. Facing \(facing.rawValue).")
            } else if let nearby, nearby.key != lastNearbyKey {
                announce("\(nearby.text) beside you. Press Interact.")
            }
            lastNearbyKey = nearby?.key ?? ""
        }
        lastSurface = surface
        refreshNavigationAudio()
        return true
    }

    private func nearbyInteractable() -> (key: String, text: String)? {
        let r = room
        if let npc = r.npcs.first(where: { distance($0.x, $0.y) == 1 }) {
            return ("npc-\(npc.name)", npc.name)
        }
        if let entry = rosterHere().first(where: { distance($0.x, $0.y) == 1 }) {
            return ("roster-\(entry.npc.id)", "\(entry.npc.name), feeling \(entry.npc.mood)")
        }
        if r.chests.contains(where: { distance($0.x, $0.y) == 1 }) {
            return ("chest", "A chest")
        }
        if let heal = r.healPoint, distance(heal.x, heal.y) == 1 {
            return ("heal", "The healing point")
        }
        if r.shop, distance(shopCounter.x, shopCounter.y) == 1 {
            return ("shop", "The shop counter")
        }
        if let door = r.doors.first(where: { distance($0.x, $0.y) == 1 }) {
            return ("door-\(door.label)", "Door, \(door.label)")
        }
        return nil
    }

    /// Where the shop counter stands in a shop room.
    var shopCounter: (x: Int, y: Int) { (x: 8, y: 1) }

    private func wallMaterial() -> String {
        let text = (room.name + " " + room.surface).lowercased()
        if text.contains("garage") || text.contains("metal") { return "metal" }
        if text.contains("supermarket") || text.contains("woolworths") || text.contains("noel") { return "glass" }
        if text.contains("ramp") || text.contains("wood") || text.contains("gate") { return "wood" }
        if text.contains("concrete") || text.contains("park") || text.contains("grass") { return "stone" }
        return "wall"
    }

    private func material(forName name: String) -> String {
        let n = name.lowercased()
        if n.contains("stone") || n.contains("concrete") || n.contains("brick") { return "stone" }
        if n.contains("metal") || n.contains("gate") || n.contains("car") { return "metal" }
        if n.contains("glass") || n.contains("window") { return "glass" }
        return "wood"
    }

    private func bump(material: String, what: String = "Wall", hint: String = "") {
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
        let text = "\(what) to the \(facing.rawValue).\(hint.isEmpty ? "" : " \(hint)")"
        status = text
        panel = text
        // Joyomon rule: the earcon and haptic answer every bump, but
        // the same spoken bump is not repeated within 1.5 seconds.
        let now = Date()
        if text != lastBumpText || now.timeIntervalSince(lastBumpAt) > 1.5 {
            lastBumpText = text
            lastBumpAt = now
            if autoSpeak { VoiceStudio.shared.speak(text, character: "Narrator", interrupt: true) }
        }
    }

    private func enterDoor(_ door: Door) {
        // Every door is a disc load, as slow as a PS1: major doors
        // (portal, hall, supermarket…) load longest, ordinary room
        // doors still take their proper seek-and-read time. The
        // next room only appears when the load finishes; music
        // keeps playing underneath.
        let majorWords = ["portal", "kingdom hall", "supermarket", "woolworths", "noel leeming",
                          "hospital", "school", "gate", "garage", "station", "ferry", "airport",
                          "library", "museum", "theatre", "stadium"]
        let doorText = (door.label + " " + room.name).lowercased()
        let major = majorWords.contains { doorText.contains($0) }
        let from = room.name
        let fromIndex = roomIndex
        let portal = room.name.lowercased().contains("portal") || door.label.lowercased().contains("portal")
        DiscLoader.shared.run(moment: .majorDoor,
                              label: "Loading through \(door.label) from \(from).",
                              authenticDuration: major ? 5.0 : 3.0) { [weak self] in
            guard let self else { return }
            self.audio.earcon(portal ? "portal" : "door")
            Haptics.play("door")
            self.roomIndex = door.room
            // Arrive just inside the matching door — the one that
            // leads back to the room we came from — facing into the
            // new room, never on the door tile itself, so walking
            // on does not immediately retrigger it and turning back
            // is one predictable step.
            let doors = self.room.doors
            if let match = doors.first(where: { $0.room == fromIndex }) ?? doors.first {
                if match.x == 0 {
                    self.x = 1; self.y = match.y; self.facing = .east
                } else if match.x >= self.room.width - 1 {
                    self.x = self.room.width - 2; self.y = match.y; self.facing = .west
                } else if match.y == 0 {
                    self.x = match.x; self.y = 1; self.facing = .south
                } else if match.y >= self.room.height - 1 {
                    self.x = match.x; self.y = self.room.height - 2; self.facing = .north
                } else {
                    self.x = match.x; self.y = match.y
                }
            } else {
                self.x = 4; self.y = 3
            }
            self.lastSurface = self.surfaceAt(self.x, self.y)
            self.lastNearbyKey = ""

            self.audio.footstep(surface: self.room.surface)
            self.advanceQuestIfRoomMatches()
            self.announce("Left \(from). Entered \(self.room.name) through \(door.label). Facing \(self.facing.rawValue). Surface \(self.room.surface). Quest: \(self.questText). \(self.nearestSummary())")
            self.refreshNavigationAudio()
        }
    }

    private func advanceQuestIfRoomMatches() {
        // Quest steps advance as rooms are entered in order; final room
        // completion is via Interact/Complete button.
        if questStep < chapter.quest.count - 1 {
            questStep = min(questStep + 1, roomIndex)
        }
    }

    func completeChapter() {
        if DiscLoader.shared.rejectIfLoading(source: "Complete chapter") { return }
        let finished = chapterNumber
        DiscLoader.shared.run(moment: .cutscene,
                              label: "Chapter complete cutscene. Saving progress and unlocking the next chapter.") { [weak self] in
            guard let self else { return }
            self.completed.insert(finished)
            self.unlocked = max(self.unlocked, min(200, finished + 1))
            self.questStep = self.chapter.quest.count
            self.inventory["portalkey", default: 0] += 1
            self.audio.earcon("success")
            Haptics.play("success")
            self.announce("Chapter \(finished) complete. Keepsake earned: \(self.chapter.keepsake). Chapter \(min(200, finished + 1)) unlocked.", character: "Parallel Charlie")
            self.saveSlot(1, announceSave: false)
        }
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

    @discardableResult
    private func push(_ block: PushBlock, dir: Direction) -> Bool {
        let bx = block.x + dir.dx
        let by = block.y + dir.dy
        if room.tile(bx, by) == "#" || room.doors.contains(where: { $0.x == bx && $0.y == by }) {
            bump(material: "stone", what: block.name, hint: "It will not move that way.")
            return false
        }
        blockPositions[blockKey(block)] = (bx, by)
        x += dir.dx; y += dir.dy; steps += 1
        audio.earcon("push")
        audio.footstep(surface: room.surface)
        Haptics.play("push")
        announce("Pushed \(block.name) \(dir.rawValue). It scrapes and settles.")
        return true
    }

    /// Roster NPCs present in this room, positioned on free tiles.
    func rosterHere() -> [(npc: RosterNPC, x: Int, y: Int)] {
        NPCRoster.npcs(chapter: chapterNumber, room: roomIndex).enumerated().map { i, npc in
            (npc: npc, x: 2 + i * 3, y: 6)
        }
    }

    func encourage() {
        if DiscLoader.shared.rejectIfLoading(source: "Encourage") { return }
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
        if DiscLoader.shared.rejectIfLoading(source: "Chat") { return }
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
        if DiscLoader.shared.rejectIfLoading(source: "Interact") { return }
        let r = room
        let fx = x + facing.dx
        let fy = y + facing.dy
        if let entry = rosterHere().first(where: { abs($0.x - x) + abs($0.y - y) <= 1 }) {
            audio.earcon("npc")
            Haptics.play("hug")
            announce("\(entry.npc.name) is feeling \(entry.npc.mood) and needs \(entry.npc.need). Press Encourage to lift their day.", character: entry.npc.name)
            return
        }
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

    /// The chapter's hidden treasure tile: deterministic, on a free
    /// floor tile (never inside a wall, door, person or chest), so
    /// its beacon can always be walked to.
    func hiddenTile() -> (x: Int, y: Int)? {
        guard !hiddenFound.contains(chapterNumber) else { return nil }
        let r = room
        let occupied = Set(r.npcs.map { "\($0.x),\($0.y)" }
            + rosterHere().map { "\($0.x),\($0.y)" }
            + r.objects.map { "\($0.x),\($0.y)" }
            + r.chests.map { "\($0.x),\($0.y)" }
            + r.doors.map { "\($0.x),\($0.y)" }
            + currentBlocks().map { "\($0.x),\($0.y)" })
        let startX = 2 + (chapterNumber * 3) % max(1, r.width - 4)
        let startY = 2 + (chapterNumber * 5) % max(1, r.height - 4)
        for dy in 0..<r.height {
            for dx in 0..<r.width {
                let hx = 1 + (startX + dx) % max(1, r.width - 2)
                let hy = 1 + (startY + dy) % max(1, r.height - 2)
                if r.tile(hx, hy) != "#" && !occupied.contains("\(hx),\(hy)") {
                    return (hx, hy)
                }
            }
        }
        return nil
    }

    private func checkHidden() {
        guard let tile = hiddenTile(), x == tile.x, y == tile.y else { return }
        hiddenFound.insert(chapterNumber)
        gold += 25
        audio.earcon("success")
        announce("Hidden treasure found in chapter \(chapterNumber)! \(hiddenFound.count) of 200. Plus 25 gold.", character: "Parallel Charlie")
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
        if DiscLoader.shared.rejectIfLoading(source: "Scan") { return DiscLoader.shared.text }
        let r = room
        var lines: [(Int, String)] = []
        for npc in r.npcs { lines.append((distance(npc.x, npc.y), "\(npc.name), person, \(distance(npc.x, npc.y)) steps \(bearing(npc.x, npc.y))")) }
        for entry in rosterHere() { lines.append((distance(entry.x, entry.y), "\(entry.npc.name), feeling \(entry.npc.mood), needs \(entry.npc.need), \(distance(entry.x, entry.y)) steps \(bearing(entry.x, entry.y))")) }
        for door in r.doors { lines.append((distance(door.x, door.y), "\(door.label), door, \(distance(door.x, door.y)) steps \(bearing(door.x, door.y))")) }
        for object in r.objects { lines.append((distance(object.x, object.y), "\(object.name), object, \(distance(object.x, object.y)) steps \(bearing(object.x, object.y))")) }
        for chest in r.chests { lines.append((distance(chest.x, chest.y), "Chest, \(distance(chest.x, chest.y)) steps \(bearing(chest.x, chest.y))")) }
        for block in currentBlocks() { lines.append((distance(block.x, block.y), "\(block.name), pushable, \(distance(block.x, block.y)) steps \(bearing(block.x, block.y))")) }
        if let heal = r.healPoint { lines.append((distance(heal.x, heal.y), "Healing point, \(distance(heal.x, heal.y)) steps \(bearing(heal.x, heal.y))")) }
        if r.shop { lines.append((distance(shopCounter.x, shopCounter.y), "Shop counter, \(distance(shopCounter.x, shopCounter.y)) steps \(bearing(shopCounter.x, shopCounter.y))")) }
        if let hidden = hiddenTile() { lines.append((distance(hidden.x, hidden.y), "Hidden treasure hum, \(distance(hidden.x, hidden.y)) steps \(bearing(hidden.x, hidden.y))")) }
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

    func examine() { whereAmI() }

    /// "Where am I?" — the locating readout Charlie asked for:
    /// room, facing, surface, position between the walls, what is
    /// directly ahead, and the nearest door, person and object with
    /// steps and bearing. One press, no hunting: touch button,
    /// single tap on the game area, keyboard X or I, DualSense L3.
    func whereAmI() {
        if DiscLoader.shared.rejectIfLoading(source: "Where am I") { return }
        let r = room
        let surface = surfaceAt(x, y)
        let north = wallDistance(.north), east = wallDistance(.east)
        let south = wallDistance(.south), west = wallDistance(.west)
        func steps(_ d: Int) -> String { "\(d) step\(d == 1 ? "" : "s")" }
        var parts: [String] = []
        parts.append("You are in \(r.name), facing \(facing.rawValue), on \(surface).")
        parts.append("Position: \(steps(x)) east of the west wall, \(steps(y)) south of the north wall, in a room \(max(0, r.width - 2)) steps wide and \(max(0, r.height - 2)) steps deep.")
        parts.append("Walls: north \(steps(north)), east \(steps(east)), south \(steps(south)), west \(steps(west)).")
        parts.append("Directly ahead: \(aheadText()).")
        if let door = r.doors.min(by: { distance($0.x, $0.y) < distance($1.x, $1.y) }) {
            parts.append("Nearest door: \(door.label), \(steps(distance(door.x, door.y))) \(bearing(door.x, door.y)).")
        }
        let people: [(name: String, x: Int, y: Int)] =
            r.npcs.map { ($0.name, $0.x, $0.y) } + rosterHere().map { ($0.npc.name, $0.x, $0.y) }
        if let person = people.min(by: { distance($0.x, $0.y) < distance($1.x, $1.y) }) {
            parts.append("Nearest person: \(person.name), \(steps(distance(person.x, person.y))) \(bearing(person.x, person.y)).")
        }
        var things: [(name: String, x: Int, y: Int)] = r.objects.map { ($0.name, $0.x, $0.y) }
        things += r.chests.map { ("Chest", $0.x, $0.y) }
        things += currentBlocks().map { ($0.name, $0.x, $0.y) }
        if let heal = r.healPoint { things.append(("Healing point", heal.x, heal.y)) }
        if r.shop { things.append(("Shop counter", shopCounter.x, shopCounter.y)) }
        if let thing = things.min(by: { distance($0.x, $0.y) < distance($1.x, $1.y) }) {
            parts.append("Nearest thing: \(thing.name), \(steps(distance(thing.x, thing.y))) \(bearing(thing.x, thing.y)).")
        }
        if let hidden = hiddenTile() {
            parts.append("Hidden treasure hum: \(steps(distance(hidden.x, hidden.y))) \(bearing(hidden.x, hidden.y)).")
        }
        parts.append("Quest: \(questText).")
        audio.earcon("object")
        Haptics.play("button")
        announce(parts.joined(separator: " "))
        refreshNavigationAudio()
    }

    /// What stands on the tile directly ahead, in words.
    func aheadText() -> String {
        let ax = x + facing.dx
        let ay = y + facing.dy
        let r = room
        if let door = r.doors.first(where: { $0.x == ax && $0.y == ay }) {
            return "door, \(door.label). Walk \(facing.rawValue) to go through"
        }
        if let npc = r.npcs.first(where: { $0.x == ax && $0.y == ay }) {
            return "\(npc.name). Press Interact to talk"
        }
        if let entry = rosterHere().first(where: { $0.x == ax && $0.y == ay }) {
            return "\(entry.npc.name), feeling \(entry.npc.mood). Press Encourage"
        }
        if r.chests.contains(where: { $0.x == ax && $0.y == ay }) {
            return "a chest. Press Interact to open it"
        }
        if let object = r.objects.first(where: { $0.x == ax && $0.y == ay }) {
            return object.name
        }
        if let heal = r.healPoint, heal.x == ax, heal.y == ay {
            return "the healing point. Press Interact to rest"
        }
        if r.shop, ax == shopCounter.x, ay == shopCounter.y {
            return "the shop counter"
        }
        if let block = currentBlocks().first(where: { $0.x == ax && $0.y == ay }) {
            return "\(block.name), pushable"
        }
        if r.tile(ax, ay) == "#" {
            return "a wall, \(wallMaterial())"
        }
        return "open \(surfaceAt(ax, ay)), \(wallDistance(facing)) steps to the \(facing.rawValue) wall"
    }

    func listen() {
        if DiscLoader.shared.rejectIfLoading(source: "Listen") { return }
        refreshNavigationAudio()
        announce("Listening. \(wallSummary()) Beacons sing from people, doors, chests, healing, shops and objects — pan and loudness follow where they stand. Nearest door \(nearestDoorText()). Surface \(room.surface).")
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

    func updateSonar() { refreshNavigationAudio() }

    /// Sonar plus looped beacons, refreshed after every step, turn
    /// and room change so pan and loudness always tell the truth.
    func refreshNavigationAudio() {
        audio.updateSonar(north: wallDistance(.north), east: wallDistance(.east),
                          south: wallDistance(.south), west: wallDistance(.west),
                          surface: room.surface, range: sonarRange, enabled: sonarOn)
        audio.updateBeacons(beaconVoices())
    }

    struct BeaconSource {
        let id: String; let kind: String; let name: String; let x: Int; let y: Int
    }

    func beaconSources() -> [BeaconSource] {
        let r = room
        var out: [BeaconSource] = []
        for npc in r.npcs { out.append(BeaconSource(id: "npc-\(npc.name)-\(npc.x)-\(npc.y)", kind: "loop_npc", name: npc.name, x: npc.x, y: npc.y)) }
        for entry in rosterHere() { out.append(BeaconSource(id: "roster-\(entry.npc.id)", kind: "loop_npc", name: entry.npc.name, x: entry.x, y: entry.y)) }
        for door in r.doors { out.append(BeaconSource(id: "door-\(door.room)-\(door.x)-\(door.y)", kind: "loop_door", name: door.label, x: door.x, y: door.y)) }
        for chest in r.chests {
            let key = "\(chapterNumber)-\(roomIndex)-\(chest.x)-\(chest.y)"
            if !openedChests.contains(key) {
                out.append(BeaconSource(id: "chest-\(chest.x)-\(chest.y)", kind: "loop_chest", name: "Chest", x: chest.x, y: chest.y))
            }
        }
        if let hidden = hiddenTile() {
            out.append(BeaconSource(id: "hidden-\(chapterNumber)", kind: "loop_chest", name: "Hidden treasure", x: hidden.x, y: hidden.y))
        }
        if let heal = r.healPoint { out.append(BeaconSource(id: "heal", kind: "loop_healing", name: "Healing point", x: heal.x, y: heal.y)) }
        if r.shop { out.append(BeaconSource(id: "shop", kind: "loop_shop", name: "Shop counter", x: shopCounter.x, y: shopCounter.y)) }
        for object in r.objects { out.append(BeaconSource(id: "object-\(object.name)-\(object.x)-\(object.y)", kind: "loop_object", name: object.name, x: object.x, y: object.y)) }
        for block in currentBlocks() { out.append(BeaconSource(id: "block-\(block.name)", kind: "loop_object", name: block.name, x: block.x, y: block.y)) }
        return out
    }

    /// Joyomon selection: nearest first, at most 12 voices, and the
    /// nearest of every kind always kept so a healing bell is never
    /// crowded out. Pan is the east/west share of the offset;
    /// volume falls with distance and swells approaching.
    func beaconVoices() -> [(id: String, kind: String, pan: Float, volume: Float)] {
        guard navigationActive, beaconsOn, battle == nil else { return [] }
        let range = max(4, min(16, beaconRange))
        let inRange = beaconSources()
            .map { (source: $0, dist: distance($0.x, $0.y)) }
            .filter { $0.dist <= range }
            .sorted { $0.dist != $1.dist ? $0.dist < $1.dist : $0.source.name < $1.source.name }
        var chosen: [(source: BeaconSource, dist: Int)] = []
        for kind in ["loop_npc", "loop_door", "loop_chest", "loop_healing", "loop_shop", "loop_object"] {
            if let first = inRange.first(where: { $0.source.kind == kind }) { chosen.append(first) }
        }
        for entry in inRange where chosen.count < 12 && !chosen.contains(where: { $0.source.id == entry.source.id }) {
            chosen.append(entry)
        }
        return chosen.map { entry in
            let dx = entry.source.x - x
            let pan: Float = entry.dist == 0 ? 0 : Float(max(-1.0, min(1.0, Double(dx) / Double(entry.dist))))
            let t = 1.0 - Double(entry.dist) / Double(range + 1)
            let volume = Float(max(0.0, min(1.0, beaconVolume)) * t * t) * 0.5
            return (id: entry.source.id, kind: entry.source.kind, pan: pan, volume: volume)
        }.filter { $0.volume > 0.002 }
    }

    // MARK: Battle (gentle, compassionate: worries, not monsters)

    func startBattle() {
        if DiscLoader.shared.rejectIfLoading(source: "Battle") { return }
        let enemies = ["Frightening News", "Cyber Worry", "Queue Grumble", "Sleepless Night", "Old Lie in New Words"]
        let enemy = enemies[chapterNumber % enemies.count]
        let level = 3 + chapterNumber / 10
        let state = BattleState(enemy: enemy, enemyLevel: level,
                             enemyHP: 20 + level * 4, enemyMaxHP: 20 + level * 4,
                             log: "A wild \(enemy) appeared, level \(level). Charlie and Parallel Charlie stand together.")
        DiscLoader.shared.run(moment: .cutscene,
                              label: "Loading battle with \(enemy).") { [weak self] in
            guard let self else { return }
            self.battle = state
            self.audio.earcon("battle")
            Haptics.play("battle")
            self.announce(state.log, character: "Parallel Charlie")
            self.refreshNavigationAudio()
        }
    }

    func battleMove(_ move: String) {
        if DiscLoader.shared.rejectIfLoading(source: "Battle move") { return }
        guard var b = battle else { return }
        if move == "Flee" {
            DiscLoader.shared.run(moment: .menuReturn,
                                  label: "Loading back to \(room.name).") { [weak self] in
                guard let self else { return }
                self.battle = nil
                self.audio.earcon("door")
                self.announce("Makes a break for it. Escaped safely, hug intact.", character: "Parallel Charlie")
                self.updateSonar()
            }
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
            let victory = "Victory. \(move) did \(damage). \(b.enemy) melted into a small, manageable thought. Gained \(xp) XP and \(won) gold."
            DiscLoader.shared.run(moment: .menuReturn,
                                  label: "Loading back to \(room.name).") { [weak self] in
                guard let self else { return }
                self.battle = nil
                self.audio.earcon("success")
                self.announce(victory, character: "Parallel Charlie")
                self.updateSonar()
            }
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
        if DiscLoader.shared.rejectIfLoading(source: "Buy") { return }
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
        if DiscLoader.shared.rejectIfLoading(source: "Sell") { return }
        guard (inventory[item.id] ?? 0) > 0, item.price > 0 else {
            announce("Cannot sell \(item.name).", character: "Tash")
            return
        }
        inventory[item.id, default: 0] -= 1
        gold += item.price / 2
        announce("Sold \(item.name) for \(item.price / 2) gold. Gold now \(gold).", character: "Tash")
    }

    func useItem(_ item: ItemDef) {
        if DiscLoader.shared.rejectIfLoading(source: "Use item") { return }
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

    func saveSlot(_ slot: Int, announceSave: Bool = true) {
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
if announceSave { announce("Saved in slot \(slot). Chapter \(chapterNumber), \(room.name).", character: "Parallel Charlie") }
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
        navigationActive = true
        audio.playMusic(theme: musicTheme)
        refreshNavigationAudio()
    }

    func slotSummary(_ slot: Int) -> String {
        guard let save = loadSlot(slot) else { return "Slot \(slot): empty" }
        return "Slot \(slot): chapter \(save.chapter), gold \(save.gold), steps \(save.steps)"
    }
}
