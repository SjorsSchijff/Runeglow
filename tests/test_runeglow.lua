-- Contract & behavioral test suite for Runeglow.
-- Can be run directly (`luajit tests/test_runeglow.lua` or `lua tests/test_runeglow.lua`)
-- or required by `tests/mutation_test.lua` with an in-memory Runeglow.lua override.

package.path = "./?.lua;./tests/?.lua;" .. package.path

local Mock = require("wow_mock")
local LOCK = require("spell_lock")

local function SetFromList(list)
	local set = {}
	for _, v in ipairs(list or {}) do
		set[v] = true
	end
	return set
end

local function AssertSetEqual(actualSet, expectedList, label)
	local expectedSet = SetFromList(expectedList)
	for id in pairs(expectedSet) do
		assert(actualSet[id] == true, ("%s: missing required spell ID %s"):format(label, tostring(id)))
	end
	for id, enabled in pairs(actualSet) do
		if enabled then
			assert(expectedSet[id] == true, ("%s: unexpected extra spell ID %s"):format(label, tostring(id)))
		end
	end
end

local function RunSuite(runeglowSource)
	local overrides = runeglowSource and { runeglow = runeglowSource } or nil
	local passed = 0

	local function test(name, fn)
		local ok, err = pcall(fn)
		if not ok then
			error(("FAIL [%s]: %s"):format(name, tostring(err)), 0)
		end
		passed = passed + 1
	end

	-- 1. Independent Spell-ID Lock contract against RG.KNOWN
	test("spell_id_lock_exact_match", function()
		local env = Mock.NewEnv({ playerClass = "MAGE" })
		local RG = Mock.LoadAddon(env, overrides)

		local seenKeys = {}
		for _, known in ipairs(RG.KNOWN) do
			local spec = LOCK[known.key]
			assert(spec ~= nil, "Unlocked RG.KNOWN entry: " .. tostring(known.key))
			assert(not seenKeys[known.key], "Duplicate RG.KNOWN key: " .. tostring(known.key))
			seenKeys[known.key] = true

			assert(known.name == spec.name, known.key .. ": name mismatch")
			assert((known.filter or "HELPFUL") == spec.filter, known.key .. ": filter mismatch")
			assert(known.class == spec.class, known.key .. ": class mismatch")
			assert((known.off == true) == (spec.off == true), known.key .. ": off default mismatch")
			assert((known.showSingleStack == true) == (spec.showSingleStack == true), known.key .. ": showSingleStack mismatch")

			if spec.predicateID ~= nil then
				assert(known.predicateID == spec.predicateID, known.key .. ": predicateID mismatch")
			end
			if spec.allowDiscoverVariants == false then
				assert(not known.discoverVariants, known.key .. ": discoverVariants must stay disabled")
			end

			local auraSet = {}
			if known.spellID then
				auraSet[known.spellID] = true
			end
			if known.seedSpellIDs then
				for _, id in ipairs(known.seedSpellIDs) do
					assert(not auraSet[id], known.key .. ": duplicate aura ID " .. tostring(id))
					auraSet[id] = true
				end
			end
			AssertSetEqual(auraSet, spec.auraIDs, known.key .. " auraIDs")

			for _, forbidden in ipairs(spec.forbiddenIDs) do
				assert(not auraSet[forbidden], ("%s: forbidden ID %d present in auraIDs"):format(known.key, forbidden))
			end

			if spec.castTrack then
				assert(type(known.castTrack) == "table", known.key .. ": missing castTrack")
				assert(known.castTrack.duration == spec.castTrack.duration, known.key .. ": castTrack.duration mismatch")
				assert(known.castTrack.maxStacks == spec.castTrack.maxStacks, known.key .. ": castTrack.maxStacks mismatch")
				assert((known.castTrack.refreshes == true) == spec.castTrack.refreshes, known.key .. ": castTrack.refreshes mismatch")
				local castSet = {}
				for _, cid in ipairs(known.castTrack.spellIDs or {}) do
					assert(not castSet[cid], known.key .. ": duplicate cast spell ID " .. tostring(cid))
					castSet[cid] = true
					assert(not auraSet[cid], known.key .. ": cast spell ID leaked into auraIDs: " .. tostring(cid))
				end
				AssertSetEqual(castSet, spec.castTrack.spellIDs, known.key .. " castTrack.spellIDs")
				for _, forbidden in ipairs(spec.forbiddenIDs) do
					assert(not castSet[forbidden], ("%s: forbidden ID %d present in castTrack"):format(known.key, forbidden))
				end
			else
				assert(known.castTrack == nil, known.key .. ": unexpected castTrack")
			end
		end

		for key in pairs(LOCK) do
			assert(seenKeys[key], "Missing locked RG.KNOWN entry: " .. key)
		end
	end)

	-- 2. End-to-end wiring into CustomAuraContainer slots & Revelation driver safety
	test("secure_container_wiring_and_revelation_driver_exclusion", function()
		local env = Mock.NewEnv({
			playerClass = "MAGE",
			spellInfo = {
				-- Poison adjacent ID 1248806 with identical name & icon to verify
				-- DiscoverKnownVariants does not sweep the hidden Revelation driver.
				[1248808] = { name = "Revelation", spellID = 1248808, iconID = 135934 },
				[1248806] = { name = "Revelation", spellID = 1248806, iconID = 135934 },
			},
		})
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")

		local sc = env._namedFrames.Runeglow_SlotContainer
		assert(sc ~= nil, "Runeglow_SlotContainer not created")
		assert(sc:IsEnabled(), "Slot container should be enabled")

		-- Every HELPFUL active entry must wire its exact locked IDs into CustomAuraContainer
		for key, spec in pairs(LOCK) do
			local slot = sc.slots[key]
			assert(slot ~= nil, "Missing AuraSlot for " .. key)
			assert(slot.filterString == spec.filter, key .. ": slot filterString mismatch")

			if spec.filter == "HELPFUL" and not spec.off then
				assert(slot.enabled == true, key .. ": HELPFUL slot should be enabled")
				local inc = slot.candidateFilters.includeSpellIDs
				AssertSetEqual(inc, spec.auraIDs, "slot:" .. key)
				for _, forbidden in ipairs(spec.forbiddenIDs) do
					assert(not inc[forbidden], ("slot:%s must not include forbidden ID %d"):format(key, forbidden))
				end
				-- Verify the Blizzard container rules actually admit every locked buff ID on player
				for _, id in ipairs(spec.auraIDs) do
					assert(sc:WouldAdmitAura(slot, { spellId = id, isHarmful = false }),
						("slot:%s would not admit buff spell ID %d"):format(key, id))
				end
			elseif key == "arcaneBlast" then
				-- Non-NeverSecret HARMFUL debuff must NOT rely on secure slot
				assert(slot.enabled == false, "arcaneBlast secure slot must stay disabled when not NeverSecret")
			end
		end

		-- Clearcasting must be admitted in combat too (HELPFUL on player)
		env._setCombat(true)
		assert(sc:WouldAdmitAura(sc.slots.clearcasting, { spellId = 12536, isHarmful = false }),
			"Clearcasting 12536 must be admitted by CustomAuraContainer in combat")
		-- Non-Mage Clearcasting IDs must be rejected
		assert(not sc:WouldAdmitAura(sc.slots.clearcasting, { spellId = 16246, isHarmful = false }),
			"Shaman Clearcasting 16246 must not be admitted")

		-- FindKnown / Probe must recognize all 7 Revelation IDs, Clearcasting 12536, and Arcane Blast aura & cast IDs
		for _, id in ipairs(LOCK.revelation.auraIDs) do
			local lines = RG.Probe(tostring(id))
			assert(lines[2] and lines[2]:find("Revelation", 1, true), "Probe failed for Revelation ID " .. id)
		end
		local ccProbe = table.concat(RG.Probe("12536"), "\n")
		assert(ccProbe:find("Clearcasting", 1, true) and ccProbe:find("12536", 1, true), "Probe failed for Clearcasting 12536")
		local abProbe = table.concat(RG.Probe("400573"), "\n")
		assert(abProbe:find("Arcane Blast", 1, true) and abProbe:find("400573", 1, true) and abProbe:find("HARMFUL", 1, true),
			"Probe failed for Arcane Blast 400573")
		for _, cid in ipairs(LOCK.arcaneBlast.castTrack.spellIDs) do
			local lines = RG.Probe(tostring(cid))
			assert(lines[2] and lines[2]:find("Arcane Blast", 1, true), "Probe failed for Arcane Blast cast ID " .. cid)
		end
	end)

	-- 3. Shared row wiring when separate = false for Clearcasting & Revelation
	test("shared_row_receives_locked_spell_ids", function()
		local env = Mock.NewEnv({ playerClass = "MAGE" })
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")

		RG.db.alerts.clearcasting.separate = false
		RG.db.alerts.insight.separate = false
		RG.Apply()

		local rc = env._namedFrames.Runeglow_RowContainer
		assert(rc ~= nil and rc:IsEnabled(), "RowContainer should be enabled")
		local inc = rc.groups.row.candidateFilters.includeSpellIDs
		assert(inc[12536] == true, "Row missing Clearcasting 12536")
		assert(inc[1299796] == true, "Row missing Insight 1299796")
		assert(not inc[400573], "Row HELPFUL group must not include HARMFUL Arcane Blast 400573")
	end)

	-- 4. Arcane Blast combat cast tracking (all 5 ranks, non-refreshing 18s window, 1->4 cap, expiry, death, OOC sync)
	test("arcane_blast_combat_cast_tracking_and_ooc_reconciliation", function()
		local env = Mock.NewEnv({ playerClass = "MAGE", startTime = 100 })
		Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")

		local anchor = env._namedFrames.Runeglow_ArcaneBlast
		assert(anchor ~= nil, "Missing Runeglow_ArcaneBlast anchor frame")
		assert(not anchor.visual:IsShown(), "Arcane Blast should start hidden")

		-- Enter combat (auras become secret)
		env._setCombat(true)

		-- Cast Rank 1 (400574) at t=100 -> stack 1, expires at 118
		env._fireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 400574)
		assert(anchor.visual:IsShown(), "Arcane Blast should show on Rank 1 cast")
		assert(anchor.visual.count:GetText() == "1", "Expected stack 1, got: " .. tostring(anchor.visual.count:GetText()))
		assert(anchor.entry.expiration == 118, "Expected expiration 118, got: " .. tostring(anchor.entry.expiration))

		-- Cast Rank 2 (1239696) at t=103 -> stack 2, expiration stays 118 (non-refreshing!)
		env._setTime(103)
		env._fireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c2", 1239696)
		assert(anchor.visual.count:GetText() == "2", "Expected stack 2")
		assert(anchor.entry.expiration == 118, "Timer must NOT refresh on subsequent casts")

		-- Cast Rank 3 (1239697) at t=106 -> stack 3
		env._setTime(106)
		env._fireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c3", 1239697)
		assert(anchor.visual.count:GetText() == "3", "Expected stack 3")

		-- Cast Rank 4 (1239699) at t=109 -> stack 4
		env._setTime(109)
		env._fireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c4", 1239699)
		assert(anchor.visual.count:GetText() == "4", "Expected stack 4")

		-- Cast Rank 5 (1239700) at t=112 -> stays capped at 4, expiration still 118
		env._setTime(112)
		env._fireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c5", 1239700)
		assert(anchor.visual.count:GetText() == "4", "Stacks must cap at 4")
		assert(anchor.entry.expiration == 118, "Expiration must remain 118")

		-- Ignore casts from other units and unrelated spells
		env._fireEvent("UNIT_SPELLCAST_SUCCEEDED", "target", "c6", 1239700)
		assert(anchor.visual.count:GetText() == "4", "Target casts must be ignored")

		-- Timer expires at t=118.1 -> OnUpdate triggers RG.Update -> hides icon cleanly
		env._setTime(118.1)
		env._tick(0.2)
		assert(not anchor.visual:IsShown(), "Arcane Blast should hide after 18s expiry")

		-- Fresh cast at t=120 starts a new 18s window at stack 1
		env._setTime(120)
		env._fireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c7", 1239700)
		assert(anchor.visual:IsShown(), "Arcane Blast should reappear on fresh cast")
		assert(anchor.visual.count:GetText() == "1", "Fresh window should reset to stack 1")
		assert(anchor.entry.expiration == 138, "Fresh window should expire at t+18")

		-- Leave combat at t=122: reconcile with authoritative C_UnitAuras debuff (e.g. 2 stacks, exp 137.4)
		env._setTime(122)
		env._setCombat(false)
		env._setAuras({
			{
				name = "Arcane Blast",
				spellId = 400573,
				duration = 18,
				expirationTime = 137.4,
				applications = 2,
				icon = 135735,
				isHarmful = true,
			},
		})
		env._fireEvent("PLAYER_REGEN_ENABLED")
		assert(anchor.visual:IsShown(), "Arcane Blast should remain shown after OOC sync")
		assert(anchor.visual.count:GetText() == "2", "OOC sync should reconcile stack count to 2")
		assert(anchor.entry.expiration == 137.4, "OOC sync should reconcile exact server expiration")

		-- Death clears active Arcane Blast immediately
		env._setCombat(true)
		env._fireEvent("PLAYER_DEAD")
		assert(not anchor.visual:IsShown(), "PLAYER_DEAD must clear cast-tracked debuff")
	end)

	-- 5. Future-proofing: if Blizzard ever flags 400573 as NeverSecret, upgrade to HARMFUL CustomAuraContainer
	test("arcane_blast_upgrades_if_never_secret", function()
		local env = Mock.NewEnv({
			playerClass = "MAGE",
			secrecy = { [400573] = 0 }, -- Enum.SecrecyLevel.NeverSecret
		})
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")

		local sc = env._namedFrames.Runeglow_SlotContainer
		assert(sc.slots.arcaneBlast.enabled == true, "NeverSecret HARMFUL debuff should enable secure slot")
		assert(sc.slots.arcaneBlast.filterString == "HARMFUL", "Slot filter must be HARMFUL")
		assert(sc:WouldAdmitAura(sc.slots.arcaneBlast, { spellId = 400573, isHarmful = true }),
			"NeverSecret HARMFUL slot should admit 400573")

		-- Verify entry reports handledByContainer = true
		local found = false
		for _, e in ipairs(RG.GetEntries()) do
			if e.key == "arcaneBlast" then
				assert(e.handledByContainer == true, "Expected handledByContainer when NeverSecret")
				found = true
			end
		end
		assert(found, "arcaneBlast entry missing")
	end)

	-- 6. Class scoping: non-Mage hides Mage-only entries while preserving account-wide RuneglowDB keys
	test("class_scoping_preserves_account_wide_db", function()
		local env = Mock.NewEnv({ playerClass = "WARRIOR" })
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")

		for _, entry in ipairs(RG.GetEntries()) do
			assert(entry.key ~= "clearcasting" and entry.key ~= "arcaneBlast",
				"Mage-only entries must not be active on a Warrior")
		end
		assert(RG.db.tracked.clearcasting == true, "Account-wide DB must retain clearcasting default")
		assert(RG.db.tracked.arcaneBlast == true, "Account-wide DB must retain arcaneBlast default")

		local sc = env._namedFrames.Runeglow_SlotContainer
		assert(sc.slots.clearcasting.enabled == false, "Clearcasting slot must stay disabled on Warrior")
		assert(sc.slots.arcaneBlast.enabled == false, "Arcane Blast slot must stay disabled on Warrior")
	end)

	-- 7. Scan includes HARMFUL debuffs as well as HELPFUL buffs
	test("scan_includes_harmful_debuffs", function()
		local env = Mock.NewEnv({
			playerClass = "MAGE",
			auras = {
				{ name = "Clearcasting", spellId = 12536, duration = 15, isHarmful = false },
				{ name = "Arcane Blast", spellId = 400573, duration = 18, isHarmful = true },
			},
		})
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")

		local list, hidden = RG.Scan()
		assert(hidden == 0 and #list == 2, "Expected 2 scanned auras")
		local sawBuff, sawDebuff = false, false
		for _, item in ipairs(list) do
			if item.spellId == 12536 and not item.isHarmful then
				sawBuff = true
			elseif item.spellId == 400573 and item.isHarmful then
				sawDebuff = true
			end
		end
		assert(sawBuff and sawDebuff, "Scan must return both HELPFUL buffs and HARMFUL debuffs")
	end)

	-- 8. A "Clearcasting" extra added before the built-in entry existed must not take it over
	test("legacy_extra_does_not_hijack_builtin_entry", function()
		local env = Mock.NewEnv({ playerClass = "MAGE", db = { extra = { "Clearcasting", "Arcane Blast" } } })
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")
		RG.Apply()

		local count = 0
		for _, entry in ipairs(RG.GetEntries()) do
			if entry.name == "Clearcasting" then
				count = count + 1
				assert(entry.key == "clearcasting", "Clearcasting entry lost its key to the legacy extra")
			end
			assert(entry.name ~= "Arcane Blast" or entry.key == "arcaneBlast", "Arcane Blast entry lost its key")
		end
		assert(count == 1, "Expected one Clearcasting entry, got " .. count)
		local sc = env._namedFrames.Runeglow_SlotContainer
		assert(sc.slots.clearcasting.enabled == true, "Clearcasting own icon must stay enabled")

		assert(RG.RemoveExtra("Clearcasting"), "Remove should succeed")
		for _, name in ipairs(RG.db.extra) do
			assert(name ~= "Clearcasting", "Remove must also drop the legacy Clearcasting extra")
		end
	end)

	-- 9. Other classes add their own Clearcasting as an extra, without touching the Mage entry
	test("non_mage_clearcasting_is_an_extra", function()
		local spellInfo = { [16246] = { name = "Clearcasting", spellID = 16246, iconID = 136170 } }
		local env = Mock.NewEnv({ playerClass = "SHAMAN", spellInfo = spellInfo })
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")

		local ok, key = RG.AddExtra("16246")
		assert(ok and key == nil, "Shaman Clearcasting must be added as an extra, not the Mage entry")
		local found = false
		for _, name in ipairs(RG.db.extra) do
			found = found or name == "Clearcasting"
		end
		assert(found, "Clearcasting extra missing")
		RG.Apply()
		local shown = false
		for _, entry in ipairs(RG.GetEntries()) do
			if entry.name == "Clearcasting" then
				shown = entry.key == nil and entry.spellIDSet[16246] == true
			end
		end
		assert(shown, "Shaman Clearcasting extra must be tracked with 16246")

		-- The same account on a Mage keeps the Mage slot to the locked IDs only.
		local mageEnv = Mock.NewEnv({ playerClass = "MAGE", spellInfo = spellInfo, db = RG.db })
		Mock.LoadAddon(mageEnv, overrides)
		mageEnv._fireEvent("PLAYER_LOGIN")
		local sc = mageEnv._namedFrames.Runeglow_SlotContainer
		AssertSetEqual(sc.slots.clearcasting.candidateFilters.includeSpellIDs, LOCK.clearcasting.auraIDs, "mage slot:clearcasting")
	end)

	-- 10. Fallback row icons (cast-tracked Arcane Blast) sit below the secure row, not on top of it
	test("fallback_row_does_not_overlap_secure_row", function()
		local env = Mock.NewEnv({ playerClass = "MAGE", startTime = 100 })
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")
		RG.db.alerts.clearcasting.separate = false
		RG.db.alerts.arcaneBlast.separate = false
		RG.Apply()

		env._setCombat(true)
		env._fireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 400574)
		local row = env._namedFrames.Runeglow_Row
		local icon = row.icons[1]
		assert(icon and icon:IsShown(), "Arcane Blast should show in the fallback row")
		local y = icon.points[1][5]
		assert(y < 0, "Fallback row icon must sit below the secure row, got y = " .. tostring(y))
	end)

	-- 11. Out of combat, a cast whose UNIT_AURA arrived first is not counted twice
	test("arcane_blast_ooc_cast_not_double_counted", function()
		local env = Mock.NewEnv({ playerClass = "MAGE", startTime = 100 })
		Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")
		local anchor = env._namedFrames.Runeglow_ArcaneBlast
		local function debuff(stacks, expires)
			env._setAuras({ {
				name = "Arcane Blast", spellId = 400573, duration = 18, expirationTime = expires,
				applications = stacks, icon = 135735, isHarmful = true,
			} })
		end

		-- UNIT_AURA first, then the cast event
		debuff(1, 118)
		env._fireEvent("UNIT_AURA", "player")
		env._fireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 400574)
		assert(anchor.visual.count:GetText() == "1", "Aura-first order double counted: " .. anchor.visual.count:GetText())

		-- Cast event first, then UNIT_AURA
		env._setTime(103)
		env._fireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c2", 1239696)
		assert(anchor.visual.count:GetText() == "2", "Cast-first order should count the cast")
		debuff(2, 118)
		env._fireEvent("UNIT_AURA", "player")
		assert(anchor.visual.count:GetText() == "2", "UNIT_AURA should confirm 2 stacks")

		-- Fresh cast before the aura lands: the grace window keeps it up
		env._setTime(120)
		env._setAuras({})
		env._fireEvent("UNIT_AURA", "player")
		assert(not anchor.visual:IsShown(), "Arcane Blast should be gone")
		env._fireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "c3", 400574)
		env._setTime(120.2)
		env._fireEvent("UNIT_AURA", "player")
		assert(anchor.visual:IsShown(), "Grace window should keep a just-cast Arcane Blast up")
	end)

	-- 12. A debuff extra added by an unresolved spell ID learns it is HARMFUL
	test("id_only_debuff_extra_learns_filter", function()
		local env = Mock.NewEnv({ playerClass = "MAGE" })
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")
		assert(RG.AddExtra("555"), "Add by ID should succeed")
		RG.Apply()

		env._setAuras({ { name = "Some Debuff", spellId = 555, duration = 10, expirationTime = 1010, isHarmful = true } })
		env._fireEvent("UNIT_AURA", "player")
		assert(RG.db.resolvedFilters["spell:555"] == "HARMFUL", "ID-only extra should learn HARMFUL")
		for _, entry in ipairs(RG.GetEntries()) do
			if entry.name == "spell:555" then
				assert(not entry.handledByContainer, "Debuff extra must not sit in the HELPFUL secure row")
				assert(entry.state == "active", "Debuff extra should read as active")
			end
		end
	end)

	-- 13. A name that is both a buff and a debuff keeps the first kind seen
	test("resolved_filter_does_not_flip", function()
		local env = Mock.NewEnv({
			playerClass = "MAGE",
			auras = {
				{ name = "Foo", spellId = 901, duration = 10, isHarmful = false },
				{ name = "Foo", spellId = 902, duration = 10, isHarmful = true },
			},
		})
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")
		RG.AddExtra("Foo")
		RG.Apply()
		env._fireEvent("UNIT_AURA", "player")
		env._fireEvent("UNIT_AURA", "player")
		assert(RG.db.resolvedFilters.foo == "HELPFUL", "Filter flipped to " .. tostring(RG.db.resolvedFilters.foo))
	end)

	-- 14. Options panel cleanup: no "Own icon" phrasing, unified proc display dropdowns,
	-- custom-spells note banner, and native color picker defaulting to brand violet
	test("options_panel_cleanup_banner_and_color_picker", function()
		local env = Mock.NewEnv({ playerClass = "MAGE", enableSettings = true })
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")

		local inits = env._settings.initializers
		assert(#inits > 0, "Expected Settings initializers to be registered")

		local sawBanner = false
		local sawColorSwatch = false
		local resetColorButton = nil
		for _, init in ipairs(inits) do
			local label = init.text or init.name or (init.setting and init.setting.name) or ""
			assert(not label:lower():find("own icon", 1, true), "Confusing 'Own icon' label still present: " .. label)
			assert(not label:lower():find("own buff", 1, true), "Confusing 'Own buff' label still present: " .. label)
			if init.kind == "button" then
				assert(init.addSearchTags == false, "Button initializer must set addSearchTags = false")
				if init.name == "Reset frame color" then
					resetColorButton = init
				end
			elseif init.kind == "element" and init.template == "RuneglowSettingsNoteTemplate" then
				sawBanner = true
				assert(init.data.body:find("/runeglow add", 1, true), "Note banner missing /runeglow add instruction")
				assert(init.data.body:find("/runeglow scan", 1, true), "Note banner missing /runeglow scan instruction")
				-- Exercise mixin Init
				local fakeFrame = {
					Title = { SetText = function(self, t) self.text = t end },
					Body = { SetText = function(self, t) self.text = t end },
					AccentBar = { SetColorTexture = function(self, r, g, b, a) self.colorTexture = { r, g, b, a } end },
				}
				env.RuneglowSettingsNoteMixin.Init(fakeFrame, init)
				assert(fakeFrame.Title.text == init.data.title, "Note mixin did not set Title")
				assert(fakeFrame.Body.text == init.data.body, "Note mixin did not set Body")
				assert(fakeFrame.AccentBar.colorTexture ~= nil, "Note mixin did not tint AccentBar with the frame color")
			elseif init.kind == "colorSwatch" and init.setting.variable == "RUNEGLOW_FRAME_COLOR" then
				sawColorSwatch = true
			end
		end
		assert(sawBanner, "Custom spells note banner initializer missing")
		assert(sawColorSwatch, "Native ColorSwatch initializer missing")
		assert(resetColorButton ~= nil, "Reset frame color button missing")

		-- Unified proc display dropdown maps cleanly onto tracked + alerts[key].separate
		local rev = env._settings.byVariable.RUNEGLOW_TRACK_revelation
		assert(rev ~= nil and rev.varType == "string", "Revelation should be a display mode dropdown")
		assert(rev:GetValue() == "standalone", "Default mode should be standalone")
		rev:SetValue("row")
		assert(RG.db.tracked.revelation == true and RG.db.alerts.revelation.separate == false, "Row mode failed")
		assert(rev:GetValue() == "row", "GetValue should report row")
		rev:SetValue("off")
		assert(RG.db.tracked.revelation == false, "Off mode failed")
		assert(rev:GetValue() == "off", "GetValue should report off")
		rev:SetValue("standalone")
		assert(RG.db.tracked.revelation == true and RG.db.alerts.revelation.separate == true, "Standalone mode failed")

		-- Frame color defaults to Runeglow brand violet and updates standalone & row visuals live
		local colorSetting = env._settings.byVariable.RUNEGLOW_FRAME_COLOR
		assert(colorSetting.default == "FF9E73FF", "Default color must be Runeglow brand violet FF9E73FF")
		assert(colorSetting:GetValue() == "FF9E73FF", "Initial color value must be FF9E73FF")

		colorSetting:SetValue("ffffd100")
		assert(RG.db.frameColor == "FFFFD100", "Frame color should normalize to uppercase ARGB hex")
		local anchor = env._namedFrames.Runeglow_Revelation
		local edgeColor = anchor.visual.edges[1].colorTexture
		assert(math.abs(edgeColor[1] - 1) < 0.01 and math.abs(edgeColor[2] - (0xD1 / 255)) < 0.01 and edgeColor[3] == 0,
			"Standalone icon border did not recolor")
		local titleColor = anchor.visual.title.textColor
		assert(math.abs(titleColor[1] - 1) < 0.01 and math.abs(titleColor[2] - (0xD1 / 255)) < 0.01 and titleColor[3] == 0,
			"Standalone icon title did not recolor")

		-- Row border also recolors live in preview
		RG.db.alerts.insight.separate = false
		RG.SetPreview(true)
		local row = env._namedFrames.Runeglow_Row
		local rowBorder = row.icons[1].visual.border.colorTexture
		assert(math.abs(rowBorder[1] - 1) < 0.01 and math.abs(rowBorder[2] - (0xD1 / 255)) < 0.01 and rowBorder[3] == 0,
			"Shared row icon border did not recolor")

		-- Reset frame color button restores default brand violet
		resetColorButton.onClick()
		assert(RG.db.frameColor == "FF9E73FF", "Reset button must restore brand violet")

		-- Slash command /runeglow color works with presets, hex, and reset
		RG.HandleSlash("color #40e068")
		assert(RG.db.frameColor == "FF40E068", "/runeglow color hex failed")
		RG.HandleSlash("color gold")
		assert(RG.db.frameColor == "FFFFD100", "/runeglow color preset failed")
		RG.HandleSlash("color reset")
		assert(RG.db.frameColor == "FF9E73FF", "/runeglow color reset failed")

		-- Chat output must not contain stray |n (newline) or |r (color end) escapes from literal pipes
		local before = #env._messages
		RG.HandleSlash("help")
		RG.HandleSlash("color")
		for index = before + 1, #env._messages do
			local msg = env._messages[index]
			assert(not msg:find("|n", 1, true), "Chat line has a stray |n escape: " .. msg)
			assert(not msg:find("|[^cr]"), "Chat line has a stray pipe escape: " .. msg)
		end
	end)

	-- 15. Color picker gracefully falls back to a basic color dropdown when ColorSwatch API is absent
	test("frame_color_falls_back_to_dropdown", function()
		local env = Mock.NewEnv({ playerClass = "MAGE", enableSettings = true, disableColorSwatch = true })
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")

		local foundDropdown = false
		for _, init in ipairs(env._settings.initializers) do
			if init.kind == "dropdown" and init.setting.variable == "RUNEGLOW_FRAME_COLOR" then
				foundDropdown = true
				local options = init.options()
				assert(#options >= 6, "Expected basic color presets in fallback dropdown")
				assert(options[1].value == "FF9E73FF", "First option must be default Runeglow brand violet")
				local presetCount = #options

				-- A custom hex set from chat gets its own entry so the dropdown can show it
				RG.HandleSlash("color #123456")
				options = init.options()
				assert(#options == presetCount + 1, "Custom color should add one dropdown entry")
				assert(options[#options].value == "FF123456", "Custom entry should carry the current hex")

				-- A preset adds no extra entry
				RG.HandleSlash("color gold")
				assert(#init.options() == presetCount, "Preset color should not add a custom entry")
			end
		end
		assert(foundDropdown, "Frame color should fall back to dropdown when ColorSwatch API is unavailable")
	end)

	-- 16. High-contrast icons toggle (dim scrim + thick outline + drop shadow) and gold stack counts
	test("high_contrast_icons_toggle_and_gold_stacks", function()
		local env = Mock.NewEnv({ playerClass = "MAGE", enableSettings = true })
		local RG = Mock.LoadAddon(env, overrides)
		env._fireEvent("PLAYER_LOGIN")

		assert(RG.db.highContrast == false, "High-contrast icons should be disabled by default")
		local setting = env._settings.byVariable.RUNEGLOW_HIGH_CONTRAST
		assert(setting ~= nil and setting.varType == "boolean", "Missing RUNEGLOW_HIGH_CONTRAST setting")
		assert(setting:GetValue() == false, "Setting should reflect default disabled state")

		-- Off by default: no scrim, plain outline, no shadow, but stacks are still gold
		local anchor = env._namedFrames.Runeglow_ArcaneBlast
		assert(not anchor.visual.dim:IsShown(), "Dim overlay should be hidden by default")
		assert(anchor.visual.timer.font[3] == "OUTLINE", "Timer should use OUTLINE by default")
		assert(math.abs(anchor.visual.count.textColor[2] - 0.82) < 0.01, "Stack count must be gold by default")

		-- Turning on via Options applies the scrim and thick outlines everywhere
		setting:SetValue(true)
		assert(RG.db.highContrast == true, "Options toggle should enable highContrast")

		-- Standalone anchor visual (e.g. Arcane Blast)
		assert(anchor.visual.dim ~= nil, "Standalone visual missing dim overlay")
		assert(anchor.visual.dim.layer == "ARTWORK" and anchor.visual.dim.subLevel == 1,
			"Dim overlay must sit on ARTWORK sublevel 1 above the icon")
		assert(anchor.visual.dim.allPointsTarget == anchor.visual.icon,
			"Dim overlay must be anchored strictly to the icon inside the border")
		assert(anchor.visual.dim:IsShown(), "Dim overlay should be shown when highContrast is on")
		assert(anchor.visual.timer.font[3] == "THICKOUTLINE", "Timer should use THICKOUTLINE in high-contrast mode")
		assert(anchor.visual.timer.shadowOffset[1] == 1 and anchor.visual.timer.shadowOffset[2] == -1,
			"Timer should have a (1, -1) drop shadow in high-contrast mode")
		assert(anchor.visual.count.font[3] == "THICKOUTLINE", "Stack count should use THICKOUTLINE in high-contrast mode")
		assert(math.abs(anchor.visual.count.textColor[1] - 1) < 0.01
			and math.abs(anchor.visual.count.textColor[2] - 0.82) < 0.01
			and anchor.visual.count.textColor[3] == 0, "Stack count must be gold (#FFD100)")

		-- Secure CustomAuraContainer slot (e.g. Clearcasting)
		local sc = env._namedFrames.Runeglow_SlotContainer
		local ccSlot = sc.slots.clearcasting.frame
		assert(ccSlot._durationFont.font[3] == "THICKOUTLINE", "Secure slot timer should use THICKOUTLINE")
		assert(ccSlot._countFont.font[3] == "THICKOUTLINE", "Secure slot count should use THICKOUTLINE")
		assert(math.abs(ccSlot._countFont.textColor[1] - 1) < 0.01
			and math.abs(ccSlot._countFont.textColor[2] - 0.82) < 0.01
			and ccSlot._countFont.textColor[3] == 0, "Secure slot stack count must be gold")

		-- Shared row visual (via preview)
		RG.db.alerts.insight.separate = false
		RG.SetPreview(true)
		local row = env._namedFrames.Runeglow_Row
		local rowVis = row.icons[1].visual
		assert(rowVis.dim:IsShown(), "Row icon dim overlay should be shown when highContrast is on")
		assert(rowVis.timer.font[3] == "THICKOUTLINE", "Row timer should use THICKOUTLINE")
		assert(math.abs(rowVis.count.textColor[1] - 1) < 0.01
			and math.abs(rowVis.count.textColor[2] - 0.82) < 0.01
			and rowVis.count.textColor[3] == 0, "Row stack count must be gold")

		-- Turning off via Options disables dim overlay and reverts font outlines/shadows across all visuals
		setting:SetValue(false)
		assert(RG.db.highContrast == false, "Options toggle should disable highContrast")
		assert(not anchor.visual.dim:IsShown(), "Standalone dim overlay should hide when off")
		assert(anchor.visual.timer.font[3] == "OUTLINE", "Standalone timer should revert to OUTLINE")
		assert(anchor.visual.timer.shadowOffset[1] == 0 and anchor.visual.timer.shadowOffset[2] == 0,
			"Standalone timer shadow should clear when off")
		assert(ccSlot._durationFont.font[3] == "OUTLINE", "Secure slot timer should revert to OUTLINE")
		assert(not rowVis.dim:IsShown(), "Row dim overlay should hide when off")
		assert(rowVis.timer.font[3] == "OUTLINE", "Row timer should revert to OUTLINE")

		-- Slash command /runeglow contrast toggles and supports explicit on/off
		RG.HandleSlash("contrast")
		assert(RG.db.highContrast == true and anchor.visual.dim:IsShown(), "/runeglow contrast should toggle on")
		RG.HandleSlash("contrast off")
		assert(RG.db.highContrast == false and not anchor.visual.dim:IsShown(), "/runeglow contrast off should turn off")
		RG.HandleSlash("contrast on")
		assert(RG.db.highContrast == true and anchor.visual.dim:IsShown(), "/runeglow contrast on should turn on")
	end)

	return passed
end

-- Run directly when invoked from CLI; return runner when required by mutation_test.lua.
local isMain = (debug and debug.getinfo(3) == nil)
if isMain then
	local count = RunSuite()
	print(("OK: %d contract & behavioral tests passed."):format(count))
end

return {
	RunSuite = RunSuite,
}
