import SwiftUI
struct ContentView: View {
    @StateObject private var game = NativeGame()
    var body: some View {
        VStack {
            Text("Parallel Blindness native")
            Text(game.status)
            Button("Play") { game.startChapter(1) }
            Button("North") { game.move(.north) }
            Button("Encourage") { game.encourage() }
        }
    }
}
struct ImportView: View {
    @ObservedObject var imports: ImportManager
    var body: some View { Text(imports.status) }
}
