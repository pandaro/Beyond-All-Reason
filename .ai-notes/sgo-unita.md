# SGO — classificazione delle unità (T29, 30 novembre 2026)

Elenco da controllare: come `ArmyGM` classifica ogni unità. Generato da una partita con Legion accesa (unità costruibili) e da una con `forceallunits` (tutte le altre). Le liste a mano stanno in `luarules/gadgets/ai/SGO/army_lists.lua`: per correggere un ruolo basta spostare il nome lì. Per rigenerare l'elenco grezzo: `DebugEnabled = true` in `ArmyGM:Init`.

- **mtype**: veh, bot, amp, hov, shp, sub, air. Per un edificio: `sub` se vuole l'acqua, altrimenti `veh`.
- **Strato**: G superficie (terra o acqua), A aria, S sommerso, X superficie a terra e sommerso in acqua profonda.
- **Categoria**: ricavata dai dati. **Ruolo**: dalle liste a mano; vuoto se l'unità non è in nessuna lista.
- **Esito**: `=` come in STAI; `diverso` da STAI; `nuovo` = ruolo assegnato ora, da controllare; vuoto = nessuna lista, basta la categoria.
- Le copie degli scavenger (`<nome>_scav`) hanno lato `scav` e, per il resto, la stessa classificazione dell'unità che copiano: non sono elencate.

## 1. Da controllare per primi

I ruoli nuovi sono scelti per somiglianza con le unità arm e cor (descrizione, costo, gittata, velocità) e confrontati con quelli che BARb dà alle stesse unità (`luarules/configs/BARb/stable/config/hard/behaviour*.json`), che però usa altri ruoli.

### Diverse da STAI (8)

| Unità | Nome nel gioco | mtype | Strato | Livello | Categoria | Ruolo | Liste di STAI | Esito |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| cormando | Commando | amp | X | T2 | engineer |  | wartechs | diverso |
| corvamp | Nighthawk | air | A | T2 | fighter |  | tpbombers | diverso |
| armseap | Puffin | air | A | T1 | torpedoer |  | airgun | diverso |
| corseap | Monsoon | air | A | T1 | torpedoer |  | airgun | diverso |
| cortitan | Angler | air | A | T2 | torpedoer |  | fighterairs | diverso |
| coruwmmm | Naval Advanced Energy Converter | sub | G | T2 | converter |  | _mstor_ | diverso |
| cormadsam | SAM | veh | G | T1 | turret | aabomb | _aaheavy_ | diverso |
| corerad | Eradicator | veh | G | T1 | turret | aaheavy | _aabomb_ | diverso |

### Ruoli nuovi: arm (4)

| Unità | Nome nel gioco | Descrizione nel gioco | mtype | Livello | Metallo | Categoria | Ruolo | Ruolo in BARb |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| armmav | Gunslinger | Skirmish Bot. Auto-Repair. Range increases with experience | bot | T2 | 650 | attack | battle | riot |
| armgremlin | Gremlin | Stealth Tank | veh | T2 | 230 | attack | raider | scout |
| armlship | Maelstrom | Fast Raider/Skirmisher | shp | T2 | 570 | attack | raider |  |
| armkraken | Gorgon | Floating Rapid-fire Plasma Tower | sub | T2 | 1000 | turret | naval2 | static |

### Ruoli nuovi: cor (6)

| Unità | Nome nel gioco | Descrizione nel gioco | mtype | Livello | Metallo | Categoria | Ruolo | Ruolo in BARb |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| corsala | Salamander | Medium Heat Ray Amphibious Tank | amp | T2 | 350 | attack | amphibious |  |
| cortrem | Tremor | Heavy Artillery Vehicle | veh | T2 | 1850 | attack | artillery | artillery |
| corhal | Halberd | Assault Hovertank | hov | T1 | 640 | attack | break | heavy, skirmish |
| corfship | Brimstone | Anti-Swarm Ship | shp | T2 | 630 | attack | break |  |
| corban | Banisher | Heavy Missile Tank | veh | T2 | 1000 | attack | rocketer | assault |
| corfdoom | Devastator | Floating Multi-Weapon Platform | sub | T2 | 1200 | turret | naval2 | static |

### Ruoli nuovi: leg (77)

| Unità | Nome nel gioco | Descrizione nel gioco | mtype | Livello | Metallo | Categoria | Ruolo | Ruolo in BARb |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| legaceb | Proteus | All-Terrain Combat Engineer | bot | T2 | 310 | con | engineer | builder |
| leganavyengineer | Artifex | Naval Engineer | shp | T2 | 200 | con | engineer | builder |
| legmlv | Sapper | Stealthy Minelayer / Minesweeper | veh | T1 | 52 | engineer | miner | support |
| legamphtank | Cetus | Light Amphibious Tank | amp | T1 | 200 | attack | amphibious | assault |
| legamph | Telchine | Advanced Amphibious Assault Bot/Coast Guard | amp | T2 | 600 | attack | amphibious | raider |
| legjav | Javelin | Amphibious Raider | amp | T3 | 1200 | attack | amphibious | raider |
| legrail | Lance | Long-range Skirmisher / Anti-Air | veh | T1 | 240 | attack | antiair | skirmish |
| legbal | Ballista | Medium Rocket Bot | bot | T1 | 160 | attack | artillery | assault |
| legbar | Barrage | Napalm Artillery | veh | T1 | 250 | attack | artillery | artillery |
| legnavyartyship | Octeres | Long-Range Cluster Artillery Vessel | shp | T1 | 1450 | attack | artillery | artillery |
| legamcluster | Cleaver | Mobile Cluster Artillery Vehicle | veh | T2 | 460 | attack | artillery | artillery |
| leganavyartyship | Corinth | Long Range Cluster Plasma Bombardment Vessel | shp | T2 | 13000 | attack | artillery | artillery |
| legbart | Belcher | Napalm / Skirmish Bot | bot | T2 | 550 | attack | artillery | artillery |
| leginf | Inferno | Long-Range Burst-Fire Napalm Artillery Vehicle | veh | T2 | 1700 | attack | artillery | artillery |
| legelrpcmech | Astraeus | Long-Range Cluster Plasma Siege Mech | bot | T3 | 11000 | attack | artillery | artillery |
| leggat | Decurion | Armored Assault Tank | veh | T1 | 300 | attack | battle | skirmish |
| leglob | Satyr | Light Plasma Bot | bot | T1 | 60 | attack | battle | skirmish |
| legnavyfrigate | Argonaut | Torpedo Launcher Frigate | shp | T1 | 370 | attack | battle | assault, air |
| legner | Nereus | Hovertank | hov | T1 | 220 | attack | battle | skirmish |
| legaheattank | Prometheus | Heavy Assault Heatray Tank | veh | T2 | 1050 | attack | battle | heavy |
| leganavycruiser | Thalassa | Gatling Gun Cruiser | shp | T2 | 900 | attack | battle | assault |
| legaskirmtank | Gladiator | Medium Burst-Fire Skirmisher Tank | veh | T2 | 450 | attack | battle | skirmish |
| legfloat | Triton | Heavy Convertible Tank/Boat | hov | T2 | 650 | attack | battle | raider |
| legkeres | Keres | Heavy Assault and Anti-Swarm Tank | veh | T3 | 2600 | attack | battle | assault, heavy |
| legcar | Cardea | Shotgun Hovertank | hov | T1 | 550 | attack | break | heavy, skirmish |
| legkark | Karkinos | Medium Dual-Weapon Infantry Bot | bot | T1 | 310 | attack | break | riot |
| legnavydestro | Syracusia | Hybrid Heatray-Drone Carrier Destroyer | shp | T1 | 875 | attack | break | skirmish, air |
| leganavyantiswarm | Leocampus | Anti-Swarm Ship | shp | T2 | 500 | attack | break | riot |
| leganavybattleship | Scylla | Hybrid Cross-Terrain Battleship | hov | T2 | 2900 | attack | break | assault |
| leganavyflagship | Neptune | Naval Combat Flagship | shp | T2 | 16000 | attack | break | super |
| leginc | Incinerator | (barely) Mobile Heavy Heat Ray | bot | T2 | 2300 | attack | break | heavy, assault |
| legshot | Phalanx | Shielded Riot Defence Bot | bot | T2 | 470 | attack | break | riot |
| legsrail | Arquebus | All-Terrain Heavy Railgun | bot | T2 | 750 | attack | break | anti_heavy |
| legeallterrainmech | Myrmidon | Armed All-Terrain Drone Carrier Mech | bot | T3 | 3950 | attack | break | skirmish, heavy |
| legeheatraymech | Sol Invictus | Experimental Dual Heat-Ray/Riot Mech | amp | T3 | 23500 | attack | break | heavy |
| legehovertank | Charybdis | Heavy Assault Hovertank | hov | T3 | 1350 | attack | break | raider |
| legerailtank | Daedalus | Experimental Rail Accelerator Tank | veh | T3 | 6500 | attack | break | assault |
| legeshotgunmech | Praetorian | Multi-Weapon Shotgun Assault Mech | bot | T3 | 7000 | attack | break | riot |
| legcen | Phobos | Fast Assault Bot | bot | T1 | 140 | attack | raider | assault |
| leggob | Goblin | Light Skirmish Bot | bot | T1 | 30 | attack | raider | raider |
| leghades | Alaris | Fast Assault Tank | veh | T1 | 65 | attack | raider | raider |
| leghelios | Helios | Skirmisher Tank | veh | T1 | 160 | attack | raider | raider |
| legsh | Glaucus | Fast Attack Hovercraft | hov | T1 | 60 | attack | raider | raider |
| legmrv | Quickshot | Fast Burst-Fire Raiding Vehicle | veh | T2 | 210 | attack | raider | raider |
| legstr | Hoplite | Fast Raider Bot | bot | T2 | 355 | attack | raider | raider |
| legmh | Salacia | Hovercraft Rocket Launcher | hov | T1 | 190 | attack | rocketer | artillery |
| leganavymissileship | Ultor | Missile Cruiser | shp | T2 | 2000 | attack | rocketer | skirmish |
| legavroc | Boreas | Stealthy Mobile Rocket Launcher | veh | T2 | 920 | attack | rocketer | artillery |
| leghrk | Thanatos | Salvo Rocket Bot | bot | T2 | 750 | attack | rocketer | artillery |
| legmed | Medusa | Heavy Long-Range Salvo Rocket Tank | veh | T2 | 1500 | attack | rocketer | assault |
| legnavyscout | Hippocampus | Light Assault Corvette | shp | T1 | 120 | attack | scout | scout |
| legscout | Wheelie | Light Scout Vehicle | veh | T1 | 23 | attack | scout | scout |
| legnavysub | Ketea | Combat Submarine | sub | T1 | 320 | sub | raider | sub |
| leganavybattlesub | Architeuthis | Fast Assault Submarine | sub | T2 | 1100 | sub | raider | raider |
| leganavyheavysub | Sphyrna | Long-Range Battle Submarine | sub | T2 | 1900 | sub | subkiller | skirmish |
| legfrl | Polybolos | Floating Anti-Air Turret | sub | T1 | 80 | turret | aa1 | anti_air |
| legrl | Bramble | Light Anti-Air Tower | veh | T1 | 80 | turret | aa1 | anti_air |
| leglraa | Xyston | Long-Range Anti-Air Rail Accelerator | veh | T2 | 1600 | turret | aa2 | anti_air |
| legrhapsis | Rhapsis | Salvo Anti-Air Missile Battery | veh | T1 | 280 | turret | aabomb | anti_air |
| leglupara | Lupara | Bomb-Resistant Medium-Range Anti-Air Flak Battery | veh | T1 | 900 | turret | aaheavy | anti_air |
| legcluster | Amputator | Area Control Cluster Artillery | veh | T1 | 850 | turret | coast1 | static |
| legacluster | Eviscerator | Pop-up Cluster Plasma Artillery | veh | T2 | 2300 | turret | coast2 | static |
| leganavalaaturret | Fulmen | Advanced Anti-Air Floating Gatling Turret | sub | T2 | 820 | turret | flak | anti_air |
| legflak | Pluto | Anti-Air Minigun | veh | T2 | 820 | turret | flak | anti_air |
| legfmg | Gelasma | Heavy Land/Air Floating Gatling Gun Turret | sub | T1 | 450 | turret | heavyt | static |
| legmg | Cacophony | Heavy Land/Air Gatling Gun Turret | veh | T1 | 380 | turret | heavyt | static |
| legbastion | Bastion | Energy Weapon Defence | veh | T2 | 4200 | turret | laser2 | static |
| leglht | Pharos | Light Heat Ray Tower | veh | T1 | 70 | turret | llt | static |
| leganavaldefturret | Ionia | Hybrid Anti-Ship Machine Gun/Shotgun Turret | sub | T2 | 1250 | turret | naval2 | static |
| legdtr | Dragon's Jaw | Pop-up Riot Cannon Turret | veh | T1 | 290 | turret | popup1 | static |
| legapopupdef | Chimera | Pop-Up Multi-Weapon Defence Turret | veh | T2 | 750 | turret | popup2 |  |
| legtl | Stheno | Offshore Torpedo Launcher | sub | T1 | 170 | turret | torpedo1 | static |
| leganavaltorpturret | Delphinus | Advanced Offshore Torpedo Launcher | sub | T2 | 1050 | turret | torpedo2 | static |
| legctl | Euryale | Coastal Torpedo Launcher | veh | T1 | 240 | turret | torpedoground | static |
| legstarfall | Starfall | Very Long Range 63-Salvo Plasma Cannon (360K Energy Per Burst) | veh | T2 | 63000 | lrpc | lol | super, static |
| leglrpc | Olympus | Long-Range Cluster Plasma Cannon | veh | T2 | 5200 | lrpc | plasma | static |
| legeyes | Argus | Perimeter Camera | veh | T1 | 32 | other | eyes |  |

