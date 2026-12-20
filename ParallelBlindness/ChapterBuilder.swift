import Foundation

enum ChapterBuilder {
    static func chapter(_ n: Int) -> ChapterData {
        if n >= 1 && n <= 10 { return detailed(n) }
        return generated(n)
    }

    private static func grid(_ surface: String) -> [String] {
        let fill: String
        switch surface {
        case "wood", "ramp boards": fill = ",,,,,,,,,,"
        case "tiles": fill = "::::::::::"
        case "concrete", "car": fill = "..........."
        default: fill = ".........."
        }
        let w = fill.count + 2
        let wall = String(repeating: "#", count: w)
        var rows = [wall]
        for _ in 0..<6 { rows.append("#" + fill + "#") }
        rows.append(wall)
        return rows
    }

    private static func makeRoom(name: String, surface: String, npcName: String, line: String,
                                 doorRoom: Int, doorLabel: String, backRoom: Int) -> Room {
        var room = Room(name: name, surface: surface, grid: grid(surface))
        if !npcName.isEmpty { room.npcs = [NPC(name: npcName, line: line, x: 6, y: 5)] }
        room.objects = [GameObject(name: name, line: line, item: "", x: 5, y: 1)]
        var doors: [Door] = []
        if backRoom >= 0 { doors.append(Door(room: backRoom, x: 0, y: 4, label: "back")) }
        if doorRoom >= 0 { doors.append(Door(room: doorRoom, x: room.width - 1, y: 4, label: doorLabel)) }
        room.doors = doors
        var rows: [[Character]] = []
        for row in room.grid { rows.append(Array(row)) }
        for door in doors { rows[door.y][door.x] = "D" }
        var newGrid: [String] = []
        for row in rows { newGrid.append(String(row)) }
        room.grid = newGrid
        room.healPoint = (x: 2, y: 2)
        room.chests = [Chest(x: 9, y: 2, gold: 30, item: "snack")]
        room.blocks = [PushBlock(x: 7, y: 3, name: "Storage box")]
        room.shop = name.lowercased().contains("supermarket") || name.lowercased().contains("woolworths") || name.lowercased().contains("noel")
        room.encounterRate = 10
        return room
    }

