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
| `ZonesGM` | global | perceiver | zones (open spaces), chokes between them, coasts |
| `EnemyAM` | ally | perceiver | the enemies, from the sight and radar events; what the army reads of them (where, alive, the ones in sight once a frame, the antiair seen, the intruders published for each team) |
| `AlliesAM` | ally | perceiver | the register of the units of the ally team, AIs and humans: a card for each unit (below) |
| `ThreatAM` | ally | perceiver | where the enemies shoot, in metal, by layer |
| `DamageAM` | ally | perceiver | where our units are hit |
| `ScoutedAM` | ally | perceiver | when every cell was last seen, and the part of the map not seen for a while |
| `CoverAM` | ally | perceiver | what our turrets cover |
| `BlobsAM` | ally | perceiver | the enemies in lumps, and how much of a lump can reach a place in a time |
| `ControlAM` | ally | perceiver | territory, the points that count, the front; where a point is for a team of SGO |
| `StaticAM` | ally | perceiver | where the defence has holes: traffic, entries, cheapest paths to what we have |
| `EconomyTM` | team | perceiver | how the economy of the team goes: now, history, trends |
| `BuildingsTM` | team | perceiver | the state of the places: the cells opened for a role, which places are free, promised or taken, the extractors on the spots; it answers questions ("the free places of this kind in this cell"), it does not choose |
| `StrategyAM` | ally | decider | the roles of the teams, their lanes, orders, reactions, big projects |
| `EcoAM` | ally | decider | the economy nuclei of the teams (which cells, which letters) and the fields of metal (the groups of spots of `MapGM`); it also gives readings: the regions, the starts, who has a spot |
| `TacticTM` | team | decider | what the team builds, what the labs make, what the army does (`Pick`, `Intents`); which zone to take; which advanced nucleus to fill; the roles of the builders |
| `CompositionTM` | team | decider | which unit a lab makes and how many, which builder; which tower |
| `PlacementTM` | team | decider | where: the point of a tower, the metal spot, the place near what, the exact place in a cell (from the free places of `BuildingsTM`) |
| `MilitaryTM` | team | decider | the missions of the army: which mission for a squad, its target, the force it needs, whether to engage or retreat and where; it hears how each mission came out and keeps a trace of the failures. It gives no order and reads nothing of the engine but the frame |
| `BuildersTM` | team | executor | gives each builder its job: the intent of `TacticTM`, the place of `PlacementTM`; which builder does it and how |
| `LabsTM` | team | executor | orders the batches of the labs: the lot of `TacticTM`, the units of `CompositionTM` |
| `SquadsTM` | team | executor | the squads of the army as objects: members, forming, merge and split, supports, the way to the goal, the orders and their timeouts, the outcome of a trip told back to `MilitaryTM`. The one module that gives orders to the army; it reads the engine for our units and the ground. `squads_tm.lua`, `squads_split.lua`, `squads_supports.lua`, `squads_move.lua`; it has no turn of its own and works in the turn of `MilitaryTM` |
| `BuildersB`, `LabsB`, `NanosB`, `MilitaryB` | behaviour | executor | a commander or builder, a lab, a nano turret (it patrols, so it helps, repairs and reclaims), a unit that fights: their events go to their module, their orders come from it |

Support files: `players.lua` is the base class of `EnemyAM` and `AlliesAM` (a card for each team and a list of events). `army_exceptions.lua` fixes unit data that `ArmyGM` reads wrong. `eco_lists.lua` holds the layouts of the economy used by `EcoAM`. `strategy_lanes.lua` and `strategy_reactions.lua` are of `StrategyAM`; `tactic_roles.lua`, `tactic_labs.lua`, `tactic_zones.lua`, `tactic_t2.lua` and `tactic_orders.lua` are methods of `TacticTM`; `placement_places.lua` and `placement_spots.lua` of `PlacementTM`; `openings.lua` holds the openings, as data.

Out of the three roles: `toolbox.lua` (helpers with no state), `utility.lua` (`Utility`, the engine of the scores of every choice, below), `trace.lua` (`Trace`, the trace of the jobs that failed), `DebugGM` and `Profile` (`profile.lua`), which are tools. No decision of the game reads `DebugGM`: with `REGISTER_COMMAND` and `BLACKBOX` off the game is the same.

### Who calls whom

