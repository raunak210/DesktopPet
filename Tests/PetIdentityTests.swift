import Foundation

@main struct PetIdentityTests {
    static func main() throws {
        let legacy = Data("""
        [{"id":"original-pet","name":"Mochi","hue":2.3,"hunger":71,"energy":83,"happiness":92}]
        """.utf8)
        let decoder = JSONDecoder()
        let old = try decoder.decode([SavedPet].self, from: legacy)
        precondition(old[0].speciesID == "mochi", "Old saves must still restore the original pet")
        precondition(old[0].hue == 2.3 && old[0].hunger == 71, "Keep existing colours and needs")
        let whitemon = SavedPet(id: "egg-pet", name: "Renamed Whitemon", hue: 0, hunger: 62,
                               energy: 74, happiness: 96, species: "whitemon")
        let encoded = try JSONEncoder().encode(old + [whitemon])
        let restored = try decoder.decode([SavedPet].self, from: encoded)
        precondition(restored.count == 2 && restored[0].id == "original-pet")
        precondition(restored[1].speciesID == "whitemon" && restored[1].name == "Renamed Whitemon")
        precondition(restored[1].hunger == 62 && restored[1].energy == 74 && restored[1].happiness == 96)
        let misnamed = Data("""
        [{"id":"a","name":"Togepi","hue":0,"hunger":69,"energy":97,"happiness":67,"species":"togepi"},
         {"id":"b","name":"Eggy","hue":0,"hunger":50,"energy":50,"happiness":50,"species":"togepi"}]
        """.utf8)
        let corrected = try decoder.decode([SavedPet].self, from: misnamed)
        precondition(corrected.allSatisfy { $0.speciesID == "whitemon" }, "Old Togepi saves must load as Whitemon")
        precondition(corrected[0].displayName == "Whitemon" && corrected[1].displayName == "Eggy",
                     "Correct the old default name but keep custom names")
        precondition(old[0].displayName == "Mochi" && restored[1].displayName == "Renamed Whitemon")
        let blonde = SavedPet(id: "blonde-pet", name: "Luna", hue: 0, hunger: 63,
                              energy: 72, happiness: 85, species: "blonde")
        let mixed = try decoder.decode([SavedPet].self, from: JSONEncoder().encode(old + [whitemon, blonde]))
        precondition(mixed.map(\.speciesID) == ["mochi", "whitemon", "blonde"])
        precondition(mixed[2].displayName == "Luna" && mixed[2].hunger == 63 && mixed[2].energy == 72 && mixed[2].happiness == 85)
        precondition(PetCharacter.allCases.count == 3 && PetCharacter.whitemon.species.contains("whitemon3"))
        print("PASS: legacy saves, all three characters, custom names and needs survive round-trip")
    }
}
