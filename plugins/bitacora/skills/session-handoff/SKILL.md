---
name: session-handoff
description: Run the Bitácora session handoff — reconstruct the tickets touched this session, draft a [CTX] status comment for each (confirm before writing), write them via the appropriate tracker backend, and save one consolidated local scratch via Remember. Use when the user runs /bitacora:handoff or /bit:handoff.
---

Wrap up the current session cleanly. You are in the live session — use what you
actually did this session. Follow the `bitacora:jira-comment-format` skill for the
`[CTX]` format and the outcome-vs-scratch split.

Optional explicit ticket set: any ticket keys the invoking command passed through
(parse them with `project_key_pattern`). If present, they force the touched-ticket
set and you skip reconstruction.

## 0. Resolve the tracker (first)

Before any ticket reconstruction or comment work, determine which tracker backend
to use and branch once on family. All subsequent steps follow the arm that matches.

```bash
TRACKER=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/resolve-tracker.sh")
# exit 0 → stdout is "github", "gitlab", or "jira"
# exit 4 → no repo / no remote and no explicit tracker; treat as local-only (skip
#           all tracker steps; complete the local scratch from step 3 as usual)
```

For full adapter verb reference see the `bitacora:tracker-adapter` skill.

### jira family

Use the Atlassian MCP path: all existing steps below (continuity-read via
`getJiraIssue`, collision/staleness checks, write via `addCommentToJiraIssue`).
This is today's path — nothing changes on this arm.

### cli family (GitHub / GitLab)

Run `doctor` first and hard-stop on failure:

```bash
TRACKER=<resolved-backend> bash "${CLAUDE_PLUGIN_ROOT}/scripts/bitacora-tracker.sh" doctor
# exit 0 → OK; exit 5 → missing auth/config; surface the guidance and stop
```

If `doctor` exits 5, surface the printed guidance to the user and **stop** — do
not attempt any read or write. The local scratch (step 3) may still be saved if
the user wants it.

**Collision / staleness pre-checks** read the comment corpus via the adapter:

```bash
TRACKER=<resolved-backend> bash "${CLAUDE_PLUGIN_ROOT}/scripts/bitacora-tracker.sh" comments <id>
# stdout: JSON array [{author, createdAt, body}, …]
```

Apply the same `[CTX]` grep and `createdAt` date logic as the jira arm to extract
the most-recent `[CTX]` author/timestamp, then call `collision-check.sh` and
`staleness-check.sh` exactly as documented in the jira arm. Lenient throughout: if
the adapter read fails, skip checks silently and draft as normal.

**Draft the `[CTX]`** in GitHub-flavored markdown. Wrap URLs (`[label](url)`,
compact `[#123](url)` for references) and backtick identifiers the same as on the
jira arm — the shared `validate-ctx.sh` gate enforces wrapping on every family, so
don't rely on GFM bare-URL autolinking. See the render note in the
`bitacora:jira-comment-format` skill. The logical sections (`Status:`, `Next:`,
etc.) are identical to the jira arm.

**After the SAME user confirmation gate as the jira arm** (step 4 — never write
before the user approves), write each approved+validated `[CTX]` by saving its
body to a temp file and calling the adapter:

```bash
TRACKER=<resolved-backend> bash "${CLAUDE_PLUGIN_ROOT}/scripts/bitacora-tracker.sh" \
  comment <id> --body-file "$TMP/ctx-<id>.md"
```

Per-ticket failures are isolated — one issue's error does not abort the others.
The local Remember scratch save (step 5.1) is unchanged.

## 1. Gather the tickets touched this session (reconstruct — no hook/state)

Build a list of `(ticket → attributed-branch)` pairs from:

- **Explicit keys** passed by the command (force the set if any).
- **Current branch:** `git branch --show-current`, extract a `project_key_pattern` match.
- **Branches visited recently:** `git reflog --date=iso | grep -i checkout | head -n 20` —
  extract key matches from branch names. The reflog is unbounded history, so cap it
  (≈ last 20 checkouts), de-duplicate, and treat it as a heuristic: stale branches may
  appear, which is fine — the gate lets the user drop anything irrelevant. Prefer tickets
  with actual session work over bare branch visits.
- **Session transcript:** ticket keys you read/wrote via the Atlassian MCP or that were
  mentioned (match `project_key_pattern`).

**Attribution:** each touched ticket → the branch whose name encodes its key; otherwise
→ the branch active when it was mentioned (best-effort, by transcript order), labelled
"current/mentioned". Multiple tickets mapping to one branch are all shown as separate
touched tickets — never force a pick.

**v1 is lenient: show everything touched and let the user filter at the gate.** Do not
auto-discard "incidental" touches (that is a Phase 1.5 refinement).

