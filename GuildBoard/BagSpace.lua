-- Guild Board: bag space tracker (Blexas, feature request 7).
--   Every Guild Board user shares their bag sizes: [reagent/bag1/bag2/bag3/bag4/backpack], e.g. [6/8/8/8/8/20].
--   Empty bag slot = 0. Special bags get a letter: Q quiver/ammo, S soul shard, H herb, E enchanting
--   (also L leatherworking, N engineering, M mining, G gems). The total counts general-purpose slots only
--   (backpack + normal bags; no reagent bag, no special bags), and the list sorts by it, fewest first,
--   so you can see who needs bags. Shows in the guild window (/gb). Sent on login and ~10s after a bag
--   changes; guildies who are offline keep their last value with a last-seen date.

local _, ns = ...
local SEP = ns.SEP or "^"
local function db() return ns.db() end

local LETTER = { [0x1] = "Q", [0x2] = "Q", [0x4] = "S", [0x8] = "L", [0x20] = "H", [0x40] = "E", [0x80] = "N", [0x200] = "G", [0x400] = "M" }
local function letterFor(family)
  family = tonumber(family) or 0
  if family == 0 then return "" end
  for bit, l in pairs(LETTER) do
    if (family % (bit * 2)) >= bit then return l end
  end
  return "X"
end

local C = C_Container
local function slots(b)
  local ok, n = pcall(C and C.GetContainerNumSlots or GetContainerNumSlots, b)
  return (ok and tonumber(n)) or 0
end
local function family(b)
  local ok, _, fam = pcall(C and C.GetContainerNumFreeSlots or GetContainerNumFreeSlots, b)
  return ok and fam or 0
end

-- build the [reagent/bag1/bag2/bag3/bag4/backpack] string and the general-slot total
-- (pure function of the inputs so it can be tested: sizes[b] and families[b] for b = 0..5)
ns.bagSpaceFormat = function(sizes, families)
  local parts, total = {}, 0
  local order = { 5, 1, 2, 3, 4, 0 }     -- reagent, bag1..bag4, backpack
  for _, b in ipairs(order) do
    local n = tonumber(sizes[b]) or 0
    local l = (b >= 1 and b <= 4 and n > 0) and letterFor(families[b]) or ""
    parts[#parts + 1] = n .. l
    if (b == 0) or (b >= 1 and b <= 4 and l == "") then total = total + n end
  end
  return "[" .. table.concat(parts, "/") .. "]", total
end

local function mine()
  local sizes, fams = {}, {}
  for b = 0, 5 do sizes[b] = slots(b); fams[b] = (b >= 1 and b <= 4) and family(b) or 0 end
  return ns.bagSpaceFormat(sizes, fams)
end

local lastSent
local function send(force)
  if ns.featureOff and ns.featureOff("bagspace") then return end
  local fmt, total = mine()
  local key = fmt
  if key == lastSent and not force then return end
  lastSent = key
  db().bagSpace = db().bagSpace or {}
  db().bagSpace[ns.me()] = { fmt = fmt, total = total, ts = time() }
  ns.send(table.concat({ "BS", fmt, total }, SEP))
end

ns.handlers = ns.handlers or {}
ns.handlers.BS = function(sender, f)
  local fmt, total = tostring(f[1] or ""), tonumber(f[2])
  if not fmt:match("^%[[%dQSHELNGMX/]+%]$") or not total then return end   -- only well-formed bag lists
  db().bagSpace = db().bagSpace or {}
  db().bagSpace[sender] = { fmt = fmt, total = total, ts = time() }
end

-- guild window section
local function online(name)
  if not (GetNumGuildMembers and GetGuildRosterInfo) then return nil end
  local want = ns.canon(name)
  for i = 1, (GetNumGuildMembers() or 0) do
    local n, _, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(i)
    if n and ns.canon(n) == want then return isOnline end
  end
end
local function bagText()
  local list = {}
  for key, v in pairs(db().bagSpace or {}) do
    if type(v) == "table" and v.fmt then list[#list + 1] = { key = key, v = v } end
  end
  if #list == 0 then return nil end
  table.sort(list, function(a, b)
    if (a.v.total or 0) ~= (b.v.total or 0) then return (a.v.total or 0) < (b.v.total or 0) end
    return a.key < b.key
  end)
  local L = { "", "BAG SPACE (general slots, fewest first)   [reagent/bag1/bag2/bag3/bag4/backpack]  Q quiver  S soul  H herb  E enchanting" }
  for _, e in ipairs(list) do
    local seen = ""
    if e.key ~= ns.me() and online(e.key) == false and e.v.ts then seen = "   last seen " .. date("%b %d", e.v.ts) end
    L[#L + 1] = string.format("%s: %d  %s%s", ns.display(e.key), e.v.total or 0, e.v.fmt, seen)
  end
  return table.concat(L, "\n")
end
ns.windowSections = ns.windowSections or {}
ns.windowSections.bags = bagText

-- send on login and ~10s after bags change (debounced)
local pending
local function soon()
  if pending then return end
  pending = true
  C_Timer.After(10, function() pending = nil; ns.safe("bagspace", send) end)
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(ev.RegisterEvent, ev, "BAG_CONTAINER_UPDATE")
pcall(ev.RegisterEvent, ev, "UNIT_INVENTORY_CHANGED")
ev:SetScript("OnEvent", function(_, event, arg1)
  if event == "PLAYER_ENTERING_WORLD" then
    C_Timer.After(20, function() ns.safe("bagspace", send, true) end)
  elseif event == "UNIT_INVENTORY_CHANGED" and arg1 ~= "player" then
    return
  else
    soon()
  end
end)

-- also goes out with "Sync guild"
local prevMore = ns.broadcastMore
ns.broadcastMore = function()
  if prevMore then prevMore() end
  C_Timer.After(12, function() ns.safe("bagspace", send, true) end)
end
