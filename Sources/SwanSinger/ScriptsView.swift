// Author: Claude Opus 5.6 (Low, later Max and High)
// Date: 23-December-2026
// PURPOSE: The Scripts screen: one text, and the world's scripts as tiles by the direction they are read in. A picked
//          script can respell the text on this Mac, as you type, or have it translated by your own model. Google is
//          asked only by its own button, for one language at a time.
// SRP/DRY check: Pass - respelling is SwanCore's Scripts, Google is its Translator, asking models is ModelRoles, columns
//          are ColumnsView and rows ExactTextView.
import SwanCore
import SwiftUI

/// One card: the text in another script's letters, or a translation.
struct ScriptAnswer: Identifiable {
    let id = UUID()
    let script: Script
    /// Nil for a respelling.
    var language: TranslateLanguage?
    /// The text it was made from and who was asked, so the same thing is not asked twice.
    var source = ""
    var service = ""
    /// The box a translation's text came from. By the time it is put back, the screen may hold another box's text.
    var origin: Origin?
    var text = ""
    /// How it was made, such as "Translated by Google".
    var maker = ""
    var problem: String?
    var working = false

    var name: String { language.map(script.label) ?? script.name }
}

private extension Script {
    /// The script with the language it is translated into, without saying "Arabic: Arabic".
    func label(_ language: TranslateLanguage) -> String {
        language.label.hasPrefix(name) ? language.label : "\(name): \(language.label)"
    }
}

@MainActor @Observable
final class ScriptsModel {
    var input: String {
        didSet {
            UserDefaults.standard.set(input, forKey: "translateInput")
            respellAgain()
        }
    }
    /// Script ids, in the order they were picked. The last one is the one Google's button is for.
    private(set) var picked: [String] { didSet { UserDefaults.standard.set(picked, forKey: "scriptsPicked") } }
    /// The language to translate into, by script id.
    private var languages: [String: String] { didSet { UserDefaults.standard.set(languages, forKey: "scriptsLanguages") } }
    /// Empty means your translator model, or the main one if none is picked; otherwise the id of another of your own models.
    var service: String { didSet { UserDefaults.standard.set(service, forKey: "translateService") } }
    /// Newest first.
    private(set) var answers: [ScriptAnswer] = []
    /// Every language a script can be translated into, by script id.
    private(set) var choices: [String: [TranslateLanguage]] = [:]
    private(set) var running = false
    private(set) var problem: String?

    /// What the last past submission put in the box, to tell it from text you typed.
    @ObservationIgnored private var pulled: String?
    private let roles: ModelRoles
    @ObservationIgnored private var translator: Translator?
    @ObservationIgnored private var limit = 0
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var respelling: Task<Void, Never>?

    init(roles: ModelRoles) {
        self.roles = roles
        let saved = UserDefaults.standard
        let text = saved.string(forKey: "translateInput")
        input = text ?? Example.text
        // The example is not something you typed, so a past submission may replace it.
        pulled = text == nil ? Example.text : nil
        picked = saved.stringArray(forKey: "scriptsPicked") ?? []
        languages = saved.dictionary(forKey: "scriptsLanguages") as? [String: String] ?? [:]
        service = saved.string(forKey: "translateService") ?? ""
    }

    func start() async {
        guard translator == nil else { return }
        do {
            let engine = try await Task.detached { try DashEngine() }.value
            let catalog = try await engine.translateCatalog()
            let claimed = Set(Scripts.all.flatMap(\.alphabets))
            for script in Scripts.all {
                // An alphabet no script claims goes with Latin, so that no language is ever out of reach.
                choices[script.id] = catalog.languages.filter {
                    script.alphabets.contains($0.alphabet) || (script.id == "Latn" && !claimed.contains($0.alphabet))
                }
            }
            limit = catalog.limit
            translator = Translator(engine: engine, catalog: catalog)
            if UserDefaults.standard.stringArray(forKey: "scriptsPicked") == nil { pickFirst() }
        } catch { problem = error.localizedDescription }
    }

    /// The first time, start from the languages the Translate screen remembered.
    private func pickFirst() {
        let old = UserDefaults.standard.stringArray(forKey: "translateLanguages") ?? ["ar"]
        for script in Scripts.all {
            guard !picked.contains(script.id), let language = choices[script.id]?.first(where: { old.contains($0.code) }) else { continue }
            languages[script.id] = language.code
            picked.append(script.id)
        }
    }