- A decider answers the executor that asks for its choice, or tells it: `BuildersTM` takes the intents of `TacticTM` and asks `PlacementTM` where; `LabsTM` picks its lot with `TacticTM:Pick` and its units from `CompositionTM`; `MilitaryTM` tells `SquadsTM` the goal of a squad.
- An executor reports the outcome to the decider of the job. `SquadsTM:Outcome` says how a trip ended (`success`, `retreat`, `destroyed`, `expired`, `refused`, `interrupted`) and `MilitaryTM` tells the mission (`MISSION.Ended`). `BuildersTM` reports the jobs that could not be done: an order of `StrategyAM` with no place (`TacticTM:OrderFailed`), a zone with no place for its first tower (`TacticTM:FirstTowerFailed`), a point with no place for a tower (`PlacementTM:Failed`), a build order that the engine dropped (`BuildingsTM:Failed`, the place). These go to one kind of trace (`trace.lua`: kind, key, the frame until which it holds), read before the same job is given in the same place again. `MilitaryTM` keeps a trace of its own, with the force, what was known of the target and the metal lost.

### Where the code does not follow the table yet

- **The zone.** `tactic_zones.lua` chooses which zone to take: a choice of "where" in `TacticTM`, not in `PlacementTM`, because it is bound to the zones the team holds, which are state of `TacticTM`.
- **How much defence.** `PlacementTM` also says how much defence a point needs (`Need`, `groundLeast`, `airLeast`, `airFact`, `SetAir`): a decision of "how much", in the decider of "where".
- `MilitaryTM` asks `TacticTM:Pick` for the mission of a squad: a decider that asks another.
- `EconomyTM` says which energy to make (`EnergyKind`), and reads `TacticTM` (an urgent order stops the spending: `Blocked`) and `BuildersTM` (the builders waiting, their needs).
- `BuildingsTM` keeps the trace of the places where an order failed and leaves them out of the free places it gives.
- `BuildersTM` still chooses some things itself: the letter of a nucleus for a job (`NUCLEUS_JOBS`, the A cells for the fusions), whether to help or build (`tryHelp`, `mayHelp`), whether to defend (`mayDefend`, `areaDefence`, `groupTower`, `tryFirstTower`), the urgent order (`tryUrgent`), the reclaim of a lab (`tryReclaimLab`), the energy and the nano turrets (`tryEnergy`, `ecoNano`). `LabsTM` decides that an air lab makes no builder.
- `BuildersTM` reports the jobs that failed, not the other outcomes (done, builder dead, expired): no decider reads them yet.

### The files of the army

The army has three roles. `EnemyAM` perceives (for the alliance), `MilitaryTM` decides, `SquadsTM` executes. `MilitaryTM` says what (mission, goal, road to keep or avoid, engage or retreat toward where); `SquadsTM` does it and says how it went. The state of a mission is the mission's (`SQUAD.STATE[name]`); the core of `MilitaryTM` names no mission, it asks their fields and hooks (`MISSION.*`).

The 13 files of `MilitaryTM` beyond `military_tm.lua`:

| File | What it holds |
| --- | --- |
| `military_attack.lua` | the mission attack: the enemy blob the squad beats most easily, the limit of targets at once |
| `military_defense.lua` | the mission defense, with the hold: the point of ours with the most threat, the garrisons at the anchors |
| `military_anchors.lua` | the anchors of the defense beyond the base: breaches, zones, radial anchors, the rally point |
| `military_raid.lua` | the mission raid: raiders of one kind against what the enemy leaves undefended |
| `military_air.lua` | the planes: kinds, enemy planes and antiair in sight, the mission airpatrol of the fighters |
| `military_bomb.lua` | the mission bomb: bombers of one kind against the building worth the most, explosions included |
| `military_scout.lua` | the mission scout: every scout alone to the cell of the best score; radar planes, sweeps, prey |
| `military_engage.lua` | the contact of a squad and the estimate of a fight; retreat, banzai |
| `military_route.lua` | the road of a squad and the fights along it: the need on the road, avoiding a bad contact |
| `military_squads.lua` | when to split, the squads of one attack that become one, the garrisons taken on the road |
| `military_hunt.lua` | the hunt of an intruder or of the attacker of a builder, by the units near it |
| `military_interpose.lua` | a garrison that stands between an enemy blob and our things |
| `military_repair.lua` | the wounded: to a nano turret with their squad, and back |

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
| 150 | `StrategyAM` (the rows that change with the time, the orders that expire) |

