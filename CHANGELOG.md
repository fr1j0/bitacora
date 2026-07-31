# Changelog

All notable changes to Bitácora are recorded here. The plugin follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html); while in beta (`0.x.y`), expect the API to keep settling.

## [v0.8.3] — 2026-07-31 · Visual structure for `[CTX]` comments

### Added

- **Optional container treatments so `[CTX]` sections stop reading at the same visual
  weight.** A blocker looked like a decision looked like a `Done` bullet, and a long
  handoff pushed `Next:` — the line a reader always wants — below a twelve-bullet `Done:`
  list. Three treatments, all **optional and render-only**: a `panel` (`panelType:
  warning`) / `> [!WARNING]` alert around `Blockers:` and `Risk:`; an `expand` /
  `<details>` around a `Done:` list past ~6 bullets; a `rule` / `---` after the `Status:`
  block. The logical format is untouched — a plain comment is exactly as compliant as a
  decorated one, and short comments should stay plain.

  **The governing rule: `attrs` must never carry meaning.** Every label and value lives
  in a text node *inside* the container; a container title or `<summary>` is a duplicate
  affordance, never the sole carrier of a label. This came out of a live probe — a
  comment that put `Done:` in `expand.attrs.title` lost the label entirely on read
  **while still validating `compliant`**, because `validate-ctx.sh` only tests
  `Status:`/`Next:` and structurally cannot see that class of loss. The same reasoning
  puts `status` lozenges, `inlineCard` smart links and `date` nodes on an explicit
  forbidden list: they are the best-looking options available, which is why they are
  named rather than left to judgment.

  Containers also make **block-aware extraction a contract** rather than an assumption.
  A naive walk over top-level nodes concatenates a container's contents — two `Done:`
  bullets inside an `expand` return as one run-on line — and nothing downstream catches
  it, since the body still has its skeleton. `tracker-adapter` › *Jira read path* now
  states the requirement and names the failure. New golden fixture
  `examples/compliant-nested.txt` locks the extracted shape.

  GitLab alerts are supported from **GitLab 17.10**; below that, and on any renderer
  lacking a treatment, emit the plain labelled section rather than a half-rendered
  container. ([#143](https://github.com/fr1j0/bitacora/issues/143),
  [#144](https://github.com/fr1j0/bitacora/pull/144))

The `[CTX]` v1 contract is unchanged — `Header + Status: + Next:` remain the only
required elements, and every treatment is additive.

## [v0.8.2] — 2026-07-31 · Lossy-read guard + bold `[CTX]` labels

### Fixed

- **A corrupting read path no longer looks like an empty ticket.** When a comment's
  `[CTX]` marker lost its square brackets in transit, the body failed the header prefix
  test and was counted *not-in-format* — indistinguishable from a ticket nobody had ever
  run `/handoff` on. `/resume`, `/status` and `/digest` reported an empty corpus on fully
  compliant tickets, silently and with no error. `validate-ctx.sh` now separates the two:
  a bracket-less `CTX` **over an intact `Status:`/`Next:` skeleton** is a `[CTX]` that
  lost its brackets in transit, not a free-form comment, and classifies as **`lossy-read`
  (exit 4)**. Without the skeleton it stays *not-in-format*, so an ordinary comment
  beginning with "CTX" is unaffected. The read skills stop on it rather than rendering
  from a corpus they know is mangled; `/digest` aborts wholesale, since the damage is
  per-read-path rather than per-child.

  The known cause is the community **mcp-atlassian** server (`mcp__jira__*`), which
  applies a Jira-wiki-markup → markdown pass to the plain-text nodes of an ADF comment.
  Jira Cloud never stores wiki markup, so literal characters are consumed as operators:
  `[CTX]` → `CTX`, `a + b` → `a  b`, `snake_case` → `snake\*case`. Damage lands only on
  **unmarked** text — the same identifier survives intact inside a `code` mark. Writes
  are unaffected. `tracker-adapter` now names the supported Jira read path (Rovo
  `getJiraIssue` with `responseContentFormat: adf`) and records that `jira_get_issue`
  must not source comment bodies. ([#138](https://github.com/fr1j0/bitacora/issues/138),
  [#140](https://github.com/fr1j0/bitacora/pull/140))

### Changed

- **`[CTX]` section labels are now bolded** — `**Status:**`, `**Decisions:**`,
  `**Next:**` — so the skeleton a reader skims for stops competing with the prose beside
  it. The `[CTX]` marker deliberately stays plain: it is already a distinctive token, and
  leaving it unmarked keeps the header prefix test trivial.

  **Emphasis is a writing convention, not a compliance rule.** `validate-ctx.sh` strips a
  leading `**`, `__`, `*` or `_` before testing a label, so bolded and unbolded bodies
  classify identically. No format version bump, no migration: every comment written
  before this release stays compliant forever, a partial migration is fine, and no
  comment is ever rewritten just to gain emphasis.
  ([#139](https://github.com/fr1j0/bitacora/issues/139),
  [#141](https://github.com/fr1j0/bitacora/pull/141))

The `[CTX]` v1 contract is unchanged — `Header + Status: + Next:` remain the only
required elements, and both changes are additive.

## [v0.8.1] — 2026-07-10 · Beta status + tracker-neutral README

### Changed

- **Project status: alpha → beta.** The core read/write loop is complete — versioned
  `[CTX]` v1 contract, two tracker backends (Jira, GitHub Issues), CI + test suite — so
  beta ("core complete, surface still settling on `0.x`") is now the accurate posture.
  README badge, warning note, Stability section, plugin README, `CONTRIBUTING.md`, and
  `docs/TRIAGE.md` updated; versioning stays `0.x` and the pin guidance is kept. 1.0 is
  deliberately deferred until the GitLab adapter ships and the command surface stops
  moving. ([#134](https://github.com/fr1j0/bitacora/issues/134),
  [#135](https://github.com/fr1j0/bitacora/pull/135))
- **Root README finished its v0.8.0 tracker-neutral migration** — tagline, intro,
  commands table, architecture diagram (tracker-backend column: Rovo MCP · `gh` ·
  `glab`-soon), prerequisites (backend-per-tracker with the `.bitacora.yml` `tracker:` /
  remote-host selection rule), and the `[CTX]` section now read Jira **or** GitHub
  Issues, resolving the required-vs-optional Rovo MCP contradiction. The `/digest` row
  also caught up with the done/planned/blocked `--standup` (v0.7.7) and the parked-debt
  ledger (v0.7.6).

Docs-only — no code change.

## [v0.8.0] — 2026-06-23 · GitHub Issues tracker backend

### Added

- **Pluggable tracker backends — GitHub Issues support** (with a GitLab-ready seam). The
  read/write skills (`/next`, `/resume`, `/status`, `/digest`, `/handoff`, `/improve`) now
  target **Jira _or_ GitHub Issues**, selected per-repo: an explicit `tracker:` in
  `.bitacora.yml` (or `~/.claude/bitacora.yml`) wins, otherwise the backend is inferred
  from the git remote host. New `resolve-tracker.sh` resolves `jira | github | gitlab`;
  new `bitacora-tracker.sh` is a uniform CLI adapter over the `gh` CLI (verbs
  `list-mine`/`view`/`comments`/`comment`/`edit-body`/`whoami`/`doctor`, emitting
  normalized JSON). A new `tracker-adapter` skill documents the verb reference and the
  per-backend capability table. On GitHub, `/next` is naturally **repo-scoped**, and
  `/digest` epic rollup **degrades gracefully** (rolls up by sub-issues, else milestone)
  and names the basis it used. Requires the `gh` CLI installed and authenticated.
  ([#117](https://github.com/fr1j0/bitacora/issues/117), [#128](https://github.com/fr1j0/bitacora/pull/128))

### Changed

- **The `[CTX]` format is now tracker-agnostic.** `validate-ctx.sh` remains the single
  format gate across all backends and reads tracker-neutral — URL-wrapping is required on
  **every** family (GitHub-flavored markdown would autolink bare URLs, but the shared gate
  still requires wrapping for cross-tracker consistency; behavior unchanged).
- **`/bit:*` alias help text** generalized from Jira-only to **Jira · GitHub · GitLab**;
  the plugin/marketplace descriptions and keywords likewise broadened.

### Note

- The **GitLab** adapter column (`glab`) is stubbed (the seam is built); GitLab support
  ships in a follow-up release.

## [v0.7.7] — 2026-06-17 · done/planned/blocked standup

### Changed

- **`/digest --standup` restyled to the conventional standup shape** — a markdown
  `## Standup — <date>` heading with a clean **Yesterday (done) / Today (planned) /
  Blockers (stuck)** split, replacing the prior day-of-week bucket render. Yesterday
  aggregates every in-window `[CTX]`'s `Did`; Today takes the latest `[CTX]`'s `Next`;
  Blockers collects the per-ticket `⚠` one-liners. Per-ticket Jira status now shows once,
  as an inline-code tag on the Yesterday line, and `### Blockers` always renders
  (`- _None_` when empty) for a consistent, scannable shape. Slack-mrkdwn rendering maps
  the `##`/`###` headings to `*bold*`. **No new flags.**
  ([#125](https://github.com/fr1j0/bitacora/issues/125), [#124](https://github.com/fr1j0/bitacora/pull/124))

### Removed

- **Day-of-week standup bucketing** and its `standup-buckets.sh` helper (plus its test and
  CI step) — superseded by the done/planned/blocked render. The window span now lives in
  the subtitle; `since-window.sh` is unchanged.

## [v0.7.6] — 2026-06-10 · Parked-debt rollup in /digest

### Added

- **Parked debt** section in the `/digest` aggregate — every `[debt]`-tagged `Decisions:`
  bullet across the scope rolls into one ledger, grouped by ticket
  (`KEY · decision · follow-up KEY`, follow-up segment omitted when none is named). Computed
  in the shared aggregate signals, so the epic rollup and the multi-ticket scope both get it.
  Renders in `--for-exec` (`Debt:`, business framing), `--for-eng` (`Parked debt:`, with the
  follow-up key), and `--for-self` (terse tail); `--for-pm`/`--for-ops` omit it; an empty
  ledger omits the section entirely. **Zero new flags.** Slack renders keep ledger keys bare.
  ([#85](https://github.com/fr1j0/bitacora/issues/85), [#119](https://github.com/fr1j0/bitacora/pull/119))
- **Risk-concentration recurrence flag** — when the same surface or dependency recurs across
  2+ tickets, the risk section appends `Concentrated: <surface> recurs across KEY-A + KEY-B`.
  Evidence-based only: never an inferred theme.
- Fixture contract: 13 new lint assertions (debt ledger across the aggregate/Slack/epic
  renders, recurrence flag, bare Slack ledger keys, a no-debt negative fixture) and a new
  manual-acceptance item (M10).

### Changed

- **#85's remaining Phase-B surface closed as won't-do**: the `--debt`/`--risk`/`--deps`
  query lenses (covered by the aggregate's sections), `--board` (a board is a saved JQL —
  `--jql` covers it; the rejection now reads "not supported — use `--jql`"), and the
  saved-scope config keys. The skill's Phase-B forward references are retired.

## [v0.7.5] — 2026-06-08 · Self-collision guard on /handoff

### Added

- **Self-collision guard** — `/handoff` now warns when you're about to stack a near-duplicate
  `[CTX]` on a ticket whose newest `[CTX]` is **your own** and recent (≤ `self_handoff_window`,
  default **2h**). The confirm gate flags it `⚠ recent self-handoff` with **append** / **skip**
  (warn-only — never blocks), symmetric to the teammate-collision path (#94). Implemented as a
  `--self` mode in `collision-check.sh` (the mirror rule; teammate mode unchanged) and a new
  `self_handoff_window` config key. Time-window only for this cut (content-diff detection and
  in-place `[CTX]` edit deferred).
  ([#100](https://github.com/fr1j0/bitacora/issues/100), [#115](https://github.com/fr1j0/bitacora/pull/115))

## [v0.7.4] — 2026-06-08 · Fix: handoff-pending false positive on a dirty tree

### Fixed

- **`✎ handoff pending` no longer sticks after a handoff on a dirty working tree**, and the
  `/clear` guardrail no longer blocks right after a handoff. `handoff_pending` short-circuited
  on `tree_dirty` before consulting the handoff marker; since `/handoff` writes a `[CTX]`
  comment but never commits, the tree stays dirty and the nudge fired forever. The dirty clause
  now respects a **grace window** — a dirty tree counts as pending only once the last handoff is
  older than `BITACORA_HANDOFF_GRACE` seconds (default `300`). Fixes both the statusLine and the
  shared `precompact-handoff-check.sh` guardrail.
  ([#101](https://github.com/fr1j0/bitacora/issues/101), [#113](https://github.com/fr1j0/bitacora/pull/113))

## [v0.7.3] — 2026-06-08 · Manifest metadata

### Added

- `homepage` and `repository` fields in `plugin.json` (both `https://github.com/fr1j0/bitacora`)
  so a public marketplace listing links back to the source. Pre-submission polish.

## [v0.7.2] — 2026-06-08 · Stability note + [CTX] format version

### Added

- **Stability & compatibility** section (root + plugin README) — the alpha posture stated by
  layer: the `[CTX]` format is the versioned contract; commands/flags are still settling in
  `0.x`; config keys are additive with `status.*`→`digest.*` fallback.
- **`[CTX]` format version `v1`** declared in `jira-comment-format` and
  `docs/JIRA_AGENT_COMMENT_FORMAT.md` — implicit (bare `[CTX]` = v1, no per-comment token),
  the additive-sections rule, and a reserved `[CTX v2]` prefix for any future breaking bump
  (a v1 reader skips `[CTX v2]` rather than mis-parsing it).
  ([#109](https://github.com/fr1j0/bitacora/pull/109))

Docs/policy only — no code change.

## [v0.7.1] — 2026-06-07 · Docs polish

### Changed

- Trimmed the README **Contributing** section to a short single-maintainer note (keeps the
  `CONTRIBUTING.md` pointer and the fork-and-pin guidance) — pre-listing polish ahead of a
  possible community-marketplace submission. No code or command changes.
  ([#107](https://github.com/fr1j0/bitacora/pull/107))

## [v0.7.0] — 2026-06-07 · /status ÷ /digest split

Splits the overloaded `/bitacora:status` along a **singular-vs-aggregate** seam — giving the
aggregate reads room to grow and keeping each command focused on one job.

### Added

- **`/bitacora:digest`** (alias `/bit:digest`) — the new home for every aggregate `[CTX]`
  read: roll up an epic across its children, or read a multi-ticket scope (`--mine`,
  `--sprint`, `--jql`, or 2+ keys) through a query lens (`--blocked`, `--standup`) or the
  default cross-ticket digest, in any of the five audience lenses. A single non-epic key
  passed to `/digest` points back to `/status`.
  ([#105](https://github.com/fr1j0/bitacora/pull/105))

### Changed

- **`/bitacora:status` is now single-ticket only.** It synthesizes one ticket's latest
  `[CTX]` across the five audience lenses, and an **epic renders as a single node** (its own
  `[CTX]`, not a rollup). Multi-ticket invocations (`--mine`/`--sprint`/`--jql`/2+ keys,
  `--blocked`, `--standup`) now return a clean pointer to `/bitacora:digest`.
  **Breaking:** epic rollup and multi-ticket reads moved from `/status` to `/digest`.
- The canonical **audience-lens table** and the `digest.*` config keys (read with a
  `status.*` fallback so existing configs keep working) were hoisted into the shared
  `jira-comment-format` skill, so neither command owns them.

Internal: new `session-digest` skill; `session-status` slimmed to single-ticket; the
multi-ticket fixture lint renamed to `test-digest-fixtures.sh` and wired into CI alongside
the standup-buckets tests.

## [v0.6.0] — 2026-06-05 · Day-bucketed standup + clickable cross-ticket keys

Two refinements to `/status` and `/handoff`: the `--standup` lens now reads like a real
standup (grouped by day, past-first), and `/handoff` writes cross-ticket references as
clickable links instead of bare keys.

### Added

- **Day-bucketed `--standup`.** `/bitacora:status --standup` groups what moved into a past
  bucket then `Today`, **past-first**. The past header is data-driven and weekend-aware:
  `Yesterday` (the immediate prior day), a weekday name (e.g. `Friday`) when the prior worked
  day isn't yesterday, or `Earlier` for a wide `--since Nd` window. The lens now reads
  **every** in-window `[CTX]` per ticket (not just the latest), so a ticket touched on both
  the past day and today appears in both buckets with each day's `Did`/`Next`. Scoped to
  `--standup`; every other lens stays latest-`[CTX]`-authoritative.
  ([#102](https://github.com/fr1j0/bitacora/pull/102))
  - New pure-arithmetic `standup-buckets.sh` helper (UTC epoch → day index + weekday name),
    unit-tested on Linux and macOS; the committed `--standup` example and the multi-ticket
    fixture lint were updated to the two-bucket render.
- **Clickable cross-ticket keys in `[CTX]`.** When `/bitacora:handoff` drafts a `[CTX]`, any
  *other* ticket key it writes — in `Dependencies:`, a `Related:` line (siblings / parent
  initiative / epic), or inline — is now emitted as a compact reference link
  `[KEY](https://<site>/browse/KEY)` instead of a bare key, so the references click through in
  the rendered comment (applying the `jira-comment-format` compact-references convention).
  **Rendering only** — it creates no native Jira issue link and never touches the
  `parent`/epic field, staying inside the status-not-authoring scope.
  ([#103](https://github.com/fr1j0/bitacora/pull/103))

## [v0.5.1] — 2026-06-03 · Staleness signal

Read-side companion to v0.5.0's write-side guard: `/resume` and `/status` now flag when a
ticket's latest `[CTX]` has fallen **behind the ticket's own activity**, so you don't trust
a status the ticket has already moved past.

### Added

- **Staleness signal.** A ticket's latest `[CTX]` is **behind** when
  `ticket.updated − latest_[CTX].created > staleness_grace` (default **2d**) — i.e. the ticket
  got a status change / comment / activity *after* your last recorded context. Reported as
  `behind Nd`. This is **drift**, distinct from `/next`'s inactivity-`stale` (untouched for
  `next.stale_days`); it never fires when there is no `[CTX]` or when `updated ≤ created`.
  ([#96](https://github.com/fr1j0/bitacora/issues/96), [#97](https://github.com/fr1j0/bitacora/pull/97))
  - **`/bitacora:resume`** prepends a `⚠ This context may be behind …` banner under the
    header before rehydrating.
  - **`/bitacora:status`** adds a `Freshness: behind Nd` line (single-ticket) and a
    `· ⚠ behind Nd` marker on each stale per-ticket index entry (multi-ticket), composing with
    every `--for-*` / `--blocked` / `--standup` lens without changing their selection.
- **`staleness_grace` config key** (default `2d`; accepts `<N>h` / `<N>d`), top-level in the
  `[CTX]` format Configuration block since it is shared by `/resume` and `/status`.
- **Tests.** A pure-arithmetic `staleness-check.sh` helper (UTC epoch seconds) with an 11-case
  fixture suite wired into CI on Linux and macOS.

Read-only and advisory throughout — the signal never blocks a briefing or a summary.
Deferred by design: `/next` (it already carries an opposite inactivity-`stale`) and the
statusLine (it makes no synchronous network call).

## [v0.5.0] — 2026-06-03 · Collision detection on `/handoff`

Cashes in the write side of the shared-memory thesis: `/bitacora:handoff` now warns before
it buries a teammate's recent `[CTX]`, instead of writing blind. Stateless and author-based —
no new local state, and it never fires when you're the only one writing `[CTX]`.

### Added

- **Collision detection on `/bitacora:handoff`.** Before drafting, the (previously optional)
  continuity-read is now performed and also checks for a **collision**: when a ticket's
  most-recent `[CTX]` is authored by **someone other than you** (`accountId` resolved via
  `atlassianUserInfo`), is **newer than your own last `[CTX]`** there (or you have none — a
  takeover), and falls within **`collision_window`** (default **48h**), the confirm gate flags
  the ticket `⚠ collision` with the teammate's author, age, and a `Status`/`Next` excerpt, and
  offers three per-ticket actions:
  - **merge** — re-draft your `[CTX]` threading their `Status`/`Next` forward so their context
    is carried, not buried (re-shown before writing);
  - **proceed** — write your draft as-is;
  - **skip** — don't write that ticket.

  Warn-only — a collision never blocks the gate or the other tickets. Lenient throughout: MCP
  absent, read failure, unresolved identity, or no prior `[CTX]` → the check is skipped
  silently and the handoff proceeds. ([#93](https://github.com/fr1j0/bitacora/issues/93),
  [#94](https://github.com/fr1j0/bitacora/pull/94))
- **`collision_window` config key** (default `48h`; accepts `<N>h` / `<N>d`) in the handoff
  Configuration block — same override files as the other handoff keys.
- **Tests.** A pure-arithmetic `collision-check.sh` decision helper (UTC epoch seconds, no
  GNU/BSD `date` divergence) with a 12-case fixture suite wired into CI on Linux and macOS.
  The comment-extraction plumbing was verified live against real Jira data; the gate render is
  covered by a documented **dry-run** convention in `MANUAL-ACCEPTANCE.md` (ask the agent to
  simulate a teammate collision — it renders the gate and writes nothing).

Read paths and the single-user experience are unchanged.

## [v0.4.1] — 2026-06-03 · Ticket-key links are Slack-only

### Changed

- **Ticket-key links now appear only in `--copy-as-slack` output.** Printed `/bitacora:status`
  renders (digest, `--blocked`, `--standup`, epic rollup, every `--for-*` lens) show **bare**
  ticket keys again — the inline markdown links added in v0.4.0 were visual noise in a dense
  terminal glance. When you copy for Slack, each per-ticket index entry's key still renders as a
  `<https://<site>/browse/KEY|KEY>` link; inline / tail keys stay bare in both.
  ([#90](https://github.com/fr1j0/bitacora/issues/90))

## [v0.4.0] — 2026-06-02 · Multi-ticket `/status` — cross-ticket reads

Cashes in the read side of the shared-memory thesis: `/bitacora:status` now reads across an
**arbitrary multi-ticket scope**, not just one ticket or an epic's children. No new command or
alias — fully backward-compatible: `/status KEY` and `/status EPIC` are unchanged, and
multi-ticket mode activates only on a scope flag or 2+ keys.

### Added

- **Multi-ticket scope selectors for `/bitacora:status`** — `--mine`, `--sprint`,
  `--jql "<JQL>"`, or two-or-more ticket keys resolve (via JQL) to a set that is strict-read
  for each ticket's latest `[CTX]`, with honest coverage buckets (reporting / no-`[CTX]` /
  malformed / unreadable) and a capped fan-out (`status.multi_fanout_cap`, default 25) that
  discloses `showing N of M`. ([#83](https://github.com/fr1j0/bitacora/issues/83), [#84](https://github.com/fr1j0/bitacora/pull/84))
- **Two query lenses**, composing with the existing `--for-*` audience lenses:
  - `--blocked` — only tickets carrying `Blockers:`/`Dependencies:`, most-stale-first, with a
    `Clear: X of Y` tail.
  - `--standup [--since 1d|2d|last-working-day]` — what moved inside the window vs. a
    `No movement:` tail, backed by a deterministic, pure-arithmetic `since-window.sh` helper
    (UTC, no GNU/BSD `date` divergence).

  With no query lens, a multi-ticket scope renders the default **cross-ticket digest** — the
  epic-rollup renderer (health · confidence · risk concentration · dependency graph · cost)
  over an arbitrary set. The epic path keeps the term "portfolio"; the multi-ticket default is
  the "cross-ticket digest" (a deliberate split).
- **Ticket keys render as links.** In the multi-ticket / aggregate renders, each per-ticket
  index entry (`By ticket:` / `By child:` / `--blocked` / `--standup` `Moved:`) leads with a
  clickable `[KEY](https://<site>/browse/KEY)` link (Slack: `<url|KEY>`); inline mentions stay
  bare. ([#88](https://github.com/fr1j0/bitacora/pull/88))
- **Tests.** `since-window.sh` has a 13-case suite; a new CI-wired fixture-contract lint
  (`scripts/test-multi-status-fixtures.sh`) locks the multi-ticket example renders to the
  documented rules. The live-render layer stays under `MANUAL-ACCEPTANCE.md` (M1–M8).

Read-only throughout; strict `[CTX]` only. Phase B (`--debt`/`--risk`/`--deps`, `--board`,
saved-scope config) is tracked in [#85](https://github.com/fr1j0/bitacora/issues/85).

## [v0.3.3] — 2026-06-01 · Archive snapshot preserved verbatim

### Fixed

- `/bitacora:improve`'s `[ARCHIVE]` pre-improve snapshot now wraps the verbatim description in a
  **fenced code block** instead of a Markdown blockquote. Ticket descriptions are themselves
  Markdown, so the Markdown-to-ADF conversion dropped block-level constructs nested in the
  blockquote — clipping the snapshot after the first heading and defeating its rollback purpose.
  A fenced block preserves arbitrary content verbatim; the four-backtick widen rule is documented
  for the case where the source description contains its own fence. (#80, closes #79)

## [v0.3.2] — 2026-06-01 · Improve headings: h3

### Fixed

- `/bitacora:improve` section headings are now **`###` (h3)**, matching Jira's native AI
  "improve description" output (verified against the real rendered ProseMirror — every section
  is `heading-3`). v0.3.1 emitted `##` (h2). Skill §6 templates and all four golden examples
  updated; no other behavior change.

## [v0.3.1] — 2026-06-01 · Improve structure matches Jira's AI

### Changed

- **`/bitacora:improve` rewrites now mirror Jira's native AI "improve description" output.**
  Sections render as Markdown `##` headings (Stories: `User story` · `Context` ·
  `Acceptance criteria` · `Assumptions` · `Other information`) instead of bold-label lines, with
  bulleted lists throughout and **inline-code on every technical token** — endpoint URIs, RPC /
  service / method names, proto/field names, `package@version`, file paths, and identifiers — so the
  rewritten ticket is scannable. Bitácora's distinctive `Assumptions` section is kept. The
  `[ARCHIVE]` snapshot / accept-gate / no-invention discipline is unchanged.

## [v0.3.0] — 2026-06-01 · CTX enrichment

Makes the `[CTX]` record role-aware for a diverse org — frontend, backend, data science,
MLOps, AI staff, devops, infra, product, tech leads, and leadership — **without growing the
interface**. The net surface change across the whole cycle is two new flags on `/status`;
everything else is automatic. Fully backward-compatible: a minimal `[CTX]` (header + `Status:`
+ `Next:`) still validates, the validator's rules are unchanged, and the single-ticket
`/status` path is untouched.

### Added

- **Optional `[CTX]` enrichment vocabulary.** Beyond `Done`/`Decisions`/`Blockers`, a `[CTX]`
  can now carry `Artifacts:` (typed links), `Deploy/Ops:` (env · flag · rollback · watch-list ·
  infra $), `Model/Eval:` (model/prompt version · eval delta · inference $ · model rollback),
  `Dependencies:`, and `Risk:` — plus an `Impact:` surface line, an optional `Status:`
  `(confidence: …)` cue, and inline `Decisions:` tags (`[precedent]`/`[debt]`/`[blast-radius]`).
  `/handoff` populates these automatically from what the session actually did (work-type
  detection), from real evidence only. None affect compliance. ([#73](https://github.com/fr1j0/bitacora/pull/73))
- **Two new `/status` audience lenses** — `--for-ops` (deploy/operational) and `--for-exec`
  (business/risk/cost) — joining `--for-self`/`--for-eng`/`--for-pm`. A documented role→lens
  table maps 14 roles onto the 5 lenses; each lens routes the enrichment sections it cares about
  and strips what it doesn't (`pm`/`exec` drop internal references, keep the ticket link).
  ([#74](https://github.com/fr1j0/bitacora/pull/74))
- **Epic roll-up in `/status`.** Point `/status` at an Epic and it transparently fans out across
  the children, strict-reads each one's latest `[CTX]`, and renders a portfolio aggregate —
  health, confidence distribution, risk concentration, intra-epic dependency graph, and an
  approximate cost roll-up — in the chosen lens (epic default: `exec`). No new command; a
  story/bug still renders as a single ticket. ([#75](https://github.com/fr1j0/bitacora/pull/75))

## [v0.2.1] — 2026-05-29 · Alpha-ready

The first cut intended for an internal alpha audience. Validated end-to-end on a clean Claude Code profile.

### Behavior

- `/improve` no longer runs a pre-flight clarifying-questions round. It now produces a confident, opinionated rewrite in one pass and surfaces non-obvious choices as a new **Assumptions** section. Accept-or-cancel is the only user gate. ([#61](https://github.com/fr1j0/bitacora/pull/61))
- `[ARCHIVE]` snapshot header no longer carries a hand-typed timestamp — the Jira `created` metadata is authoritative, matching the rule the `[CTX]` format already enforced. ([#62](https://github.com/fr1j0/bitacora/pull/62))
- Identifier-backtick rule in the `[CTX]` format now explicitly names slash commands (`/bitacora:improve`), so command mentions render as inline `code` instead of bare prose. ([#63](https://github.com/fr1j0/bitacora/pull/63))

### Fixes

- **Handoff guardrail hook resolves correctly on installed plugins.** `precompact-handoff-check.sh` was sourcing `$DIR/handoff-pending.sh`, but the helper lives in `plugins/bitacora/statusline/`. The guard had been silently failing-open on every prompt since `v0.2.0`. The test stager was also corrected to mirror the production two-dir layout so future path drift fails CI rather than being masked. ([#60](https://github.com/fr1j0/bitacora/pull/60))
- Guardrail hook now prints `bitacora: jq not on PATH; handoff guardrail disabled` to stderr when `jq` is unavailable, instead of disabling silently. Fail-open behavior unchanged. ([#65](https://github.com/fr1j0/bitacora/pull/65))

### Docs

- **Installation section rewritten** with the verified direct-from-repo install path (`/plugin marketplace add fr1j0/bitacora` → `/plugin install bitacora@bitacora` → `/reload-plugins` → `/bitacora:help` to verify). Each step in its own code fence to prevent the paste-both-and-submit failure. ([#65](https://github.com/fr1j0/bitacora/pull/65), [#66](https://github.com/fr1j0/bitacora/pull/66))
- Auth-restart troubleshooting note added for the Claude Code quirk where in-session `/login` doesn't refresh the running process's auth state. ([#67](https://github.com/fr1j0/bitacora/pull/67))
- StatusLine and guardrail-hook opt-in instructions now use `jq`-in-place merges rather than heredoc clobbering — fixes a real risk where a colleague following the instructions verbatim could silently destroy their plugin install. ([#68](https://github.com/fr1j0/bitacora/pull/68))
- New top-level [`USAGE.md`](USAGE.md) with usage conventions for teams whose work passes through formal review or audit: `/improve` on formally controlled requirement tickets, `/status` as recall not source of truth, the load-bearing `Decisions:` line. ([#65](https://github.com/fr1j0/bitacora/pull/65))
- Project-key-pattern caveat added — the guardrail hook hardcodes the default uppercase pattern (`[A-Z][A-Z0-9]+-[0-9]+`) and does not yet read `.bitacora.yml` overrides. Tracked for a future enhancement. ([#65](https://github.com/fr1j0/bitacora/pull/65))
- Both READMEs' "Phase 1 shipped" intro lists now include every command. ([#69](https://github.com/fr1j0/bitacora/pull/69))

### Known limitations

- `/plugin install bitacora@bitacora` always installs from `main`. Pinning to a specific revision currently requires a fork. Versioned-tag install is on the roadmap once Claude Code's marketplace supports it.
- Atlassian Rovo MCP auth is account-scoped (lives outside `~/.claude/`). Revoking access in `claude.ai → Settings` affects every session for that account, not the testing profile alone.
- See [USAGE.md](USAGE.md) for usage conventions that aren't enforced by the plugin.

## [v0.2.0] — 2026-05-28

Initial public alpha. Phase 1 command surface — `/bitacora:handoff`, `/bitacora:resume`, `/bitacora:status`, `/bitacora:next`, `/bitacora:improve`, `/bitacora:help` — plus the opt-in statusLine context meter, the `/clear` handoff guardrail hook, and the `[CTX]` Jira-comment-format discipline.

[v0.2.1]: https://github.com/fr1j0/bitacora/releases/tag/v0.2.1
[v0.2.0]: https://github.com/fr1j0/bitacora/releases/tag/v0.2.0