    // MARK: Picking

    var pickedScripts: [Script] { picked.compactMap(Scripts.script) }
    var respellable: [Script] { pickedScripts.filter(\.respells) }
    var translatable: [(script: Script, language: TranslateLanguage)] {
        pickedScripts.compactMap { script in language(of: script).map { (script, $0) } }
    }
    /// What Google's button is for.
    var lit: (script: Script, language: TranslateLanguage)? { translatable.last }

    func toggle(_ script: Script) {
        if let index = picked.firstIndex(of: script.id) { picked.remove(at: index) } else { picked.append(script.id) }
    }
    func pickAll() { picked += Scripts.all.map(\.id).filter { !picked.contains($0) } }
    func pickNone() { picked = [] }

    /// The language you chose for a script, or its best known one. Nil when nothing translates into it.
    func language(of script: Script) -> TranslateLanguage? {
        guard let choices = choices[script.id] else { return nil }
        return choices.first { $0.code == languages[script.id] } ?? choices.first { ["ar", "he", "en"].contains($0.code) } ?? choices.first
    }

    func choose(_ language: TranslateLanguage, for script: Script) {
        languages[script.id] = language.code
        light(script)
    }

    /// Makes a picked script the one Google's button is for.
    func light(_ script: Script) { picked = picked.filter { $0 != script.id } + [script.id] }

    // MARK: Respelling

    var hasText: Bool { !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// One card for each picked script that can do it. The cards follow the text as you type.
    func respell() {
        let scripts = respellable
        answers.removeAll { answer in answer.language == nil && scripts.contains(answer.script) }
        answers.insert(contentsOf: scripts.map { ScriptAnswer(script: $0, maker: "Respelled on this Mac") }, at: 0)
        respellAgain()
    }

    /// Away from the main thread, because a long text in many scripts takes long enough to make typing stutter.
    private func respellAgain() {
        respelling?.cancel()
        let (text, cards) = (input, answers.filter { $0.language == nil })
        respelling = Task {
            for card in cards {
                let respelled = await Task.detached { Scripts.respell(text, in: card.script) }.value
                if Task.isCancelled { return }
                update(card.id) { $0.text = respelled }
            }
        }
    }

    // MARK: Translating

    /// The model picked just for this screen, if there is one.
    private func ownModel(in models: [ModelChoice]) -> ModelChoice? { models.first { $0.id == service } }

    /// False when there is no model to ask at all.
    var hasModel: Bool { !service.isEmpty || !roles.translateLine().isEmpty }
    /// Who translates when nothing else is picked here, and whether that is the translator or only the main model.
    var usualModel: (model: ModelChoice, isTranslator: Bool)? {
        roles.translator.map { ($0, true) } ?? roles.main.map { ($0, false) }
    }
    /// Google refused not long ago. Asking again too soon is what gets a whole address shut out for hours.
    private(set) var googleRestsUntil: Date? = (UserDefaults.standard.object(forKey: "googleRestsUntil") as? Date).flatMap { $0 > .now ? $0 : nil } {
        didSet { UserDefaults.standard.set(googleRestsUntil, forKey: "googleRestsUntil") }
    }
    var googleResting: Bool { googleRestsUntil.map { $0 > .now } ?? false }
    private var canAsk: Bool { !running && translator != nil && hasText }
    var canTranslate: Bool { canAsk && hasModel && !translatable.isEmpty }
    var canAskGoogle: Bool { canAsk && lit != nil && !googleResting }

    /// Asks your own model for every picked script, one after another: one model answers fastest undisturbed.
    func translate(models: [ModelChoice], from origin: Origin?) {
        guard canTranslate else { return }
        let first = ownModel(in: models)
        guard service.isEmpty || first != nil else {
            problem = "That model is not available right now. Pick another."
            return
        }
        run(translatable, service: first?.id ?? roles.translateLine().first?.id ?? "", from: origin) { [roles] text, language, id in
            var (written, credit, speaker) = ("", "", "")
            for try await part in roles.askTranslator([ChatMessage(role: .user, text: Translator.request(text, to: language))], first: first) {
                switch part {
                case .speaker(let model, let reason):
                    (credit, speaker) = ("Translated by \(model.name) on \(model.source)\(reason == nil ? "" : ", stepping in")", model.id)
                    self.update(id) { $0.maker = "Asking \(model.name)" }
                case .loading(let model): self.update(id) { $0.maker = "Loading \(model.name), which can take minutes" }
                case .piece(let piece, _):
                    written += piece
                    let soFar = written.trimmingCharacters(in: .whitespacesAndNewlines)
                    // Filed under who really answered, so that the main model is still asked once it is back.
                    if !soFar.isEmpty { self.update(id) { ($0.text, $0.maker, $0.service) = (soFar, credit, speaker) } }
                case .speed: break
                case .plain:
                    credit += ", at its server's own settings because it refused the temperature"
                    self.update(id) { if !$0.text.isEmpty { $0.maker = credit } }
                }
            }
            try Task.checkCancellation()
            if written.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw EngineError(message: "The model sent no translation.") }
        }
    }

