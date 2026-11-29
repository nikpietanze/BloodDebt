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

print("Skill Issue tests")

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

test("people on the old 2s default move to 0.25s; other picks stay", function()
	local W = fresh({ version = 1, interval = 2 })
	eq(W.ns.db.interval, 0.25)
	local W2 = fresh({ version = 1, interval = 3 })
	eq(W2.ns.db.interval, 3)
	local W3 = fresh({ version = 2, interval = 2 })
	eq(W3.ns.db.interval, 2, "a deliberate 2s after the change stays")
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

test("keeps going between slow swings", function()
	local W = fresh()
	ganked(W, { speed = 3.6 }) -- a slow two-hander
	for _ = 1, 6 do
		W.advance(3.6)
		W.hit()
	end
	assert(W.ns.Session(), "still going")
	assert(not printedMatch(W, "stopped attacking"), "never cut out between swings")
end)

test("stops 1s after their next swing was due", function()
	local W = fresh()
	ganked(W, { speed = 2 })
	W.advance(2.9)
	assert(W.ns.Session(), "next swing due at 2s, plus 1s")
	W.advance(0.2)
	eq(W.ns.Session(), nil, "over at 3s")
	assert(printedMatch(W, "Gorgrom stopped attacking you"))
end)

test("assumes a 3s swing when the client won't say", function()
	local W = fresh()
	ganked(W) -- no speed
	W.advance(3.9)
	assert(W.ns.Session())
	W.advance(0.2)
	eq(W.ns.Session(), nil)
end)

test("casting at you counts as attacking", function()
	local W = fresh()
	ganked(W, { speed = 2, casting = true })
	W.advance(10)
	assert(W.ns.Session(), "still casting")
	W.units.target.casting = false
	W.advance(2.9)
	assert(W.ns.Session())
	W.advance(0.2)
	eq(W.ns.Session(), nil, "1s past a swing after the cast ended")
end)

test("a warrior who walks away stops it 1s after their last hit", function()
	local W = fresh()
	ganked(W, { class = "WARRIOR", speed = 3.6 })
	W.units.target.far = true
	W.advance(0.9)
	assert(W.ns.Session())
	W.advance(0.2)
	eq(W.ns.Session(), nil, "out of reach and quiet for 1s")
end)

test("a hunter at range isn't cut off between shots", function()
	local W = fresh()
	ganked(W, { class = "HUNTER", speed = 3, far = true })
	W.advance(2.9)
	W.hit()
	W.advance(2.9)
	assert(W.ns.Session(), "still shooting")
end)

test("starts again when they come back", function()
	local W = fresh()
	ganked(W, { speed = 2 })
	W.advance(5)
	eq(W.ns.Session(), nil)
	W.hit()
	assert(W.ns.Session(), "back on the next hit")
	eq(W.ns.db.gankers.Gorgrom, 1, "same fight")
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
	W.advance(1.1)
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
	local W = fresh({ world = false, battlegrounds = true, arenas = true })
	eq(W.ns.db.world, nil, "old zone toggles are cleared")
	eq(W.ns.db.battlegrounds, nil)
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

test("counts each ganker once per fight", function()
	local W = fresh()
	ganked(W)
	W.units.target.target = nil -- they look away
	W.advance(10)
	W.units.target.target = "player"
	W.hit() -- back 10 seconds later: same fight
	W.units.target.target = nil
	W.advance(100)
	W.units.target.target = "player"
	W.hit() -- much later: a new fight
	eq(W.ns.db.gankers.Gorgrom, 2)
end)

test("switches to a new attacker", function()
	local W = fresh()
	ganked(W)
	W.units.target = skull({ guid = "Player-9-ZUG", name = "Zugzug" })
	W.advance(0.3)
	W.hit()
	W.advance(0.3)
	assert(printedMatch(W, "Zugzug.*Applause commencing"))
	eq(W.ns.db.gankers.Zugzug, 1)
end)

test("idle out of combat", function()
	local W = fresh()
	eq(W.watching(), false)
	W.enterCombat()
	eq(W.watching(), true)
	W.leaveCombat()
	eq(W.watching(), false)
end)

test("/skill opens the options panel", function()
	local W = fresh()
	W.slash("")
	eq(W.openedCategory, "Skill Issue")
end)

test("/skill preview prints locally, no repeats", function()
	local W = fresh()
	W.slash("preview")
	eq(#W.emotes, 0)
	local line = W.printed[#W.printed]
	assert(line:find("/question"), line)
	local last
	for cmd in line:gmatch("/(%a+)") do
		assert(cmd ~= last, "repeat in preview")
		last = cmd
	end
end)

test("/skill test plays one emote at your target", function()
	local W = fresh()
	W.units.target = { guid = "Player-1-FRIEND", name = "Bob", player = true, faction = "Alliance", level = 30 }
	W.slash("test")
	W.slash("test")
	eq(#W.emotes, 2)
	eq(W.emotes[1][2], "target")
	assert(W.emotes[1][1] ~= W.emotes[2][1])
end)

test("/skill test without a target explains itself", function()
	local W = fresh()
	W.slash("test")
	eq(#W.emotes, 0)
	assert(W.printed[#W.printed]:find("Target someone"))
end)

test("/skill sim runs the loop on anyone for a few seconds", function()
	local W = fresh()
	W.units.target = { guid = "Player-1-FRIEND", name = "Bob", player = true, faction = "Alliance", level = 30 }
	W.ns.db.interval = 2
	W.slash("sim 6")
	W.advance(10)
	eq(#W.emotes, 3) -- t=0, 2, 4
	assert(printedMatch(W, "Simulation over: 3 emotes"))
	eq(W.ns.db.gankers.Bob, nil, "sims don't count")
end)

test("/skill stop ends a sim", function()
	local W = fresh()
	W.units.target = { guid = "Player-1-FRIEND", name = "Bob", player = true }
	W.slash("sim")
	W.slash("stop")
	W.advance(10)
	eq(#W.emotes, 1)
end)

test("/skill status and stats run", function()
	local W = fresh()
	ganked(W)
	W.slash("status")
	assert(printedMatch(W, "applauding Gorgrom"))
	W.slash("stats")
	assert(printedMatch(W, "1%. Gorgrom %- 1"))
end)

test("old or broken saved settings are repaired", function()
	local W = fresh({ interval = "fast", clap = false })
	eq(W.ns.db.interval, 0.25)
	eq(W.ns.db.clap, false, "kept")
	eq(W.ns.db.pity, true, "filled in")
end)

test("options panel registers a setting for every option with matching defaults", function()
	local W = fresh()
	local skip = { gankers = true, debug = true }
	for key, default in pairs(W.ns.DEFAULTS) do
		if not skip[key] then
			local s = W.settings[key]
			assert(s, "no setting for " .. key)
			eq(s.default, default, key .. " default")
			eq(s.kind, type(default), key .. " type")
		end
	end
	eq(W.registeredCategory and W.registeredCategory.name, "Skill Issue")
	eq(W.ns.FormatGap(10), "10+ (skull)")
	eq(W.ns.FormatGap(4), "4+")
end)

test("options buttons run without errors", function()
	local W = fresh()
	W.units.target = { guid = "Player-1-FRIEND", name = "Bob", player = true }
	W.ns.db.gankers.Gorgrom = 3
	for _, init in ipairs(W.buttons) do
		if init.onClick then init.onClick() end
	end
	eq(next(W.ns.db.gankers), nil, "reset cleared gankers")
end)

test("compartment clicks open options and toggle", function()
	local W = fresh()
	SkillIssue_OnCompartmentClick(nil, "LeftButton")
	eq(W.openedCategory, "Skill Issue")
	SkillIssue_OnCompartmentClick(nil, "RightButton")
	eq(W.ns.db.enabled, false)
	SkillIssue_OnCompartmentEnter(nil, {})
	SkillIssue_OnCompartmentLeave()
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
