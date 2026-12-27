-- Guild Board: quest tracker controls, so you don't have to click quests one at a time.
--   Untrack all       takes every quest off the objective tracker.
--   Track this zone   tracks only the quests for the zone you're in (closest first, up to the game's limit).
--   Auto-track zone   does "Track this zone" by itself whenever you change zones. Off until you turn it on.
--   All three are on the minimap button's right-click menu. Backup commands: /gb untrack, /gb trackzone, /gb autotrack.
--   A quest belongs to the zone if it sits under that zone's header in your quest log, or the map shows it there.
--   Changes wait until you're out of combat.

local _, ns = ...
local GREEN, GRAY = "|cff33ff99", "|cff9d9d9d"
local FEATURE = "questtrack"

local function say(s) print(GREEN .. "Guild Board|r " .. s) end
local function plural(n) return n .. " quest" .. (n == 1 and "" or "s") end
-- call a game function that may be missing or may fail; nil if it did
local function try(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
end

local function modern() return C_QuestLog and C_QuestLog.GetInfo and C_QuestLog.AddQuestWatch and C_QuestLog.RemoveQuestWatch and true or false end

local function limit()
  local c = Constants and Constants.QuestWatchConsts and Constants.QuestWatchConsts.MAX_QUEST_WATCHES
  return tonumber(c) or tonumber(MAX_WATCHABLE_QUESTS) or 25
end

-- every quest in the log: { id, i = log index, title, level, zone = header it sits under, watched }
local function questLog()
  local out, zone = {}, ""
  if modern() then
    for i = 1, tonumber((C_QuestLog.GetNumQuestLogEntries())) or 0 do
      local q = C_QuestLog.GetInfo(i)
      if q and q.isHeader then zone = q.title or ""
      elseif q and q.questID and not q.isHidden then
        out[#out + 1] = { id = q.questID, i = i, title = q.title or "?", level = tonumber(q.level) or 0, zone = zone,
          watched = try(C_QuestLog.GetQuestWatchType, q.questID) ~= nil }
      end
    end
  elseif GetNumQuestLogEntries and GetQuestLogTitle then
    for i = 1, tonumber((GetNumQuestLogEntries())) or 0 do
      local title, level, _, isHeader, _, _, _, id = GetQuestLogTitle(i)
      if isHeader then zone = title or ""
      elseif title then
        out[#out + 1] = { id = id, i = i, title = title, level = tonumber(level) or 0, zone = zone,
          watched = try(IsQuestWatched, i) and true or false }
      end
    end
  end
  return out
end

local function setWatch(q, on)
  if modern() then try(on and C_QuestLog.AddQuestWatch or C_QuestLog.RemoveQuestWatch, q.id)
  else try(on and AddQuestWatch or RemoveQuestWatch, q.i) end
end

-- the zone you're in: its map id, its name, and every name its quest log header could have
local ZONE_MAP = (Enum and Enum.UIMapType and tonumber(Enum.UIMapType.Zone)) or 3
local DUNGEON_MAP = (Enum and Enum.UIMapType and tonumber(Enum.UIMapType.Dungeon)) or 4
local function here()
  local names, label = {}, nil
  local map = C_Map and try(C_Map.GetBestMapForUnit, "player")
  local info = map and try(C_Map.GetMapInfo, map)
  -- caves and small sub-maps belong to the zone above them; dungeons keep their own map
  for _ = 1, 5 do
    if not info or not info.mapType or info.mapType <= DUNGEON_MAP or not info.parentMapID or info.parentMapID == 0 then break end
    map = info.parentMapID; info = try(C_Map.GetMapInfo, map)
  end
  if info and info.mapType and info.mapType < ZONE_MAP then map, info = nil, nil end   -- only a continent or world map: too wide to use
  if info and info.name and info.name ~= "" then names[info.name:lower()] = true; label = info.name end
  local z = try(GetRealZoneText)
  if type(z) == "string" and z ~= "" then names[z:lower()] = true; label = label or z end
  return map, label, names
end

local function zoneQuests(log)
  local map, label, names = here()
  if not label then return nil end
  local onMap = {}
  local list = map and C_QuestLog and try(C_QuestLog.GetQuestsOnMap, map)
  if type(list) == "table" then for _, p in ipairs(list) do if p.questID then onMap[p.questID] = true end end end
  local out = {}
  for _, q in ipairs(log) do
    if names[q.zone:lower()] or (q.id and onMap[q.id]) then
      q.dist = q.id and C_QuestLog and tonumber((try(C_QuestLog.GetDistanceSqToQuest, q.id))) or nil
      out[#out + 1] = q
    end
  end
  -- closest first; quests the game can't measure go last, highest level first
  table.sort(out, function(a, b)
    if a.dist and b.dist and a.dist ~= b.dist then return a.dist < b.dist end
    if (a.dist ~= nil) ~= (b.dist ~= nil) then return a.dist ~= nil end
    if a.level ~= b.level then return a.level > b.level end
    return a.i < b.i
  end)
  return out, label
end

local function untrackAll()
  local n = 0
  for _, q in ipairs(questLog()) do if q.watched then setWatch(q, false); n = n + 1 end end
  say(n > 0 and ("untracked " .. plural(n) .. ".") or "nothing was tracked.")
end

local function trackZone(quiet)
  local log = questLog()
  local list, label = zoneQuests(log)
  if not list then
    if not quiet then say("can't tell which zone you're in right now, so nothing changed.") end
    return
  end
  local max, keep = limit(), {}
  for k, q in ipairs(list) do if k <= max then keep[q] = true end end
  -- free the space first, then add; quests that are already right are left alone so the tracker doesn't flicker
  for _, q in ipairs(log) do if q.watched and not keep[q] then setWatch(q, false) end end
  for k, q in ipairs(list) do if k <= max and not q.watched then setWatch(q, true) end end
  if quiet then return end
  if #list == 0 then say("you have no quests for " .. label .. ", so the tracker is empty.")
  elseif #list > max then say("tracking the closest " .. max .. " of " .. plural(#list) .. " for " .. label .. ".")
  else say("tracking " .. plural(#list) .. " for " .. label .. ".") end
end

-- ===== wait for combat to end =====
local pending
local function whenSafe(fn, quiet)
  if InCombatLockdown and InCombatLockdown() then
    pending = fn
    if not quiet then say("will do that when combat ends.") end
    return
  end
  pending = nil
  ns.safe(FEATURE, fn)
end

local function autoOn() return GuildBoardDB and GuildBoardDB.autoTrackZone == true or false end
ns.autoTrackZoneOn = autoOn
ns.untrackAllQuests = function() whenSafe(untrackAll) end
ns.trackZoneQuests = function() whenSafe(function() trackZone(false) end) end
ns.toggleAutoTrackZone = function()
  GuildBoardDB = GuildBoardDB or {}
  GuildBoardDB.autoTrackZone = not autoOn()
  if autoOn() then
    say("Auto-track zone is ON." .. GRAY .. " Your tracker follows the zone you're in.|r")
    ns.trackZoneQuests()
  else say("Auto-track zone is OFF.") end
end

local token = 0
local ev = CreateFrame("Frame")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, e)
  if e == "PLAYER_REGEN_ENABLED" then
    local fn = pending; pending = nil
    if fn then ns.safe(FEATURE, fn) end
  elseif autoOn() then
    token = token + 1
    local mine = token
    -- the map needs a moment to catch up after a zone change; only the last change in a burst counts
    C_Timer.After(1, function()
      if mine == token and autoOn() then whenSafe(function() if autoOn() then trackZone(true) end end, true) end
    end)
  end
end)
