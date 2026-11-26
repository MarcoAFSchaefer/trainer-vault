# Trainer Vault

Temporary saves for FireRed and LeafGreen on Gen1Recomp, kept beside the real save.

- One is kept by itself on every catch, level up in battle, heal at a Pokémon Center and arrival in a town. **F5** keeps one now.
- The last ones (10 by default) are listed in a Trainer Desk panel, each with a button to go back to it. **F6** goes back to the newest.
- Going back never writes the real save, and the moment you leave is kept first. A temporary save becomes the real save only when you save.
- If the game was closed without saving, opening the save says so and offers to continue from the newest temporary save (**F6**) or to stay on the save (**F7**).
- Play time can stand still while Trainer Pilot hunts.

Temporary saves live in the game's per-save store for mods (`mod_storage/<game>/<save>/trainer_vault/`). The log is `mod_cache/trainer_vault/log`.

Tests: `VAULT_MOD=$PWD/trainer_vault love tests`