One pace for all: 57 frames, the turn of the 8v8 when the turns went one module a frame, now the same with one SGO or eight; the phases put the entries one after the other. Periods of their own for the modules (the perceivers at 15 and 30, the deciders at 60, `EcoAM` at 150, `MilitaryTM:React` at 15) were tried and taken away: in six 4v4 games of 30 minutes a side, against the same code at 57, the games still open at minute 30 were 4 and 5 of 6 against 6 of 6, the builders lost at minute 20 9,600 and 8,450 metal against 4,270, the mean army at minute 20 5,562 and 5,916 against 7,448, the metal made by minute 30 47,886 and 42,635 against 56,398; in two 8v8 games 0 of 2 open against 2 of 2. The time of SGO was the same (62 s against 67 s a game).

Work done a little at a time keeps its own clock: `Schedule.Steps` gives the steps owed since the last call, a step every `Schedule.STEP` frames (57), whatever the period. The rounds of `EcoAM`, `ControlAM`, `ThreatAM`, `AlliesAM` and of the air and the sea of `BlobsAM` go by steps, and so do the retries of `BuildersTM` and the picks of the scouts.

The army has two turns. `MilitaryTM:Plan` does the army (anchors, intruders, hunts, interposition, wounded, supports, the hooks of the missions) and the turn of every squad not in contact (missions, targets, formation, roads). `MilitaryTM:React` turns only the squads in contact (`inContact`: engaged, or forming with an enemy met in the last `QUIET_FRAMES`): the engagement, the retreat, the gathering, the kiting. Each is a turn of `SquadsTM`, one order a squad a turn. `SquadsTM:Order` does not give again the order that a squad has (same command and point, same units, no order of another kind since, its timeout not past and not earlier than the new one): `same_orders` in the military summary counts them.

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
| `At(i)` | the cards of the buildings in the cell `i` |
| `BuildingOn(x, z, halfX, halfZ, skipTeam)` | a building of another team whose footprint overlaps |
| `Promise`, `Unpromise`, `PromiseOn` | a place a builder of the alliance goes to build on, until it is there or its job ends |
| `TURRET_LIST`, `LAB_LIST` | the armed buildings finished, the labs built or under way (given to `PathGM` at `Init`) |

The lists belong to the register: read them, do not keep them or write to them. They have no order.

The modules of a team no longer keep a copy of these units: `PlacementTM` has no towers nor buildings of its own, `TacticTM` no radars, `MilitaryTM` no nano turrets, `BuildersTM` no labs nor constructions, `EcoAM` no extractors, `PathGM` no labs nor teams. A place of ours already taken by another team of the alliance, or by an enemy building that `EnemyAM` sees, is not proposed (`BuildingsTM:TakenBy`). What a module still keeps is its own state: the job of a builder (`BuildersTM.BUILDERS`), the batches of a lab (`LabsTM`), the places of the cells (`BuildingsTM`), the spending of the team (`TacticTM`, which reads from the card whether the team built the unit).

### Where a point is, for a team

`ControlAM:WhereFor(team, x, z, builders)` says if a point is, for one team of SGO, in the zone of its base, in one of its zones, within `BUILDER_NEAR` cells of one of its builders, or nowhere. The team tells what it holds: `TacticTM` its zones and its start (`TeamZones`, `TeamStart`), `MilitaryTM` the zone of its base (`TeamBase`), `BuildersTM` its builders (`TeamBuilder`). `ControlAM` asks the engine where the builders are once a frame. `EnemyAM` uses it for the intruders, `MilitaryTM` for the garrisons and the anchors of the breaches, the black box for its lines.

### The cells not seen

`ScoutedAM` looks at every cell once in `SWEEP_FRAMES` frames, whatever the cadence of its turns, and keeps the frame it was last seen (`Age`). At the end of a sweep, `Unscouted()` is the part of the cells not seen for `UNSCOUTED_AGE` frames. It is the input `unscouted` of `TacticTM`.

## The path of a decision

