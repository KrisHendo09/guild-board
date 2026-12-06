-- Guild Board: notes for offline guildies.
--   /gb tell Kris thanks for the bags!   leaves Kris a note. If Kris is online it pops up now; if not, it pops up
--                                        the next time Kris logs in.
--   /gb tell                             lists your notes that haven't been delivered yet.
--   Minimap button > right-click > Notes: pick a guildie, type, Send. The window shows your back-and-forth with them
--   like an offline chat, and a note you receive has a Reply button.
-- How it gets there: the note goes out on the guild addon channel and every guildie online with Guild Board keeps a
-- copy (this is how the roster already reaches people who were offline). When Kris logs in, Kris's addon asks
-- "any notes for me?" (LR), whoever holds one sends it again (LN) after a short random wait so only one copy goes
-- out, and Kris's addon tells everyone it arrived (LD) so they all drop their copy. Holders also push a waiting
-- note when they log in and see Kris online. Notes nobody delivers expire after 14 days.
-- Notes are not private: every guildie's addon carries a copy until it is delivered. The help text says so.
--
-- Messages (two letters, so clients from before the two-letter fix in 1.6.3 never read them as needs or crafts):
--   LN^id^to^from^ts^text     a note
--   LR^name                   name just logged in: send me my notes
--   LD^id^to                  note id reached its reader, everyone drop it

local _, ns = ...
local SEP = ns.SEP or "^"
local GREEN, GRAY, GOLD = "|cff33ff99", "|cff9d9d9d", "|cffffd100"

local MAX_LEN = 150            -- characters of note text
local MAX_WAITING = 3          -- undelivered notes one person can have out at once
local MAX_HELD = 60            -- notes this copy will carry for the guild
local KEEP_DAYS = 14           -- undelivered notes expire after this
local PUSH_EVERY = 6 * 3600    -- a holder pushes the same note to an online reader at most this often

local function db()
  local d = ns.db()
  d.notes = type(d.notes) == "table" and d.notes or {}           -- [id] = { to, from, ts, text, pushed }
  d.notesSeen = type(d.notesSeen) == "table" and d.notesSeen or {} -- [id] = time it was delivered (so re-sends are ignored)
  d.notesLog = type(d.notesLog) == "table" and d.notesLog or {}    -- [guildie] = { { from, text, ts }, ... } this copy's chat with them
  return d
