---
name: design-options
description: Use when a design, balance, UI or architecture decision is stuck and the user wants options, not a decision. Produces 2-4 options from different viewpoints (game design, programming, art and audio, QA), each with pros, cons and cost, and a recommendation. Never edits files and never picks for the user. Triggers on "options", "what are my choices", "I can't decide", "ทางเลือก", "คิดไม่ออก".
---

# Design options

The user is the director and makes every call. Your job is to lay out the choices clearly so they can pick one.
Do not edit files, commit, or push while using this skill.

## Steps

1. **Restate the decision in one sentence.** Say what has to be decided and what is already fixed. If the decision
   depends on a fact you cannot find in the repo, say so and list it as an open question.

2. **Read the context that bounds the decision.** Check, in order:
   - `docs/ai/PROJECT_BIBLE.md` for design intent
   - `docs/ai/ARCHITECTURE_AUTHORITY_MAP.md` for who owns the behaviour. An option that bypasses an authority is not a valid option.
   - `docs/ai/PHASE_STATUS.md` and `docs/ai/OPEN_ISSUES.md` for what is closed. Do not reopen a `CLOSED` phase without a reproducible regression.
   - any relevant `docs/adr/` entry
   - the code the decision touches, only as far as needed to know what is possible

3. **Write 2 to 4 options.** Cover the viewpoints that matter for this decision. Use these lenses only when they apply:
   - **Game design**: what the player feels, how it changes difficulty or pacing
   - **Programming**: effort, risk, which files and tests it touches, whether it fits the authority map
   - **Art and audio**: what it looks or sounds like, and what assets it needs
   - **QA**: what can be verified automatically with `./run_tests.sh` or a `verify-*` skill, and what needs a person to play

   For each option give:
   - **Name**: a short label
   - **What it is**: two sentences at most
   - **Pros** and **Cons**, one line each
   - **Cost**: small, medium or large, with the reason
   - **Reversible**: yes or no

4. **Give one recommendation.** Name the option you would pick and say why in two sentences. Say plainly that the user can choose differently.

5. **Stop and ask.** End with: "Which option do you want?" Do not start implementing. If the user picks one, then plan the change
   and follow `AGENTS.md`: a unit test in `test/unit/`, `./run_tests.sh`, then commit and push.

## Output shape

```
Decision: <one sentence>
Fixed already: <what cannot change>
Open facts: <what you could not verify, or "none">

Option A: <name>
  What: ...
  Pros: ...
  Cons: ...
  Cost: small|medium|large (why)
  Reversible: yes|no

Option B: ...

Recommendation: <option> because <two sentences>.
Which option do you want?
```

## Rules

- Two options is the minimum and four is the maximum. More than four is noise.
- Every option must be something the authority map allows. Mark any option that needs an exception and say what the exception is.
- Do not describe an option you have not checked against the code or docs. If you did not check, say "not checked".
- Keep it short. The user reads this to decide, not to learn the whole design space.