1. **Engine events** reach the modules, the ones of the ally team first. `EnemyAM` and `AlliesAM`, through `players.lua`, keep a card for each team and add an event for each new thing: `tier`, `class`, `lab`, `eco`, `bigProject`, `energyTier`, `unknownHit`, `ecoCluster`; `DamageAM` adds `bigDamage`.
2. **`StrategyAM`** (ally) acts at events only.
   - Every team of SGO has the flags `front`, `air`, `eco`, `water`, `generalist`. They add up to 100 and are its share of metal, energy and buildpower.
   - A lane is the line a team holds, orthogonal to the line to the enemy it faces. It comes from the start positions and the symmetry of the map.
   - Roles: the team closest to the enemy with a lane of its own takes `front` (land) or `water` (sea). The others take `eco`, then `air`, then the kind of their lane. A team alone is `generalist`.
   - The reactions (`strategy_reactions.lua`) are a table of rows. They move the flags while a state holds, or give an order with a level: `urgent`, `high`, `normal`, `hold`.
   - Big projects: one at a time for the alliance.
   - Humans and other AIs are seen, not commanded.
3. **`TacticTM`** (team) is a utility AI. Each option has considerations: a datum through a curve from 0 to 1. The score is their product by the weight of the option; a consideration at 0 is a veto.
   - Options: buildings (`mex`, `energy`, `lab`, `defence`, `fusion`...), batches (`batch:builder`, `batch:army`, `batch:scout`) and missions of the army, that the mission files add: `military:attack`, `military:defense`, `military:raid`, `military:airpatrol`, `military:bomb`.
   - The flags mix the profiles of the roles (`TacticTM.PROFILES`): weights and shares of eco, defence and army.
   - A role with a flag of 30 or more has a lab of its own (`front`, `air`, `water`); under that, towers of the role.
   - The opening (`openings.lua`) is played on events, then the utility decides alone.
   - Level 2 (`tactic_t2.lua`): one advanced lab, an advanced builder, then the advanced nuclei.
   - Expansion (`tactic_zones.lua`): first the spots of our zones, then the best zone next to ours.
   - Orders of `StrategyAM` are strong options (`tactic_orders.lua`). An urgent order stops other spending until its building is started and funded.
