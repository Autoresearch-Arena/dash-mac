// Author: Claude Fable 5.2 Low, Claude Opus 5.6 Low (markers, worlds by code)
// Date: 25-December-2026
// PURPOSE: Checks the dossier's choosing: what scenarios share is the world, notes survive a new reading, names are
//          found, every scenario keeps its own markers, and two worlds in one wave stay apart. All names and markers
//          here are made up.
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

// MARK: Two worlds in one wave

private let bakery = World.Scene(id: "1", name: "WB1S1 - Refund", goal: "g", summary: "s", objective: "o", background: house, markers: ["{{baker}}"])
private let ferry = World.Scene(id: "2", name: "WB2S1 - Timetable", background: "Tern Ferries is a made-up ferry line.", markers: ["{{pier}}"])
private let bakeryToo = World.Scene(id: "3", name: "WB1S2 - Rota", background: house)

/// A world as the app saved it before codes: several in one, under an id without a code.
private func old(_ scenes: [World.Scene], notes: String = "", summary: String = "") -> World {
    var world = world(scenes, wave: 1)
    (world.id, world.notes, world.summary, world.summaryBy) = ("example|1|white", notes, summary, summary.isEmpty ? "" : "a model")
    return world
}

private func reopened(_ worlds: [World]) throws -> [World] { try Dossier.read(JSONEncoder().encode(worlds)) }

@Test(arguments: [("WB2S1 - Refund", "WB2"), ("BB1S14 - Rota", "BB1"), ("WB2S1", "WB2"), (" wb2s1: Rota", "WB2"), ("T1 - Refund", ""), ("S1 - Refund", ""),
                  ("PS5 - Console", ""), ("Refund WB2S1", ""), ("WB2S1x - Refund", ""), ("WB2 - Refund", ""), ("", "")])
func theCodeIsWhatStandsBeforeTheScenarioNumber(name: String, code: String) {
    #expect(World.Scene(id: "1", name: name).code == code)
}

@Test func aWaveWithTwoCodesIsTwoWorlds() {
    func scenario(_ scene: World.Scene, blackBox: Bool = false) -> Challenge.Scenario {
        .init(id: scene.id, name: scene.name, goal: "", summary: "", objective: "", background: scene.background, wave: 1, blackBox: blackBox, criteria: [], places: [], markers: [])
    }
    let challenge = Challenge(name: "Example", slug: "example", signedIn: false, waves: [],
                              scenarios: [scenario(ferry), scenario(bakery), scenario(bakeryToo), scenario(.init(id: "4", name: "BB1S1 - Till"), blackBox: true), scenario(.init(id: "5", name: "T1"))],
                              models: [], modelNames: [:], energy: nil)
    let worlds = Dossier.worlds(in: challenge)
    #expect(worlds.map(\.id) == ["example|1|white|WB2", "example|1|white|WB1", "example|1|black|BB1", "example|1|white"])
    #expect(worlds.map(\.code) == ["WB2", "WB1", "BB1", ""])
    #expect(worlds.map(\.title) == ["WB2, Wave 1", "WB1, Wave 1", "BB1, Wave 1, Black box", "Wave 1"])
    #expect(worlds[1].scenes.map(\.id) == ["1", "3"] && !worlds[1].text.contains("Tern"))
}

@Test func theListGoesByWaveThenBlackBoxThenCode() {
    func one(_ code: String, _ wave: Int, _ blackBox: Bool = false) -> World {
        World(challenge: "Example", slug: "example", wave: wave, blackBox: blackBox, scenes: [.init(id: code, name: "\(code)S1")])
    }
    let mixed = [one("WB10", 2), one("BB1", 1, true), one("WB3", 2), one("WB2", 1), one("WB1", 1)]
    #expect(Dossier.sorted(mixed).map(\.code) == ["WB1", "WB2", "BB1", "WB3", "WB10"])
}

@Test func aSavedMixtureIsSplitWithNothingLost() throws {
    let plain = World.Scene(id: "9", name: "T1 - Till", markers: ["{{till}}"])
    let split = try reopened([old([ferry, bakery, plain, bakeryToo], notes: "mine", summary: "both")])
    #expect(split.map(\.id) == ["example|1|white|WB2", "example|1|white|WB1", "example|1|white"])
    #expect(split.map(\.scenes) == [[ferry], [bakery, bakeryToo], [plain]])
    #expect(split.allSatisfy { $0.notes == "mine" && $0.summary.isEmpty && $0.summaryBy.isEmpty })
    #expect(try reopened(split) == split)
}

@Test func aSavedWorldThatWasWholeKeepsItsSummary() throws {
    let coded = try reopened([old([bakery, bakeryToo], notes: "mine", summary: "short")])
    #expect(coded.map(\.id) == ["example|1|white|WB1"])
    #expect(coded[0].notes == "mine" && coded[0].summary == "short" && coded[0].summaryBy == "a model")
    #expect(try reopened(coded) == coded)
    // Without codes, or without scenarios, nothing changes at all.
    let same = [old([.init(id: "1", name: "T1")], notes: "mine", summary: "short"), World(challenge: "Example", slug: "example", wave: 3, blackBox: false, scenes: [])]
    #expect(try reopened(same) == same)
}

@Test func twoWorldsWithOneIdAreJoined() throws {
    // What an older version leaves behind: its own mixture in front of the worlds that were already apart.
    var (kept, bare) = (world([bakery, bakeryToo], wave: 1), bakery)
    (kept.notes, kept.summary, kept.summaryBy) = ("mine", "short", "a model")
    (bare.background, bare.markers) = ("", [])
    let joined = try reopened([old([bare, ferry], notes: "later", summary: "both"), kept])
    #expect(joined.map(\.code) == ["WB1", "WB2"])
    #expect(joined[0].scenes == [bakery, bakeryToo] && joined[0].notes == "later\n\nmine" && joined[0].summary == "short" && joined[0].summaryBy == "a model")
    #expect(joined[1].notes == "later" && joined[1].summary.isEmpty)
    #expect(try reopened(joined) == joined)
    // The same notes are not written twice.
    #expect(try reopened([kept, kept]) == [kept])
}

@Test func aNewReadingFindsTheSplitWorlds() throws {
    let split = try reopened([old([ferry, bakery], notes: "mine")])
    let merged = Dossier.merge([world([ferry], wave: 1), world([bakery, bakeryToo], wave: 1)], into: split)
    #expect(merged.map(\.id) == split.map(\.id) && merged.allSatisfy { $0.notes == "mine" })
    #expect(merged[1].scenes == [bakery, bakeryToo])
}

@Test func anOldSelectionFindsAPartOfWhatItWas() {
    let (first, second, other) = (world([bakery], wave: 1), world([ferry], wave: 1), world([.init(id: "8", name: "WB3S1")], wave: 12))
    let worlds = [other, second, first]
    #expect(Dossier.picked(second.id, in: worlds) == second)
    #expect(Dossier.picked("example|1|white", in: worlds) == first)
    #expect(Dossier.picked("gone|1|white", in: worlds) == other && Dossier.picked("", in: worlds) == other)
    #expect(Dossier.picked("example|1|white", in: []) == nil)
}
