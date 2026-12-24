// Author: Claude Fable 5.2 Low
// Date: 24-December-2026
// PURPOSE: Checks the dossier's choosing: what scenarios share is the world, notes survive a new reading, and names
//          are found. All names here are made up.
// SRP/DRY check: Pass - the dossier only.
import Testing
@testable import SwanCore

private let house = "Marlowe & Finch is a made-up bakery chain.\nIts help desk is run by Dana Okoro."

@Test func whatScenariosShareIsTheWorld() {
    let one = World.Scene(id: "1", name: "T1 - Refund", background: house + "\nThe refund tool is called Crumb.")
    let two = World.Scene(id: "2", name: "T2 - Rota", background: house + "\nThe rota lives in Proofer.")
    let world = World(challenge: "Example", slug: "example", wave: 2, blackBox: false, scenes: [one, two])
    #expect(world.shared.count == 2)
    #expect(world.own(two) == ["The rota lives in Proofer."])
    #expect(world.title == "Wave 2")
    let names = world.names.map(\.text)
    #expect(names.contains("Dana Okoro") && names.contains("Crumb") && !names.contains("Its"))
}

@Test func notesSurviveANewReading() {
    var kept = World(challenge: "Example", slug: "example", wave: 2, blackBox: false, scenes: [World.Scene(id: "1", name: "T1")])
    kept.notes = "mine"
    let read = World(challenge: "Example", slug: "example", wave: 2, blackBox: false, scenes: [World.Scene(id: "2", name: "T2")])
    let other = World(challenge: "Example", slug: "example", wave: 3, blackBox: false, scenes: [])
    let merged = Dossier.merge([read, other], into: [kept])
    #expect(merged.map(\.id) == [other.id, kept.id])
    #expect(merged[1].notes == "mine" && merged[1].scenes.map(\.id) == ["2", "1"])
}
