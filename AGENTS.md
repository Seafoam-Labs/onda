# Project instructions

onda is a Zig project. These instructions apply throughout the repository.

## Language policy

- Write all implementation code in Zig, including new features, application logic, utilities, and build tooling wherever possible.
- Use Zig for tests where appropriate. Python may be used for testing, test harnesses, and validation scripts as needed; do not use Python for application implementation.
- HTML, CSS, and JavaScript are allowed for design mockups and interactive prototypes. This exception does not change the Zig policy for production application code.
- Outside the testing and mockup exceptions above, use any other language only when absolutely necessary because a required platform, dependency, or integration cannot reasonably be supported in Zig.
- Keep non-Zig integration code minimal, limit it to the required integration boundary, and document why it is necessary.
- Existing code in another language is not a reason to introduce more of it. Prefer Zig for new implementation and changes whenever feasible.

## Specification-first workflow

- `docs/IMPLEMENTATION_PLAN.md` is the normative specification for onda. Read it before changing code. Nothing in other documentation overrides it.
- The specification is read-only for agents: do not edit it unless the user explicitly requests a specification change. Specification changes are deliberate and reviewed.
- When a specification change is requested, keep `docs/ONDA.mmd` aligned with it — the diagram is documentation — and record the review in `docs/REVIEW.md`.
- When sources disagree, precedence is: **reality > specification > diagrams > historical docs**. Report a conflict instead of silently choosing a side.
- If a task hits an open `[PROBE]` item (spec §13), stop and report it. Do not implement around an open probe, and do not invent APIs; see spec §14 ("Do NOT invent").
- Follow the fidelity principle (spec §1): mpv owns playback; onda is a read-only projection and a sender of standard mpv commands. Do not add new player features.
- Follow the threading and lifecycle rules in spec §4, §8, §9, and §10. Never call mpv or GTK from mpv callbacks; callbacks only schedule coalesced work on the main loop.
- Cite the relevant specification section(s) in explanations and in pull request descriptions.

## Repository workflow

- Never commit or push changes. Commits are made only through explicit user intent.
- Agents never merge pull requests. Leave changes in the working tree for the user to review and commit.
- When asked to investigate or diagnose, report findings and a proposed fix only; wait for an explicit request before editing files.
- Keep changes scoped to the request. Do not add local notes or personal paths/emails to tracked files.
- Record implemented work and verification evidence in `docs/PROGRESS.md`, and keep probe status in `docs/PROBES.md` up to date. The normative probe list remains spec §13.

## Translation catalogs

- Route user-facing strings through libpearl-i18n catalogs from day one; ship English only initially (spec §3.15).
- Do not hand-edit generated `.pot` files or translator-owned `.po` files once translation catalogs exist.
