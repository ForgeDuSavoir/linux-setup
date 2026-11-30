---
name: pi-model-review
description: Review new GPT model releases against models used in Pi conversations, compare performance and prices, and propose human-approved model replacements and a default for new conversations. Use when asked to review or adopt new GPT models in Pi.
---

# Review Pi models

## Scope and privacy

Inventory the models selected on the active branches of Pi conversations. `node inventory.mjs ABSOLUTE_SESSION_DIRECTORY` reports aggregate v3 selections and counts of ambiguous or skipped files; resolve the actual session directory from Pi configuration and report any custom or unsearched directories. The tool parses files locally without outputting their contents. Sessions without a model-change entry, legacy sessions, malformed files and inaccessible paths need separate reporting; do not infer their model. Treat provider and model ID together as the identity; do not equate physical models mentioned in assistant messages with a selected virtual model. Sessions are trees, so do not assume that the last JSONL line is the active branch's last model selection. Use the installed Pi session format and APIs. Do not read or expose message content, titles, project paths or credentials for the comparison; collect only the minimum model metadata and aggregate counts. Do not send conversation files or personal content to external services. Report unreadable or ambiguous sessions rather than guessing.

Research currently available GPT releases from official provider documentation, release notes and pricing, with dated source links. Compare only against models actually used in the inventoried conversations. Resolve the exact provider, API, model ID, context limits, availability and account access; do not invent a model or infer its characteristics from its name. For prices distinguish input, output, cache reads/writes, batch and long-context tiers where relevant. Do not conflate ChatGPT subscription, API and provider-specific prices. A same-price claim must cover the applicable price components, or explicitly state the workload assumptions.

## Proposal

For each current provider/model identity, propose a replacement only when evidence supports better performance for lower or equal cost, or comparable performance for lower cost. Compare relevant coding, reasoning and tool-use capabilities, context and modalities. Official benchmarks are not guarantees of real-world quality; label uncertainty, compare like-for-like and state if evidence is insufficient. Summarize conversation counts by current model and recommendation, without listing private titles or paths. Distinguish unsupported or inaccessible targets from available ones.

Separately recommend a default model for new conversations using the user's most common needs and the evidence; ask the user when that need is not established. Show sources, prices, limitations and exact proposed provider/model IDs. Ask for explicit approval of each A-to-B rule and of any default change before writing configuration. Approval of A-to-B applies to all conversations using A.

## Apply only after approval

Give the user exact commands from this skill's directory, with the approved model IDs and actual absolute session root substituted and shell-quoted. The user runs them in an interactive terminal; do not pipe or supply confirmations on their behalf. Run one replacement per approved source identity. If multiple rules could interact (for example A → B and B → C), do not run them as a chain; agree on an order that preserves the originally approved scope or leave them unapplied.

```sh
node apply.mjs replace ABSOLUTE_SESSION_DIRECTORY OLD_PROVIDER OLD_MODEL NEW_PROVIDER NEW_MODEL
node apply.mjs default PROVIDER MODEL
```

Both actions verify that the exact target appears in Pi's available-model list without loading extensions; this is not a live inference test or a guarantee of quota. The default action is separate and changes only the global provider and model settings after confirmation. A project override can still take precedence.

For replacement, the user must close other Pi instances and not reopen them during the operation. Process detection is advisory and asks for a separate confirmation if it sees likely Pi processes or cannot inspect them. Never terminate Pi automatically. Prefer running the command outside Pi with every instance closed. If invoked from Pi, the current conversation is skipped (the command refuses when its path is unavailable). Do not update it from a second manager; the user can choose the approved model through Pi's own model selector. Legacy, malformed, ambiguous and unsafe files are not changed.

Pi appends one model-change entry to the selected branch of matching closed v3 sessions. Existing message bytes and other branches are preserved. Backups and a private per-file journal go under `${XDG_STATE_HOME:-$HOME/.local/state}/linux-setup/pi-model-review/`. If interrupted or uncertain, stop and inspect the journal and backups with Pi closed; do not retry or restore automatically. Report the applied count and skips; do not claim settings alone changed resumed sessions. Do not restart or reload Pi implicitly.
