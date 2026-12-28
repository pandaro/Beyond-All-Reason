# SGO (Shard Grid Overview)

SGO is an experimental AI for Beyond All Reason, written in Lua on the [Shard](../shard_runtime) framework. It looks at the map as a grid of cells, keeps what it knows in layers on that grid, decides with utility scores and gives engine orders to its units.

- It is registered in `luaai.lua` as `SGO`; its entry point is `luarules/gadgets/ai/SGO/boot.lua`.
- To play against it, add the AI `SGO` to a team in the lobby. In a start script: `[AI0] { ShortName=SGO; Team=0; Host=0; Name=SGO; }`.
- At most 16 teams of one AI type run in a game: the ones with the lowest team IDs (`shard_runtime/loader/admission.lua`).
- One client for each ally team runs its AIs (the host).

## Contents

1. [Folder and names](#folder-and-names)
2. [The six levels](#the-six-levels)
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

## The six levels

Every module has a scope (its suffix) and one place in six levels. Between level 2 and level 3 there is a wall:

| | Level | What it holds |
| --- | --- | --- |
| **perception** | 0. primitives | what does not change during a game |
| | 1. perceivers | the facts, and what is worked out from one source only |
| | 2. derived perceivers | what crosses more than one perceiver: numbers, thresholds, cells, never a choice |
| **the wall** | | what stands above it never reads what stands below it |
| **decision** | 3. tactics | the state that more than one part shares: the front line, the push, the leaks, what the alliance is engaged in |
| | 4. part deciders | the choice inside a part: one module for each kind of unit that takes orders, and the ones for the towers, the places and the economy |
| | 5. behaviours | the orders to the engine, one behaviour for each unit |

How to read it:

- **The wall is the hard rule.** Nothing in the levels 0 to 2 reads the levels 3 to 5. An order already given is a fact, so perception may hold it (the place promised to a builder on its way, `AlliesAM:Promise`, that `StaticAM` reads for the towers); what is chosen and not ordered yet is an intention, and stays below the wall.
- In perception a module reads only upwards: the perceivers do not read one another. In level 2 a module may read the ones at its left: `EcoAM` (whose is every spot), then `ControlAM` (whose is the ground, the forces), then `StaticAM` (where the enemy comes in). The code follows this order, in what it reads and in the calendar.
- **A notice is not a read.** A module that calls another one to say "this changed" or "do this" is right, whatever the levels.
- A read made only for the black box, a line of the log or a drawing does not count. They are:
  - `EnemyAM` and `DamageAM` ask `ControlAM` where a point is (`WhereFor`), for the lines `intruder` and `lost`; so `WhereFor`, in level 2, may read `SignalsAM` (`BaseOf`, `NearBuilder`), and no choice may use `WhereFor`;
  - `DamageAM` asks `ControlAM` whose the ground is (`TerritoryAt`, the line `lost`) and `EnemyAM` the blob of a tower (`BlobAt`, its field `known`), and `AlliesAM` how far our closest tower was from an extractor or a builder lost (`TowerDistance`, its field `tower`);
  - `EcoAM` has `SignalsAM` draw the cells taken (`DrawClaims`, in `DrawDebug`);
  - the line `[SGO economy]` is written by `EconomyTM`, but `ManagementTM` asks for it (`WriteStats`) and passes what the deciders do, so `EconomyTM` reads none of them.
- The notices of perception give nothing back to who tells them. `DamageAM` tells `EnemyAM` an enemy that hits us (`UnknownHit`: one out of the sight and the radar is an enemy where it hit from, a dot of the radar has its type from then on, a building goes among the buildings; a dead one, that hits with its explosion or its last shot, is not put among the enemies), if it hits a building or a builder of ours (`Struck`), and a hit of ours (`BBResponse`, black box). `AlliesAM` and `EnemyAM` tell `ControlAM` which cells the towers began or ceased to reach (`Changed`), `EnemyAM` tells `ScoutedAM` a cell to explore again (`Unscout`). To `SignalsAM`, `EcoAM` tells a team that is gone or alive again (`TeamGone`, `TeamBack`).
- The deciders may read one another, tactics and parts, in the two ways. The pairs that do are known, and listed in [Who calls whom](#who-calls-whom).
- Perceptions are in the perceivers, decisions in the deciders. Only what is born and used inside one decider stays there. An account made from more than one module, or read by more than one, is in perception: with one source, inside the perceiver of that source; with more, in the module of level 2 that fits it best. Who asks for it second moves it out, and does not write it again. What is left in the deciders is in [What stays in the deciders](#what-stays-in-the-deciders).
- Only the behaviours give orders to the engine.

The table is the place of every module. What does not follow the levels is in [Where the code does not follow the levels yet](#where-the-code-does-not-follow-the-levels-yet).

| Level | Module | Scope | What it holds, decides or does |
| --- | --- | --- | --- |
| 0 | `GridGM` | global | the grid of 256 elmo cells and its tools: layers, flood fill, spread, distances |
| 0 | `ArmyGM` | global | what every unit is: movement, weapons, economy, category, threat; the types that keep a team alive (`LIVING`) |
| 0 | `MapGM` | global | heights, mobility networks, metal and geo spots, room to build |
| 0 | `ZonesGM` | global | zones (open spaces), chokes between them |
| 0 | `PathGM` | global | shortest paths on the cells; a path with no costs is kept until the room for them is full, one with costs is searched every time, but many from one place may share a search (`Fan`); who asks gives the labs that are in the way (`AlliesAM.LAB_LIST`) |
| 0 | `BuildGM` | global | where the terrain lets every building stand, by the engine's rule |
| 0 | `PlacesGM` | global | where a building of a role may stand in a cell |
| 0 | `LotsGM` | global | the purpose of every unit a lab makes (builder, rez, scout, army, engineer, radar); the kind of a unit (its mobility and its level) and of a scout (ground, air, radar); if a unit is of level 2, if a lab is of level 3 |
| 1 | `EnemyAM` | ally | the enemies, from the sight and radar events: one of a known type counts where it is from the event that finds it, or finds it again after it was only remembered, a dot of the radar from the next turn; what the others read of them: where one is now (`Where`), alive, the health of one in sight (`Health`), who may be near a point without a call to the engine (`MayBeNear`), the ones in sight once a frame, the antiair seen, if a unit of level 3 was ever seen (`T3Seen`), how much of their commanders and labs was seen (`SightedShare`), who hits a building or a builder of ours (`Struck`, `HitsOurs`), what a thing of theirs is worth as a target (`Worth`); where they shoot, in metal, by layer: the towers over a point (`TowersAt`, `TowerOver`), if a known mobile enemy of the ground may fire at a point (`MobileMayFire`), how far they fire at the ground and at a line (`GroundRange`, `BackDepth`); the enemies in lumps (the blobs): the speed of a lump, how much of its metal shoots (`ArmedMetal`, the stake of a leak) and hits a layer (`BlobThreat`), the one closest to a point (`ClosestBlob`), the side of the enemy from a point, that group or a start (`Side`); the intruders of each team, only for the black box |
| 1 | `AlliesAM` | ally | the register of the units of the ally team, AIs and humans: a card for each unit (below); what our turrets cover, in metal, by layer; what the radars of the alliance reach (`InRadar`); our metal in the strip of a shot (`Near`, `StripMetal`); the places that the builders of SGO go to build on (`Promise`) and the towers among them (`Planned`), and whether a point is covered by a tower there is or one of these (`Covered`), and the defence of a cell with them (`CellDefence`); if a tower finished of the alliance covers a point on the ground (`HoldsPlace`); if a point is in the base of a team (`InBase`); if a team has a building of a kind finished (`HasFinished`), or a fusion of a kind, normal or advanced, of any side (`FusionAlive`); the place near which its nano turrets go, a lab or else the middle of the base that the caller gives (`NanoCentre`), and how far a point is from the closest nano turret (`NanoDistance`); how far the closest radar is, there or promised to a builder of the team (`RadarDistance`), and the closest tower of the ground, there or promised in the alliance (`TowerDistance`); the purpose of each unit that a lab of a team of SGO makes, and the counts by purpose (`LabsTM` tells it); the flight of a builder, and from where (`BuildersTM` tells it) |
| 1 | `DamageAM` | ally | where our units are hit |
| 1 | `ScoutedAM` | ally | when every cell was last seen, how old that is on average (`MeanAge`, `Unscouted`), the part in our sight or radar (`Covered`), and when a scout last arrived at a cell (`Arrived`) |
| 1 | `EconomyTM` | team | how the economy of the team goes: now, history, trends; if it lets a lab of level 3 be made (`T3Economy`): thresholds on its own numbers |
| 2 | `EcoAM` | ally | what the teams of the alliance share about the economy: the anchor of each team, the starts, who has a spot; the metal in the wrecks (`Wrecks`, `WreckMetal`); what stands on a place, who arrives at a spot first (`TakenBy`, `PromisedFirst`, `SpotTaken`); the work near a unit that repairs (`WorkNear`) |
| 2 | `ControlAM` | ally | territory, the lane of each team in it (`LaneCode`), the points that count; how much we know of the enemy (`KnownPart`); the quotas, the forces of the two sides; where a point is for a team of SGO; the lengths on foot from the bases of a side (`FootFrom`), once for the alliance, and how far a cell is between us and them by those (`Advance`); the way toward the enemy, from the middle of our bases to the one of theirs (`EnemyWay`, the way of the line); the accounts of force: who may fire at a place, of the alliance and of the enemy (`MetalAt`, `RatioAt`), how the whole army of a team would stand there (`LocalRatio`), if a place and its road are safe for a builder (`SafeAt`, `SafeTo`, `SafeRoad`), if it holds there (`StayRatio`), what a commander is worth alone (`Strength`), the threat on what is ours (`BaseThreat`), a fight (`Estimate`), the enemies that are closer to it than us (`CloserEnemies`), the boldness of each team (`BoldNow`), made at every turn; the army of a team over the one of an enemy team (`ArmyRatio`, the advantage that `LabsTM` and `ManagementTM` weigh) and over the two together (`ArmyShare`), and the metal a second due to a team (`MetalDue`): both for the advanced lab |
| 2 | `StaticAM` | ally | where the defence has holes: traffic, entries, cheapest paths to what we have; what is still open in the lane of a team: the breach (`OpenBreach`), the chokes (`OpenChokes`) |
| 3 | `TacticTM` | team | the front line; whether, against whom, when and with how much force: the phase of the army (line, gather, advance, arrive, retreat), the target of a push, its start and end, fight or go back, who may pass the line, where the team may work, the place that the army has won; which enemies are a leak in our land, how many raiders their group wants, where it waits and to which leak it goes |
| 3 | `SignalsAM` | ally | the register of the engagements of the alliance: who took what (the cells taken by each team: `Claim`, `Owner`; the points of the front line, the spot of a push and the commander that expands: `PushAt`, `CommanderAt`; where the group of raiders of each team is: `GuardAt`; the cells where the scouts of each team go: `ScoutTo`), and, only for the black box, the base and the builders of each team (`TeamBase`, `TeamBuilder`). No choice in it, no turn of its own |
| 4 | `BuildersTM` | team | which builder does what and how: the first intent of `ManagementTM` and of the labs (`toBuild`) that it can do, the place of `PlacementTM`; the roles and the posts of the builders |
| 4 | `CommanderTM` | team | the choices of the commander: its steps after the opening, a card for each commander, the point it gives to the front line, whether it follows a push, its place with the army, where it may work, its job at each step, when and where it flees. `CommanderB` asks it and gives the orders. It chooses the target of the dgun, in its one turn (`LookDgun`), and when it may cloak |
| 4 | `LabsTM` | team | which lab, when, and what it makes; the options of the labs and of the lots, their scores (`Intents`, `Pick`); the metal spent; the level 2; the batches of the labs; which unit a lab makes and how many, which builder |
| 4 | `NanosTM` | team | which nano turrets reclaim, and what (the old energy of level 1). `NanosB` gives the orders. No turn of its own: `ManagementTM` calls it at the end of its turn (`Watch`) |
| 4 | `MilitaryTM` | team | the army: who goes and where it stands: the squads, the posts, the places on the line, on an arc, of the line that goes back, of who waits; who is called to a fight, who is of the group of raiders and how it goes to a leak; the wounded, the supports, the scouts, the air. It asks `TacticTM` the state and the target of the army and tells it what happens |
| 4 | `StaticTM` | team | the armed towers: whether to make one, which one and in what cell, for who builds and asks (a static, an expander, the builder of a victory, the commander): the vote of the towers of the ground, one heavy at a time, the antiair towers (from the first plane, not a drone, or lab of planes, of the enemy seen: which one and where by the post of the builder); how far a tower goes from the others (`TowerRoom`). The radars and the nano turrets of the front are not here |
| 4 | `PlacementTM` | team | where: the metal spot, the place near what, the exact place in a cell, the next radar |
| 4 | `BuildingsTM` | team | of the family of `PlacementTM`: the register of the places: the cells opened for a role, which places are free, promised or taken, where an order failed, the extractors on the spots; it answers questions ("the free places of this kind in this cell"). The buildings that exist are the cards of `AlliesAM` |
| 4 | `ManagementTM` | team | what the team does with its economy: extractors, energy (which, when), storages, converters, nano turrets (`Intents`), the order of the economy of level 2 (`T2EcoJobs`), the opening |
| 5 | `BuildersB`, `CommanderB`, `LabsB`, `NanosB`, `MilitaryB` | behaviour | a builder, the commander (a `BuildersB` with waits of its own, and the orders of its cloak and dgun), a lab, a nano turret (it patrols, so it helps, repairs and reclaims), a unit that fights: their events go to their module, their orders come from it. `MilitaryB` is the one place that gives an order to a unit of the army, with its timeout, and the last look at the line (`Gate`); it reads the engine for its unit |

The files of a module, methods of its class. Its first file has its name:

- level 0: `grid_gm.lua`, `army_gm.lua`, `map_gm.lua`, `zones_gm.lua`, `path_gm.lua`, `build_gm.lua`, `places_gm.lua`, `lots_gm.lua`; levels 1 and 2: `enemy_am.lua`, `allies_am.lua`, `damage_am.lua`, `scouted_am.lua`, `economy_tm.lua`, `eco_am.lua`, `control_am.lua`, `static_am.lua`;
- level 3: `tactic_tm.lua`, `signals_am.lua`; level 4: `builders_tm.lua`, `commander_tm.lua`, `labs_tm.lua`, `nanos_tm.lua`, `military_tm.lua`, `static_tm.lua`, `placement_tm.lua`, `buildings_tm.lua`, `management_tm.lua`; level 5: `builders_b.lua`, `commander_b.lua`, `labs_b.lua`, `nanos_b.lua`, `military_b.lua`.

The other files of the modules that have more than one:

- `EnemyAM` and `AlliesAM`: `players.lua` is their base class (a card for each team, a line for each new thing, and which teams are dead: `DEAD`, [below](#the-register-of-the-units); the base of a team, ours or of the enemy (`Base`, order 102): the middle, by their metal, of its fixed buildings known that do not shoot, and of its start, worth a commander, until its place was in our sight; the base alive closest to a point: `ClosestBase`, and the middle of them: `MiddleBase`).
- `EnemyAM`: `enemy_threat.lua` (where the enemies shoot: `THREAT_STATIC` by the events of the buildings, `THREAT_MOBILE` a layer a step, in `UpdateThreat`; what a unit risks in a cell, which towers cover a point: `TowersAt`, `TowerOver`, `TowerMayCover`, what a road costs, how far a mobile enemy fires on the ground: `GroundRange`, how far back a line is out of their range: `BackDepth`), `enemy_blobs.lua` (the lumps: the immobile ones when they change, the ground at every turn, the air and the submerged a layer a step, in `UpdateBlobs`; `BlobThreat`, `ArmedMetal`, `ClosestBlob`, `Side`).
- `AlliesAM`: `allies_cover.lua` (what our turrets cover: `COVER`, that changes at once with a turret finished, given, taken or dead, by its event, or by the count for one with no event; `Covered`, `CellDefence`, `RadarDistance` and `TowerDistance`), `allies_purpose.lua` (the units of a team of SGO by purpose, alive or in a lab: how many, their metal, by type).
- `ControlAM`: `control_quota.lua` (the territory by the closest building, the lane of a team: `LaneCode`, what is held: `Held`, the quotas of the teams and of the alliance, `Quotas`, that only reads: the extractors held are counted at every turn, `lookMex`, the cells held a part of the map a step, `areaStep`; the balance, who may fire at a point: `MetalAt`, `FoesAt`, `MayFire`, `RatioAt`, `LocalRatio`, the metal and the level of the armies of the two sides, the army of a team over the one of an enemy team: `ArmyRatio`, and over the two together: `ArmyShare`, the metal due to a team, what the metal spots give with extractors of level 1 over the alliances and our teams alive: `MetalDue`, the boldness of each team: `lookBold`, that makes it, and `BoldNow`, that reads it, the estimate of a fight by force, circle and layer: `Estimate`, and the mobile enemies out of it that are closer than us: `CloserEnemies`), `control_safe.lua` (if a builder may work at a place and go there: `SafeAt`, `SafeTo`, and by what road: `SafeRoad`; if it holds where it is: `StayRatio`, and if an enemy tower covers the base of its team: `LookHome`; the commander: `Strength`; the threat on what is ours: `BaseThreat`), `control_known.lua` (how much we know of the enemy: `KnownPart`).
- `StaticAM`: `static_reach.lua` (where a bot of the enemy comes), `static_open.lua` (what is open in the lane of a team: `OpenBreach`, `OpenChokes`).
- `TacticTM`: the files `tactic_*.lua`, [below](#the-files-of-the-army).
- `LabsTM`: `labs_score.lua` (the options, their weights and inputs, the intents, the lot a lab picks: `Pick`; the metal spent: `CountSpent`; its turn: `ChoiceTurn`), `labs_composition.lua` (which unit a lab makes for a lot of the army or of the scouts, and how many: `Choose`; first a share of mobile artillery, `artilleryUnit`; which builder: `Builder`), `labs_roles.lua` (the kind of a lab, land, air or water: `LabKind`; the labs of a kind), `labs_choice.lua` (which lab the team builds: `FirstLab`, `NewLab`, chosen again at every `ChoiceTurn` while no lab of ours reaches the targets; when a builder is due: `BuildersDue`, `BuilderBatch`; when a lab makes no rez yet: `RezWaits`; the scouts of the opening: `ScoutBatch`; the lots of a lab of planes: `AirBatch`), `labs_t2.lua` (the levels 2 and 3: the advanced lab, its first batches, the gifts to the allies, the T1 lab made again, the engineers, the mobile radar, the lab of level 3). The last three have the inputs of the options that are theirs (`labRoleQuota`; `newLab`; `t2Labs`, `t2Due`, `t2Building`, `baseDanger`). The option `batch:rez` and its input `rezLack` are added by `military_rez.lua` (`AddOption`, `AddInput`).
- `StaticTM`: `static_vote.lua` (the vote), `static_big.lua` (one heavy at a time), `static_air.lua` (the antiair).
- `PlacementTM`: `placement_places.lua`, `placement_spots.lua`, `placement_radar.lua` (where the next radar goes: `RadarPlaces`).
- `BuildersTM`: `builders_static.lua` (the jobs of a static builder), `builders_posts.lua` (the posts of the builders, who helps whom), `builders_victory.lua` (the builder of the place won by the army).
- `MilitaryTM`: the files `military_*.lua`, [below](#the-files-of-the-army).

Files that go with a level but are no module: `army_exceptions.lua` (unit data that `ArmyGM` reads wrong) and `faction_lists.lua` (the buildings of each side, and the kind of each), with the primitives; `openings.lua` (the options of the opening, as data), with `ManagementTM`; `order_queue.lua` (`OrderQueue`, every queue of commands to a unit, below), with the behaviours.

Out of the levels: `toolbox.lua` (helpers with no state), `utility.lua` (`Utility`, the engine of the scores, below), `chooser.lua` (`Chooser`, the base class of `ManagementTM` and `LabsTM`: the options, their inputs, their scores, the intents; an input of the other one is asked to it (`Input`), not worked out again), `schedule.lua` (the calendar), `boot.lua`, `ai.lua`, `modules.lua`, `behaviours.lua` (which behaviours each unit gets), `behaviourfactory.lua`, `SgoUnitHandler` (in `modules.lua`: the `UnitHandler` of the framework, that tells every unit its events, without its `Update`), and the tools `DebugGM` and `Profile` (`profile.lua`). No decision of the game reads `DebugGM`: with `REGISTER_COMMAND` and `BLACKBOX` off the game is the same.

### Who calls whom

- A choice goes down. `BuildersTM` takes the intents of `ManagementTM` and `LabsTM` and asks `PlacementTM` where; for an armed tower it asks `StaticTM`, that gives the place promised and the tower (`LineTower`, `PushTower`, `PairTower`, `BaseTower`, `Antiair`; the commander `AreaTower`, `RetreatTower`); `LabsTM` picks its lot (`Pick`) and its units (`Choose`, `Builder`). The behaviour gives the order.
- `TacticTM` and `LabsTM` read each other: a lab of level 2 under way, not one only taken by a builder, stops the pushes (`Input`: `t2Building`); a lab of level 3 under way does not; the labs ask what the group of raiders lacks (`GuardLacks`), and `TacticTM` how many they make (`RaidersMade`) and where the labs of the land are, for the road of the army (`Labs`, `LabKind`). The choices of `LabsTM` (`ChoiceTurn`: inputs, intents, the gift) have no entry in the calendar: the turn of `TacticTM` calls them, once the line is made, so that `BuildersTM` reads in its turn the intents of the same round; the entry of `LabsTM` (the labs that wait or try again) comes after the builders. `TacticTM:UnitBuilt` tells `LabsTM` the metal spent (`CountSpent`), before `BuildersTM` hears the event and may ask the intents.
- An outcome goes up, to who owns the thing it speaks of: a unit, its card (level 1: the flight of a builder, `AlliesAM:SetFled`); a place, the register of the places (`BuildingsTM`); a push or a leak, `TacticTM`. `BuildersTM` reports a build order that the engine dropped, or that the outbox refused twice, or a builder that is stuck on its way (`BuildingsTM:Failed`, the place); `PlacementTM` a place for a nano turret that could not be taken. A place where an order failed is the last choice of every builder: `BuildersTM:assign` gives it only to one left without a job, in a second round (`BuildingsTM:LastChoice`), first the places where the orders of that builder did not fail (`TRIED`), then all: it tries them in turn. What was looked for in the first round and had no place (an antiair point, a tower of the commander) is looked for again in the second. The mark goes when who failed finishes a building of its own, dies or is given away, when a building of the alliance is finished or dies within a cell of the place, or when one of ours is begun on it. `MilitaryTM` keeps a trace of its failures, with the force, what was known of the target and the metal lost. What the engine tells (a unit dead, a building finished) is read from the perceivers.
- The pairs of deciders that read each other, besides `TacticTM` and `LabsTM` (above):
  - `BuildersTM` and `CommanderTM`: the step of the commander, for its post and role (`Step`), and if it flees (`Flees`, `FleesAt`); whom to follow, the jobs that it shares with the builders (`t2Mex`, `leads`, `intentJob`, `expanderMex`, `frontNano`, `frontTower`);
  - `BuildersTM` and `LabsTM`: which lab to build, which builder is a gift (`Intents`, `FirstLab`, `T1Again`, `T3Due`, `GiftOut`), and if our advanced lab is under way (`Input`: `t2Building`); the builders alive, the side, if the first builder of level 2 has started its extractors (`LIST`, `LegalBuilders`, `FACTION`, `FirstT2Over`);
  - `BuildersTM` and `ManagementTM`: what to build, if the opening is over (`Intents`, `RoleEnergy`, `OpeningJobs`, `OpeningOver`, `OpeningRefused`, `T2EcoJobs`, `YardFree`, `Yards`); who can play the opening, who is far from the base, who works on a nano turret, if a builder can make the lab, and that there is none, how many of the first builders are out (`Commander`, `LegalBuilders`, `FarFromBase`, `builderOf`, `MakesLab`, `LabGone`, `Crew`); if the first builders were all out (`CrewOut`, for `MakesLab`), who has the eco of level 2, the big yards (`holder`, `LIST`);
  - `BuildersTM` and `MilitaryTM`: the wrecks for an engineer, where to follow a push (`RezCell`, `PushRepair`); the builders to cover (`LIST`);
  - `BuildersTM` and `PlacementTM`: where to build (`Mex`, `Mex2`, `Place`, `PlaceNear`, `LabPlace`, `RadarPlaces`, `RadarGap`); the type of the builder (`FACTION`);
  - `BuildersTM` and `StaticTM`: the tower (`PushTower`, `LineTower`, `BaseTower`, `Antiair`), a tower left under way (`classOf`, `bigLine`); who may make a tower (`mayDefend`), if it would flee at the place of an antiair (`fleesAt`), the type of the builder (`BUILDER`);
  - `BuildersTM` and `TacticTM`: where the team may work, where no extractor is taken, what is beyond the line, the place that the army has won (`MayWork`, `MexShut`, `Beyond`, `InLane`, `WON`); if a builder may come there, the side of the team, a radar on a leak (`VictoryBuilder`, `FACTION`, `LeakRadar`);
  - `BuildingsTM` and `TacticTM`: which spots are allowed by the line (`MayWork`, `BoldReach`, `BehindLine`, `InLane`); the spots and the geos not ours, for the vote of the army, and when they are taken (`OpenSpots`, `OpenGeos`, `SPOT_STATE`);
  - `CommanderTM` and `MilitaryTM`: the middle of the army (`LINES`); if the commander is with the army (`WithArmy`), only for the line `push` of the black box;
  - `CommanderTM` and `StaticTM`: the tower to make (`AreaTower`, `RetreatTower`); how far the commander may work, if it follows a push (`MayWork`, `Pushing`);
  - `LabsTM` and `ManagementTM`: each asks the other the inputs that are not its own (`Input`); if the opening is over, why the lab waits in it, if the lab of level 3 may start (`OpeningOver`, `OpeningPause`, `YardFree`); if there is no lab at all (`T1Again`);
  - `ManagementTM` and `NanosTM`: the turn of the nano turrets (`Watch`); the levels of metal and energy (`Input`);
  - `LabsTM` and `MilitaryTM`: how many units, and of what kind (`ScoutWant`, `Force`, `RezWant`, `RezLack`, `AirWant`, `AAWant`, `Known`); what is already ordered (`Labs`, `Queued`, `Rez`, `Scouts`);
  - `MilitaryTM` and `TacticTM`: the line, the phase of the army, the push and the leaks (`Line`, `ClosestHome`, `phase`, `behind`, `PUSH`, `LEAKS`), who may pass the line (`MayGo`, `MayCallOut`), which attacks the army answers (`Answers`), if a block is on its way to the army (`BLOCK`), and, only for the black box, the units of the target of a line (`leakMark`, `leakKilled`); the force and how the fight goes (`LINES`, `SQUADS`, `Estimate`, `armyMetal`), what `TacticTM` tells for a line to keep (`LineAnswers`, `PhaseFight`, `ClearCounts`), the group of raiders (`GuardForce`, `GuardMiddle`), the units and the way of the block (`ClosestFirst`, `BlockGoes`, `BlockArrives`, `LineMetal`);
  - `PlacementTM` and `StaticTM`: if a tower has room at a place (`TowerRoom`); the place of a tower (`PlaceInCell`, `PlaceNear`, `PlaceInLab`, `NearBase`);
  - `StaticTM` and `TacticTM`: the cells that the vote may take (`InLane`, `MayWork`, `LineCells`, `BehindLine`); if a building is a tower (`IsTower`), only for the line `tower` of the black box.
- The ones that read another and are not read by it:
  - `BuildingsTM`, how many buildings there are of a type, the places and the spots: by `BuildersTM`, `CommanderTM`, `LabsTM`, `ManagementTM`, `MilitaryTM`, `NanosTM`, `PlacementTM`, `StaticTM`;
  - `CommanderTM` reads `TacticTM`: the phase of the army and the push, the line (`Out`, `behind`, `retreats`, `PushAdvantage`, `BehindLine`, `ClosestFront`); `PlacementTM`: the next radar (`RadarPlaces`);
  - `LabsTM` reads `PlacementTM`: the place of a lab (`LabSite`);
  - `PlacementTM` reads `TacticTM`: where the team may work (`MayWork`, `MexMayWork`, `BoldReach`, `BehindLine`, `ClosestFront`), and where the roads to the free and safe spots start (`roadStart`);
  - `StaticTM` reads `MilitaryTM`: the line of the army that goes back (`backPoints`);
  - `TacticTM` reads `ManagementTM` only for its drawing.

### Where the code does not follow the levels yet

One line for each thing.

Perception:

- `PathGM`, a primitive, asks the engine if a square is free now (`Spring.TestMoveOrder`, with the objects on it) when it looks for a free one (`NearestFree`, a waypoint on a lab).
- `DamageAM` asks `EnemyAM` which teams are enemies (`ENEMY_TEAMS`, set at `Init`): a perceiver that reads another.

Decision:

- The outcomes but the flight of a builder stay where they are (the big towers, the strikes, the lots, the gifts).
- `ControlAM` compares the armies by three formulas: the advantage of `LabsTM` (`ArmyRatio`), the part of the advanced lab (`ArmyShare`) and the one of the boldness (`Armies`): which one is right is not decided.
- The air has no pair of its own, it is in `MilitaryTM` and `MilitaryB` (the air is off).
- Not every choice goes by weights and thresholds; the opening does.
- The deciders read the engine themselves for some things of their own units (where a unit is, its health, if a building is finished, the units there when the AI starts), for the starts of the teams, and `LabsTM` for the units of an ally that may get a gift (`labs_t2.lua`).

### What stays in the deciders

Choices, thresholds and the state of the module itself, also where another decider reads them; and the accounts born and used inside one module.

- `TacticTM`:
  - `InLane`, `InArea`: one line over `ControlAM` (`LaneCode`, `Held`);
  - `MayWork`, `MexMayWork`, `MexShut`, `BoldReach`, `Beyond`: permissions, from the line and the state of the army;
  - `voteCells`, `Trust`, `enemyArrival`: the vote of the target and the trust in what is known of it, on `StaticAM`, `StaticTM:nanoItem`, `ScoutedAM` and `EnemyAM`; `pushEstimate`: for the commander only (`PushAdvantage`), on `MilitaryTM:Estimate` and `ControlAM:CloserEnemies`;
  - `readAt`, `readHere`, `readLine`, `readHome`: the count by which the army goes back, is on the line again, starts and ends a push, on `ControlAM:LocalRatio`, `Advance`, `BoldNow` and the metal killed and lost of the line;
  - `needAt`, `holdAt`, `linePressed`: the metal over which a force wins at a place, for the block that goes to the army, on `ControlAM:LocalRatio` and `FoesAt` with the seconds of its way, `Advance` and `BoldNow`; `lineAlone`: if who is on the line wins there alone;
  - `GuardLacks`: the metal of raiders that their group lacks, under the wall;
  - `foesIn`: if the place of the target is won, on the lists of `EnemyAM`.
- `MilitaryTM`:
  - `ScoutWant`, `RezWant`, `RezLack`, `AirWant`, `AAWant`: how many units are wanted, thresholds of choice on its own units; `Known` is the last answer of `ControlAM:KnownPart`, kept for `ScoutWant` and read by `LabsTM`;
  - `Force`: the sum of its own squads;
  - `backPoints`: where the army stands when it goes back, from the line, the base and `EnemyAM:BackDepth` (the enemies remembered too); `underFire`: if somebody fires there, used there only;
  - `lineEnemy`, a list in order and not the closest one, and `enemyNear`: the contact of a line and of a squad, used there only;
  - `lineWeights`, `BlobCosts`: how the metal spreads on the line, which cells a scout avoids, by all the metal of a lump;
  - `foeDistance`, `knownFoes`, `BoomValue`: the rally point of the planes and the strike, used there only.
- `BuildersTM`: `FarFromBase` (from `AlliesAM:Base` and the places of its own builders), `fleesAt` (`ControlAM:StayRatio` with its threshold), `mayDefend` (which builder makes which tower where): rules of choice.
- `BuildingsTM`: `Spots`, `OpenSpots`, `OpenGeos`, `FreeGeo`: from its register, the places that failed and the line; who has a spot they ask `EcoAM`.
- `PlacementTM`: `RadarPlaces`, `pushRadar`, `RadarGap`: the choice of a place.
- `StaticTM`: `TowerRoom`, a rule of choice, that leaves out the builder that asks.
- `LabsTM`: `lookAround`, the targets that its units are weighed on, used there only; `t2Building`, `T3Labs`: the labs of the team; `baseDanger`: `ControlAM:BaseThreat` over its force, with its threshold.

### The files of the army

The army has four roles. `EnemyAM` perceives (for the alliance), `TacticTM` decides (whether, against whom, when, with how much force), `MilitaryTM` places (who goes, and where), `MilitaryB` executes. The missions left are of units that go alone (the scouts, the air): the core of `MilitaryTM` does not name them, it asks their fields and hooks (`MISSION.*`).

The files of `MilitaryTM` beyond `military_tm.lua`:

| File | What it holds |
| --- | --- |
| `military_intercept.lua` | the group of raiders: who is in it, its row, how it hunts a leak; the scout that sees a leak |
| `military_air.lua` | the air of the team (order 77): the planes alone, hidden or line mode, the rally point, what the lab of planes makes, the patrol of the line of the fighters; the antiair of the enemy, the stop of the air |
| `military_bomb.lua` | the strike of the hidden mode (order 77): the whole group from the rally point against the building worth the most, explosions included |
| `military_scout.lua` | the mission scout: every scout alone to the cell of the best score; radar planes, sweeps, prey |
| `military_engage.lua` | the contact of a squad, its fight (its circle, what it asks `ControlAM:Estimate`), a squad that forms and is attacked |
| `military_squads.lua` | the squads: members, a squad that forms and its rally point, its order, one to each unit |
| `military_supports.lua` | the supports: which units, waiting at the rally point, the radar behind the army, the rez on the wounded of the line and on wrecks |
| `military_escort.lua` | the lines: the posts, the places on the line, of the push, of the line that goes back, of who waits, of the block that goes to the army; who is called to a fight |
| `military_repair.lua` | the wounded: to a nano turret, and back; the ones of the line that a rez heals where they stand; the step back out of a range (not of the group of raiders) |
| `military_rez.lua` | the rez: how many, in which cell of wrecks, behind the army |
| `military_over.lua` | the lines `beyond` of the black box: who is beyond the line, why |

The files of `TacticTM` beyond `tactic_tm.lua`:

| File | What it holds |
| --- | --- |
| `tactic_line.lua` | the front line of the alliance, the section and the lane of each team, where the team may work; the points of a place won and of the commander move only the line of their own team |
| `tactic_push.lua` | the phase of the army and its counts (`newPhase`), whether there is a fight; the gather, the start, the change of target, the end; fight or go back; who may pass the line (`MayGo`) |
| `tactic_reinforce.lua` | the block that goes from the line to the army that is out: whether it goes, who is in it, when it is over |
| `tactic_target.lua` | the target of the army: the cells in the race (`raceCells`), their vote, 14 items (`voteCells`), the look at the first ones (`mayTake`), the trust in what is known, the vote on the march (`marchVote`) |
| `tactic_leak.lua` | which enemy groups are a leak in our land, where the group of raiders stands with one lost, when a leak ends |
| `tactic_guard.lua` | the group of raiders: how much metal of them it wants (`guardWants`), which leak it goes to, where it waits |
| `tactic_victory.lua` | the army has won its target: when, how long it waits there (`WON`), why it is over; if the units on the line alone would have a target, only for the black box |

### Queues of orders

A queue of commands to one unit (`"2-1"` of `game:GiveOrder`) travels in one message of the outbox, which holds at most 20 records (`ORDER_RECORDS` in `order_queue.lua`; the framework gives no constant for it). Every queue of SGO goes through `OrderQueue.Give`: it sends the first 20 commands and keeps the rest in the behaviour of the unit, and `OrderQueue.GiveRest` sends the next part when the unit is idle where the part ends. A road is never thinned out. An order that the outbox refuses (`GiveOrder` returns false) is not counted as given: the squad or the unit keeps no order, timeout or phase from it, and a line `[SGO order]` says who and what. A build order refused is given again once (`BuildersTM:check`): refused twice, its place counts as failed.

The engine drops a build order on a blocked place without a word, and one still on its way looks the same: no command. The orders of a team arrive in the order they are given, so `BuildersTM:dropped` asks with a marker (`BuildersB:Mark`): when the build order is not there, a `WAIT` with the frame of that order goes at the end of the queue of the builder, once an order. The marker there without the build before it: the engine dropped it, and the place counts as failed. No marker yet: the order is on its way, however long it takes, and the builder keeps its job and its place. The next order of the builder takes the marker away.

## The pace

SGO does not use the scheduler of the framework: `SGO.MScheduler` (`ai.lua`) is empty, so every module gets `Update` in every frame, and `schedule.lua` wraps the `Update` of the modules in `SGO.SCHEDULE` (`ai.lua`) so that each entry runs only in the frames of its period. The pace of a module is the same with one SGO or eight.

- An entry is a module, a method and a period in frames, from 8 up (`Schedule.MIN_PERIOD`). A module can have more entries, each with its period. A module out of the table runs every frame, if it has an `Update`.
- The behaviours have no `Update`: they act on events. So the units are not walked at every frame: `SgoUnitHandler` (`modules.lua`) has the empty `Update` of `AIBase`, and the framework calls no module that has that one. A behaviour that needs an `Update` would not get it, nor `Activate`, that the framework calls in the same round.
- An entry runs when `(frame + phase) % period == 0`. The phase comes from the order of arrival: the objects in the order of the loader (global, ally, team), the entries in the order of the table; the k-th entry of a period runs in the frames that leave k. Two entries of the same period, of one team or of two, share a frame only when there are more of them than frames in the period.
- There is no limit of time: a frame runs all the entries that are due. With `DebugGM.LINES.schedule` on, a line `[SGO schedule]` every minute gives the most turns and the most milliseconds of the calendar in one frame, and the totals of that minute.

| Period (frames) | Entries |
| --- | --- |
| 57 | every module of the table, `EnemyAM:UpdateThreat`, `EnemyAM:UpdateBlobs`, `MilitaryTM:Plan` and `MilitaryTM:React` |
| 15 | `MilitaryTM:Hunt`: a new order to every raider that hunts a leak already; who goes, to which leak and how many are of the turn of 57; before it, every scout with a danger new to it picks again (`scoutAlarms`) |
| 8 | `CommanderTM:LookDgun`: an enemy that comes in the range of the dgun is not waited for a whole turn; with none that may be near it asks the engine nothing about the enemies nor the allies |

One pace for all but the hunt and the look of the dgun: 57 frames, the turn of the 8v8 when the turns went one module a frame, now the same with one SGO or eight; the phases put the entries one after the other. Periods of their own for the modules (the perceivers at 15 and 30, the deciders at 60, `EcoAM` at 150, `MilitaryTM:React` at 15) were tried and taken away: in six 4v4 games of 30 minutes a side, against the same code at 57, the games still open at minute 30 were 4 and 5 of 6 against 6 of 6, the builders lost at minute 20 9,600 and 8,450 metal against 4,270, the mean army at minute 20 5,562 and 5,916 against 7,448, the metal made by minute 30 47,886 and 42,635 against 56,398; in two 8v8 games 0 of 2 open against 2 of 2. The time of SGO was the same (62 s against 67 s a game).

Work done a little at a time keeps its own clock: `Schedule.Steps` gives the steps owed since the last call, a step every `Schedule.STEP` frames (57), whatever the period. The rounds of `EcoAM`, `ControlAM`, `AlliesAM`, of the threat and of the blobs of the air and of the sea of `EnemyAM` go by steps, and so do the retries of `BuildersTM` and the picks of the scouts.

The front line is looked at in the turn of `TacticTM`, before the inputs of `LabsTM` (`lineTurn`), and before that by whoever asks for it (`Line`, `LineCells`, `Ahead` and what goes by them): made again only if what it is made from changed, so who asks never reads an old one. What is kept from the last time it was made and is read without asking (`enemyX`, `enemyZ`) may be up to a turn old. The lengths on foot under `Advance` are looked at in the turn of `ControlAM`, and so are the signals of the boldness of every team of SGO (`lookBold`): who reads it (`BoldNow`) makes nothing again.

The army has two turns, and the raiders that hunt and the scouts in a new danger one more (`MilitaryTM:Hunt`). `MilitaryTM:Plan` does the army (the lines, wounded, supports, the hooks of the missions) and the turn of every squad not in contact. `MilitaryTM:React` turns only the squads in contact (`inContact`: hit since the last turn, or at it an enemy near or who hit it still there with one of its units in range, `lookContact`). One order a squad a turn. `MilitaryTM:OrderSquad` does not give again the order that a squad has (same command and point, same units, no order of another kind since, its timeout not past and not earlier than the new one): `same_orders` in the military summary counts them.

## The register of the units

`AlliesAM` is the one perceiver of the units of the alliance. It has a card for every unit of every team of the ally team, SGO or not:

- `id`, `team`, `defId`, `UNIT` (of `ArmyGM`), `finished`, `given` (it came from another team), `dead`;
- for a building, `x`, `z`, its cell `INDEX` and its footprint `halfX`, `halfZ`, read from the engine once, when it comes. A mobile unit has no place in its card: who wants it asks the engine;
- for a unit that a lab of a team of SGO makes, `purpose` (what it was ordered for) and `purposeTeam`, told by `LabsTM` (`SetPurpose`, `PurposeGone`);
- for a builder of a team of SGO in flight, `fled`, from where `fledX`, `fledZ` and since when `fledFrame`, told by `BuildersTM` (`SetFled`, `FledOver`; `BuildersB` calls `FledOver` too when it starts): the order is given, so it is a fact.

The cards come from the events `UnitCreated`, `UnitBuilt`, `UnitGiven` and `UnitDead`. An ally module hears the events of every unit of the game, of humans and other AIs too. The count of one team a step makes the register right without them: a unit counted with no card gets one, a card whose unit no count of the round found goes. The count also makes the metal of the allies by cell (`ALLY`, `OWN`). An ID that the engine gives again after a death gets a new card.

The modules after `AlliesAM` in `modules.lua` (all the ones that hear these events but `EnemyAM`) hear an event after it, so the card is already right. A dead unit leaves the lists at once; its card stays readable, with `dead` true, until the next turn of `AlliesAM`.

A team is dead (`DEAD`, `players.lua`) when it has no mobile unit, builder or army, and no lab (`ArmyGM.LIVING`, `Players:hasLiving`): one left with only towers (and the drones that they launch), extractors, walls or mines is dead; one that has such a unit again is alive again, and takes back its cells that no other team took (`SignalsAM:TeamBack`). `AlliesAM` looks at our teams, `EnemyAM` at theirs, at every turn, and every module asks that one test: the base of a dead team is no target and no side of the enemy, and the army of an enemy team on average leaves it out.

| Reading | What |
| --- | --- |
| `Unit(id)` | the card of the unit, nil if none |
| `List(team, key)` | the cards of the team with the key: a `category` of `ArmyGM`, or `BUILDING`, `ARMED`, `RADAR`, `UNFINISHED` |
| `BuildingOn(x, z, halfX, halfZ, skipTeam)` | a building of another team whose footprint overlaps |
| `InRadar(x, z)`, `Radars` | a radar of the alliance, built or under way, reaches the place (`LabsTM`, for the places out of radar; `MilitaryTM`, for a line of the black box); how many there are |
| `Promise`, `Unpromise`, `PromiseOn` | a place a builder of the alliance goes to build on, until it is there or its job ends, with the type of what it goes to make (`StaticAM`, for the cells that a tower closes) |
| `TeamCovers`, `Planned`, `Covered` | a tower of a team, built or under way, reaches the point; one that a builder of the team goes to make will; one of the two, or a tower of an ally |
| `CellDefence`, `RadarDistance` | the metal that defends a cell, how far the closest radar is, with what the builders of the team go to make |
| `TowerDistance` | how far the closest tower of the ground of the alliance is, with what every builder goes to make, or only the finished ones |
| `HasFinished`, `FusionAlive` | the team has a building of the kind finished; a fusion of the kind, of any side |
| `Near`, `StripMetal` | our units near a point, and their metal in the strip of a shot of the dgun |
| `Fled`, `FledFrom` | a builder of a team of SGO is in flight; from where, and since when |
| `TURRET_LIST`, `LAB_LIST` | the armed buildings finished, the labs built or under way (who asks `PathGM` for a road gives it this list; `StaticAM` defends the ones of the teams of SGO) |
| `PurposeOfUnit`, `Alive`, `Scouts`, `Fighters`, `Builders`, `Rez`, `ArmyMetal`, `ArmyOfLevel`, `ArmyByUnit`, `AntiairMetal`, `ArtilleryMetal`, `AirMetal` | the units of a team by purpose, alive or in a lab, but of `ArmyOfLevel` only alive (the ones ordered to a lab are of `LabsTM`) |

The lists belong to the register: read them, do not keep them or write to them. They have no order.

The modules of a team no longer keep a copy of these units: `PlacementTM` has no towers nor buildings of its own, `TacticTM` no radars, `MilitaryTM` no nano turrets, `BuildersTM` no labs nor constructions, `EcoAM` no extractors, `PathGM` no labs nor teams. A place of ours already taken by another team of the alliance, or by an enemy building that `EnemyAM` sees, is not proposed (`EcoAM:TakenBy`). What a module still keeps is its own state: the job of a builder (`BuildersTM.BUILDERS`), the behaviours of the nano turrets finished (`NanosTM`), the batches of a lab and the spending of the team (`LabsTM`; `TacticTM` reads from the card whether the team built the unit), the places of the cells (`BuildingsTM`).

### Where a point is, for a team

`ControlAM:WhereFor(team, x, z, builders)` says if a point is, for one team of SGO, in the zone of its base, in its territory (order 83), within `BUILDER_NEAR` cells of one of its builders, or nowhere. The team tells `SignalsAM` what it holds: `MilitaryTM` the zone of its base (`TeamBase`; until it is known, the zone of the start), `BuildersTM` its builders (`TeamBuilder`). `SignalsAM` asks the engine where the builders are, once a frame. Only the black box uses it: `EnemyAM` for the intruders, `DamageAM` and `TacticTM` for their lines.

### The cells not seen

`ScoutedAM` looks at every cell once in `SWEEP_FRAMES` frames, whatever the cadence of its turns, and keeps the frame it was last seen (`Age`; a cell to explore again is made older, `Unscout`, but not for the vote of the push: `SeenAge`). `MeanAge()` is the age of the cells on average, by the last sweep: a cell older than that is old, and worth no more to a scout (`scoutTop`); a cell to explore again is made as old as that. `Unscouted()` is the mean age over the time of the game, 1 with nothing ever seen and 0 with all the map in sight: the input `unscouted` of `LabsTM`, that is 0 till the opening is over (`OpeningOver`), so that the vote gives no lot of scouts in it (the ones of the opening are of `ScoutBatch`). `Covered()` is the part of the cells that were in our sight or radar at the last look at each, corrected a cell at a time in the sweep: `ControlAM` asks it at every turn, once for the alliance, for the boldness (`lookBold`).

## The path of a decision

1. **Engine events** reach the modules, the ones of the ally team first. `EnemyAM` and `AlliesAM`, through `players.lua`, keep a card for each team and write a line `[SGO event]`, if its family is on, for each new thing: `tier`, `class`, `lab`, `eco`, `bigProject`, `energyTier`, `unknownHit`, `ecoCluster`.
2. **`ManagementTM`** (the economy) and **`LabsTM`** (the labs and their lots), team, are a utility AI each, of one engine (`Chooser`). Each option has considerations: a datum through a curve from 0 to 1. The score is their product by the weight of the option; a consideration at 0 is a veto.
   - Options of `ManagementTM`: `mex`, `energy`, `storage`, `mstorage`, `converter`, `buildpower`. Of `LabsTM`: buildings (`lab`, `lab:t2`) and batches (`batch:army`, `batch:scout`, `batch:rez`; the builders come by their cadence, `LabsTM:BuilderBatch`).
   - The weights of the options (`WEIGHTS` in `management_tm.lua` and `labs_score.lua`) and the share of the army in the metal spent (`ARMY_SHARE` in `labs_score.lua`).
   - The opening (`openings.lua`): `OpeningJobs` gives a free builder of level 1 or the commander, whoever and however many they are, its jobs by their scores (`OPTIONS`: weights by who, commander or builder, and curves). Before the lab the commander makes the extractors of the start, two energy buildings and the lab; after it (order 114, pandaro; a trial) it helps the lab, and makes energy while its storage is emptier than the one of the metal (pandaro, 27 December), till the first builder is out (`mayLeave`, for good); then it makes a light tower near the lab (`homeArea`, `tryHome`; a tower elsewhere does not count, `HomeHas`) and goes to the extractors, the radar on the one it has just made first. The first lab of the team, if it makes a scout by itself (`armlab`, `armvp`, `corvp`, `legvp`), makes its scouts before anything else (`LabsTM:ScoutBatch`; order 120, pandaro): from 1 to `Openings.SCOUTS` (5), all as likely, drawn once a team at its start. A lab without one starts with the builder (here no scout comes from its army), and so do the labs after the first. The line `openscouts` of the black box, once a team, has the number `drawn` and the scouts `born`: when the last one is out, or when the lab dies or loses its queue before. After them the lab makes its first builder at once, then a soldier before each of the others of the first `Openings.FIRST_BUILDERS` (3) (`LabsTM:BuilderBatch`), and no rez before them (`LabsTM:RezWaits`; pandaro, 27 December). The builders have no post in the opening and none expands. They do the same job together: the energy that is missing, all on one building (`assistEnergy`), else they help the lab; once `FIRST_BUILDERS` of them are out together (`BuildersTM:Crew`) they make the tower, if the commander did not make it, and energy up to `Openings.ENERGY`. No nano turret in the opening: the economy asks for it after (pandaro, 27 December). After the opening they take their posts, one eco and the others expanders (`BuildersTM:posts`); the eco makes a light tower and a radar near its lab, and makes them again if they are lost (`homeJob`). The lab waits only while the metal or the energy stalls (`OpeningPause`), and a builder just out of a lab leaves its yard before its first job (`BuildersB:order`). It is over by four factors (`LookOpening`): a lab and a tower that fires at the ground finished (`AlliesAM:HasFinished`), the energy income at `Openings.ENERGY` (40), and the first `FIRST_BUILDERS` builders out together once (`crew`: the ones that die later do not take it away); then the utility decides alone. With no lab at all and no builder that can make it (below) it is open again until a lab is finished, or until nobody is left to play it (no commander, no builder of level 1): the empty posts of level 1 wait, the ones of level 2 do not. A factor whose job finds no place in its search has no place (`OpeningRefused`; not when the job is not taken for another reason, nor while its builder is in flight or a cell was left for a threat, that passes): it does not keep the opening open, until one is promised or made. The lab is always waited for: without a place for it the opening stays open, and the commander makes what the utility of the economy asks for and tries the lab again at every job.
   - With no lab at all the lab of level 1 is made again (`LabsTM:T1Again`; an advanced lab under way is waited for): by a builder, if there is one that can (`BuildersTM:MakesLab`: not the commander, an engineer or one in flight; it builds the lab, and we have a nano turret finished, or the first builders were all out once). The first that is free takes it, of any post and level, before its other jobs, the ones that wait, help or follow at once (`makeLab`, `LabGone`), and the commander goes on with its step. If none can, the opening is open again and the commander makes what it lacks of the start (extractors, energy) and the lab.
   - The place of a lab, of any level (`PlacementTM:LabPlace`): within the build distance of a nano turret of ours that the builder reaches, tried from the closest to the middle of them and of the base; the ones of the front (cells of the role `outpost`) only if the base has none; without any, or with no room by any, the free place near the base (`Place`).
   - Level 2: one advanced lab, an advanced builder that stays ours, then one for each ally without level 2 nor a lab of it ordered (`labs_t2.lua`, `SignalsAM:HasT2Lab`), then the advanced extractors, fusions and converters in cells of their own (`management_tm.lua`).
   - The advanced lab is due (`INPUTS.t2Due`, order 119, pandaro) when four parts from 0 to 1, with 0.1 more each, make 2.7: the metal income from 80% to 120% of the metal due to the team (`ControlAM:MetalDue`), the metal stored over the storage, the nano turrets of the base from 0 to 3, and our army over ours and the one of an enemy team (`ControlAM:ArmyShare`), from a third (half of theirs) to two thirds (double). The line `[SGO t2]` has them, and the metal due (`owed`).
   - Energy or converters goes by the storage of the energy (order 109, pandaro): under 80%, energy; over it, converters. The builder of level 2 of the economy (`ManagementTM:T2EcoJobs`) asks nothing else: over, the advanced converter; under, the fusion or the advanced one, else the advanced geothermal; after either, the advanced extractors. The energy of level 1 also asks its consumption (`energyAsk`), with a fusion finished the storage under 5%; the converters of level 1 wait for 95% with an economy of level 2 alive. The energy storages, the nano turrets that reclaim and the units of the list that ask it look at 75% (`ENERGY_FULL`).
   - A builder makes the buildings of its own side (`BuildersTM:DefOf`, a kind of `FactionLists`), nothing if it is not among its build options; the counts of a kind see the ones of every side (`BuildingsTM:countIn`, `BuildingKinds`). A team may have builders of another side, given by an ally. The lab, the first builder and the army are of the side of the team (`BuildersTM.DEFS`).
   - While an advanced lab is under way the T1 labs wait only while the metal stored is less than what it lacks to be finished, its metal cost times its part not built yet (`LabsTM:T1LabsHeld`; no threshold: with all the metal that finishes it, the rest may be spent); the labs of level 2 wait by the same rule for a lab of level 3 under way (`T2LabsHeld`; one function for the two, `yardLacksMetal`), that stops no push; with an advanced lab under way no advanced solar is made (`BuildersTM:advancedSolar`); from when a builder takes the advanced lab the commander guards it, then the lab till its first advanced builder is out, and then follows that one, the T2 of the extractors (`CommanderTM:t2LabWork`); with a T2 of the extractors already there, ours or given, it follows that one.
   - One big yard at a time: a building of `YARD_METAL` metal or more that is not a tower (a fusion, the lab of level 3), under way keeps the others waiting, of any kind, and so does one that a builder goes to make, until it starts it, dies, flees or takes another job (`ManagementTM:YardFree`, `lookYards`); a second one with the metal and the energy stored over `SECOND_METAL` and `SECOND_ENERGY`, never a third. One that nobody works on is finished by the first builder of level 2 free (`BuildersTM:resumeYard`); a lab of level 1 or 2 that nobody works on, by the first builder free that may help there, before any other job (`BuildersTM:resumeLab`; by the commander only if no builder may, `labFinisher`); a medium, popup or heavy tower that nobody works on, by the first builder that would vote one (`BuildersTM:resumeTower`). With an advanced fusion alive no more normal ones.
   - Only a heavy tower, of the ground or of the air, asks the metal income (`StaticTM:held`: `HEAVY_INCOME` of its cost over its level): not held, it is not voted, and in the base the next antiair one is looked at.
   - A share of the army is mobile ground artillery (`ARTILLERY_SHARE`, 0.15 of its metal, `LabsTM:artilleryUnit`), where a lab can make it: a unit of the army of the ground with a weapon that does not fire straight (`arcs` in `army_gm.lua`: a rocket that goes up, a missile or a shell on an arc) and reaches over `ARTILLERY_RANGE` (750), no ship, none of level 3 (`UNIT.artillery`; provisional). Not while the mobile antiair lacks, nor while the group of raiders lacks some.
   - The mobile antiair is wanted for the metal of the enemies in sight that hit the ground from the air: gunships, bombers and armed drones (`EnemyAM:GunshipMetal`, `MilitaryTM:AAWant`). A drone calls for no antiair tower.
3. **`PlacementTM`** chooses the place of a building from the free ones of `BuildingsTM`, the register of the places of the same family; a building of the economy goes on the free place closest to a nano turret of ours finished (`EcoPlace`), and a cell that is full is left for the next one (order 125, pandaro); `EconomyTM` gives the facts of the economy.
4. **The builders, the labs and the army** take it from there. `BuildersTM` takes the first intent a builder can do. `LabsTM` picks its own and keeps it while it is not beaten by a margin. The units of the army take a post in the lines as they come out of their lab (`military_escort.lua`).

### The builders and the enemy

- **A safe place** (`ControlAM:SafeAt`, `SafeTo` with the road): no enemy tower known covers the place nor the road, and ours that may fire there (for the commander its own strength in their place, see the flight) are worth `SAFE_ENTER` (1.2) times the enemies that may, the ones remembered too. The extractors, the geothermals, the armed towers of the ground, the nano turrets of the front, the radars and a new outpost ask it. The jobs of a victory do not ask it while the army waits there (the tower only that no enemy tower covers its place), the antiair and the jobs of the base only that the builder would not flee there (`fleesAt`).
- **The radars** (`placement_radar.lua`, `BuildersTM:tryOutpost`), after the one of the opening: never one closer than half its reach to another of the alliance, there or promised (`RadarGap`), nor beyond the line, nor where it is not safe. The base first, if no radar covers its middle; then, of our extractors and our towers of the ground, both finished (so the line asks for them, that is made of these two) and the place of the push (`pushRadar`: just behind the line, where a radar reaches the next free spot past our side that we do not see now), the one farthest from every radar; one refused, the next (`RadarPlaces`). By the statics, between their towers, and by the commander at the front, in its area. An expander and the commander, in the opening too, make one at once on the extractor they have just made, before their other jobs, if it is far enough from every radar: asked once, and only while they are still there (`expanderRadar`). A leak lost from sight has a rule of its own (`LeakRadar`), never beyond the line either.
- **The flight** (`BuildersTM:flee`): a builder leaves before the hits, whatever its health, when ours over the enemies seen that may fire at it within `FLEE_AHEAD` (2) seconds is under 1 (`ControlAM:StayRatio`; gunships and armed drones count, bombers and fighters do not); not within `FLEE_HOME` of the middle of the base, but the commander. When the commander flees is of `CommanderTM` (`Flees`, `FleesAt`), asked by `BuildersTM:flee` in its turn. The commander (order 116, pandaro) counts only itself, no unit nor tower of ours around it: its strength is its metal x 2/3 x its health (`ControlAM:Strength`), and it leaves when the enemies that may fire at it within `COMMANDER_AHEAD` (10) seconds, a dot of the radar at the speed the engine gives, are worth that or more, or with less than a third of its health (`COMMANDER_HEALTH`) with no enemy too. The same strength, against the enemies each one counts, says if a place, a road, a job on the way (`dropLost`) and a push are good for it. It goes to a nano turret closer than home, or home, by the road with the least threat; the commander to the army if it is behind it, or home, and it calls nobody. It is back with its health full and ours at `SAFE_ENTER` where it is and at the place it left, where the enemy towers do not count. Back, it first goes on with the building of its own that it had begun, if that is still there, not finished, and the place and the shortest road are safe (`BuildersTM:takeUp`); else it waits for a job. The posts are given again then (`posts`), for the flight took its own unless it expands.
- One on its way to a place that is lost, ours (of the commander its strength) under the enemies there, leaves the job (`dropLost`).
- **The next extractor of the commander** (`PlacementTM:frontMex`; pandaro, 27 December 2026): of the ones that it may take now, by the rule of its team, one for the whole game (`commanderRule`, a line `mexrule` of the black box). `toward`, the one of every team: near it, times the cosine of its turn from the way to the closest enemy base, `COMMANDER_BEHIND` (0.1) at least: one behind or beside that way counts as one straight ahead ten times farther, much less likely, never excluded. Two more stay behind a draw that is off (`COMMANDER_DRAW`, for the release): `closest`, the closest to it, and `advance`, `ControlAM:Advance` over the distance. With the draw on each team draws its rule at its start by `COMMANDER_WEIGHTS`: `toward` 4, `closest` 1, `advance` 1. `COMMANDER_RULE` sets one for all, for the trials (1 `closest`, 2 `toward`, 3 `advance`). Only before the middle.
- **A metal spot promised to a builder** is given to no other one, also when our extractor on it dies before the advanced one is begun (`BuildingsTM:UnitDead`; order 125, pandaro).
- **The next extractor of the others** (`PlacementTM:nextMex`; order 111, pandaro): of the spots not ours that the builder reaches, the highest value, near it times toward home: (1 - `ControlAM:Advance`) over the distance. It takes it if it may: free, where the team may work, past the line only as far as the boldness lets (`BoldReach`), the place and the road safe; else it looks at the next one. A line `nextmex` at every one taken.
- **The armed towers by class** (`TowerClasses`, `faction_lists.lua`; order 96, pandaro): light, medium, heavy of level 1; popup (it hides) and heavy of level 2; airlight, airheavy, flak against the air. A tower with no class is never made (the plasma, the antiair of middle size and of long range). Who votes what is said by the role of the moment, not by the unit (`BuildersTM:Expands`): who expands only the light one, of level 2 the popup (`StaticTM:expanderTower`); a static of level 1 the medium and the heavy, never the light; one of level 2 the popup and the heavy. One heavy at a time for the team, of the two levels together, under way or with a builder that goes to make it (`StaticTM:heavyBlocked`); the others wait for nobody.
- **The tower of an extractor** (`BuildersTM:pairStart`; order 96, pandaro): who expands (an expander of level 1 or 2, a builder in the opening, the commander at that step; not the eco) takes with its next extractor or geothermal its own tower only if, from a place that covers it, the tower closes an open breach or choke (`StaticTM:PairTower`, by the vote, ahead of the line too): never one for every extractor. The two places are decided together; if the metal stored pays the tower it comes first, else the extractor, then the tower anyway (`pairJob`). The other towers of the ground are of the vote (`LineTower`).
- **No tower** (order 122, pandaro) is an answer of the vote: a tower of the line (`LineTower`) or of the commander with the army (`AreaTower`) is made only if it covers something not covered (`StaticTM:covers`: the open breach, an open choke, a way of the enemy over our section, an extractor; the items `breach`, `choke`, `tread`, `mex` of the vote). The one of the place won by the army (`PushTower`) does not ask it.
- **The antiair towers** (`BuildersTM:AntiairJob`, `static_air.lua`; order 108, pandaro): from the threat of the air (`EnemyAM:AirThreat`), a job in the list of each post, taken after a finished job of that post, never the first nor two in a row; it does not change the post. The eco: in the base near the most advanced lab, the light one, then the heavy one if the income holds it; of level 2 the flak. Who expands: beside the extractor it has just made (after its tower and its radar), the light one, of level 2 the flak; it looks once an extractor. The static: the same one, its range behind the line, between its towers of the ground, with a breach open too. A helper, the commander and one fled make none. None within twice the range of one of ours as dear or dearer, finished, under way or promised (`airCovered`), looked at on the point and on the place taken. A point where no good place is found is left till a building of ours, or an extractor or an armed building of the alliance, is finished or gone (`buildingsChanged`). A line `aatower`, with the builder, its post and its level; `event=noplace` says why a point is left (`place`, `ahead`, `covered`, `flee`).
- With the army back no extractor is taken on the line nor past it (`TacticTM:MexShut`).
- **The steps of the commander** (`CommanderTM:NextStep`, told at the top of `commander_b.lua`): it follows the T2 of the extractors only while that one has a job (`BuildersTM:leads`), else it is an expander again. From the first enemy unit of level 3 seen (`EnemyAM:T3Seen`, true to the end of the match, also with that unit dead or out of sight; order 124, pandaro) it follows the T2 of the economy, the one in the base (`BuildersTM.t2Eco`), with a job or not, and no other; while there is none, it stays home, with the jobs of the base. No rule leads to its step `front`, with the army. It changes step only with no building of its own begun (`CommanderB:busy`); to follow the T2 of the extractors it does not leave a building it took either, not begun yet (`CommanderB:taken`), and free it looks at its step before its next job (`CommanderTM:Job`). A breach of the line does not take it off that T2, nor off the advanced lab: it is of the other builders and of the army (order 108, pandaro). For the T2 of the economy, for home and for the push it leaves what it has not begun.
- **A builder of level 2 with no job of its post** waits where it is (`BuildersTM:t2Job`, a line `t2idle`); the one of the extractors, not fled, follows the static of level 2 while that one has a job, and looks at its own jobs again every `HELP_RECHECK`, a big yard that nobody works on first. The commander does not follow it meanwhile: it does not lead.
- **The dgun**: `CommanderTM` looks every 8 frames for the dearest enemy of the ground in range, no commander, where it is now, with no more metal of ours in the strip of the shot than its own (`LookDgun`, `dgunTarget`); `CommanderB` only fires (`Shoot`), and gives no second shot while one is on its way (`Shooting`: its command seen, or the dgun that loads again).

Most choices of a decider go through one engine, `Utility` (`utility.lua`): the options of `ManagementTM` and `LabsTM`, the units of `LabsTM`, the kind of a lab. A candidate is a record; a consideration is an input through a curve (`Curve`, `Consider`), the score is the weight times their product (`Score`), an input may be divided by the best of the candidates (`OverBest`); the candidates are sorted with a tiebreak (`Sort`) or drawn with weights among the first (`Draw`). These choices write one line in the same form (`ChoiceLine`): who chose, what, the score, the first three, and why (each input, its value and its result). The vote of the towers (`static_vote.lua`) and the vote of the targets of a push (`tactic_push.lua`) have a formula of their own and use only `Sort`; so does `PlacementTM` for the places. The scouts and the strike of the bombers have scores of their own; the next radar goes to the place farthest from every radar.

All the numbers of the decisions are `TEMPORARY`: a first tuning, to be measured.

## The army

Four roles, four places. `EnemyAM` (ally) perceives: where an enemy is, whether it is alive, the ones in sight this frame, the antiair seen (a memory of the alliance), and puts the enemies in lumps (the ground at every turn, the air and the submerged in turns). `TacticTM` (team) decides whether, against whom, when and with how much force. `MilitaryTM` (team) decides who goes and where it stands: it asks `TacticTM` the state (`army`) and the target (`PUSH`), and tells it what happens: how many are there (`gathered`), arrived (`pushArrives`), the group of raiders with nobody left on a leak (`LeakLineGone`), nobody left (`armyTurn`). `MilitaryB` (the behaviour of each unit) executes: every order to a unit of the army goes out of it, after the gate.

The decisions have no turn of their own: they are taken at a point of the turn of the army, called from there. In `MilitaryTM:Plan`: the leaks and the group of raiders (`leakLook`, `guardLook`) and whether the push goes on (`pushKeep`) before the posts; fight or go back (`armyFight`) in the turn of its line; the start of a push (`armyTurn`) when the lines are done.

### The line, the push, the leaks

A unit of the army takes a post on the line of the team as soon as it is out of its lab (`military_escort.lua`): with no line, at our building closest to the enemy. The army is in one phase at a time (`TacticTM.phase`): `line` (or behind it: `behind`), `gather` (a target is chosen), `advance`, `arrive` (its median point is in the cell of the target), `retreat`. Over it `fight`: an enemy known may fire where the phase looks, and `edge` there is at most twice `holdRatio`; on the line with `fight` the army holds, it neither gathers nor starts. Nobody that builds calls the army, nor denies it a target: a builder beyond the line goes by itself.

- **Who passes the line** (`TacticTM:MayGo`, asked last by `MilitaryB:Gate`): the army in a push and the block that goes to it (`Toolbox.GoesOut`), the scouts, the one that sees a leak too, and the units called on an enemy that hit a building or a builder of ours and is still within a cell of where it hit from (`EnemyAM:HitsOurs`). These go to their place at 0.8 of their range from it, not under an enemy tower, if the army answers that attack (`Answers`) and, each time they go out, wins there (`winsAt`), and only with the army on the line, not while it gathers or comes back (`MayCallOut`).
- **Fight or go back** (`tactic_push.lua`, `readAt`): one count for four decisions, always of the whole army of the line. At a place, `localRatio` is its metal as if it were there, with our towers and the allies that may fire there, over the enemies known that may, towers too; `exchange` is (the enemies there + killed) / (the enemies there + lost) since it met the enemy it has now, back too, and starts again with another one (`MilitaryTM:lineFoes`); `edge` is the two multiplied, huge with no enemy there; `holdRatio` is 2 × how far the place is between the bases (`Advance`) × (1 - the boldness). There are two steps, and each looks at one place. Ahead, where our unit with the most enemy on it is, in a push or called to a fight on the line: with `edge` under `holdRatio` all leave, to their places on the line (the state is `line`); on the line the army answers an attack only with `edge` over twice `holdRatio` at the place of the attack (`Answers`), and then all its units go (`MilitaryTM:lineFight`). The line, its cell with the most enemy on it: with `edge` under `holdRatio` all go behind it (`back`), with `edge` over twice it they are on it again. A push of the vote goes with `localRatio` at the target times the trust over twice it, and `edge` over twice it where the army is; a push ends with `edge` under it where the army is, or `localRatio` under it at the target. In between the army goes on with what it does. After a push it is on the line. The black box has a line `attack` when it answers one (`event=go`) and when it leaves it (`event=leave`).
- **The target** (`tactic_target.lua`). In the race are all the cells past the line, empty ones and out of our lane too, that our builder reaches from our lab of the land closest to the middle of the base, from the start of the team without one (`roadStart`, order 124: that middle is a mean, where a bot may not be able to stand; the free and safe spots that call a helper to expand, `PlacementTM:SafeSpots`, are asked from there too, order 125), and that were seen once. The vote is the sum of 14 items from 0 to 1, all of weight 1 (told at the top of the file). First the vote, then the look: from the highest, the first with `localRatio` times the trust over twice `holdRatio`, not ours already (`isHeld`), is the target; the others are not looked at. What we know of a cell with an enemy building does not expire; of the others the trust falls with the age of the last look (`Trust`). On the march the cells that come in sight are voted with the target, once each (`marchVote`): a higher vote that the army may take takes its place.
- **The push**. It goes once `GATHER_SHARE` (three quarters) of its units are within `GATHER_REACH` (600) of the gather point, or as far as that share reaches in a row, if farther. A unit that comes out of a lab during the gather waits on the line (`JOIN_KEY`): it is not called to the gather, nor does it make it fall (order 124, pandaro): who waits is not in the metal of the army of which three quarters must be on the line for a gather (`armySparse`, `MilitaryTM:armyMetal`). The army goes to the centre of the cell of the target; while an enemy tower covers the target, to that tower, and stays under its fire (`underTowers`, `pushPoint`). Arrived, it chooses no other target: it fights there, or wins. An advanced lab started ends it; a lab of level 3 started does not.
- **The victory** (`tactic_victory.lua`, `builders_victory.lua`; order 111, pandaro). The army arrived has won with no fight there, no damage taken nor given since its last turn, and nothing of the enemy known in the cell but planes and dots of no known type. The point of the target is then of our line, and the army waits there; who waits for the next push stays on the line without that point (`HomeLine`; order 118). The closest builder of level 1 but the eco leaves what it does and comes, the commander only with no other and not while it helps the T2 (`CommanderTM:HelpsT2`); one that has begun a building of its own is not called, the commander too, and with all of them busy it is asked again at every turn while the army waits there (order 116). The jobs there: the light tower that covers the point, then the extractors and the geothermals of the cell (an extractor that the engine refuses, as in the frame when the one on the spot dies, is asked again at the next turn, once a place), then the radar if none reaches it, all of its own side; dead or fled, the next one. It ends with a tower of the alliance finished that covers the point (`done`), a fight in another cell of the line without that point (`readHome`: on `HomeLine`, with `exchange` 1, for the army did not fight there; order 122) that who is on it would not win alone, with our towers (`hold`, `lineAlone`; order 118), or nobody that may come (`nobuilder`); with a fight there again (`fight`) the push goes on.
- **The reinforcement** (`tactic_reinforce.lua`; order 118, pandaro). While the army is out, on its way or arrived, who came out of the labs waits on the line (`JOIN_KEY`); at every turn it is looked at if a block of them goes to the army. A force wins at a place with `LocalRatio` over twice `holdRatio` there; the enemy is the known that may fire there and the one that may be there before the block (`FoesAt` with the seconds of its way: the distance over the speed of the slowest of who waits). The free are who the line can do without and still win at its cell with the most enemy (of `HomeLine`: a place won is not of the ones that they hold), the closest to the army first; all, with no enemy there. With the free the army wins: all the free go (`free`); the free are not enough but the whole line is: all of it goes (`all`); never less than half of the metal of the army, else nobody. The block goes at once, one at a time, by MOVE to the middle of the army, past the line, and does not turn back because the count changed. It has a post of its own (`BLOCK_KEY`), so the army does not count it, wait for it nor move its middle for it, until `GATHER_SHARE` of it is near that middle (`gathered`): then it is of the army. The push over first, it goes back to the line with the others. The group of raiders is not of the line: not counted, it does not go. In the black box the line `reinforce` (`go`, `arrive`, `late`, `dead`; `no` when none goes, only when its `why` changes: `nobody` waits, `weak` the whole line is not enough, `pressed` the army wins alone and the line can spare nobody, `half` who may go is less than half of the army, `busy` a block is on its way, `noline` the line has no cell, `speed` one of who waits does not move).
- **The leaks** (`tactic_leak.lua`): a leak is an enemy group past the line, till it is out of it and hits nothing of ours (`EnemyAM:HitsOurs`). The line, the push and who is on the way to the line never move for one. A group lost from sight is still a leak: a radar is asked for where it was last (`BuildersTM:LeakRadar`), till that place is in sight or on radar and empty, its units are known dead, or our group is not on it (`unseen`).
- **The group of raiders** (`tactic_guard.lua`, `military_intercept.lua`; order 112, pandaro) is the only answer to a leak, one for each team. Its quota is metal, 15 seconds of the metal income as it is now (`EconomyTM:Now`), a quarter of what comes in in a minute, whatever the enemy has (`guardWants`; order 116, pandaro): the raiders alive, the wounded too, count for what they cost, of level 1 or 2; the dead are replaced while the income lets; with the income down no more are made and nobody leaves. While it lacks some, the ones being made counted (`GuardLacks`, `LabsTM:RaidersMade`), the labs of the ground make raiders only, as many as fill the quota (the last may go over it), a lot at a time (`LabsTM:guardLot`), and a raider out of a lab joins it while the ones alive are under the quota (`guardJoin`), for good. It waits halfway between the middle of our base and the cell of our section with the least defence (`uncoveredCell`), in a row bent a bit back at its ends (`guardPlaces`), and it fights nobody there. It goes at once to a leak in our section, the closest one, what is in sight before what is lost; with none, to one of an ally if it is closer to the base of the ally than to the line, or if our group is closer to it than the one of the ally (`guardChoose`, `helpWhy`, `SignalsAM:GuardAt`): not weighed again till that is over or one is in our section. It goes whole, weak or strong, each unit on its own (`MilitaryTM:huntPlaces`): every 15 frames (order 115) a new MOVE, the place moved or not, to where it meets the enemy of the leak closest to it (`EnemyAM:ClosestOf`: position and velocity from the engine at that moment), from where it is and at its speed, if that enemy goes on as it does (`EnemyAM:MeetPoint`; one it can never meet: where it is now); with none of them in the los or on the radar, the middle of the leak as it was last known. Never an order to attack; out of the fire of the enemy towers and never beyond our line. A raider of the group that is hit goes on with what it does, wherever the group is: the step back of the units of a line out of a range (`MilitaryTM:stepBack`) is not for it, not even under a tower (order 124, pandaro). With the leak lost they stand in a row at the finished building of the alliance closest to it (`leakPoint`) and fight what comes.
- **The scout of a leak** (`interceptScout`): an armed one goes to each leak in our section, one for each: it stays as far as it sees it from (`scoutLeak`), and out of the range of the enemy towers: of one whose type is known its own, of a building of which the radar gives only the place the one of a light tower (`outOfTowers`, `EnemyAM:TowerMayCover`); it does not attack, and is not of the group.
- **The scouts** (`military_scout.lua`): each goes to the best cell whose road crosses no threat and no danger (`roadSafe`), of the `SCOUT_CHOICES` (6) best that no other scout of the alliance goes to (`SignalsAM:ScoutTo`), that are not in our sight now (`ScoutedAM:InSight`) and that it can get to; a cell where a scout of the alliance arrived was seen then, before the sweep of `ScoutedAM` looks at it (`ScoutedAM:Arrived`): the ones that the threat cuts off from it (`lookOpen`) take no place among them; a cell whose road is cut is closed to all the team as long as a threat or a danger is where it was cut (`closed`); with none, back toward the base (`scoutHome`), and at its next turn (`nextPick`: one pick a step for the team, to who picked the longest ago) the next six, till all are closed: it waits there for one to open. An armed one attacks an enemy in sight only if it hits it and nobody hits it (`hitsSafe`): the prey is unarmed or of a shorter range, and no other enemy known may fire (`ControlAM:MayFire`) at the place it fires from, looked at again as it goes. It goes on as long as, from a look to the next (`SCOUT_LOOK_FRAMES`), it is closer to its prey or the prey has less health (`aggressGains`); else it gives it up (`vain`). An enemy that can hit it, seen near it or its road, or a hit, is a danger: one that it did not know at its last pick makes it pick again in the next `MilitaryTM:Hunt`, once for all the ones come meanwhile (`scoutAlarms`); one that it knew changes nothing (`knownDanger`: its enemy met again within the circle it had when it was new is the same danger), but a hit always ends an attack. A danger lasts till every scout that met its enemy has finished its retreat, at a cell or back home (`endDangers`), or its enemy is dead; not finished as long as the scout is in its circle and the enemy is known there (`stillIn`, `EnemyAM:PlaceOf`). The danger that waits only for scouts dead, on a leak or radar planes goes to the next one that picks (`takeOver`). In the black box the line `danger`.
- **The rez** (`military_supports.lua`): the first of the team reclaims the wrecks while there are some; the others go behind the army in a push, else to a wounded unit of the line, that stays where it is (`rezHeal`), then to the wrecks.
- **The mobile radar** (`LabsTM:RadarBatch`, `MilitaryTM:radarBehind`; pandaro): one a team at most, alive, in a lab or ordered. The next batch of the lab of level 2, while the army of level 2 alive is worth 20 times its cost (`RADAR_ARMY`); dead, it is made again by the same rule. It stays behind the army and moves with it, past the line too in a push; with no army, at the rally point.
- **The artillery** stands behind the others, at 0.8 of its own range, and its range widens no circle, contact nor line of theirs (`MilitaryTM.ArmyRange`); once called it keeps the contact with a target of its fight up to its own range (`lineEnemy`).
- **The end of a fight of a line** (`turnLine`): the first turn with no enemy in contact nor coming, and all go back to their places; but as long as a called unit is on its way to a place with an enemy near (`lineHeld`) the fight stays open, with no new order nor target. In the black box ` held=` of the line `linefight` counts these turns.

A unit with no post (the opening, before there is a front) stays at the rally point, under a turret of ours near the door of the lab (`coveredRally`), and FIGHTs an enemy in contact, dots of the radar too, and goes back once there is none (`formEnemy`), but under `EXIT` it does not go to one that it does not see; attacked under `EXIT` its squad gathers at the closest place covered by a turret of ours that is farther from the enemy.

### The trace

A target that the bombers did not kill (`bomb`) goes to the trace of `MilitaryTM` (`Fail`): it is not tried again for a while, unless something changed: a force at least `FORCE_AGAIN` (2) times the one that failed, or a known value of the target that is different (`Failed`, `FailedCost`). A prey that a scout gave up is not in it: it is closed to every scout of the team (`PREY_LEFT`) until the one that gave it up arrives at a cell, or the prey is dead; if that scout dies, goes on a leak or is a radar plane first, until the next one that picks arrives (`takeOver`).

### The deadlines

| Wait | Deadline | From |
| --- | --- | --- |
| a support at the rally point | no | |
| a wounded unit at a nano turret | yes | the timeout of its order on the road (`MilitaryB:TimeoutTo`) and no other: there it stays as long as the turret is alive and reaches it, a busy one too |

### The estimate

`ControlAM:Estimate` says how many times our metal is worth the enemy's in a fight at a point; it knows no squad, and `MilitaryTM:Estimate` gives it the force of the squad, its circle and its layer there. It is the metal of the squad, but its antiair (`MilitaryTM.FightMetal`), and of our turrets whose range on that layer covers the point, over the metal of the enemy blobs within the circle (their radius too, and for the buildings of a blob their longest range) that hits it: the units seen (`KNOWN.THREAT`), the ones of the memory, by their type, and the dots of the radar that may hit it (`GUESS.THREAT`, `Toolbox.DotHits`), so not an antiair of a type known, in sight or out of it. A mobile blob in the fight counts whole. The target counts wherever it is. So the turrets have two measures: ours count if they cover the point, whatever the squad sees; the ones of the enemy if they reach the circle of the squad, where our units are. The armies of our allies do not count: the vote of a push and a squad that forms go by the team alone. What the army does goes by another count (`TacticTM:readAt`). `EXIT` is the estimate under which a squad that forms gathers.

It is not calibrated: the thresholds are to be tuned with the suite.

## Terrain and grids

- `MapGM` samples the ground of every cell and builds a **mobility network** for each movement type (`veh`, `bot`, `amp`, `spider`, `hov`, `shp`, `sub`, `air`). Two points in the same network are reachable (`Reachable`). A target is also in reach (`InReach`; order 121, pandaro) of what only swims (`shp`, `sub`: `Swims`) if it is within its range on the ground (`UNIT.RANGE.G`: the torpedoes do not count) of the water where it goes: `LabsTM` asks so for the `reach` of the vote of the labs and of the units of a lot; so a shipyard with a ship that reaches a target is not "none reaches", and does not make `NewLab` ask for another kind of lab. For the others `InReach` is `Reachable`.
- `MapGM` also keeps a finer grid (16 elmo squares) where the commander passes, with land and sea.
- `ZonesGM` reads that finer grid: zones all land or all sea, chokes between zones of the same kind.
- `ControlAM` gives each cell a territory (ours, enemy, contested, neutral) from the armed turrets, and a state to metal groups, geos and the chokes of the land.
- `StaticAM` records where the armed mobile enemies of the surface that we see pass (traffic) and the cheapest paths from there to what we have. An enemy counts once when it enters a cell, in two grids: its metal, and its metal times how close the cell was to our territory. The traffic of a cell is the second plus the damage taken there, as a share of the busiest cell, in tenths. The two grids halve in `HALF_LIFE` (5 minutes). The bases of the alliance are measured from `AlliesAM:Base`, the centre of their buildings by metal, the start without a building: for the cells in them (`InBases`, within `Toolbox.BASE_REACH`, as `AlliesAM:InBase` for the base of one team), for the targets of kind base, and for the mirror from where a bot of the enemy comes while no enemy base is known (`reachFrom`). The base of the enemy is one for every module, `EnemyAM:Base`: also where its bots come from (`reachFrom`), the entries without traffic (chosen again when it changes cell), the enemy half of the territory (`ControlAM:seedEnemies`), the targets of the labs with nothing seen, and the rally point of the planes. Only the scouts look at the starts (`MilitaryTM:startValues`): a start is a place to search.

| Grid or list | Module | Scope | Content |
| --- | --- | --- | --- |
| `TERRAIN` | `MapGM` | global | heights, depth, passable part for each movement type |
| `NETWORKS` | `MapGM` | global | the connected network of each movement type |
| `RESOURCES`, `SPOT_GROUPS` | `MapGM` | global | metal and geo spots, groups of spots |
| `BUILDABLE`, `BUILDABLE_SUB` | `MapGM` | global | room for a large lab, on land and under water |
| zones, chokes | `ZonesGM` | global | see above |
| `ENEMY_STATIC`, `ENEMY_MOBILE` | `EnemyAM` | ally | enemy buildings and mobile enemies, in metal |
| ally cells | `AlliesAM` | ally | metal of the ally units, armed and unarmed, mobile and immobile |
| `THREAT_STATIC`, `THREAT_MOBILE` | `EnemyAM` | ally | metal that can hit each cell, by layer `G`, `A`, `S`, `W` |
| `COVER` | `AlliesAM` | ally | the same, from our turrets |
| `DAMAGE`, `DEALT` | `DamageAM` | ally | damage taken by our units, and dealt by them, in metal; both fade |
| `SCOUTED`, `SEEN` | `ScoutedAM` | ally | last frame the cell was in line of sight; `SCOUTED` older for a cell to explore again |
| `COVERED` | `ScoutedAM` | ally | 1 if the cell was in our sight or radar at its last look, else 0 |
| `AT` | `AlliesAM` | ally | the cards of the buildings of the alliance, by cell |
| blobs | `EnemyAM` | ally | lumps of enemies |
| cells taken | `SignalsAM` | ally | the cells of each team; drawn by `EcoAM` |
| anchors, spots | `EcoAM` | ally | the anchor of each team, who has a spot |
| `WRECK` | `EcoAM` | ally | metal of the wrecks, the ones to resurrect and the ones only to reclaim |
| territory, points | `ControlAM` | ally | see above |
| `AREA_TEAM`, `AREA_VALUE` | `ControlAM` | ally | the team a held cell counts for in the quotas, and what it is worth: ours over ours plus theirs of the metal that may fire there |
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
| 2 | `controlam` (layers `territory`, off at first, and `points`), `zonesgm` (layers `cells`, `chokes`) |
| 3 | `enemyam` (layers `enemies`, `blobs`, and `threat`, off at first) |
| 4 | `damageam`, `staticam` (layers `traffic`, `entries`, `breach`, `weak`) |
| 5 | `scoutedam` |
| 6 | `alliesam` (layers `units`, and `cover`, off at first), `ecoam` |
| 7 | `buildingstm` (the cells of the front line are of `tactictm`) |
| 8 | `tactictm` (the opening and the first intent over the base, the cells of our section of the front line) |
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
| `tacticStats` | `[SGO tactic]`, `[SGO management]`, `[SGO opening]` | every choice made for a builder or a lab, a summary every minute | no |
| `compositionStats` | `[SGO composition]` | every unit chosen | no |
| `economyStats` | `[SGO economy]` | every entry of the history of `EconomyTM`; `ManagementTM` asks for it, with what the builders do | no |
| `buildersStats` | `[SGO builders]` | what the builders did, every minute | no |
| `buildersMeasure`, `buildingsMeasure` | `[SGO builders]` | milliseconds of the choice of spots and of the trap test, in the line of `buildersStats`: they need it on too | no |
| `labsStats` | `[SGO labs]` | what the labs did, every minute | no |
| `staticStats` | `[SGO static]` | entries, weakest choke, breaches at 5, 10 and 20 minutes | no |
| `militaryStats` | `[SGO military]` | a summary every minute | no |
| `zonesStats` | `[SGO zones]` | zones, necks, chokes and anchors when made | no |
| `event` | `[SGO event]` | every event of the players | no |
| `schedule` | `[SGO schedule]` | the most turns and milliseconds of the calendar in one frame, every minute ([The pace](#the-pace)) | yes |
| `mark` | none | not a line: a marker `SGO <team>` on the map where the commander of a team of SGO starts, for this client | yes |
| `front` | none | not a line: markers on the map for the front and the push of a team of SGO, for this client; to be removed | yes |

The mod option `sgo_event_lines = 1` in the `[MODOPTIONS]` of a start script turns `event` on too.

Two switches stand apart, at the top of `debug_gm.lua`:

- `DebugGM.BLACKBOX` (off in the commit): the black box, lines `[SGO bb] <frame> <team> <kind> key=value ...` of what happens in a game. Some of the kinds: hits, losses, kills, intruders, enemies that begin and cease to hit our things (`struck`), towers, radars ordered (`radar`) and places of a radar refused with why (`radarno`: `reach`, `cell`, `place`, `line`, `near`, `tower`, `mobile`, `road`), the mobile radar (`mobileradar`), the scouts of the opening (`openscouts`), pushes, the phases of the army (`phase`), the votes of its target (`pushvote`), its votes on the march (`march`), the blocks that go to it from the line, and why none goes (`reinforce`), its victories and their builder (`victory`), the next extractor of a builder (`nextmex`), the build orders that failed on their place (`buildfail`: `why` is `dropped`, `refused` or `stuck`, then what blocks the place, and `last=1` if it was given as the last choice), the orders on a place that failed, given as the last choice (`buildlast`), leaks (`leak`: `start`, `hunt`, `go`, `meet`, `post`, `inbase`, `left`, `end`), the group of raiders (`guard`), the target of a line in a fight that is not the one of the turn before (`linetarget`: `from`, `to`, 0 if no target takes the units, and `why` the one before was left: `none` there was none, `weak` the count of the forces, `away` no contact and it does not come toward the line, `line` the place is beyond the line, `dead`, `farther` only that, `gone` no group has its name, `lane` out of our lane and section, `far` in a push too far from its target, `tower` the place under an enemy tower, `back` the army back calls nobody, `raiders` their group hunts or waits), scouts, and a line `team` every minute; every kind says its fields where it is written. They are the measures of a test game.
- `REGISTER_COMMAND` (on): off, the command `sgodebug` is not registered, so the drawings cannot be switched on in the game. The lines, the markers and the black box have their own switches.

`[SGO debug]` gives the answers of `sgodebug`. The framework writes its own lines (timers, memory, team stats): see `shard_runtime/loader/`.

### Profile

`profile.lua` measures every function of SGO in a game. It is off in the commit (`PROFILE = false` at its top) and then costs nothing. On, it wraps the functions of the tables of SGO (classes of modules and behaviours, helper tables, two levels down) and counts for each its calls, its own time, its time in all and its longest call, and the calls to the engine by function. The local functions of a file are not wrapped: their time is the own time of their caller. For the short list `WATCHED` at its top it also counts the calls by caller (the function of SGO above in the stack), and writes the first ten. The table goes out as `[SGO profile]` lines at minutes 10 and 20, just before a timed game quits, and at the end of the game; the head line has the time measured in SGO in all. The clock is `GetTimerMicros`, whose step grows with the time the process has run: for short functions trust the calls, not the milliseconds.

## Conventions

- Events, not timers. A module acts when the engine or another module tells it something. What has to be looked at again and again goes in the calendar (`SCHEDULE`), a little at a time.
- Heavy work that depends on the map or on the unit data is done once, in `Init` (up to about 10 seconds).
- Parameters are local variables at the top of each file. `--@tune low high` after a value gives the range where it may be tuned. The ones still to be tried in games are marked `TEMPORARY`.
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
