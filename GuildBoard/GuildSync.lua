-- Guild Board: small things every guildie's addon shares about its own character.
--   ZR = rested XP (Blexas). Data only, for another addon to read: GuildBoardDB.rested[name]. Nothing on screen.
--   LG = Legacy points and perks (Blexas): GuildBoardDB.legacy[name].
--   LP = "I just earned a Legacy point" (Blexas), shown with the ding alerts.
--   AC = which characters are on one account (jspaceman), so alts sit under one player. /gb hidealts to opt out.
--   DQ = quests in the log that belong to a dungeon (jspaceman).
-- Nothing is sent from inside a dungeon or raid: it is read fresh and sent after you leave.
-- The newest copy (by the owner's own clock) always wins, and offline guildies keep their last one.

local _, ns = ...
local SEP = ns.SEP or "^"
local function db() return ns.db() end
local function tbl(k) local d = db(); if type(d[k]) ~= "table" then d[k] = {} end return d[k] end

function ns.try(fn, ...)           -- call a game function that may be missing or may fail; nil if it did
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c = pcall(fn, ...)
  if ok then return a, b, c end
end
local try = ns.try
function ns.inInstance() local yes = try(IsInInstance); return yes and true or false end
local function goodTs(ts) return ts and ts > 0 and ts <= time() + 3600 end    -- a wrong clock can't lock in old data

-- ===== rested XP =====
local function maxLevel() return tonumber((try(GetMaxLevelForPlayerExpansion))) or 60 end
local function readRested()
  local level = tonumber((UnitLevel("player"))) or 0
  if level < 1 then return end
  local r = { level = level, xp = 0, xpMax = 0, rested = 0, resting = try(IsResting) and true or false, ts = time() }
  if level < maxLevel() then
    r.xp, r.xpMax = tonumber((UnitXP("player"))) or 0, tonumber((UnitXPMax("player"))) or 0
    if r.xpMax <= 0 then return end                       -- not loaded yet: keep what we had
    r.rested = tonumber((GetXPExhaustion())) or 0
  end
  return r
end
local lastRested = 0
local function saveRested() local r = readRested(); if r then tbl("rested")[ns.me()] = r end return r end
local function sendRested()
  if ns.featureOff("rested") or ns.inInstance() then return end
  local r = saveRested(); if not r then return end
  lastRested = GetTime()
  ns.send(table.concat({ "ZR", r.ts, r.level, r.xp, r.xpMax, r.rested, r.resting and 1 or 0 }, SEP))
end
ns.handlers.ZR = function(sender, f)
  local ts, level, xp, xpMax, rested = tonumber(f[1]), tonumber(f[2]), tonumber(f[3]), tonumber(f[4]), tonumber(f[5])
  if not (goodTs(ts) and level and xp and xpMax and rested) then return end
  local cur = tbl("rested")[sender]
  if type(cur) == "table" and (cur.ts or 0) > ts then return end
  tbl("rested")[sender] = { level = level, xp = xp, xpMax = xpMax, rested = rested, resting = f[6] == "1", ts = ts }
end

-- ===== long texts, split into pieces: KIND^time^piece^pieces^text =====
local function sendLong(kind, ts, text)
  local parts = ns.loadoutPieces(text)
  for i, p in ipairs(parts) do ns.send(table.concat({ kind, ts, i, #parts, p }, SEP)) end
end
local pending = {}
local function joinLong(kind, sender, f)       -- returns ts, text once every piece is here
  local ts, part, total = tonumber(f[1]), tonumber(f[2]) or 1, tonumber(f[3]) or 1
  if not goodTs(ts) or total < 1 or total > 20 or part < 1 or part > total then return end
  local key = kind .. ":" .. sender
  local p = pending[key]
  if not p or p.ts ~= ts then p = { ts = ts, got = 0, parts = {} }; pending[key] = p end
  if not p.parts[part] then p.parts[part] = f[4] or ""; p.got = p.got + 1 end
  if p.got < total then return end
  pending[key] = nil
  return ts, table.concat(p.parts, "", 1, total)
end

-- ===== Legacy =====
local FACTION, TREES = 2802, { 1187, 1188, 1189 }        -- Professions, Adventure, Resourcefulness
ns.traitName = function(cfg, nodeID, info)
  local n = info or try(C_Traits and C_Traits.GetNodeInfo, cfg, nodeID)
  local entry = n and ((n.activeEntry and n.activeEntry.entryID) or (n.entryIDs and n.entryIDs[1]))
  local e = entry and try(C_Traits.GetEntryInfo, cfg, entry)
  local d = e and e.definitionID and try(C_Traits.GetDefinitionInfo, e.definitionID)
  if not d then return nil end
  if d.overrideName and d.overrideName ~= "" then return d.overrideName end
  return d.spellID and (try(C_Spell and C_Spell.GetSpellName, d.spellID) or try(GetSpellInfo, d.spellID)) or nil
end
ns.legacyPerkName = function(nodeID)
  if not C_Traits then return nil end
  for _, t in ipairs(TREES) do
    local cfg = try(C_Traits.GetConfigIDByTreeID, t)
    for _, id in ipairs(cfg and try(C_Traits.GetTreeNodes, t) or {}) do
      if id == nodeID then return ns.traitName(cfg, nodeID) end
    end
  end
end
local function earnedNow() local n = tonumber((try(C_MajorFactions and C_MajorFactions.GetCurrentRenownLevel, FACTION))); return n and n > 0 and n or nil end
local function readLegacy()
  local earned = earnedNow()
  if not earned or not C_Traits then return end
  local out = { earned = earned, perks = {}, ts = time() }
  for _, t in ipairs(TREES) do
    local cfg = try(C_Traits.GetConfigIDByTreeID, t)
    if not cfg or try(C_Traits.ConfigHasStagedChanges, cfg) then return end    -- not loaded, or still picking perks
    if t == TREES[1] then                                                      -- spent here is the total of all three trees
      local cur = (try(C_Traits.GetTreeCurrencyInfo, cfg, t, true) or {})[1]
      if not cur then return end
      out.unspent, out.spent, out.cap = cur.quantity or 0, cur.spent or 0, cur.maxQuantity or 0
    end
    for _, id in ipairs(try(C_Traits.GetTreeNodes, t) or {}) do
      local n = try(C_Traits.GetNodeInfo, cfg, id)
      if n and (n.currentRank or 0) > 0 then out.perks[id] = n.currentRank end
    end
  end
  return out
end
ns.legacyText = function(l)
  local p = {}
  for id, rank in pairs(l.perks) do p[#p + 1] = { id, rank } end
  table.sort(p, function(a, b) return a[1] < b[1] end)
  for i, x in ipairs(p) do p[i] = x[1] .. ":" .. x[2] end
  return table.concat({ l.earned, l.spent, l.unspent, l.cap, table.concat(p, "~") }, "#")
end
ns.legacyParse = function(text)
  local e, s, u, c, rest = tostring(text):match("^(%d+)#(%d+)#(%d+)#(%d+)#(.*)$")
  if not e or tonumber(e) == 0 then return end
  local l = { earned = tonumber(e), spent = tonumber(s), unspent = tonumber(u), cap = tonumber(c), perks = {} }
  for id, rank in rest:gmatch("(%d+):(%d+)") do l.perks[tonumber(id)] = tonumber(rank) end
  return l
end
local lastLegacy
local function sendLegacy(force)
  if ns.featureOff("legacy") or ns.inInstance() then return end
  local l = readLegacy(); if not l then return end
  local text = ns.legacyText(l)
  if text == lastLegacy and not force then return end
  lastLegacy = text
  tbl("legacy")[ns.me()] = l
  sendLong("LG", l.ts, text)
end
ns.handlers.LG = function(sender, f)
  local ts, text = joinLong("LG", sender, f)
  local l = ts and ns.legacyParse(text)
  if not l then return end
  local cur = tbl("legacy")[sender]
  if type(cur) == "table" and (cur.ts or 0) > ts then return end
  l.ts = ts; tbl("legacy")[sender] = l
  if ns.guildViewRefresh then ns.guildViewRefresh() end
end

-- a new Legacy point: tell the guild once. Legacy is account-wide, so the last number is kept per account.
local function checkPoint()
  if ns.featureOff("legacy") or ns.inInstance() then return end     -- picked up again when you leave
  local now, old = earnedNow(), tonumber(db().legacyEarned)
  if not now then return end
  db().legacyEarned = now
  if old and now > old then ns.send(table.concat({ "LP", now, now - old }, SEP)) end
end
local pointQ, pointWait = {}, false
ns.handlers.LP = function(sender, f)
  local n = tonumber(f[1])
  if not n or n < 1 or n > 1000 or not (ns.dingAlertsOn and ns.dingAlertsOn()) then return end
  for _, who in ipairs(pointQ) do if who == sender then return end end
  pointQ[#pointQ + 1] = sender
  if pointWait then return end
  pointWait = true
  C_Timer.After(10, function()                                      -- several people in one dungeon make one line
    pointWait = false
    local names = {}
    for _, who in ipairs(pointQ) do names[#names + 1] = who == ns.me() and "You" or ns.display(who) end
    pointQ = {}
    ns.announce(table.concat(names, ", ") .. " earned a Legacy point!")
  end)
end
ns.announce = function(msg)          -- popup across the top plus a chat line, same look as the ding alerts
  if RaidNotice_AddMessage and RaidWarningFrame then RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo and ChatTypeInfo.GUILD or { r = 0.25, g = 1, b = 0.25 }) end
  print("|cff33ff99Guild Board|r: " .. msg)
end

-- ===== alts: the characters on this account that are in this guild =====
local lastAlts
local function sendAlts(force)
  if ns.featureOff("alts") or ns.inInstance() then return end
  local guild = try(GetGuildInfo, "player")
  if not guild then return end
  local _, class = UnitClass("player")
  tbl("myChars")[ns.me()] = { class = class, level = UnitLevel("player") or 0, guild = guild, ts = time() }
  local p = {}
  for k, c in pairs(tbl("myChars")) do
    if type(c) == "table" and c.guild == guild and (k == ns.me() or not db().hideAlts) then p[#p + 1] = k .. ":" .. tostring(c.class) .. ":" .. (c.level or 0) end
  end
  table.sort(p)
  local text = table.concat(p, ";")
  if text == lastAlts and not force then return end
  lastAlts = text
  sendLong("AC", time(), text)
end
ns.handlers.AC = function(sender, f)
  local ts, text = joinLong("AC", sender, f)
  if not ts then return end
  local chars = {}
  for k, class, level in text:gmatch("([^:;]+):(%u+):(%d+)") do chars[k] = { class = class, level = tonumber(level) } end
  if not chars[sender] then return end                 -- you can only speak for an account you're on
  local cur = tbl("altGroups")[sender]
  if type(cur) == "table" and (cur.ts or 0) > ts then return end
  tbl("altGroups")[sender] = { ts = ts, chars = chars }
  if ns.guildViewRefresh then ns.guildViewRefresh() end
end
ns.toggleHideAlts = function()
  db().hideAlts = not db().hideAlts or nil
  print("|cff33ff99Guild Board|r " .. (db().hideAlts and "your alts are hidden from the guild's list." or "your alts show under you in the guild's list again."))
  sendAlts(true)
end

-- ===== dungeon quests =====
-- dungeons with several wings share one quest log header, so they're one entry here
local WINGS = { Scarlet = "Scarlet Monastery", ["Dire Maul"] = "Dire Maul", Spire = "Blackrock Spire", Stratholme = "Stratholme" }
ns.dungeonGroups = function()
  if ns._dgroups then return ns._dgroups end
  local list, byWord = {}, {}
  for _, d in ipairs(ns.dungeonList or {}) do
    local g = byWord[d[5]]
    if not g then
      g = { key = d[1], name = WINGS[d[5]] or d[2], lo = d[3], hi = d[4], word = d[5] }
      byWord[d[5]] = g; list[#list + 1] = g
    else g.lo, g.hi = math.min(g.lo, d[3]), math.max(g.hi, d[4]) end
  end
  ns._dgroups = list
  return list
end
ns.dungeonForHeader = function(h)
  h = tostring(h or "")
  if h == "" or h:find("Ahn'Qiraj", 1, true) then return end
  for _, g in ipairs(ns.dungeonGroups()) do if h == g.name then return g end end
  for _, g in ipairs(ns.dungeonGroups()) do if h:find(g.word, 1, true) then return g end end
end
local function dungeonQuestText()
  local by, zone = {}, ""
  local function add(id, done)
    local g = ns.dungeonForHeader(zone)
    if g and id then by[g.key] = by[g.key] or {}; table.insert(by[g.key], { id, done }) end
  end
  if C_QuestLog and C_QuestLog.GetInfo and C_QuestLog.GetNumQuestLogEntries then
    for i = 1, tonumber((C_QuestLog.GetNumQuestLogEntries())) or 0 do
      local q = C_QuestLog.GetInfo(i)
      if q and q.isHeader then zone = q.title or "" elseif q and q.questID and not q.isHidden then add(q.questID, try(C_QuestLog.IsComplete, q.questID)) end
    end
  elseif GetNumQuestLogEntries and GetQuestLogTitle then
    for i = 1, tonumber((GetNumQuestLogEntries())) or 0 do
      local title, _, _, isHeader, _, complete, _, id = GetQuestLogTitle(i)
      if isHeader then zone = title or "" else add(id, complete == 1 or complete == true) end
    end
  end
  local p = {}
  for key, list in pairs(by) do
    table.sort(list, function(a, b) return a[1] < b[1] end)
    for i, x in ipairs(list) do list[i] = x[1] .. (x[2] and "!" or "") end
    p[#p + 1] = key .. ":" .. table.concat(list, ".")
  end
  table.sort(p)
  return table.concat(p, ",")
end
local lastDQ
local function storeDQ(who, ts, level, text)
  local d = {}
  for key, ids in text:gmatch("(%u+):([%d%.!]+)") do
    local q = {}
    for id, done in ids:gmatch("(%d+)(!?)") do q[#q + 1] = { id = tonumber(id), done = done == "!" } end
    d[key] = q
  end
  tbl("dungeonQuests")[who] = { ts = ts, level = level, d = d }
end
local function sendDQ(force)
  if ns.featureOff("dungeonquests") or ns.inInstance() then return end
  local text, level = dungeonQuestText(), UnitLevel("player") or 0
  if text .. level == lastDQ and not force then return end
  lastDQ = text .. level
  local ts = time()
  storeDQ(ns.me(), ts, level, text)
  sendLong("DQ", ts, level .. "#" .. text)
end
ns.handlers.DQ = function(sender, f)
  local ts, text = joinLong("DQ", sender, f)
  local level, rest = tostring(text or ""):match("^(%d+)#(.*)$")
  if not ts or not level then return end
  local cur = tbl("dungeonQuests")[sender]
  if type(cur) == "table" and (cur.ts or 0) > ts then return end
  storeDQ(sender, ts, tonumber(level), rest)
  if ns.guildViewRefresh then ns.guildViewRefresh() end
end

-- ===== when to send =====
local function sendAll()
  ns.safe("rested", sendRested)
  ns.safe("legacy", checkPoint); ns.safe("legacy", sendLegacy, true)
  ns.safe("alts", sendAlts, true)
  ns.safe("dungeonquests", sendDQ, true)
end
local prevSync = ns.syncGuild
if prevSync then ns.syncGuild = function(...) C_Timer.After(6, sendAll); return prevSync(...) end end

local waiting = {}
local function later(key, secs, feature, fn)      -- many events in a row become one send
  if waiting[key] then return end
  waiting[key] = true
  C_Timer.After(secs, function() waiting[key] = nil; ns.safe(feature, fn) end)
end
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "PLAYER_UPDATE_RESTING", "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP",
  "TRAIT_CONFIG_UPDATED", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "QUEST_LOG_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
local started, wasInside = false, false
ev:SetScript("OnEvent", function(_, e, a1)
  if e == "PLAYER_ENTERING_WORLD" then
    local inside = ns.inInstance()
    if not started then started = true; C_Timer.After(40, sendAll)
    elseif wasInside and not inside then C_Timer.After(8, sendAll) end       -- fresh copy after a dungeon
    wasInside = inside
  elseif e == "PLAYER_LOGOUT" then ns.safe("rested", saveRested)             -- the most accurate one; can't be sent any more
  elseif not started then return
  elseif e == "PLAYER_UPDATE_RESTING" then later("rest", 2, "rested", sendRested)
  elseif e == "PLAYER_XP_UPDATE" or e == "UPDATE_EXHAUSTION" then
    later("xp", math.max(2, 300 - (GetTime() - lastRested)), "rested", sendRested)     -- at most every 5 minutes
  elseif e == "PLAYER_LEVEL_UP" then later("alts", 5, "alts", sendAlts); later("dq", 15, "dungeonquests", sendDQ)
  elseif e == "TRAIT_CONFIG_UPDATED" then later("legacy", 15, "legacy", sendLegacy)
  elseif e == "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" then
    if a1 == nil or a1 == FACTION then later("point", 3, "legacy", checkPoint); later("legacy", 15, "legacy", sendLegacy) end
  elseif e == "QUEST_LOG_UPDATE" then later("dq", 20, "dungeonquests", sendDQ) end
end)