    /// Asks Google for one language, the lit one.
    func askGoogle(from origin: Origin?) {
        guard canAskGoogle, let lit, let translator else { return }
        run([lit], service: "google", from: origin) { text, language, id in
            self.update(id) { $0.maker = "Asking Google" }
            let translated: String
            do { translated = try await translator.google(text, to: language) } catch let refused as Translator.Refused {
                self.googleRestsUntil = Date.now.addingTimeInterval(10 * 60)
                throw refused
            }
            self.update(id) { ($0.text, $0.maker) = (translated, "Translated by Google") }
        }
    }

    private func run(_ targets: [(script: Script, language: TranslateLanguage)], service: String, from origin: Origin?,
                     ask: @escaping (String, TranslateLanguage, ScriptAnswer.ID) async throws -> Void) {
        guard input.unicodeScalars.count <= limit else {
            problem = "That is longer than \(limit.formatted()) characters, the most one translation takes."
            return
        }
        let text = input
        problem = nil
        running = true
        work = Task {
            for (script, language) in targets {
                let same = { (answer: ScriptAnswer) in
                    answer.language == language && answer.service == service && answer.origin == origin && answer.source.utf8.elementsEqual(text.utf8)
                }
                // Google is not asked the same thing twice: that card comes up again, and closing it first asks afresh.
                // Your own model is asked every time, because it runs hot and words each answer differently.
                if service == "google", let index = answers.firstIndex(where: { same($0) && $0.problem == nil }) {
                    answers.insert(answers.remove(at: index), at: 0)
                    continue
                }
                answers.removeAll { same($0) && $0.problem != nil }
                let answer = ScriptAnswer(script: script, language: language, source: text, service: service, origin: origin,
                                          maker: "Asking", working: true)
                answers.insert(answer, at: 0)
                do {
                    try await ask(text, language, answer.id)
                } catch {
                    update(answer.id) {
                        $0.problem = Task.isCancelled ? "Stopped" : error.localizedDescription
                        if $0.text.isEmpty { $0.maker = "Not translated" }
                    }
                }
                update(answer.id) { $0.working = false }
                if Task.isCancelled { break }
            }
            running = false
        }
    }

    func stop() { work?.cancel() }

    // MARK: Answers

    private func update(_ id: ScriptAnswer.ID, _ change: (inout ScriptAnswer) -> Void) {
        if let index = answers.firstIndex(where: { $0.id == id }) { change(&answers[index]) }
    }

    func close(_ id: ScriptAnswer.ID) { answers.removeAll { $0.id == id } }
    func closeAll() { answers.removeAll { !$0.working } }

    var everything: String {
        answers.filter { !$0.text.isEmpty }.map { "\($0.name)\n\($0.text)" }.joined(separator: "\n\n")
    }
}

extension ScriptsModel: TextScreen {
    func take(_ text: String) {
        pulled = nil   // see TransformModel's take(_:)
        if input == text { input = "" }   // see TransformModel's fill(_:)
        input = text
    }
    func take(_ past: PastInHand) {
        guard let field = past.field else { return }
        take(field.text)
        pulled = field.text
    }
    var isUntouched: Bool { input.isEmpty || pulled.map { input.utf8.elementsEqual($0.utf8) } ?? false }
}

// MARK: - The screen

struct ScriptsView: View {
    @Bindable var model: ScriptsModel
    @Environment(Desk.self) private var desk