end
local LOG_KEEP = 30        -- lines kept per guildie
local function logLine(with, from, text, ts)
  local d = db()
  local t = type(d.notesLog[with]) == "table" and d.notesLog[with] or {}
  t[#t + 1] = { from = from, text = text, ts = ts }
  while #t > LOG_KEEP do table.remove(t, 1) end
  d.notesLog[with] = t
end

local function me() return ns.me() end

-- ===== pure helpers (no game calls, so they can be tested) =====
-- a note's text: one line, no ^ or | (they break the message format and chat escapes), trimmed, capped
ns.notesCleanText = function(s)
  s = tostring(s or ""):gsub("[%^|\n\r]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  return s:sub(1, MAX_LEN)
end

-- "just now", "3 hours ago", "2 days ago"
ns.notesAge = function(ts, now)
  local s = math.max(0, (now or time()) - (tonumber(ts) or 0))
  if s < 3600 then return "just now" end
  if s < 86400 then local h = math.floor(s / 3600); return h .. (h == 1 and " hour ago" or " hours ago") end
  local d = math.floor(s / 86400); return d .. (d == 1 and " day ago" or " days ago")
end

-- parse a received LN; returns a note table or nil if anything is off
ns.notesParse = function(f, now)
  local id, to, from, ts, text = f[1], f[2], f[3], tonumber(f[4]), f[5]
  if type(id) ~= "string" or not id:match("^[%w]+$") or #id > 40 then return nil end
  if type(to) ~= "string" or to == "" or type(from) ~= "string" or from == "" or not ts then return nil end
  text = ns.notesCleanText(text)
  if text == "" then return nil end
  if (now or time()) - ts > KEEP_DAYS * 86400 then return nil end
  return { id = id, to = ns.canon(to), from = ns.canon(from), ts = ts, text = text }
end

-- ===== roster lookups =====
-- the guild roster's own spelling of a name typed in any case, or nil if they aren't in the guild.
-- If the roster hasn't loaded yet, trust what was typed.
local function rosterName(typed)
  local want = ns.canon(typed or ""):lower()
  local n = GetNumGuildMembers and GetNumGuildMembers() or 0
  if n == 0 then return ns.canon(typed) end
  for i = 1, n do
    local name = GetGuildRosterInfo(i)
    if name and ns.canon(name):lower() == want then return ns.canon(name) end
  end
  return nil
end

local function isOnline(key)
  if not (GetNumGuildMembers and GetGuildRosterInfo) then return nil end
  for i = 1, (GetNumGuildMembers() or 0) do
    local n, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
    if n and ns.canon(n) == key then return online and true or false end
  end
end

-- ===== storage =====
local recentlyHeard = {}   -- [id] = GetTime() we last heard it on the channel, so scheduled re-sends can stand down
local heardFor = {}        -- [reader] = GetTime() a note for them last went by
local reAcked = {}       -- [id] = true once we've repeated "delivered" for a note this session

local function prune()
  local d, now = db(), time()
  for id, n in pairs(d.notes) do
    if type(n) ~= "table" or (now - (tonumber(n.ts) or 0)) > KEEP_DAYS * 86400 then d.notes[id] = nil end
  end
  for id, at in pairs(d.notesSeen) do
    if type(at) ~= "number" or (now - at) > (KEEP_DAYS + 2) * 86400 then d.notesSeen[id] = nil end
  end
end

local function countWhere(test)
  local c = 0
  for _, n in pairs(db().notes) do if test(n) then c = c + 1 end end
  return c
end

local function keep(n)
  local d = db()
  if d.notesSeen[n.id] or d.notes[n.id] then return false end
  if countWhere(function() return true end) >= MAX_HELD then return false end
  if countWhere(function(x) return x.from == n.from end) >= MAX_WAITING then return false end   -- no flooding
  d.notes[n.id] = { to = n.to, from = n.from, ts = n.ts, text = n.text }
  return true
end

local function sendNote(id, n)
  ns.send(table.concat({ "LN", id, n.to, n.from, n.ts, n.text }, SEP))
end

-- ===== showing notes to their reader =====
local inbox, flushing, lastArrival = {}, false, 0
local GATHER = 4           -- seconds of quiet before the popup shows

-- shared look for the two windows
local function panel(name, w, h)
  local f = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(w, h); f:SetPoint("CENTER", 0, 120); f:SetFrameStrata("DIALOG"); f:SetToplevel(true)
  f:SetClampedToScreen(true); f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
      insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.06, 0.05, 0.04, 0.96); f:SetBackdropBorderColor(0.9, 0.72, 0.4, 0.95)
  end
  tinsert(UISpecialFrames, name)
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); f.title:SetPoint("TOPLEFT", 14, -12)
  local x = CreateFrame("Button", nil, f, "UIPanelCloseButton"); x:SetPoint("TOPRIGHT", -2, -2)
  f:Hide()
  return f
end

