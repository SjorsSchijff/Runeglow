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
