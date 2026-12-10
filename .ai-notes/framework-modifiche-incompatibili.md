# Modifiche incompatibili del framework Shard (branch `shard-polish`)

Per chi adegua un'AI scritta per il framework di `shardST1` (`40bbee9`), per esempio SGO. Una riga per modifica, nell'ordine in cui sono state fatte.

| cosa | prima | dopo | come adeguare un'AI |
|---|---|---|---|
| file del gadget | `luarules/gadgets/ShardAILoader.lua` | `luarules/gadgets/ai_shard_loader.lua` | nessun cambio nel codice dell'AI; aggiornare script, spec e note che nominano il file |
| globale `api` | `spring_lua/boot.lua` lo sostituiva con `fakeapi.lua` (`api.Position()`, `api.vectorFloat()`) | non esiste più | `self.ai.api.Position()` (l'API dell'oggetto AI) o una tabella `{ x = 0, y = 0, z = 0 }` |
| `api.vectorFloat` | vettore finto per `ExecuteCustomCommand` | tolto, come `ExecuteCustomCommand` (era già commentato) | passare i parametri come array a `game:GiveOrder` o usare i metodi di `ShardUnit` (`HoldPosition()`…) |
| globale `os` | `spring_lua/boot.lua` lo sostituiva con `fakeos.lua` (`os.time()` = `Shard.randomseed` o 1) | resta l'`os` dell'ambiente del gadget | per il seme usare `self.ai.randomseed` (per esempio `math.randomseed(self.randomseed or 1)` nell'`Init` della classe dell'AI) |
| `UnitMoveFailed`, `OwnerMoveFailed` | dichiarati in `AIBase`, `ShardAI`, `Unit`, `Behaviour`, mai consegnati (l'engine non li manda ai gadget di BAR) | tolti | togliere i metodi; chi vuole sapere di un movimento fallito guarda `UnitIdle` |
| metodi di `game` | `Test`, `SendToContent`, `ConfigFolderPath`, `StartTimer`, `StopTimer` | tolti (anche in `shard_null`) | togliere le chiamate; per i tempi ci sono i timer del loader |
| risorse di `game` (`GetResourceByName`, `GetResource`, `GetResources`) | campi rinominati in `reserves`, `capacity`, `usage` (gli altri coi nomi dell'engine), una sola tabella condivisa da tutte le risorse e da tutte le AI; anche per un oggetto senza team | campi coi nomi dell'engine: `currentLevel`, `storage`, `pull`, `income`, `expense`, `share`, `sent`, `received`; una tabella per risorsa e per oggetto, riempita di nuovo a ogni chiamata; `nil` per un nome sconosciuto e per un oggetto ally o globale; `Shard:shardify_resource`, `Shard.shardResource`, `Shard.resourceKeyAliases` tolti | leggere `currentLevel`/`storage`/`expense`; copiare in una variabile il numero da tenere; non chiedere risorse da un modulo ally o globale (`Spring.GetTeamResources` per un team dato) |
