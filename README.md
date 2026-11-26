![Trainer Vault: the Vault Badge of the Trainer Badges](docs/brand/banner.png)

# Trainer Vault

Temporary saves for Pokémon FireRed/LeafGreen on Gen1Recomp (mod API 3), kept beside the real save. A forgotten save, or a moment you wish you could return to, is never lost.

![Trainer Vault: the notice on opening a save and the list of temporary saves](docs/images/vault.png)

## What it does

- **Keeps temporary saves by itself**: after every catch, after a battle in which a Pokémon went up a level, after a heal at a Pokémon Center and on arriving in a town or city (on foot or by Fly). Each event has its own switch in the mod options. **F5** keeps one now.
- **Lists the last ones** (10 by default; 5, 20 or 30 in the options) in the **Vault** panel of Trainer Desk: time, reason, place, team and play time, each with a **Go back** button that asks once more before it acts. **F6** goes back to the newest.
- **Never loses anything by going back**: the moment you leave is kept first, so F6 twice takes you there and back.
- **Never writes the real save**: a temporary save becomes the real one only when you save. Until then the panel says the game runs from a temporary save, and how long ago the last real save was.
- **Says when the game was closed without saving**: on opening a save older than its newest temporary save, a notice over the game offers to continue from it (**F6**) or to stay on the save (**F7**).
- **Lets play time stand still while Trainer Pilot hunts** (a switch in the panel, kept per save).

Nothing is kept during a Trainer Pilot reset hunt, which reloads the save all the time.

## The family

Trainer Vault works on its own: the keys and the notices need nothing else. The list needs [Trainer Desk](https://github.com/MarcoAFSchaefer/trainer-desk). The play-time switch concerns [Trainer Pilot](https://github.com/MarcoAFSchaefer/trainer-pilot).

![The Trainer Badges](docs/brand/case.png)

## Where things are kept

Temporary saves belong to the save that is open and live in the game's per-save store for mods: `%APPDATA%\pokemon-love2d\mod_storage\<game>\<save>\trainer_vault\` (`index.lua`, `settings.lua`, `snap/<n>.lua`). Each is about 0.8 MB and the store keeps a second copy of each. The log is `mod_cache\trainer_vault\log`.

## More

- [docs/GUIDE.md](docs/GUIDE.md): how it works, in detail.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): how a temporary save is made and loaded.
- [docs/TRANSLATING.md](docs/TRANSLATING.md), [docs/PUBLISHING.md](docs/PUBLISHING.md), [CHANGELOG.md](CHANGELOG.md).

Languages: English, Spanish, Portuguese and Japanese. License: MIT (the bundled font is under the SIL Open Font License, see `trainer_vault/fonts/OFL.txt`).
