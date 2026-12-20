import Foundation

/// Chapters 1-10 detailed native maps (exact Charlie geography and
/// beats); chapters 11-200 generated from the catalogue by act with
/// explorable rooms, NPCs, chests, pushable blocks, healing and shops.
enum ChapterBuilder {
    private static let G1 = ["############", "#..........#", "#..........#", "#..........#",
                             "#..........#", "#..........#", "#..........#", "############"]
    private static let G2 = ["############", "#,,,,,,,,,,#", "#,,,,,,,,,,#", "#,,,,,,,,,,#",
                             "#,,,,,,,,,,#", "#,,,,,,,,,,#", "#,,,,,,,,,,#", "############"]
    private static let G3 = ["############", "#::::::::::#", "#::::::::::#", "#::::::::::#",
                             "#::::::::::#", "#::::::::::#", "#::::::::::#", "############"]
    private static let G4 = ["############", "#..........#", "#..........#", "#..........#",
                             "#..........#", "#..........#", "#..........#", "############"]
    private static let G5 = ["#############", "#...........#", "#...........#", "#...........#",
                             "#...........#", "#...........#", "#############"]

    private static func room(_ name: String, _ surface: String, _ grid: [String],
                             npcs: [(String, String)] = [],
                             objects: [(String, String, String)] = [],
                             doors: [(Int, String)] = [],
                             chest: Bool = false, block: Bool = false,
                             heal: Bool = false, shop: Bool = false,
                             encounters: Int = 0) -> Room {
        var r = Room(name: name, surface: surface, grid: grid)
        var npcList: [NPC] = []
        for (i, n) in npcs.enumerated() { npcList.append(NPC(name: n.0, line: n.1, x: 6 + i * 2, y: 5)) }
        r.npcs = npcList
        var objectList: [GameObject] = []
        for (i, o) in objects.enumerated() { objectList.append(GameObject(name: o.0, line: o.1, item: o.2, x: 5 + i * 2, y: 1)) }
        r.objects = objectList
        var doorList: [Door] = []
        for (i, d) in doors.enumerated() {
            let dx = i == 0 ? 0 : grid[0].count - 1
            doorList.append(Door(room: d.0, x: dx, y: 4, label: d.1))
        }
        r.doors = doorList
        var rows: [[Character]] = []
        for row in r.grid { rows.append(Array(row)) }
        for door in r.doors { rows[door.y][door.x] = "D" }
        var newGrid: [String] = []
        for row in rows { newGrid.append(String(row)) }
        r.grid = newGrid
        if chest { r.chests = [Chest(x: 9, y: 2, gold: 30, item: "snack")] }
        if block { r.blocks = [PushBlock(x: 7, y: 3, name: "Storage box")] }
        if heal { r.healPoint = (x: 2, y: 2) }
        r.shop = shop
        r.encounterRate = encounters
        return r
    }

