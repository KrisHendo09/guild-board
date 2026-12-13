-- Guild Board: AH upgrade finder (Kris, Dec 12 2026).
-- An "Upgrades" button on the auction house. Click it and a panel opens beside the AH: it searches the AH for each of
-- your gear slots (your armor type, your weapon types, usable at your level), keeps the pieces that beat what you are
-- wearing, and lists the best one per slot with how big the upgrade is and the price. Click a row to open that item
-- in the AH and buy it. Random-suffix items ("of the Monkey") are only kept when the suffix suits your spec.
-- Same rules as the nightly #power-check cards on Discord, but live.

local _, ns = ...
local GREEN, GRAY, GOLD = "|cff33ff99", "|cff9d9d9d", "|cffffd100"
local function db() return ns.db() end

-- ===== what you can use (kept in step with tools/power_check.py) =====
local CLOTH, LEATHER, MAIL, PLATE, MISC, SHIELD = 1, 2, 3, 4, 0, 6
local function armorType(cls, level)
  local big = (level or 1) >= 40
  if cls == "MAGE" or cls == "PRIEST" or cls == "WARLOCK" then return CLOTH end
  if cls == "ROGUE" or cls == "DRUID" then return LEATHER end
  if cls == "HUNTER" or cls == "SHAMAN" then return big and MAIL or LEATHER end
  return big and PLATE or MAIL      -- warrior, paladin
end
local function set(t) local s = {}; for _, v in ipairs(t) do s[v] = true end; return s end
local WEAPONS = {
  WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }, PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
  HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 }, ROGUE = { 2, 3, 4, 7, 13, 15, 16, 18 },
  PRIEST = { 4, 10, 15, 19 }, SHAMAN = { 0, 1, 4, 5, 10, 13, 15 }, MAGE = { 7, 10, 15, 19 },
  WARLOCK = { 7, 10, 15, 19 }, DRUID = { 4, 5, 6, 10, 13, 15 },
}
local SHIELD_USERS = set({ "WARRIOR", "PALADIN", "SHAMAN" })
local WAND_USERS = set({ "PRIEST", "MAGE", "WARLOCK" })

local STR = { "of the Tiger", "of Strength", "of the Beast", "of Power", "of the Bear", "of the Monkey", "of the Boar", "of the Champion", "of the Gorilla" }
local AGI = { "of the Monkey", "of the Tiger", "of Agility", "of the Bandit", "of the Falcon", "of the Wolf", "of the Beast", "of Power" }
local TANK = { "of the Bear", "of Defense", "of the Defender", "of the Knight", "of the Champion", "of Stamina", "of Strength", "of the Monkey" }
local CASTER = { "of the Sorcerer", "of the Eagle", "of Intellect", "of the Owl", "of Fiery Wrath", "of Shadow Wrath", "of Frozen Wrath", "of Arcane Wrath", "of Nature's Wrath", "of Magic" }
local HEAL = { "of Healing", "of the Prophet", "of the Physician", "of the Owl", "of the Elder", "of Intellect", "of Spirit", "of the Whale" }
local FERAL = { "of the Monkey", "of the Tiger", "of Agility", "of the Bandit", "of the Falcon", "of the Wolf", "of the Beast", "of Power", "of the Bear" }
local KIND = {
  WARRIOR = { arms = STR, fury = STR, protection = TANK }, PALADIN = { retribution = STR, protection = TANK, holy = HEAL },
  SHAMAN = { enhancement = STR, elemental = CASTER, restoration = HEAL }, DRUID = { feral = FERAL, balance = CASTER, restoration = HEAL },
  PRIEST = { shadow = CASTER, holy = HEAL, discipline = HEAL },
}
local DEFAULT_KIND = { ROGUE = AGI, HUNTER = AGI, MAGE = CASTER, WARLOCK = CASTER, PRIEST = HEAL, DRUID = FERAL, SHAMAN = STR, PALADIN = STR, WARRIOR = STR }
local function suffixList(cls, spec) return (KIND[cls] and spec and KIND[cls][spec]) or DEFAULT_KIND[cls] or STR end
-- every suffix we know, so "of the Monkey" on a caster is skipped while a plain name is kept
local ALL_SUFFIX = {}
for _, l in ipairs({ STR, AGI, TANK, CASTER, HEAL }) do for _, s in ipairs(l) do ALL_SUFFIX[s] = true end end

