# Opfor

Opfor pulls a Sleeper fantasy football league into a local database and — the eventual
goal — predicts how each team in that league will bid on the waiver wire with their FAAB
budget.

Data comes from the public, read-only [Sleeper API](https://docs.sleeper.com/). No
authentication is required; everything is keyed off a Sleeper username.

## Status

Scaffolding: syncing leagues, teams, rosters, players and computing the free-agent pool.
The bid predictions themselves are not built yet.

## Getting started

```sh
bundle install
bin/rails db:prepare
bin/rails server
```

Then visit http://localhost:3000 and enter a Sleeper username.

## Layout

- `lib/sleeper/` — HTTP client for the Sleeper API, one method per endpoint.
- `app/models/` — `League`, `Team`, `Roster`, `Player`, and the join between them.
- `app/services/` — sync services that map API payloads onto local records.
