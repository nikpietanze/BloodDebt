-- Hall of Lame: remember the skulls who gank and camp you, on every character,
-- and know them when you meet them again. Applaud them while they're at it.

local ADDON_NAME, ns = ...

ns.NAME = "Hall of Lame"
ns.COLOR = "ff2020" -- Everything Hall of Lame says is red.

-- The emotes Hall of Lame plays, in options order. key is the saved setting,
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

local DB_VERSION = 1
ns.DEFAULTS = {
	enabled = true, -- Master switch.
	levelGap = 10, -- Levels above you before someone counts. 10 is the skull.
	-- The ledger and seeing them again
	alerts = true, -- Print their record when someone on the ledger shows up.
	flash = true, -- Also flash the headline mid-screen, raid-warning style.
	sound = true, -- And play the raid warning sound.
	nameplates = true, -- Mark them over their heads.
	targetFrame = true, -- Mark them on the target frame.
	tooltip = true, -- Their record in the unit tooltip.
	-- Applause while they're at it
	applause = true,
	interval = 0.25, -- Seconds between emotes. The point is to spam.
	aim = true, -- Aim each emote at the attacker.
	announce = true, -- Print a line when the applause starts and stops.
	clap = true,
	congratulate = true,
	question = true,
	golfclap = true,
	pity = true,
	-- Account-wide: every character's gankers, by GUID.
	ledger = {},
	debug = false,
}

local loadCallbacks, loginCallbacks = {}, {}
function ns.OnLoad(fn) loadCallbacks[#loadCallbacks + 1] = fn end
function ns.OnLogin(fn) loginCallbacks[#loginCallbacks + 1] = fn end

function ns.Red(text)
	return "|cff" .. ns.COLOR .. tostring(text) .. "|r"
end

-- A red chat line, prefixed with the addon name.
function ns.Print(message)
	print("|cff" .. ns.COLOR .. ns.NAME .. ":|r " .. ns.Red(message))
end

function ns.Debug(message)
	if ns.db and ns.db.debug then
		print("|cff" .. ns.COLOR .. ns.NAME .. ":|r |cff888888" .. tostring(message) .. "|r")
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
		HallOfLameDB = ns.Migrate(HallOfLameDB or {})
		ns.db = HallOfLameDB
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
	print(("  %s | gap=%d alerts=%s flash=%s sound=%s nameplates=%s targetFrame=%s tooltip=%s"):format(
		onOff(d.enabled), d.levelGap, onOff(d.alerts), onOff(d.flash), onOff(d.sound), onOff(d.nameplates),
		onOff(d.targetFrame), onOff(d.tooltip)))
	print(("  applause=%s interval=%gs aim=%s announce=%s emotes: %s"):format(onOff(d.applause), d.interval,
		onOff(d.aim), onOff(d.announce), #emotes > 0 and table.concat(emotes, " ") or "none"))
	for _, line in ipairs(ns.StatusLines()) do print("  " .. line) end
	for _, line in ipairs(ns.LedgerStatusLines()) do print("  " .. line) end
end

-- Addon compartment (the addons button by the minimap).
function HallOfLame_OnCompartmentClick(_, mouseButton)
	if mouseButton == "RightButton" then
		ns.SetEnabled(not ns.db.enabled)
	else
		ns.OpenOptions()
	end
end

function HallOfLame_OnCompartmentEnter(_, button)
	GameTooltip:SetOwner(button, "ANCHOR_LEFT")
	GameTooltip:SetText(ns.NAME)
	GameTooltip:AddLine(("%d on your ledger, %d open bounties"):format(ns.LedgerCount()), 1, 0.13, 0.13)
	GameTooltip:AddDoubleLine("Left-click", "Options", 1, 0.82, 0, 1, 1, 1)
	GameTooltip:AddDoubleLine("Right-click", ns.db.enabled and "Turn off" or "Turn on", 1, 0.82, 0, 1, 1, 1)
	GameTooltip:Show()
end

function HallOfLame_OnCompartmentLeave()
	GameTooltip:Hide()
end

function ns.SetEnabled(value)
	if ns.SetOption then ns.SetOption("enabled", value) else ns.db.enabled = value end
	if not value and ns.Stop then ns.Stop() end
	if ns.RefreshMarks then ns.RefreshMarks() end
	ns.Print(value and "On. Your ledger is open." or "Off. Nothing is tracked or marked until you turn it back on.")
end

local USAGE = "Commands: /hol [options | list | show <name> | avenged <name> | forgive <name> | test | sim [seconds] | stop | on | off | status | debug]"

local commands = {
	on = function() ns.SetEnabled(true) end,
	off = function() ns.SetEnabled(false) end,
	list = function() ns.PrintLedger() end,
	show = function(args) ns.ShowCommand(args) end,
	avenged = function(args) ns.AvengedCommand(args) end,
	forgive = function(args) ns.ForgiveCommand(args) end,
	test = function() ns.Test() end,
	sim = function(args) ns.Simulate(tonumber(args)) end,
	stop = function() ns.Stop("Stopped.") end,
	status = printStatus,
	debug = function()
		ns.db.debug = not ns.db.debug
		ns.Print("Debug " .. (ns.db.debug and "on: attacks, kills and emotes will be printed." or "off."))
	end,
}

ns.Commands = commands

SLASH_HALLOFLAME1 = "/halloflame"
SLASH_HALLOFLAME2 = "/hol"
SlashCmdList.HALLOFLAME = function(input)
	local command, args = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	command = command:lower()
	if command == "" or command == "options" or command == "config" then
		ns.OpenOptions()
	elseif commands[command] then
		commands[command](args)
	else
		ns.Print(USAGE)
	end
end