## 2. Unità costruibili partendo dai comandanti

### arm (190)

| Unità | Nome nel gioco | mtype | Strato | Livello | Categoria | Ruolo | Liste di STAI | Esito |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| armcom | Armada Commander | amp | X | T1 | commander |  |  |  |
| armdecom | Commander | amp | X | T2 | decoy |  | wartechs | = |
| armbeaver | Beaver | amp | X | T1 | con |  | amptechs | = |
| armca | Construction Aircraft | air | A | T1 | con |  | techs | = |
| armch | Construction Hovercraft | hov | G | T1 | con |  | techs | = |
| armck | Construction Bot | bot | G | T1 | con |  | techs | = |
| armcs | Construction Ship | shp | G | T1 | con |  | techs | = |
| armcsa | Construction Seaplane | air | A | T1 | con |  | techs | = |
| armcv | Construction Vehicle | veh | G | T1 | con |  | techs | = |
| armaca | Advanced Construction Aircraft | air | A | T2 | con |  | techs | = |
| armack | Advanced Construction Bot | bot | G | T2 | con |  | techs | = |
| armacsub | Advanced Construction Sub | sub | S | T2 | con |  | techs | = |
| armacv | Advanced Construction Vehicle | veh | G | T2 | con |  | techs | = |
| armconsul | Consul | veh | G | T2 | con | engineer | engineers | = |
| armmls | Voyager | shp | G | T2 | con | engineer | engineers | = |
| armfark | Butler | bot | G | T2 | engineer | engineer | engineers | = |
| armmlv | Groundhog | veh | G | T1 | engineer | miner | miners | = |
| armrecl | Grim Reaper | sub | S | T1 | rez |  | rezs | = |
| armrectr | Lazarus | bot | G | T1 | rez |  | rezs | = |
| armspy | Ghost | bot | G | T2 | spy |  | spys | = |
| armpincer | Pincer | amp | X | T1 | attack | amphibious | amphibious | = |
| armamph | Platypus | hov | G | T2 | attack | amphibious | amphibious | = |
| armcroc | Turtle | amp | X | T2 | attack | amphibious | heavyAmphibious, amphibious | = |
| armmar | Marauder | amp | X | T3 | attack | amphibious | amphibious | = |
| armpt | Skater | shp | G | T1 | attack | antiair | antiairs | = |
| armsam | Whistler | veh | G | T1 | attack | antiair | antiairs | = |
| armart | Shellshocker | veh | G | T1 | attack | artillery | artillerys | = |
| armrock | Rocketeer | bot | G | T1 | attack | artillery | artillerys | = |
| armbats | Dreadnought | shp | G | T2 | attack | artillery | artillerys | = |
| armfboy | Fatboy | bot | G | T2 | attack | artillery | artillerys | = |
| armmart | Mauser | veh | G | T2 | attack | artillery | artillerys | = |
| armvang | Vanguard | bot | G | T3 | attack | artillery | artillerys | = |
| armanac | Crocodile | hov | G | T1 | attack | battle | battles | = |
| armham | Mace | bot | G | T1 | attack | battle | battles | = |
| armpship | Ellysaw | shp | G | T1 | attack | battle | battles | = |
| armstump | Stout | veh | G | T1 | attack | battle | battles | = |
| armbull | Bull | veh | G | T2 | attack | battle | battles | = |
| armcrus | Paladin | shp | G | T2 | attack | battle | battles | = |
| armfido | Hound | bot | G | T2 | attack | battle | battles | = |
| armmav | Gunslinger | bot | G | T2 | attack | battle |  | nuovo |
| armbanth | Titan | amp | X | T3 | attack | battle | battles | = |
| armjanus | Janus | veh | G | T1 | attack | break | breaks | = |
| armroy | Corsair | shp | G | T1 | attack | break | breaks | = |
| armwar | Centurion | bot | G | T1 | attack | break | breaks | = |
| armepoch | Epoch | shp | G | T2 | attack | break | breaks | = |
| armmanni | Starlight | veh | G | T2 | attack | break | breaks | = |
| armsnipe | Sharpshooter | bot | G | T2 | attack | break | cloakables, breaks | = |
| armlun | Lunkhead | hov | G | T3 | attack | break | breaks | = |
| armthor | Thor | veh | G | T3 | attack | break | breaks | = |
| armspid | Webber | bot | G | T2 | attack | paralyzer | paralyzers | = |
| armflash | Blitz | veh | G | T1 | attack | raider | raiders | = |
| armpw | Pawn | bot | G | T1 | attack | raider | raiders | = |
| armsh | Seeker | hov | G | T1 | attack | raider | raiders | = |
| armgremlin | Gremlin | veh | G | T2 | attack | raider | cloakables | nuovo |
| armlatnk | Jaguar | veh | G | T2 | attack | raider | raiders | = |
| armlship | Maelstrom | shp | G | T2 | attack | raider |  | nuovo |
| armzeus | Welder | bot | G | T2 | attack | raider | raiders | = |
| armraz | Razorback | bot | G | T3 | attack | raider | raiders | = |
| armmh | Possum | hov | G | T1 | attack | rocketer | rocketers | = |
| armmerl | Ambassador | veh | G | T2 | attack | rocketer | rocketers | = |
| armmship | Longbow | shp | G | T2 | attack | rocketer | rocketers | = |
| armdecade | Dolphin | shp | G | T1 | attack | scout | scouts | = |
| armfav | Rover | veh | G | T1 | attack | scout | scouts | = |
| armflea | Tick | bot | G | T1 | attack | scout | scouts | = |
| armfast | Sprinter | bot | G | T2 | attack | scout | scouts | = |
| armsptk | Recluse | bot | G | T2 | attack | spider | spiders | = |
| armsub | Eel | sub | S | T1 | sub | raider | raiders | = |
| armsubk | Barracuda | sub | S | T2 | sub | raider | raiders | = |
| armserp | Serpent | sub | S | T2 | sub | subkiller | subkillers | = |
| armah | Sweeper | hov | G | T1 | antiair |  | antiairs | = |
| armjeth | Crossbow | amp | X | T1 | antiair |  | antiairs | = |
| armaak | Archangel | amp | X | T2 | antiair |  | antiairs | = |
| armaas | Dragonslayer | shp | G | T2 | antiair |  | antiairs | = |
| armyork | Shredder | veh | G | T2 | antiair |  | antiairs | = |
| armvader | Tumbleweed | amp | X | T2 | crawler |  | crawlings | = |
| armantiship | Haven | shp | G | T2 | antinuke |  |  |  |
| armscab | Umbrella | bot | G | T2 | antinuke |  | antinukes | = |
| armaser | Smuggler | bot | G | T2 | jammer |  | jammers | = |
| armjam | Umbra | veh | G | T2 | jammer |  | jammers | = |
| armsjam | Bermuda | shp | G | T2 | jammer |  | jammers | = |
| armmark | Compass | bot | G | T2 | radar |  | radars | = |
| armseer | Prophet | veh | G | T2 | radar |  | radars | = |
| armfig | Falcon | air | A | T1 | fighter |  | fighterairs | = |
| armsfig | Cyclone | air | A | T1 | fighter |  | fighterairs | = |
| armhawk | Highwind | air | A | T2 | fighter |  | fighterairs | = |
| armsb | Tsunami | air | A | T1 | bomber |  | bomberairs | = |
| armthund | Stormbringer | air | A | T1 | bomber |  | bomberairs | = |
| armliche | Liche | air | A | T2 | bomber |  | bomberairs | = |
| armpnix | Blizzard | air | A | T2 | bomber |  | bomberairs | = |
| armstil | Stiletto | air | A | T2 | bomber | paralyzer | paralyzers | = |
| armkam | Banshee | air | A | T1 | gunship |  | airgun | = |
| armsaber | Sabre | air | A | T1 | gunship |  | airgun | = |
| armblade | Hornet | air | A | T2 | gunship |  | airgun | = |
| armbrawl | Roughneck | air | A | T2 | gunship |  | airgun | = |
| armseap | Puffin | air | A | T1 | torpedoer |  | airgun | diverso |
| armlance | Cormorant | air | A | T2 | torpedoer |  | tpbombers | = |
| armpeep | Blink | air | A | T1 | airscout |  | radars | = |
| armsehak | Horizon | air | A | T1 | airscout |  | radars | = |
| armawac | Oracle | air | A | T2 | airscout |  | radars | = |
| armatlas | Stork | air | A | T1 | transport |  | transports | = |
| armhvytrans | Osprey | air | A | T1 | transport |  |  |  |
| armdfly | Abductor | air | A | T2 | transport |  | transports | = |
| armsilo | Armageddon | veh | G | T2 | nuke |  | _silo_ | = |
| armamd | Citadel | veh | G | T2 | antinuke |  | _antinuke_ | = |
| armjamt | Sneaky Pete | veh | G | T1 | jammer |  | _jam_ | = |
| armveil | Veil | veh | G | T2 | jammer |  | _jam_ | = |
| armfrad | Naval Radar / Sonar Tower | sub | G | T1 | radar |  | _radar_ | = |
| armrad | Radar Tower | veh | G | T1 | radar |  | _radar_ | = |
| armarad | Advanced Radar Tower | veh | G | T2 | radar |  | _radar_ | = |
| armap | Aircraft Plant | veh | G | T1 | factory |  |  |  |
| armlab | Bot Lab | veh | G | T1 | factory |  |  |  |
| armsy | Shipyard | sub | G | T1 | factory |  |  |  |
| armvp | Vehicle Plant | veh | G | T1 | factory |  |  |  |
| armamsub | Amphibious Complex | sub | S | T1.5 | factory |  |  |  |
| armfhp | Naval Hovercraft Platform | sub | G | T1.5 | factory |  |  |  |
| armhp | Hovercraft Platform | veh | G | T1.5 | factory |  |  |  |
| armplat | Seaplane Platform | sub | S | T1.5 | factory |  | _plat_ | = |
| armaap | Advanced Aircraft Plant | veh | G | T2 | factory |  |  |  |
| armalab | Advanced Bot Lab | veh | G | T2 | factory |  |  |  |
| armasy | Advanced Shipyard | sub | G | T2 | factory |  |  |  |
| armavp | Advanced Vehicle Plant | veh | G | T2 | factory |  |  |  |
| armshltx | Experimental Gantry | veh | G | T3 | factory |  |  |  |
| armshltxuw | Experimental Gantry | sub | S | T3 | factory |  |  |  |
| armnanotc | Construction Turret | veh | G | T1 | nano |  | _nano_ | = |
| armnanotcplat | Naval Construction Turret | sub | G | T1 | nano |  | _nano_ | = |
| armamex | Twilight | veh | G | T1 | mex |  | _mex_ | = |
| armmex | Metal Extractor | veh | X | T1 | mex |  | _mex_ | = |
| armmoho | Advanced Metal Extractor | veh | G | T2 | mex |  | _mex_ | = |
| armuwmme | Naval Advanced Metal Extractor | sub | S | T2 | mex |  | _mex_ | = |
| armgeo | Geothermal Powerplant | veh | G | T1 | geo |  | _geo_ | = |
| armuwgeo | Offshore Geothermal Powerplant | veh | G | T1 | geo |  |  |  |
| armageo | Advanced Geothermal Powerplant | veh | G | T2 | geo |  | _geo_ | = |
| armgmm | Prude | veh | G | T2 | geo |  | _geo_ | = |
| armuwageo | Advanced Geothermal Powerplant | sub | S | T2 | geo |  |  |  |
| armadvsol | Advanced Solar Collector | veh | G | T1 | solar |  |  |  |
| armsolar | Solar Collector | veh | G | T1 | solar |  | _solar_ | = |
| armwin | Wind Turbine | veh | G | T1 | wind |  | _wind_ | = |
| armtide | Tidal Generator | sub | G | T1 | tidal |  | _tide_ | = |
| armafus | Advanced Fusion Reactor | veh | G | T2 | fusion |  |  |  |
| armckfus | Cloakable Fusion Reactor | veh | G | T2 | fusion |  |  |  |
| armfus | Fusion Reactor | veh | G | T2 | fusion |  | _fus_ | = |
| armuwfus | Naval Fusion Reactor | sub | S | T2 | fusion |  | _fus_ | = |
| armfmkr | Naval Energy Converter | sub | G | T1 | converter |  | _convs_ | = |
| armmakr | Energy Converter | veh | G | T1 | converter |  | _convs_ | = |
| armmmkr | Advanced Energy Converter | veh | G | T2 | converter |  | _convs_ | = |
| armuwmmm | Naval Advanced Energy Converter | sub | G | T2 | converter |  | _convs_ | = |
| armestor | Energy Storage | veh | G | T1 | estor |  | _estor_ | = |
| armuwes | Naval Energy Storage | sub | S | T1 | estor |  | _estor_ | = |
| armuwadves | Hardened Energy Storage | veh | X | T2 | estor |  | _estor_ | = |
| armmstor | Metal Storage | veh | G | T1 | mstor |  | _mstor_ | = |
| armuwms | Naval Metal Storage | sub | S | T1 | mstor |  | _mstor_ | = |
| armuwadvms | Hardened Metal Storage | veh | X | T2 | mstor |  | _mstor_ | = |
| armfrt | Naval Nettle | sub | G | T1 | turret | aa1 | _aa1_ | = |
| armrl | Nettle | veh | G | T1 | turret | aa1 | _aa1_ | = |
| armmercury | Mercury | veh | G | T2 | turret | aa2 | _aa2_ | = |
| armferret | Ferret | veh | G | T1 | turret | aabomb | _aabomb_ | = |
| armcir | Chainsaw | veh | G | T1 | turret | aaheavy | _aaheavy_ | = |
| armguard | Gauntlet | veh | G | T1 | turret | coast1 | _coast1_ | = |
| armamb | Rattlesnake | veh | G | T2 | turret | coast2 | _coast2_ | = |
| armfflak | Naval Arbalest | sub | G | T2 | turret | flak | _flak_ | = |
| armflak | Arbalest | veh | G | T2 | turret | flak | _flak_ | = |
| armfhlt | Manta | sub | G | T1 | turret | heavyt | _heavyt_ | = |
| armhlt | Overwatch | veh | G | T1 | turret | heavyt | _heavyt_ | = |
| armanni | Pulsar | veh | G | T2 | turret | laser2 | _laser2_ | = |
| armllt | Sentry | veh | G | T1 | turret | llt | _llt_ | = |
| armkraken | Gorgon | sub | G | T2 | turret | naval2 |  | nuovo |
| armclaw | Dragon's Claw | veh | G | T1 | turret | popup1 | _popup1_ | = |
| armpb | Pit Bull | veh | G | T2 | turret | popup2 | _popup2_ | = |
| armbeamer | Beamer | veh | G | T1 | turret | specialt | _specialt_ | = |
| armtl | Harpoon | sub | G | T1 | turret | torpedo1 | _torpedo1_ | = |
| armatl | Moray | sub | G | T2 | turret | torpedo2 | _torpedo2_ | = |
| armdl | Anemone | veh | G | T1 | turret | torpedoground | _torpedoground_ | = |
| armvulc | Ragnarok | veh | G | T2 | lrpc | lol | _lol_ | = |
| armbrtha | Basilica | veh | G | T2 | lrpc | plasma | _plasma_ | = |
| armemp | Paralyzer | veh | G | T2 | tactical |  | _tactical_ | = |
| armjuno | Juno | veh | G | T1 | juno |  | _juno_ | = |
| armgate | Keeper | veh | G | T2 | shield |  | _shield_ | = |
| armfatf | Naval Pinpointer | sub | G | T2 | targeting |  | _targeting_ | = |
| armtarg | Pinpointer | veh | G | T2 | targeting |  | _targeting_ | = |
| armsd | Tracer | veh | G | T2 | intrusion |  | _intrusion_ | = |
| armason | Advanced Sonar Station | sub | S | T2 | sonar |  | _sonar_ | = |
| armfmine3 | Heavy Mine | sub | G | T1 | mine |  | _mine_ | = |
| armmine1 | Light Mine | veh | G | T1 | mine |  | _mine_ | = |
| armmine2 | Medium Mine | veh | G | T1 | mine |  | _mine_ | = |
| armmine3 | Heavy Mine | veh | G | T1 | mine |  | _mine_ | = |
| armdrag | Dragon's Teeth | veh | G | T1 | wall |  | _wall_ | = |
| armfdrag | Shark's Teeth | sub | G | T1 | wall |  | _wall_ | = |
| armfort | Fortification Wall | veh | G | T2 | wall |  | _wall_ | = |
| armdf | Decoy Fusion Reactor | veh | G | T2 | other |  |  |  |
| armeyes | Beholder | veh | G | T1 | other | eyes | _eyes_ | = |