If zero tickets are detected, go **local-only** (adaptive): skip all Jira steps, no nag.

## 2. Draft a `[CTX]` per ticket

Partition the session's work by ticket. For each, gather outcomes / decisions +
rationale / next / blockers / team-PM-facing open questions, and draft a `[CTX]` status
comment per the `jira-comment-format` skill (`Header + Status + Next` required; optional
sections only when non-empty). Outcome-oriented; no play-by-play, no code diffs (link the
PR), no speculation. For a ticket that was only *mentioned* while you worked on another
ticket's branch, its `[CTX]` should capture only the outcomes or decisions directly about
that ticket (e.g. a blocker found, a dependency noted) — not a re-summary of the session.

**Visual structure (optional).** Apply the container treatments from
`bitacora:jira-comment-format` › *Visual structure* when the body earns them: a `panel` /
`> [!WARNING]` around `Blockers:` and `Risk:`, an `expand` / `<details>` around a `Done:`
list past ~6 bullets, a `rule` / `---` after the `Status:` block. Skip them on a short
comment — a three-line `[CTX]` gains nothing from a collapsible section. Whatever you
use, the section label goes **inside** the container as a `**Label:**` paragraph; a
container title is never the only place a label appears.

**Work-type enrichment (auto-populate the optional sections).** While drafting, detect what
the session actually did and populate the matching optional sections from the
`bitacora:jira-comment-format` skill — **from real evidence only, never invented.** Cues:

| Detected signal | Populate |
|---|---|
| `*.tf`, `Dockerfile`, k8s / `helm/` manifests, or CI config touched | `Deploy/Ops:` + `Impact: infra` |
| `migrations/` or schema files touched | `Impact: schema` + a contract note in `Decisions:` |
| `*.ipynb`, mlflow/wandb references, model files, or eval scripts | `Model/Eval:` + `Impact: model-serving` |
| component/route files touched | `Impact: ui` (add an `Artifacts:` design link only when a Figma URL is actually present) |
| API spec / server route files touched | `Impact: api` + a contract delta in `Decisions:` |
| other ticket keys this work blocks or is blocked by | `Dependencies:` |

When several rows match, **merge their surfaces into a single `Impact:` line** (e.g.
`Impact: infra, schema`) — never emit more than one `Impact:` line.

When the evidence is weak or ambiguous, **omit the section rather than guess** — the confirm
gate (step 4) shows the conservative draft and the user can add detail. `Risk:` is not
auto-detected from file signals; add it at the confirm gate when a latent risk is apparent
from the session. Separately, add the `Status:` confidence cue and the `[precedent]` /
`[debt]` / `[blast-radius]` decision tags when warranted.

**Linkify cross-ticket keys.** Any *other* ticket key written into the `[CTX]` — in
`Dependencies:`, in a `Related:` line (siblings / parent initiative / epic), or mentioned
inline — must be a compact reference link `[KEY](https://<site>/browse/KEY)` using the
Atlassian site host (the continuity-read below already resolves it via
`getAccessibleAtlassianResources`; see step 5), **never a bare key**. This is the `bitacora:jira-comment-format`
*compact references over bare URLs* convention; the handoff writer applies it so the
references click through in the rendered comment. This is purely a rendering choice — it
creates **no** native Jira issue link and never touches the `parent` / epic field.

**Continuity-read + collision check (lenient).** Before drafting, read the ticket's
comments via `getJiraIssue` to (a) thread `Status`/`Next` and avoid restating `Done`,
and (b) detect a **collision** — a teammate's recent `[CTX]` this handoff would bury.
Resolve the current user once via `atlassianUserInfo` → `accountId`. From the comments,
identify, using the `bitacora:jira-comment-format` read rules:

- the **most-recent `[CTX]`** — its author `accountId` and `created` timestamp;
- the current user's **own most-recent `[CTX]`** on the ticket, if any — its `created`.

Convert both timestamps to epoch seconds and call the decision helper:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/collision-check.sh" \
  --me "<my-accountId>" \
  --latest-author "<latest-ctx-author-accountId>" \
  --latest-epoch "<latest-ctx-epoch>" \
  [--mine-epoch "<my-last-ctx-epoch>"] \
  --window "<collision_window>"     # default 48h; see Configuration
# stdout: "collision" or "clear"; omit --mine-epoch when you have no prior [CTX] here.
```

If it prints `collision`, flag the ticket for the gate (step 4) and keep the colliding
`[CTX]`'s author, age, and a `Status`/`Next` excerpt to show there. **Lenient
throughout:** if the MCP is absent, the read fails, the user can't be resolved, or there
is no prior `[CTX]`, skip the check silently and draft as normal — collision detection
never blocks a handoff.

**Self-collision (your own recent `[CTX]`).** The teammate check above fires only when the
newest `[CTX]` is someone else's. When the newest `[CTX]` is **your own**, run the same helper
in `--self` mode to catch a duplicate re-handoff:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/collision-check.sh" --self \
  --me "<my-accountId>" \
  --latest-author "<latest-ctx-author-accountId>" \
  --latest-epoch "<latest-ctx-epoch>" \
  --window "<self_handoff_window>"   # default 2h; see Configuration
# stdout: "collision" or "clear". --self reports "collision" iff the newest [CTX] is yours
# AND within the window.
```