    var body: some View {
        GeometryReader { space in
            // The strip that shows which past submission this is comes on top, so it takes nothing from the text.
            let strip: CGFloat = desk.past.inHand != nil || desk.past.problem != nil ? 29 : 0
            let textHeight = (space.size.height < 700 ? 120 : 160) + strip
            VStack(spacing: 8) {
                TextPane(title: "Text", text: model.input) {
                    PastButton(screen: .scripts)
                    Button("Clear") { model.input = "" }.disabled(model.input.isEmpty)
                } content: {
                    PastStrip(screen: .scripts)
                    ExactTextView(text: $model.input)
                }
                .frame(height: textHeight)
                // All the tiles, unless that leaves too little for the buttons and one answer (270). Then they scroll.
                TileBoard(picked: Set(model.picked), tallest: max(100, space.size.height - textHeight - 270), pick: model.toggle)
                ActionBar(model: model)
                AnswerList(model: model)
            }
            .padding(10)
        }
        .background(Palette.ground)
        .navigationTitle("Scripts")
        .task { await model.start() }
    }
}

// MARK: Tiles

private struct TileBoard: View {
    let picked: Set<String>
    let tallest: CGFloat
    let pick: (Script) -> Void
    /// The height of all the tiles at this width.
    @State private var height: CGFloat = 270

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(Reading.allCases, id: \.self) { reading in TileGroup(reading: reading, picked: picked, pick: pick) }
                RareGroup(picked: picked, pick: pick)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(height, tallest))
    }
}

private struct TileGroup: View {
    let reading: Reading
    let picked: Set<String>
    let pick: (Script) -> Void

    private var title: String {
        switch reading {
        case .rightToLeft: "Right to left"
        case .topToBottom: "Top to bottom"
        case .leftToRight: "Left to right"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            NameLabel(emoji: Emoji.reading(reading), text: title)
                .fontWeight(.semibold).frame(width: 112, height: 44, alignment: .leading)
            LazyVGrid(columns: ScriptTile.columns, spacing: 5) {
                ForEach(Scripts.all.filter { $0.reading == reading && !$0.rare }) { script in
                    ScriptTile(script: script, picked: picked.contains(script.id)) { pick(script) }
                }
            }
        }
    }
}

/// Ancient, invented and little-used scripts, folded away so the living ones keep the room. Whether it is open
/// is remembered.
private struct RareGroup: View {
    let picked: Set<String>
    let pick: (Script) -> Void
    @AppStorage("scripts.rareOpen") private var open = false

    private var scripts: [Script] { Scripts.all.filter(\.rare) }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button { open.toggle() } label: {
                HStack(spacing: 6) {
                    NameLabel(emoji: Emoji.rare, text: "Rare").fontWeight(.semibold)
                    Image(systemName: open ? "chevron.down" : "chevron.right").font(.caption).accessibilityHidden(true)
                }
                .frame(width: 112, height: open ? 44 : 20, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(open ? "Hide the rare and ancient scripts" : "Show the rare and ancient scripts")
            .accessibilityValue(open ? "Open" : "Closed")
            if open {
                LazyVGrid(columns: ScriptTile.columns, spacing: 5) {
                    ForEach(scripts) { script in
                        ScriptTile(script: script, picked: picked.contains(script.id)) { pick(script) }
                    }
                }
            } else {
                // Picked ones are named, so a folded group never hides what Respell is about to use.
                let chosen = scripts.filter { picked.contains($0.id) }.map(\.name)
                Text(chosen.isEmpty ? "\(scripts.count) scripts, such as Cherokee and Linear B" : "\(scripts.count) scripts, picked: \(chosen.joined(separator: ", "))")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
            }
        }
    }
}

