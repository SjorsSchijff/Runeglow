-- Runeglow :: Options
-- A page in the game's Options > AddOns panel, and /runeglow.

local _, RG = ...

local category
local layout

local COLOR_PRESETS = {
	{ value = "FF9E73FF", label = "Runeglow Violet (default)", name = "violet" },
	{ value = "FFFFD100", label = "Gold", name = "gold" },
	{ value = "FFFFFFFF", label = "White", name = "white" },
	{ value = "FFFF4D4D", label = "Red", name = "red" },
	{ value = "FF40E068", label = "Green", name = "green" },
	{ value = "FF4DA6FF", label = "Blue", name = "blue" },
	{ value = "FF40E8E8", label = "Cyan", name = "cyan" },
	{ value = "FFFF9440", label = "Orange", name = "orange" },
	{ value = "FFFF66C4", label = "Pink", name = "pink" },
}

local COLOR_PRESET_BY_NAME = {}
for _, preset in ipairs(COLOR_PRESETS) do
	COLOR_PRESET_BY_NAME[preset.name] = preset.value
end

local CUSTOM_SPELLS_NOTE_TITLE = "Tracking custom buffs & debuffs"
local CUSTOM_SPELLS_NOTE_BODY = table.concat({
	"Custom spells appear in the shared row. Use chat commands (or |cffffffff/rglow|r):",
	"|cffffffff/runeglow add <name or spellID>|r - track another buff or debuff",
	"|cffffffff/runeglow remove <name or spellID>|r - stop tracking it (|cffffffff/runeglow list|r to view)",
	"|cffffffff/runeglow scan|r - list active buffs & debuffs on you with exact names and spell IDs",
}, "\n")

--------------------------------------------------------------------------------
-- Note banner mixin (used by RuneglowSettingsNoteTemplate in Options.xml)
--------------------------------------------------------------------------------

RuneglowSettingsNoteMixin = {}

function RuneglowSettingsNoteMixin:Init(initializer)
	local data = initializer and initializer.GetData and initializer:GetData() or {}
	if self.Title then
		self.Title:SetText(data.title or "")
	end
	if self.Body then
		self.Body:SetText(data.body or "")
	end
	if self.AccentBar then
		local r, g, b = RG.GetFrameColor()
		self.AccentBar:SetColorTexture(r, g, b, 0.95)
	end
end

function RuneglowSettingsNoteMixin:NarrationGetName()
	return self.Title and self.Title:GetText() or ""
end

function RuneglowSettingsNoteMixin:NarrationGetDescription()
	return self.Body and self.Body:GetText() or ""
end

function RuneglowSettingsNoteMixin:NarrationGetIndexInfo()
	return nil
end

--------------------------------------------------------------------------------
-- Options panel
--------------------------------------------------------------------------------

local function NotifySetting(variable)
	if category and Settings and Settings.NotifyUpdate then
		Settings.NotifyUpdate("RUNEGLOW_" .. variable)
	end
end

-- A proxy setting reads and writes RG.db through get/set and re-applies.
local function Proxy(variable, varType, name, default, get, set)
	return Settings.RegisterProxySetting(category, "RUNEGLOW_" .. variable, varType, name, default, get,
		function(value)
			set(value)
			RG.Apply()
		end)
end

-- Register through SettingsInbound when available so layout.initializers stays untainted.
local function AddInitializer(initializer)
	if Settings.RegisterInitializer then
		Settings.RegisterInitializer(category, initializer)
	else
		layout:AddInitializer(initializer)
	end
end

local function Checkbox(variable, name, tooltip, default, get, set)
	local setting = Proxy(variable, Settings.VarType.Boolean, name, default, get, set)
	if Settings.CreateCheckboxInitializer and Settings.RegisterInitializer then
		AddInitializer(Settings.CreateCheckboxInitializer(setting, nil, tooltip))
	else
		Settings.CreateCheckbox(category, setting, tooltip)
	end
end

local function Slider(variable, name, tooltip, default, minimum, maximum, step, format, get, set)
	local setting = Proxy(variable, Settings.VarType.Number, name, default, get, set)
	local options = Settings.CreateSliderOptions(minimum, maximum, step)
	options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
		return format:format(value)
	end)
	if Settings.CreateSliderInitializer and Settings.RegisterInitializer then
		AddInitializer(Settings.CreateSliderInitializer(setting, options, tooltip))
	else
		Settings.CreateSlider(category, setting, options, tooltip)
	end
