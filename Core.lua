-- Skill Issue: when a skull-level enemy player attacks you, applaud them.

local ADDON_NAME, ns = ...

ns.COLOR = "ff4f4f"

-- The emotes Skill Issue plays, in options order. key is the saved setting,
-- token is what C_ChatInfo.PerformEmote takes (/question's token is TALKQ).
ns.EMOTES = {
	{ key = "clap", token = "CLAP", command = "/clap", tooltip = "Clap excitedly for them." },
	{ key = "congratulate", token = "CONGRATULATE", command = "/congratulate",
		tooltip = "Congratulate them on a job well done, out loud." },
	{ key = "question", token = "TALKQ", command = "/question", tooltip = "Question them." },
	{ key = "golfclap", token = "GOLFCLAP", command = "/golfclap",
		tooltip = "Clap for them half-heartedly, clearly unimpressed." },
	{ key = "pity", token = "PITY", command = "/pity", tooltip = "Look down upon them with pity." },
}

local DB_VERSION = 2
ns.DEFAULTS = {
	enabled = true,
	levelGap = 10, -- Levels above you before someone counts. 10 is the skull.
	interval = 0.25, -- Seconds between emotes. The point is to spam.
	grace = 5, -- Seconds without a hit before an attack counts as over.
	aim = true, -- Aim each emote at the attacker.
	announce = true, -- Print a line in your chat window when it starts and stops.
	-- Emotes
	clap = true,
	congratulate = true,
	question = true,
	golfclap = true,
	pity = true,
	-- Where
	world = true,
	battlegrounds = true,
	arenas = true,
	gankers = {}, -- Fights by attacker name.
	debug = false,
}

local loadCallbacks, loginCallbacks = {}, {}
function ns.OnLoad(fn) loadCallbacks[#loadCallbacks + 1] = fn end
function ns.OnLogin(fn) loginCallbacks[#loginCallbacks + 1] = fn end

function ns.Print(message)
	print("|cff" .. ns.COLOR .. "Skill Issue|r " .. tostring(message))
end

function ns.Debug(message)
	if ns.db and ns.db.debug then
		ns.Print("|cff888888" .. tostring(message) .. "|r")
	end
end

function ns.Version()
	local getMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
	local version = getMetadata and getMetadata(ADDON_NAME, "Version")
	-- Split the token so the packager only substitutes it in the TOC.
	if not version or version == "@project" .. "-version@" then
		return "dev"
	end
	return version
end

local function copy(value)
	if type(value) ~= "table" then return value end
	local out = {}
	for k, v in pairs(value) do out[k] = copy(v) end
	return out
end

function ns.Migrate(db)
	-- Version 1's default was 2 seconds between emotes; move people still on
	-- it to the new spammy default.
	if (db.version or 0) < 2 and db.interval == 2 then db.interval = nil end
	for key, value in pairs(ns.DEFAULTS) do
		if db[key] == nil or type(db[key]) ~= type(value) then
			db[key] = copy(value)
		end
	end
	db.version = DB_VERSION
	return db
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, name)
	if event == "ADDON_LOADED" then
		if name ~= ADDON_NAME then return end
		self:UnregisterEvent("ADDON_LOADED")
		SkillIssueDB = ns.Migrate(SkillIssueDB or {})
		ns.db = SkillIssueDB
		for _, fn in ipairs(loadCallbacks) do fn() end
	elseif event == "PLAYER_LOGIN" then
		self:UnregisterEvent("PLAYER_LOGIN")
		for _, fn in ipairs(loginCallbacks) do fn() end
	end
end)

local function onOff(value) return value and "on" or "off" end

local function printStatus()
	local version, build, _, interface = GetBuildInfo()
	ns.Print(("%s on client %s (%s), interface %s"):format(ns.Version(), tostring(version), tostring(build),
		tostring(interface)))
	local d = ns.db
	local emotes = {}
	for _, e in ipairs(ns.EMOTES) do
		if d[e.key] then emotes[#emotes + 1] = e.command end
	end
	print(("  %s | gap=%d interval=%gs grace=%ds aim=%s announce=%s | bg=%s arena=%s world=%s"):format(
		onOff(d.enabled), d.levelGap, d.interval, d.grace, onOff(d.aim), onOff(d.announce),
		onOff(d.battlegrounds), onOff(d.arenas), onOff(d.world)))
	print("  emotes: " .. (#emotes > 0 and table.concat(emotes, " ") or "none"))
	for _, line in ipairs(ns.StatusLines()) do print("  " .. line) end
end

local function printStats()
	local list = {}
	for name, count in pairs(ns.db.gankers) do list[#list + 1] = { name, count } end
	if #list == 0 then
		ns.Print("No skulls have attacked this character yet. Give it time.")
		return
	end
	table.sort(list, function(a, b)
		if a[2] ~= b[2] then return a[2] > b[2] end
		return a[1] < b[1]
	end)
	ns.Print(("Hall of fame (%d players who couldn't find someone their own level):"):format(#list))
	for i = 1, math.min(10, #list) do
		print(("  %d. %s - %d"):format(i, list[i][1], list[i][2]))
	end
end
ns.PrintStats = printStats

-- Addon compartment (the addons button by the minimap).
function SkillIssue_OnCompartmentClick(_, mouseButton)
	if mouseButton == "RightButton" then
		ns.SetEnabled(not ns.db.enabled)
	else
		ns.OpenOptions()
	end
end

function SkillIssue_OnCompartmentEnter(_, button)
	GameTooltip:SetOwner(button, "ANCHOR_LEFT")
	GameTooltip:SetText("Skill Issue")
	GameTooltip:AddDoubleLine("Left-click", "Options", 1, 0.82, 0, 1, 1, 1)
	GameTooltip:AddDoubleLine("Right-click", ns.db.enabled and "Turn off" or "Turn on", 1, 0.82, 0, 1, 1, 1)
	GameTooltip:Show()
end

function SkillIssue_OnCompartmentLeave()
	GameTooltip:Hide()
end

function ns.SetEnabled(value)
	if ns.SetOption then ns.SetOption("enabled", value) else ns.db.enabled = value end
	if not value and ns.Stop then ns.Stop() end
	ns.Print(value and "On. Skulls will be applauded." or "Off.")
end

local commands = {
	on = function() ns.SetEnabled(true) end,
	off = function() ns.SetEnabled(false) end,
	test = function() ns.Test() end,
	sim = function(args) ns.Simulate(tonumber(args)) end,
	stop = function() ns.Stop("Stopped.") end,
	preview = function() ns.Preview() end,
	stats = printStats,
	status = printStatus,
	debug = function()
		ns.db.debug = not ns.db.debug
		ns.Print("Debug " .. (ns.db.debug and "on: attacks and emotes will be printed." or "off."))
	end,
}

ns.Commands = commands

SLASH_SKILLISSUE1 = "/skillissue"
SLASH_SKILLISSUE2 = "/skill"
SlashCmdList.SKILLISSUE = function(input)
	local command, args = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	command = command:lower()
	if command == "" or command == "options" or command == "config" then
		ns.OpenOptions()
	elseif commands[command] then
		commands[command](args)
	else
		ns.Print("Commands: /skill [options | on | off | test | sim [seconds] | stop | preview | stats | status | debug]")
	end
end
