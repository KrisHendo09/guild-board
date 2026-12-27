-- Guild Board: guildies on your map (Blexas). Sharing your own spot is OFF until you turn it on (Guild window > Share my spot).
--   While it's on, your zone and coordinates go to the guild about every 20 seconds when you move. Never sent from a dungeon: guildies
--   see the dungeon's name in the guild window instead. Spots are never saved to disk.
--   Pins are class colored, fade after 2 minutes without news and go away after 5. People in your group are skipped (the game shows them).
--   Minimap pins are their own switch.

local _, ns = ...
local SEP = ns.SEP or "^"
local GREEN = "|cff33ff99"
local try = ns.try
local spots = {}            -- [who] = { map, x, y, level, class, at } or { inside = "dungeon", at }
ns.mapSpots = spots
local function db() return ns.db() end
local FADE, GONE = 120, 300

-- ===== sending =====
local last = {}
local function sendSpot()
  if not db().sharePos or ns.featureOff("mappins") then return end
  local now = GetTime()
  if ns.inInstance() then return end
  local map = try(C_Map and C_Map.GetBestMapForUnit, "player")
  local pos = map and try(C_Map.GetPlayerMapPosition, map, "player")
  if not pos then return end
  local px, py = pos:GetXY()
  local x, y = math.floor((px or 0) * 10000 + 0.5), math.floor((py or 0) * 10000 + 0.5)
  if x <= 0 and y <= 0 then return end
  local moved = map ~= last.map or math.abs(x - (last.x or 0)) + math.abs(y - (last.y or 0)) > 15
  if not moved and now - (last.t or 0) < 90 then return end      -- standing still: just often enough that the pin doesn't fade
  last = { map = map, x = x, y = y, t = now }
  local _, class = UnitClass("player")
  ns.send(table.concat({ "MP", map, x, y, UnitLevel("player") or 0, class or "" }, SEP))
end
ns.mapShareOn = function() return db().sharePos == true end
ns.toggleMapShare = function()
  db().sharePos = not db().sharePos
  last = {}
  if db().sharePos then sendSpot() else ns.send("MP" .. SEP .. "off") end
  print(GREEN .. "Guild Board|r " .. (db().sharePos and "guildies with Guild Board can see you on their map now." or "you're off the guild's map."))
end
ns.minimapPinsOn = function() return db().minimapPins == true end

ns.handlers.MP = function(sender, f)
  if sender == ns.me() then return end
  if f[1] == "off" then spots[sender] = nil
  elseif f[1] == "in" then spots[sender] = { inside = tostring(f[2] or ""):sub(1, 40), at = GetTime() }
  else
    local map, x, y = tonumber(f[1]), tonumber(f[2]), tonumber(f[3])
    if not (map and x and y) or x < 0 or y < 0 or x > 10000 or y > 10000 then return end
    spots[sender] = { map = map, x = x / 10000, y = y / 10000, level = tonumber(f[4]) or 0, class = f[5] or "", at = GetTime() }
  end
  if ns.guildViewRefresh then ns.guildViewRefresh() end
end

-- ===== drawing =====
local function grouped()
  local g = {}
  if try(IsInGroup) then
    for i = 1, 40 do
      for _, u in ipairs({ "party" .. i, "raid" .. i }) do
        local n = (i <= 4 or u:sub(1, 4) == "raid") and try(UnitName, u)
        if n and not (issecretvalue and issecretvalue(n)) then g[ns.canon(n)] = true end
      end
    end
  end
  return g
end
local function makePin(parent, size)
  local p = CreateFrame("Frame", nil, parent)
  p:SetSize(size, size); p:EnableMouse(true)
  local edge = p:CreateTexture(nil, "ARTWORK"); edge:SetAllPoints(); edge:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask"); edge:SetVertexColor(0, 0, 0)
  p.dot = p:CreateTexture(nil, "OVERLAY"); p.dot:SetPoint("CENTER"); p.dot:SetSize(size - 4, size - 4); p.dot:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  p:SetScript("OnEnter", function(self)
    local s = spots[self.who]; if not s then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(ns.display(self.who))
    local info = s.map and try(C_Map.GetMapInfo, s.map)
    GameTooltip:AddLine("Level " .. (s.level or "?") .. ", " .. (info and info.name or "?"), 1, 1, 1)
    GameTooltip:AddLine("Seen " .. math.max(0, math.floor(GetTime() - s.at)) .. " seconds ago", 0.6, 0.6, 0.6); GameTooltip:Show()
  end)
  p:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return p
