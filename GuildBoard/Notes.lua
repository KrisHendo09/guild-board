-- Guild Board: notes for offline guildies.
--   /gb tell Kris thanks for the bags!   leaves Kris a note. If Kris is online it pops up now; if not, it pops up
--                                        the next time Kris logs in.
--   /gb tell                             lists your notes that haven't been delivered yet.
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
  return d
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

StaticPopupDialogs["GUILDBOARD_NOTE"] = {
  text = "%s", button1 = OKAY or "OK",
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function flush()
  flushing = false
  if #inbox == 0 then return end
  table.sort(inbox, function(a, b) return a.ts < b.ts end)
  local L = { GOLD .. (#inbox == 1 and "A note from the guild" or (#inbox .. " notes from the guild")) .. "|r" }
  for _, n in ipairs(inbox) do
    L[#L + 1] = ""
    L[#L + 1] = GREEN .. ns.display(n.from) .. "|r " .. GRAY .. "(" .. ns.notesAge(n.ts) .. ")|r"
    L[#L + 1] = n.text
  end
  inbox = {}
  if StaticPopup_Show then StaticPopup_Show("GUILDBOARD_NOTE", table.concat(L, "\n")) end
  if PlaySound and SOUNDKIT and SOUNDKIT.TELL_MESSAGE then pcall(PlaySound, SOUNDKIT.TELL_MESSAGE) end
end

local function deliver(n)
  local d = db()
  d.notesSeen[n.id] = time(); d.notes[n.id] = nil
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

ns.notesCmd = function(rest)
  if ns.featureOff and ns.featureOff("notes") then
    print(GREEN .. "Guild Board|r: notes are switched off for now."); return
  end
  local typed, text = (rest or ""):match("^(%S+)%s+(.+)$")
  if not typed then listMine(); return end
  local to = rosterName(typed)
  if not to then print(GREEN .. "Guild Board|r: nobody called " .. typed .. " in the guild."); return end
  if to == me() then print(GREEN .. "Guild Board|r: that's you. Try a sticky note."); return end
  text = ns.notesCleanText(text)
  if text == "" then listMine(); return end
  if countWhere(function(x) return x.from == me() end) >= MAX_WAITING then
    print(GREEN .. "Guild Board|r: you already have " .. MAX_WAITING .. " notes waiting. They go out as people log in."); return
  end
  local ts = time()
  sentThisSession = sentThisSession + 1
  local id = me():gsub("[^%w]", "") .. ts .. "x" .. sentThisSession .. math.random(100, 999)
  db().notes[id] = { to = to, from = me(), ts = ts, text = text, pushed = ts }
  recentlyHeard[id] = GetTime()
  sendNote(id, db().notes[id])
  local where = isOnline(to) and "They're online, so it's on its way now." or "They'll see it next time they log in."
  print(GREEN .. "Guild Board|r: note for " .. ns.display(to) .. " sent. " .. where .. GRAY .. " (Guildies' addons carry it until then, so don't put secrets in it.)|r")
end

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
