-- Guild Board: richer gear sync, so "what is Cait wearing" and "is this an upgrade for her" can be answered
-- from the base sync alone (no extra files needed).
--   GI  = item ID (and random-suffix ID) for every equipped slot:  GI^ts^slot:itemID.suffix,slot:itemID.suffix,...
--   BI  = items in your bags worth comparing (green or better, equippable) and quest reward choices in your log:
--         BI^ts^part^total^b:itemID.suffix,q:itemID.suffix,...
--   VF  = which Guild Board pieces this client has loaded, so the board can say "Datcat has no GearStats":
--         VF^version^gearstats,bagspace,gearids,...
-- Sent on login (after the rest of the sync), on "Sync guild", and ~10s after gear or bags change.
-- Nothing here reads anything but your own character.

local _, ns = ...
local SEP = ns.SEP or "^"
local function db() return ns.db() end
local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

-- itemID.suffixID from a link ("item:12345:enchant:g1:g2:g3:g4:suffix:...")
local function idOf(link)
  if type(link) ~= "string" then return nil end
  local body = link:match("item:([%-%d:]+)")
  if not body then return nil end
  local f = {}
  for v in (body .. ":"):gmatch("([^:]*):") do f[#f + 1] = v end
  local id = tonumber(f[1])
  if not id then return nil end
  local suffix = tonumber(f[7] or "")
  return (suffix and suffix ~= 0) and (id .. "." .. suffix) or tostring(id)
end
ns.gearIdOf = idOf

-- split a list into messages that fit the game's 255-character addon limit
local function chunks(items, headLen)
  local out, cur, len = {}, {}, headLen
  for _, it in ipairs(items) do
    if len + #it + 1 > 240 and #cur > 0 then out[#out + 1] = table.concat(cur, ","); cur = {}; len = headLen end
    cur[#cur + 1] = it; len = len + #it + 1
  end
  out[#out + 1] = table.concat(cur, ",")
  return out
end

-- ===== equipped item IDs =====
local lastGI
local function sendGear(force)
  local parts = {}
  for _, s in ipairs(SLOTS) do
    local id = idOf(GetInventoryItemLink("player", s))
    parts[#parts + 1] = s .. ":" .. (id or "0")
  end
  local str = table.concat(parts, ",")
  if str == lastGI and not force then return end
  lastGI = str
  local ts = time()
  db().gearIds = db().gearIds or {}
  local mine = { ts = ts, slots = {} }
  for s, id in str:gmatch("(%d+):([%d%.]+)") do mine.slots[tonumber(s)] = id end
  db().gearIds[ns.me()] = mine
  ns.send("GI" .. SEP .. ts .. SEP .. str)
end

ns.handlers = ns.handlers or {}
ns.handlers.GI = function(sender, f)
  local ts = tonumber(f[1]) or 0
  db().gearIds = db().gearIds or {}
  local cur = db().gearIds[sender]
  if cur and (cur.ts or 0) > ts then return end
  local slots = {}
  for s, id in (f[2] or ""):gmatch("(%d+):([%d%.]+)") do slots[tonumber(s)] = id end
  db().gearIds[sender] = { ts = ts, slots = slots }
end

-- ===== bag items and quest rewards worth comparing =====
local C = C_Container
local function bagCandidates()
  local list, seen = {}, {}
  for b = 0, 4 do
    local okN, n = pcall(C and C.GetContainerNumSlots or GetContainerNumSlots, b)
    for s = 1, (okN and tonumber(n) or 0) do
      local ok, info = pcall(C.GetContainerItemInfo, b, s)
      if ok and type(info) == "table" and info.hyperlink then
        local q = tonumber(info.quality) or 0
        local okI, _, _, _, loc = pcall(C_Item.GetItemInfoInstant, info.hyperlink)
        if q >= 2 and okI and type(loc) == "string" and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP_IGNORE"
           and loc ~= "INVTYPE_BAG" and loc ~= "INVTYPE_QUIVER" and loc ~= "INVTYPE_TABARD" and loc ~= "INVTYPE_BODY" then
          local id = idOf(info.hyperlink)
          if id and not seen["b" .. id] then seen["b" .. id] = true; list[#list + 1] = "b:" .. id end
        end
      end
    end
  end
  -- quest reward choices in your log (only the ones you'd pick from)
  if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and GetNumQuestLogChoices and GetQuestLogItemLink then
    local prev = C_QuestLog.GetSelectedQuest and C_QuestLog.GetSelectedQuest()
    local okE, n = pcall(C_QuestLog.GetNumQuestLogEntries)
    for i = 1, (okE and tonumber(n) or 0) do
      local okQ, qid = pcall(C_QuestLog.GetQuestIDForLogIndex, i)
      if okQ and qid and qid > 0 then
        pcall(C_QuestLog.SetSelectedQuest, qid)
        local okC, nc = pcall(GetNumQuestLogChoices, qid, true)
        for c = 1, (okC and tonumber(nc) or 0) do
          local okL, link = pcall(GetQuestLogItemLink, "choice", c)
          local id = okL and idOf(link)
          if id and not seen["q" .. id] then seen["q" .. id] = true; list[#list + 1] = "q:" .. id end
        end
      end
    end
    if prev then pcall(C_QuestLog.SetSelectedQuest, prev) end
  end
  return list
end

local lastBI
local function sendBags(force)
  local list = bagCandidates()
  local key = table.concat(list, ",")
  if key == lastBI and not force then return end
  lastBI = key
  local ts = time()
  db().compareItems = db().compareItems or {}
  db().compareItems[ns.me()] = { ts = ts, items = list }
  local parts = chunks(list, 30)
  for i, p in ipairs(parts) do
    C_Timer.After((i - 1) * 1.5, function() ns.send(table.concat({ "BI", ts, i, #parts, p }, SEP)) end)
  end
end

local pendingBI = {}
ns.handlers.BI = function(sender, f)
  local ts, part, total = tonumber(f[1]) or 0, tonumber(f[2]) or 1, tonumber(f[3]) or 1
  local p = pendingBI[sender]
  if not p or p.ts ~= ts then p = { ts = ts, got = 0, items = {} }; pendingBI[sender] = p end
  for it in (f[4] or ""):gmatch("[bq]:[%d%.]+") do p.items[#p.items + 1] = it end
  p.got = p.got + 1
  if p.got >= total then
    db().compareItems = db().compareItems or {}
    db().compareItems[sender] = { ts = ts, items = p.items }
    pendingBI[sender] = nil
  end
end

-- ===== which pieces are loaded =====
local function myVersion()
  local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local v = get and get("GuildBoard", "Version"); return type(v) == "string" and v or "?"
end
local function flags()
  local h = ns.handlers or {}
  local f = { "gearids" }
  if h.I then f[#f + 1] = "gearstats" end
  if h.BS then f[#f + 1] = "bagspace" end
  if h.H then f[#f + 1] = "hearths" end
  if ns.toggleTracker then f[#f + 1] = "tracker" end
  if h.BG then f[#f + 1] = "baggear" end
  if h.TL then f[#f + 1] = "talents" end
  if h.LN then f[#f + 1] = "notes" end
  return table.concat(f, ",")
end
local function sendFlags()
  local v, fl = myVersion(), flags()
  db().modules = db().modules or {}
  db().modules[ns.me()] = { v = v, flags = fl, ts = time() }
  ns.send(table.concat({ "VF", v, fl }, SEP))
end
ns.handlers.VF = function(sender, f)
  db().modules = db().modules or {}
  db().modules[sender] = { v = f[1] or "?", flags = f[2] or "", ts = time() }
end

local function sendAll(force)
  ns.safe("gearids", sendGear, force)
  C_Timer.After(3, function() ns.safe("gearids", sendBags, force) end)
  C_Timer.After(6, function() ns.safe("gearids", sendFlags) end)
end

-- ===== wiring =====
local prevMore = ns.broadcastMore
ns.broadcastMore = function()
  if prevMore then prevMore() end
  C_Timer.After(15, function() sendAll(true) end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
pcall(ev.RegisterEvent, ev, "BAG_UPDATE_DELAYED")
pcall(ev.RegisterEvent, ev, "QUEST_ACCEPTED")
pcall(ev.RegisterEvent, ev, "QUEST_TURNED_IN")
local pending, started
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_ENTERING_WORLD" then
    if not started then started = true; C_Timer.After(40, function() sendAll(true) end) end
    return
  end
  if not started or pending then return end
  pending = true
  C_Timer.After(10, function()
    pending = nil
    if InCombatLockdown and InCombatLockdown() then return end   -- after the fight is fine
    ns.safe("gearids", sendGear, false)
    if event ~= "PLAYER_EQUIPMENT_CHANGED" then ns.safe("gearids", sendBags, false) end
  end)
end)
