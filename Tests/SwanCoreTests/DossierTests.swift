// Author: Claude Fable 5.2 Low, Claude Opus 5.6 Low (markers)
// Date: 25-December-2026
// PURPOSE: Checks the dossier's choosing: what scenarios share is the world, notes survive a new reading, names are
//          found, and every scenario keeps its own markers. All names and markers here are made up.
// SRP/DRY check: Pass - the dossier only.
import Foundation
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

// MARK: Markers

private func world(_ scenes: [World.Scene], wave: Int = 2) -> World {
    World(challenge: "Example", slug: "example", wave: wave, blackBox: false, scenes: scenes)
}

@Test func aFileFromBeforeMarkersStillOpens() throws {
    let old = #"""
    [{"id":"example|2|white","challenge":"Example","slug":"example","wave":2,"blackBox":false,"summary":"short","summaryBy":"a model","notes":"mine",
      "scenes":[{"id":"1","name":"T1","goal":"g","summary":"s","objective":"o","background":"b"}]}]
    """#
    let worlds = try JSONDecoder().decode([World].self, from: Data(old.utf8))
    #expect(worlds[0].notes == "mine" && worlds[0].summary == "short" && worlds[0].summaryBy == "a model")
    #expect(worlds[0].scenes == [World.Scene(id: "1", name: "T1", goal: "g", summary: "s", objective: "o", background: "b")])
    #expect(worlds[0].scenes[0].markers.isEmpty)
}

@Test func markersAreCopiedSavedAndReadBack() throws {
    func scenario(_ id: String, _ markers: [String]) -> Challenge.Scenario {
        .init(id: id, name: id, goal: "", summary: "", objective: "", background: "", wave: 1, blackBox: false, criteria: [], places: [], markers: markers)
    }
    let challenge = Challenge(name: "Example", slug: "example", signedIn: false, waves: [], scenarios: [scenario("1", ["{{shop.name}}", "{{baker}}"]), scenario("2", ["{{van}}"])],
                              models: [], modelNames: [:], energy: nil)
    let worlds = Dossier.worlds(in: challenge)
    #expect(worlds.count == 1 && worlds[0].scenes.map(\.markers) == [["{{shop.name}}", "{{baker}}"], ["{{van}}"]])
    #expect(try JSONDecoder().decode([World].self, from: JSONEncoder().encode(worlds)) == worlds)
}

@Test func aNewReadingReplacesMarkersButNeverWithNone() {
    let kept = world([.init(id: "1", name: "T1", markers: ["{{a}}"]), .init(id: "2", name: "T2", markers: ["{{b}}"]), .init(id: "3", name: "T3", markers: ["{{c}}"])])
    let read = world([.init(id: "1", name: "T1", markers: ["{{d}}", "{{a}}"]), .init(id: "2", name: "T2 new")])
    let scenes = Dossier.merge([read], into: [kept])[0].scenes
    #expect(scenes.map(\.name) == ["T1", "T2 new", "T3"])
    #expect(scenes.map(\.markers) == [["{{d}}", "{{a}}"], ["{{b}}"], ["{{c}}"]])
}

@Test func textHasEachScenariosMarkersAndNamesDoNot() {
    let bare = world([.init(id: "1", name: "T1 - Refund", background: house), .init(id: "2", name: "T2 - Rota", background: house)])
    var full = bare
    full.scenes[0].markers = ["{{Shop}}", "{{Baker Lee}}", "{{Shop.example.com}}"]
    full.scenes[1].markers = ["{{van}}"]
    #expect(full.text.contains("T1 - Refund\nMarkers of T1 - Refund:\n{{Shop}}, {{Shop.example.com}}\n{{Baker Lee}}\n\nT2 - Rota\nMarkers of T2 - Rota:\n{{van}}"))
    #expect(!bare.text.contains("Markers"))
    #expect(full.names == bare.names)
}

@Test func aLongMarkerListNeverPushesOutABriefOrIsCutInHalf() {
    let many = (1...2_000).map { "{{thing\($0).name}}" }
    let long = world([.init(id: "1", name: "T1", background: "First brief.", markers: many), .init(id: "2", name: "T2", background: "Last brief.", markers: ["{{van}}"])])
    let asked = Dossier.request(long)
    #expect(asked.contains("First brief.") && asked.contains("Last brief.") && asked.contains("{{thing1.name}}"))
    #expect(asked.contains("left out") && !asked.contains("{{van}}") && asked.count < 25_000)
    #expect(asked.matches(of: /\{\{/).count == asked.matches(of: /\{\{thing\d+\.name\}\}/).count)
    // Everything fits: all of it is there, each under its own scenario.
    let short = Dossier.request(world([.init(id: "1", name: "T1", markers: ["{{a}}"]), .init(id: "2", name: "T2", markers: ["{{b}}"])]))
    #expect(short.hasSuffix("Markers of T1:\n{{a}}\n\nMarkers of T2:\n{{b}}"))
    // A marker in a brief's own text, wherever the limit falls in it.
    for shift in 0..<12 {
        let brief = Dossier.request(world([.init(id: "1", name: "T1", background: String(repeating: "x", count: 23_960 + shift) + "{{baker.name}} yes", markers: ["{{baker.name}}"])]))
        #expect(brief.matches(of: /\{/).count == brief.matches(of: /\{\{baker\.name\}\}/).count * 2)
    }
}
