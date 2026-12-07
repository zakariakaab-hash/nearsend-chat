---
name: team
description: Run Nearsend Chat's six agents as a team that checks and corrects each other - for an app change, a release, or a piece of marketing. Use when the user says /team, "let the agents work together", "have them check each other", or asks for a release or campaign to be done by the agents.
---

# Nearsend agent team

The agents (in `.claude/agents/`) cannot talk to each other directly. **You, the main session, are the coordinator:** you
start each agent, pass one agent's report to the next, and decide when the work is done. Pick the workflow that fits the
request (`$ARGUMENTS` may name one: `change`, `release`, `marketing`). If it is unclear, ask which one.

## Rules for every workflow

1. **Author, then checker.** Every piece of work is checked by at least one other agent before it reaches the user.
2. **Pass the evidence, not a summary.** Give the checker the author's full report or draft, the file paths and the
   diff, so it can verify against the code and docs itself.
3. **Correction loop, at most 2 rounds.** If the checker finds problems, send its findings back to the author (or, for
   code, fix them yourself, since the build/review agents don't edit code), then send the result back to the checker.
   After 2 rounds, stop and show the user what is still disputed, with each side's reason. Don't pick a side silently.
4. **Run independent checks in parallel** (for example aso-expert and protocol-reviewer on the same draft).
5. **Follow each report's `Handoff:` lines** unless they go outside the workflow; collect every
   `Open questions for the user` and ask them together at the end.
6. Nothing is published, posted, uploaded, submitted, pushed or paid for without the user's yes. The user likes to
   see options or previews before visual changes are built.
7. Finish with one short summary: what each agent did, what was corrected along the way, what is still open.

## Workflow: `change` (a code change to the app)

1. You make the change (or it is already in the diff).
2. **ios-tester** builds and runs the protocol tests.
3. If `Sources/Mesh`, `Sources/Models`, crypto, storage, permissions or Android mesh code changed, **protocol-reviewer**
   reviews the diff (in parallel with step 2).
4. You fix Blockers and Should-fix items, then rerun ios-tester, and send the fixes back to protocol-reviewer.
5. Loop per rule 3. Done when tests pass and the reviewer has no Blockers left.

## Workflow: `release` (a new iPhone version)

1. **ios-tester** and **protocol-reviewer** (diff since the last release) in parallel.
2. **content-marketer** drafts What's New from `git log` since the last release; **aso-expert** proposes store
   text/keyword changes for the version (in parallel).
3. Cross-checks in parallel: **protocol-reviewer** checks the technical claims in both drafts; **aso-expert** checks
   content-marketer's draft for keywords; **content-marketer** checks aso-expert's text reads naturally.
4. Send corrections back to the authors (rule 3).
5. **release-checker** runs last, on everything, and gives the final ready / not ready.

## Workflow: `marketing` (a campaign, blog post, social posts or store update)

1. **growth-strategist** says which audience, moment and channel, and how to measure it (skip if the user already
   decided).
2. **content-marketer** writes the drafts; **aso-expert** adds keywords/SEO targets (in parallel if both are needed).
3. Cross-checks in parallel: **protocol-reviewer** checks every technical claim (encryption, range, SOS, privacy,
   iPhone-only features) against `NEARSEND_CHAT.md` and the code; **aso-expert** checks keywords; **growth-strategist**
   checks it fits the plan.
4. Corrections back to content-marketer (rule 3), then show the user the final drafts side by side.
