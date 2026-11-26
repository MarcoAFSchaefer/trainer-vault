# Architecture

Two files: `main.lua` (everything that happens) and `panel.lua` (what is drawn). `i18n.lua`, `lang/` and `fonts/` are the same as in the other Trainer mods.

## Making a temporary save

`capture()` builds the table the game would write as its save, the way `Game3:saveGame` does (`Space.persistSession`, the player's facing and movement state, `Schema.toSaveTable`, the version's save location rule, `SaveData.buildMeta`), and stops there: `SaveData.save` is never called and the `save.write` hook and `save.writing` event are not raised. The table goes to `mod.storage:write(game, "snap/<n>", { save = ... })`, and a row describing it to `index`.

It is only made when `Game3:quickSaveAllowed()` says the game would offer a save. Events seen earlier wait in `pending` for that moment.

## Going back

`goBack()` replaces `SaveData.load` with a function returning the stored table, calls `game:_tearDownField()` and `game:_handleBootAction({ action = "continue" })` (the same two steps as the game's quick load), and puts `SaveData.load` back before anything else runs, whatever happened. The game's own continue path does the rest: migrations, `Schema.fromSaveTable`, `adoptSave`, entering the field, the `save.loaded` event.

This is the one place the mod reaches into an engine module, and why it asks for the `engine_internals` permission.

## Watching for events

`watchTick()` runs every frame and compares with the frame before: owned Pokémon and party levels across a battle, party health inside a Pokémon Center, the map id. A new session object (a save was loaded, by anyone) resets what it compares with, so loading is never an event.

## The real save

`save.writing` marks the last real save and clears "playing from a temporary save". On the first field frame after the game starts, the newest temporary save is compared with the save's `meta.savedAt`; a newer one raises the notice.
