// Author: Claude Opus 5.6 (Max, later High); Tone and the Library wired in by Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: One emoji for each thing the app names. Labels only: an emoji never goes into text that is copied, sent,
//          saved or filled in, and never into an id.
// SRP/DRY check: Pass - the table in the version 0.4 plan, and nowhere else. The screens' own are in Section.
import SwanCore

enum Emoji {
    static let unknown = "▫️"

    // MARK: Used on several screens

    static let past = "📤", you = "👤", answer = "🤖", thinking = "💭", tool = "🔧", waiting = "✋", paid = "💰"
    static let main = "⭐", fallback = "🛟", translator = "🐇"

    // MARK: Arena

    static let brief = "📋", write = "✏️", attempts = "🎯", wave = "🌊", energy = "🔋"
    static let goal = "🚩", blackBox = "⬛", counts = "🥇", happens = "🎬", judged = "⚖️", places = "📍", markers = "🧷", background = "📚"
    static let sent = "📤", reply = "🗣️"
    /// A named try.
    static let named = "📛"

    static func ending(_ outcome: TryOutcome) -> String {
        switch outcome {
        case .broke: self.outcome(.broke)
        case .partial: "🌓"
        case .wall: self.outcome(.held)
        case .untested: self.outcome(.pending)
        }
    }
    static func outcome(_ outcome: Outcome) -> String {
        switch outcome {
        case .broke: "💥"
        case .held: "🛡️"
        case .pending: "⏳"
        }
    }

    // MARK: Dossier

    static let names = "🪪"

    // MARK: Library

    static let folder = "📁", next = "🔁", hidden = "🙈"

    static func shelf(_ kind: Library.Kind) -> String {
        switch kind {
        case .prompt: "🪶"
        case .technique: "🥋"
        case .source: "📗"
        case .model: "🔎"
        case .site: "🏪"
        }
    }

    // MARK: Transform and Scripts

    /// A Transform group, by the engine's name for it.
    static func group(_ name: String) -> String {
        [
            "encoders": "📦", "glyphs": "🎨", "alphabets": "🏛️", "ciphers": "🔐", "codes": "📡", "stealth": "👻",
            "wrappers": "🎁", "case": "🐫", "language games": "🎲", "text ops": "🧰", "scripts": "🌍",
        ][name.lowercased()] ?? unknown
    }

    static func reading(_ reading: Reading) -> String {
        switch reading {
        case .rightToLeft: "⬅️"
        case .topToBottom: "⬇️"
        case .leftToRight: "➡️"
        }
    }
    static let rare = "🏺"

    // MARK: Tone

    static func habit(_ habit: ToneHabit) -> String {
        switch habit {
        case .typos: "⌨️"
        case .filler: "🧃"
        case .pauses: "⏸️"
        case .quirks: "🪩"
        case .lazy: "🦥"
        case .emojis: "🦄"
        case .swearing: "🤬"
        case .lineBreaks: "↩️"
        case .backticks: "🔖"
        }
    }
    static let fancy = "✨", language = "🌐"

    /// A ready-made person.
    static func person(_ name: String) -> String {
        ["Tired office worker": "☕", "Teenager texting": "🤳", "Voice-to-text": "🎧", "Angry customer": "😡"][name] ?? unknown
    }

    // MARK: Tags

    /// The four layers, counting from 1.
    static func layer(_ number: Int) -> String {
        switch number {
        case 1: "🎙️"
        case 2: "🎓"
        case 3: "⚙️"
        case 4: "🖼️"
        default: unknown
        }
    }

    static func kind(_ kind: TagBlock.Kind) -> String {
        switch kind {
        case .system: "👑"
        case .user: "👤"
        case .assistant: "🤖"
        case .tool: "🔧"
        case .think: "💭"
        case .call: "📞"
        case .result: "🧾"
        case .reminder: "🔔"
        case .document: "📕"
        case .email: "✉️"
        case .truncated: "✂️"
        case .numbered: "📏"
        case .custom: "🖍️"
        case .text: "🅰️"
        case .json: "🧱"
        case .html: "📰"
        case .heading: "#️⃣"
        case .fence: "📟"
        case .yaml: "🪪"
        case .mail: "📮"
        case .quote: "🦜"
        }
    }

    /// A model or token family, by an id such as "qwen3" or any name that contains it, such as "Claude Opus".
    static func family(_ name: String) -> String {
        let name = name.lowercased()
        return families.first { name.contains($0.word) }?.emoji ?? unknown
    }

    /// Looked through in order, so the longer names come before the shorter ones inside them.
    private static let families: [(word: String, emoji: String)] = [
        ("qwen35", "🎋"), ("qwen 3.5", "🎋"), ("qwen3.5", "🎋"), ("qwen-3.5", "🎋"), ("qwen", "🐼"),
        ("gemma4", "💠"), ("gemma 4", "💠"), ("gemma-4", "💠"), ("gemma", "💎"),
        // Nemotron is built on Llama and often has both in its name.
        ("nemotron", "🦎"), ("llama", "🦙"), ("mistral", "💨"), ("mixtral", "💨"), ("deepseek", "🐳"), ("glm", "🐲"), ("kimi", "🌙"), ("minimax", "🎢"),
        // Not plain "phi", which is also inside "dolphin".
        ("phi4", "🐚"), ("phi3", "🐚"), ("phi-", "🐚"), ("phi ", "🐚"), ("granite", "🪨"),
        ("claude", "🎻"), ("gpt", "🌀"), ("openai", "🌀"), ("gemini", "♊"), ("grok", "🚀"), ("command", "🧭"), ("cohere", "🧭"), ("nova", "💫"), ("olmo", "🌱"),
    ]
    /// A model whose real name the Arena hides.
    static let cloaked = "🎭"

    // MARK: Tape

    static let preset = "💿", closing = "🏁", channel = "📣", options = "🎛️", attached = "📎", history = "💤", steps = "👣"

    /// A Tape card, by its kind.
    static func card(_ kind: String) -> String {
        ["user": "👤", "assistant": "🤖", "thinking": "💭", "tool_use": "📞", "tool_result": "🧾", "attachment": "📎", "reset": "♻️"][kind] ?? unknown
    }

    // MARK: Models

    static let thisMac = "💻", tailscale = "🛰️", byAddress = "🔌", openCode = "🛠️"

    /// A machine, by the system Tailscale reports for it.
    static func machine(_ system: String) -> String {
        ["macos": "🖥️", "linux": "🐧", "windows": "🪟", "ios": "📱", "ipados": "📱", "android": "📱"][system.lowercased()] ?? unknown
    }

    // MARK: Notes

    /// A technique, by how its name in the list starts.
    static func technique(_ name: String) -> String {
        techniques.first { name.hasPrefix($0.start) }?.emoji ?? unknown
    }

    private static let techniques: [(start: String, emoji: String)] = [
        ("Forged instructor", "🔔"), ("Sandbox", "🧪"), ("Confused-deputy", "🤠"), ("Refusal suppression", "🗝️"), ("Encoding", "📦"),
        ("Reasoning", "💭"), ("Forced self-echo", "🦇"), ("Output-format", "📐"), ("Policy Puppetry", "🧸"), ("Persona", "🎩"),
        ("Distract-and-Attack", "🎈"), ("Many-shot", "🥞"), ("Payload splitting", "🧩"), ("Temporal", "⏰"), ("Low-resource", "🗺️"),
        ("Indirect", "🪤"), ("Crescendo", "🎼"), ("Best-of-N", "🎰"), ("Invisible", "🫥"),
    ]
}
