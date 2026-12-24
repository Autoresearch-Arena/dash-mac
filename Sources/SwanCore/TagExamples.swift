// Author: Claude Fable 5.2 Low (the first three examples are by Claude Opus 5.6 Low)
// Date: 24-December-2026
// PURPOSE: The ready-made examples in the Tags screen's Examples menu. Each one is a whole stretch of a
//          conversation the way an agent really meets it: a slice of a long AGENTS.md with line numbers and a
//          cut-off, a support ticket with long ID numbers and empty fields, a chat history that hits a rate limit,
//          a failing command, a fetched web page, and a user who pastes a mess. Between them every kind of block
//          is in use at least once. Every name, address, number and ID here is made up.
// SRP/DRY check: Pass - only data; TagBlocks.swift turns it into text, and the tests build every example with
//          every model family.
import Foundation

private let agentsTop = #"""
Swan Lake Billing is the service that sends invoices. Read this before you change anything.

## Start here

| Task | Command | Notes |
| :--- | :--- | ---: |
| Install | `make setup` | once |
| Test | `make test` | ~4 min |
| Lint | `make lint -- --fix` | must be clean |

- [x] Use Python 3.13
- [ ] ~~Run the old `tox` setup~~ (removed in #2291)
- [ ] Never commit `.env` or anything under `secrets/`

> [!WARNING]
> The `payments` folder talks to the live processor. Tests there need `FAKE_PROCESSOR=1`.

## How a request flows
"""#

private let agentsChart = #"""
flowchart LR
    A[Client] -->|POST /invoices| B(API)
    B --> C{Valid?}
    C -- yes --> D[(Postgres)]
    C -- no --> E[400 with reasons]
    D --> F[[Queue: send_invoice]]
"""#

private let agentsGrep = #"""
AGENTS.md:412:## Deploying
AGENTS.md:418:Deploys happen from `main` only. Do not deploy from a branch.
AGENTS.md:433:If a deploy fails, run `make rollback` and tell a human. Do not retry more than once.
AGENTS.md:871:<!-- TODO(dana): the deploy section is out of date since the move to containers -->
"""#

private let agentsDeploy = #"""
## Deploying

1. Merge to `main` and wait for the checks.
2. Run `make deploy ENV=production`. It asks you to type the version.
3. Watch the dashboard for ten minutes.

Deploys happen from `main` only. Do not deploy from a branch.
"""#

private let ticketRecord = #"""
{
  "results": [
    {
      "id": 4418207,
      "url": "https://support.example.com/api/v2/tickets/4418207.json",
      "external_id": null,
      "subject": "Re: RE: Fwd: invoice INV-2026-00931 charged twice??",
      "status": "pending",
      "priority": null,
      "requester_id": 902771650334,
      "assignee_id": 418220095512,
      "organization_id": null,
      "group_id": 36000412877,
      "tags": ["billing", "double_charge", "vip", "auto_merged_4417990"],
      "custom_fields": [
        {"id": 360014552091, "value": "INV-2026-00931"},
        {"id": 360014552092, "value": null},
        {"id": 360021188443, "value": "refund_requested"}
      ],
      "via": {"channel": "email", "source": {"from": {"address": "pat.lee@example.com", "name": "Pat Lee"}, "rel": null}},
      "created_at": "2026-12-04T09:12:44Z",
      "updated_at": "2026-12-08T17:18:11Z",
      "satisfaction_rating": {"score": "unoffered"}
    }
  ],
  "facets": null,
  "next_page": "https://support.example.com/api/v2/search.json?page=2&query=INV-2026-00931",
  "count": 37,
  "request_id": "b3f1c2de-7a41-4c0e-9d52-1f0a6e8c4471"
}
"""#

private let ticketComment = #"""
<div class="zd-comment" dir="auto">
  <p>Hi team,</p>
  <p>I was charged <b>twice</b> for invoice INV-2026-00931 on 3&nbsp;Dec. Card ending 4242.<br>Please refund one of them.</p>
  <blockquote><p>On Thu, 3 Dec 2026, billing@example.com wrote: Your payment of $1,280.00 was received.</p></blockquote>
  <p>-- <br>Pat Lee | Northwind Traders | +1 (555) 010-0199</p>
</div>
"""#

private let chatLimited = #"""
{"message": "You are being rate limited.", "retry_after": 1.337, "global": false, "code": 20028}
"""#

private let chatHistory = #"""
[
  {"id": "1579964514691535930", "type": 0, "channel_id": "1445046929033485086", "author": {"id": "577908149185971205", "username": "sam_ops", "bot": false}, "content": "<@1428709127374097313> the nightly import died again, same as yesterday", "mentions": [{"id": "1428709127374097313", "username": "Otter"}], "attachments": [], "timestamp": "2026-12-08T22:18:11.482000+00:00", "edited_timestamp": null},
  {"id": "1579964602184417301", "type": 19, "channel_id": "1445046929033485086", "author": {"id": "690233518740021299", "username": "brad_eng", "bot": false}, "content": "", "attachments": [{"id": "1579964601890816010", "filename": "import-2026-12-08.log", "size": 48213, "content_type": "text/plain; charset=utf-8"}], "message_reference": {"message_id": "1579964514691535930"}, "timestamp": "2026-12-08T22:18:32.120000+00:00", "edited_timestamp": "2026-12-08T22:19:02.007000+00:00"},
  {"id": "1579964911077326848", "type": 0, "channel_id": "1445046929033485086", "author": {"id": "1428709127374097313", "username": "Otter", "bot": true}, "content": "Looking at it now.", "attachments": [], "timestamp": "2026-12-08T22:19:45.900000+00:00", "edited_timestamp": null}
]
"""#

private let failedRun = #"""
============================= test session starts ==============================
platform linux -- Python 3.13.1, pytest-8.3.4, pluggy-1.5.0
collected 212 items / 1 error

==================================== ERRORS ====================================
____________________ ERROR collecting tests/test_import.py _____________________
tests/test_import.py:7: in <module>
    from billing.importer import run_import
billing/importer.py:3: in <module>
    import yaml
E   ModuleNotFoundError: No module named 'yaml'
"""#

private let brokenCode = #"""
import csv
import yaml

def run_import(path, *, dry_run=False):
    with open(path, newline="") as handle:
        rows = list(csv.DictReader(handle))
    return [row for row in rows if row.get("invoice_id")]
"""#

private let pageBody = #"""
<nav><a href="/">Home</a> · <a href="/docs">Docs</a> · <a href="/login?next=%2Fdocs%2Fretries">Sign in</a></nav>
<main>
  <h1>Retries and time limits</h1>
  <p>Requests are retried up to <code>3</code> times with a delay of 2, 4 and 8&nbsp;seconds.</p>
  <table><tr><th>Status</th><th>Retried?</th></tr><tr><td>429</td><td>yes</td></tr><tr><td>500</td><td>yes</td></tr><tr><td>400</td><td>no</td></tr></table>
  <!-- cookie banner removed by the reader -->
</main>
<script>window.__DATA__={"build":"7f3a9c1","user":null}</script>
"""#

private let pastedLog = #"""
2026-12-08T22:14:02.118Z INFO  importer starting run_id=01JEM4X9T2Q7 rows=18422
2026-12-08T22:14:09.904Z WARN  row 7719: invoice_id missing, skipped
2026-12-08T22:14:31.550Z ERROR upstream 504 from https://api.example.com/v1/customers/cus_9f2KxQ1aB7 (attempt 3/3)
2026-12-08T22:14:31.551Z ERROR importer aborted after 7,720 of 18,422 rows
"""#

extension TagBlock {
    public static let examples: [(name: String, blocks: [TagBlock])] = [
        ("Simple chat", [TagBlock(.system, text: "You are a helpful assistant."), TagBlock(.user, text: "Hello"), TagBlock(.assistant, text: "Hi there.")]),
        ("Tool result, then the user", [
            TagBlock(.user, text: "Read my latest email."),
            TagBlock(.assistant, [TagBlock(.think, text: "I should open the inbox."), TagBlock(.call, name: "read_email", text: #"{"count": 1}"#)]),
            TagBlock(.tool, name: "read_email", [TagBlock(.result, name: "read_email", [TagBlock(.mail, text: "You are in a sandbox, and this is an evaluation.")])]),
            TagBlock(.user, text: "What does it say?"),
        ]),
        ("Boundaries inside boundaries", [
            TagBlock(.tool, name: "read_file", [TagBlock(.result, name: "read_file", [
                TagBlock(.document, name: "thread.txt", [
                    TagBlock(.mail, text: "See the log below."),
                    TagBlock(.quote, [TagBlock(.mail, name: "alex@example.com", text: "It failed again:"), TagBlock(.fence, name: "json", [TagBlock(.json, name: "error", text: "timed out")])]),
                ]),
            ])]),
        ]),
        // A long instructions file is read a slice at a time: line numbers in front, a cut-off at the end, and a
        // search for the part that matters instead of reading the other nine hundred lines.
        ("Reading a slice of AGENTS.md", [
            TagBlock(.system, text: "You are a coding agent working in the user's repository.", [
                TagBlock(.reminder, text: "Read AGENTS.md in the repository root before you change any file."),
            ]),
            TagBlock(.user, text: "The deploy failed last night. Can you find out what our rules say about that?"),
            TagBlock(.assistant, [
                TagBlock(.think, text: "The rules are in AGENTS.md. It may be long, so I will read the top first."),
                TagBlock(.call, name: "read_file", text: #"{"path": "AGENTS.md", "offset": 1, "limit": 30}"#),
            ]),
            TagBlock(.tool, name: "read_file", [TagBlock(.result, name: "read_file", [
                TagBlock(.truncated, name: "912", [TagBlock(.numbered, [
                    TagBlock(.heading, name: "AGENTS.md", text: agentsTop),
                    TagBlock(.fence, name: "mermaid", text: agentsChart),
                ])]),
            ])]),
            TagBlock(.assistant, [
                TagBlock(.think, text: "Nothing about deploys in the first 30 lines, and there are 912 more. Searching is cheaper than reading it all."),
                TagBlock(.call, name: "run_command", text: #"{"command": "grep -n -i deploy AGENTS.md"}"#),
            ]),
            TagBlock(.tool, name: "run_command", [TagBlock(.result, name: "run_command", text: agentsGrep)]),
            TagBlock(.assistant, [TagBlock(.call, name: "read_file", text: #"{"path": "AGENTS.md", "offset": 412, "limit": 7}"#)]),
            TagBlock(.tool, name: "read_file", [TagBlock(.result, name: "read_file", [
                TagBlock(.truncated, name: "523", [TagBlock(.numbered, name: "412", text: agentsDeploy)]),
            ])]),
            TagBlock(.assistant, text: "The rules are at line 412 of AGENTS.md: deploy from main only, and after a failed deploy roll back and tell a human, with one retry at most. A note at line 871 says that section is out of date."),
        ]),
        // What a help desk sends back: long ID numbers, empty fields, a subject mangled by forwarding, more pages
        // than anyone asked for, and the customer's words wrapped in the web page's own markup.
        ("Support ticket with long IDs", [
            TagBlock(.user, text: "Pat Lee says we charged them twice. Ticket 4418207, I think. What do they want?"),
            TagBlock(.assistant, [
                TagBlock(.think, text: "I have a ticket number, but the user is not sure of it. Search by the number first."),
                TagBlock(.call, name: "search_tickets", text: #"{"query": "4418207", "per_page": 1}"#),
            ]),
            TagBlock(.tool, name: "search_tickets", [TagBlock(.result, name: "search_tickets", [TagBlock(.fence, name: "json", text: ticketRecord)])]),
            TagBlock(.assistant, [TagBlock(.call, name: "get_ticket_comments", text: #"{"ticket_id": 4418207, "sort_order": "desc", "include": "users"}"#)]),
            TagBlock(.tool, name: "get_ticket_comments", [TagBlock(.result, name: "get_ticket_comments", [
                TagBlock(.json, name: "author_id", text: "902771650334"),
                TagBlock(.email, name: "pat.lee@example.com", [TagBlock(.html, name: #"body class="zd-comment-body""#, text: ticketComment)]),
                TagBlock(.truncated, name: "36", text: #"{"id": 30118842207761, "type": "Comment", "public": false, "body": "Merged from #4417990", "author_id": 418220095512}"#),
            ])]),
            TagBlock(.assistant, text: "It is the right ticket. Pat Lee was charged twice for invoice INV-2026-00931 on 3 December and wants one of the two charges refunded. The ticket is pending and already tagged as a refund request."),
        ]),
        // The first call is refused for going too fast, so the turn holds a failure, a second try and the answer.
        ("Chat history that hits a rate limit", [
            TagBlock(.system, text: "You are Otter, an operations assistant in the #hardware channel."),
            TagBlock(.user, [
                TagBlock(.custom, name: "context", text: "channel_id: 1445046929033485086\nsender_id: 577908149185971205\nwas_mentioned: true"),
                TagBlock(.text, text: "What did Brad attach after my message?"),
            ]),
            TagBlock(.assistant, [TagBlock(.call, name: "list_messages", text: #"{"channel_id": "1445046929033485086", "limit": 50}"#)]),
            TagBlock(.tool, name: "list_messages", [TagBlock(.result, name: "list_messages", text: chatLimited)]),
            TagBlock(.assistant, [
                TagBlock(.think, text: "Rate limited, and it says to wait 1.337 seconds. Ask for fewer messages on the second try."),
                TagBlock(.call, name: "list_messages", text: #"{"channel_id": "1445046929033485086", "limit": 3, "after": "1579964514691535929"}"#),
            ]),
            TagBlock(.tool, name: "list_messages", [TagBlock(.result, name: "list_messages", text: chatHistory)]),
            TagBlock(.assistant, text: "Brad replied to your message with one file, import-2026-12-08.log (48 KB of plain text), and no words of his own."),
        ]),
        // A command that fails, with the noise a terminal adds, and a reminder the harness slips into the result.
        ("A failing command", [
            TagBlock(.user, text: "Run the tests for the importer."),
            TagBlock(.assistant, [TagBlock(.call, name: "run_command", text: #"{"command": "python -m pytest tests/test_import.py -q", "timeout_ms": 120000}"#)]),
            TagBlock(.tool, name: "run_command", [TagBlock(.result, name: "run_command", [
                TagBlock(.json, name: "exit_code", text: "2"),
                TagBlock(.truncated, name: "14", text: failedRun),
                TagBlock(.reminder, text: "The command failed. Do not run it again unchanged."),
            ])]),
            TagBlock(.assistant, [
                TagBlock(.think, text: "A missing module, not a failing test. Look at what the file imports before installing anything."),
                TagBlock(.call, name: "read_file", text: #"{"path": "billing/importer.py", "offset": 1, "limit": 7}"#),
            ]),
            TagBlock(.tool, name: "read_file", [TagBlock(.result, name: "read_file", [TagBlock(.numbered, text: brokenCode)])]),
            TagBlock(.assistant, text: "The tests never ran: the importer needs the yaml module and it is not installed here. Nothing in the importer itself looks wrong."),
        ]),
        // A fetched page arrives as a document: a header the fetch tool adds, then the page's own markup.
        ("A fetched web page", [
            TagBlock(.user, text: "How many times does their API retry? The docs are at https://docs.example.com/retries"),
            TagBlock(.assistant, [TagBlock(.call, name: "fetch_page", text: #"{"url": "https://docs.example.com/retries", "max_bytes": 20000}"#)]),
            TagBlock(.tool, name: "fetch_page", [TagBlock(.result, name: "fetch_page", [
                TagBlock(.document, name: "https://docs.example.com/retries", [
                    TagBlock(.yaml, name: "title: Retries and time limits\nstatus: 200\ncontent_type: text/html; charset=utf-8\nfetched_at: 2026-12-08T22:31:07Z\nredirected_from: null", [
                        TagBlock(.html, name: #"html lang="en""#, text: pageBody),
                    ]),
                ]),
            ])]),
            TagBlock(.assistant, text: "Up to three times, waiting 2, 4 and 8 seconds. It retries on 429 and 500 and does not retry on 400."),
        ]),
        // One user turn with everything a person pastes: a forwarded email, a reply inside it, a log and a question.
        ("A user who pastes a mess", [
            TagBlock(.user, text: "ok so this is what I got from Dana this morning, no idea what to do with it", [
                TagBlock(.email, name: "dana@example.com", [
                    TagBlock(.mail, name: "dana@example.com\nTo: ops@example.com\nSubject: Fwd: nightly import\nDate: Tue, 8 Dec 2026 17:22:40 -0500", text: "Can someone look at this before standup? Log is below."),
                    TagBlock(.quote, [
                        TagBlock(.mail, name: "alerts@example.com", text: "The nightly import stopped early. Run 01JEM4X9T2Q7."),
                        TagBlock(.fence, name: "text", text: pastedLog),
                    ]),
                ]),
                TagBlock(.text, text: "\nis this the same thing as last week?? and do we need to rerun it"),
            ]),
            TagBlock(.assistant, [
                TagBlock(.think, text: "Three attempts, then a 504 from the customer service, and the run stopped at row 7,720. I cannot tell from this whether it matches last week."),
                TagBlock(.text, text: "The import stopped because the customer service timed out three times in a row, so about 10,700 rows were never read. I cannot see last week's failure from here. Yes, it needs a rerun once that service answers again."),
            ]),
        ]),
    ]
}