4. **`PlacementTM`** chooses the place of a building from the free places that `BuildingsTM` gives; `EconomyTM` and `BuildingsTM` give the facts.
5. **Executors** do not decide. `BuildersTM` takes the first intent a builder can do. `LabsTM` picks its own and keeps it while it is not beaten by a margin. A squad (`SquadsTM`) forms at the rally point, takes a mission when its force is enough, and keeps its goal until the mission is over, it retreats, its orders time out, or the base needs it urgently. Its force is enough when it reaches the need of the mission: the force with which the estimate of the fight is `ENTER` (1.2). Beyond 1.5 times the need (`SPLIT`) its cheapest units stay forming. A squad waits for its force until a deadline ([The deadlines](#the-deadlines)). An urgent mission skips the need.

Every choice of a decider goes through one engine, `Utility` (`utility.lua`): the options of `TacticTM`, the units and towers of `CompositionTM`, the points and places of `PlacementTM`, the zones and the labs. A candidate is a record; a consideration is an input through a curve (`Curve`, `Consider`), the score is the weight times their product (`Score`, `Product`), an input may be divided by the best of the candidates (`OverBest`); the candidates are sorted with a tiebreak (`Sort`) or drawn with weights among the first (`Draw`). Every choice writes one line in the same form (`ChoiceLine`): who chose, what, the score, the first three, and why (each input, its value and its result).

All the numbers of the decisions are `TEMPORARY`: a first tuning, to be measured.

## The army

Three roles, three places. `EnemyAM` (ally) perceives: where an enemy is, whether it is alive, the ones in sight this frame, the antiair seen (a memory of the alliance), the intruders of each team in a ring that `MilitaryTM` reads at its turn; `BlobsAM` (ally) puts the enemies in lumps (the ground at every turn, the air and the submerged in turns). `MilitaryTM` (team) decides: it reads nothing of the engine but the frame. `SquadsTM` (team) executes: it is the one module that gives orders to the army, and it reads the engine for our units and the ground.

### The defense

The force gathers where it has cover (decision 19). A garrison holds an anchor (`military_anchors.lua`): the base, the breaches of the defence, the chokes of our zones, the radial anchors toward the enemy while no breach has traffic. An anchor needs `anchorNeed`: its threat, at least a raider of the enemy and `MinForce` (the force that estimates `EXIT` against the mean blob seen in our zones). The squads form at the anchor that lacks the most garrison; with none, under a turret of ours near the door of the lab.

A squad with its back to the wall (the zone of the base, under our turrets, at the anchor it holds) never leaves the base. Under `EXIT` it gathers at once: it joins the closest squad of the defense of its network if together they estimate `EXIT` or more; else it goes back to the closest place covered by a turret of ours that is farther from the enemy; else it stays and fights. A squad that forms, hit or with an enemy blob in reach, does the same.

An attack takes the garrisons near its road while its force is under `SPLIT` times its need (`pullGarrisons`); a garrison whose anchor has an enemy blob within `ANCHOR_RADIUS` keeps the need of the anchor. The rule that an attack leaves whole, with a share of the enemy army and only while no anchor that it reaches lacks garrison, was tried again in SGO 3 (task 7) and taken back: the defense lost more.

### Kiting

An engaged squad tries to fight at a distance first, whatever the estimate and in its first `MIN_ENGAGE` frames too, while it takes no damage (`HurtDps`) and has no attacker not seen; when it does not kite, under `EXIT` it gathers at the wall or retreats. It fights at a distance (`MilitaryTM:kite`) when its range (the shortest of its armed units on its layer) is longer than the one of the enemies in contact (seen by `EnemyAM`, armed, mobile, not planes) and none of them is faster than its slowest unit; never with its back to the wall. It keeps the closest of them at `KITE` (0.5) of the way from their range to its own. Closer, `SquadsTM:KeepAway` takes it back along its road home to that distance; a road home that goes toward the enemy means no kiting. Farther, it gives no order: it does not chase. `KeepAway` keeps the road home of the time before while it goes to the same place from within a cell of where the squad is.

### The outcome and the trace

When a trip ends, `SquadsTM:Outcome` says how the mission came out and `MilitaryTM` tells the mission (`MISSION.Ended(tm, SQUAD, how, frame, outcome)`):

| Outcome | From how the trip ended |
| --- | --- |
| `success` | over (`gone` if its target went away unharmed: `MISSION.Gone`) |
| `retreat` | a retreat, a raid that left its target, a gathering at the wall |
| `destroyed` | the squad died |
| `expired` | its order timed out |
| `refused` | it timed out after an order that the outbox refused in the trip |
| `interrupted` | the base needed it, a repair, a join |

`retreat`, `destroyed`, `expired` and `refused` are failures. A failure goes to the trace of its mission (`MilitaryTM:Fail`, kinds `raid`, `aggress`, `bomb`, `hunt`): the same target is not tried again for as long as the failed try lasted, unless something changed: a force at least `FORCE_AGAIN` (2) times the one that failed, or a known value of the target that is different (`Failed`, `FailedCost`). The attack has no trace: its target is a blob, whose id changes.

### The deadlines

| Wait | Deadline | From |
| --- | --- | --- |
| a squad that forms, for the force its best mission lacks | yes | the metal it lacks over the metal a second that the labs of its network make (`LabsTM:ArmyRate`), plus the road from the door at its slowest speed; none if no lab makes it. At the deadline it joins a garrison, else the closest squad with a goal |
| `waiting` on the road | yes | `WAIT_FRAMES` (1800 frames) |
| `joining` a squad | yes | ends if the squad it joins is gone or changes; else the timeout of the trip (distance over speed) |
| a support at the rally point | no | it stays with the squad it follows |
| a wounded unit at a nano turret | in part | `REPAIR_STALL` (450 frames) idle there with no health won; the road to the nano has none of its own |

### The estimate

`MilitaryTM:Estimate` says how many times our force is worth the enemy's in a fight at a point: the squad and our turrets within `ENGAGE_RADIUS` against the enemy blobs within `ENGAGE_RADIUS` (their radius too), with the square law of Lanchester and the courage. With the arrivals (the engaged squad, the scouts, the start of a raid, a join), a mobile blob counts for the part of it within `ENGAGE_RADIUS`, then once more for the part that can be there before the fight is over: the health of who loses over the damage a second of who wins (`BlobsAM:Reach`; the dots of the radar come at the speed of the squad). The other callers count the blobs within `ENGAGE_RADIUS` only. `ENTER` (1.2) starts an attack, `EXIT` (0.8) ends an engagement after `MIN_ENGAGE`.

It is not calibrated: measured on 46 games (27,395 engagements, 2026-12-11), the killed/lost near the squad goes from 0.37 (estimate under 0.5) to 0.94 (estimate 10 to 99) and never reaches 1; about half of the engagements that start at 2 or more fall under a quarter of it, when a bigger blob reaches the fight. The measured curve is not applied: it would keep every estimate under `ENTER`. Measured again with the arrivals on 18 games (13,010 engagements, 2026-12-11), killed/lost by band goes 0.73, 1.45, 1.04, 1.49, 1.11, 1.31, 1.03 above 0.5: it crosses 1 but does not rise with the estimate, so it is not applied either. The measure itself counts everything of the alliance that dies near the squad (0.85 even with nothing armed known).

To measure it again, play games with `DebugGM.BLACKBOX = true` and read their infologs:

- `.ai-notes/tools/blackbox.py --stima <infolog>...`: the estimate at the start against killed/lost by band, and why the estimate falls (the `engage` lines: the fight at the start and at its lowest);
- `.ai-notes/tools/blackbox.py --curva <date> <infolog>...`: the measured curve as Lua data, with the date and the number of engagements.

## Terrain and grids

- `MapGM` samples the ground of every cell and builds a **mobility network** for each movement type (`veh`, `bot`, `amp`, `spider`, `hov`, `shp`, `sub`, `air`). Two points in the same network are reachable.
- `MapGM` also keeps a finer grid (16 elmo squares) where the commander passes, with land and sea.
- `ZonesGM` reads that finer grid: zones all land or all sea, chokes between zones of the same kind, coasts between land and sea.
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
| `REGIONS`, nuclei, `FIELDS` | `EcoAM` | ally | where to build, nuclei of each team, fields of metal |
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
| 8 | `placementtm`, `strategyam`, `tactictm` |
| 9 | `militarytm` |

### Log lines

The lines of SGO in `infolog.txt` go by family. A family is written only while its switch in `DebugGM.LINES` (`debug_gm.lua`) is on. The families of rare events are on, the measures of a test game off.

| Switch | Line | What | On |
| --- | --- | --- | --- |
| `strategy` | `[SGO strategy]` | symmetry, lanes, a team dead, flags, reactions, orders closed | yes |
| `idle` | `[SGO idle]` | a builder, a lab or a nano turret that stops; a blocked place says what blocks it, and whose | yes |
| `lab` | `[SGO lab]` | the choice of a kind of lab, a lab with nothing to ask | yes |
| `reclaim` | `[SGO reclaim]` | room made for a nano turret | yes |
| `economy` | `[SGO economy]` | the spending blocked, and free again | yes |
| `tactic` | `[SGO tactic]` | roles, gifts, orders of `StrategyAM` | yes |
| `t2` | `[SGO t2]` | the steps of level 2 | yes |
| `composition` | `[SGO composition]` | a lab whose candidates reach or hit nothing | yes |
| `order` | `[SGO order]` | an order that the outbox refused: who, what | yes |
| `tacticStats` | `[SGO tactic]`, `[SGO opening]` | every choice of an executor, a summary every minute | no |
| `zoneStats` | `[SGO zones]` | the phase or next zone of the expansion | no |
| `compositionStats` | `[SGO composition]` | every unit chosen | no |
| `economyStats` | `[SGO economy]` | every entry of the history | no |
| `buildersStats` | `[SGO builders]` | what the builders did, every minute | no |
| `buildersMeasure`, `buildingsMeasure` | `[SGO builders]` | milliseconds of the choice of spots and of the trap test | no |
| `labsStats` | `[SGO labs]` | what the labs did, every minute | no |
| `defenceStats` | `[SGO defence]` | every tower taken, the fact of the air | no |
| `staticStats` | `[SGO static]` | entries, weakest choke, breaches at 5, 10 and 20 minutes | no |
| `militaryStats` | `[SGO military]` | every trip of a squad, a summary every minute | no |
| `zonesStats` | `[SGO zones]` | zones, necks, chokes and anchors when made | no |
| `event` | `[SGO event]` | every event of the players | no |
| `schedule` | `[SGO schedule]` | the most turns and milliseconds of the calendar in one frame, every minute ([The pace](#the-pace)) | yes |

The mod option `sgo_event_lines = 1` in the `[MODOPTIONS]` of a start script turns `event` on too.

Two switches stand apart, at the top of `debug_gm.lua`:

- `DebugGM.BLACKBOX` (off in the commit): the black box, lines `[SGO bb] <frame> <team> <kind> key=value ...` of what happens in a game (hits, losses, kills, intruders, towers, missions, squads, scouts, a line `team` every minute). They are the measures of a test game.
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
