# In-game test checklist

Run through this list before tagging a release. Note your client build from `/skill status`, keep BugSack open, and turn on `/skill debug` while testing.

Skill Issue's logic is covered by the mocked-client tests in `tests/`, but detection, emotes, chat lockdown and the options panel need a real client. A friend on the other faction makes the visibility checks much easier, and a friend 10+ levels above you on the other faction makes the real thing possible.

## Setup and options

| Check | Expected result |
|---|---|
| Load | No Lua errors on login or `/reload`. Skill Issue appears in the AddOns list with its skull icon. |
| Options | `/skill` opens Esc → Options → AddOns → Skill Issue with the Applause, Emotes, Try it and Hall of Lame sections. |
| Sliders | Levels above you reads `10+ (skull)` at 10. Seconds between emotes goes from 0.25s to 10s in 0.25s steps. |
| Gray out | Turning off **Applaud skulls who attack you** grays out everything under it. |
| Defaults | The panel's Defaults button restores every setting. |
| Compartment | The Skill Issue entry in the minimap addons menu opens options on left-click and toggles on/off on right-click. |
| Throttle | At 0.25s for a full 8-second `/skill sim`, no "you're sending too many messages" warning or chat squelch. |
| Status | `/skill status` prints the version, client build, settings, zone, lockdown, hits seen and the last scan. |

## Emotes

| Check | Expected result |
|---|---|
| Tokens | `/skill test` on a target, five or more times, plays each of `/clap`, `/congratulate`, `/question`, `/golfclap` and `/pity` at them, never the same one twice in a row. |
| Preview | `/skill preview` prints eight emotes with no repeats back to back, and nothing is sent. |
| Simulate | `/skill sim` on a target plays an emote every 0.25 seconds for 8 seconds, then prints `Simulation over`. `/skill stop` ends it early. |
| Moving | `/skill sim 20` and run around. Debug shows any emote that `didn't show while moving`; after two, it's skipped while moving, and the rest keep playing. Stop and everything plays again. `/skill status` lists what's skipped while moving. |
| Aim off | With **Aim the emotes at the attacker** off, emotes play with no target. |

## Detection (needs a skull on the other faction)

| Check | Expected result |
|---|---|
| Hits | Get hit by anything with debug on: `/skill status` shows `hits seen=true`. If it stays `false` after being hit, UNIT_COMBAT isn't firing and Skill Issue is using "in combat" instead. |
| Start | A skull attacks you: the start message prints and the first emote plays at them right away. |
| Repeat | Emotes keep coming every 0.25 seconds while they're attacking, never the same twice in a row. |
| Nameplate | Target something else while the skull keeps attacking: emotes continue, aimed at their nameplate (enemy nameplates on). |
| Retarget | The skull targets someone else: emotes stop at once (within 0.05s). |
| Stop | The skull keeps you targeted but stops attacking: emotes stop 1s after their next swing was due (their weapon speed + 1s after their last hit). A warrior or rogue walking 10+ yards away stops them 1s after their last hit. Retargeting stops them at once. Debug and `/skill status` say why (`hasn't attacked in Xs` or `walked away`). |
| Slow swings | A skull with a slow two-hander keeps the emotes going between swings, without stop and start messages. |
| Casting | A caster skull keeps the emotes going while casting at you. |
| Death | You die: the death message prints with the emote count, and nothing plays while dead or as a ghost. |
| Not a skull | An enemy 9 levels above you attacks: nothing. Set Levels above you to 5: now they get applauded. |
| Same faction | A same-faction player 10+ levels above you in a duel or FFA zone: nothing. |
| World only | A skull-level gap can't happen in a battleground, but with Levels above you lowered, an enemy attacking you in a battleground, arena or dungeon gets nothing. |
| Hall of Lame | `/skill stats` lists the skull once for that fight. |

## Visibility (needs someone on the other faction)

| Check | Expected result |
|---|---|
| Cross faction | The attacker sees "Aldric claps excitedly for you." and the rest. |

## Chat lockdown

| Check | Expected result |
|---|---|
| Lockdown | If `/skill status` ever shows `chatLockdown=true` during an attack, debug says the applause is holding, and it resumes when the lockdown lifts. No `ADDON_ACTION_BLOCKED` or `ADDON_ACTION_FORBIDDEN` errors. |

## Needs confirming on a live client

- `UNIT_COMBAT` fires for the player when enemy players hit you, with a readable action (`WOUND`, `MISS`, ...). Its amount is secret; Skill Issue doesn't read it.
- `UnitLevel` returns -1 for opposite-faction players 10+ levels above you on Forever, as on other clients.
- `UnitIsUnit("nameplateNtarget", "player")` works on enemy players in the open world, or its GUID fallback does.
- `C_ChatInfo.PerformEmote(token, unit, true)` aims at the unit and suppresses the "can't do that while moving" error.
- Which of the five emotes WoW refuses while you move.
- `UnitAttackSpeed` returns an enemy player's weapon speed (not secret). If it doesn't, the 3s default is used.
- `UnitCastingInfo`/`UnitChannelInfo` work on enemy nameplates and targets in the open world.
- `CheckInteractDistance(unit, 3)` works on hostile players in combat. If it's blocked, walking away falls back to the swing rule.