    private static func detailed1() -> ChapterData {
        var rooms: [Room] = []
        rooms.append(makeRoom(name: "Bedroom", surface: "carpet", npcName: "", line: "Radio: stores under attack, Woolworths at risk", doorRoom: 1, doorLabel: "bedroom door to hallway", backRoom: -1))
        rooms.append(makeRoom(name: "Hallway turn left then right", surface: "wood", npcName: "", line: "Trailing hand reads wall: home", doorRoom: 2, doorLabel: "garage door", backRoom: 0))
        rooms.append(makeRoom(name: "Garage door and ramp", surface: "ramp boards", npcName: "", line: "Metal plate rings bright", doorRoom: 3, doorLabel: "wooden garage gate", backRoom: 1))
        rooms.append(makeRoom(name: "Back yard hose spool", surface: "grass", npcName: "", line: "Portal hums near hose spool", doorRoom: 4, doorLabel: "through portal", backRoom: 2))
        rooms.append(makeRoom(name: "Parallel universe", surface: "grass", npcName: "Parallel Charlie", line: "Kettle on, love for life in human form, help through cyberworld", doorRoom: -1, doorLabel: "portal back", backRoom: 3))
        return ChapterData(number: 1, title: "The Portal by the Hose Spool", keepsake: "Portal Spark", quest: ["Exit bedroom", "Turn left hallway", "Turn right garage door", "Down ramp metal plate", "Wooden gate back yard", "Portal hose spool", "Meet Parallel Charlie"], rooms: rooms)
    }
    private static func detailed2() -> ChapterData {
        var rooms: [Room] = []
        rooms.append(makeRoom(name: "Bedroom Sunday hug", surface: "carpet", npcName: "Parallel Charlie", line: "Hospital table pushed away, sits beside you", doorRoom: 1, doorLabel: "bedroom door", backRoom: -1))
        rooms.append(makeRoom(name: "Kitchen Aunty Treena", surface: "tiles", npcName: "Aunty Treena", line: "Eeffoc first, with you all the time", doorRoom: 2, doorLabel: "Kingdom Hall", backRoom: 0))
        rooms.append(makeRoom(name: "Kingdom Hall foyer", surface: "carpet", npcName: "Chairman", line: "Two Charlies welcome", doorRoom: 3, doorLabel: "hall seats", backRoom: 1))
        rooms.append(makeRoom(name: "Kingdom Hall seats", surface: "carpet", npcName: "Parallel Charlie", line: "Song 153 hug, prayer hug, Charlie the Second", doorRoom: -1, doorLabel: "foyer", backRoom: 2))
        return ChapterData(number: 2, title: "Sunday Morning", keepsake: "Song 153 Keepsake Card", quest: ["Sunday hug", "Day text", "Kitchen Treena", "Kingdom Hall", "Sing Song 153", "Watchtower answers"], rooms: rooms)
    }
    private static func detailed3() -> ChapterData {
        var rooms: [Room] = []
        rooms.append(makeRoom(name: "Home Michael morning", surface: "carpet", npcName: "Michael", line: "Twice the awesomeness, Mon-Wed help", doorRoom: 1, doorLabel: "back yard", backRoom: -1))
        rooms.append(makeRoom(name: "Back yard portal", surface: "grass", npcName: "Michael", line: "I went through a portal, laughing", doorRoom: 2, doorLabel: "driveway", backRoom: 0))
        rooms.append(makeRoom(name: "Eclipse Cross PHEV", surface: "car", npcName: "Michael", line: "Awesome front crazy back, seven speedbumps Raumanga Road", doorRoom: 3, doorLabel: "park gate", backRoom: 1))
        rooms.append(makeRoom(name: "Accessible park", surface: "bark chips", npcName: "Michael", line: "Bark grass rubber concrete, seesaw", doorRoom: 4, doorLabel: "web swing", backRoom: 2))
        rooms.append(makeRoom(name: "Web swing", surface: "bark chips", npcName: "Parallel Charlie", line: "Rope nest arcs twists laughter, graphic swing only here", doorRoom: 5, doorLabel: "roundabout", backRoom: 3))
        rooms.append(makeRoom(name: "Roundabout", surface: "bark chips", npcName: "Parallel Charlie", line: "Again do not stop, bounce into hug", doorRoom: -1, doorLabel: "park", backRoom: 4))
        return ChapterData(number: 3, title: "Twice the Awesomeness", keepsake: "Web Swing Ribbon", quest: ["Michael home", "Portal", "Eclipse Cross PHEV", "Park", "Web swing", "Roundabout"], rooms: rooms)
    }
    private static func detailed4() -> ChapterData {
        var rooms: [Room] = []
        rooms.append(makeRoom(name: "Car Treena driving", surface: "car", npcName: "Aunty Treena", line: "Hall supermarket Noel Leeming", doorRoom: 1, doorLabel: "Kingdom Hall", backRoom: -1))
        rooms.append(makeRoom(name: "Kingdom Hall foyer", surface: "carpet", npcName: "Chairman", line: "Charlie the Second welcome", doorRoom: 2, doorLabel: "supermarket", backRoom: 0))
        rooms.append(makeRoom(name: "Supermarket aisles", surface: "tiles", npcName: "Aunty Treena", line: "Turnstile trolley cracks people bump, separate from kitchen", doorRoom: 3, doorLabel: "Noel Leeming", backRoom: 1))
        rooms.append(makeRoom(name: "Noel Leeming entrance", surface: "tiles", npcName: "Parallel Charlie", line: "Two Charlies alone together", doorRoom: 4, doorLabel: "checkout", backRoom: 2))
        rooms.append(makeRoom(name: "Noel Leeming Tash", surface: "tiles", npcName: "Tash", line: "Stand back, Apple Watch 12 parallel bank, hug to dollar", doorRoom: 5, doorLabel: "home", backRoom: 3))
        rooms.append(makeRoom(name: "Home Watch setup", surface: "wood", npcName: "Parallel Charlie", line: "VoiceOver taptic hug-o-clock", doorRoom: -1, doorLabel: "back", backRoom: 4))
        return ChapterData(number: 4, title: "A Gift from the Parallel Bank Account", keepsake: "Parallel Bank Coin", quest: ["Treena drives", "Kingdom Hall", "Supermarket", "Noel Leeming", "Tash gift", "Watch setup"], rooms: rooms)
    }
    private static func detailed5() -> ChapterData {
        var rooms: [Room] = []
        rooms.append(makeRoom(name: "Home lounge", surface: "wood", npcName: "Parallel Charlie", line: "Borrow phone, fictional update", doorRoom: 1, doorLabel: "kitchen", backRoom: -1))
        rooms.append(makeRoom(name: "Kitchen update table", surface: "tiles", npcName: "Aunty Treena", line: "Spoken percentages loud Wi-Fi error retry", doorRoom: 2, doorLabel: "bedroom", backRoom: 0))
        rooms.append(makeRoom(name: "Bedroom VoiceOver first", surface: "carpet", npcName: "Parallel Charlie", line: "Rotor wall-hum soundfont hug-o-clock", doorRoom: -1, doorLabel: "kitchen", backRoom: 1))
        return ChapterData(number: 5, title: "iOS 29.1 Build 27B643", keepsake: "Soundfont Chip", quest: ["Charger gift", "Borrow phone", "Fictional update", "Loud error retry", "VoiceOver first"], rooms: rooms)
    }
    private static func detailed6() -> ChapterData {
        var rooms: [Room] = []
        rooms.append(makeRoom(name: "Bedroom shelves morning", surface: "carpet", npcName: "Parallel Charlie", line: "Morning bottles measured lined", doorRoom: 1, doorLabel: "kitchen", backRoom: -1))
        rooms.append(makeRoom(name: "Kitchen Treena measuring", surface: "tiles", npcName: "Aunty Treena", line: "All measured lined eeffoc", doorRoom: 2, doorLabel: "lounge", backRoom: 0))
        rooms.append(makeRoom(name: "Home lounge day", surface: "wood", npcName: "Uncle Basil", line: "Eeffoc warm no heroics", doorRoom: 3, doorLabel: "bedroom night", backRoom: 1))
        rooms.append(makeRoom(name: "Bedroom shelves night", surface: "carpet", npcName: "Parallel Charlie", line: "Night bottles hug sleep", doorRoom: -1, doorLabel: "lounge", backRoom: 2))
        return ChapterData(number: 6, title: "Morning and Night Lined on Shelves", keepsake: "Medication Checklist Star", quest: ["Morning bottles", "Kitchen Treena", "Lounge day", "Night bottles"], rooms: rooms)
    }
    private static func detailed7() -> ChapterData {
        var rooms: [Room] = []
        rooms.append(makeRoom(name: "Hallway three doors", surface: "wood", npcName: "", line: "Three Sicklings Charlie Treena Basil", doorRoom: 1, doorLabel: "bathroom door", backRoom: -1))
        rooms.append(makeRoom(name: "Outside bathroom Basil", surface: "wood", npcName: "Uncle Basil", line: "Bath severe pain COPD privacy eeffoc warm", doorRoom: 2, doorLabel: "hallway", backRoom: 0))
        rooms.append(makeRoom(name: "Outside Treena door", surface: "carpet", npcName: "Aunty Treena", line: "Slow getting up eeffoc travels", doorRoom: 3, doorLabel: "kitchen", backRoom: 1))
        rooms.append(makeRoom(name: "Kitchen Three Sicklings", surface: "tiles", npcName: "Aunty Treena", line: "Assembled eeffoc all round", doorRoom: -1, doorLabel: "back", backRoom: 2))
        return ChapterData(number: 7, title: "The Three Sicklings", keepsake: "Three Sicklings Spoon", quest: ["Hallway doors", "Basil bathroom wait", "Treena slow morning", "Kitchen assembled"], rooms: rooms)
    }
    private static func detailed8() -> ChapterData {
        var rooms: [Room] = []
        rooms.append(makeRoom(name: "Kitchen breakfast", surface: "tiles", npcName: "Parallel Charlie", line: "Stomach rumble hunger stereo, kitchen only", doorRoom: 1, doorLabel: "hallway", backRoom: -1))
        rooms.append(makeRoom(name: "Hallway bathroom", surface: "wood", npcName: "Parallel Charlie", line: "Guard hallway dignity toilet relief", doorRoom: 2, doorLabel: "Woolworths", backRoom: 0))
        rooms.append(makeRoom(name: "Woolworths queue", surface: "tiles", npcName: "Aunty Treena", line: "Turnstile trolley cracks bumps supermarket only", doorRoom: 3, doorLabel: "bench", backRoom: 1))
        rooms.append(makeRoom(name: "Supermarket bench", surface: "tiles", npcName: "Parallel Charlie", line: "Burp hiccup wind mystery water stretch", doorRoom: 4, doorLabel: "outside", backRoom: 2))
        rooms.append(makeRoom(name: "Bench outside", surface: "concrete", npcName: "Aunty Treena", line: "Body speed, sharp speedbumps bridge traffic lights", doorRoom: 5, doorLabel: "home", backRoom: 3))
        rooms.append(makeRoom(name: "Home lounge blankets", surface: "carpet", npcName: "Parallel Charlie", line: "Sick days rest kindness no blame", doorRoom: -1, doorLabel: "outside", backRoom: 4))
        return ChapterData(number: 8, title: "Bodies Will Be Bodies Queue at Woolworths", keepsake: "Eeffoc Mug", quest: ["Kitchen breakfast", "Toilet dignified", "Woolworths separate", "Queue trolley", "Bench rest", "Lounge recovery"], rooms: rooms)
    }
    private static func detailed9() -> ChapterData {
        var rooms: [Room] = []
        rooms.append(makeRoom(name: "Bedroom calendar", surface: "carpet", npcName: "Parallel Charlie", line: "Every three weeks hug through it", doorRoom: 1, doorLabel: "hallway", backRoom: -1))
        rooms.append(makeRoom(name: "Hallway nurse", surface: "wood", npcName: "District Nurse", line: "Parallel need yours changed too, gladly", doorRoom: 2, doorLabel: "bedroom closed", backRoom: 0))
        rooms.append(makeRoom(name: "Bedroom door closed", surface: "carpet", npcName: "Parallel Charlie", line: "Pressure pain hug squeeze relief dignity", doorRoom: 3, doorLabel: "kitchen", backRoom: 1))
        rooms.append(makeRoom(name: "Kitchen eeffoc", surface: "tiles", npcName: "Aunty Treena", line: "Both brave nearly-exploded story", doorRoom: 4, doorLabel: "desk", backRoom: 2))
        rooms.append(makeRoom(name: "Bedroom desk letter", surface: "carpet", npcName: "Parallel Charlie", line: "Saralee Tatare hope Revelation 21", doorRoom: -1, doorLabel: "kitchen", backRoom: 3))
        return ChapterData(number: 9, title: "Every Three Weeks Hugs Through It", keepsake: "Three-Week Hug Badge", quest: ["Calendar shelves", "Nurse arrives", "Hug both changes", "Kitchen story", "Letter Saralee Tatare"], rooms: rooms)
    }
    private static func detailed10() -> ChapterData {
        var rooms: [Room] = []
        rooms.append(makeRoom(name: "Home lounge night", surface: "carpet", npcName: "Aunty Treena", line: "Night meds drip wine accident no blame", doorRoom: 1, doorLabel: "phone", backRoom: -1))
        rooms.append(makeRoom(name: "Juniper speaking", surface: "carpet", npcName: "Juniper", line: "Get help promptly exact facts sit beside", doorRoom: 2, doorLabel: "sofa", backRoom: 0))
        rooms.append(makeRoom(name: "Sofa both Charlies", surface: "carpet", npcName: "Parallel Charlie", line: "One each side not moving", doorRoom: 3, doorLabel: "kitchen morning", backRoom: 1))
        rooms.append(makeRoom(name: "Kitchen morning after", surface: "tiles", npcName: "Juniper", line: "Getting help exactly right thank you", doorRoom: -1, doorLabel: "lounge", backRoom: 2))
        return ChapterData(number: 10, title: "A Drip of Wine Juniper Says Get Help", keepsake: "Juniper Helper Badge", quest: ["Accident", "Ask Juniper", "Get help", "Sit beside Treena", "Morning eeffoc"], rooms: rooms)
    }
    private static func detailed(_ n: Int) -> ChapterData {
        switch n {
        case 1: return detailed1()
        case 2: return detailed2()
        case 3: return detailed3()
        case 4: return detailed4()
        case 5: return detailed5()
        case 6: return detailed6()
        case 7: return detailed7()
        case 8: return detailed8()
        case 9: return detailed9()
        case 10: return detailed10()
        default: return generated(n)
        }
    }

    private static func generated(_ n: Int) -> ChapterData {
        let entry = ChapterCatalogue.entry(n)
        var rooms: [Room] = []
        rooms.append(makeRoom(name: entry.title, surface: "grass", npcName: "Parallel Charlie", line: entry.teaser, doorRoom: 1, doorLabel: "next place", backRoom: -1))
        rooms.append(makeRoom(name: "Gathering", surface: "carpet", npcName: "Aunty Treena", line: entry.quest, doorRoom: 2, doorLabel: "shop and rest", backRoom: 0))
        rooms.append(makeRoom(name: "Shop and rest", surface: "tiles", npcName: "Tash", line: "Eeffoc gum blankets, hug to the dollar.", doorRoom: -1, doorLabel: "", backRoom: 1))
        return ChapterData(number: n, title: entry.title, keepsake: entry.keepsake, quest: [entry.quest, "Explore", "Gather", "Rest and complete"], rooms: rooms)
    }
}
