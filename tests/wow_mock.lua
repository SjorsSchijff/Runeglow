-- Minimal, deterministic WoW Forever (Interface 16001 / Retail 12) mock harness
-- for testing Runeglow in standalone LuaJIT / Lua 5.1+ without touching disk.

local Mock = {}

local function LoadInEnv(source, chunkName, env)
	if setfenv then
		local fn, err = loadstring(source, chunkName)
		if not fn then
			error(err, 2)
		end
		setfenv(fn, env)
		return fn
	end
	local fn, err = load(source, chunkName, "t", env)
	if not fn then
		error(err, 2)
	end
	return fn
end

function Mock.ReadFile(path)
	local f, err = io.open(path, "rb")
	if not f then
		error(("Cannot open %s: %s"):format(path, tostring(err)), 2)
	end
	local content = f:read("*a")
	f:close()
	return content
end

local function ShallowCopy(tbl)
	if type(tbl) ~= "table" then
		return tbl
	end
	local out = {}
	for k, v in pairs(tbl) do
		out[k] = v
	end
	return out
end

local function NewAnimationGroup()
	local ag = { playing = false }
	function ag:SetLooping() end
	function ag:CreateAnimation()
		local anim = {}
		function anim:SetFromAlpha() end
		function anim:SetToAlpha() end
		function anim:SetDuration() end
		function anim:SetOrder() end
		return anim
	end
	function ag:Play()
		self.playing = true
	end
	function ag:Stop()
		self.playing = false
	end
	return ag
end