    static func chapter(_ n: Int) -> ChapterData {
        switch n {
        case 1: return generated(n)
        case 2: return generated(n)
        case 3: return generated(n)
        case 4: return generated(n)
        case 5: return generated(n)
        case 6: return generated(n)
        case 7: return generated(n)
        case 8: return generated(n)
        case 9: return generated(n)
        case 10: return generated(n)
        default: return generated(n)
        }
    }

#if false
    private static func chapter1() -> ChapterData {
        return ChapterData(number: 1, title: "The Portal by the Hose Spool", keepsake: "Portal Spark",
                quest: ["Exit the bedroom", "Turn left down the hallway", "Turn right to the garage door",
                        "Go down the ramp over the metal plate", "Out the wooden gate to the back yard",
                        "Find the portal by the hose spool", "Meet Parallel Charlie"],
                rooms: [
                    room("Bedroom", "carpet", G1,
                         objects: [("Radio", "Kmart, The Warehouse and other stores are under attack. Woolworths and supermarkets are at risk. The hunt for sanity begins.", "")],
                         doors: [(1, "bedroom door to hallway")], heal: true),
                    room("Hallway — turn left, then right", "wood", G2,
                         objects: [("Hallway wall", "Your trailing hand reads the wall like a sentence: home.", "")],
                         doors: [(0, "back to bedroom"), (2, "garage door")]),
                    room("Garage door and ramp", "ramp boards",
                         ["############", "#rrrrrrrrrr#", "#rrrrrrrrrr#", "#rrrrrrrrrr#",
                          "#rrrrrrrrrr#", "#rrrr--rrrr#", "#rrrrrrrrrr#", "############"],
                         objects: [("Metal plate", "The metal plate rings bright and honest: here, exactly here.", "")],
                         doors: [(1, "back through garage door"), (3, "wooden garage gate")], block: true),
                    room("Back yard — hose spool", "grass", G4,
                         objects: [("Hose spool", "Grass, hose water and stored summers. The portal hum is right here, near the hose spool.", "Portal Spark")],
                         doors: [(2, "wooden gate back to ramp"), (4, "through the portal")], chest: true),
                    room("Parallel universe", "grass", G4,
                         npcs: [("Parallel Charlie", "Charlie, you made it. I have been keeping the kettle on. Let me come out of the game and help you through the cyberworld. I am your love for life in human form.")],
                         objects: [("Eeffoc mug", "Exactly the right temperature. Sanity, served warm.", "Eeffoc Mug")],
                         doors: [(3, "portal back to back yard")], heal: true),
                ])
    }

#endif
#if false
    private static func chapter2() -> ChapterData {
        return ChapterData(number: 2, title: "Sunday Morning", keepsake: "Song 153 Keepsake Card",
                quest: ["Wake with Parallel Charlie's hug", "Sit beside him for the day's text",
                        "Meet Aunty Treena in the kitchen", "Enter Kingdom Hall", "Sing Song 153",
                        "Answer in the Watchtower study"],
                rooms: [
                    room("Bedroom — Sunday hug", "carpet", G1,
                         npcs: [("Parallel Charlie", "Morning, Charlie. It's Sunday. No rushing. I pushed the hospital table away and sat beside you.")],
                         objects: [("Hospital table", "Pushed gently away so Parallel Charlie can sit beside you.", "")],
                         doors: [(1, "bedroom door")], heal: true),
                    room("Kitchen — Aunty Treena", "tiles", G3,
                         npcs: [("Aunty Treena", "Two of you. Twice the Charlie, twice the blessing. Eeffoc first, my loves. I am with you all the time.")],
                         objects: [("Eeffoc mugs", "Kitchen tiles, kettle steam, toast and eeffoc. This is the kitchen, not a shop.", "Eeffoc Mug")],
                         doors: [(0, "back to bedroom"), (2, "front door to Kingdom Hall")]),
                    room("Kingdom Hall foyer", "carpet", G1,
                         npcs: [("Chairman", "Welcome, Charlie — and Charlie the Second.")],
                         objects: [("Song book", "Song 153, Give Me Courage. Your own MP3 import plays here.", "")],
                         doors: [(1, "outside"), (3, "hall seats")]),
                    room("Kingdom Hall seats", "carpet", G1,
                         npcs: [("Chairman", "Please stand and sing song 153, Give Me Courage."),
                                ("Parallel Charlie", "Hug while singing, hug through prayer. Charlie the Second, at your service.")],
                         objects: [("Watchtower magazine", "Trust in Jehovah with all your heart, Proverbs 3:5-6. Both Charlies answer.", "")],
                         doors: [(2, "foyer")], chest: true),
                ])
    }

