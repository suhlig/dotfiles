# Document Style

When editing Markdown files (`.md`, `.markdown`), never hard-wrap prose:

- Write each paragraph as a single line, no matter how long it gets.
- Separate paragraphs and blocks with blank lines, never with a line break in the middle of a sentence.
- This applies to plain paragraphs, list items, and continuation lines of list items: keep the whole item on one line.
- The only places where newlines inside prose are allowed are Markdown structure: blank lines between blocks, list item markers, headings, and content inside fenced code blocks (which must keep their line breaks verbatim).

- The editor soft-wraps long lines; do not insert hard line breaks that would survive in the file.

# AI Inbox calendar policy

- Use the `ai-inbox` skill and CLI for all AI-discovered reminders and follow-ups; never create, update, or delete calendar events directly, including through Home Assistant or a calendar MCP server.
- The only calendar the sync point may write is the unshared iCloud "AI Inbox" (`calendar_id` defaults to `calendar.ai_inbox`). Never write to human calendars such as `Steffen` or `Familie Uhlig`, external feeds, or HA-local calendars.
- AI proposes; the owner promotes. Only the owner moves keepers out of AI Inbox; record `promoted` only after the owner confirms the move.
- Compute a stable `source_key` from the source (document ID, statement date + ID, transaction ID, invoice number, feed UID), not from the event title. Call `ai-inbox check` before `ai-inbox add`; `add` is idempotent.
- Capture only AI-discovered items with a stable source key; do not capture human-authored tasks or build a GTD project/context tracker.
- Skip a source key recorded as `dismissed`, `done`, or `promoted`; wait on `deferred` or `waiting` until `recheck_after`.
- Only a human decides. Record `ai-inbox decide` only after the owner confirms conversationally; include reason, `recheck_after`, and optional clarification fields (`outcome`, `next_action`, `waiting_on`) as proposals until confirmed.
- Never delete or move an AI Inbox event by hand without recording the decision in the sync point first.
- Keep titles free of IBANs, account numbers, and amounts. Ask before creating more than 3 events in one run.
- Do not configure Home Assistant credentials for ai-inbox unless the owner asks; if Home Assistant data is needed, use the Home Assistant MCP server instead.

# Hardware and device verification

- Before touching hardware, state the single observable success criterion and the stop point; stop when it is met.
- Run the shortest end-to-end path first (power/LED/console, direct interface, real service). Prefer direct observation by the user for intermediate checks; use camera or video only when recorded evidence is required.
- Announce every camera capture, serial write, flash, or other physical action in one short line before running it. If the user must position, hold, or watch something, wait for an explicit ready confirmation.
- While the user is handling hardware, keep each message to one instruction or question. No plans, histories, or walls of text.
- Never run extra experiments or diagnostics without approval. If an anomaly appears, label it in-path or harness-only; park harness-only findings in one sentence and ask before investigating.
- Test one layer per check; after two attempts on a non-blocking anomaly, stop and report.