-- incoming notes: one window per login's worth, with Reply
local reader
local function showReader(list)
  if not reader then
    reader = panel("GuildBoardNoteReader", 340, 200)
    reader.body = reader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    reader.body:SetPoint("TOPLEFT", 16, -34); reader.body:SetWidth(308); reader.body:SetJustifyH("LEFT"); reader.body:SetJustifyV("TOP")
    reader.body:SetSpacing(2)
    reader.reply = CreateFrame("Button", nil, reader, "UIPanelButtonTemplate"); reader.reply:SetSize(150, 22)
    reader.reply:SetNormalFontObject(GameFontNormalSmall); reader.reply:SetHighlightFontObject(GameFontHighlightSmall)
    reader.reply:SetPoint("BOTTOMLEFT", 14, 12)
    reader.ok = CreateFrame("Button", nil, reader, "UIPanelButtonTemplate"); reader.ok:SetSize(70, 22)
    reader.ok:SetNormalFontObject(GameFontNormalSmall); reader.ok:SetHighlightFontObject(GameFontHighlightSmall)
    reader.ok:SetPoint("BOTTOMRIGHT", -14, 12); reader.ok:SetText(OKAY or "OK")
    reader.ok:SetScript("OnClick", function() reader:Hide() end)
  end
  local L = {}
  for i, n in ipairs(list) do
    if i > 1 then L[#L + 1] = "" end
    L[#L + 1] = GREEN .. ns.display(n.from) .. "|r " .. GRAY .. "(" .. ns.notesAge(n.ts) .. ")|r"
    L[#L + 1] = n.text
  end
  reader.title:SetText(GOLD .. (#list == 1 and "A note from the guild" or (#list .. " notes from the guild")) .. "|r")
  reader.body:SetText(table.concat(L, "\n"))
  reader:SetHeight(math.max(110, (reader.body:GetStringHeight() or 60) + 76))
  local last = list[#list].from
  reader.reply:SetText("Reply to " .. ns.display(last))
  local fsR = reader.reply:GetFontString()
  reader.reply:SetWidth(math.min(250, math.max(90, ((fsR and fsR:GetStringWidth()) or 120) + 24)))   -- long names fit the button
  reader.reply:SetScript("OnClick", function() reader:Hide(); if ns.openNotes then ns.openNotes(last) end end)
  reader:Show()
end

local function flush()
  flushing = false
  if #inbox == 0 then return end
  table.sort(inbox, function(a, b) return a.ts < b.ts end)
  local list = inbox
  inbox = {}
  showReader(list)
  if ns.refreshNotes then ns.refreshNotes() end
  if PlaySound and SOUNDKIT and SOUNDKIT.TELL_MESSAGE then pcall(PlaySound, SOUNDKIT.TELL_MESSAGE) end
end

local function deliver(n)
  local d = db()
  d.notesSeen[n.id] = time(); d.notes[n.id] = nil
  logLine(n.from, n.from, n.text, n.ts)
  -- also in chat, so it's still there after the popup is closed
  print(GREEN .. "Guild Board|r: note from " .. ns.display(n.from) .. " (" .. ns.notesAge(n.ts) .. "): " .. n.text)
  inbox[#inbox + 1] = n
  -- gather a login's worth into one popup: show it once nothing new has arrived for a few seconds
  lastArrival = GetTime()
  if not flushing then
    flushing = true
    local function wait()
      local quiet = GetTime() - lastArrival
      if quiet >= GATHER then ns.safe("notes", flush) else C_Timer.After(GATHER - quiet, wait) end
    end
    C_Timer.After(GATHER, wait)
  end
  ns.send(table.concat({ "LD", n.id, n.to }, SEP))
end

-- ===== message handlers =====
ns.handlers = ns.handlers or {}

ns.handlers.LN = function(sender, f)
  local n = ns.notesParse(f)
  if not n then return end
  recentlyHeard[n.id] = GetTime()
  heardFor[n.to] = GetTime()
  if db().notesSeen[n.id] then
    -- someone is still carrying a note we already read (they were offline when we said so): say it again, once
    if n.to == me() and not reAcked[n.id] then reAcked[n.id] = true; ns.send(table.concat({ "LD", n.id, n.to }, SEP)) end
    return
  end
  if n.to == me() then
    if n.from ~= me() then deliver(n) end
    return
  end
  keep(n)
end

ns.handlers.LD = function(sender, f)
  local id = f[1]
  if type(id) ~= "string" or id == "" then return end
  local d = db()
  local n = d.notes[id]
  -- only the reader can mark a note delivered
  if n and n.to ~= ns.canon(sender) then return end
  if n and n.from == me() then
    print(GREEN .. "Guild Board|r: " .. ns.display(n.to) .. " got your note.")
    for _, l in ipairs(db().notesLog[n.to] or {}) do if l.id == id then l.read = true end end
    if ns.refreshNotes then ns.refreshNotes() end
  end
  d.notes[id] = nil
  d.notesSeen[id] = time()
end

-- someone logged in and is asking for their notes. Wait a random moment; whoever's timer fires first sends, and the
-- others hear it go by and stand down.
ns.handlers.LR = function(sender, f)
  local who = ns.canon(sender)
  if who == me() then return end
  local asked = GetTime()
  -- one wait per request, so a holder's notes go out back to back. If another holder is mid-way through sending
  -- theirs, wait for them to finish, then send only what still hasn't gone by.
  local function fire()
    if GetTime() - (heardFor[who] or -100) < 3 then C_Timer.After(3, fire); return end
    ns.safe("notes", function()
      for id, cur in pairs(db().notes) do
        if cur.to == who and (recentlyHeard[id] or 0) < asked then
          cur.pushed = time()
          sendNote(id, cur)
        end
      end
    end)
  end
  C_Timer.After(1 + math.random() * 6, fire)
end

-- we just logged in: push any note we're holding whose reader is online now (they may have logged in while
-- nobody holding it was around). Our own notes go every login: if the reader already has it they answer
-- "delivered" again, which is how a sender who was offline at the time finds out and frees the slot.
local function pushToOnline()
  for id, n in pairs(db().notes) do
    local due = n.from == me() or (time() - (tonumber(n.pushed) or 0)) > PUSH_EVERY
    if n.to ~= me() and due and isOnline(n.to) then
      n.pushed = time()
      sendNote(id, n)
    end
  end
end

-- ===== /gb tell =====
local sentThisSession = 0
local function listMine()
  local mine = {}
  for _, n in pairs(db().notes) do if n.from == me() then mine[#mine + 1] = n end end
  if #mine == 0 then
    print(GREEN .. "Guild Board|r: /gb tell <name> <note> leaves a guildie a note they'll see when they next log in.")
    return
  end
  table.sort(mine, function(a, b) return a.ts < b.ts end)
  print(GREEN .. "Guild Board|r: your notes waiting to be delivered:")
  for _, n in ipairs(mine) do print("  to " .. ns.display(n.to) .. " " .. GRAY .. "(" .. ns.notesAge(n.ts) .. ")|r: " .. n.text) end
end

-- send a note; returns true when it went out, or false plus the reason
local function sendTo(typed, text)
  if ns.featureOff and ns.featureOff("notes") then return false, "Notes are switched off for now." end
  local to = rosterName(typed)
  if not to then return false, "Nobody called " .. tostring(typed) .. " in the guild." end
  if to == me() then return false, "That's you. Try a sticky note." end
  text = ns.notesCleanText(text)
  if text == "" then return false, "Type a note first." end
  if countWhere(function(x) return x.from == me() end) >= MAX_WAITING then
    return false, "You already have " .. MAX_WAITING .. " notes waiting. They go out as people log in."
  end
  local ts = time()
  sentThisSession = sentThisSession + 1
  local id = me():gsub("[^%w]", "") .. ts .. "x" .. sentThisSession .. math.random(100, 999)
  db().notes[id] = { to = to, from = me(), ts = ts, text = text, pushed = ts }
  recentlyHeard[id] = GetTime()
  sendNote(id, db().notes[id])
  logLine(to, me(), text, ts)
  local log = db().notesLog[to]; log[#log].id = id
  local where = isOnline(to) and "They're online, so it's on its way now." or "They'll see it next time they log in."
  print(GREEN .. "Guild Board|r: note for " .. ns.display(to) .. " sent. " .. where .. GRAY .. " (Guildies' addons carry it until then, so don't put secrets in it.)|r")
  return true
end

ns.notesCmd = function(rest)
  local typed, text = (rest or ""):match("^(%S+)%s+(.+)$")
  if not typed then
    if ns.featureOff and ns.featureOff("notes") then print(GREEN .. "Guild Board|r: notes are switched off for now."); return end
    listMine(); return
  end
  local ok, why = sendTo(typed, text)
  if not ok then print(GREEN .. "Guild Board|r: " .. why) end
end

-- ===== the Notes window (minimap menu > Notes) =====
local win
local function guildies()
  local out = {}
  for i = 1, (GetNumGuildMembers and GetNumGuildMembers() or 0) do
    local n, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
    if n then
      local key = ns.canon(n)
      if key ~= me() then out[#out + 1] = { key = key, online = online and true or false, full = n:gsub("%-.*$", "") } end
    end
  end
  table.sort(out, function(a, b) if a.online ~= b.online then return a.online end return a.full < b.full end)
  return out
end

local THREAD_H = 136       -- pixels of conversation shown; older lines drop off the top
local function lineFor(l)
  local who = l.from == me() and (GOLD .. "You|r") or (GREEN .. ns.display(l.from) .. "|r")
  local tag = ""
  if l.from == me() then tag = l.read and (GRAY .. " (read)|r") or (GRAY .. " (waiting)|r") end
  return who .. " " .. GRAY .. ns.notesAge(l.ts) .. "|r" .. tag .. ": " .. l.text
end
-- newest at the bottom; keep adding older lines while they still fit the box
local function fillThread(with)
  local fs = win.thread
  local log = with and db().notesLog[with]
  if not log or #log == 0 then
    fs:SetText(GRAY .. "No notes with " .. (with and ns.display(with) or "anyone") .. " yet.|r"); return
  end
  local L = {}
  for i = #log, 1, -1 do
    table.insert(L, 1, lineFor(log[i]))
    fs:SetText(table.concat(L, "\n"))
    if #L > 1 and (fs:GetStringHeight() or 0) > THREAD_H then
      table.remove(L, 1); fs:SetText(table.concat(L, "\n")); break
    end
  end
end

local function setTo(key)
  win.to = key
  win.toBtn:SetText(key and ns.display(key) or "Pick a guildie")
  fillThread(key)
  win.status:SetText("")
end

local function doSend()
  if not win.to then win.status:SetText("|cffff6060Pick a guildie first.|r"); return end
  local ok, why = sendTo(win.to, win.box:GetText())
  if ok then
    win.box:SetText("")
    fillThread(win.to)
    win.status:SetText(GREEN .. "Sent.|r")
  else
    win.status:SetText("|cffff6060" .. why .. "|r")
  end
end

local function buildWin()
  win = panel("GuildBoardNotes", 380, 330)
  win.title:SetText("Notes " .. GRAY .. "(offline chat)|r")
  local lbl = win:CreateFontString(nil, "OVERLAY", "GameFontNormal"); lbl:SetPoint("TOPLEFT", 16, -44); lbl:SetText("To:")
  win.toBtn = CreateFrame("Button", nil, win, "UIPanelButtonTemplate"); win.toBtn:SetSize(200, 22)
  win.toBtn:SetNormalFontObject(GameFontNormalSmall); win.toBtn:SetHighlightFontObject(GameFontHighlightSmall)
  win.toBtn:SetPoint("LEFT", lbl, "RIGHT", 8, 0)
  win.toBtn:SetScript("OnClick", function(b)
    local list = guildies()
    if MenuUtil and MenuUtil.CreateContextMenu then
      MenuUtil.CreateContextMenu(b, function(_, root)
        root:CreateTitle("Leave a note for")
        for _, g in ipairs(list) do
          root:CreateButton((g.online and GREEN or "") .. g.full .. (g.online and "|r" or ""), function() setTo(g.key) end)
        end
        if #list == 0 then root:CreateTitle(GRAY .. "Guild roster not loaded yet|r") end
      end)
    else
      print(GREEN .. "Guild Board|r: the picker needs the game's menu system. Use /gb tell <name> <note> instead.")
    end
  end)
  local hint = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); hint:SetPoint("LEFT", win.toBtn, "RIGHT", 8, 0)
  hint:SetText("green = online")

  -- conversation
  local tbg = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  tbg:SetPoint("TOPLEFT", 14, -72); tbg:SetPoint("TOPRIGHT", -14, -72); tbg:SetHeight(150)
  if tbg.SetBackdrop then
    tbg:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
      insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    tbg:SetBackdropColor(0, 0, 0, 0.5); tbg:SetBackdropBorderColor(0.5, 0.45, 0.35, 0.8)
  end
  win.thread = tbg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  win.thread:SetPoint("BOTTOMLEFT", 8, 8); win.thread:SetWidth(336); win.thread:SetJustifyH("LEFT"); win.thread:SetJustifyV("BOTTOM")
  win.thread:SetSpacing(2)

  -- typing box
  local ebg = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  ebg:SetPoint("TOPLEFT", tbg, "BOTTOMLEFT", 0, -8); ebg:SetPoint("TOPRIGHT", tbg, "BOTTOMRIGHT", 0, -8); ebg:SetHeight(48)
  if ebg.SetBackdrop then
    ebg:SetBackdrop({ bgFile = "Interface\\ChatFrame\\ChatFrameBackground", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
      insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    ebg:SetBackdropColor(0.1, 0.1, 0.1, 0.9); ebg:SetBackdropBorderColor(0.9, 0.72, 0.4, 0.8)
  end
  win.box = CreateFrame("EditBox", nil, ebg)
  win.box:SetMultiLine(true); win.box:SetMaxLetters(MAX_LEN); win.box:SetAutoFocus(false); win.box:SetFontObject(ChatFontSmall or GameFontHighlightSmall)
  win.box:SetPoint("TOPLEFT", 8, -6); win.box:SetPoint("BOTTOMRIGHT", -8, 6)
  win.box:SetScript("OnEscapePressed", function() win:Hide() end)
  win.box:SetScript("OnEnterPressed", function() ns.safe("notes", doSend) end)
  win.box:SetScript("OnTextChanged", function(b) win.count:SetText(#(b:GetText() or "") .. "/" .. MAX_LEN) end)
  ebg:EnableMouse(true); ebg:SetScript("OnMouseDown", function() win.box:SetFocus() end)

  win.count = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); win.count:SetPoint("TOPRIGHT", ebg, "BOTTOMRIGHT", -2, -4)
  win.count:SetText("0/" .. MAX_LEN)
  win.status = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); win.status:SetPoint("TOPLEFT", ebg, "BOTTOMLEFT", 2, -4)
  local send = CreateFrame("Button", nil, win, "UIPanelButtonTemplate"); send:SetSize(80, 22)
  send:SetNormalFontObject(GameFontNormalSmall); send:SetHighlightFontObject(GameFontHighlightSmall)
  send:SetPoint("BOTTOMRIGHT", -14, 12); send:SetText("Send")
  send:SetScript("OnClick", function() ns.safe("notes", doSend) end)
  local note = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); note:SetPoint("BOTTOMLEFT", 16, 18)
  note:SetText("Guildies' addons carry notes until delivered. No secrets.")
end

-- open the window, optionally aimed at someone (Reply passes the sender)
ns.openNotes = function(to)
  if ns.featureOff and ns.featureOff("notes") then print(GREEN .. "Guild Board|r: notes are switched off for now."); return end
  if not win then buildWin() end
  if GuildRoster then pcall(GuildRoster) elseif C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
  if to then setTo(ns.canon(to)) elseif not win.to then
    -- start on whoever you last talked with
    local best, bestTs
    for who, log in pairs(db().notesLog) do
      local l = type(log) == "table" and log[#log]
      if l and (not bestTs or (l.ts or 0) > bestTs) then best, bestTs = who, l.ts or 0 end
    end
    setTo(best)
  else setTo(win.to) end
  win:Show(); win.box:SetFocus()
end
ns.toggleNotes = function() if win and win:IsShown() then win:Hide() else ns.openNotes() end end
ns.refreshNotes = function() if win and win:IsShown() and win.to then fillThread(win.to) end end

-- ===== wiring =====
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function()
  if ev.started then return end
  ev.started = true
  ns.safe("notes", prune)
  -- after the roster sync settles: ask for our notes, then push what we hold to anyone online
  C_Timer.After(18, function()
    if ns.featureOff and ns.featureOff("notes") then return end
    ns.send("LR" .. SEP .. me())
  end)
  C_Timer.After(30, function() ns.safe("notes", pushToOnline) end)
end)

-- "Sync guild" also asks for any notes waiting for us
local orig = ns.syncGuild
if orig then
  ns.syncGuild = function(...)
    if not (ns.featureOff and ns.featureOff("notes")) then ns.send("LR" .. SEP .. me()) end
    return orig(...)
  end
end