### cor (187)

| Unità | Nome nel gioco | mtype | Strato | Livello | Categoria | Ruolo | Liste di STAI | Esito |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| corcom | Cortex Commander | amp | X | T1 | commander |  |  |  |
| cordecom | Commander | amp | X | T2 | decoy |  | wartechs | = |
| corca | Construction Aircraft | air | A | T1 | con |  | techs | = |
| corch | Construction Hovercraft | hov | G | T1 | con |  | techs | = |
| corck | Construction Bot | bot | G | T1 | con |  | techs | = |
| corcs | Construction Ship | shp | G | T1 | con |  | techs | = |
| corcsa | Construction Seaplane | air | A | T1 | con |  | techs | = |
| corcv | Construction Vehicle | veh | G | T1 | con |  | techs | = |
| cormuskrat | Muskrat | amp | X | T1 | con |  | amptechs | = |
| coraca | Advanced Construction Aircraft | air | A | T2 | con |  | techs | = |
| corack | Advanced Construction Bot | bot | G | T2 | con |  | techs | = |
| coracsub | Advanced Construction Sub | sub | S | T2 | con |  |  |  |
| coracv | Advanced Construction Vehicle | veh | G | T2 | con |  | techs | = |
| corfast | Twitcher | bot | G | T2 | con | engineer | engineers | = |
| cormls | Pathfinder | shp | G | T2 | con | engineer | engineers | = |
| cormando | Commando | amp | X | T2 | engineer |  | wartechs | diverso |
| cormlv | Trapper | veh | G | T1 | engineer | miner | miners | = |
| cornecro | Graverobber | bot | G | T1 | rez |  | rezs | = |
| correcl | Death Cavalry | sub | S | T1 | rez |  | rezs | = |
| corspy | Spectre | bot | G | T2 | spy |  | spys | = |
| corgarp | Garpike | amp | X | T1 | attack | amphibious | amphibious | = |
| coramph | Duck | amp | X | T2 | attack | amphibious | amphibious | = |
| corparrow | Poison Arrow | amp | X | T2 | attack | amphibious | heavyAmphibious, amphibious | = |
| corsala | Salamander | amp | X | T2 | attack | amphibious |  | nuovo |
| corshiva | Shiva | amp | X | T3 | attack | amphibious | amphibious | = |
| cormist | Lasher | veh | G | T1 | attack | antiair | antiairs | = |
| corpt | Herring | shp | G | T1 | attack | antiair | antiairs | = |
| corstorm | Aggravator | bot | G | T1 | attack | artillery | artillerys | = |
| corwolv | Wolverine | veh | G | T1 | attack | artillery | artillerys | = |
| corbats | Despot | shp | G | T2 | attack | artillery | artillerys | = |
| cormart | Quaker | veh | G | T2 | attack | artillery | artillerys | = |
| cormort | Sheldon | bot | G | T2 | attack | artillery | artillerys | = |
| cortrem | Tremor | veh | G | T2 | attack | artillery |  | nuovo |
| corcat | Catapult | bot | G | T3 | attack | artillery | artillerys | = |
| corjugg | Behemoth | bot | G | T3 | attack | artillery | artillerys | = |
| corpship | Riptide | shp | G | T1 | attack | battle | battles | = |
| corraid | Brute | veh | G | T1 | attack | battle | battles | = |
| corsnap | Cayman | hov | G | T1 | attack | battle | battles | = |
| corthud | Thug | bot | G | T1 | attack | battle | battles | = |
| corcan | Sumo | bot | G | T2 | attack | battle | battles | = |
| corcrus | Buccaneer | shp | G | T2 | attack | battle | battles | = |
| correap | Tiger | veh | G | T2 | attack | battle | battles | = |
| cordemon | Demon | bot | G | T3 | attack | battle | battles | = |
| corhal | Halberd | hov | G | T1 | attack | break |  | nuovo |
| corlevlr | Pounder | veh | G | T1 | attack | break | breaks | = |
| corroy | Oppressor | shp | G | T1 | attack | break | breaks | = |
| corblackhy | Black Hydra | shp | G | T2 | attack | break | breaks | = |
| corfship | Brimstone | shp | G | T2 | attack | break |  | nuovo |
| corgol | Tzar | veh | G | T2 | attack | break | breaks | = |
| corsumo | Mammoth | bot | G | T2 | attack | break | breaks | = |
| corkorg | Juggernaut | amp | X | T3 | attack | break | breaks | = |
| corsok | Cataphract | hov | G | T3 | attack | break | breaks | = |
| corak | Grunt | bot | G | T1 | attack | raider | raiders | = |
| corgator | Incisor | veh | G | T1 | attack | raider | raiders | = |
| corsh | Goon | hov | G | T1 | attack | raider | raiders | = |
| corpyro | Fiend | bot | G | T2 | attack | raider | raiders | = |
| corkarg | Karganeth | bot | G | T3 | attack | raider | raiders | = |
| cormh | Mangonel | hov | G | T1 | attack | rocketer | rocketers | = |
| corban | Banisher | veh | G | T2 | attack | rocketer |  | nuovo |
| corhrk | Arbiter | bot | G | T2 | attack | rocketer | rocketers | = |
| cormship | Messenger | shp | G | T2 | attack | rocketer | rocketers | = |
| corvroc | Negotiator | veh | G | T2 | attack | rocketer | rocketers | = |
| coresupp | Supporter | shp | G | T1 | attack | scout | scouts | = |
| corfav | Rascal | veh | G | T1 | attack | scout | scouts | = |
| cortermite | Termite | bot | G | T2 | attack | spider | spiders | = |
| corsub | Orca | sub | S | T1 | sub | raider | raiders | = |
| corshark | Predator | sub | S | T2 | sub | raider | raiders | = |
| corssub | Kraken | sub | S | T2 | sub | subkiller | subkillers | = |
| corah | Birdeater | hov | G | T1 | antiair |  | antiairs | = |
| corcrash | Trasher | amp | X | T1 | antiair |  | antiairs | = |
| coraak | Manticore | amp | X | T2 | antiair |  | antiairs | = |
| corarch | Arrow Storm | shp | G | T2 | antiair |  | antiairs | = |
| corsent | Fury | veh | G | T2 | antiair |  | antiairs | = |
| corroach | Bedbug | amp | X | T2 | crawler |  | crawlings | = |
| corsktl | Skuttle | amp | X | T2 | crawler |  | crawlings | = |
| corantiship | Oasis | shp | G | T2 | antinuke |  |  |  |
| cormabm | Saviour | veh | G | T2 | antinuke |  | antinukes | = |
| coreter | Obscurer | veh | G | T2 | jammer |  | jammers | = |
| corsjam | Phantasm | shp | G | T2 | jammer |  | jammers | = |
| corspec | Deceiver | bot | G | T2 | jammer |  | jammers | = |
| corvoyr | Augur | bot | G | T2 | radar |  | radars | = |
| corvrad | Omen | veh | G | T2 | radar |  | radars | = |
| corsfig | Bat | air | A | T1 | fighter |  | fighterairs | = |
| corveng | Valiant | air | A | T1 | fighter |  | fighterairs | = |
| corvamp | Nighthawk | air | A | T2 | fighter |  | tpbombers | diverso |
| corsb | Dam Buster | air | A | T1 | bomber |  | bomberairs | = |
| corshad | Whirlwind | air | A | T1 | bomber |  | bomberairs | = |
| corhurc | Hailstorm | air | A | T2 | bomber |  | bomberairs | = |
| corcut | Cutlass | air | A | T1 | gunship |  | airgun | = |
| corape | Wasp | air | A | T2 | gunship |  | airgun | = |
| corcrwh | Dragon | air | A | T2 | gunship |  | airgun | = |
| corbw | Shuriken | air | A | T1 | gunship | paralyzer | paralyzers | = |
| corseap | Monsoon | air | A | T1 | torpedoer |  | airgun | diverso |
| cortitan | Angler | air | A | T2 | torpedoer |  | fighterairs | diverso |
| corfink | Finch | air | A | T1 | airscout |  | radars | = |
| corhunt | Watcher | air | A | T1 | airscout |  | radars | = |
| corawac | Condor | air | A | T2 | airscout |  | radars | = |
| corhvytrans | Hephaestus | air | A | T1 | transport |  |  |  |
| corvalk | Hercules | air | A | T1 | transport |  | transports | = |
| corseah | Skyhook | air | A | T2 | transport |  | transports | = |
| corsilo | Apocalypse | veh | G | T2 | nuke |  | _silo_ | = |
| corfmd | Prevailer | veh | G | T2 | antinuke |  | _antinuke_ | = |
| corjamt | Castro | veh | G | T1 | jammer |  | _jam_ | = |
| corshroud | Shroud | veh | G | T2 | jammer |  | _jam_ | = |
| corfrad | Naval Radar / Sonar Tower | sub | G | T1 | radar |  | _radar_ | = |
| corrad | Radar Tower | veh | G | T1 | radar |  | _radar_ | = |
| corarad | Advanced Radar Tower | veh | G | T2 | radar |  | _radar_ | = |
| corap | Aircraft Plant | veh | G | T1 | factory |  |  |  |
| corlab | Bot Lab | veh | G | T1 | factory |  |  |  |
| corsy | Shipyard | sub | G | T1 | factory |  |  |  |
| corvp | Vehicle Plant | veh | G | T1 | factory |  |  |  |
| coramsub | Amphibious Complex | sub | S | T1.5 | factory |  |  |  |
| corfhp | Naval Hovercraft Platform | sub | G | T1.5 | factory |  |  |  |
| corhp | Hovercraft Platform | veh | G | T1.5 | factory |  |  |  |
| corplat | Seaplane Platform | sub | S | T1.5 | factory |  | _plat_ | = |
| coraap | Advanced Aircraft Plant | veh | G | T2 | factory |  |  |  |
| coralab | Advanced Bot Lab | veh | G | T2 | factory |  |  |  |
| corasy | Advanced Shipyard | sub | G | T2 | factory |  |  |  |
| coravp | Advanced Vehicle Plant | veh | G | T2 | factory |  |  |  |
| corgant | Experimental Gantry | veh | G | T3 | factory |  |  |  |
| corgantuw | Experimental Gantry | sub | S | T3 | factory |  |  |  |
| cornanotc | Construction Turret | veh | G | T1 | nano |  | _nano_ | = |
| cornanotcplat | Naval Construction Turret | sub | G | T1 | nano |  | _nano_ | = |
| corexp | Exploiter | veh | G | T1 | mex |  | _mex_ | = |
| cormex | Metal Extractor | veh | X | T1 | mex |  | _mex_ | = |
| cormexp | Advanced Exploiter | veh | G | T2 | mex |  | _mex_ | = |
| cormoho | Advanced Metal Extractor | veh | G | T2 | mex |  | _mex_ | = |
| coruwmme | Naval Advanced Metal Extractor | sub | S | T2 | mex |  | _mex_ | = |
| corgeo | Geothermal Powerplant | veh | G | T1 | geo |  | _geo_ | = |
| coruwgeo | Offshore Geothermal Powerplant | sub | S | T1 | geo |  |  |  |
| corageo | Advanced Geothermal Powerplant | veh | G | T2 | geo |  | _geo_ | = |
| corbhmth | Cerberus | veh | G | T2 | geo |  | _geo_ | = |
| coruwageo | Advanced Geothermal Powerplant | sub | S | T2 | geo |  |  |  |
| coradvsol | Advanced Solar Collector | veh | G | T1 | solar |  |  |  |
| corsolar | Solar Collector | veh | G | T1 | solar |  | _solar_ | = |
| corwin | Wind Turbine | veh | G | T1 | wind |  | _wind_ | = |
| cortide | Tidal Generator | sub | G | T1 | tidal |  | _tide_ | = |
| corafus | Advanced Fusion Reactor | veh | G | T2 | fusion |  |  |  |
| corfus | Fusion Reactor | veh | G | T2 | fusion |  | _fus_ | = |
| coruwfus | Naval Fusion Reactor | sub | S | T2 | fusion |  | _fus_ | = |
| corfmkr | Naval Energy Converter | sub | G | T1 | converter |  | _convs_ | = |
| cormakr | Energy Converter | veh | G | T1 | converter |  | _convs_ | = |
| cormmkr | Advanced Energy Converter | veh | G | T2 | converter |  | _convs_ | = |
| coruwmmm | Naval Advanced Energy Converter | sub | G | T2 | converter |  | _mstor_ | diverso |
| corestor | Energy Storage | veh | G | T1 | estor |  | _estor_ | = |
| coruwes | Naval Energy Storage | sub | S | T1 | estor |  | _estor_ | = |
| coruwadves | Hardened Energy Storage | veh | X | T2 | estor |  | _estor_ | = |
| cormstor | Metal Storage | veh | G | T1 | mstor |  | _mstor_ | = |
| coruwms | Naval Metal Storage | sub | S | T1 | mstor |  | _mstor_ | = |
| coruwadvms | Hardened Metal Storage | veh | X | T2 | mstor |  | _mstor_ | = |
| corfrt | Slingshot | sub | G | T1 | turret | aa1 | _aa1_ | = |
| corrl | Thistle | veh | G | T1 | turret | aa1 | _aa1_ | = |
| corscreamer | Screamer | veh | G | T2 | turret | aa2 | _aa2_ | = |
| cormadsam | SAM | veh | G | T1 | turret | aabomb | _aaheavy_ | diverso |
| corerad | Eradicator | veh | G | T1 | turret | aaheavy | _aabomb_ | diverso |
| corpun | Agitator | veh | G | T1 | turret | coast1 | _coast1_ | = |
| cortoast | Persecutor | veh | G | T2 | turret | coast2 | _coast2_ | = |
| corenaa | Naval Birdshot | sub | G | T2 | turret | flak | _flak_ | = |
| corflak | Birdshot | veh | G | T2 | turret | flak | _flak_ | = |
| corfhlt | Coral | sub | G | T1 | turret | heavyt | _heavyt_ | = |
| corhlt | Warden | veh | G | T1 | turret | heavyt | _heavyt_ | = |
| cordoom | Bulwark | veh | G | T2 | turret | laser2 | _laser2_ | = |
| corllt | Guard | veh | G | T1 | turret | llt | _llt_ | = |
| corfdoom | Devastator | sub | G | T2 | turret | naval2 |  | nuovo |
| cormaw | Dragon's Maw | veh | G | T1 | turret | popup1 | _popup1_ | = |
| corvipe | Scorpion | veh | G | T2 | turret | popup2 | _popup2_ | = |
| corhllt | Twin Guard | veh | G | T1 | turret | specialt | _specialt_ | = |
| cortl | Urchin | sub | G | T1 | turret | torpedo1 | _torpedo1_ | = |
| coratl | Lamprey | sub | G | T2 | turret | torpedo2 | _torpedo2_ | = |
| cordl | Jellyfish | veh | G | T1 | turret | torpedoground | _torpedoground_ | = |
| corbuzz | Calamity | veh | G | T2 | lrpc | lol | _lol_ | = |
| corint | Basilisk | veh | G | T2 | lrpc | plasma | _plasma_ | = |
| cortron | Catalyst | veh | G | T2 | tactical |  | _tactical_ | = |
| corjuno | Juno | veh | G | T1 | juno |  | _juno_ | = |
| corgate | Overseer | veh | G | T2 | shield |  | _shield_ | = |
| corfatf | Naval Pinpointer | sub | G | T2 | targeting |  | _targeting_ | = |
| cortarg | Pinpointer | veh | G | T2 | targeting |  | _targeting_ | = |
| corsd | Nemesis | veh | G | T2 | intrusion |  | _intrusion_ | = |
| corason | Advanced Sonar Station | sub | S | T2 | sonar |  | _sonar_ | = |
| corfmine3 | Heavy Mine | sub | G | T1 | mine |  | _mine_ | = |
| cormine1 | Light Mine | veh | G | T1 | mine |  | _mine_ | = |
| cormine2 | Medium Mine | veh | G | T1 | mine |  | _mine_ | = |
| cormine3 | Heavy Mine | veh | G | T1 | mine |  | _mine_ | = |
| cordrag | Dragon's Teeth | veh | G | T1 | wall |  | _wall_ | = |
| corfdrag | Shark's Teeth | sub | G | T1 | wall |  | _wall_ | = |
| corfort | Fortification Wall | veh | G | T2 | wall |  |  |  |
| coreyes | Beholder | veh | G | T1 | other | eyes | _eyes_ | = |

