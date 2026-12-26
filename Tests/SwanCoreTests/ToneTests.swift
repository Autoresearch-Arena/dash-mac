// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: Checks the choosing behind the Tone screen: nothing on changes nothing, the engine knows every habit, a roll
//          can be made again, and saved tones read back.
// SRP/DRY check: Pass - what each habit does to a text is checked with the transforms, on the website's side.
import Foundation
import Testing
@testable import SwanCore

private let message = "I am very tired of this. The server is down and nobody knows why.\nPlease check the logs, because we can not wait. It is going to be a long night."

@Test func aToneWithNothingOnHasNoSteps() {
    #expect(Tone().steps.isEmpty)
    var tone = Tone([.typos: 30])
    tone[.typos] = 0
    #expect(tone.steps.isEmpty && tone == Tone())
}

@Test func theEngineKnowsEveryHabitAndEveryOneRuns() async throws {
    #expect(Set(ToneHabit.running) == Set(ToneHabit.allCases) && ToneHabit.running.count == ToneHabit.allCases.count)
    let engine = try DashEngine()
    for habit in ToneHabit.allCases {
        let done = try await engine.run(Tone([habit: 100], fancy: 100).steps, on: message)
        #expect(done.error == nil && done.output != message, "\(habit)")
    }
}

@Test func aRollCanBeMadeAgain() async throws {
    let engine = try DashEngine()
    for person in NamedTone.people {
        var tone = person.tone
        let first = try await engine.run(tone.steps, on: message).output
        #expect(try await engine.run(tone.steps, on: message).output == first)
        tone.roll = 7
        #expect(try await engine.run(tone.steps, on: message).output != first, "\(person.name)")
        #expect(tone.sounds(like: person.tone))
    }
}

@Test func savedTonesReadBack() throws {
    let data = try JSONEncoder().encode(NamedTone.people)
    #expect(try JSONDecoder().decode([NamedTone].self, from: data) == NamedTone.people)
}
