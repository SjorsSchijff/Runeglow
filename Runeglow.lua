-- Runeglow :: Procs & Debuffs
-- Enchant, trinket and class procs plus tracked debuffs while they are on you,
-- each with the time it has left: Forever's weapon enchants (Revelation,
-- Insight, Recovery), its Heart of the Mountain trinkets, Crusader's Holy
-- Strength, and Mage Clearcasting & Arcane Blast. Each known entry gets its
-- own movable icon with the countdown inside; unticked entries and any aura
-- names or spell IDs you add share a row of smaller icons instead.
--
-- ## Secure combat display (CustomAuraContainerTemplate)
--
-- In World of Warcraft: Forever (Interface 16001 / Retail 12 API), combat aura
-- lookups by spell ID or name carry RequiresNonSecretAura and silently return
-- nil when auras are secret, while index lookups return secret fields that
-- addon code cannot compare.
--
-- For HELPFUL buffs on "player" (and any HARMFUL debuff flagged NeverSecret),
-- Runeglow delegates live detection, visibility toggling, timer updates, stack
-- counts and pulse animations to Blizzard's secure CustomAuraContainerTemplate:
--   - One AuraContainer with AddAuraSlot per built-in entry (own movable icon).
--   - One AuraContainer with AddAuraGroup for shared row icons.
--
-- ## Self-debuffs in combat (e.g., Mage Arcane Blast)
--
-- Blizzard_AuraContainerUtil forbids includeSpellIDs on HARMFUL auras on
-- assistable units (including "player") unless the spell is NeverSecret. For
-- non-NeverSecret self-debuffs like Arcane Blast (400573), Runeglow keeps the
-- secure slot disabled, tracks player casts in combat via UNIT_SPELLCAST_SUCCEEDED
-- (which is never secret for "player" casts), and reconciles stacks and timers
-- against authoritative C_UnitAuras data whenever auras are readable. If
-- Blizzard later marks a debuff NeverSecret, Runeglow automatically promotes
-- it into the secure HARMFUL CustomAuraContainer slot.
--
-- CustomAuraContainer's AuraButton frames forbid untrusted scripts and deny
-- tainted access while auras are secret. Runeglow therefore keeps dragging and
-- preview visuals on its own lightweight anchor frames, anchors each secure
-- slot/group to those movers, and defers any AuraButton reconfiguration until
-- out of combat (when auras are no longer restricted).
--
-- ## Name-based buffs and spell ID discovery
--
-- CustomAuraContainer filters by spell ID, not by name. Built-in procs with a
-- fixed spell ID work immediately; Revelation (which has a buff per class)
-- lists every class's buff ID and learns any additional ID when seen out of
-- combat. Buffs added via
-- /runeglow add accept either a spell ID or a buff name; names are resolved via
-- C_Spell.GetSpellInfo or learned the first time they appear out of combat and
-- persisted in RuneglowDB.resolvedIDs. Any still-unresolved name-only buff (or
-- any client lacking CustomAuraContainerTemplate) falls back to safe guarded
-- reads out of combat.

local _, RG = ...