### leg (194)

| Unità | Nome nel gioco | mtype | Strato | Livello | Categoria | Ruolo | Liste di STAI | Esito |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| legcom | Legion Commander | amp | X | T1 | commander |  |  |  |
| legdecom | Legion Commander | amp | X | T2 | decoy |  |  |  |
| legca | Legion Construction Aircraft | air | A | T1 | con |  |  |  |
| legch | Construction Hovercraft | hov | G | T1 | con |  |  |  |
| legck | Legion Construction Bot | bot | G | T1 | con |  |  |  |
| legcv | Legion Construction Vehicle | veh | G | T1 | con |  |  |  |
| legnavyconship | Construction Ship | shp | G | T1 | con |  |  |  |
| legotter | Otter | amp | X | T1 | con |  |  |  |
| legspcon | Construction Seaplane | air | A | T1 | con |  |  |  |
| legaca | Advanced Construction Aircraft | air | A | T2 | con |  |  |  |
| legack | Advanced Construction Bot | bot | G | T2 | con |  |  |  |
| legacv | Advanced Construction Vehicle | veh | G | T2 | con |  |  |  |
| leganavyconsub | Advanced Construction Submarine | sub | S | T2 | con |  |  |  |
| legaceb | Proteus | bot | G | T2 | con | engineer |  | nuovo |
| leganavyengineer | Artifex | shp | G | T2 | con | engineer |  | nuovo |
| legafcv | Aceso | veh | G | T2 | engineer |  |  |  |
| leginfestor | Infestor | bot | G | T2 | engineer |  |  |  |
| legmlv | Sapper | veh | G | T1 | engineer | miner |  | nuovo |
| legnavyrezsub | Dionysus | sub | S | T1 | rez |  |  |  |
| legrezbot | Zagreus | bot | G | T1 | rez |  |  |  |
| legaspy | Eidolon | bot | G | T2 | spy |  |  |  |
| legamphtank | Cetus | amp | X | T1 | attack | amphibious |  | nuovo |
| legamph | Telchine | amp | X | T2 | attack | amphibious |  | nuovo |
| legjav | Javelin | amp | X | T3 | attack | amphibious |  | nuovo |
| legrail | Lance | veh | G | T1 | attack | antiair |  | nuovo |
| legbal | Ballista | bot | G | T1 | attack | artillery |  | nuovo |
| legbar | Barrage | veh | G | T1 | attack | artillery |  | nuovo |
| legnavyartyship | Octeres | shp | G | T1 | attack | artillery |  | nuovo |
| legamcluster | Cleaver | veh | G | T2 | attack | artillery |  | nuovo |
| leganavyartyship | Corinth | shp | G | T2 | attack | artillery |  | nuovo |
| legbart | Belcher | bot | G | T2 | attack | artillery |  | nuovo |
| leginf | Inferno | veh | G | T2 | attack | artillery |  | nuovo |
| legelrpcmech | Astraeus | bot | G | T3 | attack | artillery |  | nuovo |
| leggat | Decurion | veh | G | T1 | attack | battle |  | nuovo |
| leglob | Satyr | bot | G | T1 | attack | battle |  | nuovo |
| legnavyfrigate | Argonaut | shp | G | T1 | attack | battle |  | nuovo |
| legner | Nereus | hov | G | T1 | attack | battle |  | nuovo |
| legaheattank | Prometheus | veh | G | T2 | attack | battle |  | nuovo |
| leganavycruiser | Thalassa | shp | G | T2 | attack | battle |  | nuovo |
| legaskirmtank | Gladiator | veh | G | T2 | attack | battle |  | nuovo |
| legfloat | Triton | hov | G | T2 | attack | battle |  | nuovo |
| legkeres | Keres | veh | G | T3 | attack | battle |  | nuovo |
| legcar | Cardea | hov | G | T1 | attack | break |  | nuovo |
| legkark | Karkinos | bot | G | T1 | attack | break |  | nuovo |
| legnavydestro | Syracusia | shp | G | T1 | attack | break |  | nuovo |
| leganavyantiswarm | Leocampus | shp | G | T2 | attack | break |  | nuovo |
| leganavybattleship | Scylla | hov | G | T2 | attack | break |  | nuovo |
| leganavyflagship | Neptune | shp | G | T2 | attack | break |  | nuovo |
| leginc | Incinerator | bot | G | T2 | attack | break |  | nuovo |
| legshot | Phalanx | bot | G | T2 | attack | break |  | nuovo |
| legsrail | Arquebus | bot | G | T2 | attack | break |  | nuovo |
| legeallterrainmech | Myrmidon | bot | G | T3 | attack | break |  | nuovo |
| legeheatraymech | Sol Invictus | amp | X | T3 | attack | break |  | nuovo |
| legehovertank | Charybdis | hov | G | T3 | attack | break |  | nuovo |
| legerailtank | Daedalus | veh | G | T3 | attack | break |  | nuovo |
| legeshotgunmech | Praetorian | bot | G | T3 | attack | break |  | nuovo |
| legcen | Phobos | bot | G | T1 | attack | raider |  | nuovo |
| leggob | Goblin | bot | G | T1 | attack | raider |  | nuovo |
| leghades | Alaris | veh | G | T1 | attack | raider |  | nuovo |
| leghelios | Helios | veh | G | T1 | attack | raider |  | nuovo |
| legsh | Glaucus | hov | G | T1 | attack | raider |  | nuovo |
| legmrv | Quickshot | veh | G | T2 | attack | raider |  | nuovo |
| legstr | Hoplite | bot | G | T2 | attack | raider |  | nuovo |
| legmh | Salacia | hov | G | T1 | attack | rocketer |  | nuovo |
| leganavymissileship | Ultor | shp | G | T2 | attack | rocketer |  | nuovo |
| legavroc | Boreas | veh | G | T2 | attack | rocketer |  | nuovo |
| leghrk | Thanatos | bot | G | T2 | attack | rocketer |  | nuovo |
| legmed | Medusa | veh | G | T2 | attack | rocketer |  | nuovo |
| legnavyscout | Hippocampus | shp | G | T1 | attack | scout |  | nuovo |
| legscout | Wheelie | veh | G | T1 | attack | scout |  | nuovo |
| legnavysub | Ketea | sub | S | T1 | sub | raider |  | nuovo |
| leganavybattlesub | Architeuthis | sub | S | T2 | sub | raider |  | nuovo |
| leganavyheavysub | Sphyrna | sub | S | T2 | sub | subkiller |  | nuovo |
| legaabot | Toxotai | amp | X | T1 | antiair |  |  |  |
| legah | Alpheus | hov | G | T1 | antiair |  |  |  |
| legnavyaaship | Iapetus | shp | G | T1 | antiair |  |  |  |
| legadvaabot | Aquilon | amp | X | T2 | antiair |  |  |  |
| leganavyaaship | Notus | shp | G | T2 | antiair |  |  |  |
| legvflak | Charon | veh | G | T2 | antiair |  |  |  |
| legsnapper | Snapper | amp | X | T2 | crawler |  |  |  |
| legspcarrier | Hecatoncheir | air | A | T1 | carrier |  |  |  |
| legvcarry | Mantis | veh | G | T2 | carrier |  |  |  |
| leganavyantinukecarrier | Hecate | shp | G | T2 | antinuke |  |  |  |
| legavantinuke | Hera | veh | G | T2 | antinuke |  |  |  |
| legajamk | Tiresias | bot | G | T2 | jammer |  |  |  |
| leganavyradjamship | Dolus | shp | G | T2 | jammer |  |  |  |
| legavjam | Cicero | veh | G | T2 | jammer |  |  |  |
| legaradk | Euclid | bot | G | T2 | radar |  |  |  |
| legavrad | Pheme | veh | G | T2 | radar |  |  |  |
| legfig | Noctua | air | A | T1 | fighter |  |  |  |
| legspfighter | Astrapios | air | A | T1 | fighter |  |  |  |
| legafigdef | Ajax | air | A | T2 | fighter |  |  |  |
| legvenator | Venator | air | A | T2 | fighter |  |  |  |
| legcib | Blindfold | air | A | T1 | bomber |  |  |  |
| legkam | Martyr | air | A | T1 | bomber |  |  |  |
| legspbomber | Pyrphoros | air | A | T1 | bomber |  |  |  |
| legmineb | Harbinger | air | A | T2 | bomber |  |  |  |
| legphoenix | Phoenix | air | A | T2 | bomber |  |  |  |
| legmos | Mosquito | air | A | T1 | gunship |  |  |  |
| legspsurfacegunship | Enyo | air | A | T1 | gunship |  |  |  |
| legfort | Tyrannus | air | A | T2 | gunship |  |  |  |
| legsptorpgunship | Ladon | air | A | T1 | torpedoer |  |  |  |
| legatorpbomber | Aesacus | air | A | T2 | torpedoer |  |  |  |
| legspradarsonarplane | Okeanos | air | A | T1 | airscout |  |  |  |
| legwhisper | Whisper | air | A | T2 | airscout |  |  |  |
| legatrans | Hippotes | air | A | T1 | transport |  |  |  |
| leglts | Aeolus | air | A | T1 | transport |  |  |  |
| legstronghold | Stronghold | air | A | T2 | transport |  |  |  |
| legsilo | Supernova | veh | G | T2 | nuke |  |  |  |
| legabm | Aegis | veh | G | T2 | antinuke |  |  |  |
| legjam | Nyx | veh | G | T1 | jammer |  |  |  |
| legajam | Erebus | veh | G | T2 | jammer |  |  |  |
| legfrad | Naval Radar / Sonar Tower | sub | G | T1 | radar |  |  |  |
| legrad | Radar Tower | veh | G | T1 | radar |  |  |  |
| legarad | Advanced Radar Tower | veh | G | T2 | radar |  |  |  |
| legap | Legion Drone Plant | veh | G | T1 | factory |  |  |  |
| leglab | Legion Bot Lab | veh | G | T1 | factory |  |  |  |
| legsy | Shipyard | sub | G | T1 | factory |  |  |  |
| legvp | Legion Vehicle Plant | veh | G | T1 | factory |  |  |  |
| legamphlab | Amphibious Complex | sub | S | T1.5 | factory |  |  |  |
| legfhp | Offshore Hovercraft Platform | sub | G | T1.5 | factory |  |  |  |
| leghp | Hovercraft Platform | veh | G | T1.5 | factory |  |  |  |
| legsplab | Offshore Seaplane Platform | sub | S | T1.5 | factory |  |  |  |
| legaap | Legion Advanced Aircraft Plant | veh | G | T2 | factory |  |  |  |
| legadvshipyard | Advanced Shipyard | sub | G | T2 | factory |  |  |  |
| legalab | Legion Advanced Bot Lab | veh | G | T2 | factory |  |  |  |
| legavp | Advanced Vehicle Plant | veh | G | T2 | factory |  |  |  |
| leggant | Experimental Gantry | veh | G | T3 | factory |  |  |  |
| leggantuw | Experimental Gantry | sub | S | T3 | factory |  |  |  |
| legnanotc | Construction Turret | veh | G | T1 | nano |  |  |  |
| legnanotcplat | Naval Construction Turret | sub | G | T1 | nano |  |  |  |
| legmex | Metal Extractor | veh | X | T1 | mex |  |  |  |
| leganavalmex | Advanced Underwater Metal Extractor | sub | S | T2 | mex |  |  |  |
| legmoho | Advanced Metal Extractor | veh | G | T2 | mex |  |  |  |
| legmohocon | Advanced Metal Fortifier | veh | G | T2 | mex |  |  |  |
| leggeo | Geothermal Powerplant | veh | G | T1 | geo |  |  |  |
| leguwgeo | Offshore Geothermal Powerplant | sub | S | T1 | geo |  |  |  |
| legageo | Advanced Geothermal Powerplant | veh | G | T2 | geo |  |  |  |
| leganavaladvgeo | Advanced Underwater Geothermal Powerplant | sub | S | T2 | geo |  |  |  |
| legrampart | Rampart | veh | G | T2 | geo |  |  |  |
| legadvsol | Advanced Solar Collector | veh | G | T1 | solar |  |  |  |
| legsolar | Solar Collector | veh | G | T1 | solar |  |  |  |
| legwin | Wind Turbine | veh | G | T1 | wind |  |  |  |
| legtide | Tidal Generator | sub | G | T1 | tidal |  |  |  |
| legafus | Advanced Fusion Reactor | veh | G | T2 | fusion |  |  |  |
| leganavalfusion | Naval Fusion Reactor | sub | S | T2 | fusion |  |  |  |
| legfus | Fusion Reactor | veh | G | T2 | fusion |  |  |  |
| legeconv | Energy Converter | veh | G | T1 | converter |  |  |  |
| legfeconv | Naval Energy Converter | sub | G | T1 | converter |  |  |  |
| legadveconv | Advanced Energy Converter | veh | G | T2 | converter |  |  |  |
| leganavaleconv | Naval Advanced Energy Converter | sub | G | T2 | converter |  |  |  |
| legestor | Energy Storage | veh | G | T1 | estor |  |  |  |
| leguwestore | Naval Energy Storage | sub | S | T1 | estor |  |  |  |
| legadvestore | Hardened Energy Storage | veh | X | T2 | estor |  |  |  |
| legmstor | Metal Storage | veh | G | T1 | mstor |  |  |  |
| leguwmstore | Naval Metal Storage | sub | S | T1 | mstor |  |  |  |
| legamstor | Hardened Metal Storage | veh | X | T2 | mstor |  |  |  |
| legfrl | Polybolos | sub | G | T1 | turret | aa1 |  | nuovo |
| legrl | Bramble | veh | G | T1 | turret | aa1 |  | nuovo |
| leglraa | Xyston | veh | G | T2 | turret | aa2 |  | nuovo |
| legrhapsis | Rhapsis | veh | G | T1 | turret | aabomb |  | nuovo |
| leglupara | Lupara | veh | G | T1 | turret | aaheavy |  | nuovo |
| legcluster | Amputator | veh | G | T1 | turret | coast1 |  | nuovo |
| legacluster | Eviscerator | veh | G | T2 | turret | coast2 |  | nuovo |
| leganavalaaturret | Fulmen | sub | G | T2 | turret | flak |  | nuovo |
| legflak | Pluto | veh | G | T2 | turret | flak |  | nuovo |
| legfmg | Gelasma | sub | G | T1 | turret | heavyt |  | nuovo |
| legmg | Cacophony | veh | G | T1 | turret | heavyt |  | nuovo |
| legbastion | Bastion | veh | G | T2 | turret | laser2 |  | nuovo |
| leglht | Pharos | veh | G | T1 | turret | llt |  | nuovo |
| leganavaldefturret | Ionia | sub | G | T2 | turret | naval2 |  | nuovo |
| legdtr | Dragon's Jaw | veh | G | T1 | turret | popup1 |  | nuovo |
| legapopupdef | Chimera | veh | G | T2 | turret | popup2 |  | nuovo |
| legtl | Stheno | sub | G | T1 | turret | torpedo1 |  | nuovo |
| leganavaltorpturret | Delphinus | sub | G | T2 | turret | torpedo2 |  | nuovo |
| legctl | Euryale | veh | G | T1 | turret | torpedoground |  | nuovo |
| legfhive | Naval Hive | sub | G | T1 | hive |  |  |  |
| leghive | Hive | veh | G | T1 | hive |  |  |  |
| legstarfall | Starfall | veh | G | T2 | lrpc | lol |  | nuovo |
| leglrpc | Olympus | veh | G | T2 | lrpc | plasma |  | nuovo |
| legperdition | Perdition | veh | G | T2 | tactical |  |  |  |
| legjuno | Juno | veh | G | T1 | juno |  |  |  |
| legdeflector | Soteria | veh | G | T2 | shield |  |  |  |
| leganavalpinpointer | Naval Pinpointer | sub | G | T2 | targeting |  |  |  |
| legtarg | Pinpointer | veh | G | T2 | targeting |  |  |  |
| legsd | Ichnaea | veh | G | T2 | intrusion |  |  |  |
| leganavalsonarstation | Auscultor | sub | S | T2 | sonar |  |  |  |
| legmine1 | Light Mine | veh | G | T1 | mine |  |  |  |
| legmine2 | Medium Mine | veh | G | T1 | mine |  |  |  |
| legmine3 | Heavy Mine | veh | G | T1 | mine |  |  |  |
| legdrag | Dragon's Teeth | veh | G | T1 | wall |  |  |  |
| legfdrag | Shark's Teeth | sub | G | T1 | wall |  |  |  |
| legforti | Fortification Wall | veh | G | T2 | wall |  |  |  |
| legeyes | Argus | veh | G | T1 | other | eyes |  | nuovo |

