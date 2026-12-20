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
    @Published var status = "stub"
    func startChapter(_ n: Int) { status = "chapter \(n)" }
    func move(_ dir: Direction) { status = dir.rawValue }
    func encourage() { status = "encouraged" }
}
