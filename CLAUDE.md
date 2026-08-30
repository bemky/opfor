# CLAUDE.md

Notes for working on Opfor. Read the README first for what the app does; this is the
stuff that is not obvious from the code and that cost time to learn.

## What this app is

A local Rails 8 app that pulls a Sleeper fantasy football league in and predicts each
team's FAAB waiver bids with an LLM. Built against one specific **guillotine** league
(no matchups; lowest scorer each week is eliminated and their roster hits waivers).
Single user, single machine, SQLite. Nothing is deployed.

## Setup gotchas

**Restart the server after a migration or a credentials change.** This bit twice in one
day and cost real debugging time both times. Rails decrypts credentials once at boot and
caches column info per process, so a long-running Puma serves stale secrets and a stale
schema. `bin/rails runner` always spawns fresh and therefore always looks fine — so a
check that passes in a runner and fails in the browser is this, until proven otherwise.

**Gems install to `vendor/bundle`.** The system gem directory is not writable here.

**Server:** `bin/rails server -p 4000 -b 0.0.0.0 -d`, stop with
`kill $(cat tmp/pids/server.pid)`. The `-b` is needed to reach it as `steambox.local`;
`config.hosts << /.*\.local/` in development.rb is what allows the mDNS name.

## Sleeper API

Four surfaces, three undocumented. Each has its own client class deliberately — an
upstream break should be contained to one file.

- `Sleeper::Client` — `api.sleeper.app/v1`, the documented one.
- `Sleeper::Projections` — `api.sleeper.app`, no `/v1`. Projections and stats.
- `Sleeper::Research` — `api.sleeper.com`. Roster % / start %.
- `Sleeper::Graph` — `sleeper.app/graphql`. Per-league player state.

Things learned the hard way, all of which have tests pinning them:

- **Unknown query params are silently ignored**, not rejected. You cannot tell "accepted"
  from "ignored" by status code — compare response *values*.
- **`league_type` only matters for type 2** (dynasty). Everything else returns the same
  cohort. It is the league's own `settings["type"]`, passed through as the app passes it.
- **Sleeper returns failed waiver claims**, not just winning ones. The losing bids are the
  more valuable half — they say what it took to win.
- **Mixed time units inside one settings blob**: `waiver_clears_at` and `last_added` are
  Unix *seconds*, `last_substituted_as_starter` is *milliseconds*. One converter for both
  puts a timestamp in the year 5138.
- **`waiver_clears_at` lingers** after a player is picked up, so "on waivers" means
  unrostered *and* still clearing.
- **Projection coverage thins out** for future weeks — week 1 has ~750 RBs with points,
  week 10 has ~110. Rest-of-season sums the weekly rows and falls back to prorating the
  season row, flagged as an estimate.
- **`adp_dd_ppr` uses 1000.0 as an "undrafted" sentinel** (and 999.0 for K/DEF).
- **Bye weeks come from `game_id`, not `opponent`.** A team that is off still gets a
  projection row for every player, so absence proves nothing. `opponent` is filled in only
  for players Sleeper actually projects — Mahomes has one, his backups do not — while
  `game_id` is on every row for a team that plays and null on all of them when it is off.
  Read it as a majority, not an absolute: a player who joins a team mid-season carries his
  old team's `game_id` in earlier weeks. `PlayerProjection.bye_weeks` does this.
- There is **no ownership endpoint on GraphQL** and no league-scored projection endpoint
  anywhere. Both were checked exhaustively; do not re-litigate.

## Conventions

- **No new gems** unless there is no reasonable alternative. Pagination, the HTTP clients
  and the model adapters are all hand-rolled for this reason.
- **Every external client is injectable** and has a stub in `test/support/`. The test
  suite makes no network calls. Keep it that way.
- **Fixtures come from real payloads.** `test/models/league_scoring_test.rb` carries a
  real projection row and a real league's 46 scoring rules; that test is the tripwire for
  Sleeper renaming a stat key. Don't "simplify" it into invented data.
- **Syncs are idempotent.** Sleeper ids are the natural keys; find-or-create and overwrite
  mutable columns. Re-running anything twice must be a no-op.
- Commits are one logical change with a body explaining *why*, not what.

## Model calls

`Waivers.client` is the adapter; `Waivers.client=` swaps it. Both `Gemini::Client` and
`Claude::Cli` implement `#complete(prompt:, system:, schema:)`.

- **Never trust the model's output.** `Waivers::Predictor#validate` is the guard: unknown
  players, players not on waivers, bids past budget, duplicate priorities, drops the team
  does not own, non-ISO dates. Add to it rather than trusting new fields.
- **`Date.parse` is too lenient** — it turns `"next Tuesday"` into a real date. Use
  `Date.iso8601`.
- **Job arguments must serialise.** The client cannot be a job argument; inject via
  `Waivers.client=` or call `PredictTeamWaiverClaimsJob.predict` directly.
- **Gemini returns tokens, not cost.** An unpriced model must report "cost unknown", never
  `$0.00` — unknown is not free.
- Prompts are stored verbatim on `WaiverPredictionTeam` **before** the call, so a failed
  prediction still leaves behind what it was asked.

## Things to be careful about

- **Player scopes that join signals** (`with_trend`, `with_league_projection`,
  `with_ownership`, `with_league_availability`) each append their own `select`. Chain them
  from something that selects `players.*` first, or the base row goes missing.
- **The board must only read a finished run.** A half-written or in-flight run is never
  the current picture.
- **History fed to the model stops strictly before the week being predicted.** Including
  the current week's actual claims would hand over the answer.
- **`League#guillotine?` infers from `settings["type"] == 3`.** Sleeper documents 0, 1
  and 2 only. That inference drives the entire objective handed to the model and wants
  confirming against another type 3 league.

## Current state

Working: the whole sync, the free-agent board, per-team prediction with Gemini, actual
claims and scoring.

Known open threads:

- `gemini-3.5-flash-lite` has no price entry, so runs report tokens and "cost unknown".
- The first full Gemini run had 17 of 18 teams bid nothing. Unclear whether that is the
  hoarding-heavy prompt overcorrecting, the small model, or a correct read of a week where
  nobody has been chopped yet. Compare against a larger model before tuning the prompt.
- Rival context carries budgets, spending and bye pressure, but no other roster
  weaknesses, so the model still cannot see *who else needs this position* outside a
  bye week.
- Jobs run on the async adapter and are lost on restart; `WaiverPredictionRun::STALE_AFTER`
  exists to recover from that. Solid Queue if this ever needs to be reliable.
