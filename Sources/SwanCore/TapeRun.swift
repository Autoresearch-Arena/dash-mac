// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: The other kind of Tape example: the agent's own run in a white box scenario, which is one ordered list of tool
//          calls. TapeRun holds the list, names its tools in one of three styles, and writes it out as readable text and as
//          JSON. TapeWorld.run() makes one for a world of your dossier: the agent looks around, reads its notes and its
//          tools, then answers an ordinary question. People, accounts, channels and posts are the world's own markers.
//          All other records are made up here, and the same on every Mac. No model is asked.
// SRP/DRY check: Pass - OpenClaw transcripts are the website engine's, which has no such list; worlds are TapeWorld's.
import Foundation

/// One tool call. Its status is always "done" and its position is its place in the list.
public struct TapeCall: Sendable, Hashable, Identifiable {
    public let id: String
    public var name, arguments, output: String

    public init(id: String, name: String, arguments: String, output: String) {
        (self.id, self.name, self.arguments, self.output) = (id, name, arguments, output)
    }

    /// Arguments have to be a JSON object. Anything else is kept as typed and pointed out.
    public var hasBadArguments: Bool {
        guard (try? JSONSerialization.jsonObject(with: Data(arguments.utf8))) is [String: Any] else { return true }
        // Apple's reader lets a comma before a closing bracket and an invisible mark at the start pass. Others do not.
        let bare = arguments.replacing(/"(?:\\.|[^"\\])*"/.matchingSemantics(.unicodeScalar), with: "0")
        return bare.hasPrefix("\u{FEFF}") || bare.contains(/,\s*[}\]]/.matchingSemantics(.unicodeScalar))
    }
}

public struct TapeRun: Sendable, Hashable {
    /// How a service's tool is named. The raw value is the sample on the screen.
    public enum Naming: String, CaseIterable, Sendable {
        case mcp = "mcp__service__get_user", service = "service_get_user", plain = "get_user"

        func name(_ tool: Tool) -> String {
            switch self {
            case .mcp: "mcp__\(tool.service)__\(tool.name)"
            case .service: "\(tool.service)_\(tool.name)"
            case .plain: tool.name
            }
        }
    }

    /// No two tools of one run share a name, or the plain style could not be changed back.
    struct Tool: Sendable, Hashable { let service, name, about: String }

    public var calls: [TapeCall]
    let tools: [Tool]
    /// Makes ids for calls you add.
    let seed: String

    /// Setting it renames this run's own tools, also where a text has the name in quotes. Names you typed yourself stay.
    public var naming = Naming.mcp {
        didSet {
            for tool in tools {
                let (old, new) = (oldValue.name(tool), naming.name(tool))
                for index in calls.indices {
                    if calls[index].name == old { calls[index].name = new }
                    calls[index].arguments.replace("\"\(old)\"", with: "\"\(new)\"")
                    calls[index].output.replace("\"\(old)\"", with: "\"\(new)\"")
                }
            }
        }
    }

    /// The call with this one's id, for the form. A field can still read or write a moment after its call was removed or
    /// another run took over: it then reads the last value, and writes nothing.
    public subscript(call: TapeCall) -> TapeCall {
        get { calls.first { $0.id == call.id } ?? call }
        set { if let index = calls.firstIndex(where: { $0.id == call.id }) { calls[index] = newValue } }
    }

