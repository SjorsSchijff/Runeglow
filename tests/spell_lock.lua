-- Independent golden spell-ID lock manifest for WoW Forever build 1.60.1.71309.
-- Verified directly against the live 1.60.1.71309 DB2 tables (SpellName, Spell,
-- SpellMisc, SpellEffect, SpellAuraOptions, SpellDuration, SpellClassOptions).
--
-- NEVER derive values here from Runeglow.lua; this file is the independent
-- source of truth enforced by both contract tests and mutation tests.

return {
	revelation = {
		name = "Revelation",
		filter = "HELPFUL",
		predicateID = 1323392,
		allowDiscoverVariants = false,
		auraIDs = {
			1248808, -- Mage
			1323377, -- Priest
			1323392, -- Warlock
			1323400, -- Druid
			1323410, -- Hunter
			1323418, -- Shaman
			1323419, -- Paladin
		},
		forbiddenIDs = {
			1248806, -- Hidden enchant proc driver next to Mage's 1248808
		},
	},
	insight = {
		name = "Insight",
		filter = "HELPFUL",
		auraIDs = { 1299796 },
		forbiddenIDs = {
			1248758, -- Hidden enchant proc driver
			18820, -- Unrelated classic spell
		},
	},
	recovery = {
		name = "Recovery",
		filter = "HELPFUL",
		off = true,
		auraIDs = { 1248759 },
		forbiddenIDs = {
			1248761, -- Hidden enchant proc driver
		},
	},
	holyStrength = {
		name = "Holy Strength",
		filter = "HELPFUL",
		auraIDs = { 20007 },
		forbiddenIDs = {
			458112, -- Crusader driver
		},
	},
	moltenHeart = {
		name = "Molten Fury",
		filter = "HELPFUL",
		auraIDs = { 1249113 },
		forbiddenIDs = {},
	},
	frozenHeart = {
		name = "Chthonic Power",
		filter = "HELPFUL",
		auraIDs = { 1249110 },
		forbiddenIDs = {},
	},
	dormantHeart = {
		name = "Eternal Power",
		filter = "HELPFUL",
		auraIDs = { 1249119 },
		forbiddenIDs = {
			1249118, -- Hidden equip proc driver
		},
	},
	clearcasting = {
		name = "Clearcasting",
		filter = "HELPFUL",
		class = "MAGE",
		auraIDs = { 12536 },
		forbiddenIDs = {
			11213, -- Arcane Concentration passive talent
			16246, -- Shaman Elemental Focus Clearcasting
			16870, -- Druid Omen of Clarity Clearcasting
			457342, -- Rogue T1 Clearcasting
			467735, -- Rogue T2 Clearcasting
			1300140, -- Wit's End melee proc
		},
	},
	arcaneBlast = {
		name = "Arcane Blast",
		filter = "HARMFUL",
		class = "MAGE",
		showSingleStack = true,
		auraIDs = { 400573 },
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
		forbiddenIDs = {
			36032, -- TBC/WotLK debuff ID (missing in Forever 1.60.1)
			400586, -- Legacy 8s SoD buff
			1300176, -- Legacy 8s variant
			1300177, -- Legacy 8s variant
			1214029, -- NPC knockback spell
			42896, -- Old Rank 3 spell
		},
	},
}