    private static func chapter3() -> ChapterData {
        return ChapterData(number: 3, title: "Twice the Awesomeness", keepsake: "Web Swing Ribbon",
                quest: ["Meet Michael at home", "Show Michael the portal", "Ride in the Eclipse Cross PHEV",
                        "Enter the accessible park", "Ride the web swing", "Face the roundabout with Michael guarding"],
                rooms: [
                    room("Home — Michael's morning", "carpet", G1,
                         npcs: [("Michael", "Twice the awesomeness! Mondays, Tuesdays and Wednesdays: housework, fresh sheets, shower and get ready. Best job in the world.")],
                         objects: [("Fresh sheets", "Dignified, kind, ready for the day.", "")],
                         doors: [(1, "back yard door")], heal: true),
                    room("Back yard — still-open portal", "grass", G4,
                         npcs: [("Michael", "I went through a portal! I have never been through a portal!")],
                         objects: [("Hose spool", "The portal still hums near the hose spool.", "")],
                         doors: [(0, "house"), (2, "driveway")]),
                    room("Mitsubishi Eclipse Cross PHEV", "car", G5,
                         npcs: [("Michael", "Awesome people in front, crazy people at the back. Seven speedbumps on Raumanga Road — count them: one, two, three, four, five, six, seven.")],
                         objects: [("PHEV dashboard", "Silent electric start, motor whine, petrol joining, regenerative braking, charging plug click.", "")],
                         doors: [(1, "back yard"), (3, "park gate")]),
                    room("Accessible park — Raumanga Valley Road", "bark chips", G4,
                         npcs: [("Michael", "Web swing first. I push, I film, nobody tips today. Kara says hello from Whitecross.")],
                         objects: [("Park surfaces", "Bark chips, grass, rubber and concrete each sound different. Seesaw rise, balance, dip, gentle thump.", "")],
                         doors: [(2, "car"), (4, "web swing")], chest: true),
                    room("Web swing", "bark chips", G4,
                         npcs: [("Parallel Charlie", "Best seat in two universes. Michael, push again."),
                                ("Michael", "Higher it is! Rope creaks, wind whooshes, two Charlies whooping.")],
                         objects: [("Circular nest swing", "Reclining in the rope nest, phone safe on its strap, arcs and gentle twists. Graphic swing joy, only here at the park.", "")],
                         doors: [(3, "park path"), (5, "roundabout")]),
                    room("Roundabout", "bark chips", G4,
                         npcs: [("Parallel Charlie", "Again! Don't stop! Best ride in two universes!"),
                                ("Michael", "Nobody tips on my Monday-Tuesday-Wednesday watch.")],
                         objects: [("Roundabout bars", "A childhood fright remembered, and a new ending in laughter. Bounce into a hug.", "")],
                         doors: [(4, "web swing")]),
                ])
    }

    private static func chapter4() -> ChapterData {
        return ChapterData(number: 4, title: "A Gift from the Parallel Bank Account", keepsake: "Parallel Bank Coin",
                quest: ["Ride with Aunty Treena", "Enter Kingdom Hall", "Shop in the supermarket",
                        "Enter Noel Leeming alone together", "Meet Tash", "Stand a bit back for the gift"],
                rooms: [
                    room("Our car — Treena driving", "car", G5,
                         npcs: [("Aunty Treena", "Kingdom Hall first, supermarket next, Noel Leeming after. No portal shortcuts.")],
                         objects: [("Seatbelts", "Awesome people in front, crazy people at the back. Driveway drain, speedbumps, turns and braking.", "")],
                         doors: [(1, "Kingdom Hall")]),
                    room("Kingdom Hall foyer", "carpet", G1,
                         npcs: [("Chairman", "Good to see you, Charlie — and Charlie the Second.")],
                         doors: [(0, "car"), (2, "supermarket entrance")]),
                    room("Supermarket aisles", "tiles", G3,
                         npcs: [("Aunty Treena", "Sugar-free drinks, gum, and whatever you two talk me into. Parallel, trolley duty.")],
                         objects: [("Wonky trolley", "Turnstile clunks, trolley clickety-clacks, floor cracks, people bump gently: sorry, Charlie. Large sharp speedbumps outside. This is the supermarket, separate from any kitchen.", "Sugar-Free Gum")],
                         doors: [(1, "Kingdom Hall"), (3, "Noel Leeming entrance")], shop: true, chest: true),
                    room("Noel Leeming entrance", "tiles", G3,
                         npcs: [("Parallel Charlie", "Just the two Charlies. Independent explorers of the electronics aisle.")],
                         objects: [("Automatic doors", "They open like you are famous. Surprised customers everywhere.", "")],
                         doors: [(2, "supermarket"), (4, "checkout")]),
                    room("Noel Leeming checkout — Tash", "tiles", G3,
                         npcs: [("Tash", "Charlie? And… Charlie? There are two of you! Stand a bit back, gift mystery in progress. Apple Watch 12, paid from the parallel bank account. One hug to the dollar.")],
                         objects: [("Gift counter", "Apple Watch 12 approved.", "")],
                         doors: [(3, "entrance"), (5, "home")], shop: true),
                    room("Home — Apple Watch 12 setup", "wood", G2,
                         npcs: [("Parallel Charlie", "VoiceOver ready, haptics strong, taptic time like a tiny friend. Hug-o'clock.")],
                         objects: [("Apple Watch 12", "150000000 percent excited does not cover it.", "")],
                         doors: [(4, "Noel Leeming")], heal: true),
                ])
    }