The teammate and self checks are **mutually exclusive** (decided by whose `[CTX]` is newest),
so it stays one decision per ticket: run the teammate check when the newest `[CTX]` is a
teammate's, and the `--self` check when it is your own. If `--self` prints `collision`, flag the
ticket **`⚠ recent self-handoff`** for the gate (step 4). Same lenient rule — skip silently if
the MCP is absent, the user can't be resolved, or there is no prior `[CTX]`.

## 3. Prepare ONE consolidated local scratch

Across all tickets, collect the session-level scratch: dead ends, fragile-code warnings,
not-for-public notes, and next-session-you-only questions. This is one capture for the
whole session, not per-ticket.

## 4. Confirm gate (multi-ticket)

Show all drafts and the scratch summary, then offer the choices:

```
/bitacora:handoff — N tickets touched this session

[1] PROJ-1234  (branch feature/PROJ-1234-oauth)        → [CTX] drafted
[2] PROJ-5678  (branch fix/PROJ-5678-flaky-test)       → [CTX] drafted   ⚠ collision
      Latest [CTX] is by Alice Méndez, 3h ago (after your last update):
        Status: Auth flow blocked on token refresh — see PR #214
        Next:   Rotate the staging secret, then re-run e2e
      [merge] re-draft threading Alice's context · [proceed] write mine as-is · [skip]
[3] PROJ-9999  (mentioned while on feature/PROJ-1234)  → [CTX] drafted
+ 1 consolidated local scratch capture (via Remember)

Approve all · Review individually · Skip specific ("skip 3") · Cancel
```

- **Approve all** → write everything.
- **Review individually** → step through each draft; edit / approve / skip per ticket.
- **Skip specific** → drop those, write the rest.
- **Cancel** → write nothing; offer to keep editing.

**Collision-flagged tickets (`⚠ collision`).** When the step-2 check fired, show the
colliding `[CTX]`'s author, age, and a `Status`/`Next` excerpt, and offer three
per-ticket actions (warn-only — a collision never blocks the gate or the other tickets):

- **merge** → re-read the colliding `[CTX]` in full and re-draft this ticket's `[CTX]`
  threading its `Status`/`Next` so the teammate's context is carried forward, not buried;
  re-show the merged draft before writing. If several teammates posted `[CTX]` after your
  last one, merge the **single most-recent** (highest-signal; full-set merge is a follow-on).