-- ===== slots =====
-- key, label, inventory slot ids, equip locations that fit
local SLOTS = {
  { k = "HEAD", label = "Head", inv = { 1 }, loc = set({ "INVTYPE_HEAD" }), ivt = "IndexHeadType" },
  { k = "NECK", label = "Neck", inv = { 2 }, loc = set({ "INVTYPE_NECK" }), ivt = "IndexNeckType", sub = MISC },
  { k = "SHOULDER", label = "Shoulder", inv = { 3 }, loc = set({ "INVTYPE_SHOULDER" }), ivt = "IndexShoulderType" },
  { k = "BACK", label = "Back", inv = { 15 }, loc = set({ "INVTYPE_CLOAK" }), ivt = "IndexCloakType", sub = CLOTH },
  { k = "CHEST", label = "Chest", inv = { 5 }, loc = set({ "INVTYPE_CHEST", "INVTYPE_ROBE" }), ivt = "IndexChestType", ivt2 = "IndexRobeType" },
  { k = "WRIST", label = "Wrist", inv = { 9 }, loc = set({ "INVTYPE_WRIST" }), ivt = "IndexWristType" },
  { k = "HANDS", label = "Hands", inv = { 10 }, loc = set({ "INVTYPE_HAND" }), ivt = "IndexHandType" },
  { k = "WAIST", label = "Waist", inv = { 6 }, loc = set({ "INVTYPE_WAIST" }), ivt = "IndexWaistType" },
  { k = "LEGS", label = "Legs", inv = { 7 }, loc = set({ "INVTYPE_LEGS" }), ivt = "IndexLegsType" },
  { k = "FEET", label = "Feet", inv = { 8 }, loc = set({ "INVTYPE_FEET" }), ivt = "IndexFeetType" },
  { k = "FINGER", label = "Ring", inv = { 11, 12 }, loc = set({ "INVTYPE_FINGER" }), ivt = "IndexFingerType", sub = MISC },
  { k = "MAIN_HAND", label = "Weapon", inv = { 16 }, weapon = true },
  { k = "OFF_HAND", label = "Shield", inv = { 17 }, loc = set({ "INVTYPE_SHIELD" }), ivt = "IndexShieldType", sub = SHIELD, shield = true },
}
local MELEE_LOC = set({ "INVTYPE_WEAPON", "INVTYPE_WEAPONMAINHAND", "INVTYPE_2HWEAPON" })
local RANGED_LOC = set({ "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN" })

local function itemLevelOf(link)
  if not link then return 0 end
  local il = C_Item and C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link)
  if not il then il = select(4, (C_Item and C_Item.GetItemInfo or GetItemInfo)(link)) end
  return tonumber(il) or 0
end
local function equippedLevel(slot)
  local low
  for _, id in ipairs(slot.inv) do
    local il = itemLevelOf(GetInventoryItemLink("player", id))
    low = (low == nil or il < low) and il or low
  end
  return low or 0
end
local function instant(itemID)
  if C_Item and C_Item.GetItemInfoInstant then return C_Item.GetItemInfoInstant(itemID) end
  return GetItemInfoInstant(itemID)
end
local function classToken() return select(2, UnitClass("player")) end

-- ===== the search =====
local results, queue, current, timer, scanning = {}, {}, nil, nil, false
local panel, Refresh
local statsOf, reportRow

local function equipLocOf(invID)
  local link = GetInventoryItemLink("player", invID)
  if not link then return nil end
  local _, _, _, loc, _, c, s = instant(link)
  return loc, c, s
end

