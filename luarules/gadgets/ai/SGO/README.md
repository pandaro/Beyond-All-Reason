# SGO (Shard Grid Overview)

SGO is an experimental AI for Beyond All Reason, written in Lua on the [Shard](../shard_runtime) framework. It looks at the map as a grid of cells, keeps what it knows in layers on that grid, decides with utility scores and gives engine orders to its units.

- It is registered in `luaai.lua` as `SGO`; its entry point is `luarules/gadgets/ai/SGO/boot.lua`.
- To play against it, add the AI `SGO` to a team in the lobby. In a start script: `[AI0] { ShortName=SGO; Team=0; Host=0; Name=SGO; }`.
- At most 4 teams of one AI type run in a game: the ones with the lowest team IDs (`shard_runtime/loader/admission.lua`).
- One client for each ally team runs its AIs (the host).

## Contents

1. [Folder and names](#folder-and-names)
2. [The three roles](#the-three-roles)
3. [The pace](#the-pace)
4. [The register of the units](#the-register-of-the-units)
5. [The path of a decision](#the-path-of-a-decision)
6. [The army](#the-army)
7. [Terrain and grids](#terrain-and-grids)
8. [Debugging](#debugging)
9. [Conventions](#conventions)
10. [Tests](#tests)
11. [Appendix: unit classes](#appendix-unit-classes)

## Folder and names

The suffix of a module says its scope, the suffix `B` marks a behaviour.

| Suffix | Scope (`Scope()`) | How many | Example |
| --- | --- | --- | --- |
| `GM` | `global` | one for each host, once a game | `MapGM`, `map_gm.lua` |
| `AM` | `ally` | one for each ally team with an SGO, on its host | `EnemyAM`, `enemy_am.lua` |
| `TM` | `team` | one for each team of SGO | `TacticTM`, `tactic_tm.lua` |
| `B` | behaviour | one for each unit | `BuildersB`, `builders_b.lua` |

Dependencies go upwards only: team modules read ally and global ones, ally modules read global ones. Only the owner writes its data.

`modules.lua` lists the modules in the order of their `Init`. When a module runs is in [The pace](#the-pace).

## The three roles

Every module has a scope (its suffix) and one role:

- a **perceiver** reads the engine and other perceivers and keeps what is so. It calls no decider and no executor;
- a **decider** chooses. It calls perceivers, and the executor that does its choice. It reads the engine only through the perceivers;
- an **executor** does what a decider chose: it calls perceivers, gives the orders to the engine and reports the outcome to the decider.

| Module | Scope | Role | What it holds, decides or does |
| --- | --- | --- | --- |
| `GridGM` | global | perceiver | the grid of 256 elmo cells and its primitives: layers, flood fill, spread, distances |
| `ArmyGM` | global | perceiver | what every unit is: movement, weapons, economy, category, threat |
| `MapGM` | global | perceiver | heights, mobility networks, metal and geo spots, room to build |
| `BuildGM` | global | perceiver | where the terrain lets every building stand, by the engine's rule |
| `PlacesGM` | global | perceiver | where a building of a role may stand in a cell |
| `LotsGM` | global | perceiver | the purpose of every unit a lab makes (builder, rez, scout, army) |
| `PathGM` | global | perceiver | shortest paths on the cells, kept for each pair of cells while the costs are the same |
| `ZonesGM` | global | perceiver | zones (open spaces), chokes between them |
| `EnemyAM` | ally | perceiver | the enemies, from the sight and radar events; what the army reads of them (where, alive, the ones in sight once a frame, the antiair seen, the intruders published for each team) |
| `AlliesAM` | ally | perceiver | the register of the units of the ally team, AIs and humans: a card for each unit (below) |
| `ThreatAM` | ally | perceiver | where the enemies shoot, in metal, by layer; if our army that arrives first outweighs the enemies at a place (`Outweighs`) |
| `DamageAM` | ally | perceiver | where our units are hit |
| `ScoutedAM` | ally | perceiver | when every cell was last seen, and the part of the map not seen for a while |
| `CoverAM` | ally | perceiver | what our turrets cover |
| `BlobsAM` | ally | perceiver | the enemies in lumps, how much of a lump can reach a place in a time, and its speed |
| `ControlAM` | ally | perceiver | territory, the points that count; where a point is for a team of SGO; the lengths on foot from the starts of a side (`FootFrom`), once for the alliance |
| `StaticAM` | ally | perceiver | where the defence has holes: traffic, entries, cheapest paths to what we have |
| `EcoAM` | ally | perceiver | what the teams of the alliance share about the economy: the cells each team took (`Claim`, `Owner`, `LabCells`), the anchor of each team, the starts, who has a spot |
| `EconomyTM` | team | perceiver | how the economy of the team goes: now, history, trends |
| `BuildingsTM` | team | perceiver | the state of the places: the cells opened for a role, which places are free, promised or taken, the extractors on the spots; it answers questions ("the free places of this kind in this cell"), it does not choose |
| `ManagementTM` | team | decider | what the team does with its economy (order 89): extractors, energy (which, when), storages, converters, nano turrets (`Intents`), the order of the economy of level 2 (`T2EcoJobs`), the opening, the T1 lab and the old energy to reclaim; if the energy lets a radar be made (`RadarEconomy`); the economic part of the labs of level 2 and 3 and of a spare lab, that `TacticTM` decides |
| `TacticTM` | team | decider | whether, against whom, when and with how much force: the state of the army (line, push, back), the target of a push, its start and end, fight or go back, who may pass the line, which enemies are hunted; the labs (which, when) and what they make (`Pick`, `Intents`); to whom a builder is given. It gives no order to anybody |
| `CompositionTM` | team | decider | which unit a lab makes and how many, which builder |
| `StaticTM` | team | decider | the armed towers (order 91): whether to make one, which one and in what cell, for who builds and asks (a static, an expander, the builder of a push, the commander): the vote of the towers of the ground, one big at a time, the antiair towers (from the first plane, or lab of planes, of the enemy seen: in the base, and a range behind the line). It gives no order; the radars and the nano turrets of the front are not here |
| `PlacementTM` | team | decider | where: the metal spot, the place near what, the exact place in a cell (from the free places of `BuildingsTM`), the next radar |
| `MilitaryTM` | team | decider | the army: who goes and where it stands: the squads, the posts, the places on the line, on an arc, of the line that goes back, of who waits; who is called to a fight, who goes to which hunt; the wounded, the supports, the scouts, the air. It asks `TacticTM` the state and the target of the army and tells it what happens. It gives no order |
| `BuildersTM` | team | executor | gives each builder its job: the first intent of `ManagementTM` and `TacticTM` (`toBuild`) that it can do, the place of `PlacementTM`; the roles and the posts of the builders; which builder does it and how |
| `LabsTM` | team | executor | orders the batches of the labs: the lot of `TacticTM`, the units of `CompositionTM` |
| `BuildersB`, `LabsB`, `NanosB`, `MilitaryB` | behaviour | executor | a commander or builder, a lab, a nano turret (it patrols, so it helps, repairs and reclaims), a unit that fights: their events go to their module, their orders come from it. `MilitaryB` (order 90) is the one place that gives an order to a unit of the army, with its timeout, and the last look at the line (`Gate`); it reads the engine for its unit |

Support files: `players.lua` is the base class of `EnemyAM` and `AlliesAM` (a card for each team and a list of events). `chooser.lua` (`Chooser`) is the base class of `ManagementTM` and `TacticTM`: the options, their inputs, their scores, the intents; an input of the other one is asked to it (`Input`), not worked out again. `army_exceptions.lua` fixes unit data that `ArmyGM` reads wrong. `tactic_roles.lua`, `tactic_labs.lua`, `tactic_t2.lua`, `tactic_push.lua` (the army: its state, its push, who may pass the line) and `tactic_hunt.lua` (the hunts) are methods of `TacticTM`; `static_vote.lua` (the vote), `static_big.lua` (one big at a time) and `static_air.lua` (the antiair) of `StaticTM`; `placement_places.lua`, `placement_spots.lua` and `placement_radar.lua` (where the next radar goes: `RadarPlace`, `RadarDistance`) of `PlacementTM`; `builders_static.lua` of `BuildersTM` (the jobs of a static builder); `control_quota.lua` of `ControlAM` (order 83: the territory by the closest building, the quotas of the teams and of the alliance, the count of the balance, the metal and the level of the armies of the two sides); `openings.lua` holds the openings, as data.

Out of the three roles: `toolbox.lua` (helpers with no state), `utility.lua` (`Utility`, the engine of the scores of every choice, below), `trace.lua` (`Trace`, the trace of the jobs that failed), `DebugGM` and `Profile` (`profile.lua`), which are tools. No decision of the game reads `DebugGM`: with `REGISTER_COMMAND` and `BLACKBOX` off the game is the same.

### Who calls whom

- A decider answers the executor that asks for its choice, or tells it: `BuildersTM` takes the intents of `ManagementTM` and `TacticTM` and asks `PlacementTM` where; for an armed tower it asks `StaticTM`, that gives the place promised and the tower (`LineTower`, `ExtractorTower`, `BaseTower`, `Antiair`; the commander `AreaTower`, `RetreatTower`); `LabsTM` picks its lot with `TacticTM:Pick` and its units from `CompositionTM`.
- An executor reports the outcome to the decider of the job. `BuildersTM` reports a build order that the engine dropped (`BuildingsTM:Failed`, the place). It goes to a trace (`trace.lua`: kind, key, the frame until which it holds), read before the same job is given in the same place again. `MilitaryTM` keeps a trace of its own, with the force, what was known of the target and the metal lost.

### Where the code does not follow the table yet

- `TacticTM` and `ManagementTM` ask each other: the economy for a lab, the T1 lab wanted before it is reclaimed.
- `EconomyTM` reads `BuildersTM` (the builders waiting, their needs) and `ManagementTM` (`EnergyKind`), for its line.
- `BuildingsTM` keeps the trace of the places where an order failed and leaves them out of the free places it gives.
- `BuildersTM` still chooses some things itself: whether to help or build (`tryHelp`, `mayHelp`), the nano turret of the front (`frontNano`), where and by whom the energy and the nano turrets are made (`tryEnergy`, `ecoNano`). `LabsTM` decides that an air lab makes no builder.
- `BuildersTM` reports the jobs that failed, not the other outcomes (done, builder dead, expired): no decider reads them yet.

### The files of the army

The army has four roles. `EnemyAM` perceives (for the alliance), `TacticTM` decides (whether, against whom, when, with how much force), `MilitaryTM` places (who goes, and where), `MilitaryB` executes. The missions left are of units that go alone (the scouts, the air): the core of `MilitaryTM` does not name them, it asks their fields and hooks (`MISSION.*`).

The files of `MilitaryTM` beyond `military_tm.lua`:

| File | What it holds |
| --- | --- |
| `military_hunt.lua` | the hunters: which units go to which hunt, and where they stand |
| `military_air.lua` | the air of the team (order 77): the planes alone, hidden or line mode, the rally point, what the lab of planes makes, the patrol of the line of the fighters; the antiair of the enemy, the stop of the air |
| `military_bomb.lua` | the strike of the hidden mode (order 77): the whole group from the rally point against the building worth the most, explosions included |
| `military_scout.lua` | the mission scout: every scout alone to the cell of the best score; radar planes, sweeps, prey |
| `military_engage.lua` | the contact of a squad, the estimate of a fight, a squad that forms and is attacked |
| `military_squads.lua` | the squads: members, a squad that forms and its rally point, its order, one to each unit |
| `military_supports.lua` | the supports: which units, waiting at the rally point, the rez on wrecks |
| `military_escort.lua` | the lines: the posts, the places on the line, of the push, of the line that goes back, of who waits; who is called to a fight |
| `military_repair.lua` | the wounded: to a nano turret, and back; the step back out of a range |
| `military_rez.lua` | the rez: how many, in which cell of wrecks, behind the army |
| `military_over.lua` | the lines `oltre` of the black box: who is beyond the line, why |

The army in `TacticTM` (order 90):

| File | What it holds |
| --- | --- |
| `tactic_push.lua` | the state of the army; the candidates of a push and their vote, the boldness, the trust in what is known, the estimate to start; the gather, the start, the change of target, the end; fight or go back; who may pass the line (`MayGo`) |
| `tactic_hunt.lua` | which enemy groups are hunted, with how much force, the control of one too strong, when a hunt changes or ends |
| `tactic_call.lua` | a building ordered beyond the line calls the push there: the calls of the builders (`BuildersB.beyond`), which one goes, when the order is over |

Support files: `behaviours.lua` (which behaviours each unit gets), `behaviourfactory.lua`, `faction_lists.lua` (the buildings of each side), `order_queue.lua` (`OrderQueue`, every queue of commands to a unit, below). `UnitHandler` comes from the framework.

### Queues of orders

A queue of commands to one unit (`"2-1"` of `game:GiveOrder`) travels in one message of the outbox, which holds at most 20 records (`ORDER_RECORDS` in `order_queue.lua`; the framework gives no constant for it). Every queue of SGO goes through `OrderQueue.Give`: it sends the first 20 commands and keeps the rest in the behaviour of the unit, and `OrderQueue.GiveRest` sends the next part when the unit is idle where the part ends. A road is never thinned out. An order that the outbox refuses (`GiveOrder` returns false) is not counted as given: the squad or the unit keeps no order, timeout or phase from it, and a line `[SGO order]` says who and what.

## The pace

SGO does not use the scheduler of the framework: `SGO.MScheduler` (`ai.lua`) is empty, so every module gets `Update` in every frame, and `schedule.lua` wraps the `Update` of the modules in `SGO.SCHEDULE` (`ai.lua`) so that each entry runs only in the frames of its period. The pace of a module is the same with one SGO or eight.

- An entry is a module, a method and a period in frames, from 15 up (`Schedule.MIN_PERIOD`). A module can have more entries, each with its period. A module out of the table runs every frame, if it has an `Update`.
- An entry runs when `(frame + phase) % period == 0`. The phase comes from the order of arrival: the objects in the order of the loader (global, ally, team), the entries in the order of the table; the k-th entry of a period runs in the frames that leave k. Two entries of the same period, of one team or of two, share a frame only when there are more of them than frames in the period.
- There is no limit of time: a frame runs all the entries that are due. With `DebugGM.LINES.schedule` on, a line `[SGO schedule]` every minute gives the most turns and the most milliseconds of the calendar in one frame, and the totals of that minute.

| Period (frames) | Entries |
| --- | --- |
| 57 | every module of the table, `MilitaryTM:Plan` and `MilitaryTM:React` |

One pace for all: 57 frames, the turn of the 8v8 when the turns went one module a frame, now the same with one SGO or eight; the phases put the entries one after the other. Periods of their own for the modules (the perceivers at 15 and 30, the deciders at 60, `EcoAM` at 150, `MilitaryTM:React` at 15) were tried and taken away: in six 4v4 games of 30 minutes a side, against the same code at 57, the games still open at minute 30 were 4 and 5 of 6 against 6 of 6, the builders lost at minute 20 9,600 and 8,450 metal against 4,270, the mean army at minute 20 5,562 and 5,916 against 7,448, the metal made by minute 30 47,886 and 42,635 against 56,398; in two 8v8 games 0 of 2 open against 2 of 2. The time of SGO was the same (62 s against 67 s a game).

Work done a little at a time keeps its own clock: `Schedule.Steps` gives the steps owed since the last call, a step every `Schedule.STEP` frames (57), whatever the period. The rounds of `EcoAM`, `ControlAM`, `ThreatAM`, `AlliesAM` and of the air and the sea of `BlobsAM` go by steps, and so do the retries of `BuildersTM` and the picks of the scouts.

The army has two turns. `MilitaryTM:Plan` does the army (the lines, wounded, supports, the hooks of the missions) and the turn of every squad not in contact. `MilitaryTM:React` turns only the squads in contact (`inContact`: an enemy met in the last `QUIET_FRAMES`). One order a squad a turn. `MilitaryTM:OrderSquad` does not give again the order that a squad has (same command and point, same units, no order of another kind since, its timeout not past and not earlier than the new one): `same_orders` in the military summary counts them.

## The register of the units

`AlliesAM` is the one perceiver of the units of the alliance. It has a card for every unit of every team of the ally team, SGO or not:

- `id`, `team`, `defId`, `UNIT` (of `ArmyGM`), `finished`, `given` (it came from another team), `dead`;
- for a building, `x`, `z`, its cell `INDEX` and its footprint `halfX`, `halfZ`, read from the engine once, when it comes. A mobile unit has no place in its card: who wants it asks the engine.

The cards come from the events `UnitCreated`, `UnitBuilt`, `UnitGiven` and `UnitDead`. An ally module hears the events of every unit of the game, of humans and other AIs too. The count of one team a step makes the register right without them: a unit counted with no card gets one, a card whose unit no count of the round found goes. The count also makes the metal of the allies by cell (`ALLY`, `OWN`). An ID that the engine gives again after a death gets a new card.

The modules hear an event after `AlliesAM`, so the card is already right. A dead unit leaves the lists at once; its card stays readable, with `dead` true, until the next turn of `AlliesAM`.

| Reading | What |
| --- | --- |
| `Unit(id)` | the card of the unit, nil if none |
| `List(team, key)` | the cards of the team with the key: a `category` of `ArmyGM`, or `BUILDING`, `ARMED`, `RADAR`, `UNFINISHED` |
| `BuildingOn(x, z, halfX, halfZ, skipTeam)` | a building of another team whose footprint overlaps |
| `Promise`, `Unpromise`, `PromiseOn` | a place a builder of the alliance goes to build on, until it is there or its job ends; with the tower that shoots it goes to make (`StaticAM`) |
| `TURRET_LIST`, `LAB_LIST` | the armed buildings finished, the labs built or under way (given to `PathGM` at `Init`) |

The lists belong to the register: read them, do not keep them or write to them. They have no order.

The modules of a team no longer keep a copy of these units: `PlacementTM` has no towers nor buildings of its own, `TacticTM` no radars, `MilitaryTM` no nano turrets, `BuildersTM` no labs nor constructions, `EcoAM` no extractors, `PathGM` no labs nor teams. A place of ours already taken by another team of the alliance, or by an enemy building that `EnemyAM` sees, is not proposed (`BuildingsTM:TakenBy`). What a module still keeps is its own state: the job of a builder (`BuildersTM.BUILDERS`), the batches of a lab (`LabsTM`), the places of the cells (`BuildingsTM`), the spending of the team (`TacticTM`, which reads from the card whether the team built the unit).

### Where a point is, for a team

`ControlAM:WhereFor(team, x, z, builders)` says if a point is, for one team of SGO, in the zone of its base, in its territory (order 83), within `BUILDER_NEAR` cells of one of its builders, or nowhere. The team tells what it holds: `MilitaryTM` the zone of its base (`TeamBase`; until it is known, the zone of the start), `BuildersTM` its builders (`TeamBuilder`). `ControlAM` asks the engine where the builders are once a frame. `EnemyAM` uses it for the intruders, the black box for its lines.

### The cells not seen

`ScoutedAM` looks at every cell once in `SWEEP_FRAMES` frames, whatever the cadence of its turns, and keeps the frame it was last seen (`Age`). At the end of a sweep, `Unscouted()` is the part of the cells not seen for `UNSCOUTED_AGE` frames. It is the input `unscouted` of `TacticTM`. `Covered()` is the part of the cells in our sight or radar now, counted at every call: `TacticTM` asks it once a minute for the boldness.

## The path of a decision

1. **Engine events** reach the modules, the ones of the ally team first. `EnemyAM` and `AlliesAM`, through `players.lua`, keep a card for each team and add an event for each new thing: `tier`, `class`, `lab`, `eco`, `bigProject`, `energyTier`, `unknownHit`, `ecoCluster`; `DamageAM` adds `bigDamage`.
2. **`ManagementTM`** (the economy) and **`TacticTM`** (the rest), team, are a utility AI each, of one engine (`Chooser`). Each option has considerations: a datum through a curve from 0 to 1. The score is their product by the weight of the option; a consideration at 0 is a veto.
   - Options of `ManagementTM`: `mex`, `energy`, `storage`, `mstorage`, `converter`, `buildpower`. Of `TacticTM`: buildings (`lab`, `lab:t2`) and batches (`batch:builder`, `batch:army`, `batch:scout`, `batch:rez`).
   - The weights of the options (`WEIGHTS` in `management_tm.lua` and `tactic_tm.lua`) and the share of the army in the metal spent (`ARMY_SHARE` in `tactic_tm.lua`).
   - The opening (`openings.lua`) is played on events by `ManagementTM`, then the utility decides alone.
   - Level 2: one advanced lab, an advanced builder (`tactic_t2.lua`), then the advanced extractors, fusions and converters in cells of their own (`management_tm.lua`).
   - One big yard at a time (order 89): a building of `YARD_METAL` metal or more that is not a tower (a fusion, the lab of level 3), under way or with a builder that goes to it, keeps the others waiting (`ManagementTM:YardFree`); a second one with the metal and the energy stored over `SECOND_METAL` and `SECOND_ENERGY`, never a third. One that nobody works on is finished by the first builder of level 2 free (`BuildersTM:resumeYard`). With an advanced fusion alive no more normal ones.
3. **`PlacementTM`** chooses the place of a building from the free places that `BuildingsTM` gives; `EconomyTM` and `BuildingsTM` give the facts.
4. **Executors** do not decide. `BuildersTM` takes the first intent a builder can do. `LabsTM` picks its own and keeps it while it is not beaten by a margin. The units of the army take a post in the lines as they come out of their lab (`military_escort.lua`).

Every choice of a decider goes through one engine, `Utility` (`utility.lua`): the options of `ManagementTM` and `TacticTM`, the units of `CompositionTM`, the places of `PlacementTM`, the labs. A candidate is a record; a consideration is an input through a curve (`Curve`, `Consider`), the score is the weight times their product (`Score`), an input may be divided by the best of the candidates (`OverBest`); the candidates are sorted with a tiebreak (`Sort`) or drawn with weights among the first (`Draw`). Every choice writes one line in the same form (`ChoiceLine`): who chose, what, the score, the first three, and why (each input, its value and its result).

All the numbers of the decisions are `TEMPORARY`: a first tuning, to be measured.

## The army

Four roles, four places. `EnemyAM` (ally) perceives: where an enemy is, whether it is alive, the ones in sight this frame, the antiair seen (a memory of the alliance), the intruders of each team in a ring that `MilitaryTM` reads at its turn; `BlobsAM` (ally) puts the enemies in lumps (the ground at every turn, the air and the submerged in turns). `TacticTM` (team) decides whether, against whom, when and with how much force. `MilitaryTM` (team) decides who goes and where it stands: it asks `TacticTM` the state (`army`) and the target (`PUSH`), and tells it what happens: how many are there (`gathered`), arrived (`pushArrives`), a unit called back to a hunt (`pushRecalled`), units gone to a hunt (`HuntGrew`), the line of a hunt with nobody left (`HuntLineGone`), nobody left (`armyTurn`). `MilitaryB` (the behaviour of each unit) executes: every order to a unit of the army goes out of it, after the gate.

The decisions have no turn of their own: they are taken at a point of the turn of the army, called from there (order 90). In `MilitaryTM:Plan`: the hunts (`huntLook`) and whether the push goes on (`pushKeep`) before the posts; fight or go back (`armyFight`) in the turn of its line; the start of a push (`armyTurn`) when the lines are done.

### The line, the push, the hunt

A unit of the army takes a post on the line of the team as soon as it is out of its lab (`military_escort.lua`): with no line, at our building closest to the enemy. The army has three states (`TacticTM.army`): `line`, `push` (out of the line to a target by the vote, `tactic_push.lua`) and `back`. The units of the line hunt every enemy group past the line (`tactic_hunt.lua`, `military_hunt.lua`, order 54). Out of the line only in a push (order 90, `TacticTM:MayGo`, asked last by `MilitaryB:Gate`). A building ordered beyond the line calls a push there (`tactic_call.lua`).

A unit with no post (the opening, before there is a front) stays at the rally point, under a turret of ours near the door of the lab (`coveredRally`), and FIGHTs an enemy in contact; attacked under `EXIT` its squad gathers at the closest place covered by a turret of ours that is farther from the enemy.

The attack, the raid and the defense, with the squads that went out for them, were off since the orders 42 and 54 and the decision 83; order 90 took them away (the tag `tolto/missioni`).

### The trace

A target that a scout gave up (`aggress`) or that the bombers did not kill (`bomb`) goes to the trace of `MilitaryTM` (`Fail`): it is not tried again for a while, unless something changed: a force at least `FORCE_AGAIN` (2) times the one that failed, or a known value of the target that is different (`Failed`, `FailedCost`).

### The deadlines

| Wait | Deadline | From |
| --- | --- | --- |
| a support at the rally point | no | |
| a wounded unit at a nano turret | in part | `REPAIR_STALL` (450 frames) idle there with no health won; the road to the nano has none of its own |

### The estimate

`MilitaryTM:Estimate` says how many times our metal is worth the enemy's in a fight at a point, in the layer of the squad there: the metal of the squad and of our turrets within its circle that hit that layer, over the metal of the enemy blobs within the circle (their radius too) that hits it: the units seen (`KNOWN.THREAT`) and the dots of the radar that may hit it (`GUESS.THREAT`, `Toolbox.DotHits`). A mobile blob in the fight counts whole. The target counts wherever it is. `ENTER` is the estimate that a fight wants, `EXIT` the one under which a squad gathers or the army goes back, after `MIN_ENGAGE`; the need of a fight is `ratio × their metal − our turrets` (`NeedOfFight`).

It is not calibrated: the thresholds are to be tuned with the suite.

To measure it again, play games with `DebugGM.BLACKBOX = true` and read their infologs:

- `.ai-notes/tools/blackbox.py --stima <infolog>...`: the estimate at the start against killed/lost by band, and why the estimate falls (the `engage` lines: the fight at the start and at its lowest);
- `.ai-notes/tools/blackbox.py --curva <date> <infolog>...`: the measured curve as Lua data, with the date and the number of engagements.

## Terrain and grids

- `MapGM` samples the ground of every cell and builds a **mobility network** for each movement type (`veh`, `bot`, `amp`, `spider`, `hov`, `shp`, `sub`, `air`). Two points in the same network are reachable.
- `MapGM` also keeps a finer grid (16 elmo squares) where the commander passes, with land and sea.
- `ZonesGM` reads that finer grid: zones all land or all sea, chokes between zones of the same kind.
- `ControlAM` gives each cell a territory (ours, enemy, contested, neutral) from the armed turrets, and a state to metal groups, geos and chokes.
- `StaticAM` records where the armed enemies pass (traffic) and the cheapest paths from there to what we have. An enemy counts once when it enters a cell, in two grids: its metal, and its metal times how close the cell was to our territory. The traffic of a cell is its share of the busiest cell, in tenths, and halves in `HALF_LIFE` (5 minutes).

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
| `AT` | `AlliesAM` | ally | the cards of the buildings of the alliance, by cell |
| blobs | `BlobsAM` | ally | lumps of enemies |
| cells taken, anchors, spots | `EcoAM` | ally | the cells of each team, the anchor of each team, who has a spot |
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
| 8 | `tactictm` |
| 9 | `militarytm` |

### Log lines

The lines of SGO in `infolog.txt` go by family. A family is written only while its switch in `DebugGM.LINES` (`debug_gm.lua`) is on. The families of rare events are on, the measures of a test game off.

| Switch | Line | What | On |
| --- | --- | --- | --- |
| `idle` | `[SGO idle]` | a builder, a lab or a nano turret that stops; a blocked place says what blocks it, and whose | yes |
| `lab` | `[SGO lab]` | the choice of a kind of lab, a lab with nothing to ask | yes |
| `reclaim` | `[SGO reclaim]` | room made for a nano turret | yes |
| `tactic` | `[SGO tactic]` | gifts, the jobs of a static builder, the towers of a builder by cost | yes |
| `t2` | `[SGO t2]` | the steps of level 2 | yes |
| `cell` | `[SGO cell]` | a cell given to a role, and the role of the cell next to it that chose it | yes |
| `composition` | `[SGO composition]` | a lab whose candidates reach or hit nothing | yes |
| `order` | `[SGO order]` | an order that the outbox refused: who, what | yes |
| `tacticStats` | `[SGO tactic]`, `[SGO management]`, `[SGO opening]` | every choice of an executor, a summary every minute | no |
| `compositionStats` | `[SGO composition]` | every unit chosen | no |
| `economyStats` | `[SGO economy]` | every entry of the history | no |
| `buildersStats` | `[SGO builders]` | what the builders did, every minute | no |
| `buildersMeasure`, `buildingsMeasure` | `[SGO builders]` | milliseconds of the choice of spots and of the trap test | no |
| `labsStats` | `[SGO labs]` | what the labs did, every minute | no |
| `staticStats` | `[SGO static]` | entries, weakest choke, breaches at 5, 10 and 20 minutes | no |
| `militaryStats` | `[SGO military]` | every trip of a squad, a summary every minute | no |
| `zonesStats` | `[SGO zones]` | zones, necks, chokes and anchors when made | no |
| `event` | `[SGO event]` | every event of the players | no |
| `schedule` | `[SGO schedule]` | the most turns and milliseconds of the calendar in one frame, every minute ([The pace](#the-pace)) | yes |

The mod option `sgo_event_lines = 1` in the `[MODOPTIONS]` of a start script turns `event` on too.

Two switches stand apart, at the top of `debug_gm.lua`:

- `DebugGM.BLACKBOX` (off in the commit): the black box, lines `[SGO bb] <frame> <team> <kind> key=value ...` of what happens in a game (hits, losses, kills, intruders, towers, pushes, hunts, scouts, a line `team` every minute). They are the measures of a test game.
- `REGISTER_COMMAND` (on): off, the command `sgodebug` is not registered and nothing of `DebugGM` stays in the game.

`[SGO debug]` gives the answers of `sgodebug`. The framework writes its own lines (timers, memory, team stats): see `shard_runtime/loader/`.

### Profile

`profile.lua` measures every function of SGO in a game. It is off in the commit (`PROFILE = false` at its top) and then costs nothing. On, it wraps the functions of the tables of SGO (classes of modules and behaviours, helper tables, two levels down) and counts for each its calls, its own time, its time in all and its longest call, and the calls to the engine by function. The local functions of a file are not wrapped: their time is the own time of their caller. For the short list `WATCHED` at its top it also counts the calls by caller (the function of SGO above in the stack), and writes the first ten. The table goes out as `[SGO profile]` lines at minutes 10 and 20, just before a timed game quits, and at the end of the game; the head line has the time measured in SGO in all. The clock is `GetTimerMicros`, whose step grows with the time the process has run: for short functions trust the calls, not the milliseconds.

## Conventions

- Events, not timers. A module acts when the engine or another module tells it something. What has to be looked at again and again goes in the calendar (`SCHEDULE`), a little at a time.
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
