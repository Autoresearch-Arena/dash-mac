// Author: Claude Opus 5.6 (Low, later Max)
// Date: 22-December-2026
// PURPOSE: The Translate screen: one text, any number of languages picked by alphabet, and every translation side
//          by side. Works with Google's free service or a model on your own machines. Text is sent only when
//          Translate is pressed.
// SRP/DRY check: Pass - translating is SwanCore's Translator; the text box and pane are the shared ones.
import SwanCore
import SwiftUI

@MainActor @Observable
final class ScriptsModel {
    struct Result { var text = ""; var problem: String?; var working = false }

    var input: String { didSet { UserDefaults.standard.set(input, forKey: "translateInput") } }
    private(set) var chosen: Set<String> { didSet { UserDefaults.standard.set(chosen.sorted(), forKey: "translateLanguages") } }
    /// Empty means Google; otherwise the id of one of your own models.
    var service: String { didSet { UserDefaults.standard.set(service, forKey: "translateService") } }
    private(set) var results: [String: Result] = [:]
    private(set) var alphabets: [(name: String, languages: [TranslateLanguage])] = []
    private(set) var running = false
    private(set) var problem: String?

    /// What the last past submission put in the box, to tell it from text you typed.
    @ObservationIgnored private var pulled: String?
    private let roles: ModelRoles
    @ObservationIgnored private var translator: Translator?
    @ObservationIgnored private var limit = 0
    @ObservationIgnored private var work: Task<Void, Never>?
    /// Finished translations, so adding one language or pressing Translate again does not ask for the rest twice.
    @ObservationIgnored private var done: [String: String] = [:]

    init(roles: ModelRoles) {
        self.roles = roles
        input = UserDefaults.standard.string(forKey: "translateInput") ?? ""
        chosen = Set(UserDefaults.standard.stringArray(forKey: "translateLanguages") ?? [])
        service = UserDefaults.standard.string(forKey: "translateService") ?? ""
    }

    /// The chosen languages in list order.
    var targets: [TranslateLanguage] { alphabets.flatMap(\.languages).filter { chosen.contains($0.code) } }
    var canTranslate: Bool {
        !running && translator != nil && !chosen.isEmpty && !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func start() async {
        guard translator == nil else { return }
        do {
            let engine = try await Task.detached { try DashEngine() }.value
            let catalog = try await engine.translateCatalog()
            alphabets = Dictionary(grouping: catalog.languages, by: \.alphabet)
                .map { (name: $0.key, languages: $0.value) }.sorted { $0.name < $1.name }
            limit = catalog.limit
            translator = Translator(engine: engine, catalog: catalog)
            if UserDefaults.standard.stringArray(forKey: "translateLanguages") == nil {
                chosen = ["ru", "el", "ar", "he", "hi", "ka", "zh-CN", "ja", "ko", "th"]
            }
        } catch { problem = error.localizedDescription }
    }

    func toggle(_ language: TranslateLanguage) {
        if chosen.remove(language.code) == nil { chosen.insert(language.code) }
    }

    /// The first language of every alphabet.
    func chooseOneEach() { chosen = Set(alphabets.compactMap(\.languages.first?.code)) }
    func chooseNone() { chosen = [] }

    func translate(models: [ModelChoice]) {
        guard canTranslate, let translator else { return }
        let model = models.first { $0.id == service }
        guard service.isEmpty || model != nil else {
            problem = "That model is not available right now. Pick another, or Google."
            return
        }
        guard input.unicodeScalars.count <= limit else {
            problem = "That is longer than \(limit.formatted()) characters, the most one translation takes."
            return
        }
        let (text, service, targets) = (input, service, targets)
        problem = nil
        results = [:]
        running = true
        work = Task {
            // One language at a time: Google refuses a burst, and one model answers fastest undisturbed.
            for language in targets {
                let key = "\(service)\u{0}\(language.code)\u{0}\(text)"
                if let known = done[key] { results[language.code] = Result(text: known); continue }
                results[language.code] = Result(working: true)
                do {
                    if let model {
                        for try await soFar in translator.model(model, text, to: language) { results[language.code]?.text = soFar }
                    } else {
                        results[language.code]?.text = try await translator.google(text, to: language)
                        try await Task.sleep(for: .milliseconds(250))
                    }
                    try Task.checkCancellation()
                    done[key] = results[language.code]?.text
                } catch {
                    if Task.isCancelled {
                        if model != nil || results[language.code]?.text.isEmpty == true { results[language.code]?.problem = "Stopped" }
                    } else if error is Translator.Refused {
                        problem = error.localizedDescription
                        results[language.code] = nil
                    } else {
                        results[language.code]?.problem = error.localizedDescription
                    }
                }
                results[language.code]?.working = false
                if Task.isCancelled || problem != nil { break }
            }
            running = false
        }
    }

    func stop() { work?.cancel() }

    var everything: String {
        targets.compactMap { language in
            guard let text = results[language.code]?.text, !text.isEmpty else { return nil }
            return "\(language.label)\n\(text)"
        }.joined(separator: "\n\n")
    }
}

extension ScriptsModel: TextScreen {
    func take(_ text: String) { input = text }
    func take(_ past: PastInHand) {
        guard let field = past.field else { return }
        (input, pulled) = (field.text, field.text)
    }
    var isUntouched: Bool { input.isEmpty || pulled.map { input.utf8.elementsEqual($0.utf8) } ?? false }
}

struct ScriptsView: View {
    @Bindable var model: ScriptsModel
    @Environment(Desk.self) private var desk
    private var localModels: [ModelChoice] { desk.chat.models.filter { !ChatModel.isOpenCode($0) } }

