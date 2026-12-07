# Contributing

Thanks for helping out. A few ground rules keep Hall of Lame honest and keep its users from getting reported:

- **Nothing sent to other players but built-in emotes.** No `/say`, `/yell`, `/e` text, whispers, channels or addon messages. The ledger is yours alone.
- **Only about what happened to you.** Hall of Lame records skulls who killed your characters and marks them for you. It never starts anything, and the applause stops the moment the attack does.
- **No protected calls.** Nothing that needs a hardware event or secure code. Respect the client's chat lockdown and secret values (`issecretvalue`). Marks are your own frames parented to Blizzard's. Never modify Blizzard frames.
- **Run the tests.** `lua5.1 tests/test_core.lua .` must pass. New behavior gets a test against the mocked client in `tests/wowmock.lua`.
- **Test in game.** Say in your PR what you tested, on which client build (`/hol status`), and what you couldn't verify. A friend on the other faction makes the sighting, mark and revenge checks possible without a real gank.
- Use tabs for indentation in Lua.

## Changing the ranks

The thresholds are at the top of [Ledger.lua](Ledger.lua), with where they came from. If you change one, say why, preferably with real examples, and update the rank table in the README and on CurseForge.

## Adding an emote

Emotes live in `ns.EMOTES` in [Core.lua](Core.lua). Each needs a saved-settings `key`, the client's emote `token` (see `ChatEmoteConstants.lua` in Blizzard's UI code; `/question` is `TALKQ`), the slash `command` shown to players, and a `tooltip`. Add the key to `ns.DEFAULTS` too. The options panel and the no-repeat picker pick it up from there.

Keep to emotes that read as mock appreciation. Rude ones (`/rude`, `/spit`) get people reported.