end

-- Must match the paths Dropdown() can actually build, or a caller that picked
-- a dropdown over a fallback control ends up with no control at all.
local function CanCreateDropdown()
	return (Settings.CreateDropdownInitializer and Settings.RegisterInitializer) or Settings.CreateDropdown
end

local function Dropdown(variable, name, tooltip, default, optionsFunc, get, set)
	local setting = Proxy(variable, Settings.VarType.String, name, default, get, set)
	if Settings.CreateDropdownInitializer and Settings.RegisterInitializer then
		AddInitializer(Settings.CreateDropdownInitializer(setting, optionsFunc, tooltip))
	elseif Settings.CreateDropdown then
		Settings.CreateDropdown(category, setting, optionsFunc, tooltip)
	end
end

local function ColorSwatch(variable, name, tooltip, default, get, set)
	if Settings.CreateColorSwatchInitializer and Settings.RegisterInitializer then
		local setting = Proxy(variable, Settings.VarType.String, name, default, get, set)
		AddInitializer(Settings.CreateColorSwatchInitializer(setting, nil, tooltip))
	elseif Settings.CreateColorSwatch then
		local setting = Proxy(variable, Settings.VarType.String, name, default, get, set)
		Settings.CreateColorSwatch(category, setting, tooltip)
	elseif Settings.CreateControlTextContainer and CanCreateDropdown() then
		Dropdown(variable, name, tooltip, default, function()
			local container = Settings.CreateControlTextContainer()
			local current = get()
			local currentIsPreset = false
			for _, preset in ipairs(COLOR_PRESETS) do
				container:Add(preset.value, preset.label)
				if preset.value == current then
					currentIsPreset = true
				end
			end
			-- A hex set with /runeglow color has no preset; list it so the dropdown can show it.
			if current and not currentIsPreset then
				container:Add(current, ("Custom (#%s)"):format(current:sub(3, 8)))
			end
			return container:GetData()
		end, get, set)
	end
end

local function Header(text, tooltip)
	AddInitializer(CreateSettingsListSectionHeaderInitializer(text, tooltip))
end

local function NoteBanner(title, body)
	if Settings.CreateElementInitializer then
		AddInitializer(Settings.CreateElementInitializer("RuneglowSettingsNoteTemplate", {
			title = title,
			body = body,
		}))
	end
end

local function Button(name, buttonText, tooltip, onClick)
	if CreateSettingsButtonInitializer then
		-- addSearchTags must be false: CreateSettingsButtonInitializer calls
		-- AddSearchTags outside SettingsInbound, tainting initializer.searchTags
		-- and breaking Blizzard's Settings search bar (e.g. IsUserOAuthed).
		AddInitializer(CreateSettingsButtonInitializer(name, buttonText, onClick, tooltip, false))
	end
end

local function ProcDisplayOptions()
	local container = Settings.CreateControlTextContainer()
	container:Add("standalone", "Standalone icon", "Show as its own large, freely movable icon with a countdown inside.")
	container:Add("row", "Shared row", "Show as a compact icon inside the shared horizontal row.")
	container:Add("off", "Off", "Do not track this proc or debuff.")
	return container:GetData()
end