end
local function dress(p, who, s)
  p.who = who
  local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[s.class]
  p.dot:SetVertexColor(c and c.r or 1, c and c.g or 1, c and c.b or 1)
  p:SetAlpha(GetTime() - s.at > FADE and 0.4 or 1)
end
local function live()
  local out, skip, now = {}, grouped(), GetTime()
  for who, s in pairs(spots) do
    if now - s.at > (s.inside and 7200 or GONE) then spots[who] = nil elseif s.map and not skip[who] then out[#out + 1] = { who, s } end
  end
  return out
end
local function spotOn(s, map)            -- where a spot sits on another map (zone seen from its continent, say)
  if s.map == map then return s.x, s.y end
  if not (CreateVector2D and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos) then return end
  local cont, world = try(C_Map.GetWorldPosFromMapPos, s.map, CreateVector2D(s.x, s.y))
  if not cont or not world then return end
  local _, pos = try(C_Map.GetMapPosFromWorldPos, cont, world, map)
  if not pos then return end
  local x, y = pos:GetXY()
  if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
end

local mapPins, miniPins = {}, {}
local function hideFrom(list, n) for i = n, #list do list[i]:Hide() end end
local function drawMap()
  if not (WorldMapFrame and WorldMapFrame.GetCanvas and WorldMapFrame:IsVisible()) then return end
  local canvas, map = WorldMapFrame:GetCanvas(), WorldMapFrame:GetMapID()
  local n = 0
  if canvas and map then
    local w, h, scale = canvas:GetWidth(), canvas:GetHeight(), 1 / math.max(0.05, tonumber((WorldMapFrame:GetCanvasScale())) or 1)
    for _, e in ipairs(live()) do
      local x, y = spotOn(e[2], map)
      if x then
        n = n + 1
        local p = mapPins[n] or makePin(canvas, 14); mapPins[n] = p
        dress(p, e[1], e[2])
        p:SetScale(scale); p:SetFrameStrata("HIGH"); p:SetFrameLevel(3000)
        p:ClearAllPoints(); p:SetPoint("CENTER", canvas, "TOPLEFT", x * w / scale, -y * h / scale); p:Show()
      end
    end
  end
  hideFrom(mapPins, n + 1)
end
local function drawMini()
  local n = 0
  if db().minimapPins and Minimap and next(spots) and not ns.inInstance() and CreateVector2D then
    local map = try(C_Map.GetBestMapForUnit, "player")
    local pos = map and try(C_Map.GetPlayerMapPosition, map, "player")
    local cont, me = nil, nil
    if pos then cont, me = try(C_Map.GetWorldPosFromMapPos, map, pos) end
    local radius = C_Minimap and tonumber((try(C_Minimap.GetViewRadius)))
    if me and radius and radius > 0 then
      local mx, my = me:GetXY()
      local px, turn = (Minimap:GetWidth() or 140) / 2 / radius, try(GetCVar, "rotateMinimap") == "1" and tonumber((try(GetPlayerFacing))) or 0
      for _, e in ipairs(live()) do
        local s = e[2]
        local c2, wp = try(C_Map.GetWorldPosFromMapPos, s.map, CreateVector2D(s.x, s.y))
        if c2 == cont and wp then
          local wx, wy = wp:GetXY()
          local east, north = my - wy, wx - mx                    -- world x grows north, world y grows west
          if turn ~= 0 then
            local co, si = math.cos(turn), math.sin(turn)
            east, north = east * co + north * si, north * co - east * si
          end
          if east * east + north * north < radius * radius * 0.9 then
            n = n + 1
            local p = miniPins[n] or makePin(Minimap, 10); miniPins[n] = p
            dress(p, e[1], s); p:ClearAllPoints(); p:SetPoint("CENTER", Minimap, "CENTER", east * px, north * px); p:Show()
          end
        end
      end
    end
  end
  hideFrom(miniPins, n + 1)
end
ns.toggleMinimapPins = function() db().minimapPins = not db().minimapPins; ns.safe("mappins", drawMini) end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
local started
ev:SetScript("OnEvent", function()
  if db().sharePos and ns.inInstance() then
    last = {}
    ns.send(table.concat({ "MP", "in", ns.clean(GetRealZoneText() or "a dungeon"):sub(1, 40) }, SEP))
  end
  if started then return end
  started = true
  C_Timer.NewTicker(20, function() ns.safe("mappins", sendSpot) end)
  C_Timer.NewTicker(1, function() ns.safe("mappins", drawMap); ns.safe("mappins", drawMini) end)
end)