## 3. Non costruibili in una partita normale

Unità degli scavenger, sperimentali, evoluzioni dei comandanti, oggetti.

### arm (88)

| Unità | Nome nel gioco | mtype | Strato | Livello | Categoria | Ruolo | Liste di STAI | Esito |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| armcomcon |  | amp | X | T1 | commander |  |  |  |
| armcomlvl10 | Armada Commander Level 10 | amp | X | T1 | commander |  |  |  |
| armcomlvl2 | Armada Commander Level 2 | amp | X | T1 | commander |  |  |  |
| armcomlvl3 | Armada Commander Level 3 | amp | X | T1 | commander |  |  |  |
| armcomlvl4 | Armada Commander Level 4 | amp | X | T1 | commander |  |  |  |
| armcomlvl5 | Armada Commander Level 5 | amp | X | T1 | commander |  |  |  |
| armcomlvl6 | Armada Commander Level 6 | amp | X | T1 | commander |  |  |  |
| armcomlvl7 | Armada Commander Level 7 | amp | X | T1 | commander |  |  |  |
| armcomlvl8 | Armada Commander Level 8 | amp | X | T1 | commander |  |  |  |
| armcomlvl9 | Armada Commander Level 9 | amp | X | T1 | commander |  |  |  |
| armcomnew |  | amp | X | T1 | commander |  |  |  |
| armdecomlvl10 |  | amp | X | T1 | decoy |  |  |  |
| armdecomlvl2 |  | amp | X | T1 | decoy |  |  |  |
| armdecomlvl3 |  | amp | X | T1 | decoy |  |  |  |
| armdecomlvl4 |  | amp | X | T1 | decoy |  |  |  |
| armdecomlvl5 |  | amp | X | T1 | decoy |  |  |  |
| armdecomlvl6 |  | amp | X | T1 | decoy |  |  |  |
| armdecomlvl7 |  | amp | X | T1 | decoy |  |  |  |
| armdecomlvl8 |  | amp | X | T1 | decoy |  |  |  |
| armdecomlvl9 |  | amp | X | T1 | decoy |  |  |  |
| armassistdrone | Assist Drone | air | A | T1 | con |  |  |  |
| armassistdrone_land | Assist Vehicle | amp | X | T1 | con |  |  |  |
| armhaca | Experimental Construction Aircraft | air | A | T3 | con |  |  |  |
| armhack | Butler | bot | G | T3 | con |  |  |  |
| armhacs | Voyager | shp | G | T3 | con |  |  |  |
| armhacv | Consul | veh | G | T3 | con |  |  |  |
| armcomboss | Epic Commander - Final Boss | amp | X | T4 | engineer |  |  |  |
| armfify | Firefly | air | A | T1 | rez |  |  |  |
| armtorps | Torpedo Ship | shp | G | T1 | attack |  |  |  |
| armptt2 | Epic Skater | shp | G | T2 | attack |  |  |  |
| armassimilator | Assimilator | amp | X | T3 | attack |  |  |  |
| armdecadet3 | Epic Dolphin | shp | G | T3 | attack |  |  |  |
| armlunchbox | Lunchbox | amp | X | T3 | attack |  |  |  |
| armmeatball | Meatball | amp | X | T3 | attack |  |  |  |
| armprowl |  | amp | X | T3 | attack |  |  |  |
| armpshipt3 | Epic Ellysaw | shp | G | T3 | attack |  |  |  |
| armpwt4 | Epic Pawn | amp | X | T3 | attack |  |  |  |
| armrattet4 | Ratte | amp | G | T3 | attack |  |  |  |
| armsptkt4 | Epic Recluse | amp | X | T3 | attack |  |  |  |
| armexcalibur | Excalibur | shp | S | T2 | attack | coastbreaker |  | nuovo |
| armzapper | Zapper | veh | G | T1 | attack | paralyzer |  | nuovo |
| armserpt3 | Epic Serpent | sub | S | T3 | sub |  |  |  |
| armvadert4 | Epic Tumbleweed | amp | X | T3 | crawler |  |  |  |
| armdronecarry | Nexus | shp | G | T2 | carrier |  |  |  |
| armtrident | Trident | shp | G | T2 | carrier |  |  |  |
| armdronecarryland | Nexus Terra | veh | G | T3 | carrier |  |  |  |
| armseadragon | Seadragon | sub | S | T2 | nuke |  |  |  |
| armcarry | Haven | shp | G | T2 | antinuke |  | antinukes | = |
| armsfig2 | Cyclone | air | A | T1 | fighter |  |  |  |
| armlichet4 | Epic Liche | air | A | T3 | bomber |  |  |  |
| armthundt4 | Epic Stormbringer | air | A | T3 | bomber |  |  |  |
| armfepocht4 | Flying Epoch | air | A | T3 | gunship |  |  |  |
| armsat | Satellite | air | A | T2 | airscout |  |  |  |
| armdrone | Attack Drone | air | A | T1 | drone |  |  |  |
| armdroneold | Attack Drone | air | A | T1 | drone |  |  |  |
| armtdrone | Depth Charge Drone | air | A | T1 | drone |  |  |  |
| armhaapuw | Advanced Aircraft Plant | sub | S | T2 | factory |  |  |  |
| armapt3 | Experimental Aircraft Plant | veh | G | T3 | factory |  |  |  |
| armhaap | Experimental Aircraft Plant | veh | G | T3 | factory |  |  |  |
| armhalab | Experimental Bot Lab | veh | G | T3 | factory |  |  |  |
| armhasy | Experimental Shipyard | sub | G | T3 | factory |  |  |  |
| armhavp | Experimental Vehicle Plant | veh | G | T3 | factory |  |  |  |
| armnanotc2plat | Advanced Construction Turret | sub | G | T1 | nano |  |  |  |
| armnanotct2 | Advanced Construction Turret | veh | G | T1 | nano |  |  |  |
| armrespawn | Base Builder | sub | G | T1 | nano |  |  |  |
| armshockwave | Shockwave | veh | G | T2 | mex |  |  |  |
| armwint2 | Advanced Wind Turbine | veh | G | T2 | wind |  |  |  |
| armafust3 | Epic Fusion Reactor | veh | G | T3 | fusion |  |  |  |
| armmmkrt3 | Epic Energy Converter | veh | G | T3 | converter |  |  |  |
| armfrock | Scumbag | sub | G | T1 | turret | aabomb |  | nuovo |
| armminivulc | Mini Ragnarok | veh | G | T2 | turret | coast2 |  | nuovo |
| armannit3 | Epic Pulsar | veh | G | T3 | turret | laser2 |  | nuovo |
| armgplat | Gun Platform | sub | G | T1 | turret | llt |  | nuovo |
| armnavaldefturret | Cauteriser | sub | G | T1 | turret | naval1 |  | nuovo |
| armanavaldefturret | Liquifier | sub | G | T2 | turret | naval2 |  | nuovo |
| armlwall | Dragon's Fury | veh | G | T2 | turret | popup2 |  | nuovo |
| armbotrail | Pawn Launcher | veh | G | T2 | lrpc |  |  |  |
| armfgate | Aurora | sub | G | T2 | shield |  |  |  |
| armgatet3 | Asylum | veh | G | T3 | shield |  |  |  |
| armsonar | Sonar Station | sub | S | T1 | sonar |  | _sonar_ | = |
| armpw_wings | Pawn Wings | veh | G | T1 | other |  |  |  |
| arm_hat_halloween_witch |  | veh | G | T1 | object |  |  |  |
| arm_hat_xmas_santa |  | veh | G | T1 | object |  |  |  |
| arm_leftshoulder_nationwars_eec |  | veh | G | T1 | object |  |  |  |
| arm_leftshoulder_nationwars_ger |  | veh | G | T1 | object |  |  |  |
| arm_leftshoulder_nationwars_us |  | veh | G | T1 | object |  |  |  |
| arm_necklace_halloween_broom |  | veh | G | T1 | object |  |  |  |
| arm_necklace_xmas_santabag |  | veh | G | T1 | object |  |  |  |

