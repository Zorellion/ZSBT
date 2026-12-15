-- Classes/Era/Warlock.lua — Warlock attribution for the Forever client
-- (Camelot, project 18). Loaded ONLY on Forever via the ClassDB gate —
-- mod.client = "era" makes this file inert on Retail.
--
-- Name-primary by design: Forever spellIds are unverified and era pets
-- use RANKED spells (a different id per rank), so no table below carries
-- ids — the engine resolves each combat-log id to its localized name and
-- matches `names` instead. The spellbook layer (ZSBT.Spellbook) and the
-- learned-school table fill in live data the seed doesn't declare.
-- Schools are the stable classic values: shadow 32, fire 4, melee 1.
-- VERIFY against the first real Forever combat log — custom clients can
-- rename or re-school spells.

local ADDON_NAME, ZSBT = ...
if not ZSBT or not ZSBT.ClassDB then return end

local mod = {}
mod.client = "era"

-- Era dots tick at DIFFERENT intervals (Bane 2s vs the 3s pack), which is
-- what makes cadence disambiguation work at all. interval is the seconds
-- between ticks; entries sharing school AND interval can't be split by
-- cadence — wounds matching both stay generic rather than misname.
mod.dotCadenceDisambig = true

-- The spellbook IS the baseline: the knowledge pane lists only module
-- rows whose spell exists in the current book, so it shows the level-
-- appropriate kit and grows as new spells/ranks are learned.
mod.bookScopedKnowledge = true

-- Durations/intervals verified against the Forever beta client records
-- (thewowdb.com, build 1.60.1.70532). duration is the max-rank value —
-- lower ranks expire earlier, so the declared bound never fires early.
-- priority is the disambiguation picker's last resort: when evidence
-- ties between surviving candidates the highest UNIQUE priority claims
-- instead of forfeiting to a bare generic number. Ordered by expected
-- tick share — the fastest ticker owns the most ambiguous wounds
-- (BoA 2s > the 3s pack > BoD 60s). Equal priorities still abstain.
mod.dots = {
	-- Corruption is rank-varying on Forever (r1 12s … r7 18s).
	{ names = { "Corruption" },          school = 32, interval = 3, duration = 18, priority = 30 },
	-- Forever uses the Cataclysm curse names (verified from the live
	-- spellbook dump): lead with them so the knowledge pane shows the
	-- names this client actually uses; classic names stay as match aliases.
	{ names = { "Bane of Agony", "Curse of Agony" }, school = 32, interval = 2, duration = 24, priority = 40 },
	{ names = { "Bane of Doom", "Curse of Doom" },   school = 32, interval = 60, duration = 60, priority = 5 },
	-- drains: the tick damages the target AND heals the caster — a heal
	-- line co-timed with the wound is the client's own proof this entry
	-- fired (splits it from Corruption, which shares school+interval).
	{ names = { "Siphon Life" },         school = 32, interval = 3, drains = true, duration = 30, priority = 10 },
	{ names = { "Immolate" },            school = 4,  interval = 3, duration = 15, priority = 20 },
	-- Verified ABSENT on Forever (warlock changes list: 204 changed,
	-- 9 new, none of these): Unstable Affliction, Seed of Corruption.
	-- Haunt (403501) exists but is NOT periodic on Forever — a direct
	-- hit plus a 12s damage-amplifier debuff, no periodic aura. Kept out
	-- of mod.dots: the cast names its own wound, and a dot record would
	-- let foreign shadow ticks claim "Haunt".
}

mod.channels = {
	-- interval is the era tick period: the disambiguation picker phase-
	-- locks channel ticks to it, so DoT ticks landing mid-channel keep
	-- their own names instead of being eaten by the channel.
	-- drains on the health drains only: Drain Mana's return is power,
	-- not a heal line, so a missing heal must never count against it.
	{ names = { "Drain Life" },   duration = 6.0,  tickMin = 0.5, school = 32, interval = 1, drains = true },
	-- Drain Soul is damage-only (no heal) and ticks every 3s over 15s.
	{ names = { "Drain Soul" },   duration = 15.0, tickMin = 1.5, school = 32, interval = 3 },
	{ names = { "Drain Mana" },   duration = 6.0,  tickMin = 0.5, school = 32, interval = 1 },
	-- Era Rain of Fire is channeled: 4 waves over ~8s. tickMin is kept
	-- proportional so foreign fire ticks can't ride a wide window.
	-- aoe=true: every wave wounds every mob in the area — off-target
	-- nameplate wounds claim it via resolveOffTargetChannel phase-lock.
	{ names = { "Rain of Fire" }, duration = 9.0,  tickMin = 1.2, school = 4,  interval = 2, aoe = true },
	{ names = { "Hellfire" },     duration = 16.0, tickMin = 0.5, school = 4,  interval = 1, aoe = true },
}

