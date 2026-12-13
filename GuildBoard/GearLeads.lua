-- Guild Board: gear leads on ding (Blexas, Feature Request 13).
-- When you level up, names the best gear that just opened up for your class and spec: quest rewards, crafted BoE
-- items and good dungeon drops, from Blexas's Forever game-changer lists (GearLeadsData.lua, built from the
-- Forever Leveling BiS data). These are leads to follow up on, not a BiS guide.
--   On ding:            top 3 new leads for your spec in chat (quests you already finished are skipped)
--   /gb gear upcoming   the next leads to unlock, nearest level first
--   /gb gear past       leads already open to you that are still worth having
--   /gb gear off|on     stop / start the ding lines
--   /gb spec <name>     set your spec if it's guessed wrong (e.g. /gb spec enhancement); /gb spec auto to guess again
-- Spec is worked out from the talents you've spent points in. Saved per character.

local _, ns = ...
local GREEN, GRAY, GOLD = "|cff33ff99", "|cff9d9d9d", "|cffffd100"
local function db() return ns.db() end
local function me() return ns.me and ns.me() or (UnitName("player") or "?") end

-- talent trees in game order, and talents that only live in one tree (classic names plus Forever's new ones)
local SPECS = {
  WARRIOR = { { "arms", "Improved Rend", "Tactical Mastery", "Anger Management", "Deep Wounds", "Two-Handed Weapon Specialization", "Impale", "Axe Specialization", "Sweeping Strikes", "Mace Specialization", "Sword Specialization", "Polearm Specialization", "Improved Hamstring", "Mortal Strike", "Improved Overpower", "Improved Charge" },
    { "fury", "Booming Voice", "Cruelty", "Unbridled Wrath", "Improved Battle Shout", "Dual Wield Specialization", "Improved Execute", "Enrage", "Death Wish", "Flurry", "Improved Berserker Rage", "Bloodthirst", "Piercing Howl", "Blood Craze", "Improved Slam", "Improved Cleave", "Improved Demoralizing Shout", "Improved Intercept" },
    { "protection", "Shield Specialization", "Anticipation", "Improved Bloodrage", "Toughness", "Iron Will", "Last Stand", "Improved Shield Block", "Improved Revenge", "Defiance", "Improved Sunder Armor", "Improved Disarm", "Improved Taunt", "Improved Shield Wall", "Concussion Blow", "Improved Shield Bash", "One-Handed Weapon Specialization", "Shield Slam" } },
  PALADIN = { { "holy", "Divine Strength", "Divine Intellect", "Spiritual Focus", "Improved Seal of Righteousness", "Healing Light", "Consecration", "Improved Lay on Hands", "Unyielding Faith", "Illumination", "Improved Blessing of Wisdom", "Divine Favor", "Lasting Judgement", "Holy Power", "Holy Shock" },
    { "protection", "Improved Devotion Aura", "Redoubt", "Precision", "Guardian's Favor", "Toughness", "Blessing of Kings", "Improved Righteous Fury", "Shield Specialization", "Anticipation", "Improved Hammer of Justice", "Improved Concentration Aura", "Blessing of Sanctuary", "Reckoning", "One-Handed Weapon Specialization", "Holy Shield", "Sacred Duty", "Templar's Bulwark" },
    { "retribution", "Improved Blessing of Might", "Benediction", "Improved Judgement", "Improved Seal of the Crusader", "Deflection", "Vindication", "Conviction", "Seal of Command", "Pursuit of Justice", "Eye for an Eye", "Improved Retribution Aura", "Two-Handed Weapon Specialization", "Sanctity Aura", "Vengeance", "Repentance" } },
  HUNTER = { { "beastmastery", "Improved Aspect of the Hawk", "Endurance Training", "Improved Eyes of the Beast", "Improved Aspect of the Monkey", "Thick Hide", "Improved Revive Pet", "Pathfinding", "Bestial Swiftness", "Unleashed Fury", "Improved Mend Pet", "Ferocity", "Spirit Bond", "Intimidation", "Bestial Discipline", "Frenzy", "Bestial Wrath" },
    { "marksmanship", "Improved Concussive Shot", "Efficiency", "Improved Hunter's Mark", "Lethal Shots", "Aimed Shot", "Improved Arcane Shot", "Hawk Eye", "Improved Serpent Sting", "Mortal Shots", "Scatter Shot", "Barrage", "Improved Scorpid Sting", "Ranged Weapon Specialization", "Trueshot Aura" },
    { "survival", "Monster Slaying", "Humanoid Slaying", "Deflection", "Entrapment", "Savage Strikes", "Improved Wing Clip", "Clever Traps", "Survivalist", "Deterrence", "Trap Mastery", "Surefooted", "Improved Feign Death", "Killer Instinct", "Counterattack", "Lightning Reflexes", "Wyvern Sting" } },
  ROGUE = { { "assassination", "Improved Eviscerate", "Remorseless Attacks", "Malice", "Ruthlessness", "Murder", "Improved Slice and Dice", "Relentless Strikes", "Improved Expose Armor", "Lethality", "Vile Poisons", "Improved Poisons", "Cold Blood", "Improved Kidney Shot", "Seal Fate", "Vigor" },
    { "combat", "Improved Gouge", "Improved Sinister Strike", "Lightning Reflexes", "Improved Backstab", "Deflection", "Precision", "Endurance", "Riposte", "Improved Sprint", "Improved Kick", "Dagger Specialization", "Dual Wield Specialization", "Mace Specialization", "Blade Flurry", "Sword Specialization", "Fist Weapon Specialization", "Weapon Expertise", "Aggression", "Adrenaline Rush" },
    { "subtlety", "Master of Deception", "Opportunity", "Sleight of Hand", "Elusiveness", "Camouflage", "Initiative", "Ghostly Strike", "Improved Ambush", "Setup", "Improved Sap", "Serrated Blades", "Heightened Senses", "Preparation", "Dirty Deeds", "Hemorrhage", "Deadliness", "Premeditation" } },
  PRIEST = { { "discipline", "Unbreakable Will", "Wand Specialization", "Silent Resolve", "Improved Power Word: Fortitude", "Improved Power Word: Shield", "Martyrdom", "Inner Focus", "Meditation", "Improved Inner Fire", "Mental Agility", "Improved Mana Burn", "Mental Strength", "Divine Spirit", "Force of Will", "Power Infusion" },
    { "holy", "Healing Focus", "Improved Renew", "Holy Specialization", "Spell Warding", "Divine Fury", "Holy Nova", "Blessed Recovery", "Inspiration", "Holy Reach", "Improved Healing", "Searing Light", "Improved Prayer of Healing", "Spirit of Redemption", "Spiritual Guidance", "Spiritual Healing", "Lightwell" },
    { "shadow", "Spirit Tap", "Blackout", "Shadow Affinity", "Improved Shadow Word: Pain", "Shadow Focus", "Improved Psychic Scream", "Improved Mind Blast", "Mind Flay", "Improved Fade", "Shadow Reach", "Shadow Weaving", "Silence", "Vampiric Embrace", "Improved Vampiric Embrace", "Darkness", "Shadowform" } },
  SHAMAN = { { "elemental", "Convection", "Concussion", "Earth's Grasp", "Elemental Warding", "Call of Flame", "Elemental Focus", "Reverberation", "Call of Thunder", "Improved Fire Totems", "Eye of the Storm", "Elemental Devastation", "Storm Reach", "Elemental Fury", "Lightning Mastery", "Elemental Mastery" },
    { "enhancement", "Ancestral Knowledge", "Shield Specialization", "Guardian Totems", "Thundering Strikes", "Improved Ghost Wolf", "Improved Lightning Shield", "Enhancing Totems", "Two-Handed Axes and Maces", "Anticipation", "Flurry", "Toughness", "Improved Weapon Totems", "Elemental Weapons", "Parry", "Weapon Mastery", "Stormstrike", "Improved Stormstrike", "Maelstrom Weapon", "Mental Quickness", "Spirit Weapons", "Shamanistic Focus", "Mental Dexterity" },
    { "restoration", "Improved Healing Wave", "Tidal Focus", "Improved Reincarnation", "Ancestral Healing", "Totemic Focus", "Nature's Guidance", "Healing Focus", "Totemic Mastery", "Healing Grace", "Restorative Totems", "Tidal Mastery", "Healing Way", "Nature's Swiftness", "Purification", "Mana Tide Totem" } },
  MAGE = { { "arcane", "Arcane Subtlety", "Arcane Focus", "Improved Arcane Missiles", "Wand Specialization", "Magic Absorption", "Arcane Concentration", "Magic Attunement", "Improved Arcane Explosion", "Arcane Resilience", "Improved Mana Shield", "Improved Counterspell", "Arcane Meditation", "Presence of Mind", "Arcane Mind", "Arcane Instability", "Arcane Power" },
    { "fire", "Improved Fireball", "Impact", "Ignite", "Flame Throwing", "Improved Fire Blast", "Incinerate", "Improved Flamestrike", "Pyroblast", "Burning Soul", "Improved Scorch", "Improved Fire Ward", "Master of Elements", "Critical Mass", "Blast Wave", "Fire Power", "Combustion" },
    { "frost", "Frost Warding", "Improved Frostbolt", "Elemental Precision", "Ice Shards", "Frostbite", "Improved Frost Nova", "Permafrost", "Piercing Ice", "Cold Snap", "Improved Blizzard", "Arctic Reach", "Frost Channeling", "Shatter", "Ice Block", "Improved Cone of Cold", "Winter's Chill", "Ice Barrier" } },
  WARLOCK = { { "affliction", "Suppression", "Improved Corruption", "Improved Curse of Weakness", "Improved Drain Soul", "Improved Life Tap", "Improved Drain Life", "Improved Curse of Agony", "Fel Concentration", "Amplify Curse", "Grim Reach", "Nightfall", "Improved Drain Mana", "Siphon Life", "Curse of Exhaustion", "Improved Curse of Exhaustion", "Shadow Mastery", "Dark Pact" },
    { "demonology", "Improved Healthstone", "Improved Imp", "Demonic Embrace", "Improved Health Funnel", "Improved Voidwalker", "Fel Intellect", "Improved Succubus", "Fel Domination", "Fel Stamina", "Master Summoner", "Unholy Power", "Improved Enslave Demon", "Demonic Sacrifice", "Improved Firestone", "Master Demonologist", "Soul Link", "Improved Spellstone" },
    { "destruction", "Improved Shadow Bolt", "Cataclysm", "Bane", "Aftermath", "Improved Firebolt", "Improved Lash of Pain", "Devastation", "Shadowburn", "Intensity", "Destructive Reach", "Improved Searing Pain", "Pyroclasm", "Improved Immolate", "Ruin", "Emberstorm", "Conflagrate" } },
  DRUID = { { "balance", "Improved Wrath", "Nature's Grasp", "Improved Nature's Grasp", "Improved Entangling Roots", "Improved Moonfire", "Natural Weapons", "Natural Shapeshifter", "Improved Thorns", "Omen of Clarity", "Nature's Reach", "Vengeance", "Improved Starfire", "Nature's Grace", "Moonglow", "Moonfury", "Hurricane", "Moonkin Form" },
    { "feral", "Ferocity", "Feral Aggression", "Feral Instinct", "Brutal Impact", "Thick Hide", "Feline Swiftness", "Feral Charge", "Sharpened Claws", "Improved Shred", "Predatory Strikes", "Blood Frenzy", "Primal Fury", "Savage Fury", "Faerie Fire (Feral)", "Heart of the Wild", "Leader of the Pack" },
    { "restoration", "Improved Mark of the Wild", "Furor", "Improved Healing Touch", "Nature's Focus", "Improved Enrage", "Reflection", "Insect Swarm", "Subtlety", "Tranquil Spirit", "Improved Rejuvenation", "Nature's Swiftness", "Gift of Nature", "Improved Tranquility", "Improved Regrowth", "Swiftmend" } },
}
ns.GEAR_SPECS = SPECS

local function classToken() return select(2, UnitClass("player")) end
local NICE = { beastmastery = "Beast Mastery", marksmanship = "Marksmanship" }
local function nice(spec) return spec and (NICE[spec] or (spec:gsub("^%l", string.upper))) or "?" end

-- ===== spec =====
-- talents you have points in, as { ["Flurry"] = 5, ... } (C_Traits, the API WoW Forever uses)
local function spentTalents()
  local out = {}
  if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits) then return out end
  local configID = C_ClassTalents.GetActiveConfigID()
  local cfg = configID and C_Traits.GetConfigInfo(configID)
  for _, treeID in ipairs(cfg and cfg.treeIDs or {}) do
    for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
      local n = C_Traits.GetNodeInfo(configID, nodeID)
      if n and (n.currentRank or 0) > 0 then
        local entryID = (n.activeEntry and n.activeEntry.entryID) or (n.entryIDs and n.entryIDs[1])
        local e = entryID and C_Traits.GetEntryInfo(configID, entryID)
        local d = e and e.definitionID and C_Traits.GetDefinitionInfo(e.definitionID)
        local name = d and d.overrideName
        if d and (not name or name == "") and d.spellID and C_Spell and C_Spell.GetSpellName then name = C_Spell.GetSpellName(d.spellID) end
        if name then out[name] = (out[name] or 0) + n.currentRank end
      end
    end
  end
  return out