- **proceed** → write the drafted `[CTX]` as-is (you've judged the overlap benign).
- **skip** → do not write this ticket's `[CTX]`.

`Approve all` writes every non-collision ticket as-is and pauses on each `⚠ collision`
ticket for one of the three actions above before writing it.

**Self-handoff-flagged tickets (`⚠ recent self-handoff`).** When the `--self` check fired,
show the age of your own last `[CTX]` and the window, and offer two per-ticket actions
(warn-only — never blocks the gate or the other tickets):

- **append** → write the drafted `[CTX]` as normal (the second handoff is legitimate).
- **skip** → do not write this ticket's `[CTX]`.

Example gate line:

```
[2] PROJ-5678  (branch fix/PROJ-5678-flaky-test)       → [CTX] drafted   ⚠ recent self-handoff
      Your own [CTX] here is 18m ago (within the 2h self-handoff window).
      [append] write this [CTX] anyway · [skip] don't write this ticket
```

`Approve all` also pauses on each `⚠ recent self-handoff` ticket for append/skip before writing it.

Never write to the tracker (Jira or cli family) before this gate.

## 5. Write — LOCAL FIRST

1. **Save the consolidated scratch via Remember:** invoke the `remember:remember` skill,
   passing the scratch content prepared in step 3. If it fails, warn and **print the
   scratch to screen** for manual save, then proceed to the tracker writes — the existing
   per-ticket confirmation gate in step 4 still applies; do **not** add a second
   "still attempt tracker writes?" prompt here.
2. **Validate each drafted `[CTX]` body before writing.** Pipe the body through
   `${CLAUDE_PLUGIN_ROOT}/scripts/validate-ctx.sh` (or `plugins/bitacora/scripts/validate-ctx.sh`
   from the repo root). If the output is anything other than `compliant`, **do not write
   that ticket's comment** — surface the validator's stderr reason to the user, keep the
   draft, and offer: edit-and-retry / skip-this-ticket / cancel-all. Other tickets are
   unaffected. The validator catches the structural rule (missing `Status:`/`Next:`) and
   the *Write rules* hygiene classes from `jira-comment-format` — bare URLs (wrap them on
   every family) and tool-arg-leak sentinels (`<parameter name=`, `</commentBody>`, …).
   Example:

   ```bash
   printf '%s\n' "$body" | "${CLAUDE_PLUGIN_ROOT}/scripts/validate-ctx.sh" >/dev/null
   # exit 0 = compliant; 1 = malformed (reason on stderr); 2 = not-in-format;
   # 3 = unreadable file; 4 = lossy-read (read path ate the marker — see below)
   ```

3. **Write each approved+validated ticket's `[CTX]`** — branch on the tracker family
   resolved in step 0:

   **jira family:** Resolve the Atlassian site first — `getAccessibleAtlassianResources`
   → `cloudId`. If multiple sites, ask which (or use a `jira_cloud_id` override if
   configured). Then write via `addCommentToJiraIssue`, following the *Write mechanics*
   rule in `jira-comment-format` (blank line before/after every section label and bullet
   list, or build ADF directly) so labels like `Decisions:`/`Next:` don't get absorbed
   into the preceding bullet.

   **cli family (GitHub / GitLab):** Save the drafted body to a temp file and call the
   adapter:

   ```bash
   TRACKER=<resolved-backend> bash "${CLAUDE_PLUGIN_ROOT}/scripts/bitacora-tracker.sh" \
     comment <id> --body-file "$TMP/ctx-<id>.md"
   ```

   **Per-ticket failures are isolated on both arms** — one ticket's 404 / permission
   error does not abort the others.

## 6. Report

Print a per-ticket ✓/✗ table (comment links for successes, reasons for failures) + the
scratch result, offer to retry any failed tickets within this same invocation (the scratch
is already safe; a new invocation would overwrite it), and
note it's safe to `/clear`.

## 7. Mark the session handed off (for the statusLine indicator)

After a successful Report — whether full Jira-writing or local-only — write the current
epoch seconds to `.bitacora/last-handoff` in the project root. Create `.bitacora/` if it
does not exist. This marker is read by the opt-in Bitácora statusLine to clear the
`✎ handoff pending` segment. Resetting the clock on local-only handoffs is harmless and
keeps the indicator from going stale forever on Jira-less work. Skip silently if the
working directory is not a git repo (no `.git`) — the indicator is git-scoped, and there
is nothing for it to read in that case.

Exact command:

```bash
[ -d .git ] && { mkdir -p .bitacora && date +%s > .bitacora/last-handoff; } || true
```

## Error / edge behavior

- **Atlassian MCP absent / auth fails / site unresolvable (jira family):** treat exactly
  like the no-ticket path — skip the jira half gracefully, complete the local scratch,
  report the reason. **No retry loop.**
- **cli family `doctor` exits 5:** surface the guidance and stop — do not attempt reads
  or writes. The local scratch may still be saved if the user wants it.
- **Ticket 404 / 403 / no write permission:** surface for that ticket, keep its draft,
  offer retry with a different key or skip; other tickets unaffected. (jira family:
  `getJiraIssue` may succeed while `addCommentToJiraIssue` returns 403 — Jira's
  project-level comment permission is a distinct grant from view permission.)
- **Empty/trivial session:** say "nothing substantive to hand off" and write nothing
  unless the user insists.
- **Remember unavailable:** warn, print the scratch for manual save, still offer the
  tracker writes.
- Re-running in one session writes a new `[CTX]` per ticket (one per logical update is
  fine); the continuity-read avoids restating `Done`.

## Configuration

`project_key_pattern` and the compliance modes come from the `bitacora:jira-comment-format`
skill's Configuration section. Handoff adds two optional keys (same override files —
`${CLAUDE_PROJECT_DIR}/.bitacora.yml` then `~/.claude/bitacora.yml`; absence is normal):

```yaml
session_ticket_tracking:
  enabled: true                 # multi-ticket handoff awareness
  source: reconstruct           # reconstruct | recorder  (recorder = Phase 1.5 hook)
  attribution: branch_name      # touched-ticket → branch mapping strategy
  # activity_threshold: <n>     # Phase 1.5 — substantive-vs-incidental auto-filter; v1 shows all
collision_window: 48h           # collision detection lookback (<N>h | <N>d); a teammate's [CTX] newer than this is flagged at the gate
self_handoff_window: 2h         # self-collision lookback (<N>h | <N>d); a re-handoff within this of your own last [CTX] is flagged at the gate
jira_cloud_id: ""               # optional; if set, skips the multi-site select prompt
```
