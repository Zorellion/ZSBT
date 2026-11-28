-- Classes/Era/Mage.lua — Mage attribution stub for the Forever client
-- (Camelot, project 18). Loaded ONLY on Forever via the ClassDB gate —
-- mod.client = "era" makes this file inert on Retail.
--
-- STUB: closes the school gates only — book-derived ∪ wand ∪ physical
-- whitelist, pet element schools, wand ranged family. No dots/channels/
-- exclude declared: unverified era mechanics stay generic rather than
-- misnamed (verify from a Camelot log before declaring).

local ADDON_NAME, ZSBT = ...
if not ZSBT or not ZSBT.ClassDB then return end

local mod = {}
mod.client = "era"

mod.bookScopedKnowledge = true

-- Wand Shoot is the mage's ranged auto — same contract as the priest:
-- sid declared so PreferRangedLine + _wandSchool can gate off-element
-- wounds; 5019 is the unranked action id from the live book.
mod.ranged = { "Shoot" }
mod.rangedIds = { 5019 }

-- book-derived ∪ wand element ∪ physical — see Era/Warlock.lua.
function mod.schoolAllowed(schoolMask, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(schoolMask)) then
		return nil
	end
	local allowed = ZSBT.ClassDB.BookAndWandSchoolMask()
	if allowed == nil then return nil end
	return bit.band(schoolMask, allowed) ~= 0
end

-- Water Elemental: frost bolt kit + melee; fire/holy/shadow on a
-- pet-routed hit is provably foreign.
local PET_SCHOOLS = { [1] = true, [16] = true }

function mod.petSchoolAllowed(school, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(school)) then
		return nil
	end
	return PET_SCHOOLS[school] == true
end

mod.toggles = {
	namePetMelee = true,
}

ZSBT.ClassDB.Register("MAGE", mod)
return mod
