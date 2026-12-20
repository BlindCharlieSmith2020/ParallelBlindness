import Foundation
enum ChapterBuilder {
    static func chapter(_ n: Int) -> ChapterData {
        let entry = ChapterCatalogue.entry(n)
        var room = Room(name: entry.title, surface: "carpet",
                        grid: ["############","#..........#","#..........#","#..........#","#..........#","#..........#","#..........#","############"])
        room.npcs = [NPC(name: "Parallel Charlie", line: entry.teaser, x: 6, y: 5)]
        room.healPoint = (x: 2, y: 2)
        room.shop = true
        room.chests = [Chest(x: 9, y: 2, gold: 30, item: "snack")]
        room.blocks = [PushBlock(x: 7, y: 3, name: "Storage box")]
        return ChapterData(number: n, title: entry.title, keepsake: entry.keepsake,
                           quest: [entry.quest], rooms: [room])
    }
}
