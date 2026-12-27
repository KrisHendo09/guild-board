-- Guild Board: the Guild window. Right-click the minimap button > Alts, dungeons, Legacy (or /gb alts, /gb dq, /gb legacy).
--   Alts            every player with their alts under them, filtered by level range (jspaceman).
--   Dungeon quests  who has quests for each dungeon and is about the right level, one line per player (jspaceman).
--   Legacy          points earned, spent and unspent; hover for perks (Blexas).
-- Players are grouped by what their own addon says is on their account, then by guild notes like "Kris alt".

local _, ns = ...
local GREEN, GRAY, GOLD, WHITE = "|cff33ff99", "|cff9d9d9d", "|cffffd100", "|cffffffff"
local try = ns.try
local function db() return ns.db() end
local function tbl(k) local t = db()[k]; return type(t) == "table" and t or {} end

-- ===== the data, all in one place: key = first name, as everywhere else =====
local function people()
  local p = {}
  local function get(k) if not p[k] then p[k] = { key = k, level = 0 } end return p[k] end
  local roster = ns.guildRoster and ns.guildRoster() or {}
  local any = next(roster) ~= nil
  for name, r in pairs(roster) do
    local e = get(ns.canon(name)); e.level, e.class, e.online, e.away, e.inGuild = r.level or 0, r.classFile, r.online, r.daysAway, true
  end
  local function fill(k, level, class)
    if any and not p[k] then return end                -- left the guild
    local e = get(k)
    if (tonumber(level) or 0) > e.level then e.level = tonumber(level) end
    e.class = e.class or class
  end
  for k, m in pairs(tbl("members")) do fill(k, m.level) end
  for _, g in pairs(tbl("altGroups")) do for k, c in pairs(type(g) == "table" and g.chars or {}) do fill(k, c.level, c.class) end end
  fill(ns.me(), UnitLevel("player"), select(2, UnitClass("player")))
  return p
end

-- players: { { main, alts... }, ... }, highest level character first
ns.guildPlayers = function(p)
  p = p or people()
  local parent = {}
  local function root(k) while parent[k] and parent[k] ~= k do k = parent[k] end return k end
  local function join(a, b) a, b = root(a), root(b); if a ~= b then parent[b] = a end end
  for who, g in pairs(tbl("altGroups")) do
    if p[who] and type(g) == "table" then for k in pairs(g.chars or {}) do if p[k] then join(who, k) end end end
  end
  if ns.mainOf then
    for k in pairs(p) do local m = try(ns.mainOf, k); m = m and ns.canon(m); if m and p[m] then join(m, k) end end
  end
  local by, out = {}, {}
  for k, e in pairs(p) do
    local r = root(k)
    if not by[r] then by[r] = {}; out[#out + 1] = by[r] end
    table.insert(by[r], e)
  end
  local function better(a, b) if a.level ~= b.level then return a.level > b.level end return a.key < b.key end
  for _, g in ipairs(out) do table.sort(g, better) end
  table.sort(out, function(a, b) return better(a[1], b[1]) end)
  return out
end

local function className(token)
  return token and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token]) or (token:sub(1, 1) .. token:sub(2):lower())) or "?"
end
local function colored(e)
  local c = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
  local name = ns.display(e.key)
  if c and c.r then name = string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, name) end
  return name
end
local function ago(ts)
  local s = time() - (tonumber(ts) or 0)
  if s < 3600 then return math.max(1, math.floor(s / 60)) .. " min ago" elseif s < 172800 then return math.floor(s / 3600) .. " hours ago" end
  return math.floor(s / 86400) .. " days ago"
end

-- ===== the three lists: each returns rows { text, tip = { lines } } =====
local RANGES = { { "All levels", 1, 99 }, { "1-19", 1, 19 }, { "20-29", 20, 29 }, { "30-39", 30, 39 }, { "40-49", 40, 49 }, { "50-60", 50, 60 } }
local state = { tab = "alts", range = 1, all = false, unspent = false }

