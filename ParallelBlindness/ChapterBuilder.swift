import Foundation
enum ChapterBuilder {
    static func chapter(_ n: Int) -> ChapterData {
        ChapterData(number: n, title: "Chapter \(n)", keepsake: "Keepsake", quest: ["Explore"],
                    rooms: [Room(name: "Room", surface: "carpet", grid: ["####", "#..#", "#..#", "####"])])
    }
}
