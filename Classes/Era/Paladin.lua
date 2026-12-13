-- Classes/Era/Paladin.lua — Paladin attribution stub for the Forever
-- client (Camelot, project 18). Loaded ONLY on Forever via the ClassDB
-- gate — mod.client = "era" makes this file inert on Retail.
--
-- Closes the generic school gate (book-derived ∪ wand ∪ physical
-- whitelist) and declares Holy Wrath's cleave from the era kit. No
-- dots/exclude/pets covered: Consecration is declared as a pseudo-
-- channel from the Forever client-data diff (its periodic effect moved
-- to a 1s apply-aura tick; duration unchanged at 8s).
--
-- Known residual — the reason Forever is uncontested-scoped at all:
-- paladin Seal/Judgement hits have been observed reporting school-32
-- (shadow) instead of holy on this client. When the contested detector
-- is armed those mislabeled own-hits can trip this whitelist and be
-- suppressed — the accepted trade for foreign-wound suppression.

local ADDON_NAME, ZSBT = ...
if not ZSBT or not ZSBT.ClassDB then return end

local mod = {}
mod.client = "era"

mod.bookScopedKnowledge = true

-- Instant multi-target casts: budget seeds so each target's hit can
-- claim the name (direct lines self-limit to the real hit count).
-- Holy Wrath only wounds undead/demons — the conditional is safe:
-- a mob it can't hit simply produces no wound to claim.
mod.castBudgetNames = {
	["Holy Wrath"] = 8,
	-- Era cleave: strikes the target and up to 2 nearby enemies.
	["Hammer of the Righteous"] = 3,
}

-- Consecration is a persistent ground zone, not a burst cast — a
-- pseudo-channel record (8s, 1s holy ticks, aoe). Forever reworked it
-- (20924): a direct hit on entry plus a 1s periodic aura, duration
-- unchanged. aoe=true: standing-zone wounds claim via the off-target
-- channel phase-lock.
mod.channels = {
	{ names = { "Consecration" }, duration = 8.0, tickMin = 0.5, school = 2, interval = 1, aoe = true },
}

-- Seal riders: seals that proc per-swing holy damage on Forever
-- (wowfdb records — Righteousness procs every swing, Command is a
-- proc-chance talent). The CAST is excluded (it deals no damage
-- itself); the proc wound claims here, anchored to a melee swing
-- inside 0.35s. nameOf picks whichever damage seal is verifiably on
-- the player RIGHT NOW via engine-side aura compare — the same
-- GetAuraDataBySpellName read pickReflective proves on; dispels and
-- natural expiry can't leave a stale name armed the way a cast
-- stamp could. Only damage seals belong in this set: a non-proc
-- seal would name every holy wound near a swing.
-- Bounded residual: under an active damage seal, a Consecration tick
-- or Judgement landing inside the melee window can wear the seal's
-- name — school + anchor alone cannot separate those.
--
-- Unsealed Wrath (1.60.1): melee hits store the active seal as an
-- Echo stack (max 3); landing a hit with a DIFFERENT seal consumes
-- them and rolls the stored seal's proc once per stack — up to 3
-- same-name procs plus the active seal's own proc on that one hit.
-- burst=4 admits the whole release; the per-anchor budget still
-- caps a non-talented paladin at one proc per attack.
-- nameOf's last-seen fallback: the stored seal is consumed by the
-- releasing hit and can never aura-verify at wound time — but it is
-- necessarily the LAST damage seal the player had active (Echoes
-- only store the seal that was up while stacks built, and they live
-- 15s), so the most recent verified seal names the released wounds.
-- Releasing under an active DAMAGE seal names everything after the
-- active one — the echo procs are indistinguishable from it at
-- wound level (same bounded residual class as above).
-- Fury belongs here: on Forever it procs per-swing Holy like
-- Righteousness (plus a shield-equipped absorb rider). school-4
-- (fire) wounds near a swing are weapon-enchant class procs, not
-- seals — deliberately not in the school set.
local DAMAGE_SEALS = {
	["Seal of Righteousness"] = true,
	["Seal of Command"] = true,
	["Seal of Fury"] = true,
}

