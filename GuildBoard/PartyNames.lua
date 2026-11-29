-- Guild Board: party members' names on their nameplates show in their class color.
--   Only your party (or raid) members, only players. Everyone else keeps the normal color.
--   You need friendly nameplates on to see them (Shift+V, or Options > Nameplates).
--   Blizzard locks friendly nameplates inside dungeons and raids, so there it stays the game's default.
--   /gb namecolor turns it off or back on (per account).

local _, ns = ...

local function on() return not (GuildBoardDB and GuildBoardDB.partyNameColor == false) end

local function plain(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end

local function inMyGroup(unit)
  local ok, isPlayer = pcall(UnitIsPlayer, unit)
  if not ok or not plain(isPlayer) or not isPlayer then return false end
  local ok1, p = pcall(UnitInParty, unit)
  if ok1 and plain(p) and p then return true end
  local ok2, r = pcall(UnitInRaid, unit)
  if ok2 and plain(r) and r then return true end
  return false
end

local function colorName(frame)
  if not on() or not frame or not frame.name then return end
  if frame.IsForbidden and frame:IsForbidden() then return end
  local unit = frame.unit or frame.displayedUnit
  if type(unit) ~= "string" or not unit:find("^nameplate") then return end
  if not inMyGroup(unit) then return end
  local ok, _, cls = pcall(UnitClass, unit)
  if not ok or not plain(cls) then return end
  local c = (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(cls)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls])
  if c then
    -- Blizzard colors names with either call depending on build; set both so they don't multiply
    if frame.name.SetVertexColor then frame.name:SetVertexColor(1, 1, 1) end
    frame.name:SetTextColor(c.r, c.g, c.b)
  end
end

if hooksecurefunc and CompactUnitFrame_UpdateName then
  hooksecurefunc("CompactUnitFrame_UpdateName", function(frame) ns.safe("namecolor", colorName, frame) end)
  -- some builds recolor the name when the health bar color updates; paint again after that
  if CompactUnitFrame_UpdateHealthColor then
    hooksecurefunc("CompactUnitFrame_UpdateHealthColor", function(frame) ns.safe("namecolor", colorName, frame) end)
  end
end

-- repaint plates that are already up when the group changes
local function repaintAll()
  if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
  for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
    local uf = plate.UnitFrame
    if uf and CompactUnitFrame_UpdateName and not (uf.IsForbidden and uf:IsForbidden()) then pcall(CompactUnitFrame_UpdateName, uf) end
  end
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:SetScript("OnEvent", function() ns.safe("namecolor", repaintAll) end)

ns.nameColorCmd = function()
  GuildBoardDB = GuildBoardDB or {}
  GuildBoardDB.partyNameColor = not on() and true or false
  if GuildBoardDB.partyNameColor then GuildBoardDB.partyNameColor = nil end   -- nil = default on
  print("|cff33ff99Guild Board|r party names in class color on nameplates: " .. (on() and "ON" or "OFF"))
  repaintAll()
end