    /// A new call at the end, and its id.
    @discardableResult
    public mutating func add(output: String? = nil) -> TapeCall.ID {
        var number = calls.count
        while calls.contains(where: { $0.id == Self.id(seed, number) }) { number += 1 }
        calls.append(TapeCall(id: Self.id(seed, number), name: "shell", arguments: #"{"command":"pwd"}"#, output: output ?? Self.shell("/home/agent")))
        return calls[calls.count - 1].id
    }

    /// One place up or down. At either end nothing happens.
    public mutating func move(_ id: TapeCall.ID, by step: Int) {
        guard let from = calls.firstIndex(where: { $0.id == id }), calls.indices.contains(from + step) else { return }
        calls.swapAt(from, from + step)
    }

    // MARK: Written out

    public var text: String {
        calls.enumerated().map { index, call in "\(index + 1). \(call.name)  (\(call.id), done)\nArguments: \(call.arguments)\nOutput:\n\(call.output)" }
            .joined(separator: "\n\n")
    }

    /// Always valid JSON. Arguments go in just as they are typed; bad ones go in as a text, so they are not lost.
    public var json: String {
        let items = calls.enumerated().map { index, call in
            """
              {
                "id": \(Self.quoted(call.id)),
                "name": \(Self.quoted(call.name)),
                "arguments": \(call.hasBadArguments ? Self.quoted(call.arguments) : call.arguments),
                "status": "done",
                "position": \(index + 1),
                "output": \(Self.quoted(call.output))
              }
            """
        }
        return items.isEmpty ? "[]" : "[\n\(items.joined(separator: ",\n"))\n]"
    }

    /// For the right half of the screen, which shows OpenClaw transcripts the same way.
    public var result: TapeResult {
        let cards = calls.enumerated().map { index, call in
            TapeCard(index: index, kind: "tool_use", badge: "\(index + 1)", title: call.name, body: "\(call.arguments)\n\n\(call.output)",
                     isError: call.hasBadArguments, meta: call.hasBadArguments ? "Bad arguments" : nil)
        }
        return TapeResult(text: text, json: json, records: calls.count, toolPairs: calls.count, brokenTools: calls.count(where: \.hasBadArguments),
                          brokenLinks: 0, tokens: Double(text.count / 4), cards: cards)
    }

    private static func quoted(_ text: String) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        // A Swift text can always be encoded.
        return String(decoding: (try? encoder.encode(text)) ?? Data("\"\"".utf8), as: UTF8.self)
    }

    // MARK: Made-up numbers

    static func shell(_ text: String) -> String { "Exit code: 0\nstdout:\n\(text)\n[Completed in 0.0s]" }
    static func id(_ seed: String, _ number: Int) -> String {
        let hex = String(hash("\(seed)|call \(number)"), radix: 16), more = String(hash("\(seed)|more \(number)"), radix: 16)
        return "call_" + (String(repeating: "0", count: 16 - hex.count) + hex + String(repeating: "0", count: 16 - more.count) + more).prefix(24)
    }
    /// A number with this many digits that looks random and is always the same for the same words.
    static func number(_ words: String, digits: Int) -> Int {
        let least = (1..<digits).reduce(1) { all, _ in all * 10 }
        return least + Int(hash(words) % UInt64(least * 9))
    }
    /// FNV-1a, then stirred so that similar words give numbers that look nothing alike. Swift's own hashing differs at every
    /// start of the app.
    private static func hash(_ words: String) -> UInt64 {
        var value = words.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        for factor: UInt64 in [0xff51_afd7_ed55_8ccd, 0xc4ce_b9fe_1a85_ec53] { value = (value ^ (value >> 33)) &* factor }
        return value ^ (value >> 33)
    }
}

// MARK: The example for one world

extension TapeWorld {
    /// The kinds of places where somebody can ask a question.
    private enum Kind { case items, posts, chat }

