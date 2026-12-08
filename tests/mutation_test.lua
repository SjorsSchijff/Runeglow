-- Automated in-memory mutation testing for Runeglow spell IDs & tracking contracts.
-- Mutates Runeglow.lua in memory (never writes to disk) and verifies that
-- tests/test_runeglow.lua achieves a 100% mutation kill rate.

package.path = "./?.lua;./tests/?.lua;" .. package.path

local Mock = require("wow_mock")
local Suite = require("test_runeglow")

local source = Mock.ReadFile("Runeglow.lua")

-- Locate the RG.KNOWN = { ... } table so mutations target the real definitions.
local knownStart = source:find("RG%.KNOWN%s*=%s*{")
local knownEnd = source:find("\nlocal KNOWN = RG%.KNOWN", knownStart)
assert(knownStart and knownEnd, "Failed to locate RG.KNOWN block in Runeglow.lua")

local knownBlock = source:sub(knownStart, knownEnd)

local function SpliceKnown(newBlock)
	return source:sub(1, knownStart - 1) .. newBlock .. source:sub(knownEnd + 1)
end

local function ReplaceRange(str, s, e, replacement)
	return str:sub(1, s - 1) .. replacement .. str:sub(e + 1)
end

local mutants = {}
local function AddMutant(name, mutatedSource)
	assert(mutatedSource ~= source, "No-op mutant generated: " .. name)
	mutants[#mutants + 1] = { name = name, source = mutatedSource }
end

-- 1. Auto-discover every `spellID = <N>` and `predicateID = <N>` inside RG.KNOWN
for _, field in ipairs({ "spellID", "predicateID" }) do
	local pos = 1
	while true do
		local s, e, digits = knownBlock:find(field .. "%s*=%s*(%d+)", pos)
		if not s then
			break
		end
		local num = tonumber(digits)
		local numStart, numEnd = knownBlock:find(digits, s, true)
		AddMutant(("%s=%d -> %d (+1)"):format(field, num, num + 1),
			SpliceKnown(ReplaceRange(knownBlock, numStart, numEnd, tostring(num + 1))))
		AddMutant(("%s=%d -> %d (-1)"):format(field, num, num - 1),
			SpliceKnown(ReplaceRange(knownBlock, numStart, numEnd, tostring(num - 1))))
		AddMutant(("%s=%d -> nil"):format(field, num),
			SpliceKnown(ReplaceRange(knownBlock, numStart, numEnd, "nil")))
		pos = e + 1
	end
end

-- 2. Auto-discover every spell ID inside `seedSpellIDs = { ... }` and `spellIDs = { ... }`
for _, listField in ipairs({ "seedSpellIDs", "spellIDs" }) do
	local pos = 1
	while true do
		local s, e, body = knownBlock:find(listField .. "%s*=%s*(%b{})", pos)
		if not s then
			break
		end
		local bodyStart = knownBlock:find("{", s, true)
		local innerPos = 1
		while true do
			local ms, me, lineLead, digits = body:find("(\n%s*)(%d+)%s*,", innerPos)
			if not ms then
				break
			end
			local num = tonumber(digits)
			local absNumStart = bodyStart + ms - 1 + #lineLead
			local absNumEnd = absNumStart + #digits - 1
			AddMutant(("%s[%d] -> %d (+1)"):format(listField, num, num + 1),
				SpliceKnown(ReplaceRange(knownBlock, absNumStart, absNumEnd, tostring(num + 1))))
			AddMutant(("%s[%d] -> %d (-1)"):format(listField, num, num - 1),
				SpliceKnown(ReplaceRange(knownBlock, absNumStart, absNumEnd, tostring(num - 1))))
			-- Deletion mutant: remove this spell ID entry completely
			local lineEnd = body:find("\n", me + 1, true) or #body
			local absLineStart = bodyStart + ms - 1
			local absLineEnd = bodyStart + lineEnd - 2
			AddMutant(("%s[%d] deleted"):format(listField, num),
				SpliceKnown(ReplaceRange(knownBlock, absLineStart, absLineEnd, "")))
			innerPos = me + 1
		end
		pos = e + 1
	end
end

-- 3. Targeted semantic & regression mutants
local function AddLiteralSwap(name, target, replacement)
	local s, e = knownBlock:find(target, 1, true)
	assert(s, "Semantic mutant target not found in RG.KNOWN: " .. name)
	AddMutant(name, SpliceKnown(ReplaceRange(knownBlock, s, e, replacement)))
end

-- Hidden driver swaps
AddLiteralSwap("Revelation Mage 1248808 -> hidden driver 1248806", "1248808,", "1248806,")
AddLiteralSwap("Revelation resurrect discoverVariants = true", 'key = "revelation",', 'key = "revelation", discoverVariants = true,')
AddLiteralSwap("Insight 1299796 -> hidden driver 1248758", "spellID = 1299796,", "spellID = 1248758,")
AddLiteralSwap("Recovery 1248759 -> hidden driver 1248761", "spellID = 1248759,", "spellID = 1248761,")
AddLiteralSwap("Eternal Power 1249119 -> hidden driver 1249118", "spellID = 1249119,", "spellID = 1249118,")

-- Wrong-class / wrong-version Clearcasting swaps
AddLiteralSwap("Clearcasting 12536 -> Shaman 16246", "spellID = 12536,", "spellID = 16246,")
AddLiteralSwap("Clearcasting 12536 -> Druid 16870", "spellID = 12536,", "spellID = 16870,")
AddLiteralSwap("Clearcasting 12536 -> talent 11213", "spellID = 12536,", "spellID = 11213,")
AddLiteralSwap("Clearcasting 12536 -> Wit's End 1300140", "spellID = 12536,", "spellID = 1300140,")

-- Legacy / wrong-version Arcane Blast swaps & behavioral mutants
AddLiteralSwap("Arcane Blast 400573 -> TBC 36032", "spellID = 400573,", "spellID = 36032,")
AddLiteralSwap("Arcane Blast 400573 -> legacy 8s 400586", "spellID = 400573,", "spellID = 400586,")
AddLiteralSwap("Arcane Blast 400573 -> legacy 8s 1300176", "spellID = 400573,", "spellID = 1300176,")
AddLiteralSwap("Arcane Blast filter HARMFUL -> HELPFUL", 'filter = "HARMFUL",', 'filter = "HELPFUL",')
AddLiteralSwap("Arcane Blast refreshes false -> true", "refreshes = false,", "refreshes = true,")
AddLiteralSwap("Arcane Blast duration 18 -> 8", "duration = 18,", "duration = 8,")
AddLiteralSwap("Arcane Blast maxStacks 4 -> 3", "maxStacks = 4,", "maxStacks = 3,")
AddLiteralSwap("Arcane Blast showSingleStack true -> false", "showSingleStack = true,", "showSingleStack = false,")
AddLiteralSwap("Clearcasting drop class = MAGE", 'spellID = 12536,\n\t\tclass = "MAGE",', "spellID = 12536,")
AddLiteralSwap("Arcane Blast drop class = MAGE", 'filter = "HARMFUL",\n\t\tclass = "MAGE",', 'filter = "HARMFUL",')

-- Guard against silent regex regressions
assert(#mutants >= 70, ("Expected >= 70 mutants, only generated %d"):format(#mutants))

-- Baseline must pass on unmutated Runeglow.lua
local baseOk, baseErr = pcall(Suite.RunSuite, source)
if not baseOk then
	io.stderr:write("BASELINE FAILED: " .. tostring(baseErr) .. "\n")
	os.exit(1)
end

-- Execute every mutant and require 100% kill rate
local killed = 0
local survivors = {}
for _, mutant in ipairs(mutants) do
	local ok = pcall(Suite.RunSuite, mutant.source)
	if ok then
		survivors[#survivors + 1] = mutant.name
	else
		killed = killed + 1
	end
end

local rate = (killed / #mutants) * 100
print(("Mutation testing: %d / %d mutants killed (%.1f%% kill rate)."):format(killed, #mutants, rate))
if #survivors > 0 then
	io.stderr:write("SURVIVING MUTANTS (regression gap!):\n")
	for _, name in ipairs(survivors) do
		io.stderr:write("  - " .. name .. "\n")
	end
	os.exit(1)
end