local function altRows()
  local rows, r = {}, RANGES[state.range]
  for _, g in ipairs(ns.guildPlayers()) do
    local shown = 0
    for i, e in ipairs(g) do
      if e.level >= r[2] and e.level <= r[3] then
        local lead = ""
        if i > 1 then lead = shown > 0 and "     " or (GRAY .. "(" .. ns.display(g[1].key) .. "'s alt)|r ") end
        shown = shown + 1
        local spot = ns.mapSpots and ns.mapSpots[e.key]
        local where = e.online and (spot and spot.inside and (GREEN .. "  In: " .. spot.inside .. "|r") or (GREEN .. "  online|r")) or ""
        rows[#rows + 1] = { lead .. colored(e) .. " " .. e.level .. " " .. className(e.class) .. where }
      end
    end
  end
  if #rows == 0 then rows[1] = { GRAY .. "Nobody in that level range.|r" } end
  return rows
end

local function questTitle(id)
  local t = C_QuestLog and try(C_QuestLog.GetTitleForQuestID, id)
  if not t and C_QuestLog then try(C_QuestLog.RequestLoadQuestByID, id) end
  return t or ("Quest " .. id)
end
local function dungeonRows()
  local p = people()
  local players, dq, rows = ns.guildPlayers(p), tbl("dungeonQuests"), {}
  for _, d in ipairs(ns.dungeonGroups()) do
    local lines = {}
    for _, g in ipairs(players) do
      local parts, tip = {}, {}
      for _, e in ipairs(g) do
        local q = type(dq[e.key]) == "table" and dq[e.key].d and dq[e.key].d[d.key]
        if q and #q > 0 and (state.all or (e.level >= d.lo - 2 and e.level <= d.hi + 3)) then
          local done = 0
          tip[#tip + 1] = ns.display(e.key) .. " (" .. ago(dq[e.key].ts) .. ")"
          for _, x in ipairs(q) do
            if x.done then done = done + 1 end
            tip[#tip + 1] = "   " .. questTitle(x.id) .. (x.done and (GREEN .. "  done|r") or "")
          end
          parts[#parts + 1] = colored(e) .. " " .. e.level .. " (" .. #q .. (done > 0 and (", " .. done .. " done") or "") .. ")"
        end
      end
      if #parts > 0 then lines[#lines + 1] = { "     " .. table.concat(parts, ",  "), tip = tip } end
    end
    if #lines > 0 then
      rows[#rows + 1] = { GOLD .. d.name .. "|r " .. GRAY .. d.lo .. "-" .. d.hi .. ", " .. #lines .. (#lines == 1 and " player|r" or " players|r") }
      for _, l in ipairs(lines) do rows[#rows + 1] = l end
    end
  end
  if #rows == 0 then rows[1] = { GRAY .. "No dungeon quests shared yet. Guildies need this version of Guild Board.|r" } end
  return rows
end

local function legacyRows()
  local known, unknown = {}, {}
  local leg = tbl("legacy")
  for k, e in pairs(people()) do
    local l = leg[k]
    if type(l) == "table" and l.earned then
      if not state.unspent or (l.unspent or 0) > 0 then known[#known + 1] = { e, l } end
    elseif not state.unspent and tbl("members")[k] then unknown[#unknown + 1] = e end
  end
  table.sort(known, function(a, b) if a[2].earned ~= b[2].earned then return a[2].earned > b[2].earned end return a[1].key < b[1].key end)
  table.sort(unknown, function(a, b) return a.key < b.key end)
  local rows = {}
  for _, x in ipairs(known) do
    local l = x[2]
    rows[#rows + 1] = { colored(x[1]) .. "   Legacy " .. l.earned .. " | " .. l.spent .. " spent | " .. ((l.unspent or 0) > 0 and GREEN or "") .. l.unspent .. " unspent" .. ((l.unspent or 0) > 0 and "|r" or ""),
      tip = function()
        local t, ids = { "Cap " .. l.cap .. ", from " .. ago(l.ts) }, {}
        for id in pairs(l.perks or {}) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do t[#t + 1] = "   " .. (ns.legacyPerkName(id) or ("Perk " .. id)) .. " " .. l.perks[id] end
        return t
      end }
  end
  for _, e in ipairs(unknown) do rows[#rows + 1] = { colored(e) .. GRAY .. "   Legacy unknown|r" } end
  if #rows == 0 then rows[1] = { GRAY .. (state.unspent and "Nobody has unspent points.|r" or "No Legacy points shared yet.|r") } end
  return rows
end
ns.guildViewRows = function(tab, opts)
  for k, v in pairs(opts or {}) do state[k] = v end
  return (tab == "dungeons" and dungeonRows or tab == "legacy" and legacyRows or altRows)()
end

-- ===== the window =====
local LINES, ROWH = 22, 17
local f, offset, rows = nil, 0, {}
local TITLES = { alts = "Players and alts", dungeons = "Who has dungeon quests", legacy = "Legacy points" }
local function draw()
  if not f then return end
  offset = math.max(0, math.min(offset, #rows - LINES))
  for i = 1, LINES do
    local r, d = f.lines[i], rows[i + offset]
    r.d = d; r.text:SetText(d and d[1] or ""); r:SetShown(d ~= nil)
  end
  f.more:SetText(#rows > LINES and ((offset + 1) .. " to " .. math.min(#rows, offset + LINES) .. " of " .. #rows .. ", scroll for more") or "")
end
local function refresh(keep)
  if not f or not f:IsShown() then return end
  local ok, r = ns.safe("guildview", ns.guildViewRows, state.tab)
  rows = ok and r or {}
  if not keep then offset = 0 end
  f.title:SetText(TITLES[state.tab])
  for k, b in pairs(f.tabs) do if k == state.tab then b:LockHighlight() else b:UnlockHighlight() end end
  f.filter:SetText(state.tab == "alts" and ("Levels: " .. RANGES[state.range][1]) or state.tab == "dungeons" and (state.all and "Showing: any level" or "Showing: right level") or (state.unspent and "Showing: has unspent" or "Showing: everyone"))
  f.share:SetText(ns.mapShareOn() and "Share my spot: ON" or "Share my spot: OFF")
  f.mini:SetText(ns.minimapPinsOn() and "Minimap pins: ON" or "Minimap pins: OFF")
  draw()
end
local wait
ns.guildViewRefresh = function()
  if wait or not f or not f:IsShown() then return end
  wait = true; C_Timer.After(1, function() wait = nil; refresh(true) end)
end
local function button(text, w, tip, click)
  local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); b:SetSize(w, 22); b:SetText(text)
  b:SetScript("OnClick", click)
  if tip then
    b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(tip[1]); GameTooltip:AddLine(tip[2], 1, 1, 1, true); GameTooltip:Show() end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  return b
end
local function build()
  f = CreateFrame("Frame", "GuildBoardGuildView", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(560, 96 + LINES * ROWH + 40); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG"); f:SetClampedToScreen(true)
  f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.06, 0.05, 0.04, 0.96); f:SetBackdropBorderColor(0.9, 0.72, 0.4, 0.95)
  end
  tinsert(UISpecialFrames, "GuildBoardGuildView")
  local x = CreateFrame("Button", nil, f, "UIPanelCloseButton"); x:SetPoint("TOPRIGHT", 0, 0)
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 14, -12)
  f.tabs = {}
  for i, t in ipairs({ { "alts", "Alts" }, { "dungeons", "Dungeon quests" }, { "legacy", "Legacy" } }) do
    local b = button(t[2], 120, nil, function() state.tab = t[1]; refresh() end)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * 124, -36); f.tabs[t[1]] = b
  end
  f.filter = button("", 150, { "Filter", "Click to change what the list shows." }, function()
    if state.tab == "alts" then state.range = state.range % #RANGES + 1 elseif state.tab == "dungeons" then state.all = not state.all else state.unspent = not state.unspent end
    refresh()
  end)
  f.filter:SetPoint("TOPRIGHT", -12, -36)
  f.lines = {}
  for i = 1, LINES do
    local r = CreateFrame("Frame", nil, f); r:SetSize(532, ROWH); r:SetPoint("TOPLEFT", 14, -66 - (i - 1) * ROWH); r:EnableMouse(true)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.text:SetAllPoints(); r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
      local tip = self.d and self.d.tip
      if type(tip) == "function" then tip = tip() end
      if not tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_CURSOR"); GameTooltip:SetText(TITLES[state.tab])
      for _, l in ipairs(tip) do GameTooltip:AddLine(l, 1, 1, 1) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.lines[i] = r
  end
  f:EnableMouseWheel(true); f:SetScript("OnMouseWheel", function(_, d) offset = offset - d * 3; draw() end)
  f.more = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.more:SetPoint("BOTTOMRIGHT", -14, 16)
  f.share = button("", 150, { "Share my spot", "Guildies with Guild Board see where you are on their map. Off until you turn it on. Never sent from inside a dungeon." }, function() ns.toggleMapShare(); refresh(true) end)
  f.share:SetPoint("BOTTOMLEFT", 12, 10)
  f.mini = button("", 140, { "Minimap pins", "Also show guildies who share their spot on your minimap." }, function() ns.toggleMinimapPins(); refresh(true) end)
  f.mini:SetPoint("LEFT", f.share, "RIGHT", 6, 0)
  f:Hide()
end
ns.openGuildView = function(tab)
  if not f then build() end
  if f:IsShown() and (not tab or tab == state.tab) then f:Hide(); return end
  state.tab = tab or state.tab
  f:Show(); refresh()
end