private struct ScriptTile: View {
    /// Just wide enough for the longest name, Vietnamese marks.
    static let columns = [GridItem(.adaptive(minimum: 98), spacing: 5)]
    let script: Script
    let picked: Bool
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            Group {
                if script.reading == .topToBottom {
                    HStack(spacing: 6) {
                        SampleColumn(script: script)
                        Text(script.name)
                    }
                } else {
                    VStack(spacing: 0) {
                        Text(verbatim: script.sample).font(.system(size: 16)).frame(height: 24)
                        Text(script.name)
                    }
                }
            }
            .font(.system(size: 11)).lineLimit(1)
            .foregroundStyle(picked ? Palette.onAccent : Color.primary)
            .frame(maxWidth: .infinity).frame(height: 44)
            .background(picked ? Palette.accent : Palette.panel, in: .rect(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(picked ? .clear : Palette.line) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(script.note.isEmpty ? script.name : "\(script.name). \(script.note)")
        .accessibilityLabel(script.name)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// The sample letters one under the other. Mongolian's join up, so they are drawn as a line and turned instead.
private struct SampleColumn: View {
    let script: Script

    var body: some View {
        if script.id == "Mong" {
            Text(verbatim: script.sample).font(.system(size: 15)).fixedSize().rotationEffect(.degrees(90)).frame(width: 18, height: 40)
        } else {
            Text(verbatim: script.sample.prefix(3).map(String.init).joined(separator: "\n"))
                .font(.system(size: 11)).lineLimit(3).lineSpacing(-2).fixedSize().frame(width: 18, height: 40)
        }
    }
}

// MARK: What to do with the picked scripts

private struct ActionBar: View {
    @Bindable var model: ScriptsModel
    @Environment(Desk.self) private var desk
    private var ownModels: [ModelChoice] { desk.chat.models.filter { !ChatModel.isOpenCode($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                let (respells, translates) = (model.respellable, model.translatable)
                Button(respells.count > 1 ? "Respell in \(respells.count) Scripts" : "Respell") { model.respell() }
                    .disabled(respells.isEmpty || !model.hasText)
                    .help("The same words in another script's letters, done on this Mac. The answers follow the text as you type.")
                if model.running {
                    Button("Stop", systemImage: "stop.fill") { model.stop() }.labelStyle(.titleAndIcon).keyboardShortcut(".")
                } else {
                    Button(translates.count > 1 ? "Translate into \(translates.count) Languages" : "Translate") {
                        model.translate(models: ownModels, from: desk.origin(for: .scripts))
                    }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return).disabled(!model.canTranslate)
                        .help("Ask your own model, one language after another. Command-Return")
                }
                Text("with")
                Picker("Translate with", selection: $model.service) {
                    Text(model.usualModel.map { "\($0.isTranslator ? "Translator" : "Main Model"), \($0.model.name)" } ?? "Translator").tag("")
                    ForEach(ownModels) { Text("\($0.name) (\($0.source))").tag($0.id) }
                    if !model.service.isEmpty, !ownModels.contains(where: { $0.id == model.service }) {
                        Text("Model not available").tag(model.service)
                    }
                }
                .labelsHidden().frame(maxWidth: 240).disabled(model.running)
                HeatFields(roles: desk.roles).disabled(model.running)
                Spacer(minLength: 0)
                // A last resort, for someone with no model of their own.
                if !model.hasModel {
                    Button(model.googleResting ? "Google Is Resting" : model.lit.map { "Ask Google for \($0.language.label)" } ?? "Ask Google") {
                        model.askGoogle(from: desk.origin(for: .scripts))
                    }
                        .disabled(!model.canAskGoogle)
                        .help(model.googleRestsUntil.map { "Google refused. It can be asked again after \($0.formatted(date: .omitted, time: .shortened))." }
                              ?? "Sends this text to Google Translate, for this one language.")
                }
            }
            PickedRow(model: model)
            Text("Respelling is not translation: it keeps the words and changes the letters. " + (model.hasModel
                 ? "Translating is done by your own model and never by Google."
                 : "To translate with your own model, pick a small fast one as Translator under Models. Until then Google can be asked, one language at a time."))
                .font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1)
        }
        .controlSize(.small)
        .task { if ownModels.isEmpty { await desk.chat.loadModels() } }
    }
}

/// The two numbers that say how freely the translator picks its words. They start high on purpose.
private struct HeatFields: View {
    @Bindable var roles: ModelRoles

    var body: some View {
        HStack(spacing: 4) {
            Text("temperature")
            TextField("Temperature", value: $roles.translateTemperature, format: .number.precision(.fractionLength(0...2)))
                .frame(width: 40).help("How freely the model picks its words when translating, from 0 to 2. Starts at \(ModelRoles.usualTemperature.formatted()), which is high: livelier wording, and a wrong word now and then.")
            Text("top p")
            TextField("Top p", value: $roles.translateTopP, format: .number.precision(.fractionLength(0...2)))
                .frame(width: 40).help("How much of the model's list of likely words it may pick from, up to 1, which is all of it. Starts at \(ModelRoles.usualTopP.formatted()).")
        }
        .textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing)
    }
}