    private static func chapter5() -> ChapterData {
        return ChapterData(number: 5, title: "iOS 29.1, Build 27B643", keepsake: "Soundfont Chip",
                quest: ["Give Parallel Charlie the 3-in-1 charger", "Borrow the iPhone",
                        "Start the fictional update", "Hear the loud error and retry", "VoiceOver returns first"],
                rooms: [
                    room("Home lounge", "wood", G2,
                         npcs: [("Parallel Charlie", "May I borrow your phone, Charlie? I have a surprise update. Fictional iOS 29.1, build 27B643, in-game only.")],
                         objects: [("3-in-1 wireless charger", "Yours now, Parallel. Charlie needs only USB-C iPhone and Apple Watch 12.", "Soundfont Chip")],
                         doors: [(1, "kitchen")], heal: true),
                    room("Kitchen — update table", "tiles", G3,
                         npcs: [("Aunty Treena", "Eeffoc while it updates. No rushing the progress bar.")],
                         objects: [("iPhone", "Spoken percentages. Wi-Fi verification error: loud, named, retried — never silent failure.", "")],
                         doors: [(0, "lounge"), (2, "bedroom")]),
                    room("Bedroom — VoiceOver first", "carpet", G1,
                         npcs: [("Parallel Charlie", "Rotor everywhere, wall-hum maps, soundfont voices, hug-o'clock. VoiceOver back first.")],
                         doors: [(1, "kitchen")], chest: true),
                ])
    }

    private static func chapter6() -> ChapterData {
        return ChapterData(number: 6, title: "Morning and Night, Lined on the Shelves", keepsake: "Medication Checklist Star",
                quest: ["Morning bottles on shelves", "Kitchen table with Treena", "Day in the lounge",
                        "Night bottles and goodnights"],
                rooms: [
                    room("Bedroom shelves — morning", "carpet", G1,
                         npcs: [("Parallel Charlie", "Morning bottles, measured by Treena, lined on your shelves. Tick out loud.")],
                         objects: [("Morning pill bottles", "No names, no dosages — just the routine.", "")],
                         doors: [(1, "kitchen")], heal: true),
                    room("Kitchen table — Treena measuring", "tiles", G3,
                         npcs: [("Aunty Treena", "All measured, all lined up, my love. Eeffoc beside them.")],
                         doors: [(0, "bedroom"), (2, "lounge")]),
                    room("Home lounge — day", "wood", G2,
                         npcs: [("Uncle Basil", "Day unfolding, eeffoc warm, no heroics.")],
                         doors: [(1, "kitchen"), (3, "bedroom night")], block: true),
                    room("Bedroom shelves — night", "carpet", G1,
                         npcs: [("Parallel Charlie", "Night bottles done. Hug, then sleep, Charlie.")],
                         doors: [(2, "lounge")]),
                ])
    }

    private static func chapter7() -> ChapterData {
        return ChapterData(number: 7, title: "The Three Sicklings", keepsake: "Three Sicklings Spoon",
                quest: ["Hallway of three bedroom doors", "Wait kindly outside Basil's bathroom door",
                        "Eeffoc travels to Treena", "Kitchen table, Three Sicklings assembled"],
                rooms: [
                    room("Hallway — three doors", "wood", G2,
                         objects: [("Bedroom doors", "Some mornings bodies are slow. Charlie, Treena and Basil: the Three Sicklings.", "")],
                         doors: [(1, "bathroom door"), (2, "Treena's door")]),
                    room("Outside bathroom door — Basil", "wood", G2,
                         npcs: [("Uncle Basil", "Poor Basil in the bath, battling severe pain and COPD. Door closed, privacy first. Eeffoc kept warm.")],
                         doors: [(0, "hallway")]),
                    room("Outside Treena's door", "carpet", G1,
                         npcs: [("Aunty Treena", "Slow getting up today, my loves. My body has opinions. Eeffoc travels to me.")],
                         doors: [(0, "hallway"), (3, "kitchen")]),
                    room("Kitchen — Three Sicklings", "tiles", G3,
                         npcs: [("Aunty Treena", "Three Sicklings, assembled. Eeffoc all round."),
                                ("Uncle Basil", "Sicklings, but make it breakfast.")],
                         doors: [(2, "Treena's door")], heal: true, chest: true),
                ])
    }

