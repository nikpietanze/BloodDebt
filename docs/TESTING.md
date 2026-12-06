# In-game test checklist

Run through this list before tagging a release. Note your client build from `/debt status`, keep BugSack open, and turn on `/debt debug` while testing.

The mocked-client tests in `tests/` cover Blood Debt's logic. Detection, deaths, marks, emotes, chat lockdown and the options panel need a real client. You'll need:
- a friend on the other faction for the sighting, mark and revenge checks
- a friend 10+ levels above you on the other faction for real kills
- two characters on your account for the account-wide checks

## Setup and options

| Check | Expected result |
|---|---|
| Load | No Lua errors on login or `/reload`. Blood Debt appears in the AddOns list with its skull icon. |
| Options | `/debt` opens Esc → Options → AddOns → Blood Debt. The sections are Blood Debt, When they show up again, Applause, Emotes, Try it and Hall of Lame. |
| Sliders | Levels above you reads `10+ (skull)` at 10. Seconds between emotes goes from 0.25s to 10s in 0.25s steps. |
| Gray out | Turning off **Keep a ledger** grays out everything else. Turning off **Applaud skulls** grays out the applause settings and emotes. Turning off **Print their record** grays out flash and sound. |
| Defaults | The panel's Defaults button restores every setting. It leaves the ledger alone. |
| Compartment | The Blood Debt entry in the minimap addons menu shows the ledger count and open bounties. Left-click opens options, right-click toggles on/off. |
| Status | `/debt status` prints the version, client build, settings, zone, lockdown, hits seen, the last scan and the ledger count. |

## The ledger (needs a skull on the other faction)

| Check | Expected result |
|---|---|
| Kill | The skull kills you: a red line in chat, `Gorgrom killed you. They're on your ledger as a Ganker.` Debug shows `Kill recorded`. |
| Paused kill | They hit you, stop for a couple of seconds, and a DoT finishes you: still recorded. |
| Not them | You die to a mob with no skull on you: nothing recorded. |
| Camp | Three kills, each within 10 minutes of the last: `is camping you: 3 kills in N minutes` and `is now a Camper. Bounty open.` The headline flashes mid-screen with the raid warning sound. |
| Record | `/debt show <name>` lists the camp: the day, your character and level, the zone, and the kills over how long. |
| List | `/debt list` shows them, open bounties first. |
| Account-wide | Log another character: `/debt list` shows the same ledger. |
| Sighting | On that character, the ganker shows up on your nameplates or target: their record prints in red, the headline flashes, and the level line compares them with your level. They're announced again only after 10 minutes. |
| Nameplate mark | A skull icon with their rank floats over their nameplate (enemy nameplates on). Turn off **Mark them over their heads**: it goes away. If no icon ever shows, the client isn't handing nameplates to addons; note it in an issue. |
| Target mark | Target them: the icon shows by the target frame. |
| Tooltip | Mouse over them: `Blood Debt: Camper, 3 kills, 1 camp` and `Bounty open` in red. |
| Revenge | Kill them while they're your target: `Blood debt paid: <name> is dead. Bounty closed.` flashes. `/debt show` says who avenged it and when. |
| Not revenge | They die to someone else while you're fighting a mob and they aren't your target: nothing. |
| Reopen | They kill one of your characters again: `Bounty reopened`. |
| Manual | `/debt avenged <name>` closes a bounty. `/debt forgive <name>` removes them. **Forget everyone** wipes only on the second click. |
| World only | Dying to an enemy in a battleground, arena or dungeon records nothing (lower Levels above you to test). |

## Applause

| Check | Expected result |
|---|---|
| Tokens | `/debt test` on a target, five or more times, plays each of `/clap`, `/congratulate`, `/question`, `/golfclap` and `/pity` at them, never the same one twice in a row. |
| Simulate | `/debt sim` on a target plays an emote every 0.25 seconds for 8 seconds, then prints `Simulation over`. `/debt stop` ends it early. Nothing goes on the ledger. |
| Throttle | At 0.25s for a full 8-second `/debt sim`, there's no "you're sending too many messages" warning and no chat squelch. |
| Moving | `/debt sim 20` and run around. Debug shows any emote that `didn't show while moving`. After two, that emote is skipped while moving and the rest keep playing. Stop and everything plays again. |
| Start | A skull attacks you: the start message prints and the first emote plays at them right away. |
| Leave alone | The skull keeps you targeted but stops attacking: emotes stop within about 1s. Their next hit starts them again with no new start message. |
| Retarget | The skull targets someone else: emotes stop at once. |
| Death | You die: the death message prints with the emote count, and nothing plays while dead. |
| Off | Turn off **Applaud skulls**: no emotes, but kills still go on the ledger. |
| Cross faction | The attacker sees "Aldric claps excitedly for you." and the rest. |

## Chat lockdown

| Check | Expected result |
|---|---|
| Lockdown | If `/debt status` ever shows `chatLockdown=true` during an attack, debug says the applause is holding, and it resumes when the lockdown lifts. Kills still record. No `ADDON_ACTION_BLOCKED` or `ADDON_ACTION_FORBIDDEN` errors. |

## Needs confirming on a live client

- `UNIT_COMBAT` fires for the player when enemy players hit you, with a readable action (`WOUND`, `MISS`, ...).
- `UnitLevel` returns -1 for opposite-faction players 10+ levels above you on Forever.
- `UnitIsUnit("nameplateNtarget", "player")` works on enemy players in the open world, or its GUID fallback does.
- `UnitGUID` on enemy players is readable in the open world (the ledger keys on it, with name and realm as the fallback).
- `C_NamePlate.GetNamePlateForUnit` hands enemy player nameplates to addons in the open world, so the icon can be parented to them.
- `TooltipDataProcessor.AddTooltipPostCall` fires for unit tooltips, and `GameTooltip:GetUnit()` returns a readable unit.
- `RaidNotice_AddMessage(RaidWarningFrame, ...)` and `PlaySound(SOUNDKIT.RAID_WARNING)` work for addons.
- `UnitIsDeadOrGhost` turns true on a dead enemy player you have targeted.
- `C_ChatInfo.PerformEmote(token, unit, true)` aims at the unit and suppresses the "can't do that while moving" error.
