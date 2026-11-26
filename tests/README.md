# Tests

`tests/main.lua` is a LÖVE program with stand-ins for the engine modules the mod asks for, a stand-in game whose "continue" reads `SaveData.load`, and a stand-in per-save store. It checks every reason a temporary save is kept, the limit, going back, the notice on opening and the play-time switch, and saves screenshots of the panel and the notice.

```
VAULT_MOD=$PWD/trainer_vault TEST_LANG=en xvfb-run -a -s "-screen 0 1280x800x24" love tests
```

The run ends with `ALL VAULT CHECKS PASSED`. Loading a temporary save into the real game needs the game.