local function NewRegion(layer, subLevel)
	local region = {
		shown = true,
		text = "",
		texture = nil,
		layer = layer,
		subLevel = subLevel or 0,
		points = {},
	}
	function region:SetAllPoints(target)
		self.allPointsTarget = target
	end
	function region:ClearAllPoints()
		self.points = {}
	end
	function region:SetPoint(...)
		self.points[#self.points + 1] = { ... }
	end
	function region:SetColorTexture(r, g, b, a)
		self.colorTexture = { r, g, b, a }
	end
	function region:SetTexture(tex)
		self.texture = tex
	end
	function region:SetTexCoord() end
	function region:SetWidth() end
	function region:SetHeight() end
	function region:SetFont(font, size, flags)
		self.font = { font, size, flags }
	end
	function region:SetShadowColor(r, g, b, a)
		self.shadowColor = { r, g, b, a }
	end
	function region:SetShadowOffset(x, y)
		self.shadowOffset = { x, y }
	end
	function region:SetTextColor(r, g, b, a)
		self.textColor = { r, g, b, a }
	end
	function region:SetText(txt)
		self.text = txt or ""
	end
	function region:GetText()
		return self.text
	end
	function region:Show()
		self.shown = true
	end
	function region:Hide()
		self.shown = false
	end
	function region:SetShown(v)
		self.shown = v and true or false
	end
	function region:IsShown()
		return self.shown
	end
	return region
end

local function NewFrame(frameType, name, parent, template, env)
	local frame = {
		frameType = frameType,
		name = name,
		parent = parent,
		template = template,
		shown = true,
		scale = 1,
		width = 0,
		height = 0,
		points = {},
		scripts = {},
		registeredEvents = {},
		mouseEnabled = false,
		movable = false,
	}

	function frame:SetFrameStrata() end
	function frame:SetSize(w, h)
		self.width, self.height = w, h
	end
	function frame:SetScale(s)
		self.scale = s
	end
	function frame:GetScale()
		return self.scale
	end
	function frame:SetAllPoints() end
	function frame:ClearAllPoints()
		self.points = {}
	end
	function frame:SetPoint(...)
		self.points[#self.points + 1] = { ... }
	end
	function frame:GetPoint(i)
		local p = self.points[i or 1]
		if p then
			return p[1], p[2], p[3], p[4], p[5]
		end
	end
	function frame:GetCenter()
		return 500, 500
	end
	function frame:SetMovable(v)
		self.movable = v and true or false
	end
	function frame:SetClampedToScreen() end
	function frame:EnableMouse(v)
		self.mouseEnabled = v and true or false
	end
	function frame:RegisterForDrag() end
	function frame:StartMoving() end
	function frame:StopMovingOrSizing() end
	function frame:Show()
		self.shown = true
	end
	function frame:Hide()
		self.shown = false
	end
	function frame:SetShown(v)
		self.shown = v and true or false
	end
	function frame:IsShown()
		return self.shown
	end
	function frame:CreateTexture(_, layer, _, subLevel)
		return NewRegion(layer, subLevel)
	end
	function frame:CreateFontString(_, layer)
		return NewRegion(layer)
	end
	function frame:CreateAnimationGroup()
		return NewAnimationGroup()
	end
	function frame:SetScript(event, fn)
		self.scripts[event] = fn
	end
	function frame:GetScript(event)
		return self.scripts[event]
	end
	function frame:RegisterEvent(event)
		self.registeredEvents[event] = true
	end
	function frame:RegisterUnitEvent(event, unit)
		self.registeredEvents[event] = unit or true
	end

	-- Secure AuraButton methods (for initialized slot/group frames).
	function frame:SetIcon(tex)
		self._iconTexture = tex
	end
	function frame:SetApplicationCount(fs)
		self._countFont = fs
	end
	function frame:SetDurationText(fs, opts)
		self._durationFont = fs
		self._durationOpts = opts
	end
	function frame:AddAuraShownAnimation(ag)
		self._shownAnim = ag
	end

	if template == "CustomAuraContainerTemplate" then
		frame.unit = nil
		frame.enabled = false
		frame.slots = {}
		frame.groups = {}
		function frame:SetEditModePreviewEnabled() end
		function frame:SetUnit(u)
			self.unit = u
		end
		function frame:SetEnabled(v)
			self.enabled = v == true
		end
		function frame:IsEnabled()
			return self.enabled
		end
		function frame:AddAuraSlot(slotKey, filterString, options)
			local auraFrame = NewFrame("Frame", nil, self, nil, env)
			if options and options.initializeFrame then
				options.initializeFrame(auraFrame)
			end
			self.slots[slotKey] = {
				key = slotKey,
				filterString = filterString,
				candidateFilters = options and ShallowCopy(options.candidateFilters) or {},
				enabled = true,
				frame = auraFrame,
			}
			return auraFrame
		end
		function frame:SetAuraSlotCandidateFilters(slotKey, filters)
			local slot = assert(self.slots[slotKey], "Unknown slot: " .. tostring(slotKey))
			slot.candidateFilters = ShallowCopy(filters) or {}
		end
		function frame:SetAuraSlotEnabled(slotKey, enabled)
			local slot = assert(self.slots[slotKey], "Unknown slot: " .. tostring(slotKey))
			slot.enabled = enabled == true
		end
		function frame:IsAuraSlotEnabled(slotKey)
			local slot = assert(self.slots[slotKey], "Unknown slot: " .. tostring(slotKey))
			return slot.enabled
		end
		function frame:AddAuraGroup(groupKey, filterString, options)
			local groupFrame = NewFrame("Frame", nil, self, nil, env)
			if options and options.initializeFrame then
				options.initializeFrame(groupFrame)
			end
			self.groups[groupKey] = {
				key = groupKey,
				filterString = filterString,
				candidateFilters = options and ShallowCopy(options.candidateFilters) or {},
				layout = options and ShallowCopy(options.layout) or {},
				enabled = true,
				frames = { groupFrame },
			}
		end
		function frame:SetAuraGroupLayout(groupKey, layout)
			local group = assert(self.groups[groupKey], "Unknown group: " .. tostring(groupKey))
			group.layout = ShallowCopy(layout) or {}
		end
		function frame:SetAuraGroupCandidateFilters(groupKey, filters)
			local group = assert(self.groups[groupKey], "Unknown group: " .. tostring(groupKey))
			group.candidateFilters = ShallowCopy(filters) or {}
		end
		function frame:SetAuraGroupEnabled(groupKey, enabled)
			local group = assert(self.groups[groupKey], "Unknown group: " .. tostring(groupKey))
			group.enabled = enabled == true
		end
		function frame:IsAuraGroupEnabled(groupKey)
			local group = assert(self.groups[groupKey], "Unknown group: " .. tostring(groupKey))
			return group.enabled
		end
		function frame:GetAuraGroupFrameCount(groupKey)
			local group = self.groups[groupKey]
			return group and #group.frames or 0
		end
		function frame:GetAuraGroupFrame(groupKey, index)
			local group = self.groups[groupKey]
			return group and group.frames[index] or nil
		end

		-- Mirrors Blizzard_AuraContainerUtil.CanApplyIdentityCandidateFilters +
		-- DoesAuraPassCandidateFilters for unit == "player".
		function frame:WouldAdmitAura(slotOrGroup, auraData)
			if not self.enabled or not slotOrGroup.enabled then
				return false
			end
			if slotOrGroup.filterString == "HELPFUL" and auraData.isHarmful then
				return false
			end
			if slotOrGroup.filterString == "HARMFUL" and not auraData.isHarmful then
				return false
			end
			local include = slotOrGroup.candidateFilters and slotOrGroup.candidateFilters.includeSpellIDs
			if include then
				local neverSecret = auraData.spellId
					and env.C_Secrets.GetSpellAuraSecrecy(auraData.spellId) == env.Enum.SecrecyLevel.NeverSecret
				local canFilterByID = neverSecret or (not auraData.isHarmful)
				if not canFilterByID then
					return false
				end
				return include[auraData.spellId] == true
			end
			return true
		end
	end

	return frame
end

function Mock.NewEnv(opts)
	opts = opts or {}
	local now = opts.startTime or 1000
	local inCombat = opts.inCombat == true
	local playerClass = opts.playerClass or "MAGE"
	local spellInfoMap = opts.spellInfo or {}
	local secrecyMap = opts.secrecy or {}
	local activeAuras = opts.auras or {} -- list of { name, spellId, duration, expirationTime, applications, icon, isHarmful }
	local messages = {}
	local frames = {}
	local namedFrames = {}

	local env
	env = {
		pairs = pairs,
		ipairs = ipairs,
		next = next,
		type = type,
		tostring = tostring,
		tonumber = tonumber,
		pcall = pcall,
		select = select,
		error = error,
		assert = assert,
		rawget = rawget,
		setmetatable = setmetatable,
		getmetatable = getmetatable,
		table = table,
		string = string,
		math = math,
		SlashCmdList = {},
		RuneglowDB = opts.db,
		Enum = {
			SecrecyLevel = {
				NeverSecret = 0,
				SecretWhenAurasAreSecret = 1,
				AlwaysSecret = 2,
			},
			SecondsFormatterAbbreviation = { OneLetter = 1 },
			SecondsFormatterRounding = { Truncate = 1 },
			SecondsFormatterInterval = { Seconds = 1, Days = 5 },
			SecondsFormatterIntervalWhitespace = { StripIgnoreLocale = 1 },
		},
		AuraContainerSortMethod = { Default = 0 },
		AuraContainerSortDirection = { Normal = 0 },
		GameFontNormal = {
			GetFont = function()
				return "Fonts\\FRIZQT__.TTF", 12, ""
			end,
		},
		DEFAULT_CHAT_FRAME = {
			AddMessage = function(_, msg)
				messages[#messages + 1] = msg
			end,
		},
		C_AddOns = {
			GetAddOnMetadata = function()
				return "test"
			end,
		},
		GetTime = function()
			return now
		end,
		InCombatLockdown = function()
			return inCombat
		end,
		UnitClass = function()
			return playerClass, playerClass
		end,
		issecretvalue = function(v)
			return type(v) == "table" and v.__secret == true
		end,
		C_Spell = {
			GetSpellInfo = function(id)
				return spellInfoMap[id]
			end,
		},
		C_Secrets = {
			HasSecretRestrictions = function()
				return inCombat
			end,
			ShouldAurasBeSecret = function()
				return inCombat
			end,
			ShouldSpellAuraBeSecret = function(spell)
				local level = secrecyMap[spell]
				if level == 0 then
					return false
				elseif level == 2 then
					return true
				end
				return inCombat
			end,
			GetSpellAuraSecrecy = function(spell)
				local level = secrecyMap[spell]
				if level ~= nil then
					return level
				end
				return 1 -- SecretWhenAurasAreSecret (default in Forever 1.60.1)
			end,
		},
		C_UnitAuras = {
			GetPlayerAuraBySpellID = function(spellID)
				if inCombat and secrecyMap[spellID] ~= 0 then
					return nil
				end
				for _, aura in ipairs(activeAuras) do
					if aura.spellId == spellID then
						return aura
					end
				end
				return nil
			end,
			GetAuraDataBySpellName = function(_, spellName, filter)
				if inCombat then
					return nil
				end
				for _, aura in ipairs(activeAuras) do
					local matchesFilter = (filter == "HARMFUL" and aura.isHarmful)
						or ((filter == "HELPFUL" or filter == nil) and not aura.isHarmful)
					if matchesFilter and aura.name == spellName then
						return aura
					end
				end
				return nil
			end,
			GetAuraDataByIndex = function(_, index, filter)
				local wantHarmful = filter == "HARMFUL"
				local count = 0
				for _, aura in ipairs(activeAuras) do
					if (aura.isHarmful == true) == wantHarmful then
						count = count + 1
						if count == index then
							if inCombat and secrecyMap[aura.spellId] ~= 0 then
								return {
									name = { __secret = true },
									spellId = { __secret = true },
									duration = { __secret = true },
								}
							end
							return aura
						end
					end
				end
				return nil
			end,
		},
		C_StringUtil = {
			CreateSecondsFormatter = function()
				local f = {}
				function f:SetDefaultAbbreviation() end
				function f:SetRounding() end
				function f:SetCanRoundUpLastUnit() end
				function f:SetMinInterval() end
				function f:SetMaxInterval() end
				function f:SetDesiredUnitCount() end
				function f:SetMillisecondsThreshold() end
				function f:SetStripIntervalWhitespace() end
				return f
			end,
		},
	}
	env._G = env
	env.UIParent = NewFrame("Frame", "UIParent", nil, nil, env)

	env.CreateFrame = function(frameType, name, parent, template)
		if opts.disableSecureContainer and template == "CustomAuraContainerTemplate" then
			return nil
		end
		local f = NewFrame(frameType, name, parent, template, env)
		frames[#frames + 1] = f
		if name then
			namedFrames[name] = f
			env[name] = f
		end
		return f
	end

	if opts.enableSettings then
		local registeredSettings = {}
		local registeredInitializers = {}
		local notifiedVariables = {}
		env._settings = {
			byVariable = registeredSettings,
			initializers = registeredInitializers,
			notified = notifiedVariables,
		}
		env.MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
		env.CreateSettingsListSectionHeaderInitializer = function(text, tooltip)
			return { kind = "header", text = text, tooltip = tooltip }
		end
		env.CreateSettingsButtonInitializer = function(name, buttonText, onClick, tooltip, addSearchTags)
			return {
				kind = "button",
				name = name,
				buttonText = buttonText,
				onClick = onClick,
				tooltip = tooltip,
				addSearchTags = addSearchTags,
			}
		end
		local settings = {
			VarType = { Boolean = "boolean", Number = "number", String = "string" },
			RegisterVerticalLayoutCategory = function(name)
				local cat = {
					name = name,
					id = 1,
					GetID = function(self) return self.id end,
				}
				local lyt = {
					initializers = registeredInitializers,
					AddInitializer = function(_, init)
						registeredInitializers[#registeredInitializers + 1] = init
					end,
				}
				return cat, lyt
			end,
			RegisterProxySetting = function(_, variable, varType, name, default, get, set)
				local s = {
					variable = variable,
					varType = varType,
					name = name,
					default = default,
					GetValue = function() return get() end,
					SetValue = function(_, v) set(v) end,
				}
				registeredSettings[variable] = s
				return s
			end,
			RegisterInitializer = function(_, init)
				registeredInitializers[#registeredInitializers + 1] = init
			end,
			CreateCheckboxInitializer = function(setting, _, tooltip)
				return { kind = "checkbox", setting = setting, tooltip = tooltip }
			end,
			CreateSliderOptions = function(minVal, maxVal, step)
				return {
					minValue = minVal,
					maxValue = maxVal,
					step = step,
					SetLabelFormatter = function() end,
				}
			end,
			CreateSliderInitializer = function(setting, options, tooltip)
				return { kind = "slider", setting = setting, options = options, tooltip = tooltip }
			end,
			CreateControlTextContainer = function()
				local data = {}
				return {
					Add = function(_, value, label, tooltip)
						data[#data + 1] = { value = value, label = label, tooltip = tooltip }
					end,
					GetData = function() return data end,
				}
			end,
			CreateDropdownInitializer = function(setting, optionsFunc, tooltip)
				return { kind = "dropdown", setting = setting, options = optionsFunc, tooltip = tooltip }
			end,
			CreateElementInitializer = function(template, data)
				return {
					kind = "element",
					template = template,
					data = data,
					GetData = function(self) return self.data end,
				}
			end,
			RegisterAddOnCategory = function() end,
			NotifyUpdate = function(variable)
				notifiedVariables[#notifiedVariables + 1] = variable
			end,
			OpenToCategory = function() end,
		}
		if not opts.disableColorSwatch then
			settings.CreateColorSwatchInitializer = function(setting, _, tooltip)
				return { kind = "colorSwatch", setting = setting, tooltip = tooltip }
			end
		end
		env.Settings = settings
	end

	-- Test control helpers
	env._frames = frames
	env._namedFrames = namedFrames
	env._messages = messages
	env._setTime = function(t)
		now = t
	end
	env._setCombat = function(flag)
		inCombat = flag == true
	end
	env._setAuras = function(list)
		activeAuras = list or {}
	end
	env._setSecrecy = function(spellID, level)
		secrecyMap[spellID] = level
	end
	env._fireEvent = function(event, ...)
		for _, f in ipairs(frames) do
			local reg = f.registeredEvents[event]
			if reg then
				local unitArg = select(1, ...)
				if reg == true or reg == unitArg then
					local handler = f.scripts.OnEvent
					if handler then
						handler(f, event, ...)
					end
				end
			end
		end
	end
	env._tick = function(elapsed)
		for _, f in ipairs(frames) do
			local fn = f.scripts.OnUpdate
			if fn then
				fn(f, elapsed)
			end
		end
	end

	return env
end

function Mock.LoadAddon(env, overrides)
	overrides = overrides or {}
	local coreSrc = overrides.core or Mock.ReadFile("Core.lua")
	local mainSrc = overrides.runeglow or Mock.ReadFile("Runeglow.lua")
	local optionsSrc = overrides.options or Mock.ReadFile("Options.lua")
	local ns = {}

	LoadInEnv(coreSrc, "Core.lua", env)("Runeglow", ns)
	LoadInEnv(mainSrc, "Runeglow.lua", env)("Runeglow", ns)
	if not overrides.skipOptions then
		LoadInEnv(optionsSrc, "Options.lua", env)("Runeglow", ns)
	end
	return ns
end

return Mock
