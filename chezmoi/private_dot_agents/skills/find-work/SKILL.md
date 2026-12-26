---
name: find-work
description: >-
  Put free worker places to use in a Firstmate home: find the next useful work, start it, and tell the owner what started.
  Use when a turn is about to end with only waiting left (checks, deploys, an owner's answer) while a worker place is free, and when the owner says you are idle or asks you to find something to work on.
---

# find-work

Waiting on one thing is the moment to start another.
This runs only in the first mate session of a primary Firstmate home, with the session lock held.
It chooses work; Firstmate's `AGENTS.md`, `data/captain.md` and any active babysit words still own what may be started, merged or deployed.

## 1. Count the free places

Free places = the owner's worker limit (in `data/captain.md` or the babysit words; 4 when neither says) minus the workers whose current state is working, by `bin/fm-crew-state.sh`.
A finished worker whose endpoint is still open is not working.

Done when you have a number. At 0, stop here: the home is busy.

## 2. Walk the ladder

Take candidates from the highest rung that has them, and go down only while places are still free.

1. **Unblock.** Something you were waiting for has finished: a green approved PR, a passed deploy to verify, a red check to read, a review comment to answer.
2. **Land.** Finished work that stopped short: hand steps after a merge, a PR in conflict, a merged task never cleaned up, an issue whose work is done but is still open.
3. **Queue.** Ready items in the backlog (`bin/fm-tasks-axi.sh ready`).
4. **Issues.** Open issues in the owner's own registered projects. Faults with a known reproduction come first, then follow-ups of a recent outage.
5. **Prepare.** The next dated job in the run record: refresh its PR, rehearse it on a copy, recheck its numbers.
6. **Scout.** One read-only look at the project that changed most this week, for faults that can be reproduced. It ends in a report, and the owner picks from it.

Done when every free place has a candidate, or all six rungs were read and are empty.

## 3. Pass each candidate through the gate

Start it only when all four are true:

- **Evidence**: an issue, a failing check, a log line or an owner's words show it is needed.
- **Finish line**: you can write in one sentence how anyone sees that it is done.
- **Authority**: starting it needs no new yes from the owner. Features, money rules, security changes, spending, public text and anything the owner declined or parked go on the question list instead.
- **Clear path**: no live worker or open PR is changing the same behaviour, and it does not slow down something the owner is waiting for (shared check slots, a deploy in progress).

A candidate that fails goes back with its reason in one line of the run record, so the next walk does not weigh it again.

## 4. Start it in this turn

Rungs 1 and 2 are usually yours to do directly.
For the rest, use the normal path: backlog item, brief, dispatch, spawn, then confirm that the worker is really processing.
Put long waits on a background note, so this session stays free.

Done when every candidate that passed is running or finished.

## 5. Tell the owner

One short message: what started and why it is useful, what finished, and the question list, each with your recommendation.
When all six rungs were empty, say that, and name the one answer from the owner that would open the most work.