local function BuildPanel()
	if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterProxySetting) then
		return
	end
	local defaults = RG.DEFAULTS
	category, layout = Settings.RegisterVerticalLayoutCategory("Runeglow")

	Checkbox("ENABLED", "Enable Runeglow", "Show tracked procs and debuffs on your screen.", defaults.enabled,
		function() return RG.db.enabled end,
		function(v) RG.db.enabled = v end)

	Checkbox("LOCKED", "Lock positions", "Prevent standalone icons and the shared row from being dragged.", defaults.locked,
		function() return RG.db.locked end,
		function(v) RG.db.locked = v end)

	Checkbox("PREVIEW", "Preview icons", "Show all tracked icons with looping timers so you can drag, resize, and recolor them.", false,
		function() return RG.IsPreview() end,
		function(v) RG.SetPreview(v) end)

	Button("Reset positions", "Reset", "Return every standalone icon and the shared row to their default screen positions.", function()
		RG.ResetPositions()
		RG.Print("Icon positions reset.")
	end)

	Header("Built-in procs & debuffs",
		"Choose how each built-in proc or debuff is shown: Standalone icon (large, individually movable), Shared row (compact horizontal bar), or Off.")
	local useDropdown = Settings.CreateControlTextContainer and CanCreateDropdown()
	for _, known in ipairs(RG.KNOWN) do
		if RG.IsApplicableToPlayer(known) then
			if useDropdown then
				local defaultMode = known.off and "off" or "standalone"
				Dropdown("TRACK_" .. known.key, known.label, known.tooltip, defaultMode, ProcDisplayOptions,
					function()
						if not RG.db.tracked[known.key] then
							return "off"
						end
						return RG.db.alerts[known.key].separate and "standalone" or "row"
					end,
					function(v)
						if v == "off" then
							RG.db.tracked[known.key] = false
						elseif v == "row" then
							RG.db.tracked[known.key] = true
							RG.db.alerts[known.key].separate = false
						else
							RG.db.tracked[known.key] = true
							RG.db.alerts[known.key].separate = true
						end
					end)
			else
				Checkbox("TRACK_" .. known.key, known.label, known.tooltip, not known.off,
					function() return RG.db.tracked[known.key] end,
					function(v) RG.db.tracked[known.key] = v end)
			end
		end
	end

	Header("Custom spells", "Add any other buff or debuff by name or spell ID using slash commands. Custom spells appear in the shared row.")
	NoteBanner(CUSTOM_SPELLS_NOTE_TITLE, CUSTOM_SPELLS_NOTE_BODY)

	Header("Appearance", "Customize the border color, icon contrast, and overall scale of Runeglow's icons.")
	ColorSwatch("FRAME_COLOR", "Frame color",
		"Border and proc title color for all icons. Click the swatch to pick any color (default: Runeglow violet #9E73FF).",
		defaults.frameColor,
		function()
			return (RG.ParseColorHex(RG.db.frameColor)) or RG.DEFAULT_COLOR_HEX
		end,
		function(v)
			local normalized = RG.ParseColorHex(v)
			if normalized then
				RG.db.frameColor = normalized
			end
		end)
	Button("Reset frame color", "Reset", "Restore the default Runeglow violet border and title color (#9E73FF).", function()
		RG.db.frameColor = RG.DEFAULT_COLOR_HEX
		RG.Apply()
		NotifySetting("FRAME_COLOR")
		RG.Print("Frame color reset to default.")
	end)
	Checkbox("HIGH_CONTRAST", "High-contrast icons",
		"Darken icon artwork slightly and use thicker text outlines with shadows so timers and stack counts stay easy to read on bright icons.",
		defaults.highContrast,
		function() return RG.db.highContrast end,
		function(v) RG.db.highContrast = v end)
	Slider("SCALE", "Overall scale", "Scales all standalone icons and the shared row together while keeping their screen positions.",
		defaults.scale, 0.5, 2, 0.1, "%.1f",
		function() return RG.db.scale end,
		function(v) RG.db.scale = v end)

	Header("Standalone icons", "Settings for built-in procs displayed as individual movable icons.")
	Checkbox("SHOW_NAMES", "Show proc names", "Display each proc's name above its standalone icon.", defaults.showNames,
		function() return RG.db.showNames end,
		function(v) RG.db.showNames = v end)
	Slider("ALERT_SIZE", "Standalone icon size", "Width and height in pixels of each standalone icon.",
		defaults.alertSize, 32, 96, 4, "%d",
		function() return RG.db.alertSize end,
		function(v) RG.db.alertSize = v end)

	Header("Shared row", "Settings for the compact horizontal bar used by custom spells and any built-in procs set to Shared row.")
	Slider("ICON_SIZE", "Row icon size", "Width and height in pixels of each icon in the shared row.",
		defaults.iconSize, 20, 64, 2, "%d",
		function() return RG.db.iconSize end,
		function(v) RG.db.iconSize = v end)
	Slider("FONT_SIZE", "Row timer size", "Font size of the countdown timer shown on shared row icons.",
		defaults.fontSize, 8, 24, 1, "%d",
		function() return RG.db.fontSize end,
		function(v) RG.db.fontSize = v end)

	Settings.RegisterAddOnCategory(category)
end