end

-- pure: which spec key do these spent talents point to? (nil when nothing matches)
ns.gearSpecFromTalents = function(cls, spent)
  local best, bestN = nil, 0
  for _, tree in ipairs(SPECS[cls] or {}) do
    local n = 0
    for i = 2, #tree do n = n + (spent[tree[i]] or 0) end
    if n > bestN then best, bestN = tree[1], n end
  end
  return best
end

local function charKey() return me() .. "-" .. (classToken() or "") end
local function savedSpec()
  local d = db(); d.gearSpec = type(d.gearSpec) == "table" and d.gearSpec or {}
  return d.gearSpec[charKey()]
end
local function currentSpec()
  local s = savedSpec()
  if s then return s, true end
  local ok, spent = pcall(spentTalents)
  return ok and ns.gearSpecFromTalents(classToken(), spent) or nil, false
end
ns.gearCurrentSpec = function() return (currentSpec()) end
-- for the spec picker in the AH Upgrades and Equip best gear windows
ns.gearSpecChoices = function()
  local t = {}
  for _, tree in ipairs(SPECS[classToken()] or {}) do t[#t + 1] = tree[1] end
  return t
end
ns.gearSpecState = function() return currentSpec() end           -- spec, true when picked by hand
ns.gearSpecNice = nice
ns.gearSpecPick = function(key)                                    -- nil = auto (from talents)
  local d = db(); d.gearSpec = type(d.gearSpec) == "table" and d.gearSpec or {}
  d.gearSpec[charKey()] = key
  d.gearSpecConfirmed = type(d.gearSpecConfirmed) == "table" and d.gearSpecConfirmed or {}
  d.gearSpecConfirmed[charKey()] = true
  for _, f in ipairs(ns.onGearSpecChanged or {}) do pcall(f) end
end
-- one-time nudge per character the first time an upgrade window opens
ns.gearSpecNudge = function()
  local d = db(); d.gearSpecConfirmed = type(d.gearSpecConfirmed) == "table" and d.gearSpecConfirmed or {}
  if d.gearSpecConfirmed[charKey()] then return end
  d.gearSpecConfirmed[charKey()] = true
  local spec, manual = currentSpec()
  say("upgrades are weighted for " .. GOLD .. nice(spec) .. "|r" .. (manual and "" or " (guessed from your talents)") ..
    ". Not your spec? Pick it with the Spec button at the top of this window.")
end

-- ===== the list =====
local parsed, parsedClass
local function rows()
  local cls = classToken()
  if parsedClass == cls and parsed then return parsed end
  parsed, parsedClass = {}, cls
  local F = ns.LEADS_FIELDS or {}
  for _, line in ipairs((ns.LEADS_RAW or {})[cls] or {}) do
    local r, i = {}, 1
    for v in (line .. "|"):gmatch("([^|]*)|") do r[F[i] or i] = v; i = i + 1 end
    for _, k in ipairs({ "rank_horde", "rank_alliance", "trigger_level", "good_until_level", "item_id", "item_level", "quest_id",
      "quest_level", "drop_pct", "chain_length", "chain_first_req_level", "craft_skill" }) do r[k] = tonumber(r[k]) end
    r.race_mask = tonumber(r.race_mask)
    parsed[#parsed + 1] = r
  end
  return parsed
end

local function raceOK(mask)
  if not mask or mask == 0 then return true end
  local raceID = select(3, UnitRace("player"))
  if not raceID then return true end
  return math.floor(mask / 2 ^ (raceID - 1)) % 2 == 1        -- bit.band can't read masks over 32 bits
end
local function questDone(id)
  if not id or not C_QuestLog or not C_QuestLog.IsQuestFlaggedCompleted then return false end
  local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
  return ok and done == true
end
local function splitFaction(s, faction)
  local a, h = (s or ""):match("^(.-)%s*%(A%)%s*/%s*(.-)%s*%(H%)$")
  if a then return faction == "Alliance" and a or h end
  return s or ""
end

-- pure-ish filter: leads for a spec, faction and level window, best rank first, one row per item
ns.gearLeads = function(spec, faction, fromLevel, toLevel, mode, level)
  local rankKey = faction == "Alliance" and "rank_alliance" or "rank_horde"
  local out, seen = {}, {}
  for _, r in ipairs(rows()) do
    if (not spec or r.spec == spec) and (r.faction == faction or r.faction == "Both") and r[rankKey] and raceOK(r.race_mask) then
      local t = r.trigger_level or 10
      local keep
      if mode == "past" then keep = t <= level and (r.good_until_level or 60) >= level
      else keep = t >= fromLevel and t <= toLevel end
      if keep and not (r.source == "quest" and questDone(r.quest_id)) and not seen[r.item_id] then
        seen[r.item_id] = true
        out[#out + 1] = r
      end
    end
  end
  table.sort(out, function(a, b)
    if mode == "upcoming" and a.trigger_level ~= b.trigger_level then return a.trigger_level < b.trigger_level end
    return a[rankKey] < b[rankKey]
  end)
  return out
end

-- ===== text =====
local QCOLOR = { Rare = "ff0070dd", Uncommon = "ff1eff00" }
local function itemLink(r)
  return "|c" .. (QCOLOR[r.item_quality] or "ff1eff00") .. "|Hitem:" .. (r.item_id or 0) .. "::::::::|h[" .. (r.item_name or "?") .. "]|h|r"
end
local function questLink(r)
  return "|cffffff00|Hquest:" .. (r.quest_id or 0) .. ":" .. (r.quest_level or 0) .. "|h[" .. (r.quest_name or "?") .. "]|h|r"
end

-- one or more chat lines; quests with several rewards in the list become "choose one of"
ns.gearLeadLines = function(list, faction, max, showLevel)
  local lines, byQuest, order = {}, {}, {}
  for _, r in ipairs(list) do
    local key = (r.source == "quest" and r.quest_id) and ("q" .. r.quest_id) or ("i" .. r.item_id)
    if not byQuest[key] then byQuest[key] = {}; order[#order + 1] = key end
    table.insert(byQuest[key], r)
  end
  for i, key in ipairs(order) do
    if max and i > max then break end
    local g = byQuest[key]; local r = g[1]
    local items = {}
    for _, x in ipairs(g) do items[#items + 1] = itemLink(x) end
    local what = #items > 1 and ("choose one of " .. table.concat(items, " / ")) or items[1]
    local slot = #items == 1 and (GRAY .. " (" .. (r.item_slot or "") .. ")|r") or ""
    local var = (r.variant and r.variant ~= "") and (GRAY .. " [" .. r.variant .. "]|r") or ""
    local where
    if r.source == "quest" then
      local zone = splitFaction(r.zone_name, faction)
      where = "from " .. questLink(r) .. (zone ~= "" and (" in " .. zone) or "")
      if (r.chain_length or 0) > 1 and r.chain_first_req_level then where = where .. GRAY .. " (chain starts at " .. r.chain_first_req_level .. ")|r" end
      if r.quest_type == "Dungeon" or r.quest_type == "Elite" then where = where .. GRAY .. " [" .. r.quest_type .. "]|r" end
    elseif r.source == "dungeon_drop" then
      where = "drops from " .. (r.boss or "?") .. " in " .. (r.zone_name or "?") .. (r.drop_pct and (GRAY .. " (" .. r.drop_pct .. "%)|r") or "")
    else
      where = "crafted (" .. (r.craft_profession or "?") .. " " .. (r.craft_skill or "") .. "), or check the AH"
    end
    local lvl = showLevel and (GOLD .. "Lv " .. (r.trigger_level or "?") .. "|r ") or ""
    lines[#lines + 1] = "  " .. lvl .. what .. slot .. var .. " " .. where
  end
  return lines
end

local function say(s) print(GREEN .. "Guild Board|r " .. s) end
local function faction() return UnitFactionGroup("player") or "Horde" end

local function showList(title, list, max, showLevel)
  if #list == 0 then say(title .. ": nothing right now."); return end
  say(title .. ":")
  for _, l in ipairs(ns.gearLeadLines(list, faction(), max, showLevel)) do print(l) end
end

local function specLabel()
  local spec, set = currentSpec()
  if not spec then return nil, GRAY .. "(all specs: couldn't tell yours yet. Set it with /gb spec <name>, e.g. /gb spec holy)|r" end
  return spec, GRAY .. "(" .. nice(spec) .. (set and "" or ", from your talents") .. ". Wrong? /gb spec <name>)|r"
end

-- ===== commands =====
ns.gearCmd = function(rest)
  rest = (rest or ""):lower()
  local level = UnitLevel("player") or 1
  if rest == "off" or rest == "on" then
    db().gearLeadsOff = (rest == "off") or nil
    say("ding gear leads are " .. (rest == "off" and "OFF" or "ON") .. "."); return
  end
  local spec, note = specLabel()
  if rest == "past" then
    showList("Gear still worth getting at " .. level .. " " .. note, ns.gearLeads(spec, faction(), 0, 0, "past", level), 12)
  else
    showList("Next gear to unlock " .. note, ns.gearLeads(spec, faction(), level + 1, 60, "upcoming", level), 10, true)
  end
end

-- /gb spec <name>: if the name is one of your class's specs, gear leads use it (per character); returns true if handled
ns.gearSetSpec = function(text)
  text = (text or ""):lower():gsub("%s+", "")
  local d = db(); d.gearSpec = type(d.gearSpec) == "table" and d.gearSpec or {}
  if text == "auto" or text == "" then
    d.gearSpec[charKey()] = nil
    local spec = currentSpec()
    say("gear leads will guess your spec from talents" .. (spec and (": " .. nice(spec)) or "") .. ".")
    return text == "auto"
  end
  for _, tree in ipairs(SPECS[classToken()] or {}) do
    if tree[1] == text or tree[1]:find("^" .. text) then
      local was = d.gearSpec[charKey()]
      d.gearSpec[charKey()] = tree[1]
      if was ~= tree[1] then
        local level = UnitLevel("player") or 1
        showList("Spec set to " .. nice(tree[1]) .. ". Gear still worth getting", ns.gearLeads(tree[1], faction(), 0, 0, "past", level), 6)
      end
      return true
    end
  end
  return false
end

-- ===== ding =====
local lastLevel
local function onDing(newLevel)
  if db().gearLeadsOff or (ns.featureOff and ns.featureOff("gearleads")) then return end
  local from = (lastLevel and lastLevel < newLevel) and (lastLevel + 1) or newLevel
  local spec, note = specLabel()
  local list = ns.gearLeads(spec, faction(), from, newLevel, "ding", newLevel)
  if #list == 0 then return end
  say(GOLD .. "Level " .. newLevel .. "!|r New gear leads " .. note)
  for _, l in ipairs(ns.gearLeadLines(list, faction(), 3)) do print(l) end
  if #list > 3 then print(GRAY .. "  +" .. (#list - 3) .. " more: /gb gear past|r") end
end

-- first time a spec is known on this character, show what's already open (the backlog)
local function backlogOnce()
  local spec = currentSpec()
  if not spec then return end
  local d = db(); d.gearBacklogShown = type(d.gearBacklogShown) == "table" and d.gearBacklogShown or {}
  local key = charKey() .. ":" .. spec
  if d.gearBacklogShown[key] or d.gearLeadsOff then return end
  d.gearBacklogShown[key] = time()
  local level = UnitLevel("player") or 1
  local list = ns.gearLeads(spec, faction(), 0, 0, "past", level)
  if #list == 0 then return end
  local _, note = specLabel()
  say("Gear leads for your level " .. note)
  for _, l in ipairs(ns.gearLeadLines(list, faction(), 4)) do print(l) end
  print(GRAY .. "  More: /gb gear past (open now) and /gb gear upcoming (next levels). /gb gear off to stop these.|r")
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_LEVEL_UP")
pcall(ev.RegisterEvent, ev, "TRAIT_CONFIG_UPDATED")
local started = false
ev:SetScript("OnEvent", function(_, e, arg1)
  if e == "PLAYER_LEVEL_UP" then
    local lvl = tonumber(arg1) or UnitLevel("player")
    C_Timer.After(2, function() ns.safe("gearleads", onDing, lvl); lastLevel = lvl end)
  elseif e == "PLAYER_ENTERING_WORLD" then
    lastLevel = UnitLevel("player")
    if not started then started = true; C_Timer.After(20, function() ns.safe("gearleads", backlogOnce) end) end
  else
    C_Timer.After(3, function() ns.safe("gearleads", backlogOnce) end)
  end
end)