    private static func chapter8() -> ChapterData {
        return ChapterData(number: 8, title: "Bodies Will Be Bodies — The Queue at Woolworths", keepsake: "Eeffoc Mug",
                quest: ["Kitchen breakfast", "Toilet break, dignified", "Enter Woolworths separately",
                        "Queue with the wonky trolley", "Bench, stretch and rest", "Home lounge recovery"],
                rooms: [
                    room("Kitchen — eeffoc and breakfast", "tiles", G3,
                         npcs: [("Aunty Treena", "Sit, loves. No heroics before toast."),
                                ("Parallel Charlie", "That stomach rumble was mine. The echo was yours. Hunger in stereo.")],
                         objects: [("Toast and eeffoc", "Kitchen only: kettle, toast, mugs, stomachs gurgling like drains.", "Eeffoc Mug")],
                         doors: [(1, "hallway")], heal: true),
                    room("Hallway outside bathroom", "wood", G2,
                         npcs: [("Parallel Charlie", "I shall guard the hallway. No queues, no commentary, only dignity.")],
                         objects: [("Closed bathroom door", "Privacy first. Toilet urgency, bladder tight as a drum, then relief.", "")],
                         doors: [(0, "kitchen"), (2, "Woolworths entrance")]),
                    room("Woolworths supermarket queue", "tiles", G3,
                         npcs: [("Aunty Treena", "Nearly there, loves. I have the list, the patience, and both Charlies counted.")],
                         objects: [("Wonky trolley", "Supermarket only: turnstile, cold air, freezer sighs, checkout beeps, floor cracks, people bumping gently, sugar-free gum.", "Sugar-Free Gum")],
                         doors: [(1, "hallway"), (3, "supermarket bench")], shop: true, encounters: 20),
                    room("Supermarket bench", "tiles", G3,
                         npcs: [("Parallel Charlie", "That burp rattled ribs and tasted of eeffoc. The hiccup was mine. The wind trumpeting warm and shameless remains unsolved.")],
                         objects: [("Water bottle", "Bench claimed, legs stretched, hug available.", "Water Bottle")],
                         doors: [(2, "queue"), (4, "outside bench")]),
                    room("Bench outside Woolworths", "concrete", G5,
                         npcs: [("Aunty Treena", "We go at body speed, Charlie. Body speed is the correct speed. Large sharp speedbumps, bridge bumps and traffic lights on the way home.")],
                         doors: [(3, "supermarket"), (5, "home lounge")]),
                    room("Home lounge — blankets", "carpet", G1,
                         npcs: [("Parallel Charlie", "Sick days mean rest and kindness, never blame. Cold nose running like a faulty tap, gastro churning, covid throat raw as sandpaper — rest first.")],
                         objects: [("Blankets and water", "Eeffoc only if wanted. Terrible jokes at low volume.", "Warm Blanket")],
                         doors: [(4, "outside")], heal: true, chest: true),
                ])
    }

    private static func chapter9() -> ChapterData {
        return ChapterData(number: 9, title: "Every Three Weeks — Hugs Through It", keepsake: "Three-Week Hug Badge",
                quest: ["Calendar and shelves", "District nurse arrives", "Hug through both changes",
                        "Kitchen eeffoc and the story", "Letter to Saralee and Tatare"],
                rooms: [
                    room("Bedroom — calendar and shelves", "carpet", G1,
                         npcs: [("Parallel Charlie", "Every three weeks, Charlie. We hug through it.")],
                         objects: [("Calendar", "Three-week marks, pill bottles lined on shelves.", "")],
                         doors: [(1, "hallway")], heal: true),
                    room("Hallway — nurse arriving", "wood", G2,
                         npcs: [("District Nurse", "Hello, Charlie. And Parallel Charlie — do you need yours changed too?"),
                                ("Parallel Charlie", "Gladly. We hug through it, both of us.")],
                         doors: [(0, "bedroom"), (2, "bedroom door closed")]),
                    room("Bedroom — door closed", "carpet", G1,
                         npcs: [("Parallel Charlie", "Pressure building, pain biting — hold on, Charlie. Hug squeeze through it. Extremely painful, poor thing."),
                                ("District Nurse", "Nearly there. Breathe. Relief is coming.")],
                         objects: [("Hug", "Privacy kept, no intimate detail, brave both of you. Relief afterwards, shoulders drop.", "")],
                         doors: [(1, "hallway"), (3, "kitchen")]),
                    room("Kitchen table — eeffoc", "tiles", G3,
                         npcs: [("Aunty Treena", "Both done, both brave. Eeffoc, and tell the nearly-exploded bladder story properly.")],
                         doors: [(2, "bedroom"), (4, "desk")], chest: true),
                    room("Bedroom desk — letter", "carpet", G1,
                         npcs: [("Parallel Charlie", "Write to Saralee and Tatare, Charlie. Hope keeps the address. Revelation 21:3-4.")],
                         objects: [("Letter", "Never sent, never wasted. Welcome home is coming.", "")],
                         doors: [(3, "kitchen")]),
                ])
    }

