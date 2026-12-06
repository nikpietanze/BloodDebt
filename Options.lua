-- Options under Esc > Options > AddOns > Blood Debt, built from Blizzard's
-- native settings controls so it is searchable and has a Defaults button.
local _, ns = ...

local category, layout
local settings = {}

local function register(key, varType, name, onChange)
	local variable = "BloodDebt_" .. key
	local setting = Settings.RegisterAddOnSetting(category, variable, key, ns.db, varType, name, ns.DEFAULTS[key])
	if onChange then
		Settings.SetOnValueChangedCallback(variable, onChange)
	end
	settings[key] = setting
	return setting
end

-- Changes an option through its registered setting, so the panel stays in sync.
function ns.SetOption(key, value)
	local setting = settings[key]
	if setting and setting.SetValue then
		setting:SetValue(value)
	else
		ns.db[key] = value
	end
end

-- Grays a control out while its parent checkbox (or the master switch) is off.
local function dependsOn(initializer, parent, parentKey)
	if parent and initializer and initializer.SetParentInitializer then
		initializer:SetParentInitializer(parent, function()
			return ns.db.enabled and ns.db[parentKey] and true or false
		end)
	end
	return initializer
end

local function refresh()
	if ns.RefreshMarks then ns.RefreshMarks() end
end

local function checkbox(key, name, tooltip, parent, parentKey, onChange)
	local setting = register(key, Settings.VarType.Boolean, name, onChange)
	return dependsOn(Settings.CreateCheckbox(category, setting, tooltip), parent, parentKey)
end

local function slider(key, name, min, max, step, formatter, tooltip, parent, parentKey)
	local setting = register(key, Settings.VarType.Number, name)
	local options = Settings.CreateSliderOptions(min, max, step)
	options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, formatter)
	return dependsOn(Settings.CreateSlider(category, setting, options, tooltip), parent, parentKey)
end

local function header(text)
	layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
end

local function button(name, text, onClick, tooltip)
	layout:AddInitializer(CreateSettingsButtonInitializer(name, text, onClick, tooltip, true))
end

function ns.FormatGap(value)
	if value >= 10 then return "10+ (skull)" end
	return ("%d+"):format(value)
end

ns.OnLoad(function()
	category, layout = Settings.RegisterVerticalLayoutCategory(ns.NAME)
	layout = layout or SettingsPanel:GetLayout(category)

	header("Blood Debt")

	local enabled = checkbox("enabled", "Keep a ledger of skulls who kill you",
		"When an enemy player who shows as a skull to you kills one of your characters in the open world, they go on your ledger: every character on your account shares it. Three kills in a row, each within 10 minutes, is a camp and opens a bounty. Off: nothing is tracked, marked or applauded.",
		nil, nil, refresh)
	slider("levelGap", "Levels above you", 1, 10, 1, ns.FormatGap,
		"How much higher than you a killer has to be to go on the ledger. WoW shows a skull at 10 or more, which is the default. Lower it to also count smaller gaps.",
		enabled, "enabled")

	header("When they show up again")

	local alerts = checkbox("alerts", "Print their record in chat",
		"When someone on your ledger shows up on your nameplates or target, or attacks you: their rank, each camp (the day, your level, how many kills over how long), and their level against yours. Once every 10 minutes per player.",
		enabled, "enabled")
	checkbox("flash", "Flash it mid-screen",
		"Also show the headline in the middle of the screen, where raid warnings go, for Campers and worse, new camps and revenge.",
		alerts, "alerts")
	checkbox("sound", "Play the raid warning sound", "Along with the mid-screen warning.", alerts, "alerts")
	checkbox("nameplates", "Mark them over their heads",
		"A skull icon and their rank above their nameplate (turn on enemy nameplates with Ctrl+V). Paler for Gankers, deeper red for Nemeses.",
		enabled, "enabled", refresh)
	checkbox("targetFrame", "Mark them on the target frame", "The same icon by their portrait when you target them.",
		enabled, "enabled", refresh)
	checkbox("tooltip", "Show their record in tooltips", "Rank, kills, camps and whether there's a bounty on them.",
		enabled, "enabled")

	header("Applause")

	local applause = checkbox("applause", "Applaud skulls while they attack you",
		"While a skull is attacking you, /clap, /congratulate, /question, /golfclap and /pity at them, never the same one twice in a row. Pauses a second after they stop hitting you, so you don't taunt them into coming back.",
		enabled, "enabled")
	slider("interval", "Seconds between emotes", 0.25, 10, 0.25, function(value) return ("%gs"):format(value) end,
		"How fast the applause goes. 0.25s, the default, is as fast as it gets: spam.",
		applause, "applause")
	checkbox("aim", "Aim the emotes at the attacker",
		"\"Aldric claps excitedly for Gorgrom.\" Off: untargeted emotes, like \"Aldric claps excitedly.\"",
		applause, "applause")
	checkbox("announce", "Tell me when it starts and stops",
		"Print a line when the applause starts and when it ends, with the emote count.", applause, "applause")

	header("Emotes")

	for _, e in ipairs(ns.EMOTES) do
		checkbox(e.key, e.command, e.tooltip .. " Never played twice in a row while another emote is on.",
			applause, "applause")
	end

	header("Try it")

	button("One emote at your target", "Test", function() ns.Test() end,
		"Play one real emote at your target. Everyone nearby sees it.")
	button("Simulate a gank", "Simulate", function() ns.Simulate() end,
		"Run the applause at your target for 8 seconds, as if they were a skull attacking you. Everyone nearby sees it. Nothing goes on the ledger. /debt stop ends it early.")

	header("Hall of Lame")

	button("Your ledger", "Show", function() ns.PrintLedger() end,
		"Print everyone on your ledger, open bounties first. /debt show <name> for one player's full record.")
	button("Forget everyone", "Wipe", function() ns.WipeLedger() end,
		"Wipe the ledger for every character on your account. Click twice to confirm. /debt forgive <name> removes one player.")

	Settings.RegisterAddOnCategory(category)
end)

function ns.OpenOptions()
	if category then
		Settings.OpenToCategory(category:GetID())
	end
end
