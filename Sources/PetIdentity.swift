import Foundation

/// A summonable character can have several saved species (Whitemon's evolution stages).
enum PetCharacter: String, CaseIterable {
    case cuteGirl = "mochi"
    case blondeGirl = "blonde"
    case whitemon = "whitemon"

    var title: String {
        switch self {
        case .cuteGirl: return "Cute Girl"
        case .blondeGirl: return "Blonde Girl"
        case .whitemon: return "Whitemon"
        }
    }

    var icon: String {
        switch self {
        case .cuteGirl: return "🎀"
        case .blondeGirl: return "🌼"
        case .whitemon: return "🥚"
        }
    }

    var species: Set<String> {
        self == .whitemon ? ["whitemon", "whitemon2", "whitemon3"] : [rawValue]
    }
}

/// Missing species identifies pets saved before the multi-character catalogue existed.
struct SavedPet: Codable {
    var id: String
    var name: String
    var hue: Double
    var hunger: Double
    var energy: Double
    var happiness: Double
    var species: String? = nil

    /// Whitemon was first released under the wrong name; saves from then still say "togepi".
    private var isMisnamedWhitemon: Bool { species == "togepi" }

    var speciesID: String { isMisnamedWhitemon ? "whitemon" : species ?? "mochi" }

    /// Corrects the old default name, but keeps a name the user chose.
    var displayName: String { isMisnamedWhitemon && name == "Togepi" ? "Whitemon" : name }
}
