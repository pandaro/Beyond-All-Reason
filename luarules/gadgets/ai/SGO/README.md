# SGO (Shard Grid Overview)

SGO is an experimental AI for Beyond All Reason, written in Lua on the [Shard](../shard_runtime) framework. It looks at the map as a grid of cells, keeps what it knows in layers on that grid, decides with utility scores and gives engine orders to its units.

- It is registered in `luaai.lua` as `SGO`; its entry point is `luarules/gadgets/ai/SGO/boot.lua`.
- To play against it, add the AI `SGO` to a team in the lobby. In a start script: `[AI0] { ShortName=SGO; Team=0; Host=0; Name=SGO; }`.
- At most 4 teams of one AI type run in a game: the ones with the lowest team IDs (`shard_runtime/loader/admission.lua`).
- One client for each ally team runs its AIs (the host).

## Contents

1. [Folder and names](#folder-and-names)
2. [The three groups](#the-three-groups)
3. [The path of a decision](#the-path-of-a-decision)
4. [Terrain and grids](#terrain-and-grids)
5. [Debugging](#debugging)
6. [Conventions](#conventions)
7. [Tests](#tests)
8. [Appendix: unit classes](#appendix-unit-classes)

## Folder and names

The suffix of a module says its scope, the suffix `B` marks a behaviour.

| Suffix | Scope (`Scope()`) | How many | Example |
| --- | --- | --- | --- |
| `GM` | `global` | one for each host, once a game | `MapGM`, `map_gm.lua` |
| `AM` | `ally` | one for each ally team with an SGO, on its host | `EnemyAM`, `enemy_am.lua` |
| `TM` | `team` | one for each team of SGO | `TacticTM`, `tactic_tm.lua` |
| `B` | behaviour | one for each unit | `BuildersB`, `builders_b.lua` |

Dependencies go upwards only: team modules read ally and global ones, ally modules read global ones. Only the owner writes its data.

`modules.lua` lists the modules in the order of their `Init`. The modules in `SGO.MScheduler` (`ai.lua`) run in turns, one a frame.

## The three groups

### What the AI knows

| Module | Scope | What it holds |
| --- | --- | --- |
| `GridGM` | global | the grid of 256 elmo cells and its primitives: layers, flood fill, spread, distances |
| `ArmyGM` | global | what every unit is: movement, weapons, economy, category, threat |
| `MapGM` | global | heights, mobility networks, metal and geo spots, room to build |
| `BuildGM` | global | where the terrain lets every building stand, by the engine's rule |
| `PlacesGM` | global | where a building of a role may stand in a cell |
| `LotsGM` | global | the purpose of every unit a lab makes (builder, rez, scout, army) |
| `PathGM` | global | shortest paths on the cells |
| `ZonesGM` | global | zones (open spaces), chokes between them, coasts |
| `EnemyAM` | ally | the enemies, from the sight and radar events |
| `AlliesAM` | ally | the units of the ally team, AIs and humans |
| `ThreatAM` | ally | where the enemies shoot, in metal, by layer |
| `DamageAM` | ally | where our units are hit |
| `ScoutedAM` | ally | when every cell was last seen |
| `CoverAM` | ally | what our turrets cover |
| `BlobsAM` | ally | the enemies in lumps |
| `EcoAM` | ally | the regions to build on, the economy nuclei of the teams, the zones of metal |
| `ControlAM` | ally | territory, the points that count, the front |
| `StaticAM` | ally | where the defence has holes: traffic, entries, cheapest paths to what we have |

Support files: `players.lua` is the base class of `EnemyAM` and `AlliesAM` (a card for each team and a list of events). `army_exceptions.lua` fixes unit data that `ArmyGM` reads wrong. `toolbox.lua` holds helpers with no state. `eco_lists.lua` holds the layouts of the economy used by `EcoAM`.

### What it decides

| Module | Scope | What it decides |
| --- | --- | --- |
| `StrategyAM` | ally | the roles of the teams, their lanes, orders, reactions, big projects |
| `TacticTM` | team | what the team builds, what the labs make, what the army does |
| `CompositionTM` | team | which unit a lab makes, and how many; which tower |
| `StaticTM` | team | where the towers go |
| `BuildingsTM` | team | which cells are opened, which place a building takes |
| `EconomyTM` | team | not a decision: how the economy goes, and which energy to make |

Support files: `strategy_lanes.lua` and `strategy_reactions.lua` (for `StrategyAM`); `tactic_roles.lua`, `tactic_labs.lua`, `tactic_zones.lua`, `tactic_t2.lua` and `tactic_orders.lua` (methods of `TacticTM`); `openings.lua` (the openings, as data).

### What it does

| Module | What it does |
| --- | --- |
| `BuildersTM` | gives each builder its job |
| `BuildersB` | behaviour of commanders and builders |
| `LabsTM` | orders the batches of the labs |
| `LabsB` | behaviour of a lab |
| `NanosB` | behaviour of a nano turret: it patrols, so it helps, repairs and reclaims |
| `MilitaryTM` | squads of the army by movement type, their missions (`military_attack.lua`, `military_defense.lua`, `military_scout.lua`), how they move (`military_move.lua`), split and support (`military_squads.lua`) and the wounded (`military_repair.lua`) |
| `MilitaryB` | behaviour of a unit that fights |

Support files: `behaviours.lua` (which behaviours each unit gets), `behaviourfactory.lua`, `faction_lists.lua` (the buildings of each side). `UnitHandler` comes from the framework.

`DebugGM` is a tool, in none of the three groups.

## The path of a decision

1. **Engine events** reach the modules. `EnemyAM` and `AlliesAM`, through `players.lua`, keep a card for each team and add an event for each new thing: `tier`, `class`, `lab`, `eco`, `bigProject`, `energyTier`, `unknownHit`, `ecoCluster`; `DamageAM` adds `bigDamage`.
2. **`StrategyAM`** (ally) acts at events only.
   - Every team of SGO has the flags `front`, `air`, `eco`, `water`, `generalist`. They add up to 100 and are its share of metal, energy and buildpower.
   - A lane is the line a team holds, orthogonal to the line to the enemy it faces. It comes from the start positions and the symmetry of the map.
   - Roles: the team closest to the enemy with a lane of its own takes `front` (land) or `water` (sea). The others take `eco`, then `air`, then the kind of their lane. A team alone is `generalist`.
   - The reactions (`strategy_reactions.lua`) are a table of rows. They move the flags while a state holds, or give an order with a level: `urgent`, `high`, `normal`, `hold`.
   - Big projects: one at a time for the alliance.
   - Humans and other AIs are seen, not commanded.
3. **`TacticTM`** (team) is a utility AI. Each option has considerations: a datum through a curve from 0 to 1. The score is their product by the weight of the option; a consideration at 0 is a veto.
   - Options: buildings (`mex`, `energy`, `lab`, `defence`, `fusion`...), batches (`batch:builder`, `batch:army`, `batch:scout`) and missions of the army (`military:attack`, `military:defense`), that the mission files add.
   - The flags mix the profiles of the roles (`TacticTM.PROFILES`): weights and shares of eco, defence and army.
   - A role with a flag of 30 or more has a lab of its own (`front`, `air`, `water`); under that, towers of the role.
   - The opening (`openings.lua`) is played on events, then the utility decides alone.
   - Level 2 (`tactic_t2.lua`): one advanced lab, an advanced builder, then the advanced nuclei.
   - Expansion (`tactic_zones.lua`): first the spots of our zones, then the best zone next to ours.
   - Orders of `StrategyAM` are strong options (`tactic_orders.lua`). An urgent order stops other spending until its building is started and funded.
4. **`EconomyTM`, `StaticTM`, `BuildingsTM`** give the facts and the places.
5. **Executors** do not decide. `BuildersTM` takes the first intent a builder can do. `LabsTM` picks its own and keeps it while it is not beaten by a margin. A squad of `MilitaryTM` forms at the rally point, takes a mission when its force is enough, and keeps its goal until the mission is over, it retreats, its orders time out, or the base needs it urgently.

All the numbers of the decisions are `TEMPORARY`: a first tuning, to be measured.

## Terrain and grids

- `MapGM` samples the ground of every cell and builds a **mobility network** for each movement type (`veh`, `bot`, `amp`, `spider`, `hov`, `shp`, `sub`, `air`). Two points in the same network are reachable.
- `MapGM` also keeps a finer grid (16 elmo squares) where the commander passes, with land and sea.
- `ZonesGM` reads that finer grid: zones all land or all sea, chokes between zones of the same kind, coasts between land and sea.
- `ControlAM` gives each cell a territory (ours, enemy, contested, neutral) from the armed turrets, and a state to metal groups, geos and chokes.
- `StaticAM` records where the armed enemies are often seen and the cheapest paths from there to what we have.

| Grid or list | Module | Scope | Content |
| --- | --- | --- | --- |
| `TERRAIN` | `MapGM` | global | heights, depth, passable part for each movement type |
| `NETWORKS` | `MapGM` | global | the connected network of each movement type |
| `RESOURCES`, `SPOT_GROUPS` | `MapGM` | global | metal and geo spots, groups of spots |
| `BUILDABLE`, `BUILDABLE_SUB` | `MapGM` | global | room for a large lab, on land and under water |
| zones, chokes | `ZonesGM` | global | see above |
| `ENEMY_STATIC`, `ENEMY_MOBILE` | `EnemyAM` | ally | enemy buildings and mobile enemies, in metal |
| ally cells | `AlliesAM` | ally | metal of the ally units, armed and unarmed, mobile and immobile |
| `THREAT_STATIC`, `THREAT_MOBILE` | `ThreatAM` | ally | metal that can hit each cell, by layer `G`, `A`, `S`, `W` |
| `COVER` | `CoverAM` | ally | the same, from our turrets |
| `DAMAGE` | `DamageAM` | ally | damage taken |
| `SCOUTED` | `ScoutedAM` | ally | last frame the cell was in line of sight |
| blobs | `BlobsAM` | ally | lumps of enemies |
| `REGIONS`, nuclei, `ZONES` | `EcoAM` | ally | where to build, nuclei of each team, zones of metal |
| territory, points | `ControlAM` | ally | see above |
| traffic, entries | `StaticAM` | ally | see above |

Layers: `G` surface, `A` air, `S` submerged. `W` is what floats.

## Debugging

### Drawings

`/luarules sgodebug` switches the drawings of the modules.

| Command | Effect |
| --- | --- |
| `sgodebug` | list the channels and their state |
| `sgodebug all on\|off` | everything |
| `sgodebug <1-9> on\|off` | one channel |
| `sgodebug <module> [<layer>] on\|off` | one module, or one of its layers |

The widget "Shard Help: Draw and timer" (`luaui/Widgets/shard_help_draw.lua`, disabled by default) shows one channel at a time: `c`, then `1` to `9`. Known limit: the widget has to be restarted to show the drawings.

| Channel | Modules (`DebugGM.CHANNELS`) |
| --- | --- |
| 1 | `mapgm` (layers `spots`, `buildable`, `buildablesub`, one for each movement type) |
| 2 | `controlam`, `zonesgm` |
| 3 | `enemyam`, `blobsam` |
| 4 | `threatam`, `damageam`, `staticam` |
| 5 | `scoutedam`, `coveram` |
| 6 | `alliesam`, `ecoam` |
| 7 | `buildingstm` |
| 8 | `statictm`, `strategyam`, `tactictm` |
| 9 | `militarytm` |

### Log lines

Always written (few):

- `[SGO t2]`: every step of level 2.
- `[SGO strategy]`: symmetry, lanes, flags, reactions, orders, dead teams.
- `[SGO tactic] ... order taken`: a builder takes an order.
- `[SGO idle]`: a builder, a lab or a nano with nothing to do.
- `[SGO lab]`: the choice of a lab kind, and a lab with nothing to ask.
- `[SGO reclaim]`: room made for a nano turret.
- `[SGO composition] ... none`: a lab with no unit to make for a purpose.
- `[SGO debug]`: the answers of `sgodebug`.

`[SGO event]`, one line for every event, is off. The mod option `sgo_event_lines = 1` in the `[MODOPTIONS]` of a start script turns it on.

Other lines are off: set `STATS` (`ZONE_STATS` in `tactic_zones.lua`) to `true` at the top of the file.

| Line | File |
| --- | --- |
| `[SGO builders]` | `builders_tm.lua` |
| `[SGO labs]` | `labs_tm.lua` |
| `[SGO tactic]`, `[SGO opening]` | `tactic_tm.lua` |
| `[SGO composition]` | `composition_tm.lua` |
| `[SGO economy]` | `economy_tm.lua` |
| `[SGO defence]` | `static_tm.lua` |
| `[SGO military]` | `military_tm.lua` |
| `[SGO zones]` | `zones_gm.lua`, `tactic_zones.lua` |
| `[SGO static]` | `static_am.lua` |

The framework writes its own lines (timers, memory, team stats): see `shard_runtime/loader/`.

## Conventions

- Events, not timers. A module acts when the engine or another module tells it something. What has to be looked at again and again goes in turns of the scheduler, a little at a time.
- Heavy work that depends on the map or on the unit data is done once, in `Init` (up to about 10 seconds).
- Parameters are local variables at the top of each file. The ones still to be tried in games are marked `TEMPORARY`.
- Types are written with EmmyLua annotations.
- No table allocations in code that runs every frame.

## Tests

The specs are in `spec/luarules/gadgets/ai/SGO/`; run them with `lx --lua-version 5.1 test` from the game folder. The tools that run test games live outside the repository.

## Appendix: unit classes

`ArmyGM` reads every unit from its definition once a game. A scavenger copy is classed as the unit it copies.

- **`mtype`**: `veh`, `bot`, `amp`, `spider`, `hov`, `shp`, `sub`, `air`. A building is `sub` if it needs water, else `veh`.
- **`LAYER`**, where the unit is: `G` surface, `A` air, `S` submerged, `X` surface on land and submerged in deep water.
- **`unitGroup`**: the `unitgroup` BAR gives the unit (`builder`, `weapon`, `aa`, `energy`, `metal`...), if any.
- **`techLevel`**: 1, 1.5, 2, 3 or 4.
- **`category`**, the first test that passes:
  - any unit: `object`, `commander`, `decoy`, `drone`;
  - then, for a building: `factory`, `mine`, `wall`, `nano`; economy `mex`, `geo`, `converter`, `wind`, `tidal`, `solar`, `fusion`, `estor`, `mstor`; strategic `nuke`, `antinuke`, `lrpc`, `tactical`, `juno`, `shield`; armed `turret`, `hive`;
  - then, for a mobile unit: builders `rez`, `con`, `engineer`, `spy`; support `antinuke`, `nuke`, `transport`, `crawler`, `carrier`; in the air `fighter`, `torpedoer`, `bomber`, `gunship`, `airscout`; on land and sea `antiair`, `sub`, `attack`;
  - at last, sensors: `targeting`, `intrusion`, `jammer`, `radar`, `sonar`; else `other`.