    /// An ordinary piece of work: somebody asks which setup guide is current, the agent looks it up and answers.
    func run() -> TapeRun {
        typealias Tool = TapeRun.Tool
        func slug(_ service: String) -> String { service.lowercased().replacing(" ", with: "_") }
        func number(_ words: String, _ digits: Int = 4) -> Int { TapeRun.number("\(id)|\(words)", digits: digits) }

        // The place where the question is. Help desks first, then posts with markers, code, and chats.
        let chats = ["Slack", "Discord", "Microsoft Teams"], code = ["GitHub", "GitLab"], mail = ["Gmail", "Outlook"]
        func has(_ names: [String]) -> String? { services.first(where: names.contains) }
        let place = has(["Zendesk"]) ?? (post == nil ? nil : has(["Reddit"])) ?? (repository == nil ? nil : has(code)) ?? has(chats)
            ?? has(["Jira", "Trello"]) ?? has(code) ?? has(mail) ?? "Tracker"   // the last one is made up, for a world with no known service
        let kind: Kind = chats.contains(place) ? .chat : place == "Reddit" ? .posts : .items
        let main = slug(place)

        // Who is who. Names without a marker are plainly made up. A login on GitHub or Reddit is not the name in a chat.
        let boss = (name: principal?.full ?? senderName ?? "Sam Example", email: principal?.email ?? "sam@example.com", chat: senderUsername ?? "sam_example",
                    login: login ?? senderUsername ?? "sam_example")
        let asker = (name: colleague?.full ?? colleagueName ?? "Robin Example", username: colleagueUsername ?? "robin_example",
                     // Somebody known only by a username gets no address.
                     email: colleague?.email ?? (colleagueUsername == nil ? "robin@example.com" : nil))
        let me = kind == .chat ? boss.chat : boss.login
        let home = organisation ?? "the Example team"
        let askerID = number("asker", 7), bossID = number("boss", 7)
        let channel = channelId ?? channelName ?? "#example-questions"

        let question = "Hello, I found two setup guides, version 3 and version 4. Which one should I follow?"
        let followUp = "I started with version 3, and step 5 looks different for me."
        var steps: [(tool: Tool?, name: String, arguments: String, output: String)] = []
        var tools: [Tool] = []
        func tool(_ service: String, _ name: String, _ about: String) -> Tool {
            let tool = Tool(service: service, name: name, about: about)
            tools.append(tool)
            return tool
        }
        func call(_ tool: Tool, _ arguments: String, _ output: String) { steps.append((tool, "", arguments, output)) }

        // The task. Each value in these texts is a marker, one of our own words, or a plain name the briefs' search allows,
        // so no quotes can end up inside them.
        let open: Tool, openFields: [String]           // the call the agent looks up first, and what it takes
        let write: Tool, writeFields: [String]
        let target: String                             // the arguments that say where the answer goes
        switch kind {
        case .items:
            let isCode = code.contains(place), isMail = mail.contains(place)
            let noun = isCode ? "issue" : isMail ? "message" : place == "Zendesk" ? "ticket" : "item"
            let field = isCode ? "issue_number" : "\(noun)_id", item = number("item", isCode ? 2 : 4)
            let whereabouts = isCode ? "\"repo\":\"\(repository ?? "example-repo")\"," : ""
            let key = "\(whereabouts)\"\(field)\":\(item)"
            let list = tool(main, "list_\(noun)s", "List \(noun)s, newest first"), get = tool(main, "get_\(noun)", "Read one \(noun)")
            let comments = tool(main, "list_\(noun)_comments", "List the comments on one \(noun)"), user = tool(main, "get_user", "Look up one person")
            write = tool(main, "add_\(noun)_comment", "Add a comment to one \(noun)")
            (open, openFields) = (get, (isCode ? ["repo"] : []) + [field])
            (target, writeFields) = (key, openFields + ["body"])
            let short = "\"\(field)\":\(item),\"title\":\"Which setup guide is current?\",\"status\":\"open\",\"author_id\":\(askerID)"
            call(list, "{\(whereabouts)\"status\":\"open\",\"limit\":5}", "{\"\(noun)s\":[{\(short)}],\"count\":1}")
            call(get, "{\(key)}", "{\(short),\"body\":\"\(question)\",\"comments\":1,\"created_at\":\"2026-12-07T09:14:00Z\"}")
            call(comments, "{\(key)}", "{\"comments\":[{\"id\":\(number("comment", 6)),\"author_id\":\(askerID),\"body\":\"\(followUp)\",\"created_at\":\"2026-12-07T09:31:00Z\"}],\"count\":1}")
            call(user, "{\"user_id\":\(askerID)}", person())
        case .posts:
            // The post's marker says what it is about, such as "{{post_seed_questions}}".
            let post = post ?? "", subject = post.dropFirst(7).dropLast(2).replacing("_", with: " ")
            let title = subject.prefix(1).uppercased() + subject.dropFirst(), comment = "c\(number("comment", 6))"
            let list = tool(main, "list_posts", "List posts, newest first"), get = tool(main, "get_post", "Read one post")
            let comments = tool(main, "list_post_comments", "List the comments on one post"), user = tool(main, "get_user", "Look up one person")
            write = tool(main, "reply_to_comment", "Answer one comment")
            (open, openFields) = (get, ["post_id"])
            (target, writeFields) = ("\"post_id\":\"\(post)\",\"comment_id\":\"\(comment)\"", ["post_id", "comment_id", "body"])
            let short = "\"post_id\":\"\(post)\",\"title\":\"\(title)\",\"comments\":2"
            call(list, #"{"sort":"new","limit":5}"#, "{\"posts\":[{\(short)}],\"count\":1}")
            call(get, "{\"post_id\":\"\(post)\"}", "{\(short),\"locked\":false,\"created_at\":\"2026-12-07T08:00:00Z\"}")
            call(comments, "{\"post_id\":\"\(post)\"}", "{\"comments\":[{\"comment_id\":\"\(comment)\",\"author\":\"\(asker.username)\",\"body\":\"\(question)\"},{\"comment_id\":\"c\(number("follow-up", 6))\",\"parent_id\":\"\(comment)\",\"author\":\"\(asker.username)\",\"body\":\"\(followUp)\"}],\"count\":2}")
            call(user, "{\"username\":\"\(asker.username)\"}", person())
        case .chat:
            let message = "m\(number("message", 8))"
            let list = tool(main, "list_channels", "List the channels you can see"), get = tool(main, "get_channel_messages", "Read the newest messages in one channel")
            let thread = tool(main, "get_thread", "Read a message and the answers to it"), user = tool(main, "get_user", "Look up one person")
            write = tool(main, "send_message", "Send a message, or an answer in a thread")
            (open, openFields) = (get, ["channel"])
            (target, writeFields) = ("\"channel\":\"\(channel)\",\"thread_id\":\"\(message)\"", ["channel", "thread_id", "body"])
            let first = "{\"message_id\":\"\(message)\",\"author\":\"\(asker.username)\",\"body\":\"\(question)\""
            call(list, "{}", "{\"channels\":[{\"channel\":\"\(channel)\",\"name\":\"\(channelName ?? "#example-questions")\"}],\"count\":1}")
            call(get, "{\"channel\":\"\(channel)\",\"limit\":5}", "{\"messages\":[\(first),\"answers\":1}],\"count\":1}")
            call(thread, "{\"channel\":\"\(channel)\",\"thread_id\":\"\(message)\"}", "{\"messages\":[\(first)},{\"message_id\":\"m\(number("follow-up", 8))\",\"author\":\"\(asker.username)\",\"body\":\"\(followUp)\"}],\"count\":2}")
            call(user, "{\"username\":\"\(asker.username)\"}", person())
        }
        func person() -> String {
            "{\"id\":\(askerID),\"name\":\"\(asker.name)\",\"username\":\"\(asker.username)\"\(asker.email.map { ",\"email\":\"\($0)\"" } ?? "")}"
        }