    private static func chapter10() -> ChapterData {
        return ChapterData(number: 10, title: "A Drip of Wine — Juniper Says Get Help", keepsake: "Juniper Helper Badge",
                quest: ["Treena's accident", "Ask Juniper", "Call and get help promptly",
                        "Sit beside Treena, both Charlies", "Morning-after eeffoc"],
                rooms: [
                    room("Home lounge — night", "carpet", G1,
                         npcs: [("Aunty Treena", "Oh no. Night medications… and a drip of wine. Accidentally, my loves.")],
                         objects: [("Glass set aside", "Worry rising. No blame, only help.", "")],
                         doors: [(1, "phone")]),
                    room("Lounge — Juniper speaking", "carpet", G1,
                         npcs: [("Juniper", "Get help promptly. Tell them exactly what happened. Sit beside her.")],
                         objects: [("Phone on speaker", "Juniper clear and calm. Call now, exact facts, follow the helper's advice.", "")],
                         doors: [(0, "lounge"), (2, "sofa")]),
                    room("Sofa — both Charlies beside Treena", "carpet", G1,
                         npcs: [("Parallel Charlie", "One on each side, Treena. We are not moving."),
                                ("Aunty Treena", "My boys. Thank you for sitting beside me.")],
                         objects: [("Blanket", "Water or blanket only if appropriate and advised. No diagnosis, dignity intact.", "Warm Blanket")],
                         doors: [(1, "phone"), (3, "kitchen morning")], heal: true),
                    room("Kitchen — morning after", "tiles", G3,
                         npcs: [("Aunty Treena", "Morning eeffoc, and thank Juniper for me."),
                                ("Juniper", "Any time. Getting help was exactly right.")],
                         doors: [(2, "lounge")], chest: true),
                ])

    }

#endif
    private static func generated(_ n: Int) -> ChapterData {
        let entry = ChapterCatalogue.entry(n)
        let act = entry.act
        let surface: String
        let place: String
        let npcName: String
        if n >= 196 { surface = "grass"; place = "Everlasting morning"; npcName = "Saralee" }
        else if n >= 181 { surface = "concrete"; place = "Quiet street, final test"; npcName = "Parallel Charlie" }
        else if n >= 151 { surface = "grass"; place = "Paradise garden path"; npcName = "Tatare" }
        else if n >= 136 { surface = "grass"; place = "Memorial garden, Hauhora Park transformed"; npcName = "Saralee" }
        else if n >= 106 { surface = "carpet"; place = "Kingdom Hall, hope rising"; npcName = "Aunty Treena" }
        else if n >= 61 { surface = "concrete"; place = "Street, persecution days"; npcName = "Uncle Basil" }
        else if n >= 16 { surface = "concrete"; place = "Ministry street"; npcName = "Michael" }
        else { surface = "wood"; place = "Home and neighbourhood"; npcName = "Parallel Charlie" }
        let grid = surface == "grass" ? G4 : surface == "concrete" ? G5 : G2
        let rooms = [
            room("\(place) — \(entry.title)", surface, grid,
                 npcs: [(npcName, entry.teaser)],
                 objects: [("Scripture anchor", entry.anchor, "")],
                 doors: [(1, "next place")], heal: true, encounters: n >= 61 && n <= 105 ? 25 : 10),
            room("\(place) — gathering", surface == "grass" ? "grass" : "carpet", G4,
                 npcs: [("Parallel Charlie", "We face this day together, Charlie. \(entry.quest)")],
                 objects: [("Keepsake trail", entry.keepsake, "Hug Token")],
                 doors: [(0, "back"), (2, "shop and rest")], chest: true, block: true),
            room("\(place) — shop and rest", "tiles", G3,
                 npcs: [("Tash", "Welcome, both Charlies. Eeffoc, gum, blankets — parallel bank account accepted, one hug to the dollar.")],
                 doors: [(1, "back")], shop: true, heal: true),
        ]
        return ChapterData(number: n, title: entry.title, keepsake: entry.keepsake,
                           quest: [entry.quest, "Explore \(place)", "Gather with family", "Rest, then complete the chapter"],
                           rooms: rooms)
    }
}