-- `name` is the buff's own name and `icon` its own icon, as the game shows
-- them. `alias` is another name players know it by, accepted by /runeglow add
-- and remove. `spellID` is the exact buff spell ID; `seedSpellIDs` +
-- `discoverVariants` let multi-variant buffs (like Revelation's per-class buff)
-- discover matching spell IDs from the client's spell table at login.
RG.KNOWN = {
	{
		key = "revelation",
		name = "Revelation",
		predicateID = 1323392,
		-- One buff per class (Forever 1.60.1 DB2). Listed explicitly rather than
		-- scanning nearby IDs, which would risk matching the hidden driver 1248806
		-- next to Mage's 1248808.
		seedSpellIDs = {
			1248808, -- Mage
			1323377, -- Priest
			1323392, -- Warlock
			1323400, -- Druid
			1323410, -- Hunter
			1323418, -- Shaman
			1323419, -- Paladin
		},
		label = "Revelation (weapon)",
		tooltip = "When a non-periodic spell fails to crit: your next non-periodic spell has 100% more crit chance, for 15 seconds or until that spell.",
		icon = "Interface\\Icons\\Spell_Holy_MindVision",
	},
	{
		key = "insight",
		name = "Insight",
		spellID = 1299796,
		label = "Insight (weapon)",
		tooltip = "35% chance on spell cast (45 second cooldown): Spirit +100% for 10 seconds.",
		icon = "Interface\\Icons\\Spell_Arcane_MindMastery",
	},
	{
		key = "recovery",
		name = "Recovery",
		spellID = 1248759,
		label = "Recovery (weapon)",
		tooltip = "Heals you for 5% of your health when an attack of yours is dodged or parried (10 second cooldown). It is an instant heal that leaves no buff, so it has nothing to show; it is off by default.",
		icon = "Interface\\Icons\\Spell_Arcane_MindMastery",
		off = true,
	},
	{
		key = "holyStrength",
		name = "Holy Strength",
		spellID = 20007,
		label = "Holy Strength (Crusader)",
		tooltip = "Crusader's proc: +100 Strength for 15 seconds.",
		icon = "Interface\\Icons\\Spell_Holy_BlessingOfStrength",
	},
	{
		key = "moltenHeart",
		name = "Molten Fury",
		alias = "Molten Heart of the Mountain",
		spellID = 1249113,
		label = "Molten Fury (Molten Heart of the Mountain)",
		tooltip = "Trinket use: +55 attack power for 15 seconds, doubled in volcanic areas.",
		icon = "Interface\\Icons\\INV_Misc_Gem_Ruby_01",
	},
	{
		key = "frozenHeart",
		name = "Chthonic Power",
		alias = "Frozen Heart of the Mountain",
		spellID = 1249110,
		label = "Chthonic Power (Frozen Heart of the Mountain)",
		tooltip = "Trinket use: up to +29 Frost and Shadow spell damage for 15 seconds, doubled in snowy areas.",
		icon = "Interface\\Icons\\INV_Misc_Gem_Sapphire_01",
	},
	{
		key = "dormantHeart",
		name = "Eternal Power",
		alias = "Dormant Heart of the Mountain",
		spellID = 1249119,
		label = "Eternal Power (Dormant Heart of the Mountain)",
		tooltip = "Trinket equip: casting Greater Heal, Healing Touch, Healing Wave or Holy Light in combat gives up to +40 healing and +13 damage for 15 seconds.",
		icon = "Interface\\Icons\\INV_Misc_Gem_Diamond_01",
	},
	{
		key = "clearcasting",
		name = "Clearcasting",
		spellID = 12536,
		class = "MAGE",
		label = "Clearcasting (Mage)",
		tooltip = "Arcane Concentration proc: your next damage spell has its mana cost reduced by 100%, for 15 seconds.",
		icon = "Interface\\Icons\\Spell_Shadow_ManaBurn",
	},
	{
		key = "arcaneBlast",
		name = "Arcane Blast",
		spellID = 400573,
		filter = "HARMFUL",
		class = "MAGE",
		showSingleStack = true,
		castTrack = {
			spellIDs = {
				400574, -- Rank 1
				1239696, -- Rank 2
				1239697, -- Rank 3
				1239699, -- Rank 4
				1239700, -- Rank 5
			},
			duration = 18,
			maxStacks = 4,
			refreshes = false,
		},
		label = "Arcane Blast (Mage debuff)",
		tooltip = "Stacks up to 4 times for 18 seconds from initial application: increases spell damage by 12% of Intellect and Arcane Blast mana cost by 100% per stack.",
		icon = "Interface\\Icons\\Spell_Arcane_Blast",
	},
}
local KNOWN = RG.KNOWN

-- Cast spell ID -> list of KNOWN entries whose castTrack watches that cast.
local castTrackBySpellID = {}
for _, known in ipairs(KNOWN) do
	if known.castTrack and known.castTrack.spellIDs then
		for _, castID in ipairs(known.castTrack.spellIDs) do
			local list = castTrackBySpellID[castID]
			if not list then
				list = {}
				castTrackBySpellID[castID] = list
			end
			list[#list + 1] = known
		end
	end
end

function RG.IsApplicableToPlayer(known)
	if not known or not known.class then
		return true
	end
	if type(UnitClass) ~= "function" then
		return true
	end
	local _, playerClass = UnitClass("player")
	return playerClass == nil or playerClass == known.class
end

local DEFAULTS = {
	enabled = true,
	locked = false,
	scale = 1,
	-- Border and title colour (8-char ARGB hex; defaults to Runeglow brand violet).
	frameColor = RG.DEFAULT_COLOR_HEX,
	-- Darken icon art slightly and use thicker text outlines with drop shadows.
	highContrast = true,
	-- Each proc's standalone icon.
	alertSize = 48,
	-- The proc's name above its standalone icon.
	showNames = false,
	-- The shared row's icons, and the timer on them.
	iconSize = 32,
	fontSize = 13,
	-- Keyed by KNOWN[i].key; filled in below.
	tracked = {},
	-- Extra aura names (or "spell:<id>" when added by unknown ID), shown in the row.
	extra = {},
	-- Learned spell IDs by lowercase aura name: { [lowerName] = { [spellID] = true } }.
	resolvedIDs = {},
	-- Learned aura filters ("HELPFUL" or "HARMFUL") by lowercase aura name.
	resolvedFilters = {},
	point = { point = "CENTER", relPoint = "CENTER", x = 0, y = -160 },
	-- Per KNOWN key: whether it gets its own icon, and where.
	alerts = {},
}

-- Side by side above the row, so none starts on top of another.
local ALERT_SPACING = 76
for index, known in ipairs(KNOWN) do
	DEFAULTS.tracked[known.key] = not known.off
	DEFAULTS.alerts[known.key] = {
		separate = true,
		point = { point = "CENTER", relPoint = "CENTER", x = (index - (#KNOWN + 1) / 2) * ALERT_SPACING, y = -90 },
	}
end
RG.DEFAULTS = DEFAULTS

local GAP = 4
local BORDER = 1
local ALERT_INSET = 3
local ICON_DIM_ALPHA = 0.45
local STACK_COLOR = { 1, 0.82, 0 }
-- How often preview and fallback timers redraw.
local TICK = 0.1
-- Grace window after UNIT_SPELLCAST_SUCCEEDED before an out-of-combat
-- UNIT_AURA read can clear a cast-tracked debuff (guards cast-vs-aura packet order).
local CAST_SYNC_GRACE = 0.5
local VARIANT_SCAN_RADIUS = 24
local EXTRA_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local PREVIEW_TIMES = { 8, 4.5, 0, 12 }

local rowAnchor
local alertAnchors = {}
local testMode = false

-- Secure container state (Blizzard_AuraContainer).
local useSecureContainer = false
local slotContainer
local rowContainer
local slotFrames = {}
local slotVisuals = {}
local rowVisuals = setmetatable({}, { __mode = "k" })
local timerFormatter
local pendingApply = false
local lastHasRowHelpful = false
local lastHasRowHarmful = false

-- Spell variants discovered from C_Spell.GetSpellInfo at login, keyed by KNOWN key.
local discoveredVariants = {}

-- One per tracked aura, in display order:
--   { name, key (nil for extra), fallbackIcon, spellID, filter,
--     showSingleStack, castTrack, secretQuery, spellIDSet, hasSpellIDs,
--     handledByContainer, state = "active" | "absent" | "unknown",
--     icon, expiration, applications, readable, lastCastTime, lastAuraGainTime }
local entries = {}
local entryByKey = {}

--------------------------------------------------------------------------------
-- Spell ID helpers & discovery
--------------------------------------------------------------------------------

local function Trim(text)
	return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function ParseSpellID(text)
	if type(text) == "number" then
		return (text > 0 and text == math.floor(text)) and text or nil
	end
	if type(text) ~= "string" then
		return nil
	end
	local digits = text:match("^spell:(%d+)$") or text:match("^(%d+)$")
	if not digits then
		return nil
	end
	local id = tonumber(digits)
	return (id and id > 0 and id == math.floor(id)) and id or nil
end

local function SafeSpellInfo(identifier)
	if not (C_Spell and C_Spell.GetSpellInfo and identifier) then
		return nil
	end
	local ok, info = pcall(C_Spell.GetSpellInfo, identifier)
	if not ok or type(info) ~= "table" or RG.IsSecret(info) then
		return nil
	end
	local name = (not RG.IsSecret(info.name) and type(info.name) == "string") and info.name or nil
	local spellID = (not RG.IsSecret(info.spellID) and type(info.spellID) == "number") and info.spellID or nil
	local iconID = (not RG.IsSecret(info.iconID)) and info.iconID or nil
	if not name and not spellID then
		return nil
	end
	return { name = name, spellID = spellID, iconID = iconID }
end

local function RecordResolvedID(name, spellID, isHarmful)
	if not (RG.db and type(name) == "string" and name ~= "" and type(spellID) == "number" and spellID > 0) then
		return false
	end
	if type(RG.db.resolvedIDs) ~= "table" then
		RG.db.resolvedIDs = {}
	end
	local key = name:lower()
	local bucket = RG.db.resolvedIDs[key]
	if type(bucket) ~= "table" then
		bucket = {}
		RG.db.resolvedIDs[key] = bucket
	end
	local changed = false
	if not bucket[spellID] then
		bucket[spellID] = true
		changed = true
	end
	if isHarmful ~= nil then
		if type(RG.db.resolvedFilters) ~= "table" then
			RG.db.resolvedFilters = {}
		end
		-- The first kind seen wins: a name that is both a buff and a debuff would
		-- otherwise flip on every scan and rebuild the containers each UNIT_AURA.
		if RG.db.resolvedFilters[key] == nil then
			RG.db.resolvedFilters[key] = isHarmful and "HARMFUL" or "HELPFUL"
			changed = true
		end
	end
	return changed
end

-- Discovers adjacent spell variants (e.g., Revelation's per-class buff IDs)
-- that share the exact same name and icon as a known seed spell ID.
local function DiscoverKnownVariants()
	for _, known in ipairs(KNOWN) do
		if known.discoverVariants and known.seedSpellIDs then
			local found = {}
			for _, seedID in ipairs(known.seedSpellIDs) do
				found[seedID] = true
				local base = SafeSpellInfo(seedID)
				if base and base.name and base.iconID then
					local startID = math.max(1, seedID - VARIANT_SCAN_RADIUS)
					local endID = seedID + VARIANT_SCAN_RADIUS
					for candidateID = startID, endID do
						if not found[candidateID] then
							local info = SafeSpellInfo(candidateID)
							if info and info.name == base.name and info.iconID == base.iconID then
								found[candidateID] = true
							end
						end
					end
				end
			end
			discoveredVariants[known.key] = found
		end
	end
end

local function CollectSpellIDsForKnown(known)
	local set = {}
	if known.spellID then
		set[known.spellID] = true
	end
	if known.seedSpellIDs then
		for _, id in ipairs(known.seedSpellIDs) do
			set[id] = true
		end
	end
	local variants = discoveredVariants[known.key]
	if variants then
		for id in pairs(variants) do
			set[id] = true
		end
	end
	-- Learned IDs are keyed by name, and class entries share names with other
	-- classes' auras (a Shaman's "Clearcasting"), so those keep only their own IDs.
	local resolved = not known.class and RG.db and RG.db.resolvedIDs and RG.db.resolvedIDs[known.name:lower()]
	if type(resolved) == "table" then
		for id, enabled in pairs(resolved) do
			if enabled and type(id) == "number" and id > 0 then
				set[id] = true
			end
		end
	end
	return set
end

local function CollectSpellIDsForExtra(name)
	local set = {}
	local directID = ParseSpellID(name)
	if directID then
		set[directID] = true
	end
	local resolved = RG.db and RG.db.resolvedIDs and RG.db.resolvedIDs[name:lower()]
	if type(resolved) == "table" then
		for id, enabled in pairs(resolved) do
			if enabled and type(id) == "number" and id > 0 then
				set[id] = true
			end
		end
	end
	return set
end

local function SortedIDs(set)
	local list = {}
	if type(set) == "table" then
		for id, enabled in pairs(set) do
			if enabled and type(id) == "number" then
				list[#list + 1] = id
			end
		end
		table.sort(list)
	end
	return list
end

--------------------------------------------------------------------------------
-- Configuration
--------------------------------------------------------------------------------

local function KnownHasSpellID(known, spellID)
	if known.spellID == spellID then
		return true
	end
	if known.seedSpellIDs then
		for _, id in ipairs(known.seedSpellIDs) do
			if id == spellID then
				return true
			end
		end
	end
	if known.castTrack and known.castTrack.spellIDs then
		for _, id in ipairs(known.castTrack.spellIDs) do
			if id == spellID then
				return true
			end
		end
	end
	local variants = discoveredVariants[known.key]
	return variants ~= nil and variants[spellID] == true
end

-- Whether query matches one of KNOWN by key, aura name, alias, aura spell ID, or cast spell ID.
-- With applicableOnly, class-specific entries for other classes are skipped, so
-- e.g. a Shaman's "Clearcasting" is not taken for the Mage entry.
local function FindKnown(query, applicableOnly)
	local spellID = ParseSpellID(query)
	local lowered = tostring(query or ""):lower()
	for _, known in ipairs(KNOWN) do
		if not applicableOnly or RG.IsApplicableToPlayer(known) then
			if spellID and KnownHasSpellID(known, spellID) then
				return known
			end
		end
	end
	for _, known in ipairs(KNOWN) do
		if not applicableOnly or RG.IsApplicableToPlayer(known) then
			if known.key:lower() == lowered or known.name:lower() == lowered
				or (known.alias and known.alias:lower() == lowered) then
				return known
			end
		end
	end
end

-- Whether name is the aura name of a KNOWN entry active for this character;
-- such an entry already covers an extra of the same name.
local function IsKnownName(name)
	local lowered = tostring(name or ""):lower()
	for _, known in ipairs(KNOWN) do
		if known.name:lower() == lowered and RG.IsApplicableToPlayer(known) then
			return true
		end
	end
	return false
end
RG.IsKnownName = IsKnownName

-- Adds an extra buff name or spell ID. Returns true (and known key if built-in),
-- or false and a reason.
function RG.AddExtra(input)
	input = Trim(input or "")
	if input == "" then
		return false, "no name or spell ID given"
	end
	local known = FindKnown(input, true)
	if known then
		RG.db.tracked[known.key] = true
		return true, known.key
	end

	local spellID = ParseSpellID(input)
	local name = input
	if spellID then
		local info = SafeSpellInfo(spellID)
		name = (info and info.name) or ("spell:" .. spellID)
		-- Check again in case the resolved name matches a built-in proc (e.g. a Revelation variant).
		local byResolvedName = FindKnown(name, true)
		if byResolvedName then
			RecordResolvedID(byResolvedName.name, spellID)
			RG.db.tracked[byResolvedName.key] = true
			return true, byResolvedName.key
		end
		RecordResolvedID(name, spellID)
	else
		local info = SafeSpellInfo(name)
		if info and info.spellID then
			RecordResolvedID(name, info.spellID)
		end
	end

	for _, existing in ipairs(RG.db.extra) do
		if existing:lower() == name:lower() then
			if spellID then
				return true
			end
			return false, "already tracked"
		end
	end
	table.insert(RG.db.extra, name)
	return true
end

function RG.RemoveExtra(input)
	input = Trim(input or "")
	local known = FindKnown(input, true)
	if known then
		RG.db.tracked[known.key] = false
		-- Also drop a same-named extra added before this entry was built in.
		local lowered = known.name:lower()
		for index = #RG.db.extra, 1, -1 do
			if RG.db.extra[index]:lower() == lowered then
				table.remove(RG.db.extra, index)
			end
		end
		return true, known.key
	end
	local spellID = ParseSpellID(input)
	local resolvedName
	if spellID then
		local info = SafeSpellInfo(spellID)
		resolvedName = info and info.name
	end
	for index, existing in ipairs(RG.db.extra) do
		local lower = existing:lower()
		local matches = lower == input:lower()
			or (resolvedName and lower == resolvedName:lower())
			or (spellID and lower == ("spell:" .. spellID))
		if not matches and spellID and RG.db.resolvedIDs and RG.db.resolvedIDs[lower] then
			matches = RG.db.resolvedIDs[lower][spellID] == true
		end
		if matches then
			table.remove(RG.db.extra, index)
			return true
		end
	end
	return false, "not tracked"
end

-- Whether this entry shows in its own icon rather than in the row.
local function InAlert(entry)
	return entry.key ~= nil and RG.db.alerts[entry.key].separate
end

-- Blizzard_AuraContainerUtil only allows includeSpellIDs on HARMFUL player
-- auras when the spell is explicitly flagged NeverSecret.
local function IsNeverSecretSpell(spellID)
	if not (Enum and Enum.SecrecyLevel and Enum.SecrecyLevel.NeverSecret ~= nil) then
		return false
	end
	return RG.SpellAuraSecrecy(spellID) == Enum.SecrecyLevel.NeverSecret
end

local function CanUseSecureContainer(entry, hasContainer)
	if hasContainer == nil then
		hasContainer = useSecureContainer
	end
	if not (hasContainer and entry and entry.hasSpellIDs) then
		return false
	end
	if entry.filter == "HARMFUL" then
		for id in pairs(entry.spellIDSet) do
			if not IsNeverSecretSpell(id) then
				return false
			end
		end
		return true
	end
	return true
end

-- Rebuilt on every Apply, carrying over what each name was last read as.
local function BuildEntries()
	local cfg = RG.db
	-- Keyed by KNOWN key, or by name for extras, so an extra never shares a
	-- table with a built-in entry of the same name.
	local previous = {}
	for _, entry in ipairs(entries) do
		previous[entry.key or ("extra:" .. entry.name)] = entry
	end

	entries = {}
	entryByKey = {}
	local function add(name, icon, key, spellID, predicateID, spellIDSet, filter, showSingleStack, castTrack)
		local entry = previous[key or ("extra:" .. name)] or { name = name, state = "unknown" }
		entry.fallbackIcon = icon
		entry.key = key
		entry.spellID = spellID
		entry.spellIDSet = spellIDSet
		entry.filter = filter
		entry.showSingleStack = showSingleStack == true
		entry.castTrack = castTrack
		entry.hasSpellIDs = next(spellIDSet) ~= nil
		entry.handledByContainer = CanUseSecureContainer(entry)
		-- C_Secrets wants a spell it can resolve; an ID always can.
		entry.secretQuery = spellID or predicateID or next(spellIDSet) or name
		entries[#entries + 1] = entry
		if key then
			entryByKey[key] = entry
		end
	end

	for _, known in ipairs(KNOWN) do
		if RG.IsApplicableToPlayer(known) and cfg.tracked[known.key] then
			add(known.name, known.icon, known.key, known.spellID, known.predicateID,
				CollectSpellIDsForKnown(known), known.filter or "HELPFUL", known.showSingleStack, known.castTrack)
		end
	end
	local function AddExtraEntry(name)
		local idSet = CollectSpellIDsForExtra(name)
		local icon = EXTRA_ICON
		local firstID = next(idSet)
		if firstID then
			local info = SafeSpellInfo(firstID)
			if info and info.iconID then
				icon = info.iconID
			end
		end
		local filter = cfg.resolvedFilters and cfg.resolvedFilters[name:lower()] or nil
		add(name, icon, nil, firstID, nil, idSet, filter, false, nil)
	end
	for _, name in ipairs(cfg.extra) do
		-- An extra added before a built-in entry of the same name existed (a Mage's
		-- "Clearcasting") is covered by that entry; RemoveExtra cleans it up.
		if not IsKnownName(name) then
			AddExtraEntry(name)
		end
	end
end

--------------------------------------------------------------------------------
-- Guarded aura reads (out-of-combat spell ID learning, debuffs & fallback)
--------------------------------------------------------------------------------

local function IsAuraAPIAvailable()
	return C_UnitAuras ~= nil and C_UnitAuras.GetAuraDataBySpellName ~= nil
end

local function LookUp(entry)
	if entry.spellID and C_UnitAuras.GetPlayerAuraBySpellID then
		return C_UnitAuras.GetPlayerAuraBySpellID(entry.spellID)
	end
	if entry.spellIDSet and C_UnitAuras.GetPlayerAuraBySpellID then
		for id in pairs(entry.spellIDSet) do
			local data = C_UnitAuras.GetPlayerAuraBySpellID(id)
			if data then
				return data
			end
		end
	end
	local filter = entry.filter or "HELPFUL"
	local data = C_UnitAuras.GetAuraDataBySpellName("player", entry.name, filter)
	if not data and not entry.filter then
		data = C_UnitAuras.GetAuraDataBySpellName("player", entry.name, "HARMFUL")
	end
	return data
end

-- Runs inside RG.GuardedRead. Returns present, icon, expiration, applications, spellId, isHarmful.
local function ReadBuff(entry)
	local data = LookUp(entry)
	if not data then
		return false
	end
	local expiration = data.expirationTime
	if not (expiration and expiration > 0) then
		expiration = nil
	end
	local minStacks = entry.showSingleStack and 1 or 2
	local applications = data.applications
	if not (applications and applications >= minStacks) then
		applications = nil
	end
	local icon = data.icon
	if icon ~= nil and RG.IsSecret(icon) then
		icon = nil
	end
	local spellId = data.spellId
	if spellId ~= nil and (RG.IsSecret(spellId) or type(spellId) ~= "number") then
		spellId = nil
	end
	local isHarmful
	if data.isHarmful ~= nil and not RG.IsSecret(data.isHarmful) then
		isHarmful = data.isHarmful == true
	end
	return true, icon, expiration, applications, spellId, isHarmful
end

local function ReadEntry(entry, now)
	local ok, present, icon, expiration, applications, spellId, isHarmful = RG.GuardedRead("Reading " .. entry.name,
		RG.AuraSecret(entry.secretQuery), ReadBuff, entry)
	entry.readable = ok == true
	if not ok then
		-- Unknown: a proc or cast-tracked debuff already on display runs out on its timer.
		if entry.state == "active" and entry.expiration and entry.expiration <= now then
			entry.state, entry.icon, entry.expiration, entry.applications, entry.lastCastTime, entry.lastAuraGainTime = "absent", nil, nil, nil, nil, nil
		elseif entry.state ~= "active" then
			entry.state = "unknown"
		end
		return
	end
	if present then
		-- Remember when a read showed a new stack, so a UNIT_SPELLCAST_SUCCEEDED
		-- that arrives after this UNIT_AURA does not count the same cast again.
		if entry.castTrack then
			local before = entry.state == "active" and (entry.applications or 1) or 0
			if (applications or 1) > before then
				entry.lastAuraGainTime = now
			end
		end
		entry.state, entry.icon, entry.expiration, entry.applications = "active", icon, expiration, applications
		entry.lastCastTime = nil
		if spellId then
			RecordResolvedID(entry.name, spellId, isHarmful)
		end
	else
		-- Avoid flickering off in the brief window between UNIT_SPELLCAST_SUCCEEDED
		-- and the server's UNIT_AURA packet applying the debuff.
		if entry.castTrack and entry.state == "active" and entry.lastCastTime
			and (now - entry.lastCastTime) < CAST_SYNC_GRACE
			and entry.expiration and entry.expiration > now then
			return
		end
		entry.state, entry.icon, entry.expiration, entry.applications, entry.lastCastTime, entry.lastAuraGainTime = "absent", nil, nil, nil, nil, nil
	end
end

-- Extracts plain fields from one aura; fails safely if any field is secret.
local function ReadBuffFields(data, isHarmful)
	local duration = data.duration
	return {
		name = data.name .. "",
		spellId = data.spellId and (data.spellId + 0),
		duration = (duration and duration > 0) and duration or nil,
		isHarmful = isHarmful == true,
	}
end

-- Runs inside RG.GuardedRead: individual auras may be secret without aborting the scan.
local function ReadAllBuffs()
	local list, hidden = {}, 0
	for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
		local isHarmful = filter == "HARMFUL"
		for index = 1, 40 do
			local data = C_UnitAuras.GetAuraDataByIndex("player", index, filter)
			if not data then
				break
			end
			local ok, item = pcall(ReadBuffFields, data, isHarmful)
			if ok then
				list[#list + 1] = item
			else
				hidden = hidden + 1
			end
		end
	end
	return list, hidden
end

-- Learns spell IDs for tracked auras (such as Revelation's per-class buff or
-- name-only /runeglow add entries) whenever player auras are readable.
local function LearnAuraSpellIDs(scannedList)
	if not RG.db or RG.AurasRestricted() then
		return false
	end
	local list = scannedList
	if not list then
		if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then
			return false
		end
		local ok, auras = RG.GuardedRead("LearnSpellIDs", RG.AuraSecret(), ReadAllBuffs)
		if not ok or not auras then
			return false
		end
		list = auras
	end

	-- Index tracked lowercase names (including Revelation even if disabled via variant scan).
	local watched = {}
	for _, known in ipairs(KNOWN) do
		if known.discoverVariants or not known.spellID then
			watched[known.name:lower()] = known.name
		end
	end
	-- Extras added by an ID whose name did not resolve ("spell:<id>") only match by ID.
	local watchedIDs = {}
	for _, name in ipairs(RG.db.extra) do
		watched[name:lower()] = name
		for id in pairs(CollectSpellIDsForExtra(name)) do
			watchedIDs[id] = name
		end
	end

	local learned = false
	for _, aura in ipairs(list) do
		if aura.name and aura.spellId then
			local targetName = watched[aura.name:lower()] or watchedIDs[aura.spellId]
			if targetName and RecordResolvedID(targetName, aura.spellId, aura.isHarmful) then
				learned = true
			end
		end
	end
	return learned
end

--------------------------------------------------------------------------------
-- Shared visuals (used identically by secure AuraButtons, previews & fallback)
--------------------------------------------------------------------------------

local EDGES = {
	{ "TOPLEFT", "TOPRIGHT", false },
	{ "BOTTOMLEFT", "BOTTOMRIGHT", false },
	{ "TOPLEFT", "BOTTOMLEFT", true },
	{ "TOPRIGHT", "BOTTOMRIGHT", true },
}

local function FormatRemaining(seconds)
	if seconds >= 60 then
		return ("%dm"):format(math.ceil(seconds / 60))
	elseif seconds >= 10 then
		return ("%d"):format(math.floor(seconds))
	end
	return ("%.1f"):format(seconds)
end

local function SetTimer(visual, expiration, now)
	if expiration and expiration > now then
		visual.timer:SetText(FormatRemaining(expiration - now))
	else
		visual.timer:SetText("")
	end
end

local function CreatePulse(target, lowAlpha, duration)
	local pulse = target:CreateAnimationGroup()
	pulse:SetLooping("REPEAT")
	local fadeOut = pulse:CreateAnimation("Alpha")
	fadeOut:SetFromAlpha(1)
	fadeOut:SetToAlpha(lowAlpha)
	fadeOut:SetDuration(duration)
	fadeOut:SetOrder(1)
	local fadeIn = pulse:CreateAnimation("Alpha")
	fadeIn:SetFromAlpha(lowAlpha)
	fadeIn:SetToAlpha(1)
	fadeIn:SetDuration(duration)
	fadeIn:SetOrder(2)
	return pulse
end

local function CreateTimerFormatter()
	if not (C_StringUtil and C_StringUtil.CreateSecondsFormatter and Enum
		and Enum.SecondsFormatterAbbreviation and Enum.SecondsFormatterRounding
		and Enum.SecondsFormatterInterval) then
		return nil
	end
	local ok, formatter = pcall(function()
		local f = C_StringUtil.CreateSecondsFormatter()
		f:SetDefaultAbbreviation(Enum.SecondsFormatterAbbreviation.OneLetter)
		f:SetRounding(Enum.SecondsFormatterRounding.Truncate)
		f:SetCanRoundUpLastUnit(true)
		f:SetMinInterval(Enum.SecondsFormatterInterval.Seconds)
		f:SetMaxInterval(Enum.SecondsFormatterInterval.Days)
		f:SetDesiredUnitCount(1)
		f:SetMillisecondsThreshold(10)
		if f.SetStripIntervalWhitespace and Enum.SecondsFormatterIntervalWhitespace then
			f:SetStripIntervalWhitespace(Enum.SecondsFormatterIntervalWhitespace.StripIgnoreLocale)
		end
		return f
	end)
	return ok and formatter or nil
end

local function ApplyTextStyle(fontString, size, highContrast)
	fontString:SetFont(RG.FONT, size, highContrast and "THICKOUTLINE" or "OUTLINE")
	if highContrast then
		fontString:SetShadowColor(0, 0, 0, 1)
		fontString:SetShadowOffset(1, -1)
	else
		fontString:SetShadowOffset(0, 0)
	end
end

local function BuildAlertVisual(parent, titleText)
	local r, g, b = RG.GetFrameColor()
	local visual = CreateFrame("Frame", nil, parent)
	visual:SetAllPoints(parent)

	local background = visual:CreateTexture(nil, "BACKGROUND")
	background:SetAllPoints(visual)
	background:SetColorTexture(0, 0, 0, 0.55)

	visual.edges = {}
	for _, edge in ipairs(EDGES) do
		local line = visual:CreateTexture(nil, "BORDER")
		line:SetColorTexture(r, g, b, 0.9)
		line:SetPoint(edge[1], visual, edge[1], 0, 0)
		line:SetPoint(edge[2], visual, edge[2], 0, 0)
		if edge[3] then
			line:SetWidth(1)
		else
			line:SetHeight(1)
		end
		visual.edges[#visual.edges + 1] = line
	end

	visual.icon = visual:CreateTexture(nil, "ARTWORK")
	visual.icon:SetPoint("TOPLEFT", visual, "TOPLEFT", ALERT_INSET, -ALERT_INSET)
	visual.icon:SetPoint("BOTTOMRIGHT", visual, "BOTTOMRIGHT", -ALERT_INSET, ALERT_INSET)
	visual.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	-- Dark scrim above icon art (inside the border) so bright highlights do not wash out text.
	visual.dim = visual:CreateTexture(nil, "ARTWORK", nil, 1)
	visual.dim:SetAllPoints(visual.icon)
	visual.dim:SetColorTexture(0, 0, 0, ICON_DIM_ALPHA)
	visual.dim:Hide()

	visual.timer = visual:CreateFontString(nil, "OVERLAY")
	visual.timer:SetFont(RG.FONT, 19, "OUTLINE")
	visual.timer:SetPoint("CENTER", visual, "CENTER", 0, 0)
	visual.timer:SetTextColor(1, 1, 1)

	visual.count = visual:CreateFontString(nil, "OVERLAY")
	visual.count:SetFont(RG.FONT, 12, "OUTLINE")
	visual.count:SetPoint("BOTTOMRIGHT", visual, "BOTTOMRIGHT", -3, 3)
	visual.count:SetTextColor(STACK_COLOR[1], STACK_COLOR[2], STACK_COLOR[3])

	visual.title = visual:CreateFontString(nil, "OVERLAY")
	visual.title:SetFont(RG.FONT, 12, "OUTLINE")
	visual.title:SetPoint("BOTTOM", visual, "TOP", 0, 4)
	visual.title:SetTextColor(r, g, b)
	if titleText then
		visual.title:SetText(titleText:upper())
	end

	visual.pulse = CreatePulse(visual, 0.6, 0.5)
	return visual
end

local function StyleAlertVisual(visual, alertSize, showNames, highContrast)
	local r, g, b = RG.GetFrameColor()
	if visual.edges then
		for _, line in ipairs(visual.edges) do
			line:SetColorTexture(r, g, b, 0.9)
		end
	end
	if visual.dim then
		visual.dim:SetShown(highContrast)
	end
	ApplyTextStyle(visual.title, 12, highContrast)
	visual.title:SetTextColor(r, g, b)
	visual.title:SetShown(showNames)
	-- The countdown fills most of the icon, as on a cooldown.
	ApplyTextStyle(visual.timer, math.max(10, math.floor(alertSize * 0.4)), highContrast)
	ApplyTextStyle(visual.count, math.max(10, math.floor(alertSize * 0.25)), highContrast)
	visual.count:SetTextColor(STACK_COLOR[1], STACK_COLOR[2], STACK_COLOR[3])
end

local function BuildRowVisual(parent)
	local r, g, b = RG.GetFrameColor()
	local visual = CreateFrame("Frame", nil, parent)
	visual:SetAllPoints(parent)

	visual.border = visual:CreateTexture(nil, "BACKGROUND")
	visual.border:SetAllPoints(visual)
	visual.border:SetColorTexture(r, g, b, 0.9)

	visual.icon = visual:CreateTexture(nil, "ARTWORK")
	visual.icon:SetPoint("TOPLEFT", visual, "TOPLEFT", BORDER, -BORDER)
	visual.icon:SetPoint("BOTTOMRIGHT", visual, "BOTTOMRIGHT", -BORDER, BORDER)
	visual.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	visual.dim = visual:CreateTexture(nil, "ARTWORK", nil, 1)
	visual.dim:SetAllPoints(visual.icon)
	visual.dim:SetColorTexture(0, 0, 0, ICON_DIM_ALPHA)
	visual.dim:Hide()

	visual.count = visual:CreateFontString(nil, "OVERLAY")
	visual.count:SetFont(RG.FONT, 10, "OUTLINE")
	visual.count:SetPoint("BOTTOMRIGHT", visual, "BOTTOMRIGHT", -2, 2)
	visual.count:SetTextColor(STACK_COLOR[1], STACK_COLOR[2], STACK_COLOR[3])

	visual.timer = visual:CreateFontString(nil, "OVERLAY")
	visual.timer:SetFont(RG.FONT, 13, "OUTLINE")
	visual.timer:SetPoint("CENTER", visual, "CENTER", 0, 0)
	visual.timer:SetTextColor(1, 1, 1)
	return visual
end

local function StyleRowVisual(visual, fontSize, highContrast)
	local r, g, b = RG.GetFrameColor()
	if visual.border then
		visual.border:SetColorTexture(r, g, b, 0.9)
	end
	if visual.dim then
		visual.dim:SetShown(highContrast)
	end
	local countFontSize = math.max(8, fontSize - 3)
	ApplyTextStyle(visual.count, countFontSize, highContrast)
	visual.count:SetTextColor(STACK_COLOR[1], STACK_COLOR[2], STACK_COLOR[3])
	ApplyTextStyle(visual.timer, fontSize, highContrast)
end

--------------------------------------------------------------------------------
-- Secure containers (Blizzard_AuraContainer)
--------------------------------------------------------------------------------

local function MakeSlotInitializer(known, anchorFrame)
	return function(auraFrame)
		local cfg = RG.db
		auraFrame:SetSize(cfg.alertSize, cfg.alertSize)
		auraFrame:SetScale(cfg.scale)
		auraFrame:ClearAllPoints()
		auraFrame:SetPoint("CENTER", anchorFrame, "CENTER", 0, 0)
		pcall(auraFrame.EnableMouse, auraFrame, false)

		local visual = BuildAlertVisual(auraFrame, known.name)
		StyleAlertVisual(visual, cfg.alertSize, cfg.showNames, cfg.highContrast)
		slotVisuals[known.key] = visual

		auraFrame:SetIcon(visual.icon)
		auraFrame:SetApplicationCount(visual.count)
		local durationOptions = timerFormatter and { textFormatter = timerFormatter } or nil
		auraFrame:SetDurationText(visual.timer, durationOptions)
		pcall(auraFrame.AddAuraShownAnimation, auraFrame, visual.pulse)
	end
end

local function InitRowButton(auraFrame)
	local cfg = RG.db
	auraFrame:SetSize(cfg.iconSize, cfg.iconSize)
	pcall(auraFrame.EnableMouse, auraFrame, false)

	local visual = BuildRowVisual(auraFrame)
	StyleRowVisual(visual, cfg.fontSize, cfg.highContrast)
	rowVisuals[auraFrame] = visual

	auraFrame:SetIcon(visual.icon)
	auraFrame:SetApplicationCount(visual.count)
	local durationOptions = timerFormatter and { textFormatter = timerFormatter } or nil
	auraFrame:SetDurationText(visual.timer, durationOptions)
end

local function BuildRowSpellIDSet(targetFilter, hasContainer)
	local rowSpellIDs = {}
	for _, entry in ipairs(entries) do
		local entryFilter = entry.filter or "HELPFUL"
		if not InAlert(entry) and entryFilter == targetFilter and CanUseSecureContainer(entry, hasContainer) then
			for id in pairs(entry.spellIDSet) do
				rowSpellIDs[id] = true
			end
		end
	end
	return rowSpellIDs
end

local function ConfigureRowGroup(rc, groupKey, spellIDs, hasSpells, liveEnabled, cfg)
	rc:SetAuraGroupLayout(groupKey, {
		elementSpacing = GAP,
		elementWidth = cfg.iconSize,
		elementHeight = cfg.iconSize,
	})
	rc:SetAuraGroupCandidateFilters(groupKey, { includeSpellIDs = spellIDs })
	rc:SetAuraGroupEnabled(groupKey, liveEnabled and hasSpells)

	local frameCount = rc:GetAuraGroupFrameCount(groupKey)
	for index = 1, frameCount do
		local frame = rc:GetAuraGroupFrame(groupKey, index)
		if frame then
			frame:SetSize(cfg.iconSize, cfg.iconSize)
			local visual = rowVisuals[frame]
			if visual then
				StyleRowVisual(visual, cfg.fontSize, cfg.highContrast)
			end
		end
	end
end

local function BuildSecureContainers()
	if not (C_UnitAuras and AuraContainerSortMethod and AuraContainerSortDirection) then
		return false
	end

	timerFormatter = CreateTimerFormatter()
	local cfg = RG.db
	local liveEnabled = cfg.enabled and not testMode

	local sc = CreateFrame("AuraContainer", "Runeglow_SlotContainer", UIParent, "CustomAuraContainerTemplate")
	if not (sc and sc.SetUnit and sc.AddAuraSlot and sc.SetAuraSlotEnabled) then
		return false
	end
	slotContainer = sc
	sc:SetFrameStrata("MEDIUM")
	sc:SetSize(1, 1)
	sc:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	if sc.SetEditModePreviewEnabled then
		sc:SetEditModePreviewEnabled(false)
	end
	sc:SetUnit("player")

	for _, known in ipairs(KNOWN) do
		local entry = entryByKey[known.key]
		local idSet = entry and entry.spellIDSet or CollectSpellIDsForKnown(known)
		local filter = known.filter or "HELPFUL"
		local slotFrame = sc:AddAuraSlot(known.key, filter, {
			candidateFilters = { includeSpellIDs = idSet },
			sortMethod = AuraContainerSortMethod.Default,
			sortDirection = AuraContainerSortDirection.Normal,
			initializeFrame = MakeSlotInitializer(known, alertAnchors[known.key]),
		})
		slotFrames[known.key] = slotFrame
		local activeInSlot = liveEnabled and entry ~= nil and InAlert(entry) and CanUseSecureContainer(entry, true)
		sc:SetAuraSlotEnabled(known.key, activeInSlot)
	end
	sc:SetEnabled(liveEnabled)
	sc:Show()

	local rc = CreateFrame("AuraContainer", "Runeglow_RowContainer", UIParent, "CustomAuraContainerTemplate")
	if not (rc and rc.SetUnit and rc.AddAuraGroup and rc.SetAuraGroupEnabled) then
		return false
	end
	rowContainer = rc
	rc:SetFrameStrata("MEDIUM")
	rc:SetScale(cfg.scale)
	rc:SetPoint("TOPLEFT", rowAnchor, "TOPLEFT", 0, 0)
	if rc.SetEditModePreviewEnabled then
		rc:SetEditModePreviewEnabled(false)
	end
	rc:SetUnit("player")

	local rowHelpfulIDs = BuildRowSpellIDSet("HELPFUL", true)
	lastHasRowHelpful = next(rowHelpfulIDs) ~= nil
	rc:AddAuraGroup("row", "HELPFUL", {
		candidateFilters = { includeSpellIDs = rowHelpfulIDs },
		sortMethod = AuraContainerSortMethod.Default,
		sortDirection = AuraContainerSortDirection.Normal,
		layout = {
			elementSpacing = GAP,
			elementWidth = cfg.iconSize,
			elementHeight = cfg.iconSize,
		},
		initializeFrame = InitRowButton,
	})
	rc:SetAuraGroupEnabled("row", liveEnabled and lastHasRowHelpful)

	local rowHarmfulIDs = BuildRowSpellIDSet("HARMFUL", true)
	lastHasRowHarmful = next(rowHarmfulIDs) ~= nil
	rc:AddAuraGroup("rowHarmful", "HARMFUL", {
		candidateFilters = { includeSpellIDs = rowHarmfulIDs },
		sortMethod = AuraContainerSortMethod.Default,
		sortDirection = AuraContainerSortDirection.Normal,
		layout = {
			elementSpacing = GAP,
			elementWidth = cfg.iconSize,
			elementHeight = cfg.iconSize,
		},
		initializeFrame = InitRowButton,
	})
	rc:SetAuraGroupEnabled("rowHarmful", liveEnabled and lastHasRowHarmful)

	rc:SetEnabled(liveEnabled and (lastHasRowHelpful or lastHasRowHarmful))
	rc:Show()

	return true
end

local function InitSecureContainers()
	local ok, created = pcall(BuildSecureContainers)
	if ok and created then
		useSecureContainer = true
		return
	end
	useSecureContainer = false
	if slotContainer then
		pcall(slotContainer.SetEnabled, slotContainer, false)
		slotContainer = nil
	end
	if rowContainer then
		pcall(rowContainer.SetEnabled, rowContainer, false)
		rowContainer = nil
	end
	if not ok then
		RG.ReportError("CustomAuraContainer", created)
	end
end

-- Toggles container live visibility (safe via inbound secure delegates).
local function SetContainersEnabled(enabled)
	if not useSecureContainer then
		return
	end
	pcall(slotContainer.SetEnabled, slotContainer, enabled)
	pcall(rowContainer.SetEnabled, rowContainer, enabled and (lastHasRowHelpful or lastHasRowHarmful))
end

-- Applies settings, filters, sizes and fonts to the secure containers and their
-- AuraButton frames. Defers if auras are restricted (DenyTaintedAccessWhenAurasAreSecret).
local function ApplySecureContainers()
	if not useSecureContainer then
		return
	end
	local cfg = RG.db
	local liveEnabled = cfg.enabled and not testMode
	if RG.AurasRestricted() then
		pendingApply = true
		SetContainersEnabled(liveEnabled)
		return
	end
	pendingApply = false

	-- Configure each built-in slot.
	for _, known in ipairs(KNOWN) do
		local entry = entryByKey[known.key]
		local idSet = entry and entry.spellIDSet or {}
		local activeInSlot = liveEnabled and entry ~= nil and InAlert(entry) and entry.handledByContainer
		slotContainer:SetAuraSlotCandidateFilters(known.key, { includeSpellIDs = idSet })
		slotContainer:SetAuraSlotEnabled(known.key, activeInSlot)

		local frame = slotFrames[known.key]
		if frame then
			frame:SetSize(cfg.alertSize, cfg.alertSize)
			frame:SetScale(cfg.scale)
		end
		local visual = slotVisuals[known.key]
		if visual then
			StyleAlertVisual(visual, cfg.alertSize, cfg.showNames, cfg.highContrast)
		end
	end
	slotContainer:SetEnabled(liveEnabled)

	-- Configure the shared row groups with every tracked non-slot aura handled by CustomAuraContainer.
	local rowHelpfulIDs = BuildRowSpellIDSet("HELPFUL")
	local rowHarmfulIDs = BuildRowSpellIDSet("HARMFUL")
	lastHasRowHelpful = next(rowHelpfulIDs) ~= nil
	lastHasRowHarmful = next(rowHarmfulIDs) ~= nil

	rowContainer:SetScale(cfg.scale)
	rowContainer:ClearAllPoints()
	rowContainer:SetPoint("TOPLEFT", rowAnchor, "TOPLEFT", 0, 0)
	ConfigureRowGroup(rowContainer, "row", rowHelpfulIDs, lastHasRowHelpful, liveEnabled, cfg)
	ConfigureRowGroup(rowContainer, "rowHarmful", rowHarmfulIDs, lastHasRowHarmful, liveEnabled, cfg)
	rowContainer:SetEnabled(liveEnabled and (lastHasRowHelpful or lastHasRowHarmful))
end

--------------------------------------------------------------------------------
-- Anchor frames (movement, preview visuals & non-container fallback)
--------------------------------------------------------------------------------

local function CreateFallbackRowIcon()
	local icon = CreateFrame("Frame", nil, rowAnchor)
	icon.visual = BuildRowVisual(icon)
	return icon
end

-- Icon frames are reused; WoW cannot free frames.
local function GetFallbackRowIcon(index)
	local icon = rowAnchor.icons[index]
	if not icon then
		icon = CreateFallbackRowIcon()
		rowAnchor.icons[index] = icon
	end
	return icon
end

-- belowSecureRow puts the icons on a second line under the secure row group,
-- whose icons start at the same TOPLEFT and cannot be counted while secret.
local function LayoutFallbackRow(shown, belowSecureRow)
	local cfg = RG.db
	local now = GetTime()
	local y = belowSecureRow and -(cfg.iconSize + GAP) or 0
	for index, entry in ipairs(shown) do
		local icon = GetFallbackRowIcon(index)
		icon:SetSize(cfg.iconSize, cfg.iconSize)
		StyleRowVisual(icon.visual, cfg.fontSize, cfg.highContrast)
		icon:ClearAllPoints()
		icon:SetPoint("TOPLEFT", rowAnchor, "TOPLEFT", (index - 1) * (cfg.iconSize + GAP), y)
		icon.visual.icon:SetTexture(entry.icon or entry.fallbackIcon)
		icon.visual.count:SetText(entry.applications and tostring(entry.applications) or "")
		icon.entry = entry
		SetTimer(icon.visual, entry.expiration, now)
		icon:Show()
	end
	for index = #shown + 1, #rowAnchor.icons do
		rowAnchor.icons[index].entry = nil
		rowAnchor.icons[index]:Hide()
	end

	local slots = math.max(#shown, 1)
	-- Height stays one icon: the anchor is centred, so growing it would move the secure row.
	rowAnchor:SetSize(slots * cfg.iconSize + (slots - 1) * GAP, cfg.iconSize)
	rowAnchor:EnableMouse(not cfg.locked and #shown > 0)
end

-- Named Runeglow_<Key> ("Runeglow_Revelation"). Always shown so anchored secure
-- slots always resolve their layout rect; visual child toggles for preview/fallback.
local function BuildAlertAnchor(known)
	local key = known.key
	local frame = CreateFrame("Frame", "Runeglow_" .. key:gsub("^%l", string.upper), UIParent)
	-- MEDIUM, with the rest of the HUD: HIGH would draw over the options
	-- window and other HIGH panels while the preview is on.
	frame:SetFrameStrata("MEDIUM")
	RG.MakeMovable(frame, function()
		return RG.db.alerts[key]
	end)

	frame.visual = BuildAlertVisual(frame, known.name)
	frame.visual:Hide()
	frame:Show()
	return frame
end

local function ApplyAlertAnchor(anchor, key)
	local cfg = RG.db
	anchor:SetSize(cfg.alertSize, cfg.alertSize)
	anchor:SetScale(cfg.scale)
	RG.RestorePoint(anchor, cfg.alerts[key].point)
	StyleAlertVisual(anchor.visual, cfg.alertSize, cfg.showNames, cfg.highContrast)
end

-- entry is nil to hide the anchor's preview/fallback visual.
local function ShowAlertVisual(anchor, entry)
	if not entry then
		anchor.entry = nil
		anchor.visual.pulse:Stop()
		anchor.visual:Hide()
		anchor:EnableMouse(false)
		return
	end
	anchor.entry = entry
	anchor.visual.icon:SetTexture(entry.icon or entry.fallbackIcon)
	anchor.visual.title:SetText(entry.name:upper())
	anchor.visual.count:SetText(entry.applications and tostring(entry.applications) or "")
	SetTimer(anchor.visual, entry.expiration, GetTime())
	anchor:EnableMouse(not RG.db.locked)
	if not anchor.visual:IsShown() then
		anchor.visual:Show()
		anchor.visual.pulse:Play()
	end
end

local function ShowAlertVisuals(byKey)
	for key, anchor in pairs(alertAnchors) do
		ShowAlertVisual(anchor, byKey[key])
	end
end

--------------------------------------------------------------------------------
-- Update & redraw
--------------------------------------------------------------------------------

-- The row's entries and the alerts' entries by key, with made-up timers.
local function PreviewEntries()
	local shown, byKey, now = {}, {}, GetTime()
	for index, entry in ipairs(entries) do
		local seconds = PREVIEW_TIMES[(index - 1) % #PREVIEW_TIMES + 1]
		local duration = seconds > 0 and seconds or 8
		local preview = {
			name = entry.name,
			fallbackIcon = entry.fallbackIcon,
			expiration = now + duration,
			previewDuration = duration,
			applications = entry.castTrack and entry.castTrack.maxStacks and math.min(3, entry.castTrack.maxStacks) or nil,
		}
		if InAlert(entry) then
			byKey[entry.key] = preview
		else
			if seconds <= 0 then
				preview.expiration = nil
				preview.previewDuration = nil
			end
			shown[#shown + 1] = preview
		end
	end
	return shown, byKey
end

local function Redraw()
	if not rowAnchor or not RG.db then
		return
	end
	if not RG.db.enabled or (not useSecureContainer and not IsAuraAPIAvailable()) then
		rowAnchor.backdrop:Hide()
		LayoutFallbackRow({})
		ShowAlertVisuals({})
		return
	end

	if testMode then
		local shown, byKey = PreviewEntries()
		-- An empty row has nothing to place, so no backdrop either.
		rowAnchor.backdrop:SetShown(#shown > 0)
		LayoutFallbackRow(shown)
		ShowAlertVisuals(byKey)
		return
	end
	rowAnchor.backdrop:Hide()

	-- Only draw entries that are NOT already managed by CustomAuraContainer.
	local shown, byKey = {}, {}
	for _, entry in ipairs(entries) do
		if not entry.handledByContainer and entry.state == "active" then
			if InAlert(entry) then
				byKey[entry.key] = entry
			else
				shown[#shown + 1] = entry
			end
		end
	end
	LayoutFallbackRow(shown, useSecureContainer and (lastHasRowHelpful or lastHasRowHarmful))
	ShowAlertVisuals(byKey)
end

function RG.Update()
	if not rowAnchor or not RG.db then
		return
	end
	if RG.db.enabled then
		-- Out of combat, learn spell IDs for Revelation / name-only extras so they
		-- promote into CustomAuraContainer automatically.
		if useSecureContainer and LearnAuraSpellIDs() then
			BuildEntries()
			ApplySecureContainers()
		end
		if IsAuraAPIAvailable() then
			local now = GetTime()
			for _, entry in ipairs(entries) do
				if not entry.handledByContainer then
					ReadEntry(entry, now)
				end
			end
		end
	end
	Redraw()
end

-- Re-applies every setting; called after any change.
function RG.Apply()
	if not rowAnchor then
		return
	end
	local cfg = RG.db
	rowAnchor:SetScale(cfg.scale)
	RG.RestorePoint(rowAnchor, cfg.point)
	for key, anchor in pairs(alertAnchors) do
		ApplyAlertAnchor(anchor, key)
	end
	BuildEntries()
	ApplySecureContainers()
	RG.Update()
end

local function OnCombatEnd()
	if not rowAnchor or not RG.db then
		return
	end
	local learned = LearnAuraSpellIDs()
	if pendingApply or learned then
		RG.Apply()
	else
		RG.Update()
	end
end

-- Tracks player-cast self-debuffs (such as Arcane Blast) during combat when
-- Blizzard_AuraContainerUtil disallows includeSpellIDs on non-NeverSecret HARMFUL player auras.
local function OnSpellCastSucceeded(unit, _, spellID)
	if unit ~= "player" or not rowAnchor or not RG.db or not RG.db.enabled then
		return
	end
	if RG.IsSecret(spellID) or type(spellID) ~= "number" then
		return
	end
	local matched = castTrackBySpellID[spellID]
	if not matched then
		return
	end
	local now = GetTime()
	local updated = false
	for _, known in ipairs(matched) do
		local entry = entryByKey[known.key]
		if entry and not entry.handledByContainer then
			local ct = known.castTrack
			if entry.lastAuraGainTime and (now - entry.lastAuraGainTime) < CAST_SYNC_GRACE then
				-- An aura read already showed this cast's stack (UNIT_AURA came first).
				entry.lastAuraGainTime = nil
			elseif entry.state == "active" and entry.expiration and entry.expiration > now then
				local stacks = (entry.applications or 1) + 1
				if ct.maxStacks and stacks > ct.maxStacks then
					stacks = ct.maxStacks
				end
				entry.applications = stacks
				if ct.refreshes then
					entry.expiration = now + ct.duration
				end
			else
				entry.state = "active"
				entry.applications = 1
				entry.expiration = now + ct.duration
				entry.icon = entry.icon or entry.fallbackIcon
			end
			entry.lastCastTime = now
			updated = true
		end
	end
	if updated then
		Redraw()
	end
end

local function OnPlayerDead()
	if not rowAnchor or not RG.db then
		return
	end
	local cleared = false
	for _, entry in ipairs(entries) do
		if entry.castTrack and entry.state == "active" then
			entry.state, entry.icon, entry.expiration, entry.applications, entry.lastCastTime, entry.lastAuraGainTime = "absent", nil, nil, nil, nil, nil
			cleared = true
		end
	end
	if cleared then
		Redraw()
	end
end

-- Redraws preview and fallback timers, and re-reads once a fallback timer runs out.
local sinceTick = 0
local function OnUpdate(_, elapsed)
	sinceTick = sinceTick + elapsed
	if sinceTick < TICK then
		return
	end
	sinceTick = 0

	local now, expired = GetTime(), false
	local function tick(frame, visual)
		local entry = frame.entry
		if entry and visual:IsShown() then
			if testMode and entry.previewDuration and entry.expiration and entry.expiration <= now then
				entry.expiration = now + entry.previewDuration
			end
			SetTimer(visual, entry.expiration, now)
			if not testMode and entry.expiration and entry.expiration <= now then
				expired = true
			end
		end
	end
	for _, icon in ipairs(rowAnchor.icons) do
		if icon:IsShown() then
			tick(icon, icon.visual)
		end
	end
	for _, anchor in pairs(alertAnchors) do
		tick(anchor, anchor.visual)
	end
	if expired then
		RG.Update()
	end
end

--------------------------------------------------------------------------------
-- Construction
--------------------------------------------------------------------------------

local function BuildRowAnchor()
	local frame = CreateFrame("Frame", "Runeglow_Row", UIParent)
	frame:SetFrameStrata("MEDIUM")
	RG.MakeMovable(frame, function()
		return RG.db
	end)

	-- Only in preview, so there is something to grab while positioning.
	frame.backdrop = frame:CreateTexture(nil, "BACKGROUND")
	frame.backdrop:SetAllPoints(frame)
	frame.backdrop:SetColorTexture(0, 0, 0, 0.45)
	frame.backdrop:Hide()

	frame.icons = {}
	frame:SetScript("OnUpdate", OnUpdate)
	frame:Show()
	return frame
end

RG.OnLogin(function()
	DiscoverKnownVariants()
	rowAnchor = BuildRowAnchor()
	rowAnchor:SetScale(RG.db.scale)
	RG.RestorePoint(rowAnchor, RG.db.point)
	for _, known in ipairs(KNOWN) do
		alertAnchors[known.key] = BuildAlertAnchor(known)
		ApplyAlertAnchor(alertAnchors[known.key], known.key)
	end
	-- Populate entries before creating secure containers so even a mid-combat
	-- reload initializes every slot and the shared row with exact filters.
	BuildEntries()
	InitSecureContainers()
	RG.RegisterEvent("UNIT_AURA", RG.Update, "player")
	RG.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", OnSpellCastSucceeded, "player")
	RG.RegisterEvent("PLAYER_DEAD", OnPlayerDead)
	RG.RegisterEvent("PLAYER_ENTERING_WORLD", RG.Update)
	RG.RegisterEvent("PLAYER_REGEN_ENABLED", OnCombatEnd)
	RG.Apply()
end)

--------------------------------------------------------------------------------
-- Preview, positions, scan, probe, status
--------------------------------------------------------------------------------

function RG.SetPreview(enabled)
	testMode = enabled == true
	if useSecureContainer then
		SetContainersEnabled(RG.db.enabled and not testMode)
		if not testMode and not RG.AurasRestricted() then
			ApplySecureContainers()
		elseif not testMode then
			pendingApply = true
		end
	end
	Redraw()
end

function RG.IsPreview()
	return testMode
end

function RG.ResetPositions()
	local point = RG.db.point
	for field, value in pairs(DEFAULTS.point) do
		point[field] = value
	end
	for key, defaultAlert in pairs(DEFAULTS.alerts) do
		local alert = RG.db.alerts[key]
		if type(alert) ~= "table" then
			alert = { separate = defaultAlert.separate, point = {} }
			RG.db.alerts[key] = alert
		end
		if type(alert.point) ~= "table" then
			alert.point = {}
		end
		for field, value in pairs(defaultAlert.point) do
			alert.point[field] = value
		end
	end
	RG.Apply()
end

function RG.GetEntries()
	return entries
end

-- Every buff on you by name (plus count of hidden secret buffs), or nil when auras are secret right now.
function RG.Scan()
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then
		return nil
	end
	local ok, list, hidden = RG.GuardedRead("Scan", RG.AuraSecret(), ReadAllBuffs)
	if not ok then
		return nil
	end
	if useSecureContainer and LearnAuraSpellIDs(list) then
		RG.Apply()
	end
	return list, hidden or 0
end

local function YesNo(value)
	return value and "yes" or "no"
end

local function SecrecyName(value)
	if value == nil then
		return "unknown"
	end
	if Enum and Enum.SecrecyLevel then
		for name, enumVal in pairs(Enum.SecrecyLevel) do
			if enumVal == value then
				return name
			end
		end
	end
	return tostring(value)
end

-- Diagnostics for one proc (built-in key/name/alias or tracked extra); Insight by default.
function RG.Probe(query)
	query = Trim(query or "")
	if query == "" then
		query = "insight"
	end

	local known = FindKnown(query)
	local targetName, targetEntry, idSet
	if known then
		targetName = known.name
		targetEntry = entryByKey[known.key]
		idSet = CollectSpellIDsForKnown(known)
	else
		for _, entry in ipairs(entries) do
			if entry.name:lower() == query:lower() then
				targetName = entry.name
				targetEntry = entry
				idSet = entry.spellIDSet
				break
			end
		end
	end
	if not targetName then
		return { ("No built-in or tracked proc called '%s'."):format(query) }
	end

	local lines = {}
	local function add(format, ...)
		lines[#lines + 1] = format:format(...)
	end

	local ids = SortedIDs(idSet)
	local idText = #ids > 0 and table.concat(ids, ", ") or "none (name-only)"
	local filter = (targetEntry and targetEntry.filter) or (known and known.filter) or "HELPFUL"
	add("Engine: %s | in combat: %s | auras restricted: %s%s",
		useSecureContainer and "CustomAuraContainer" or "fallback",
		YesNo(InCombatLockdown and InCombatLockdown()),
		YesNo(RG.AurasRestricted()),
		pendingApply and " (apply pending)" or "")
	add("%s (%s): spell IDs [%s]", targetName, filter, idText)
	if known and known.castTrack and known.castTrack.spellIDs then
		local castIDs = {}
		for _, cid in ipairs(known.castTrack.spellIDs) do
			castIDs[#castIDs + 1] = cid
		end
		table.sort(castIDs)
		add("Cast spell IDs: [%s] | duration: %ds (%s) | max stacks: %d",
			table.concat(castIDs, ", "),
			known.castTrack.duration,
			known.castTrack.refreshes and "refreshing" or "non-refreshing",
			known.castTrack.maxStacks or 1)
	end

	local firstID = ids[1] or (known and known.predicateID)
	add("C_Secrets: base secrecy %s, secret right now: %s",
		SecrecyName(RG.SpellAuraSecrecy(firstID or targetName)),
		tostring(RG.AuraSecret(firstID or targetName)))

	if not targetEntry then
		if known and not RG.IsApplicableToPlayer(known) then
			add("Tracking: inactive (class: %s)", known.class)
		else
			add("Tracking: disabled")
		end
	elseif targetEntry.handledByContainer then
		local inSlot = InAlert(targetEntry)
		local rowGroup = filter == "HARMFUL" and "rowHarmful" or "row"
		local mode = inSlot and "standalone icon (secure slot)" or "shared row (secure group)"
		local active = inSlot
			and (slotContainer and slotContainer:IsAuraSlotEnabled(targetEntry.key))
			or (not inSlot and rowContainer and rowContainer:IsAuraGroupEnabled(rowGroup))
		add("Tracking: %s | enabled: %s | test preview: %s", mode, YesNo(active), YesNo(testMode))
	elseif targetEntry.castTrack then
		local stackText = targetEntry.applications and (" x" .. targetEntry.applications) or ""
		local remText = (targetEntry.expiration and targetEntry.expiration > GetTime())
			and (" (" .. FormatRemaining(targetEntry.expiration - GetTime()) .. "s)") or ""
		add("Tracking: cast-tracked + aura sync (HARMFUL debuff; CustomAuraContainer requires NeverSecret) | state: %s%s%s | readable: %s",
			targetEntry.state, stackText, remText, YesNo(targetEntry.readable))
	else
		local reason
		if not targetEntry.hasSpellIDs then
			reason = "unresolved name-only"
		elseif filter == "HARMFUL" and useSecureContainer then
			reason = "HARMFUL debuff not NeverSecret"
		else
			reason = "no CustomAuraContainer"
		end
		add("Tracking: fallback (%s) | state: %s | readable: %s",
			reason, targetEntry.state, YesNo(targetEntry.readable))
	end

	return lines
end

function RG.StatusLine()
	if not useSecureContainer and not IsAuraAPIAvailable() then
		return "Neither CustomAuraContainerTemplate nor C_UnitAuras is available on this client."
	end
	local header = useSecureContainer and "secure container" or "fallback"
	if pendingApply then
		header = header .. ", apply pending"
	end
	local parts = {}
	for _, entry in ipairs(entries) do
		if entry.handledByContainer then
			parts[#parts + 1] = ("%s (%s)"):format(entry.name, InAlert(entry) and "slot" or "row")
		elseif entry.castTrack then
			local detail = entry.state == "active"
				and ("active" .. (entry.applications and (" x" .. entry.applications) or ""))
				or "idle"
			parts[#parts + 1] = ("%s (cast-tracked, %s)"):format(entry.name, detail)
		else
			parts[#parts + 1] = ("%s %s%s"):format(entry.name, entry.state,
				entry.hasSpellIDs and "" or " (name-only)")
		end
	end
	return ("[%s] %s"):format(header, #parts > 0 and table.concat(parts, ", ") or "nothing tracked")
end