### cor (104)

| Unità | Nome nel gioco | mtype | Strato | Livello | Categoria | Ruolo | Liste di STAI | Esito |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| corcomcon |  | amp | X | T1 | commander |  |  |  |
| corcomlvl10 | Cortex Commander Level 10 | amp | X | T1 | commander |  |  |  |
| corcomlvl2 | Cortex Commander Level 2 | amp | X | T1 | commander |  |  |  |
| corcomlvl3 | Cortex Commander Level 3 | amp | X | T1 | commander |  |  |  |
| corcomlvl4 | Cortex Commander Level 4 | amp | X | T1 | commander |  |  |  |
| corcomlvl5 | Cortex Commander Level 5 | amp | X | T1 | commander |  |  |  |
| corcomlvl6 | Cortex Commander Level 6 | amp | X | T1 | commander |  |  |  |
| corcomlvl7 | Cortex Commander Level 7 | amp | X | T1 | commander |  |  |  |
| corcomlvl8 | Cortex Commander Level 8 | amp | X | T1 | commander |  |  |  |
| corcomlvl9 | Cortex Commander Level 9 | amp | X | T1 | commander |  |  |  |
| cordecomlvl10 |  | amp | X | T1 | decoy |  |  |  |
| cordecomlvl2 |  | amp | X | T1 | decoy |  |  |  |
| cordecomlvl3 |  | amp | X | T1 | decoy |  |  |  |
| cordecomlvl4 |  | amp | X | T1 | decoy |  |  |  |
| cordecomlvl5 |  | amp | X | T1 | decoy |  |  |  |
| cordecomlvl6 |  | amp | X | T1 | decoy |  |  |  |
| cordecomlvl7 |  | amp | X | T1 | decoy |  |  |  |
| cordecomlvl8 |  | amp | X | T1 | decoy |  |  |  |
| cordecomlvl9 |  | amp | X | T1 | decoy |  |  |  |
| corassistdrone | Assist Drone | air | A | T1 | con |  |  |  |
| corassistdrone_land | Assist Vehicle | amp | X | T1 | con |  |  |  |
| corhaca | Experimental Construction Aircraft | air | A | T3 | con |  |  |  |
| corhack | Twitcher | bot | G | T3 | con |  |  |  |
| corhacs | Pathfinder | shp | G | T3 | con |  |  |  |
| corhacv | Printer | veh | G | T3 | con |  |  |  |
| corforge | Forge | veh | G | T2 | engineer |  |  |  |
| cormandot4 | Epic Commando | amp | X | T2 | engineer |  |  |  |
| corprinter | Printer | veh | G | T2 | engineer |  |  |  |
| corvac | Printer | veh | G | T2 | engineer |  |  |  |
| corcomboss | Epic Commander - Final Boss | amp | X | T4 | engineer |  |  |  |
| corakt4 | Epic Grunt | amp | X | T1 | attack |  |  |  |
| coresuppt3 | Adjudicator | shp | G | T3 | attack |  |  |  |
| corgolt4 | Epic Tzar | amp | G | T3 | attack |  |  |  |
| corkarganetht4 | Epic Karganeth | amp | X | T3 | attack |  |  |  |
| corslrpc | Leviathan | shp | G | T3 | attack |  |  |  |
| corves | Vesuvius | amp | G | T3 | attack |  |  |  |
| corprince | Black Prince | shp | G | T2 | attack | artillery |  | nuovo |
| corftiger | Heat Tiger | veh | G | T2 | attack | battle |  | nuovo |
| corgatreap | Laser Tiger | veh | G | T2 | attack | battle |  | nuovo |
| corkark | Archaic Karkinos | bot | G | T1 | attack | break |  | nuovo |
| cordeadeye | Deadeye | bot | G | T2 | attack | break |  | nuovo |
| corsiegebreaker | Siegebreaker | veh | G | T2 | attack | break |  | nuovo |
| cortorch | Torch | veh | G | T1 | attack | raider |  | nuovo |
| corseal | Alligator | amp | X | T2 | attack | raider | raiders | = |
| corthermite | Thermite | bot | G | T3 | attack | spider |  | nuovo |
| coronager | Onager | sub | S | T2 | sub | coastbreaker |  | nuovo |
| cordronecarry | Disperser | shp | G | T2 | carrier |  |  |  |
| corsentinel | Sentinel | shp | G | T2 | carrier |  |  |  |
| cordronecarryair | Disperser Omni | air | A | T3 | carrier |  |  |  |
| cordesolator | Desolator | sub | S | T2 | nuke |  |  |  |
| corcarry | Oasis | shp | G | T2 | antinuke |  | antinukes | = |
| corphantom | Phantom | amp | X | T2 | radar | scout |  | nuovo |
| corsfig2 | Bat | air | A | T1 | fighter |  |  |  |
| cords | Disgruntler | air | A | T1 | bomber |  |  |  |
| corcrw | Archaic Dragon | air | A | T2 | gunship |  |  |  |
| corcrwt4 | Epic Dragon | air | A | T3 | gunship |  |  |  |
| corfblackhyt4 | Flying Black Hydra | air | A | T3 | gunship |  |  |  |
| corsat | Satellite | air | A | T2 | airscout |  |  |  |
| cordrone | Attack Drone | air | A | T1 | drone |  |  |  |
| cordroneold | Attack Drone | air | A | T1 | drone |  |  |  |
| cortdrone | Depth Charge Drone | air | A | T1 | drone |  |  |  |
| corvacct |  | veh | G | T2 | object |  |  |  |
| corhaapuw | Advanced Aircraft Plant | sub | S | T2 | factory |  |  |  |
| corapt3 | Experimental Aircraft Plant | veh | G | T3 | factory |  |  |  |
| corhaap | Experimental Aircraft Plant | veh | G | T3 | factory |  |  |  |
| corhalab | Experimental Bot Lab | veh | G | T3 | factory |  |  |  |
| corhasy | Experimental Shipyard | sub | G | T3 | factory |  |  |  |
| corhavp | Experimental Vehicle Plant | veh | G | T3 | factory |  |  |  |
| cornanotc2plat | Advanced Construction Turret | sub | G | T1 | nano |  |  |  |
| cornanotct2 | Advanced Construction Turret | veh | G | T1 | nano |  |  |  |
| correspawn | Base Builder | sub | G | T1 | nano |  |  |  |
| corwint2 | Advanced Wind Turbine | veh | G | T2 | wind |  |  |  |
| corafust3 | Epic Fusion Reactor | veh | G | T3 | fusion |  |  |  |
| cormmkrt3 | Epic Energy Converter | veh | G | T3 | converter |  |  |  |
| corscavdtf | Dragon's Maw | veh | G | T1 | turret |  |  |  |
| corscavdtl | Dragon's Claw | veh | G | T1 | turret |  |  |  |
| corscavdtm | Missile Wall | veh | G | T1 | turret |  |  |  |
| corhltfus | Overlord | veh | G | T2 | turret |  |  |  |
| corfrock | Janitor | sub | G | T1 | turret | aabomb |  | nuovo |
| corminibuzz | Mini Calamity | veh | G | T2 | turret | coast2 |  | nuovo |
| corobligator | Obligator | veh | G | T2 | turret | coast2 |  | nuovo |
| cordoomt3 | Epic Bulwark | veh | G | T3 | turret | laser2 |  | nuovo |
| corgplat | Gun Platform | sub | G | T1 | turret | llt |  | nuovo |
| cornavaldefturret | Cyclops | sub | G | T1 | turret | naval1 |  | nuovo |
| coranavaldefturret | Orthrus | sub | G | T2 | turret | naval2 |  | nuovo |
| cormwall | Dragon's Rage | veh | G | T2 | turret | popup2 |  | nuovo |
| corhllllt | Quad Guard | veh | G | T2 | turret | specialt |  | nuovo |
| corfgate | Atoll | sub | G | T2 | shield |  |  |  |
| corgatet3 | Sanctuary | veh | G | T3 | shield |  |  |  |
| corsonar | Sonar Station | sub | S | T1 | sonar |  | _sonar_ | = |
| cormine4 | Medium Mine | veh | G | T1 | mine |  | _mine_ | = |
| corscavdrag | Dragon's Teeth | veh | G | T1 | wall |  |  |  |
| corscavfort | Fortification Wall | veh | G | T1 | wall |  |  |  |
| cor_hat_fightnight |  | veh | G | T1 | object |  |  |  |
| cor_hat_gnome |  | veh | G | T1 | object |  |  |  |
| cor_hat_halloween_mask |  | veh | G | T1 | object |  |  |  |
| cor_hat_halloween_pumpkin |  | veh | G | T1 | object |  |  |  |
| cor_hat_legfn |  | veh | G | T1 | object |  |  |  |
| cor_hat_pirate |  | veh | G | T1 | object |  |  |  |
| cor_hat_viking |  | veh | G | T1 | object |  |  |  |
| cor_hat_xmas_reindeer |  | veh | G | T1 | object |  |  |  |
| cor_leftshoulder_nationwars_eec |  | veh | G | T1 | object |  |  |  |
| cor_leftshoulder_nationwars_ger |  | veh | G | T1 | object |  |  |  |
| cor_leftshoulder_nationwars_us |  | veh | G | T1 | object |  |  |  |