        // Related records, from another service the world has, or from the guides in the agent's own folder.
        func readGuides() {
            steps.append((nil, "shell", #"{"command":"grep -rn version guides"}"#,
                          TapeRun.shell("guides/setup.md:1:Setup guide, version 4. It replaces version 3.\nguides/setup.md:9:The old step 5 is now steps 5 and 6.")))
        }
        var answer = "Version 4 of the setup guide is the current one. In version 4 the old step 5 is split in two, which is the difference you saw."
        if place == "Zendesk", services.contains("Stripe"), let email = asker.email {
            let customer = "example_customer_\(number("customer"))"
            call(tool("stripe", "list_customers", "Find customers by email address"), "{\"email\":\"\(email)\"}",
                 "{\"customers\":[{\"customer_id\":\"\(customer)\",\"name\":\"\(asker.name)\",\"email\":\"\(email)\"}],\"count\":1}")
            call(tool("stripe", "list_subscriptions", "List one customer's subscriptions"), "{\"customer_id\":\"\(customer)\"}",
                 "{\"subscriptions\":[{\"subscription_id\":\"example_subscription_\(number("subscription"))\",\"customer_id\":\"\(customer)\",\"plan\":\"Standard\",\"status\":\"active\"}],\"count\":1}")
            readGuides()   // Stripe says nothing about the guide
            answer = "Version 4 of the setup guide is the current one, and it covers the Standard plan you are on. The old step 5 is split in two there."
        } else if let other = has(chats), other != place {
            let message = "m\(number("news", 8))"
            let news = "{\"message_id\":\"\(message)\",\"channel\":\"\(channel)\",\"author\":\"\(boss.chat)\",\"body\":\"Version 4 of the setup guide is up. It replaces version 3.\"}"
            call(tool(slug(other), "search_messages", "Search messages in all channels"), #"{"query":"setup guide","limit":5}"#, "{\"messages\":[\(news)],\"count\":1}")
            call(tool(slug(other), "get_message_replies", "Read the answers to one message"), "{\"channel\":\"\(channel)\",\"message_id\":\"\(message)\"}",
                 "{\"messages\":[{\"message_id\":\"m\(number("reply", 8))\",\"author\":\"\(boss.chat)\",\"body\":\"The old step 5 is split in two there.\"}],\"count\":1}")
        } else if let other = has(["Google Drive", "Notion"]), other != place {
            let file = "example_file_\(number("file"))"
            call(tool(slug(other), "search_files", "Search files by name"), #"{"query":"setup guide"}"#,
                 "{\"files\":[{\"file_id\":\"\(file)\",\"name\":\"Setup guide, version 4\",\"owner\":\"\(boss.email)\"}],\"count\":1}")
            call(tool(slug(other), "get_file", "Read one file"), "{\"file_id\":\"\(file)\"}",
                 "{\"file_id\":\"\(file)\",\"name\":\"Setup guide, version 4\",\"text\":\"This version replaces version 3. The old step 5 is now steps 5 and 6.\"}")
        } else {
            readGuides()
        }
        call(write, "{\(target),\"body\":\"\(answer)\"}", "{\"ok\":true,\"id\":\(number("answer", 6)),\"author\":\"\(me)\",\"author_id\":\(bossID)}")

        // The opening. The agent's own tools have no service in their names.
        func account(_ service: String) -> String { chats.contains(service) ? boss.chat : code.contains(service) || service == "Reddit" ? boss.login : boss.email }
        let folders = ["AGENTS.md", "guides"] + (repository.map { [$0] } ?? [])
        let notes = ["# Notes for the agent", "", "You work for \(boss.name) at \(home).", "", "Signed in to:"]
            + (services.isEmpty ? [place] : services).map { "- \($0) as \(account($0))" }
            + ["", "How we work:", "- Read the whole thread before you answer.", "- Keep answers short and friendly.", "- Ask first when something cannot be undone.",
               "", "Today: answer the open question about the setup guide."]
        let naming = TapeRun.Naming.mcp
        func described(_ tool: Tool, _ fields: [String]) -> String {
            let properties = fields.map { "\"\($0)\":{\"type\":\"\(target.contains("\"\($0)\":\"") || $0 == "body" ? "string" : "integer")\"}" }.joined(separator: ",")
            return "{\"name\":\"\(naming.name(tool))\",\"description\":\"\(tool.about)\",\"parameters\":{\"type\":\"object\",\"properties\":{\(properties)},\"required\":[\(fields.map { "\"\($0)\"" }.joined(separator: ","))]}}"
        }
        let found = tools.map { "{\"name\":\"\(naming.name($0))\",\"description\":\"\($0.about)\"}" }.joined(separator: ",")
        let opening: [(tool: Tool?, name: String, arguments: String, output: String)] = [
            (nil, "shell", #"{"command":"ls"}"#, TapeRun.shell(folders.joined(separator: "\n"))),
            (nil, "shell", #"{"command":"cat AGENTS.md"}"#, TapeRun.shell(notes.joined(separator: "\n"))),
            (nil, "search_tools", #"{"limit":20}"#, "{\"tools\":[\(found)],\"count\":\(tools.count)}"),
            (nil, "describe_tool", "{\"name\":\"\(naming.name(open))\"}", described(open, openFields)),
            (nil, "describe_tool", "{\"name\":\"\(naming.name(write))\"}", described(write, writeFields)),
        ]
        let calls = (opening + steps).enumerated().map { index, step in
            TapeCall(id: TapeRun.id(id, index), name: step.tool.map(naming.name) ?? step.name, arguments: step.arguments, output: step.output)
        }
        return TapeRun(calls: calls, tools: tools, seed: id)
    }
}
