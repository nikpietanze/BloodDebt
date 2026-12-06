-- Behavior tests against the fake client in wowmock.lua.
-- Usage: lua5.1 tests/test_core.lua [repo root]
local root = arg[1] or "."
package.path = root .. "/tests/?.lua;" .. package.path
local mock = require("wowmock")
local realPrint = print

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	_G.print = realPrint
	if ok then
		passed = passed + 1
		print("  ok   " .. name)
	else
		failed = failed + 1
		print("  FAIL " .. name .. "\n       " .. tostring(err))
	end
end
local function eq(actual, expected, msg)
	if actual ~= expected then
		error((msg and (msg .. ": ") or "") .. "expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
	end
end
local function printedMatch(W, pattern)
	for _, line in ipairs(W.printed) do
		if line:find(pattern) then return line end
	end
end

-- A level 60 Horde player, a skull to our level 30 Alliance character.
local function skull(fields)
	local u = { guid = "Player-9-GORG", name = "Gorgrom", level = -1, faction = "Horde", player = true,
		combat = true, target = "player" }
	for k, v in pairs(fields or {}) do u[k] = v end
	return u
end

local function fresh(saved)
	math.randomseed(1)
	return mock.install(root, saved)
end

-- Gorgrom targeted and hitting you.
local function ganked(W, fields, token)
	W.units[token or "target"] = skull(fields)
	W.hit()
end

local function tokens(W)
	local out = {}
	for i, e in ipairs(W.emotes) do out[i] = e[1] end
	return out
end

print("Blood Debt tests")

test("a skull hitting you gets an emote right away, aimed at them", function()
	local W = fresh()
	ganked(W)
	eq(#W.emotes, 1)
	eq(W.emotes[1][2], "target")
	eq(W.emotes[1][3], true, "move error suppressed")
	assert(printedMatch(W, "Gorgrom.*Applause commencing"), "announced")
end)

test("only the five emotes, never the same one twice in a row", function()
	local W = fresh()
	local allowed = { CLAP = true, CONGRATULATE = true, TALKQ = true, GOLFCLAP = true, PITY = true }
	ganked(W)
	for _ = 1, 60 do
		W.advance(1)
		W.hit()
	end
	local seen = tokens(W)
	assert(#seen >= 25, "kept going: " .. #seen)
	local kinds = {}
	for i, token in ipairs(seen) do
		assert(allowed[token], "unexpected emote " .. token)
		kinds[token] = true
		if i > 1 then assert(token ~= seen[i - 1], "back to back " .. token .. " at " .. i) end
	end
	local n = 0
	for _ in pairs(kinds) do n = n + 1 end
	eq(n, 5, "uses all five")
end)

test("emotes come every interval while the attack lasts", function()
	local W = fresh()
	W.ns.db.interval = 2
	ganked(W)
	for _ = 1, 10 do
		W.advance(1)
		W.hit()
	end
	W.advance(0.3) -- the next scan
	-- t=0, 2, 4, 6, 8, 10
	eq(#W.emotes, 6)
end)

test("spams at the default 0.25s, four emotes a second", function()
	local W = fresh()
	eq(W.ns.db.interval, 0.25)
	ganked(W)
	for _ = 1, 8 do
		W.advance(0.5)
		W.hit()
	end
	-- t=0 plus every 0.25s through t=4
	assert(#W.emotes >= 16 and #W.emotes <= 17, "got " .. #W.emotes)
	for i = 2, #W.emotes do assert(W.emotes[i][1] ~= W.emotes[i - 1][1], "back to back at " .. i) end
end)

test("the interval slider goes down to 0.25s", function()
	local W = fresh()
	local found
	for _, init in ipairs(W.sliders or {}) do
		if init.key == "interval" then found = init end
	end
	assert(found, "interval slider")
	eq(found.min, 0.25)
	eq(found.step, 0.25)
	eq(found.format(0.25), "0.25s")
	eq(found.format(2), "2s")
end)

test("stops 1s after their last hit", function()
	local W = fresh()
	ganked(W)
	W.advance(0.9)
	assert(W.ns.Session(), "still on")
	local count = #W.emotes
	W.advance(0.2)
	eq(W.ns.Session(), nil, "they left you alone")
	W.advance(10)
	assert(#W.emotes <= count + 1, "no more taunting")
end)

test("picks up again on their next hit, quietly, as the same fight", function()
	local W = fresh()
	ganked(W)
	W.advance(3)
	eq(W.ns.Session(), nil)
	local count = #W.emotes
	W.hit()
	assert(W.ns.Session(), "back on")
	eq(#W.emotes, count + 1, "an emote right away")
	W.advance(0.5)
	W.hit()
	W.advance(3)
	local starts, stops = 0, 0
	for _, line in ipairs(W.printed) do
		if line:find("Applause commencing") then starts = starts + 1 end
		if line:find("stopped attacking") then stops = stops + 1 end
	end
	eq(starts, 1, "one start message")
	eq(stops, 0, "no stop message for a pause")
	W.leaveCombat()
	local line = printedMatch(W, "Gorgrom stopped attacking you%. They got (%d+) emotes")
	assert(line, "one end message when the fight's over")
	eq(tonumber(line:match("got (%d+) emotes")), #W.emotes, "counts the whole fight")
end)

test("casting at you counts as attacking", function()
	local W = fresh()
	ganked(W, { casting = true })
	W.advance(10)
	assert(W.ns.Session(), "still casting")
	W.units.target.casting = false
	W.advance(0.9)
	assert(W.ns.Session())
	W.advance(0.2)
	eq(W.ns.Session(), nil, "1s after the cast ended")
end)

test("dying while paused still says so", function()
	local W = fresh()
	ganked(W)
	W.advance(2)
	W.dead = true
	W.fire("PLAYER_DEAD")
	assert(printedMatch(W, "You died%. Gorgrom got"))
end)

test("stops the instant they leave combat", function()
	local W = fresh()
	ganked(W)
	W.advance(1)
	W.units.target.combat = false
	W.advance(0.05)
	local count = #W.emotes
	W.advance(10)
	eq(#W.emotes, count, "stopped")
	assert(printedMatch(W, "Gorgrom stopped attacking you"), "announced the end")
	eq(W.ns.Session(), nil)
end)

test("doesn't start until something hits you this fight", function()
	local W = fresh()
	W.hit()
	W.leaveCombat() -- that fight ended
	W.units.target = skull()
	W.enterCombat()
	W.advance(2)
	eq(#W.emotes, 0, "a skull targeting you in a new fight, no hit yet")
	W.hit()
	eq(#W.emotes, 1)
end)

test("stops right away when they target someone else", function()
	local W = fresh()
	W.ns.db.interval = 2 -- slow, to count emotes
	ganked(W)
	W.advance(0.5)
	W.units.target.target = nil
	W.advance(0.05)
	eq(W.ns.Session(), nil, "over within one scan")
	W.hit() -- someone else hits you
	W.advance(10)
	eq(#W.emotes, 1)
end)

test("stops when you die and doesn't start while dead", function()
	local W = fresh()
	ganked(W)
	W.advance(2.1)
	local count = #W.emotes
	W.dead = true
	W.fire("PLAYER_DEAD")
	assert(printedMatch(W, "You died%. Gorgrom got"), "announced the death")
	W.hit()
	W.advance(10)
	eq(#W.emotes, count)
end)

test("stops when you leave combat", function()
	local W = fresh()
	ganked(W)
	W.leaveCombat()
	W.advance(5)
	eq(#W.emotes, 1)
	eq(W.watching(), false, "idle out of combat")
end)

test("needs the opposite faction", function()
	local W = fresh()
	ganked(W, { faction = "Alliance" })
	W.advance(3)
	eq(#W.emotes, 0)
end)

test("needs a skull by default", function()
	local W = fresh()
	ganked(W, { level = 39 })
	W.advance(3)
	eq(#W.emotes, 0, "9 levels up isn't a skull")
	W.units.target.level = 40
	W.hit()
	eq(#W.emotes, 1, "10 levels up is")
end)

test("a lower level gap applauds smaller gaps", function()
	local W = fresh()
	W.ns.db.levelGap = 5
	ganked(W, { level = 35 })
	eq(#W.emotes, 1)
end)

test("ignores NPCs, their own pets and players not targeting you", function()
	local W = fresh()
	ganked(W, { player = false })
	ganked(W, { target = "focus" }, "softenemy")
	W.advance(3)
	eq(#W.emotes, 0)
end)

test("ignores skulls that aren't in combat", function()
	local W = fresh()
	ganked(W, { combat = false })
	eq(#W.emotes, 0)
end)

test("finds the attacker by nameplate and aims there", function()
	local W = fresh()
	W.nameplates = { "nameplate4" }
	ganked(W, nil, "nameplate4")
	eq(W.emotes[1][2], "nameplate4")
end)

test("falls back to GUIDs when UnitIsUnit is secret", function()
	local W = fresh()
	W.secretUnitIsUnit = true
	ganked(W)
	eq(#W.emotes, 1)
end)

test("untargeted emotes when aim is off", function()
	local W = fresh()
	W.ns.db.aim = false
	ganked(W)
	eq(W.emotes[1][2], "none")
end)

test("only enabled emotes play", function()
	local W = fresh()
	W.ns.db.clap, W.ns.db.congratulate, W.ns.db.question = false, false, false
	ganked(W)
	for _ = 1, 20 do W.advance(1) W.hit() end
	for i, token in ipairs(tokens(W)) do
		assert(token == "GOLFCLAP" or token == "PITY", token)
		if i > 1 then assert(token ~= W.emotes[i - 1][1]) end
	end
end)

test("with one emote on it repeats, with none it does nothing", function()
	local W = fresh()
	W.ns.db.interval = 2 -- slow, to count emotes
	for _, e in ipairs(W.ns.EMOTES) do W.ns.db[e.key] = false end
	W.ns.db.pity = true
	ganked(W)
	W.advance(2.3)
	W.hit()
	eq(#W.emotes, 2)
	W.ns.db.pity = false
	W.advance(2.3)
	W.hit()
	eq(#W.emotes, 2)
end)

test("an emote refused while moving is retried with another and then skipped on the move", function()
	local W = fresh()
	W.noMoveEmotes = { CLAP = true, GOLFCLAP = true, CONGRATULATE = true }
	W.moving = true
	ganked(W)
	for _ = 1, 80 do W.advance(0.5) W.hit() end
	local late = {}
	for i = #W.emotes - 7, #W.emotes do late[#late + 1] = W.emotes[i] end
	for _, e in ipairs(late) do
		assert(e[1] == "TALKQ" or e[1] == "PITY", "still trying " .. e[1] .. " on the move")
		assert(e.shown)
	end
	-- Standing still, the refused ones come back.
	W.moving = false
	W.clear()
	for _ = 1, 40 do W.advance(0.5) W.hit() end
	local kinds = {}
	for _, token in ipairs(tokens(W)) do kinds[token] = true end
	assert(kinds.CLAP or kinds.GOLFCLAP or kinds.CONGRATULATE, "refused emotes return when standing")
end)

test("holds the applause during chat lockdown", function()
	local W = fresh()
	W.ns.db.interval = 2 -- slow, to count emotes
	W.lockdown = true
	ganked(W)
	W.advance(3)
	W.hit()
	eq(#W.emotes, 0)
	W.lockdown = false
	W.advance(0.5)
	W.hit() -- still at it
	W.advance(0.6)
	eq(#W.emotes, 1)
end)

test("off means off", function()
	local W = fresh()
	W.slash("off")
	ganked(W)
	W.advance(3)
	eq(#W.emotes, 0)
end)

test("turning off mid-gank stops it", function()
	local W = fresh()
	ganked(W)
	W.slash("off")
	W.advance(5)
	W.hit()
	eq(#W.emotes, 1)
end)

test("world PvP only", function()
	for _, kind in ipairs({ "pvp", "arena", "party", "raid" }) do
		local W = fresh()
		W.instance = { true, kind }
		ganked(W)
		W.advance(1)
		eq(#W.emotes, 0, "nothing in " .. kind)
	end
	local W = fresh()
	ganked(W)
	eq(#W.emotes, 1, "and the world is always on")
end)

test("works without UNIT_COMBAT by falling back on being in combat", function()
	local W = fresh()
	W.units.target = skull()
	W.enterCombat()
	W.advance(0.3)
	eq(#W.emotes, 1)
end)

test("switches to a new attacker", function()
	local W = fresh()
	ganked(W)
	W.units.target = skull({ guid = "Player-9-ZUG", name = "Zugzug" })
	W.advance(0.3)
	W.hit()
	W.advance(0.3)
	assert(printedMatch(W, "Zugzug.*Applause commencing"))
end)

test("idle out of combat", function()
	local W = fresh()
	eq(W.watching(), false)
	W.enterCombat()
	eq(W.watching(), true)
	W.leaveCombat()
	eq(W.watching(), false)
end)

test("/debt opens the options panel", function()
	local W = fresh()
	W.slash("")
	eq(W.openedCategory, "Blood Debt")
end)

test("/debt test plays one emote at your target", function()
	local W = fresh()
	W.units.target = { guid = "Player-1-FRIEND", name = "Bob", player = true, faction = "Alliance", level = 30 }
	W.slash("test")
	W.slash("test")
	eq(#W.emotes, 2)
	eq(W.emotes[1][2], "target")
	assert(W.emotes[1][1] ~= W.emotes[2][1])
end)

test("/debt test without a target explains itself", function()
	local W = fresh()
	W.slash("test")
	eq(#W.emotes, 0)
	assert(W.printed[#W.printed]:find("Target someone"))
end)

test("/debt sim runs the loop on anyone for a few seconds", function()
	local W = fresh()
	W.units.target = { guid = "Player-1-FRIEND", name = "Bob", player = true, faction = "Alliance", level = 30 }
	W.ns.db.interval = 2
	W.slash("sim 6")
	W.advance(10)
	eq(#W.emotes, 3) -- t=0, 2, 4
	assert(printedMatch(W, "Simulation over: 3 emotes"))
end)

test("/debt stop ends a sim", function()
	local W = fresh()
	W.units.target = { guid = "Player-1-FRIEND", name = "Bob", player = true }
	W.slash("sim")
	W.slash("stop")
	W.advance(10)
	eq(#W.emotes, 1)
end)

test("/debt status runs", function()
	local W = fresh()
	ganked(W)
	W.slash("status")
	assert(printedMatch(W, "applauding Gorgrom"))
	assert(printedMatch(W, "ledger: 0 gankers, 0 open bounties"))
end)

test("old or broken saved settings are repaired", function()
	local W = fresh({ interval = "fast", clap = false })
	eq(W.ns.db.interval, 0.25)
	eq(W.ns.db.clap, false, "kept")
	eq(W.ns.db.pity, true, "filled in")
end)

test("options panel registers a setting for every option with matching defaults", function()
	local W = fresh()
	local skip = { ledger = true, debug = true }
	for key, default in pairs(W.ns.DEFAULTS) do
		if not skip[key] then
			local s = W.settings[key]
			assert(s, "no setting for " .. key)
			eq(s.default, default, key .. " default")
			eq(s.kind, type(default), key .. " type")
		end
	end
	eq(W.registeredCategory and W.registeredCategory.name, "Blood Debt")
	eq(W.ns.FormatGap(10), "10+ (skull)")
	eq(W.ns.FormatGap(4), "4+")
end)

test("options buttons run without errors", function()
	local W = fresh()
	W.units.target = { guid = "Player-1-FRIEND", name = "Bob", player = true }
	W.ns.db.ledger.X = { name = "Gorgrom", kills = {}, avenged = {}, total = 0 }
	for _, init in ipairs(W.buttons) do
		if init.onClick then init.onClick() end
	end
	assert(W.ns.db.ledger.X, "one click doesn't wipe")
	for _, init in ipairs(W.buttons) do
		if init.button == "Forget everyone" then init.onClick() end
	end
	eq(next(W.ns.db.ledger), nil, "the second click wipes")
end)

test("compartment clicks open options and toggle", function()
	local W = fresh()
	BloodDebt_OnCompartmentClick(nil, "LeftButton")
	eq(W.openedCategory, "Blood Debt")
	BloodDebt_OnCompartmentClick(nil, "RightButton")
	eq(W.ns.db.enabled, false)
	BloodDebt_OnCompartmentEnter(nil, {})
	BloodDebt_OnCompartmentLeave()
end)

----------------------------------------------------------------------
-- The ledger
----------------------------------------------------------------------

local GORG = "Player-9-GORG"
local MIN = 60

-- Jump the clock without running frames.
local function jump(W, seconds) W.time = W.time + seconds end

-- Gorgrom kills you, `gap` seconds after the last time.
local function killed(W, gap)
	jump(W, gap or 0)
	W.res()
	ganked(W)
	W.die()
end

local function become(W, name, level)
	W.me.name, W.level = name, level
end

test("dying to a skull puts them on the ledger: who, where and your level", function()
	local W = fresh()
	killed(W)
	local e = W.ns.db.ledger[GORG]
	assert(e, "on the ledger")
	eq(e.name, "Gorgrom")
	eq(e.total, 1)
	eq(e.kills[1].victim, "Aldric")
	eq(e.kills[1].vlevel, 30)
	eq(e.kills[1].zone, "Hillsbrad Foothills")
	eq(W.ns.Rank(e), 1)
	eq(W.ns.BountyOpen(e), false, "one kill is no bounty")
	assert(printedMatch(W, "Gorgrom killed you%. They're on your ledger as a Ganker%."))
	assert(printedMatch(W, "|cffff2020Gorgrom killed you"), "in red")
end)

test("dying with no skull on you records nothing", function()
	local W = fresh()
	W.enterCombat()
	W.die()
	eq(next(W.ns.db.ledger), nil)
end)

test("dying just after they paused still counts; long after doesn't", function()
	local W = fresh()
	ganked(W)
	W.advance(3) -- paused: no hit for a second
	eq(W.ns.Session(), nil)
	W.die()
	eq(W.ns.db.ledger[GORG].total, 1, "a DoT or a last hit before they turned away")
	local W2 = fresh()
	ganked(W2)
	W2.advance(20)
	W2.die()
	eq(next(W2.ns.db.ledger), nil)
end)

test("three kills each within 10 minutes is a camp: Camper, bounty open, flashed", function()
	local W = fresh()
	killed(W)
	killed(W, 3 * MIN)
	assert(printedMatch(W, "Gorgrom killed you again: 2 times in 3 minutes%."))
	killed(W, 4 * MIN)
	assert(printedMatch(W, "Gorgrom is camping you: 3 kills in 7 minutes%."))
	assert(printedMatch(W, "Gorgrom is now a Camper%. Bounty open%."))
	local e = W.ns.db.ledger[GORG]
	eq(W.ns.Rank(e), 2)
	eq(W.ns.BountyOpen(e), true)
	eq(#W.flashes, 1)
	assert(W.flashes[1]:find("Camper"), W.flashes[1])
	eq(W.sounds, 1)
	killed(W, 2 * MIN)
	eq(#W.ns.Camps(e), 1, "a fourth kill extends the same camp")
	eq(W.ns.Camps(e)[1].count, 4)
	eq(#W.flashes, 1, "no new flash for the same rank")
end)

test("kills more than 10 minutes apart aren't a camp", function()
	local W = fresh()
	killed(W)
	killed(W, 11 * MIN)
	killed(W, 11 * MIN)
	local e = W.ns.db.ledger[GORG]
	eq(#W.ns.Camps(e), 0)
	eq(W.ns.Rank(e), 1)
	eq(W.ns.BountyOpen(e), false)
	assert(printedMatch(W, "That's 3 kills on your characters"))
end)

test("seven kills within 24 hours is a Griefer", function()
	local W = fresh()
	for i = 1, 6 do killed(W, i == 1 and 0 or 2 * 60 * MIN) end
	eq(W.ns.Rank(W.ns.db.ledger[GORG]), 1, "six spread-out kills")
	killed(W, 2 * 60 * MIN) -- 12 hours since the first
	eq(W.ns.Rank(W.ns.db.ledger[GORG]), 3)
	assert(printedMatch(W, "Gorgrom is now a Griefer%. Bounty open%."))
end)

test("camps on three different days, on any of your characters, is a Nemesis", function()
	local W = fresh()
	local function camp()
		killed(W)
		killed(W, MIN)
		killed(W, MIN)
	end
	camp()
	jump(W, 24 * 60 * MIN)
	become(W, "Brannoc", 22)
	camp()
	eq(W.ns.Rank(W.ns.db.ledger[GORG]), 2)
	jump(W, 24 * 60 * MIN)
	camp()
	local e = W.ns.db.ledger[GORG]
	eq(W.ns.Rank(e), 4)
	local lines = table.concat(W.ns.RecordLines(e), "\n")
	assert(lines:find("Gorgrom — Nemesis%. Bounty open%."), lines)
	assert(lines:find("Camped Aldric %(level 30%)"), lines)
	assert(lines:find("Camped Brannoc %(level 22%)"), lines)
	assert(lines:find("9 kills in all, on 2 characters: Aldric, Brannoc%."), lines)
end)

test("the record: the day, your level, how many kills over how long, the rank", function()
	local W = fresh()
	killed(W)
	killed(W, 9 * MIN)
	killed(W, 9 * MIN) -- 18 minutes after the first
	local lines = W.ns.RecordLines(W.ns.db.ledger[GORG], 58)
	eq(lines[1], "Gorgrom — Camper. Bounty open.")
	local day = os.date("%a, %b ", W.epoch) .. tonumber(os.date("%d", W.epoch))
	eq(lines[2], ("Camped Aldric (level 30) on %s in Hillsbrad Foothills: killed you 3 times in 18 minutes."):format(day))
	eq(lines[3], "3 kills in all, on 1 character: Aldric.")
	eq(lines[4], "Level 58, 28 above you.")
end)

test("wording for times and levels", function()
	local ns = fresh().ns
	eq(ns.Duration(30), "under a minute")
	eq(ns.Duration(18 * 60), "18 minutes")
	eq(ns.Duration(60 * 60), "1 hour")
	eq(ns.Duration(72 * 60), "1 hour 12 minutes")
	eq(ns.LevelLine(-1, 30), "Still a skull to you. Not yet.")
	eq(ns.LevelLine(45, 30), "Level 45, 15 above you.")
	eq(ns.LevelLine(52, 60), "Level 52, 8 below you. Collect.")
	eq(ns.LevelLine(58, 60), "Level 58 vs your 60. Fair fight.")
end)

-- Gorgrom camps Aldric, then you log your level 60.
local function campedThenSixty(W)
	killed(W)
	killed(W, MIN)
	killed(W, MIN)
	W.res()
	W.units.target = nil
	jump(W, 24 * 60 * MIN)
	become(W, "Brannoc", 60)
	W.clear()
end

test("on another character, they show up and you get their record in red", function()
	local W = fresh()
	campedThenSixty(W)
	W.units.nameplate1 = skull({ level = 58, combat = false, target = nil })
	W.nameplates = { "nameplate1" }
	W.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	assert(printedMatch(W, "Gorgrom — Camper%. Bounty open%."), "headline")
	assert(printedMatch(W, "Camped Aldric %(level 30%) on .*killed you 3 times in 2 minutes%."), "the camp")
	assert(printedMatch(W, "Level 58 vs your 60%. Fair fight%."), "how you stack up now")
	for _, line in ipairs(W.printed) do assert(line:find("|cffff2020"), "red: " .. line) end
	eq(#W.flashes, 1)
	-- Once per 10 minutes.
	W.clear()
	W.fire("PLAYER_TARGET_CHANGED")
	W.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	eq(#W.printed, 0)
	jump(W, 11 * MIN)
	W.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	assert(printedMatch(W, "Gorgrom — Camper"))
end)

test("strangers get no alert and no mark", function()
	local W = fresh()
	campedThenSixty(W)
	W.units.nameplate2 = skull({ guid = "Player-9-ZUG", name = "Zugzug", level = 58 })
	W.nameplates = { "nameplate2" }
	W.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
	eq(#W.printed, 0)
	eq(W.plateFrames.nameplate2.BloodDebtMark, nil)
end)

test("marked over their head and on the target frame, until you turn it off", function()
	local W = fresh()
	campedThenSixty(W)
	W.units.nameplate1 = skull({ level = 58 })
	W.nameplates = { "nameplate1" }
	W.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	local mark = W.plateFrames.nameplate1.BloodDebtMark
	assert(mark and mark:IsShown(), "nameplate mark")
	eq(mark.label.text, "Camper · Bounty")
	W.units.target = W.units.nameplate1
	W.fire("PLAYER_TARGET_CHANGED")
	local badge
	for _, f in ipairs(W.frames) do
		if f.parent == TargetFrame then badge = f end
	end
	assert(badge and badge:IsShown(), "target frame badge")
	W.ns.SetOption("nameplates", false)
	W.ns.SetOption("targetFrame", false)
	W.ns.RefreshMarks()
	eq(mark:IsShown(), false)
	eq(badge:IsShown(), false)
	W.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
end)

test("their tooltip shows rank, kills, camps and the bounty", function()
	local W = fresh()
	campedThenSixty(W)
	W.units.mouseover = skull({ level = 58 })
	W.tooltipUnit = "mouseover"
	W.tooltipHook(GameTooltip)
	eq(W.tooltipLines[1], "Blood Debt: Camper, 3 kills, 1 camp")
	eq(W.tooltipLines[2], "Bounty open")
end)

test("they die while you're fighting them: debt paid; a new kill reopens it", function()
	local W = fresh()
	campedThenSixty(W)
	W.units.target = skull({ level = 58 })
	W.enterCombat()
	W.advance(0.5)
	W.units.target.dead = true
	W.advance(0.2)
	assert(printedMatch(W, "Blood debt paid: Gorgrom is dead%. Bounty closed%."))
	local e = W.ns.db.ledger[GORG]
	eq(W.ns.BountyOpen(e), false)
	eq(e.avenged[1].by, "Brannoc")
	eq(W.ns.Headline(e), "Gorgrom — Camper. Avenged.")
	assert(table.concat(W.ns.RecordLines(e), "\n"):find("Avenged by Brannoc on "))
	W.advance(1)
	eq(#e.avenged, 1, "once per death")
	-- Back on the lowbie, they do it again.
	W.leaveCombat()
	become(W, "Aldric", 30)
	jump(W, 60 * MIN)
	killed(W)
	assert(printedMatch(W, "Bounty reopened on Gorgrom%."))
	eq(W.ns.BountyOpen(e), true)
end)

test("a ledger player dying near you without a fight isn't your revenge", function()
	local W = fresh()
	campedThenSixty(W)
	W.units.nameplate1 = skull({ level = 58, target = "party1" })
	W.nameplates = { "nameplate1" }
	W.enterCombat() -- fighting a mob
	W.advance(0.5)
	W.units.nameplate1.dead = true
	W.advance(0.5)
	eq(#W.ns.db.ledger[GORG].avenged, 0)
end)

test("/debt list, show, avenged and forgive", function()
	local W = fresh()
	W.slash("list")
	assert(printedMatch(W, "Your ledger is empty"))
	campedThenSixty(W)
	W.slash("list")
	assert(printedMatch(W, "Hall of Lame: 1 ganker, 1 open bounty%."))
	assert(printedMatch(W, "1%. Gorgrom — Camper, 3 kills on 1 character%. Bounty open%."))
	W.clear()
	W.slash("show gorgrom")
	assert(printedMatch(W, "Gorgrom — Camper%. Bounty open%."))
	assert(printedMatch(W, "Camped Aldric"))
	W.slash("show nobody")
	assert(printedMatch(W, "nobody isn't on your ledger"))
	W.slash("avenged Gorgrom")
	eq(W.ns.BountyOpen(W.ns.db.ledger[GORG]), false)
	eq(W.ns.db.ledger[GORG].avenged[1].manual, true)
	W.slash("forgive Gorgrom")
	eq(W.ns.db.ledger[GORG], nil)
	W.slash("forgive")
	assert(printedMatch(W, "Who%? /debt forgive <name>"))
end)

test("nothing goes on the ledger when off, outside the world, or in a sim", function()
	local W = fresh()
	W.slash("off")
	killed(W)
	eq(next(W.ns.db.ledger), nil, "off")
	local W2 = fresh()
	W2.instance = { true, "pvp" }
	killed(W2)
	eq(next(W2.ns.db.ledger), nil, "battleground")
	local W3 = fresh()
	W3.units.target = { guid = "Player-1-FRIEND", name = "Bob", player = true }
	W3.slash("sim")
	W3.die()
	eq(next(W3.ns.db.ledger), nil, "sim")
end)

test("with the applause off, the ledger still keeps count, silently", function()
	local W = fresh()
	W.ns.db.applause = false
	killed(W)
	eq(#W.emotes, 0)
	assert(not printedMatch(W, "Applause commencing"))
	assert(not printedMatch(W, "for their trouble"))
	eq(W.ns.db.ledger[GORG].total, 1)
end)

test("the ledger is account-wide", function()
	local found
	for line in io.lines(root .. "/BloodDebt.toc") do
		if line:find("^## SavedVariables: BloodDebtDB") then found = true end
		assert(not line:find("PerCharacter"), "nothing per character")
	end
	assert(found)
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
