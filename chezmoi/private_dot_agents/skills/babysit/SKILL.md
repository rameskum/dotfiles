---
name: babysit
description: >-
  Take over a Firstmate home until the owner says stop: keep the backlog moving, make trivial decisions such as routine merges for the owner, hold only critical or risky things for their return, and render a short Lavish report on stop.
  Use whenever the user types `babysit` (with or without extra instructions or `until <time>`), or asks Firstmate to babysit, take over, or decide for them until they say stop.
  Also use on every owner message while a babysit run is active (the away words start with "Babysit run"), including `stop`, which ends it.
---

# babysit

`babysit [extra instructions] [until <time>]`, typed by the owner to the first mate of a Firstmate home.

This skill is a plan, not machinery.
It runs entirely on Firstmate's own mechanisms: its backlog, brief and spawn path, away mode (`/afk`), guarded merge script, teardown, and return brief.
It adds no supervision loop, lock, merge guard, or scheduler, and where it names a Firstmate script, that script's help and Firstmate's `AGENTS.md` and skills own the exact mechanics.
It only ever narrows Firstmate's authority; nothing here widens it.

## 1. Preconditions

- Run only as the first mate of a primary Firstmate home: the working directory (or `$FM_HOME`) holds an `AGENTS.md` whose first line is `# Firstmate`, plus `bin/fm-spawn.sh` and `bin/fm-afk-launch.sh`.
  Anywhere else, including a worker launched by Firstmate, a secondmate home, or a plain repo, reply that `babysit` runs only from a Firstmate home's first mate session and stop.
  Dispatch nothing and merge nothing.
- The session-start digest must be present and the session lock held.
  A lock-refused, read-only session reports that diagnostic and stops.
- Never ask the owner a question during entry.
  When something is ambiguous, take the default below and say so in the read-back.

## 2. Parse the invocation

- **Deadline**: `until HH:MM` (local) or `until <ISO 8601 datetime>` anywhere in the text; otherwise none.
  A time already past today means tomorrow.
  Compute both the local time and its UTC ISO 8601 form with `date`.
- **Extra instructions**: the rest of the text, verbatim.
  Empty means none.
- **Run id** `<run>` is the local start time as `YYYY-MM-DD-HHMM`.

## 3. Record the run

Write `data/babysit/<run>/run.md` (private operational state): start time, deadline (local and UTC, or none), the extra instructions verbatim, and `status: active`.
Every later step appends to it, so the stop report reads durable records, never memory.

## 4. Enter away mode

Write the words file, then load `afk` and follow its entry exactly, as the last step of this turn:

```sh
bin/fm-afk-launch.sh enter --words-file data/babysit/<run>/words.txt \
  [--expected-return <deadline UTC>] --spend 4
```

`--spend 4` is the "at most 4 workers at once" limit; `bin/fm-spawn.sh` enforces it while away.
Pass `--expected-return` only when a deadline was given.
Then do the afk skill's per-harness step and announcement.

The words file is the whole mandate, because the away session reads only the words.
Write it from this template, filled in, and add nothing that widens it:

```text
Babysit run <run> (babysit skill; run record data/babysit/<run>/run.md).
You are in charge until I type "stop". Deadline: <HH:MM local> (<UTC ISO 8601>), or none.

1. Keep the existing backlog moving: dispatch queued, unblocked items in backlog order through the normal
   brief, dispatch and spawn path. Never more than 4 workers at once.
2. Decide for me: answer an ask-user finding when the answer clearly follows from the intent I already
   accepted; re-run a failed CI job once when the failure looks flaky; tear down finished work through the
   normal teardown.
3. Merge without me, only through bin/fm-pr-merge.sh, with every check green and after you have reviewed the
   PR against its issue or brief, when it is one of: docs; tests; lint or typing fixes; a refactor that leaves
   behaviour unchanged; a bug fix with a reproducing test and no money or security impact; a Renovate patch or
   minor update; a homelab deploy whose effect is clear and reversible; a PR I already approved in words.
4. Never merge or do these; hold them for me: anything destructive or irreversible (data deletion, a migration
   that cannot be rolled back); anything security-sensitive (auth, secrets, keys, permissions, public exposure,
   CI token scope); money math or billing (invoice-days balances or invoices); new credentials, or anything
   that needs my login, sudo or a GUI; spending money; Renovate major updates; posting on other people's
   repos; anything red or with an unreported check. Any doubt: hold.
5. Critical things (production down, data at risk, a failed deploy, a security issue): do not fix them
   blindly. Stabilize only with reversible steps, then hold the decision for me. There is no phone channel,
   so it waits for my return.

At and after the deadline: dispatch nothing new and merge nothing. Workers already running finish to their
PR or report and stop there.

My extra instructions, verbatim: <extra instructions, or "none">
```

## 5. Read-back

After entry, give the afk skill's read-back in plain sentences: what will be decided and merged without the owner, what is held for them, the deadline (or none), any extra instruction that cannot be acted on while away, and how to stop.
Say plainly that only `stop` ends babysitting: other messages are answered and babysitting carries on.
Do not wait for a reply.

## 6. Owner messages while babysitting

Away mode treats any genuine owner message as the return.
Babysit keeps that rule and re-enters, so the recorded words stay the authority for every unattended action:

- **`stop`** (or `stop babysitting`), alone, any case, surrounding spaces ignored: end the run (section 8).
  Any other message mentioning stop, such as "stop the deploy", is an ordinary message.
- **Any other genuine owner message**: follow the afk skill's return first (`bin/fm-afk-return.sh`, its return brief, its catch-up gate), and append the return brief to `run.md`.
  Answer or do what the message asks under normal attended authority.
  Then, in the same turn, re-enter away mode with the same command and the same words file, unchanged (rewrite it only when the owner asks for different instructions), do the afk skill's per-harness step, and say in one line that babysitting continues until `stop`.
- Operational input, daemon escalations and supervision-host wakes are not owner messages: handle them under the away posture as the afk skill says.

## 7. Merge authority (do not widen)

- While babysitting, a PR may merge without the owner only through `bin/fm-pr-merge.sh`, under the away record, when it fits rule 3 of the words and nothing in rule 4.
- Away mode's own limits stay in force: no red merges, no local-only landing, no captain hold released, and destructive, irreversible and security-sensitive actions are never pre-authorized whatever the words say.
- After the deadline, and after `stop`, nothing merges without the owner's explicit word.

## 8. On `stop`: the report

1. Follow the afk skill's return first: run `bin/fm-afk-return.sh`, relay its return brief, clear its catch-up gate, and append the brief to `run.md`.
2. Gather from durable records, never memory: `run.md` and the return briefs in it, `bin/fm-crew-state.sh` for tasks that ran during the run, and gh-axi for the live state of each PR.
3. Load `lavish` and render `data/babysit/<run>/report.html`, kept short:
   - a summary line: PRs merged, decisions made, items waiting for the owner, workers still running;
   - merged: full PR URL and one line on what it did;
   - decided for the owner: each answered finding, CI re-run, and teardown, with its outcome;
   - waiting for the owner: full URL or task, why it was held (which rule 4 item, a critical event, doubt), and what is needed from them;
   - still running: task, PR URL if any, and current state.
   Open it with `lavish-axi`.
4. Reply in chat with the Lavish link and a short outcome summary in `AGENTS.md` section 9 language, every PR as its full `https://` URL.
5. Mark `run.md` `status: ended`, with the end time and the report path.
   Supervision returns to normal attended mode.
