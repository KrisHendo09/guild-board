-- Guild Board: shares the stats of your equipped gear with the guild (not just item levels),
-- so the board can compare an item stat-for-stat against what someone is wearing.
-- Sends on "Sync guild", 30s after login, and for any slot you change. One short message per slot.
-- (Built by another chat Nov 29; reviewed by the addon dev chat: own gear only, messages trimmed to fit 255 chars.)

local _, ns = ...
local SEP = ns.SEP or "^"
local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

local function db() return ns.db() end

local function clean(s)
  return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%^|\n\r;]", " "))
end

local scan
local function tipLines(slot)
  local out = {}
  if C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
    local data = C_TooltipInfo.GetInventoryItem("player", slot)
    for _, line in ipairs((data and data.lines) or {}) do out[#out + 1] = line.leftText end
    if #out > 0 then return out end
  end
  scan = scan or CreateFrame("GameTooltip", "GuildBoardStatScan", nil, "GameTooltipTemplate")
  scan:SetOwner(UIParent, "ANCHOR_NONE")
  scan:ClearLines()
  scan:SetInventoryItem("player", slot)
  for i = 1, scan:NumLines() do
    local fs = _G["GuildBoardStatScanTextLeft" .. i]
    out[#out + 1] = fs and fs:GetText()
  end
  scan:Hide()
  return out
end

-- keep only the lines that matter for comparing: stats, armor, weapon damage/speed, equip effects
-- (shared: Loadout.lua uses the same format for gear in bags and the bank)
local function statsFromLines(lines)
  local keep = {}
  for i, t in ipairs(lines or {}) do
    t = clean(t)
    if i > 1 and t ~= "" and (t:match("^%+%d") or t:match("^%-%d") or t:match("Armor$") or t:match("Block$")
      or t:match("Damage") or t:match("damage per second") or t:match("^Speed") or t:match("^Equip:")
      or t:match("^Chance on hit:") or t:match("^Use:")) then
      t = t:gsub("^Equip: ", "E:"):gsub("Increases ", "+"):gsub(" by up to ", " "):gsub(" by ", " ")
      keep[#keep + 1] = t:sub(1, 70)
    end
  end
  return table.concat(keep, ";"):sub(1, 190)
end
ns.statsFromLines = statsFromLines
ns.gearStatClean = clean
local function statString(slot) return statsFromLines(tipLines(slot)) end

local function slotPayload(slot)
  local link = GetInventoryItemLink("player", slot)
  if not link then return slot .. SEP .. "0" .. SEP .. "" .. SEP .. "" end
  local id = link:match("item:(%d+)") or "0"
  local name = clean(link:match("%[(.-)%]") or "")
  local head = slot .. SEP .. id .. SEP .. name:sub(1, 45) .. SEP
  -- the whole message ("I^<time>^" + this) must stay under the game's 255-character addon limit, or it's dropped
  return head .. statString(slot):sub(1, math.max(0, 236 - #head))
end

local last = {}
local function sendSlots(force, only)
  if not ns.send then return end
  local ts = time()
  local mine = (db().gearStats or {})
  db().gearStats = mine
  local me = ns.me()
  mine[me] = mine[me] or {}
  local n = 0
  for _, s in ipairs(only or SLOTS) do
    local ok, p = pcall(slotPayload, s)
    if ok and p and (force or last[s] ~= p) then
      last[s] = p
      local f = { strsplit(SEP, p) }
      mine[me][s] = { id = tonumber(f[2]) or 0, name = f[3], stats = f[4], ts = ts }
      n = n + 1
      C_Timer.After(n * 0.4, function() ns.send("I" .. SEP .. ts .. SEP .. p) end)
    end
  end
end

ns.handlers = ns.handlers or {}
ns.handlers.I = function(sender, f)
  local ts, slot = tonumber(f[1]) or 0, tonumber(f[2])
  if not slot then return end
  db().gearStats = db().gearStats or {}
  local who = db().gearStats[sender] or {}
  db().gearStats[sender] = who
  local cur = who[slot]
  if cur and (cur.ts or 0) > ts then return end
  who[slot] = { id = tonumber(f[3]) or 0, name = f[4] or "", stats = f[5] or "", ts = ts }
end

-- "Sync guild" also sends full gear stats
local orig = ns.syncGuild
if orig then
  ns.syncGuild = function(...)
    pcall(sendSlots, true)
    return orig(...)
  end
end

local INV = {}
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
local pending
ev:SetScript("OnEvent", function(_, e, slot)
  if e == "PLAYER_LOGIN" then
    C_Timer.After(30, function() pcall(sendSlots, false) end)
  elseif slot then
    INV[slot] = true
    if pending then return end
    pending = true
    C_Timer.After(10, function()
      pending = nil
      local only = {}
      for s in pairs(INV) do only[#only + 1] = s end
      wipe(INV)
      pcall(sendSlots, false, only)
    end)
  end
end)
