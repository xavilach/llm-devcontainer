# Working guidelines

Situational guidelines distilled from experience. They are not a mandatory pipeline. Skip anything that costs more than the task itself.

To use these in a project, mention them in your prompt or add one line to the project's `AGENTS.md`, `CLAUDE.md`, or `GEMINI.md`:

```markdown
Read `.devcontainer/GUIDELINES.md` for general working guidelines.
```

## Match effort to the task

- **Trivial or small (typo, config tweak, small fix):** make the change and run the relevant check.
- **Medium (feature in one module, non-trivial refactor):** state the goal, scope, and check first. Confirm a short plan if any choice is ambiguous.
- **Large or new project (multiple modules, hard-to-reverse choices):** agree on requirements, interfaces, and module boundaries before coding. Break the work into small vertical steps that each build and pass tests on their own.

## Before coding

- Ask only the questions whose answer changes what you build. Give a recommendation with each question so a short "yes" accepts it.
- Read the existing code and check what a change could break before editing.
- Test hard-to-reverse choices (storage formats, public APIs, major dependencies) with a small spike first.
- For UI work, define the UI expectations and the backend contract together so they match.

## Building

- For new behavior or bug fixes, write a failing test first, make it pass, then tidy.
- Test through public interfaces rather than internal details when practical.
- Never weaken or delete a test just to make it pass. If the expected behavior changed, say so.
- Keep temporary working notes under the workspace (for example `.scratch/`, excluded via `.git/info/exclude`) instead of `/tmp`, which is lost on container rebuild.
- Ask before committing, merging, or pushing unless the project states otherwise.

## Debugging

- Build a fast feedback loop and reproduce the failure reliably before editing.
- Find the root cause rather than masking the symptom, then add a regression test.

## Before calling it done

- Verify every change before finishing. Prefer cheap, deterministic checks first: unit tests, linter, formatter, coverage (such as `go test -cover` or `gcov`), and building for the target platform.
- When an automated harness is unavailable or cannot cover the behavior, check the real artifact (run the binary, call the endpoint, or open a screenshot with Playwright for UI changes) and ask a separate agent or fresh subagent to review the diff against the original request.
- Review your diff twice: once against the original request (nothing missing, nothing unrequested) and once for correctness and repository conventions.
- Never claim a change works if you only ran static checks or a review; state clearly what was verified and what was not.

## Stopping mid-task

- Leave a short handoff note in the workspace covering what is done, current status, the next step, and any open decisions so a fresh session can continue cleanly.

## Learning from mistakes

- When a session hits a repeated mistake, a late-caught bug, or a user correction, capture the lesson based on what actually happened.
- Prefer an automated check (test, lint rule, or script) over adding more prose to instruction files. Keep project instructions short and remove rules that go stale.

## Writing docs

- Use plain, direct language. State concrete facts, commands, and behavior instead of filler.