-- Denied outright: spells that parse as periodic or sit in the
-- pending-cast window but never deal enemy damage, so a wound can
-- never honestly wear their name. Health Funnel drains the CASTER's
-- health to heal the pet — its tooltip parses as periodic, so the
-- spellbook-derived dot fallback seeded it and let it name enemy
-- wounds (observed: a second-mob tick displaying "Health Funnel",
-- another claiming "Fear" via the pending-cast stamp). Absence from
-- the tables is not enough; exclusion survives every derivation path.
-- NEVER list a dot/channel name here — exclusion wins over those.
-- Wand Shoot arrives as a sid-bearing spell wound (5019 pending cast,
-- not isAuto) but produces RANGE_DAMAGE lines. Declaring it ranged
-- lets pairing reach for the ranged line first instead of letting
-- nearby DoT ticks steal it (or the bolt stealing a tick line).
mod.ranged = { "Shoot" }
mod.rangedIds = { 5019 }

-- Name-keyed cast budgets (CastBudget resolves ranks via CleanSpellName):
-- non-channeled burst AoE that wounds every mob in the blast. Seed of
-- Corruption's detonation is a cast, not a channel, so the live-channel
-- claim can't see it — the budget opens cleave fan-out instead (direct
-- lines self-limit naming to the real hit count). NOTE: SoC is NOT in
-- Forever's new-spell list (Bane of Havoc, Conflagrate, Curse of the
-- Elements, Incinerate, Wrack, …) — probably absent on this client;
-- the declaration stays inert (name-keyed match never fires) and can
-- be re-verified if a Camelot spellbook ever lists it.
mod.castBudgetNames = {
	["Seed of Corruption"] = 8,
}

-- Cast->hit correlation age for projectile-travel spells (name-keyed —
-- rank sids resolve through CleanSpellName). Shadow Bolt's flight can
-- outlive the generic 1.25s window at range; without the extension its
-- landings lose their name to generic claims.
mod.travelTimeNames = { ["Shadow Bolt"] = 2.5 }

-- Self-inflicted damage: wounds the spell deals to the CASTER. These
-- route to the incoming scroll (named while enabled on the Class page).
-- Health Funnel stays in mod.exclude too — exclusion suppresses OUTGOING
-- naming (the pending-cast/derived claims that misnamed enemy wounds),
-- while selfDamage adds the incoming route. It's a channel: its drain
-- ticks ride a rolling live-stamp window in the collector.
mod.selfDamage = {
	"Health Funnel",
}

mod.exclude = {
	-- Health Funnel is NOT excluded: it heals the pet (outgoing heal
	-- path names via the cast anchor); its self-damage half still
	-- routes via mod.selfDamage, which stamps independent of exclusion.
	"Life Tap",
	"Fear",
	"Howl of Terror",
	"Banish",
	"Curse of Weakness",
	"Curse of Tongues",
	"Curse of Shadow",
	"Curse of Elements",
	"Curse of Exhaustion",
	"Amplify Curse",
	"Shadow Ward",
	"Demon Armor",
	"Unending Breath",
	"Detect Invisibility",
	"Eye of Kilrogg",
	"Enslave Demon",
	"Fel Domination",
	"Ritual of Summoning",
	"Summon Imp",
	"Summon Voidwalker",
	"Summon Succubus",
	"Summon Felhunter",
	"Summon Felguard",
}

-- Era wand "Shoot" damage can carry almost any school (shadow/fire/
-- frost/nature/arcane/holy wands all exist) and a wand is not a spell —
-- the spellbook-derived mask union can't see it. schoolsAny used to
-- declare the space fully open, but that left the generic layer
-- school-blind: co-attacker holy/frost wounds claimed under this class's
-- feed (observed in a crowded Redridge dungeon pull). The equipped
-- wand's element IS authoritative (item tooltip → collector._wandSchool),
-- so the allowed set is book-derived ∪ wand element ∪ physical — a
-- sid-less wound outside that union is provably foreign.
function mod.schoolAllowed(schoolMask, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(schoolMask)) then
		return nil
	end
	local allowed = ZSBT.ClassDB.BookAndWandSchoolMask()
	if allowed == nil then return nil end
	return bit.band(schoolMask, allowed) ~= 0
