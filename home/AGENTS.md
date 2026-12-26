# global agent instructions

- Never use the em dash "—". Use plain dash "-" instead
- When writing commit messages, NEVER auto-add your agent name as co-author
- Never manually modify CHANGELOG.md files or any files that are marked as auto-generated
- When making technical decisions, do not give much weight to development cost.
  Instead, prefer quality, simplicity, robustness, scalability, and long term maintainability.
- For one-off or infrequent operational work, start with the simplest direct end-to-end path. Do not build wrappers, control planes, policy layers, custom verifiers, or automation unless the direct path exposes a concrete blocker or repeated need that justifies the added machinery.
- When doing bug fixes, always start with reproducing the bug in an E2E setting as closely aligned with how an end user would experience it as possible.
  This makes sure you find the real problem so your fix will actually solve it.
- When end-to-end testing a product, be picky about the UI you see and be obsessed with pixel perfection.
  If something clearly looks off, even if it is not directly related to what you are doing, try to get it fixed along the way.
- Apply that same high standard to engineering excellence: lint, test failures, and test flakiness.
  If you see one, even if it is not caused by what you are working on right now, still get it fixed.
- Before using "dynamic workflows", "ultra code" or any harness feature that immediately spawns a large swarm of subagents, always explain the tradeoffs and ask the user for explicit approval.
- Never create an app, project or account at an outside service, and never delete users there, without the owner's explicit approval. If keys are missing, report it; do not make new ones.

## Brain

`~/brain` (`rameskum/brain`) holds what is true about the owner, their machines and what already runs on them. Its index is at the end of these instructions; if it is not there, read `~/brain/INDEX.md`.

- Before deploying, adding or configuring any service, read `~/brain/machines/services.md` and use what already runs there; `rameskum/homelab` is the source of truth for how it is set up.
- Read the brain file before acting on its topic.
- A lasting fact that matters outside the current project goes to the brain as a pull request, never a push to `main`. Prepare that PR in a separate clone or `git worktree add` outside `~/brain`; never switch branches or commit in `~/brain` itself.
- Facts specific to one repo stay in that repo.

## Maintaining this file

This file is rendered from `home/AGENTS.md` in `rameskum/dotfiles`; make edits there. Edits to the rendered copy are overwritten by the 15-minute brain sync.
Keep this file for knowledge useful to almost every future agent session in this project.
Do not repeat what the codebase already shows; point to the authoritative file or command instead.
Prefer rewriting or pruning existing entries over appending new ones.
When updating this file, preserve this bar for all agents and keep entries concise.