    var body: some View {
        HSplitView {
            VStack(spacing: 10) {
                TextPane(title: "Text", text: model.input) {
                    Button("Clear") { model.input = "" }.disabled(model.input.isEmpty)
                } content: {
                    ExactTextView(text: $model.input)
                }
                LanguagePicker(model: model)
            }
            .padding(12)
            .frame(minWidth: 360, idealWidth: 480, maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: 0) {
                if let problem = model.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).padding(8)
                }
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(model.targets) { language in
                            TranslationCard(language: language, result: model.results[language.code])
                        }
                    }
                    .padding(12)
                }
                .frame(maxHeight: .infinity)
                .overlay {
                    if model.targets.isEmpty { ContentUnavailableView("Pick some languages", systemImage: "globe") }
                }
                Divider()
                HStack {
                    Text(model.service.isEmpty ? "Translate sends this text to Google." : "Translate sends this text to your own model.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Copy All") { Clipboard.copy(model.everything) }.disabled(model.everything.isEmpty).controlSize(.small)
                }
                .padding(8)
            }
            .frame(minWidth: 400, idealWidth: 640, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Scripts")
        .toolbar {
            Picker("Translate with", selection: $model.service) {
                Text("Google Translate").tag("")
                ForEach(localModels) { Text("\($0.name) (\($0.source))").tag($0.id) }
                if !model.service.isEmpty, !localModels.contains(where: { $0.id == model.service }) {
                    Text("Model not available").tag(model.service)
                }
            }
            .disabled(model.running)
            if model.running {
                Button("Stop", systemImage: "stop.fill") { model.stop() }.labelStyle(.titleAndIcon).keyboardShortcut(".")
            } else {
                Button("Translate", systemImage: "globe") { model.translate(models: localModels) }
                    .labelStyle(.titleAndIcon).keyboardShortcut(.return).disabled(!model.canTranslate).help("Command-Return")
            }
        }
        .task { await model.start() }
        .task { if localModels.isEmpty { await desk.chat.loadModels() } }
    }
}

struct LanguagePicker: View {
    let model: ScriptsModel
    private let columns = [GridItem(.adaptive(minimum: 130), alignment: .leading)]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Languages").font(.headline)
                Text("\(model.chosen.count) picked").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("One per Alphabet") { model.chooseOneEach() }
                Button("None") { model.chooseNone() }
            }
            .controlSize(.small).padding(.horizontal, 10).padding(.vertical, 6)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(model.alphabets, id: \.name) { alphabet in
                        Text(alphabet.name).font(.caption.bold()).foregroundStyle(.secondary)
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 4) {
                            ForEach(alphabet.languages) { language in
                                Toggle(language.label, isOn: Binding(get: { model.chosen.contains(language.code) },
                                                                     set: { _ in model.toggle(language) }))
                            }
                        }
                    }
                }
                .padding(10)
            }
        }
        .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
    }
}

struct TranslationCard: View {
    let language: TranslateLanguage
    let result: ScriptsModel.Result?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(language.label).font(.headline)
                Text(language.alphabet).font(.caption).foregroundStyle(.secondary)
                if result?.working == true { ProgressView().controlSize(.mini) }
                Spacer()
                if let text = result?.text, !text.isEmpty {
                    SendMenu(text: text, screen: .scripts)
                    Button("Copy") { Clipboard.copy(text) }
                }
            }
            .controlSize(.small)
            if let text = result?.text, !text.isEmpty {
                Text(verbatim: text).font(.title3).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let problem = result?.problem { Text(problem).font(.callout).foregroundStyle(.red) }
        }
        .padding(10)
        .background(.quinary, in: .rect(cornerRadius: 8))
    }
}