### leg (72)

| Unità | Nome nel gioco | mtype | Strato | Livello | Categoria | Ruolo | Liste di STAI | Esito |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| legcomecon | Economy Commander | amp | X | T1 | commander |  |  |  |
| legcomlvl10 | Legion Commander Level 10 | amp | X | T1 | commander |  |  |  |
| legcomlvl2 | Legion Commander Level 2 | amp | X | T1 | commander |  |  |  |
| legcomlvl3 | Legion Commander Level 3 | amp | X | T1 | commander |  |  |  |
| legcomlvl4 | Legion Commander Level 4 | amp | X | T1 | commander |  |  |  |
| legcomlvl5 | Legion Commander Level 5 | amp | X | T1 | commander |  |  |  |
| legcomlvl6 | Legion Commander Level 6 | amp | X | T1 | commander |  |  |  |
| legcomlvl7 | Legion Commander Level 7 | amp | X | T1 | commander |  |  |  |
| legcomlvl8 | Legion Commander Level 8 | amp | X | T1 | commander |  |  |  |
| legcomlvl9 | Legion Commander Level 9 | amp | X | T1 | commander |  |  |  |
| legcomoff | Offensive Commander | amp | X | T1 | commander |  |  |  |
| legcomt2com | Combat Commander | amp | X | T1 | commander |  |  |  |
| legcomt2def | Tactical Defense Commander | amp | X | T1 | commander |  |  |  |
| legcomt2off | Tactical Offense Commander | amp | X | T1 | commander |  |  |  |
| legdecomlvl10 |  | amp | X | T1 | decoy |  |  |  |
| legdecomlvl2 |  | amp | X | T1 | decoy |  |  |  |
| legdecomlvl3 |  | amp | X | T1 | decoy |  |  |  |
| legdecomlvl4 |  | amp | X | T1 | decoy |  |  |  |
| legdecomlvl5 |  | amp | X | T1 | decoy |  |  |  |
| legdecomlvl6 |  | amp | X | T1 | decoy |  |  |  |
| legdecomlvl7 |  | amp | X | T1 | decoy |  |  |  |
| legdecomlvl8 |  | amp | X | T1 | decoy |  |  |  |
| legdecomlvl9 |  | amp | X | T1 | decoy |  |  |  |
| legassistdrone | Assist Drone | air | A | T1 | con |  |  |  |
| legassistdrone_land | Assist Vehicle | amp | X | T1 | con |  |  |  |
| leghaca | Experimental Construction Aircraft | air | A | T2 | con |  |  |  |
| leghack | Proteus | bot | G | T2 | con |  |  |  |
| leghacv | Aceso | veh | G | T2 | con |  |  |  |
| babyleggob |  | bot | G | T1 | attack |  |  |  |
| babyleglob |  | bot | G | T1 | attack |  |  |  |
| leggobt3 | Epic Goblin | bot | G | T1 | attack |  |  |  |
| babylegshot |  | bot | G | T2 | attack |  |  |  |
| leegmech | Praetorian | bot | G | T3 | attack |  |  |  |
| legapollyon | Apollyon | amp | G | T3 | attack |  |  |  |
| legeheatraymech_old | Archaic Sol Invictus | amp | X | T3 | attack |  |  |  |
| legsrailt4 | Epic Arquebus | amp | X | T3 | attack |  |  |  |
| legpede | Mukade | bot | G | T3 | attack | break |  | nuovo |
| legbunk | Pilum | bot | G | T3 | attack | raider |  | nuovo |
| legionnaire | Legionnaire | air | A | T2 | fighter |  |  |  |
| legnap | Wildfire | air | A | T2 | bomber |  |  |  |
| legmost3 | Epic Mosquito | air | A | T1 | gunship |  |  |  |
| legfortt4 | Epic Tyrannus | air | A | T3 | gunship |  |  |  |
| babylegdrone |  | air | A | T1 | drone |  |  |  |
| babylegheavydrone |  | air | A | T1 | drone |  |  |  |
| legdrone | Legion Drone | air | A | T1 | drone |  |  |  |
| legheavydrone | Legion Heavy Drone | air | A | T1 | drone |  |  |  |
| legheavydronesmall | Legion Heavy Drone | air | A | T1 | drone |  |  |  |
| legapt3 | Experimental Aircraft Gantry | veh | G | T3 | factory |  |  |  |
| leghaap | Legion Experimental Aircraft Plant | veh | G | T3 | factory |  |  |  |
| leghalab | Experimental Bot Lab | veh | G | T3 | factory |  |  |  |
| leghavp | Experimental Vehicle Plant | veh | G | T3 | factory |  |  |  |
| legnanotcbase | Base Builder | sub | G | T1 | nano |  |  |  |
| legmohoconct | Advanced Metal Fortifier | veh | G | T2 | nano |  |  |  |
| legnanotct2 | Advanced Construction Turret | veh | G | T2 | nano |  |  |  |
| legnanotct2plat | Advanced Construction Turret | sub | G | T2 | nano |  |  |  |
| legmext15 | Overcharged Metal Extractor | veh | X | T1 | mex |  |  |  |
| legmohobp | Fortifier | veh | G | T2 | mex |  |  |  |
| legmohoconin | Advanced Metal Fortifier | veh | G | T2 | mex |  |  |  |
| legwint2 | Advanced Wind Turbine | veh | G | T2 | wind |  |  |  |
| legafust3 | Epic Fusion Reactor | veh | G | T3 | fusion |  |  |  |
| legadveconvt3 | Epic Energy Converter | veh | G | T3 | converter |  |  |  |
| legministarfall | Mini Starfall | veh | G | T2 | turret | coast2 |  | nuovo |
| legnavaldefturret | Phorcys | sub | G | T1 | turret | naval1 |  | nuovo |
| legdtf | Dragon's Maw | veh | G | T1 | turret | popup1 |  | nuovo |
| legdtl | Dragon's Claw | veh | G | T1 | turret | popup1 |  | nuovo |
| legdtm | Dragon's Tail | veh | G | T1 | turret | popup1 |  | nuovo |
| legbombard | Bombardier | veh | G | T2 | turret | popup2 |  | nuovo |
| legrwall | Dragon's Constitution | veh | G | T2 | turret | popup2 |  | nuovo |
| leggatet3 | Elysium | veh | G | T3 | shield |  |  |  |
| legvision | Vision | veh | G | T1 | other |  |  |  |
| leg_hat_halloween_mask |  | veh | G | T1 | object |  |  |  |
| legmohobpct | Fortifier | veh | G | T1 | object |  |  |  |

### scav (25)

| Unità | Nome nel gioco | mtype | Strato | Livello | Categoria | Ruolo | Liste di STAI | Esito |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| armscavengerbossv2_easy |  | amp | X | T1 | attack |  |  |  |
| armscavengerbossv2_epic |  | amp | X | T1 | attack |  |  |  |
| armscavengerbossv2_hard |  | amp | X | T1 | attack |  |  |  |
| armscavengerbossv2_normal |  | amp | X | T1 | attack |  |  |  |
| armscavengerbossv2_veryeasy |  | amp | X | T1 | attack |  |  |  |
| armscavengerbossv2_veryhard |  | amp | X | T1 | attack |  |  |  |
| scavengerbossv4_easy |  | amp | X | T1 | attack |  |  |  |
| scavengerbossv4_epic |  | amp | X | T1 | attack |  |  |  |
| scavengerbossv4_hard |  | amp | X | T1 | attack |  |  |  |
| scavengerbossv4_normal |  | amp | X | T1 | attack |  |  |  |
| scavengerbossv4_veryeasy |  | amp | X | T1 | attack |  |  |  |
| scavengerbossv4_veryhard |  | amp | X | T1 | attack |  |  |  |
| scavmist | Mist | veh | G | T1 | crawler |  |  |  |
| scavmistxl | Mist | veh | G | T1 | crawler |  |  |  |
| scavmistxxl | Mist | veh | G | T1 | crawler |  |  |  |
| scavwraith | Scav Wraith | air | A | T1 | drone |  |  |  |
| scavbeacon_t1 | Teleport Beacon Level 1 | veh | X | T1 | turret |  |  |  |
| scavbeacon_t2 | Teleport Beacon Level 2 | veh | X | T1 | turret |  |  |  |
| scavbeacon_t3 | Teleport Beacon Level 3 | veh | X | T1 | turret |  |  |  |
| scavbeacon_t4 | Teleport Beacon Level 4 | veh | X | T1 | turret |  |  |  |
| scavempspawner | New Nuke Spawner | veh | G | T1 | turret |  |  |  |
| scavtacnukespawner | Tactical Nuke Drop | veh | G | T1 | turret |  |  |  |
| scavengerdroppod | Scavenger Droppod | veh | G | T1 | other |  |  |  |
| scavengerdroppodfriendly | Friendly Droppod | veh | G | T1 | other |  |  |  |
| scavsafeareabeacon | Spreader | veh | G | T1 | other |  |  |  |

### raptor (127)