RG.OnLogin(function()
	local ok, err = pcall(BuildPanel)
	if not ok then
		category, layout = nil, nil
		RG.ReportError("Options panel", err)
	end
end)

function RG.OpenOptions()
	if not category then
		RG.Print("The options panel is not available on this client. |cffffffff/runeglow help|r lists the commands.")
		return
	end
	if InCombatLockdown and InCombatLockdown() then
		RG.Print("Cannot open options during combat. Try again when combat ends.")
		return
	end
	Settings.OpenToCategory(category:GetID())
end

--------------------------------------------------------------------------------
-- Slash commands
--------------------------------------------------------------------------------

local COMMANDS = {
	{ "", "open the options" },
	{ "preview", "show every icon with a made-up timer, for dragging into place" },
	{ "lock", "stop the icons from being dragged" },
	{ "unlock", "let the icons be dragged" },
	{ "scale <0.5-2.0>", "set the scale of every icon and the row" },
	{ "color <#RRGGBB/name/reset>", "set the icon border color, or reset to default violet" },
	{ "contrast [on/off]", "toggle icon dimming and thick text outlines for readability" },
	{ "reset", "put every icon back at its default position" },
	{ "add <name or spellID>", "track another buff or debuff, in the row" },
	{ "remove <name or spellID>", "stop tracking a buff or debuff" },
	{ "list", "the buffs and debuffs being tracked" },
	{ "scan", "list the buffs and debuffs on you by name and spell ID" },
	{ "status", "what each tracked aura is currently using" },
	{ "probe [proc]", "show how Runeglow tracks a proc or debuff right now (Insight by default)" },
}

local function FormatColorSwatchText(hex)
	local clean = RG.ParseColorHex(hex) or RG.DEFAULT_COLOR_HEX
	return ("|c%s#%s|r"):format(clean:lower(), clean:sub(3, 8))
end