private struct PickedRow: View {
    let model: ScriptsModel

    var body: some View {
        HStack(spacing: 8) {
            if model.picked.isEmpty { Text("Click a script to pick it.").foregroundStyle(Palette.quiet) }
            ScrollView(.horizontal) {
                HStack(spacing: 5) {
                    ForEach(model.pickedScripts) { script in
                        PickedChip(script: script, language: model.language(of: script), choices: model.choices[script.id] ?? [],
                                   lit: script.id == model.lit?.script.id, choose: { model.choose($0, for: script) }, light: { model.light(script) })
                    }
                }
            }
            .scrollIndicators(.never)
            Button("Pick All") { model.pickAll() }
            Button("Pick None") { model.pickNone() }.disabled(model.picked.isEmpty)
        }
        .frame(height: 22)
    }
}

/// A picked script and the language it will be translated into. The lit one is the one Google's button is for.
private struct PickedChip: View {
    let script: Script
    let language: TranslateLanguage?
    let choices: [TranslateLanguage]
    let lit: Bool
    let choose: (TranslateLanguage) -> Void
    let light: () -> Void

    var body: some View {
        if let language, choices.count > 1 {
            Menu {
                ForEach(choices) { choice in Button(choice.label) { choose(choice) } }
            } label: {
                Chip(text: "\(script.label(language)) ▾", lit: lit)
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        } else if let language {
            Button(action: light) { Chip(text: script.label(language), lit: lit) }
                .buttonStyle(.plain)
        } else {
            Chip(text: "\(script.name): respell only").foregroundStyle(Palette.quiet)
        }
    }
}

// MARK: Answers

private struct AnswerList: View {
    let model: ScriptsModel

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Answers") {
                Button("Copy All") { Clipboard.copy(model.everything) }.disabled(model.answers.isEmpty)
                Button("Close All") { model.closeAll() }.disabled(model.answers.isEmpty)
            }
            ProblemBar(text: model.problem)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 420), spacing: 8, alignment: .top)], spacing: 8) {
                    ForEach(model.answers) { answer in AnswerCard(answer: answer) { model.close(answer.id) } }
                }
            }
            .overlay {
                if model.answers.isEmpty { Text("Respellings and translations appear here, newest first.").foregroundStyle(Palette.quiet) }
            }
        }
    }
}

private struct AnswerCard: View {
    let answer: ScriptAnswer
    let close: () -> Void
    @Environment(Desk.self) private var desk

    var body: some View {
        // A respelling follows the text on screen, so it belongs wherever that does.
        let origin = answer.language == nil ? desk.origin(for: .scripts) : answer.origin
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(answer.name).fontWeight(.semibold).lineLimit(1).layoutPriority(1)
                    Text(answer.maker).foregroundStyle(Palette.quiet).lineLimit(1).help(answer.maker)
                    if answer.working { ProgressView().controlSize(.mini) }
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        PutBackButton(text: answer.text, screen: .scripts, from: origin)
                        SendMenu(text: answer.text, screen: .scripts, from: origin)
                        Button("Copy") { Clipboard.copy(answer.text) }.disabled(answer.text.isEmpty)
                        Button("Close", systemImage: "xmark", action: close).labelStyle(.iconOnly).disabled(answer.working)
                    }
                    .fixedSize()
                }
                .controlSize(.small)
                if !answer.text.isEmpty {
                    AnswerText(text: answer.text, script: answer.script, language: answer.language?.code)
                        .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 5))
                }
                if let problem = answer.problem { ProblemBar(text: problem) }
            }
        }
    }
}

/// The text the way it is read: from the right, in columns, or from the left.
private struct AnswerText: View {
    let text: String
    let script: Script
    let language: String?

    /// The code that picks the right font for the columns.
    private var columnLanguage: String {
        switch script.id {
        case "Mong": "mn-Mong"
        case "Bopo": "zh-TW"
        default: language ?? "ja"
        }
    }

    var body: some View {
        if script.reading == .topToBottom {
            ColumnsView(text: text, language: columnLanguage).frame(height: 170)
        } else {
            ExactTextView(text: .constant(text), editable: false, font: .systemFont(ofSize: 17),
                          rightToLeft: script.reading == .rightToLeft, tallest: 200)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
