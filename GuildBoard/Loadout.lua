-- Guild Board: everything Claude needs to pick a guildie's gear upgrades and talent points from a sync alone.
--   BG = gear in your bags, BK = gear in your bank (saved when you open the bank, sent from then on):
--        armor, weapons, shields, rings, necks and trinkets, each with item ID, item level, required level,
--        name and the same stat lines GearStats sends for equipped gear.
--   TL = your talents: unspent points, spent points, and every talent you have points in (name rank/max).
-- Each is one long text split into pieces so every message stays under 165 characters:
--   <kind>^<time>^<piece>^<pieces>^<text>
-- Bag/bank text: items joined by "~", fields by "#":  itemID.suffix#ilvl#reqLevel#name#stats
-- Talent text:  unspent#spent#Name r/max~Name r/max~...
-- Sent on "Sync guild", after login, and ~15s after bags, bank or talents change. Reads only your own character.
-- (Talents use "TL" because "T" is already the party quest-share message.)

local _, ns = ...
local SEP = ns.SEP or "^"
local function db() return ns.db() end
local MSG_MAX = 165
local PIECE = MSG_MAX - 24                 -- room for "BG^1800000000^99^99^"

-- strip color codes and the characters the message format uses (^ | ~ #); stat lines keep their ";" separators
local function clean(s)
  s = tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  return (s:gsub("[%^|~#\n\r]", " "))
end

-- ===== split / join (pure, tested) =====
ns.loadoutPieces = function(text)
  local out = {}
  text = text or ""
  if text == "" then return { "" } end
  for i = 1, #text, PIECE do out[#out + 1] = text:sub(i, i + PIECE - 1) end
  return out
end

ns.loadoutParseItems = function(text)
  local items = {}
  for chunk in ((text or "") .. "~"):gmatch("([^~]*)~") do
    if chunk ~= "" then
      local id, il, req, name, stats = chunk:match("^([^#]*)#([^#]*)#([^#]*)#([^#]*)#?(.*)$")
      if id and id ~= "" then
        items[#items + 1] = { id = id, ilvl = tonumber(il) or 0, req = tonumber(req) or 0, name = name or "", stats = stats or "" }
      end
    end
  end
  return items
end

ns.loadoutParseTalents = function(text)
  local unspent, spent, rest = (text or ""):match("^(%-?%d*)#(%d*)#?(.*)$")
  local list = {}
  for t in ((rest or "") .. "~"):gmatch("([^~]*)~") do if t ~= "" then list[#list + 1] = t end end
  return { unspent = tonumber(unspent) or 0, spent = tonumber(spent) or 0, talents = list }
end

-- ===== reading items =====
local C = C_Container
local function numSlots(b)
  local f = (C and C.GetContainerNumSlots) or GetContainerNumSlots
  local ok, n = pcall(f, b); return ok and tonumber(n) or 0
end
local function slotInfo(b, s)
  if not (C and C.GetContainerItemInfo) then return nil end
  local ok, info = pcall(C.GetContainerItemInfo, b, s); return ok and type(info) == "table" and info or nil
end
local function tipLines(b, s, link)
  local out = {}
  if C_TooltipInfo then
    local ok, data = pcall(C_TooltipInfo.GetBagItem, b, s)
    if not (ok and data and data.lines and #data.lines > 0) and C_TooltipInfo.GetHyperlink then ok, data = pcall(C_TooltipInfo.GetHyperlink, link) end
    if ok and data and data.lines then for _, l in ipairs(data.lines) do out[#out + 1] = l.leftText end end
  end
  return out
end

-- gear we compare: weapons (2) and armor (4), which covers shields, rings, necks, trinkets and cloaks
local SKIP_LOC = { INVTYPE_BAG = true, INVTYPE_QUIVER = true, INVTYPE_TABARD = true, INVTYPE_BODY = true,
  INVTYPE_AMMO = true, INVTYPE_NON_EQUIP = true, INVTYPE_NON_EQUIP_IGNORE = true, [""] = true }
-- profession tools aren't gear upgrades: Skinning Knife, Mining Pick, Blacksmith Hammer, fishing poles
local TOOLS = { [7005] = true, [2901] = true, [5956] = true, [6256] = true, [6365] = true, [6366] = true, [6367] = true,
  [12225] = true, [19022] = true, [19970] = true }
local function isGear(link)
  local ok, itemID, _, _, loc, _, classID, subID = pcall(C_Item.GetItemInfoInstant, link)
  if not ok then return false end
  if TOOLS[itemID] or (classID == 2 and subID == 20) then return false end    -- 20 = fishing pole
  return (classID == 2 or classID == 4) and type(loc) == "string" and not SKIP_LOC[loc]
end

local function itemRow(b, s, info)
  local link = info.hyperlink
  local id = ns.gearIdOf and ns.gearIdOf(link) or tostring(info.itemID or 0)
  local lines = tipLines(b, s, link)
  local ilvl, req
  for _, t in ipairs(lines) do
    t = tostring(t or "")
    ilvl = ilvl or tonumber(t:match("^Item Level (%d+)"))
    req = req or tonumber(t:match("^Requires Level (%d+)"))
  end
  if not ilvl and C_Item.GetDetailedItemLevelInfo then local ok, v = pcall(C_Item.GetDetailedItemLevelInfo, link); if ok then ilvl = tonumber(v) end end
  if (not ilvl or not req) and C_Item.GetItemInfo then
    local ok, _, _, _, il, rq = pcall(C_Item.GetItemInfo, link)
    if ok then ilvl = ilvl or tonumber(il); req = req or tonumber(rq) end
  end
  local name = clean(link:match("%[(.-)%]") or lines[1] or ""):sub(1, 40)
  local stats = ns.statsFromLines and clean(ns.statsFromLines(lines)) or ""
  return table.concat({ id, ilvl or 0, req or 0, name, stats }, "#")
end

local function scanBags(bags)
  local rows, seen = {}, {}
  for _, b in ipairs(bags) do
    for s = 1, numSlots(b) do
      local info = slotInfo(b, s)
      if info and info.hyperlink and (tonumber(info.quality) or 0) >= 1 and isGear(info.hyperlink) then
        local ok, row = pcall(itemRow, b, s, info)
        if ok and row and not seen[row] then seen[row] = true; rows[#rows + 1] = row end
      end
    end
  end
  return rows
end

local BAGS = { 0, 1, 2, 3, 4 }
local function bankBags()
  local out, seen = {}, {}
  local function add(b) if b and not seen[b] and not (b >= 0 and b <= 5) then seen[b] = true; out[#out + 1] = b end end
  add(-1)
  if Enum and Enum.BagIndex then
    for k, v in pairs(Enum.BagIndex) do
      if type(v) == "number" and tostring(k):find("Bank") and not tostring(k):find("Account") then add(v) end
    end
  end
  for b = 6, 16 do add(b) end
  return out
end

-- ===== talents (C_Traits, the API WoW Forever uses) =====
local function talentText()
  if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits) then return nil end
  local configID = C_ClassTalents.GetActiveConfigID()
  if not configID then return nil end
  local cfg = C_Traits.GetConfigInfo(configID)
  if not (cfg and cfg.treeIDs) then return nil end
  local unspent, spent, list = 0, 0, {}
  for _, treeID in ipairs(cfg.treeIDs) do
    local cur = C_Traits.GetTreeCurrencyInfo and C_Traits.GetTreeCurrencyInfo(configID, treeID, false)
    for _, c in ipairs(cur or {}) do unspent = unspent + (c.quantity or 0); spent = spent + (c.spent or 0) end
    for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
      local n = C_Traits.GetNodeInfo(configID, nodeID)
      if n and (n.currentRank or 0) > 0 then
        local entryID = (n.activeEntry and n.activeEntry.entryID) or (n.entryIDs and n.entryIDs[1])
        local name
        if entryID then
          local e = C_Traits.GetEntryInfo(configID, entryID)
          local d = e and e.definitionID and C_Traits.GetDefinitionInfo(e.definitionID)
          if d then
            name = d.overrideName
            if (not name or name == "") and d.spellID then
              name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(d.spellID)) or (GetSpellInfo and GetSpellInfo(d.spellID))
            end
          end
        end
        list[#list + 1] = clean(name or ("node " .. nodeID)) .. " " .. (n.currentRank or 0) .. "/" .. (n.maxRanks or 0)
      end
    end
  end
  table.sort(list)
  return unspent .. "#" .. spent .. "#" .. table.concat(list, "~")
end

-- ===== sending =====
local last = {}
local function sendText(kind, text, force)
  if not ns.send or not text then return end
  if text == last[kind] and not force then return end
  last[kind] = text
  local ts = time()
  local parts = ns.loadoutPieces(text)
  for i, p in ipairs(parts) do
    C_Timer.After((i - 1) * 0.3, function() ns.send(table.concat({ kind, ts, i, #parts, p }, SEP)) end)
  end
  return ts
end

local function store(kind, who, ts, text)
  local d = db()
  if kind == "TL" then
    d.talents = type(d.talents) == "table" and d.talents or {}
    local t = ns.loadoutParseTalents(text); t.ts = ts
    d.talents[who] = t
  else
    local key = kind == "BK" and "bankGear" or "bagGear"
    d[key] = type(d[key]) == "table" and d[key] or {}
    d[key][who] = { ts = ts, items = ns.loadoutParseItems(text) }
  end
end

local function sendBagGear(force)
  local text = table.concat(scanBags(BAGS), "~")
  local ts = sendText("BG", text, force)
  if ts then store("BG", ns.me(), ts, text) end
end

-- the bank is only readable while it's open: remember it, and send what we remembered from then on
local function saveBankGear()
  local bags = bankBags()
  local size = 0
  for _, b in ipairs(bags) do size = size + numSlots(b) end
  if size == 0 then return end
  db().myBankGearText = table.concat(scanBags(bags), "~")
  db().myBankGearTs = time()
end
local function sendBankGear(force)
  local text = db().myBankGearText
  if type(text) ~= "string" then return end
  local ts = sendText("BK", text, force)
  if ts then store("BK", ns.me(), ts, text) end
end

local function sendTalents(force)
  local ok, text = pcall(talentText)
  if not ok or not text then return end
  local ts = sendText("TL", text, force)
  if ts then store("TL", ns.me(), ts, text) end
end

local function sendAll(force)
  ns.safe("loadout", sendTalents, force)
  C_Timer.After(4, function() ns.safe("loadout", sendBagGear, force) end)
  C_Timer.After(10, function() ns.safe("loadout", sendBankGear, force) end)
end
ns.sendLoadout = sendAll

-- ===== receiving =====
local pending = {}
local function receive(kind, sender, f)
  local ts, part, total = tonumber(f[1]) or 0, tonumber(f[2]) or 1, tonumber(f[3]) or 1
  if total < 1 or total > 80 or part < 1 or part > total then return end
  local key = kind .. ":" .. sender
  local p = pending[key]
  if not p or p.ts ~= ts then p = { ts = ts, got = 0, parts = {} }; pending[key] = p end
  if not p.parts[part] then p.parts[part] = f[4] or ""; p.got = p.got + 1 end
  if p.got < total then return end
  pending[key] = nil
  local d = db()
  local tableKey = (kind == "TL" and "talents") or (kind == "BK" and "bankGear") or "bagGear"
  local cur = type(d[tableKey]) == "table" and d[tableKey][sender]
  if cur and (cur.ts or 0) > ts then return end
  store(kind, sender, ts, table.concat(p.parts, "", 1, total))
end
ns.handlers = ns.handlers or {}
ns.handlers.BG = function(sender, f) receive("BG", sender, f) end
ns.handlers.BK = function(sender, f) receive("BK", sender, f) end
ns.handlers.TL = function(sender, f) receive("TL", sender, f) end

-- ===== wiring =====
local prevSync = ns.syncGuild
if prevSync then
  ns.syncGuild = function(...)
    C_Timer.After(20, function() sendAll(true) end)   -- after the gear and stats messages
    return prevSync(...)
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED",
  "TRAIT_CONFIG_UPDATED", "PLAYER_LEVEL_UP", "CHARACTER_POINTS_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
local started, bankOpen, wait = false, false, {}
local function later(what, fn)
  if wait[what] then return end
  wait[what] = true
  C_Timer.After(15, function()
    wait[what] = nil
    if InCombatLockdown and InCombatLockdown() then return end
    ns.safe("loadout", fn, false)
  end)
end
ev:SetScript("OnEvent", function(_, e)
  if e == "PLAYER_ENTERING_WORLD" then
    if not started then started = true; C_Timer.After(55, function() sendAll(true) end) end
    return
  end
  if e == "BANKFRAME_OPENED" then bankOpen = true; C_Timer.After(1, function() ns.safe("loadout", saveBankGear) end); later("bank", sendBankGear); return end
  if e == "BANKFRAME_CLOSED" then bankOpen = false; return end
  if not started then return end
  if e == "BAG_UPDATE_DELAYED" or e == "PLAYERBANKSLOTS_CHANGED" then
    if bankOpen then ns.safe("loadout", saveBankGear); later("bank", sendBankGear) end
    later("bags", sendBagGear)
  else
    later("talents", sendTalents)
  end
end)
