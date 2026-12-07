# Dungeon boss bar

Inside a supported five-player dungeon, a top-centered strip shows its encounter
roster before the first pull. The strip has no rectangular background or border. Compact 34px circular portraits use native creature display IDs
and Blizzard portrait masks/borders. Defeated portraits become desaturated and dim
with a prominent white skull, red cross badge and red rim; an active encounter gets a warmer border. Hover shows the
localized name, dungeon, encounter number, status, and creature level/type when
available from observed units.

The bar is independent of the world map, QuestsStarts, QuestieDB and
Spoken. It wraps into centered rows on narrower displays. It defaults on.

- `/fql bosses preview`: toggle an illustrative four-boss preview outside dungeons.
- `/fql bosses off` and `/fql bosses on`: hide/show the bar.

Preview state is separate from the character's completion records. It illustrates
an alive, defeated and active boss without changing the saved run.

## Roster provenance and scope

`BossData.lua` contains 240 encounter entries for 28 Classic and Forever dungeon instances. These are encounter/name/model facts, not quest data or
an extra quest database. Paired/group encounters can share completion IDs; the
roster is the client's encounter list, not every rare or named hostile NPC.

The facts were normalized with `tools/export-boss-data.lua` from the locally
installed Spoken Bosses 3.13.2 `Data/Bosses.lua` and `Data/Creatures.lua` exports.
Their headers identify Forever client 1.60.1.70959 / client-table exports from
wago.tools, with creature/model associations also coming from the Forever repack
world database. No Spoken runtime, stories, audio, artwork or dependency is copied.
Names and the game artwork belong to Blizzard; the portrait images are rendered
by the game rather than bundled. Original source SHA-256 values:

```
Bosses.lua     36962f84753eb0ad669498d5ce143dcaf5a7b47709b01aa87578d76b18d0d851
Creatures.lua  05722961193cc5f16c6355a626e9db8f82ab557f345c4fc79e64e4e7eee8374c
```

The export has model IDs for 202 entries. The remaining 38 use a neutral placeholder
until a matching live unit supplies its portrait, or native LFG metadata supplies
art. A captured live texture stays on the bar for that run; it is not saved as an
image. Placeholder tooltips explain when the portrait will appear. Some records
use an encounter representative (for example a grouped or variable fight), not a
portrait for each possible participating NPC. Exact original table/model matching
has not been verified in game for all 240 entries.

## Tracking and run identity

- `BOSS_KILL` confirms completion by encounter ID. `ENCOUNTER_END` only confirms
  when success is 1; success 0 never marks a kill. Some Forever fights send success
  0 followed by `BOSS_KILL`, so both events are handled independently.
- `ENCOUNTER_START` changes the active border but does not change completion.
- Readable unit death flags/corpses provide a fallback for ordinary boss deaths. Restricted GUIDs, names, death flags and tooltip values are ignored; no secret values are parsed, compared or saved.
  Trash, pets and deaths from another instance map are ignored.
- The current LFG party's encounter API can contribute positive native completion.
  Similar-name dungeon wings and old cached queue entries cannot contribute kills.
  Native false flags never erase an observed kill.
- `ForeverQoLBossState` is character-specific. Instance-creature GUID server,
  map and copy components plus difficulty identify a run. Re-entry to the same
  copy restores its records; a fresh copy clears completion. Reload/login restores
  provisionally until the first visible creature verifies the copy. Kills observed
  before that verification are retained separately from old cached kills.
- History is limited to eight copies with a six-hour restore window. This is run
  progress, not an account-wide or lifetime boss-kill record.

Joining a partially cleared ordinary party without native LFG progress cannot
reconstruct unseen earlier kills. Until confirmed, the tooltip says **Not recorded
defeated**, rather than claiming that a boss is alive. Seeing its corpse updates
the result. This limitation also applies if the addon was absent for the kill.

The implementation adds no OnUpdate polling, secure actions, unit-frame mutation
or native-frame reparenting. The restricted combat-log event is never registered, unregistered or read. Unit/encounter listeners are registered only in supported
dungeons; refresh bursts are coalesced. The bar uses its own tooltip.

## Verification

`tests/boss-bar.lua` checks roster coverage, localization, shared encounters, failed
pulls, confirmed kills, corpse/name fallback, unrelated GUIDs, fresh copies,
re-entry, reloads, expiry/history bounds and native-progress scoping. UI doubles
reject restricted combat-log registration/unregistration and secret unit inputs, and exercise events, muted portraits, skulls, hover, preview isolation, toggles, layout
wrapping, and unregistering combat work outside instances. These checks do not
validate the live portrait renderer, atlas appearance, actual event payloads, or
placement against other addons.

After deploying, `/reload`, confirm the printed build with `/fql`, and use
`/fql bosses preview` outside a dungeon. In a dungeon verify a wipe, a real kill,
reload, leaving/re-entering the same copy, and a fresh reset. Test a long roster at
the actual UI scale. `/fql errors` should remain empty; no protected actions are
required by this bar.
