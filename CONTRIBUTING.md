# Contributing

Thanks for helping out. A few ground rules keep Skill Issue small and keep people from reporting you:

- **Built-in emotes only.** No `/say`, `/yell`, `/e` text, whispers, channels or addon messages. The joke is the emote.
- **Only when you're the one being ganked.** Skill Issue reacts to skulls attacking you, never starts anything, and stops the moment the attack does.
- **No protected calls.** Nothing that needs a hardware event or secure code. Respect the client's chat lockdown and secret values (`issecretvalue`).
- **Run the tests.** `lua5.1 tests/test_core.lua .` must pass. New behavior gets a test against the mocked client in `tests/wowmock.lua`.
- **Test in game.** Say in your PR what you tested, on which client build (`/skill status`), and what you couldn't verify. `/skill sim` on a friend covers most of the emote side without needing a real gank.
- Use tabs for indentation in Lua.

## Adding an emote

Emotes live in `ns.EMOTES` in [Core.lua](Core.lua). Each needs a saved-settings `key`, the client's emote `token` (see `ChatEmoteConstants.lua` in Blizzard's UI code; `/question` is `TALKQ`), the slash `command` shown to players, and a `tooltip`. Add the key to `ns.DEFAULTS` too. The options panel and the no-repeat picker pick it up from there.

Keep to emotes that read as mock appreciation. Rude ones (`/rude`, `/spit`) get people reported.