local function buildQueue()
  local cls, lvl = classToken(), UnitLevel("player") or 1
  local armor = armorType(cls, lvl)
  local q = {}
  local IT = Enum and Enum.InventoryType or {}
  local mainLoc = equipLocOf(16)
  local _, offC, offS = equipLocOf(17)
  for _, slot in ipairs(SLOTS) do
    local f
    if slot.weapon then
      f = {}
      for _, sub in ipairs(WEAPONS[cls] or {}) do f[#f + 1] = { classID = 2, subClassID = sub } end
    elseif slot.shield then
      if SHIELD_USERS[cls] and mainLoc ~= "INVTYPE_2HWEAPON" and offC == 4 and offS == SHIELD then
        f = { { classID = 4, subClassID = SHIELD, inventoryType = IT[slot.ivt] } }
      end
    else
      local sub = slot.sub or armor
      f = { { classID = 4, subClassID = sub, inventoryType = IT[slot.ivt] } }
      if slot.ivt2 then f[2] = { classID = 4, subClassID = sub, inventoryType = IT[slot.ivt2] } end
    end
    if f then q[#q + 1] = { slot = slot, filters = f } end
  end
  return q, cls, lvl
end

local function fits(slot, r, ctx)
  local key = r.itemKey
  if not (key and key.itemID) then return end
  local _, _, _, loc, _, c, s = instant(key.itemID)
  if not loc then return end
  local useSlot = slot
  if slot.weapon then
    if c ~= 2 or not ctx.weapons[s] then return end
    if RANGED_LOC[loc] then
      if not (ctx.cls == "HUNTER" or (WAND_USERS[ctx.cls] and s == 19) or ctx.cls == "WARRIOR" or ctx.cls == "ROGUE") then return end
      useSlot = ctx.ranged
    elseif MELEE_LOC[loc] then
      local is2h = loc == "INVTYPE_2HWEAPON"
      if ctx.mainLoc and is2h ~= (ctx.mainLoc == "INVTYPE_2HWEAPON") and not (ctx.cls == "SHAMAN" and ctx.spec == "enhancement") then return end
    else
      return
    end
  elseif not slot.loc[loc] then
    return
  end
  local il = tonumber(key.itemLevel) or 0
  if il == 0 then il = select(4, (C_Item and C_Item.GetItemInfo or GetItemInfo)(key.itemID)) or 0 end
  local info = C_AuctionHouse.GetItemKeyInfo and C_AuctionHouse.GetItemKeyInfo(key)
  local name = (info and info.itemName) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(key.itemID)) or ("item " .. key.itemID)
  local quality = info and info.quality
  -- judged by what the stats are worth to your spec (read from the tooltip; AH names can carry the wrong suffix)
  local score, known = statsOf(key, ctx.role)
  if not known then
    -- not loaded yet: ask the game for the item and look again after the search; never guess
    if not ctx.final then
      ctx.deferred[#ctx.deferred + 1] = { slot = slot, r = r }
      if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, key.itemID) end
    end
    return
  end
  local have = useSlot.haveScore or 0
  local gain = score - have
  if gain < math.max(2, have * 0.05) then return end                  -- has to be a real step up, not a side-grade
  local rank, weak = 1, false
  return useSlot, { result = r, key = key, name = name, quality = quality, il = il, gain = gain, rank = rank,
    price = r.minPrice or 0, qty = r.totalQuantity or 0, slot = useSlot, weak = weak, score = score }
end

-- named items: read the tooltip and skip pieces whose stats clearly belong to the other kind of class
local CASTER_WORDS = { "Intellect", "Spirit", "Spell Power", "spell power", "healing", "Healing", "damage and healing", "mana per 5" }
local PHYS_WORDS = { "Strength", "Agility", "Attack Power", "attack power" }
local function has(line, words) for _, w in ipairs(words) do if line:find(w, 1, true) then return true end end end
-- ===== stat value for your spec =====
-- Each piece is scored by what its stats are worth to your spec (points of your main stat), not by item level.
-- Rough, classic-style weights: good enough to tell Strength gear from Intellect gear and big upgrades from side-grades.
-- weights are in "points of attack power" for physical specs and "points of spell power" for casters
local W = {
  str    = { Strength = 2, Agility = 1.2, ap = 1, Stamina = 0.3, crit = 20, hit = 20, dps = 14, armor = 0.03 },
  agi    = { Agility = 2, Strength = 1, ap = 1, rap = 0.5, Stamina = 0.3, crit = 20, hit = 20, dps = 14, armor = 0.03 },
  tank   = { Stamina = 1, Agility = 0.6, Strength = 0.6, defense = 1, avoid = 10, armor = 0.05, dps = 1 },
  caster = { Intellect = 1, sp = 1.1, Spirit = 0.3, Stamina = 0.3, spellcrit = 12, spellhit = 12, mp5 = 1, armor = 0.005 },
  heal   = { Intellect = 1, heal = 0.6, sp = 1.1, Spirit = 0.7, mp5 = 1.5, Stamina = 0.3, spellcrit = 8, armor = 0.005 },
}
-- Forever weights for specific specs (Kris, Dec 12 2026)
local W_SPEC = {
  -- Mental Dexterity turns 100% of Intellect into attack power; weapon DPS is worth about 14 AP per point
  SHAMAN = { enhancement = { ap = 1, Strength = 2, Intellect = 1, Agility = 1.2, Stamina = 0.3, Spirit = 0, crit = 20, hit = 20, dps = 14, armor = 0.03 } },
  PALADIN = { protection = { Stamina = 1, defense = 1, sp = 0.6, Intellect = 0.4, Strength = 0.4, Spirit = 0, avoid = 10, armor = 0.05, dps = 1 } },
  DRUID = { feral = { Agility = 2, Strength = 2, ap = 1, Stamina = 0.3, crit = 20, hit = 20, dps = 0, armor = 0.05 } },   -- forms ignore weapon DPS
}
local function roleFor(kinds)
  if kinds == CASTER then return "caster" elseif kinds == HEAL then return "heal" elseif kinds == TANK then return "tank"
  elseif kinds == AGI or kinds == FERAL then return "agi" end
  return "str"
end
local function weightsFor(cls, spec)
  return (W_SPEC[cls] or {})[spec or ""] or W[roleFor(suffixList(cls, spec))]
end

local LOADED_WORDS = { "Binds", "Armor", "Damage", "Requires", "Sell Price", "Durability", "Unique", "Soulbound" }
local BASE = { strength = "Strength", agility = "Agility", stamina = "Stamina", intellect = "Intellect", spirit = "Spirit" }
-- "+N <stat>" from a stat line, an "Equip: +N ..." line or an "Enchanted: ..." line
local function statLine(body, add)
  body = body:gsub("%.$", "")
  local n, name = body:match("^%+(%d+) (.+)$")
  if not n then name, n = body:match("^([%a ]+) %+(%d+)$") end        -- enchants sometimes read "Strength +5"
  if not n then return end
  name = name:lower()
  if BASE[name] then add(BASE[name], n)
  elseif name == "attack power" then add("ap", n)
  elseif name:find("^attack power against") or name:find("^attack power when fighting") then add("ap", n * 0.3)   -- only vs one creature type
  elseif name == "ranged attack power" then add("rap", n)
  elseif name == "spell power" or name == "spell damage" or name == "spell damage and healing" then add("sp", n)
  elseif name == "healing" or name == "healing power" or name == "healing spells" then add("heal", n)
  elseif name == "defense" or name == "defense rating" or name == "defense skill" then add("defense", n)
  elseif name:find("mana per 5") or name:find("mana every 5") then add("mp5", n)
  end
end
local function parseStats(data)
  if type(data) ~= "table" or type(data.lines) ~= "table" or #data.lines < 2 then return end
  local st, loaded = {}, false
  local function add(k, v) st[k] = (st[k] or 0) + (tonumber(v) or 0); loaded = true end
  for i = 2, #data.lines do
    local t = data.lines[i] and data.lines[i].leftText
    if type(t) == "string" then
      local body = t:gsub("^Enchanted: ", "")
      body = body:match("^Equip: (.+)$") or body
      statLine(body, add)
      local arm = t:match("^(%d+) Armor$"); if arm then add("armor", arm) end
      local dps = t:match("%(([%d%.]+) damage per second%)"); if dps then add("dps", dps) end
      local low = t:lower()
      local v = low:match("increases attack power by (%d+)"); if v then add("ap", v) end
      v = low:match("damage and healing done by magical spells and effects by up to (%d+)"); if v then add("sp", v) end
      v = low:match("healing done by spells and effects by up to (%d+)"); if v then add("heal", v) end
      v = low:match("restores (%d+) mana per 5"); if v then add("mp5", v) end
      v = low:match("critical strike with spells by (%d+)%%"); if v then add("spellcrit", v)
      else v = low:match("critical strike by (%d+)%%"); if v then add("crit", v) end end
      v = low:match("hit with spells by (%d+)%%"); if v then add("spellhit", v)
      else v = low:match("chance to hit by (%d+)%%"); if v then add("hit", v) end end
      v = low:match("increased defense %+(%d+)"); if v then add("defense", v) end
      v = low:match("chance to dodge an attack by (%d+)%%") or low:match("chance to parry an attack by (%d+)%%")
        or low:match("chance to block attacks with a shield by (%d+)%%"); if v then add("avoid", v) end
      if has(t, LOADED_WORDS) then loaded = true end
    end
  end
  if loaded then return st end
end
-- weights: a table from weightsFor(), or a role name
local function scoreStats(st, w)
  if type(w) ~= "table" then w = W[w] or W.str end
  local s = 0
  for k, v in pairs(st or {}) do s = s + (w[k] or 0) * v end
  return s
end
-- score of an AH item for your spec; known = false when the game hasn't loaded the item yet
statsOf = function(key, role)
  if not C_TooltipInfo then return end
  local st
  if C_TooltipInfo.GetItemKey then
    local ok, data = pcall(C_TooltipInfo.GetItemKey, key.itemID, key.itemLevel or 0, key.itemSuffix or 0)
    if ok then st = parseStats(data) end
  end
  if not st and (key.itemSuffix or 0) == 0 and C_TooltipInfo.GetItemByID then
    local ok, data = pcall(C_TooltipInfo.GetItemByID, key.itemID)
    if ok then st = parseStats(data) end
  end
  if st then return scoreStats(st, role), true end
end
local function wornScore(slot, role)
  local low
  for _, inv in ipairs(slot.inv) do
    local sc = 0
    if GetInventoryItemLink("player", inv) and C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
      local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", inv)
      sc = ok and scoreStats(parseStats(data), role) or 0
    end
    low = (low == nil or sc < low) and sc or low
  end
  return low or 0
end

local ctx
local function keep(slot, row)
  local cur = results[slot.k]
  local function better(a, b)
    if a.weak ~= b.weak then return not a.weak end
    if a.gain ~= b.gain then return a.gain > b.gain end
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.price < b.price
  end
  if not cur or better(row, cur) then results[slot.k] = row end
end

local Next
local function onResults()
  if not current then return end
  for _, r in ipairs(C_AuctionHouse.GetBrowseResults() or {}) do
    local slot, row = fits(current.slot, r, ctx)
    if slot then keep(slot, row) end
  end
  current = nil
  if timer then timer:Cancel(); timer = nil end
  C_Timer.After(0.4, Next)
end

function Next()
  if not scanning then return end
  if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then scanning = false; Refresh(); return end
  local job = table.remove(queue, 1)
  if not job then
    if #ctx.deferred > 0 and (ctx.pass or 0) < 2 then
      ctx.pass = (ctx.pass or 0) + 1
      ctx.final = ctx.pass == 2
      local list = ctx.deferred; ctx.deferred = {}
      panel.status:SetText(("Checking stats on %d more items..."):format(#list))
      C_Timer.After(1.5, function()
        if not scanning then return end
        for _, d in ipairs(list) do
          local slot, row = fits(d.slot, d.r, ctx)
          if slot then keep(slot, row) end
        end
        Next()
      end)
      return
    end
    scanning = false; Refresh(); return
  end
  if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then
    table.insert(queue, 1, job); C_Timer.After(0.5, Next); return
  end
  current = job
  panel.status:SetText(("Searching %s...  (%d left)"):format(job.slot.label, #queue))
  local SO = Enum and Enum.AuctionHouseSortOrder
  local sorts = (SO and SO.Level) and { { sortOrder = SO.Level, reverseSort = true } } or {}
  local lvl = ctx.lvl
  local ok = pcall(C_AuctionHouse.SendBrowseQuery, { searchString = "", sorts = sorts, filters = {}, itemClassFilters = job.filters,
    minLevel = math.max(1, lvl - 10), maxLevel = lvl })
  if not ok then current = nil; C_Timer.After(0.4, Next); return end
  timer = C_Timer.NewTimer(8, function() timer = nil; if current == job then current = nil; Next() end end)
end

local function startScan()
  if not (C_AuctionHouse and C_AuctionHouse.SendBrowseQuery and C_AuctionHouse.GetBrowseResults) then
    panel.status:SetText("This auction house doesn't support searching from addons."); return
  end
  local q, cls, lvl = buildQueue()
  local spec = ns.gearCurrentSpec and ns.gearCurrentSpec() or nil
  local weapons = set(WEAPONS[cls] or {})
  local kinds = suffixList(cls, spec)
  ctx = { cls = cls, lvl = lvl, spec = spec, kinds = kinds, caster = (kinds == CASTER or kinds == HEAL), weapons = weapons, mainLoc = equipLocOf(16),
    ranged = { k = "RANGED", label = "Ranged", inv = { 18 } }, deferred = {}, pass = 0, final = false }
  ctx.role = weightsFor(cls, spec)
  ctx.ranged.have = equippedLevel(ctx.ranged); ctx.ranged.haveScore = wornScore(ctx.ranged, ctx.role)
  for _, job in ipairs(q) do job.slot.have = equippedLevel(job.slot); job.slot.haveScore = wornScore(job.slot, ctx.role) end
  wipe(results); queue = q; scanning = true
  Refresh(); Next()
end

-- ===== the panel =====
local ROWS = 14
local function money(c)
  if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then return C_CurrencyInfo.GetCoinTextureString(c) end
  return GetCoinTextureString and GetCoinTextureString(c) or tostring(c)
end
local function qualityHex(q)
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  return c and c.hex or "|cffffffff"
end

local function openRow(row)
  if not row then return end
  local ok = AuctionHouseFrame and AuctionHouseFrame.SelectBrowseResult and pcall(AuctionHouseFrame.SelectBrowseResult, AuctionHouseFrame, row.result)
  if not ok and AuctionHouseFrame and AuctionHouseFrame.SearchBar then
    local base = row.name:gsub(" of [%a' ]+$", "")
    pcall(function() AuctionHouseFrame.SearchBar:SetSearchText(base); AuctionHouseFrame.SearchBar:StartSearch() end)
  end
end

-- ===== spec picker (shared with EquipBest.lua) =====
ns.onGearSpecChanged = ns.onGearSpecChanged or {}
local function specLabel()
  local spec, manual = (ns.gearSpecState or function() end)()
  local n = ns.gearSpecNice and ns.gearSpecNice(spec) or (spec or "?")
  return "Spec: " .. n .. (manual and "" or " (auto)")
end
function ns.makeSpecPicker(parent, width)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width or 170, 20); b:SetText(specLabel())
  local menu = CreateFrame("Frame", nil, b, "BackdropTemplate")
  menu:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2); menu:SetFrameStrata("DIALOG"); menu:Hide()
  menu:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  menu:SetBackdropColor(0, 0, 0, 0.95)
  local function build()
    local opts = { { label = "Auto (from talents)", key = false } }
    for _, k in ipairs(ns.gearSpecChoices and ns.gearSpecChoices() or {}) do
      opts[#opts + 1] = { label = ns.gearSpecNice and ns.gearSpecNice(k) or k, key = k }
    end
    menu.btns = menu.btns or {}
    for i, o in ipairs(opts) do
      local mb = menu.btns[i] or CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
      menu.btns[i] = mb
      mb:SetSize((width or 170) - 12, 20); mb:SetPoint("TOP", 0, -6 - (i - 1) * 22); mb:SetText(o.label); mb:Show()
      mb:SetScript("OnClick", function() menu:Hide(); if ns.gearSpecPick then ns.gearSpecPick(o.key or nil) end end)
    end
    for i = #opts + 1, #menu.btns do menu.btns[i]:Hide() end
    menu:SetSize(width or 170, 12 + #opts * 22)
  end
  b:SetScript("OnClick", function() if menu:IsShown() then menu:Hide() else build(); menu:Show() end end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine("Which spec to pick gear for")
    GameTooltip:AddLine("Auto guesses from your talents. At low levels, or with points spread around, pick your spec here. Saved per character.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b.refresh = function() b:SetText(specLabel()) end
  table.insert(ns.onGearSpecChanged, b.refresh)
  return b
end

local reportedRows = {}
reportRow = function(row, btn)
  if not row then return end
  local k = row.key
  local id = k.itemID .. ":" .. (k.itemSuffix or 0)
  if reportedRows[id] then print(GREEN .. "Guild Board|r: already reported, thanks."); return end
  reportedRows[id] = true
  local c = ctx or {}
  local msg = ("%s %s L%d | %s | item %s il%d | score %.1f vs worn %.1f | %s"):format(c.cls or "?", c.spec or "auto", c.lvl or 0,
    row.slot.label, id, row.il or 0, row.score or 0, row.slot.haveScore or 0, (row.name or ""):sub(1, 40))
  msg = msg:gsub("[%^|\n\r]", "/"):sub(1, 140)
  local me = (ns.me and ns.me()) or UnitName("player") or "?"
  -- keep it in your own log (the maintainer's copy reads it there) and send it to the guild channel
  if ns.handlers and ns.handlers.B then pcall(ns.handlers.B, me, { ns.version and ns.version() or "?", "ah-report", 1, msg }) end
  if ns.send then pcall(ns.send, table.concat({ "B", ns.version and ns.version() or "?", "ah-report", 1, msg }, ns.SEP or "^")) end
  if btn then btn:SetText("Sent"); btn:Disable() end
  print(GREEN .. "Guild Board|r: reported " .. (row.name or "that item") .. ". Thanks, it helps fix the upgrade picks.")
end

local function makePanel()
  local p = CreateFrame("Frame", "GuildBoardAhUpgrades", AuctionHouseFrame, "BackdropTemplate")
  p:SetSize(330, 500)
  p:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 4, 0)
  p:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  p:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
  p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  p.title:SetPoint("TOPLEFT", 12, -10); p.title:SetText("Guild Board: your upgrades")
  local close = CreateFrame("Button", nil, p, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2); close:SetScript("OnClick", function() p:Hide(); db().ahUpgradesOpen = false end)
  p.scan = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  p.scan:SetSize(80, 20); p.scan:SetPoint("TOPRIGHT", -28, -8); p.scan:SetText("Search")
  p.scan:SetScript("OnClick", function() if not scanning then startScan() end end)
  p.status = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.spec = ns.makeSpecPicker(p, 200); p.spec:SetPoint("TOPLEFT", 10, -30)
  p.status:SetPoint("TOPLEFT", 12, -54); p.status:SetWidth(306); p.status:SetJustifyH("LEFT")
  p.rows = {}
  for i = 1, ROWS do
    local b = CreateFrame("Button", nil, p)
    b:SetSize(306, 26); b:SetPoint("TOPLEFT", 12, -72 - (i - 1) * 27)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b.gain = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); b.gain:SetPoint("TOPLEFT", 0, -1); b.gain:SetWidth(30); b.gain:SetJustifyH("LEFT")
    b.bar = CreateFrame("StatusBar", nil, b); b.bar:SetSize(30, 5); b.bar:SetPoint("BOTTOMLEFT", 0, 3)
    b.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar"); b.bar:SetMinMaxValues(0, 40)
    b.bar.bg = b.bar:CreateTexture(nil, "BACKGROUND"); b.bar.bg:SetAllPoints(); b.bar.bg:SetColorTexture(0.2, 0.2, 0.2, 0.8)
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.name:SetPoint("TOPLEFT", 38, -1); b.name:SetWidth(222); b.name:SetJustifyH("LEFT"); b.name:SetWordWrap(false)
    b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); b.sub:SetPoint("BOTTOMLEFT", 38, 1); b.sub:SetWidth(222); b.sub:SetJustifyH("LEFT")
    b:SetScript("OnClick", function(self) openRow(self.row) end)
    b.report = CreateFrame("Button", nil, b, "UIPanelButtonTemplate")
    b.report:SetSize(46, 18); b.report:SetPoint("RIGHT", 0, 0); b.report:SetText("Report")
    local fs = b.report:GetFontString(); if fs then fs:SetFontObject("GameFontNormalSmall") end
    b.report:SetScript("OnClick", function() reportRow(b.row, b.report) end)
    b.report:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine("Report a wrong upgrade")
      GameTooltip:AddLine("Report it when:", 1, 0.82, 0)
      GameTooltip:AddLine("- its stats don't fit your spec (Intellect on a warrior, Strength on a mage)", 1, 1, 1, true)
      GameTooltip:AddLine("- it isn't really better than what you're wearing", 1, 1, 1, true)
      GameTooltip:AddLine("- it's the wrong slot, armor type or a weapon you can't use", 1, 1, 1, true)
      GameTooltip:AddLine("Don't report:", 1, 0.82, 0)
      GameTooltip:AddLine("- a price that changed or an item that sold (the AH moves fast)", 1, 1, 1, true)
      GameTooltip:AddLine("Sends the item, its stats score, your class, spec and level to the addon maker. Nothing else.", 0.62, 0.62, 0.62, true)
      GameTooltip:Show()
    end)
    b.report:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnEnter", function(self)
      if not self.row then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      local k = self.row.key
      if not (GameTooltip.SetItemKey and pcall(GameTooltip.SetItemKey, GameTooltip, k.itemID, k.itemLevel, k.itemSuffix)) then
        GameTooltip:SetItemByID(k.itemID)
      end
      GameTooltip:AddLine("Click to open it in the auction house", 0.2, 1, 0.6)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.rows[i] = b
  end
  p.foot = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.foot:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 10); p.foot:SetWidth(306); p.foot:SetJustifyH("LEFT")
  p.foot:SetTextColor(0.62, 0.62, 0.62)
  p.foot:SetText("+N = upgrade value for your spec (attack power or spell power worth), new piece minus what you wear.")
  return p
end

function Refresh()
  if not panel then return end
  local list = {}
  for _, row in pairs(results) do list[#list + 1] = row end
  table.sort(list, function(a, b) if a.weak ~= b.weak then return not a.weak end return a.gain > b.gain end)
  for i, b in ipairs(panel.rows) do
    local row = list[i]
    b.row = row
    if row then
      local g = math.max(1, math.floor(row.gain + 0.5))
      b.gain:SetText((g >= 20 and GREEN or g >= 8 and GOLD or "|cffffffff") .. "+" .. g .. "|r")
      b.bar:SetValue(math.min(40, g))
      b.bar:SetStatusBarColor(g >= 20 and 0.2 or g >= 8 and 1 or 0.7, g >= 20 and 1 or g >= 8 and 0.82 or 0.7, g >= 20 and 0.4 or 0)
      if row.name:find("^item %d+$") then
        local info = C_AuctionHouse.GetItemKeyInfo and C_AuctionHouse.GetItemKeyInfo(row.key)
        local nm = (info and info.itemName) or (C_Item.GetItemNameByID and C_Item.GetItemNameByID(row.key.itemID))
        if nm then row.name = nm; row.quality = row.quality or (info and info.quality) end
      end
      b.name:SetText(qualityHex(row.quality) .. row.name .. "|r")
      local rid = row.key.itemID .. ":" .. (row.key.itemSuffix or 0)
      if reportedRows[rid] then b.report:SetText("Sent"); b.report:Disable() else b.report:SetText("Report"); b.report:Enable() end
      local warn = (row.qty <= 1 and "  |cffff8040last one|r" or "") .. (row.weak and "  |cff9d9d9dstamina/resist only|r" or "")
      local now = (row.slot.have or 0) > 0 and ("il " .. row.il) or ("il " .. row.il .. ", slot empty")
      b.sub:SetText(row.slot.label .. "  " .. GRAY .. now .. "|r   " .. money(row.price) .. warn)
      b:Show()
    else
      b:Hide()
    end
  end
  if scanning then return end
  if #list == 0 then
    panel.status:SetText(ctx and "No upgrades on the AH right now. Check back later." or "Click Search to find upgrades for your slots.")
  else
    panel.status:SetText(("%d upgrades found. Click one to open it."):format(#list))
  end
end

local function togglePanel()
  if not panel then panel = makePanel() end
  if panel:IsShown() then panel:Hide(); db().ahUpgradesOpen = false; return end
  panel:Show(); db().ahUpgradesOpen = true
  if ns.gearSpecNudge then pcall(ns.gearSpecNudge) end
  Refresh()
  if not scanning and not next(results) then startScan() end
end
ns.toggleAhUpgrades = togglePanel
table.insert(ns.onGearSpecChanged, function()
  if panel and panel:IsShown() and AuctionHouseFrame and AuctionHouseFrame:IsShown() and not scanning then startScan() end
end)

local button
local function addButton()
  if button or not AuctionHouseFrame then return end
  button = CreateFrame("Button", nil, AuctionHouseFrame, "UIPanelButtonTemplate")
  button:SetSize(90, 22); button:SetText("Upgrades")
  -- sits just left of the AH's Filter button so it never covers Search; top bar as a fallback
  local sb = AuctionHouseFrame.SearchBar
  local anchor = sb and (sb.FilterButton or sb.FilterDropdown)
  if anchor then
    button:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
  else
    button:SetPoint("TOPRIGHT", AuctionHouseFrame, "TOPRIGHT", -40, -2)
  end
  button:SetFrameStrata("HIGH")
  button:SetScript("OnClick", togglePanel)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Guild Board: upgrades")
    GameTooltip:AddLine("Searches the AH for gear that beats what you're wearing.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("AUCTION_HOUSE_SHOW"); ev:RegisterEvent("AUCTION_HOUSE_CLOSED")
ev:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED"); ev:RegisterEvent("AUCTION_HOUSE_BROWSE_FAILURE")
ev:RegisterEvent("ITEM_KEY_ITEM_INFO_RECEIVED"); ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
local nameTimer
ev:SetScript("OnEvent", function(_, e)
  if e == "AUCTION_HOUSE_SHOW" then
    if not (C_AuctionHouse and C_AuctionHouse.SendBrowseQuery) then return end
    C_Timer.After(0, function()
      addButton()
      wipe(results); ctx = nil
      if db().ahUpgradesOpen and not (panel and panel:IsShown()) then togglePanel() end
    end)
  elseif e == "AUCTION_HOUSE_CLOSED" then
    scanning = false; current = nil; queue = {}
    if timer then timer:Cancel(); timer = nil end
  elseif e == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
    if current then onResults() end
  elseif e == "ITEM_KEY_ITEM_INFO_RECEIVED" or e == "GET_ITEM_INFO_RECEIVED" then
    if panel and panel:IsShown() and not scanning and not nameTimer then
      nameTimer = true
      C_Timer.After(0.3, function() nameTimer = nil; Refresh() end)
    end
  elseif e == "AUCTION_HOUSE_BROWSE_FAILURE" then
    if current then current = nil; C_Timer.After(1, Next) end
  end
end)

-- shared with EquipBest.lua (bag gear check) so both judge gear the same way
ns.gearRules = { parseStats = parseStats, scoreStats = scoreStats, roleFor = roleFor, weightsFor = weightsFor, armorType = armorType, WEAPONS = WEAPONS, SHIELD_USERS = SHIELD_USERS, WAND_USERS = WAND_USERS,
  suffixList = suffixList, CASTER = CASTER, HEAL = HEAL, has = has, CASTER_WORDS = CASTER_WORDS, PHYS_WORDS = PHYS_WORDS }