mod.procRiders = {
	{
		-- school-32 too: the documented client anomaly reports paladin
		-- seal/judgement wounds as shadow; released echoes are the same
		-- class of hit and can misreport identically.
		school = { 2, 32 }, burst = 4,
		names = { "Seal of Righteousness", "Seal of Command", "Seal of Fury" },
		nameOf = function(self, t)
			local find = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
			if type(find) ~= "function" then return nil end
			for nm in pairs(DAMAGE_SEALS) do
				local okA, a = pcall(find, "player", nm, "HELPFUL|PLAYER")
				if okA and a ~= nil then
					self._zsbtLastSealName = nm
					self._zsbtLastSealAt = t
					return nm
				end
			end
			local nm, at = self._zsbtLastSealName, self._zsbtLastSealAt
			if type(nm) == "string" and type(at) == "number"
				and (t - at) < 16 then
				return nm
			end
			return nil
		end,
	},
}

-- Reflective holy damage while the buff holds — aura must be verifiably
-- on the player when the wound lands.
mod.reflective = {
	{ names = { "Retribution Aura" }, school = 2 },
	{ names = { "Holy Shield" },      school = 2 },
}

-- Denied outright: seals/blessings/utility that never deal enemy
-- damage — same false-premise class as the warlock misnames. Judgement
-- of Righteousness/Fury and Holy Shock DO deal damage — not listed.
mod.exclude = {
	"Seal of Righteousness", "Seal of Command", "Seal of Justice",
	"Seal of Wisdom", "Seal of Light", "Seal of the Crusader",
	"Seal of Fury", "Seal of Blood",
	"Blessing of Might", "Blessing of Wisdom", "Blessing of Kings",
	"Blessing of Salvation", "Blessing of Protection", "Blessing of Light",
	"Blessing of Freedom", "Blessing of Sacrifice", "Blessing of Sanctuary",
	-- Heals are deliberately UNexcluded: exclusion kills the cast anchor
	-- the outgoing-heal path names with (dsid), and the no-damage verdict
	-- already keeps them off damage claims.
	"Divine Shield", "Divine Protection", "Divine Favor",
	"Divine Intervention", "Avenging Wrath", "Righteous Defense",
	"Retribution Aura", "Devotion Aura", "Concentration Aura",
	"Sanctity Aura", "Fire Resistance Aura", "Frost Resistance Aura",
	"Shadow Resistance Aura", "Holy Shield",
	"Hammer of Justice", "Repentance", "Turn Undead", "Turn Evil",
	"Cleanse", "Purify", "Redemption", "Sense Undead",
	"Summon Warhorse", "Summon Charger",
	"Righteous Fury",
	-- Judgement is NOT excluded: under a damage seal it deals real holy
	-- damage, and exclusion would kill the cast anchor that names it.
}

function mod.schoolAllowed(schoolMask, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(schoolMask)) then
		return nil
	end
	local allowed = ZSBT.ClassDB.BookAndWandSchoolMask()
	if allowed == nil then return nil end
	return bit.band(schoolMask, allowed) ~= 0
end

-- Own castable buffs — seals, auras, blessings, self-hands.
-- auraRules-seeded; Class-page show/hide tiles.
mod.buffs = {
	"Seal of Righteousness", "Seal of Command", "Seal of Justice",
	"Seal of Wisdom", "Seal of Light", "Seal of the Crusader",
	"Seal of Fury", "Seal of Blood",
	"Retribution Aura", "Devotion Aura", "Concentration Aura",
	"Sanctity Aura", "Fire Resistance Aura", "Frost Resistance Aura",
	"Shadow Resistance Aura",
	"Blessing of Might", "Blessing of Wisdom", "Blessing of Kings",
	"Blessing of Salvation", "Blessing of Protection", "Blessing of Light",
	"Blessing of Freedom", "Blessing of Sacrifice", "Blessing of Sanctuary",
	"Righteous Fury", "Divine Shield", "Divine Protection", "Divine Favor",
}

ZSBT.ClassDB.Register("PALADIN", mod)
return mod
