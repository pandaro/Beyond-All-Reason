# Modifiche incompatibili del framework Shard (branch `shard-polish`)

Per chi adegua un'AI scritta per il framework di `shardST1` (`40bbee9`), per esempio SGO. Una riga per modifica, nell'ordine in cui sono state fatte.

| cosa | prima | dopo | come adeguare un'AI |
|---|---|---|---|
| file del gadget | `luarules/gadgets/ShardAILoader.lua` | `luarules/gadgets/ai_shard_loader.lua` | nessun cambio nel codice dell'AI; aggiornare script, spec e note che nominano il file |