local function HandleColorCommand(rest)
	local arg = (rest or ""):lower()
	if arg == "" then
		local presetNames = {}
		for _, preset in ipairs(COLOR_PRESETS) do
			presetNames[#presetNames + 1] = preset.name
		end
		RG.Print(("Current frame color: %s. Use |cffffffff/runeglow color <#RRGGBB/reset>|r or a preset (%s).")
			:format(FormatColorSwatchText(RG.db.frameColor), table.concat(presetNames, ", ")))
		return
	end
	if arg == "reset" or arg == "default" then
		RG.db.frameColor = RG.DEFAULT_COLOR_HEX
		RG.Apply()
		NotifySetting("FRAME_COLOR")
		RG.Print(("Frame color reset to default (%s)."):format(FormatColorSwatchText(RG.db.frameColor)))
		return
	end
	local normalized = COLOR_PRESET_BY_NAME[arg] or RG.ParseColorHex(rest)
	if not normalized then
		RG.Print("Invalid color. Pass a hex code like |cffffffff#FFD100|r, a preset name (e.g. |cffffffffgold|r), or |cffffffffreset|r.")
		return
	end
	RG.db.frameColor = normalized
	RG.Apply()
	NotifySetting("FRAME_COLOR")
	RG.Print(("Frame color set to %s."):format(FormatColorSwatchText(RG.db.frameColor)))
end

local function PrintHelp()
	RG.Print(("version %s, commands:"):format(RG.VERSION))
	for _, command in ipairs(COMMANDS) do
		local cmd = command[1] == "" and "/runeglow" or "/runeglow " .. command[1]
		RG.Print(("|cffffffff%s|r - %s"):format(cmd, command[2]))
	end
end

local function PrintScan()
	local list, hidden = RG.Scan()
	if not list then
		RG.Print("Your auras cannot be read right now (hidden in combat?). Try again out of combat.")
	elseif #list == 0 and hidden == 0 then
		RG.Print("You have no buffs or debuffs.")
	else
		local note = hidden > 0 and (" (%d hidden)"):format(hidden) or ""
		RG.Print(("%d aura(s) on you%s. Track one with |cffffffff/runeglow add <name or spellID>|r:"):format(#list, note))
		for _, aura in ipairs(list) do
			local kind = aura.isHarmful and "debuff, " or ""
			RG.Print(("|cffffffff%s|r (%sspell %s%s)"):format(aura.name, kind, tostring(aura.spellId),
				aura.duration and (", " .. math.floor(aura.duration + 0.5) .. "s") or ""))
		end
	end
end

local function PrintList()
	local names = {}
	for _, known in ipairs(RG.KNOWN) do
		if RG.IsApplicableToPlayer(known) and RG.db.tracked[known.key] then
			names[#names + 1] = known.name .. (RG.db.alerts[known.key].separate and "" or " (row)")
		end
	end
	for _, name in ipairs(RG.db.extra) do
		-- Covered by the built-in entry of the same name, listed above.
		if not RG.IsKnownName(name) then
			names[#names + 1] = name .. " (row)"
		end
	end
	RG.Print("Tracking: " .. (#names > 0 and table.concat(names, ", ") or "nothing"))
end

function RG.HandleSlash(input)
	local command, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	command = command:lower()

	if command == "" or command == "options" or command == "config" then
		RG.OpenOptions()
	elseif command == "help" then
		PrintHelp()
	elseif command == "preview" or command == "test" then
		RG.SetPreview(not RG.IsPreview())
		NotifySetting("PREVIEW")
		RG.Print("Preview " .. (RG.IsPreview() and "on: drag the icons into place." or "off."))
	elseif command == "lock" or command == "unlock" then
		RG.db.locked = command == "lock"
		RG.Apply()
		NotifySetting("LOCKED")
		RG.Print(RG.db.locked and "Icons locked." or "Icons unlocked: drag them into place.")
	elseif command == "scale" then
		if rest == "" then
			RG.Print(("Current scale: |cffffffff%.1f|r (range 0.5 to 2.0)."):format(RG.db.scale))
			return
		end
		local value = tonumber(rest)
		if not value or value < 0.5 or value > 2 then
			RG.Print("Scale must be a number between |cffffffff0.5|r and |cffffffff2.0|r.")
			return
		end
		RG.db.scale = math.floor(value * 10 + 0.5) / 10
		RG.Apply()
		NotifySetting("SCALE")
		RG.Print(("Scale set to |cffffffff%.1f|r."):format(RG.db.scale))
	elseif command == "color" or command == "colour" then
		HandleColorCommand(rest)
	elseif command == "contrast" then
		local arg = rest:lower()
		if arg == "" then
			RG.db.highContrast = not RG.db.highContrast
		elseif arg == "on" or arg == "1" or arg == "true" then
			RG.db.highContrast = true
		elseif arg == "off" or arg == "0" or arg == "false" then
			RG.db.highContrast = false
		else
			RG.Print("Use |cffffffff/runeglow contrast|r, |cffffffff/runeglow contrast on|r, or |cffffffff/runeglow contrast off|r.")
			return
		end
		RG.Apply()
		NotifySetting("HIGH_CONTRAST")
		RG.Print("High-contrast icons " .. (RG.db.highContrast and "on." or "off."))
	elseif command == "reset" then
		RG.ResetPositions()
		RG.Print("Icon positions reset.")
	elseif command == "add" or command == "remove" then
		local ok, detail = (command == "add" and RG.AddExtra or RG.RemoveExtra)(rest)
		if ok then
			RG.Apply()
			if detail then
				NotifySetting("TRACK_" .. detail)
			end
			RG.Print(("%s |cffffffff%s|r."):format(command == "add" and "Tracking" or "No longer tracking", rest))
		else
			RG.Print(("Could not %s |cffffffff%s|r: %s."):format(command, rest, detail))
		end
	elseif command == "list" then
		PrintList()
	elseif command == "scan" then
		PrintScan()
	elseif command == "probe" then
		for _, line in ipairs(RG.Probe(rest)) do
			RG.Print(line)
		end
	elseif command == "status" then
		RG.Print(RG.StatusLine())
		for context, entry in pairs(RG.errors) do
			RG.Print(("|cffff5555%s|r x%d: %s"):format(context, entry.count, entry.message:match("^[^\n]*")))
		end
	else
		RG.Print(("Unknown command '%s'. |cffffffff/runeglow help|r lists them."):format(command))
	end
end

SLASH_RUNEGLOW1 = "/runeglow"
SLASH_RUNEGLOW2 = "/rglow"
SlashCmdList.RUNEGLOW = function(input)
	local ok, err = pcall(RG.HandleSlash, input)
	if not ok then
		RG.ReportError("Command", err)
	end
end
