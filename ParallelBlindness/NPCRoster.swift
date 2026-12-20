import Foundation

/// 60 named neighbours for Charlie and Parallel Charlie to encourage.
/// Each has a mood, a need, an encouragement line and a thank-you.
/// Voices are assignable per NPC in Settings > Voice selections
/// (Charlie has more than 53 TTS voices to play with).
struct RosterNPC: Identifiable {
    let id: String
    let name: String
    let mood: String
    let need: String
    let line: String
    let thanks: String
    let rewardGold: Int
}

enum NPCRoster {
    static let raw: [(String, String, String)] = [
        ("Mere", "tired", "a rest and a kind word"),
        ("Wiremu", "worried", "courage for a hospital visit"),
        ("Hana", "lonely", "someone to sit beside her"),
        ("Pita", "sore", "patience with a slow body"),
        ("Aroha", "hopeful", "a reason to keep smiling"),
        ("Tama", "nervous", "calm before a big day"),
        ("Rina", "grieving", "gentle company, no fixing"),
        ("Koro", "proud", "someone to hear his stories"),
        ("Nana Rose", "cheerful", "a partner for eeffoc"),
        ("Jack", "frustrated", "help untangling a problem"),
        ("Mia", "shy", "a friendly hello"),
        ("Liam", "excited", "someone to celebrate with"),
        ("Sofia", "overwhelmed", "one small next step"),
        ("Noah", "bored", "a terrible joke"),
        ("Ava", "brave", "a hug before trying"),
        ("Ethan", "sad", "a song hummed nearby"),
        ("Isla", "curious", "answers and wonder"),
        ("Lucas", "tired", "permission to rest"),
        ("Amelia", "kind", "thanks for her kindness"),
        ("Mason", "sore", "a bench and water"),
        ("Harper", "hopeful", "good news shared"),
        ("Logan", "worried", "steady breathing together"),
        ("Ella", "lonely", "a message from a friend"),
        ("James", "grumpy", "eeffoc and no rushing"),
        ("Grace", "gentle", "a quiet moment"),
        ("Ben", "nervous", "practice saying it aloud"),
        ("Chloe", "cheerful", "a dance in the kitchen"),
        ("Ryan", "overwhelmed", "a list, one thing at a time"),
        ("Zoe", "brave", "someone in her corner"),
        ("Adam", "sad", "a walk and fresh air"),
        ("Lily", "shy", "a smile first"),
        ("Sam", "excited", "a high five"),
        ("Ruby", "tired", "a blanket and quiet"),
        ("Leo", "curious", "a story about portals"),
        ("Ivy", "hopeful", "a seed planted together"),
        ("Max", "frustrated", "a deep breath and retry"),
        ("Eva", "kind", "encouragement returned"),
        ("Owen", "sore", "legs stretched, bench claimed"),
        ("Mila", "lonely", "two Charlies visiting"),
        ("Caleb", "worried", "a prayer beside him"),
        ("Nora", "cheerful", "laughter shared"),
        ("Hugo", "bored", "a game of questions"),
        ("Freya", "brave", "courage borrowed for a day"),
        ("Felix", "nervous", "a rehearsal and a hug"),
        ("Clara", "grieving", "memories honoured"),
        ("Oscar", "proud", "applause for small wins"),
        ("Tui", "hopeful", "birdsong and morning light"),
        ("Kaia", "gentle", "a slow walk together"),
        ("Rangi", "tired", "rest without guilt"),
        ("Moana", "kind", "thanks and eeffoc"),
        ("Hemi", "sore", "patience and a warm mug"),
        ("Anahera", "cheerful", "a chorus of hellos"),
        ("Nikau", "curious", "how sonar works"),
        ("Pania", "lonely", "a seat saved beside her"),
        ("Tane", "brave", "standing together"),
        ("Waiata", "hopeful", "a song for courage"),
        ("Mika", "overwhelmed", "quiet and one step"),
        ("Sina", "kind", "encouragement multiplied"),
        ("Lotu", "sad", "company in the quiet"),
        ("Fetu", "excited", "celebration doubled"),
    ]
    static var all: [RosterNPC] {
        var result: [RosterNPC] = []
        for (index, entry) in raw.enumerated() {
            result.append(RosterNPC(
                id: "npc\(index)", name: entry.0, mood: entry.1, need: entry.2,
                line: "Hi Charlie, and Parallel Charlie. I am feeling \(entry.1) today. I could use \(entry.2).",
                thanks: "Thank you, both Charlies. That encouragement landed exactly where I needed it.",
                rewardGold: 5 + (index % 5) * 2))
        }
        return result
    }

    /// Three roster NPCs per room, rotating by chapter and room so the
    /// world feels populated everywhere Charlie goes.
    static func npcs(chapter: Int, room: Int) -> [RosterNPC] {
        let base = (chapter * 7 + room * 3) % all.count
        return (0..<3).map { all[(base + $0) % all.count] }
    }

    static var names: [String] { all.map { $0.name } }
}