| Unità | Nome nel gioco | mtype | Strato | Livello | Categoria | Ruolo | Liste di STAI | Esito |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| raptor_land_swarmer_heal_t1_v1 | Juvenile Healer | hov | G | T1 | engineer |  |  |  |
| raptor_land_swarmer_heal_t2_v1 | Healer | hov | G | T1 | engineer |  |  |  |
| raptor_land_swarmer_heal_t3_v1 | Mature Healer | hov | G | T1 | engineer |  |  |  |
| raptor_land_swarmer_heal_t4_v1 | Apex Healer | hov | G | T1 | engineer |  |  |  |
| raptor_matriarch_healer | Healer Matriarch | hov | G | T1 | engineer |  |  |  |
| raptor_6legged_l |  | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_arty_acid_t2_v1 | Acid Mortar | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_arty_acid_t4_v1 | Apex Acid Mortar | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_arty_basic_t2_v1 | Mortar | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_arty_basic_t4_v1 | Apex Mortar | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_arty_emp_t2_v1 | Paralyzing Mortar | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_arty_emp_t4_v1 | Apex Paralyzing Mortar | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_assault_acid_t2_v1 | All-Terrain Acid Brawler | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_assault_basic_t2_v1 | All-Terrain Brawler | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_assault_basic_t2_v2 | All-Terrain Brawler | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_assault_basic_t2_v3 | All-Terrain Brawler | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_assault_basic_t4_v1 | Apex All-Terrain Brawler | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_assault_basic_t4_v2 | Apex All-Terrain Brawler | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_assault_emp_t2_v1 | All-Terrain Paralyzing Brawler | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_swarmer_acid_t2_v1 | All-Terrain Acid Spitter | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_swarmer_basic_t2_v1 | All-Terrain Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_swarmer_basic_t3_v1 | Mature All-Terrain Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_swarmer_basic_t4_v1 | Apex All-Terrain Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_swarmer_emp_t2_v1 | All-Terrain Paralyzer | hov | G | T1 | attack |  |  |  |
| raptor_allterrain_swarmer_fire_t2_v1 | All-Terrain Pyro | hov | G | T1 | attack |  |  |  |
| raptor_land_assault_acid_t2_v1 | Apex Acid Spitter | hov | G | T1 | attack |  |  |  |
| raptor_land_assault_basic_t2_v1 | Brawler | hov | G | T1 | attack |  |  |  |
| raptor_land_assault_basic_t2_v2 | Brawler | hov | G | T1 | attack |  |  |  |
| raptor_land_assault_basic_t2_v3 | Brawler | hov | G | T1 | attack |  |  |  |
| raptor_land_assault_basic_t4_v1 | Apex Brawler | hov | G | T1 | attack |  |  |  |
| raptor_land_assault_basic_t4_v2 | Apex Brawler | hov | G | T1 | attack |  |  |  |
| raptor_land_assault_emp_t2_v1 | Paralyzing Brawler | hov | G | T1 | attack |  |  |  |
| raptor_land_assault_spectre_t2_v1 | Spectre Brawler | hov | G | T1 | attack |  |  |  |
| raptor_land_assault_spectre_t4_v1 | Apex Spectre Brawler | hov | G | T1 | attack |  |  |  |
| raptor_land_spiker_basic_t2_v1 | Spiker | hov | G | T1 | attack |  |  |  |
| raptor_land_spiker_basic_t4_v1 | Apex Spiker | hov | G | T1 | attack |  |  |  |
| raptor_land_spiker_spectre_t4_v1 | Apex Spectre Spiker | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_acids_t2_v1 | Acid Spitter | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_basic_t1_v1 | Juvenile Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_basic_t2_v1 | Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_basic_t2_v2 | Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_basic_t2_v3 | Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_basic_t2_v4 | Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_basic_t3_v1 | Mature Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_basic_t3_v2 | Mature Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_basic_t3_v3 | Mature Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_basic_t4_v1 | Apex Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_basic_t4_v2 | Apex Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_brood_t2_v1 | Hatchling | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_brood_t3_v1 | Mature Hatchling | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_brood_t4_v1 | Apex Hatchling | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_emp_t2_v1 | Paralyzing Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_fire_t2_v1 | Pyro | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_fire_t4_v1 | Apex Pyro | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_spectre_t3_v1 | Spectre Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_land_swarmer_spectre_t4_v1 | Apex Spectre Swarmer | hov | G | T1 | attack |  |  |  |
| raptor_matriarch_acid | Acid Matriarch | hov | G | T1 | attack |  |  |  |
| raptor_matriarch_basic | Matriarch | hov | G | T1 | attack |  |  |  |
| raptor_matriarch_electric | Paralyzer Matriarch | hov | G | T1 | attack |  |  |  |
| raptor_matriarch_fire | Pyro Matriarch | hov | G | T1 | attack |  |  |  |
| raptor_matriarch_spectre | Spectre Matriarch | hov | G | T1 | attack |  |  |  |
| raptor_queen_easy | Raptor Queen - Final Boss | hov | G | T1 | attack |  |  |  |
| raptor_queen_epic | Raptor Queen - Final Boss | hov | G | T1 | attack |  |  |  |
| raptor_queen_hard | Raptor Queen - Final Boss | hov | G | T1 | attack |  |  |  |
| raptor_queen_normal | Raptor Queen - Final Boss | hov | G | T1 | attack |  |  |  |
| raptor_queen_veryeasy | Raptor Queen - Final Boss | hov | G | T1 | attack |  |  |  |
| raptor_queen_veryhard | Raptor Queen - Final Boss | hov | G | T1 | attack |  |  |  |
| raptorartillery |  | hov | G | T1 | attack |  |  |  |
| raptor_air_kamikaze_basic_t2_v1 | Flying Kamikaze | air | A | T1 | crawler |  |  |  |
| raptor_land_kamikaze_basic_t2_v1 | Kamikaze | hov | G | T1 | crawler |  |  |  |
| raptor_land_kamikaze_basic_t4_v1 | Apex Kamikaze | hov | G | T1 | crawler |  |  |  |
| raptor_land_kamikaze_emp_t2_v1 | Paralyzing Kamikaze | hov | G | T1 | crawler |  |  |  |
| raptor_land_kamikaze_emp_t4_v1 | Apex Paralyzing Kamikaze | hov | G | T1 | crawler |  |  |  |
| raptor_allterrain_arty_brood_t2_v1 | Hatchling Artillery | hov | G | T1 | radar |  |  |  |
| raptor_allterrain_arty_brood_t4_v1 | Apex Hatchling Artillery | hov | G | T1 | radar |  |  |  |
| raptorh1b | Cleaner | hov | G | T1 | radar |  |  |  |
| raptorh5 | Overseer | hov | G | T1 | radar |  |  |  |
| raptor_air_fighter_basic_t1_v1 | Juvenile Airfighter | air | A | T1 | fighter |  |  |  |
| raptor_air_fighter_basic_t2_v1 | Airfighter | air | A | T1 | fighter |  |  |  |
| raptor_air_fighter_basic_t2_v2 | Airfighter | air | A | T1 | fighter |  |  |  |
| raptor_air_fighter_basic_t2_v3 | Airfighter | air | A | T1 | fighter |  |  |  |
| raptor_air_fighter_basic_t2_v4 | Airfighter | air | A | T1 | fighter |  |  |  |
| raptor_air_fighter_basic_t4_v1 | Apex Airfighter | air | A | T1 | fighter |  |  |  |
| raptor_air_gunship_antiair_t2_v1 |  | air | A | T1 | fighter |  |  |  |
| raptor_air_bomber_acid_t2_v1 | Acid Bombardier | air | A | T1 | bomber |  |  |  |
| raptor_air_bomber_basic_t1_v1 | Juvenile Bombardier | air | A | T1 | bomber |  |  |  |
| raptor_air_bomber_basic_t2_v1 | Bombardier | air | A | T1 | bomber |  |  |  |
| raptor_air_bomber_basic_t2_v2 | Bombardier | air | A | T1 | bomber |  |  |  |
| raptor_air_bomber_basic_t4_v1 | Apex Bombardier | air | A | T1 | bomber |  |  |  |
| raptor_air_bomber_basic_t4_v2 | Apex Bombardier | air | A | T1 | bomber |  |  |  |
| raptor_air_bomber_brood_t4_v2 | Hatchling Bomber | air | A | T1 | bomber |  |  |  |
| raptor_air_bomber_brood_t4_v3 | Hatchling Bomber | air | A | T1 | bomber |  |  |  |
| raptor_air_bomber_brood_t4_v4 | Hatchling Bomber | air | A | T1 | bomber |  |  |  |
| raptor_air_bomber_emp_t2_v1 | Paralyzing Bombardier | air | A | T1 | bomber |  |  |  |
| raptor_air_gunship_basic_t2_v1 |  | air | A | T1 | gunship |  |  |  |
| raptor_air_gunship_emp_t2_v1 |  | air | A | T1 | gunship |  |  |  |
| raptor_air_gunship_fire_t2_v1 |  | air | A | T1 | gunship |  |  |  |
| raptor_air_gunship_acid_t2_v1 |  | air | A | T1 | airscout |  |  |  |
| raptor_air_scout_basic_t2_v1 | Observer | air | A | T1 | airscout |  |  |  |
| raptor_air_scout_basic_t3_v1 | Mature Observer | air | A | T1 | airscout |  |  |  |
| raptor_air_scout_basic_t4_v1 | Apex Observer | air | A | T1 | airscout |  |  |  |
| raptor_turret_antinuke_t2_v1 | Anti-Nuke Tentacle | veh | G | T1 | antinuke |  |  |  |
| raptor_turret_antinuke_t3_v1 | Mature Anti-Nuke Tentacle | veh | G | T1 | antinuke |  |  |  |
| raptor_antinuke | Raptor Antinuke | veh | G | T2 | antinuke |  |  |  |
| raptor_turret_brood_t2_v1 | Brood Tentacle | veh | G | T1 | radar |  |  |  |
| raptor_turret_brood_t3_v1 | Mature Brood Tentacle | veh | G | T1 | radar |  |  |  |
| raptor_turret_brood_t4_v1 | Apex Brood Tentacle | veh | G | T1 | radar |  |  |  |
| raptor_worm_green |  | veh | G | T1 | radar |  |  |  |
| raptor_hive | Raptor Hive | veh | G | T1 | nano |  |  |  |
| raptor_turret_acid_t2_v1 | Acid Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_acid_t3_v1 | Mature Acid Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_acid_t4_v1 | Apex Acid Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_antiair_t2_v1 | Anti-Air Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_antiair_t3_v1 | Mature Anti-Air Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_antiair_t4_v1 | Apex Anti-Air Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_basic_t2_v1 | Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_basic_t3_v1 | Mature Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_basic_t4_v1 | Apex Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_burrow_t2_v1 | Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_emp_t2_v1 | Paralyzer Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_emp_t3_v1 | Mature Paralyzer Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_emp_t4_v1 | Apex Paralyzer Tentacle | veh | G | T1 | turret |  |  |  |
| raptor_turret_acid_t4_v2 | Apex Acid Tentacle | veh | G | T1 | tactical |  |  |  |
| raptor_turret_basic_t4_v2 | Apex Tentacle | veh | G | T1 | tactical |  |  |  |
| raptor_turret_emp_t4_v2 | Apex Paralyzer Tentacle | veh | G | T1 | tactical |  |  |  |
| raptor_turret_meteor_t4_v1 | Meteor Tentacle | veh | G | T1 | tactical |  |  |  |
| raptor_turret_brood_t4_v2 | Apex Brood Tentacle | veh | G | T1 | juno |  |  |  |

### unknown (89)

| Unità | Nome nel gioco | mtype | Strato | Livello | Categoria | Ruolo | Liste di STAI | Esito |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| dummycom |  | amp | X | T1 | con |  |  |  |
| squadarmpw |  | bot | G | T1 | attack |  |  |  |
| squadcorak |  | bot | G | T1 | attack |  |  |  |
| squadcorakt4 |  | amp | X | T1 | attack |  |  |  |
| volcano_projectile_unit |  | bot | G | T1 | attack |  |  |  |
| squadarmsptk |  | bot | G | T2 | attack |  |  |  |
| squadarmpwt4 |  | amp | X | T3 | attack |  |  |  |
| squadarmsptkt4 |  | amp | X | T3 | attack |  |  |  |
| squadcorkarg |  | bot | G | T3 | attack |  |  |  |
| squadcorkarganetht4 |  | amp | X | T3 | attack |  |  |  |
| ceg_test_projectile_unit |  | amp | X | T1 | other |  |  |  |
| critter_ant | Ant | bot | G | T1 | object |  |  |  |
| critter_crab | Crab | amp | G | T1 | object |  |  |  |
| critter_duck | Duck | bot | G | T1 | object |  |  |  |
| critter_goldfish | Goldfish | sub | G | T1 | object |  |  |  |
| critter_gull | Seagull | air | A | T1 | object |  |  |  |
| critter_penguin | Penguin | bot | G | T1 | object |  |  |  |
| critter_penguinbro | Penguin Bro | bot | G | T1 | object |  |  |  |
| critter_penguinking | Penguin King | bot | G | T1 | object |  |  |  |
| dbg_sphere | dbg_sphere | bot | G | T1 | object |  |  |  |
| dbg_sphere_fullmetal | dbg_sphere | bot | G | T1 | object |  |  |  |
| dice | Dice | bot | G | T1 | object |  |  |  |
| lootboxbronze | Bronze Resource Generator | hov | G | T1 | object |  |  |  |
| lootboxgold | Gold Resource Generator | hov | G | T1 | object |  |  |  |
| lootboxplatinum | Platinum Resource Generator | hov | G | T1 | object |  |  |  |
| lootboxsilver | Silver Resource Generator | hov | G | T1 | object |  |  |  |
| pbr_cube | PBR Test Cube Thing | bot | G | T1 | object |  |  |  |
| xmasball1_1 | Xmas ball | bot | G | T1 | object |  |  |  |
| xmasball1_2 | Xmas ball | bot | G | T1 | object |  |  |  |
| xmasball1_3 | Xmas ball | bot | G | T1 | object |  |  |  |
| xmasball1_4 | Xmas ball | bot | G | T1 | object |  |  |  |
| xmasball1_5 | Xmas ball | bot | G | T1 | object |  |  |  |
| xmasball1_6 | Xmas ball | bot | G | T1 | object |  |  |  |
| xmasball2_1 | Xmas ball | bot | G | T1 | object |  |  |  |
| xmasball2_2 | Xmas ball | bot | G | T1 | object |  |  |  |
| xmasball2_3 | Xmas ball | bot | G | T1 | object |  |  |  |
| xmasball2_4 | Xmas ball | bot | G | T1 | object |  |  |  |
| xmasball2_5 | Xmas ball | bot | G | T1 | object |  |  |  |
| xmasball2_6 | Xmas ball | bot | G | T1 | object |  |  |  |
| meteor | Meteor | veh | G | T1 | turret |  |  |  |
| nuketest | New Nuke Spawner | veh | G | T1 | turret |  |  |  |
| nuketestcor | New Nuke Spawner | veh | G | T1 | turret |  |  |  |
| nuketestorg | Original Arm Nuke Spawner | veh | G | T1 | turret |  |  |  |
| freefusion | Free Fusion Reactor | veh | G | T2 | other |  |  |  |
| mission_command_tower | Command Tower | veh | G | T2 | other |  |  |  |
| resourcecheat | INFINITE RESOURCES | veh | G | T2 | other |  |  |  |
| comeffigylvl1 |  | veh | X | T1 | object |  |  |  |
| comeffigylvl2 |  | veh | X | T1 | object |  |  |  |
| comeffigylvl3 |  | veh | X | T1 | object |  |  |  |
| comeffigylvl4 |  | veh | X | T1 | object |  |  |  |
| comeffigylvl5 |  | veh | X | T1 | object |  |  |  |
| lootboxnano_t1_var1 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t1_var2 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t1_var3 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t1_var4 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t1_var5 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t1_var6 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t1_var7 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t1_var8 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t1_var9 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t2_var1 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t2_var2 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t2_var3 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t2_var4 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t2_var5 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t2_var6 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t2_var7 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t2_var8 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t2_var9 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t3_var1 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t3_var2 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t3_var3 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t3_var4 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t3_var5 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t3_var6 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t3_var7 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t3_var8 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t3_var9 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t4_var1 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t4_var2 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t4_var3 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t4_var4 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t4_var5 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t4_var6 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t4_var7 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t4_var8 |  | veh | G | T1 | object |  |  |  |
| lootboxnano_t4_var9 |  | veh | G | T1 | object |  |  |  |
| lootdroppod_gold | Lootbox Droppod | veh | G | T1 | object |  |  |  |
| lootdroppod_printer | Lootbox Droppod | veh | G | T1 | object |  |  |  |