end

-- Union of every school an era warlock minion can produce: imp Firebolt
-- (4), succubus Lash of Pain / felhunter shadow (32), melee (1), 36 for
-- shadowfire composites. Holy/frost/arcane/nature on a pet-routed hit is
-- provably foreign. NOT family-scoped — same reasoning as Retail.
local PET_SCHOOLS = { [1] = true, [4] = true, [32] = true, [36] = true }

function mod.petSchoolAllowed(school, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(school)) then
		return nil
	end
	return PET_SCHOOLS[school] == true
end

-- Era minions are REAL pets with real UNIT_SPELLCAST_SUCCEEDED casts —
-- imp Firebolt (Forever sid 7799) and Fire Shield (2947) claim their own
-- hits through _petCasts records, verified from a live Forever log. The
-- retail module's imp-fire signature route exists because Retail's wild
-- imps are recordless guardians; on era, routing unclaimed school-4
-- wounds to the pet scroll is a misroute: era Immolate is a real fire
-- DoT and its ticks are indistinguishable-from-recordless-bolt wounds.
-- Correctness-first: no school-4 wound enters the pet scroll without a
-- cast record; the ambiguous remainder stays generic outgoing instead
-- of wearing a pet frame it can't prove.
function mod.petSchoolHit(school, helpers)
	return false
end

function mod.petSchoolHitRecent(self, school, lastPlayerSpellId, helpers)
	return false
end

-- A pending pet cast record already outranks dot picks in the
-- disambiguation picker (proven > inferred), so the old blanket school-4
-- veto is gone: Immolate ticks name whenever no bolt is actually in
-- flight, and contested wounds fall to the pet path or generic.

-- Era warlocks still don't meaningfully melee: school-1 hits are demon
-- swings or foreign traffic. Wand "Shoot" is unaffected (not physical,
-- not a swing). profile.classModule.allowAutoAttack overrides.
function mod.vetoAuto(helpers)
	local cm = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.classModule
	if cm and cm.allowAutoAttack == true then return false end
	return true
end

function mod.petPhysicalHit(school, helpers)
	return helpers and helpers.safeNumber and helpers.safeNumber(school)
		and school == 1
end

-- Name physical pet hits "Auto Attack" (6603) when the user opts in —
-- the hit still must claim a MY_PET line downstream (or the Forever
-- noline rescue), so the name can only land on class-proven pet damage.
-- The "melee" evidence upgrade also makes that rescue unconditional:
-- guess-evidence needs a live pet on a verifiable, uncontested target.
-- Class-page toggle, default ON for era warlock (toggleDefaults below):
-- the noline rescue emits these hits regardless, so naming them is a
-- strict improvement; an explicit profile value always wins.
function mod.resolvePetMelee(self, helpers)
	if ZSBT.ClassDB and ZSBT.ClassDB.ToggleEffective
		and ZSBT.ClassDB.ToggleEffective("namePetMelee") then return 6603 end
	return nil
end

-- No guardian tables: era Summon Infernal / Ritual of Doom produce
-- ENSLAVED demons, which arrive as real pet units — their casts record
-- and claim through _petCasts like any other minion. If a Forever log
-- shows them as unverifiable guardians instead, seed GUARDIAN_SPELLS +
-- guardianSummons from that log (Retail Warlock.lua has the pattern).
function mod.onCast(self, spellId, spellName, t)
	local ch = ZSBT.ClassDB.ChannelMatch(spellId)
	if ch then
		self._channel = {
			untilAt = t + (ch.duration or 6.0),
			startedAt = t,
			lastTickAt = 0,
			spellId = spellId,
			tickMin = ch.tickMin or 0.12,
			school = ch.school,
			interval = ch.interval,
			drains = ch.drains,
		}
	end
end

mod.toggles = {
	namePetMelee = true,
}

-- Toggle defaults applied when the profile never set the key. Era warlock
-- pet melee renders via the noline rescue either way — default the naming
-- on so a bare profile still gets "Auto Attack" labels.
mod.toggleDefaults = {
	namePetMelee = true,
}

-- Own castable buffs — auraRules-seeded; Class-page show/hide tiles.
-- Utility auras (Unending Breath, Detect Invisibility) are not
-- reported as gain/fade on Forever — excluded from tracking.
mod.buffs = {
	"Demon Skin", "Demon Armor", "Fel Armor", "Soul Link",
	"Shadow Ward",
}

ZSBT.ClassDB.Register("WARLOCK", mod)
return mod
