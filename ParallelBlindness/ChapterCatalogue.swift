import Foundation
enum ChapterCatalogue {
    struct Entry { let number: Int; let title: String; let act: String; let anchor: String; let teaser: String; let quest: String; let keepsake: String }
    static let all: [Entry] = (1...200).map { Entry(number: $0, title: "Chapter \($0)", act: "Act", anchor: "", teaser: "", quest: "", keepsake: "") }
    static func entry(_ n: Int) -> Entry { all[min(max(n,1),200)-1] }
}
