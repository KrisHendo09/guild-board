-- Guild Board: equip best gear from your bags (Kris, Dec 12 2026; like FFXIV's "equip recommended gear").
-- Checks every gear piece in your bags against what you're wearing, using the same rules as the AH Upgrades panel:
-- your armor type, your weapon types, your level, item level, and stats that suit your spec (read from the tooltip).
-- Opens a preview of the swaps; click Equip to do them. Bind-on-equip items start unticked so nothing you meant to
-- sell gets soulbound by accident. Out of combat only (the game blocks gear swaps in combat).
--   /gb equip            open the preview
--   Your bags            "Equip best gear" button on top of the bag window

local _, ns = ...
local GREEN, GRAY, GOLD = "|cff33ff99", "|cff9d9d9d", "|cffffd100"
local function R() return ns.gearRules end

local CLOTH, MISC, SHIELD = 1, 0, 6
-- slot key, label, inventory slots, equip locations
local SLOTS = {
  { label = "Head", inv = { 1 }, loc = { INVTYPE_HEAD = true } },
  { label = "Neck", inv = { 2 }, loc = { INVTYPE_NECK = true }, any = true },
  { label = "Shoulder", inv = { 3 }, loc = { INVTYPE_SHOULDER = true } },
  { label = "Back", inv = { 15 }, loc = { INVTYPE_CLOAK = true }, any = true },
  { label = "Chest", inv = { 5 }, loc = { INVTYPE_CHEST = true, INVTYPE_ROBE = true } },
  { label = "Wrist", inv = { 9 }, loc = { INVTYPE_WRIST = true } },
  { label = "Hands", inv = { 10 }, loc = { INVTYPE_HAND = true } },
  { label = "Waist", inv = { 6 }, loc = { INVTYPE_WAIST = true } },
  { label = "Legs", inv = { 7 }, loc = { INVTYPE_LEGS = true } },
  { label = "Feet", inv = { 8 }, loc = { INVTYPE_FEET = true } },
  { label = "Ring", inv = { 11, 12 }, loc = { INVTYPE_FINGER = true }, any = true },
  { label = "Two-hand", inv = { 16 }, loc = { INVTYPE_2HWEAPON = true }, weapon = "2h" },
  { label = "Main hand", inv = { 16 }, loc = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }, weapon = "1h" },
  { label = "Off hand", inv = { 17 }, loc = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true, INVTYPE_WEAPONOFFHAND = true }, off = true },
  { label = "Ranged", inv = { 18 }, loc = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }, ranged = true },
}

local function instant(x) return C_Item.GetItemInfoInstant(x) end
local function ilvl(link)
  if not link then return 0 end
  return tonumber(C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link)) or tonumber((select(4, C_Item.GetItemInfo(link)))) or 0
end
local function reqLevel(link) return tonumber((select(5, C_Item.GetItemInfo(link)))) or 0 end

-- stats from a tooltip: does it have caster stats, physical stats? (nil when the game hasn't loaded it yet)
local function stats(data)
  if type(data) ~= "table" or type(data.lines) ~= "table" or #data.lines < 2 then return end
  local r, caster, phys, boe, bound = R(), false, false, false, false
  for i = 2, #data.lines do
    local t = data.lines[i] and data.lines[i].leftText
    if type(t) == "string" then
      if t:find("^%+") or t:find("^Equip:") then
        caster = caster or r.has(t, r.CASTER_WORDS) or false
        phys = phys or r.has(t, r.PHYS_WORDS) or false
      end
      if t == (ITEM_BIND_ON_EQUIP or "Binds when equipped") then boe = true end
      if t == (ITEM_SOULBOUND or "Soulbound") then bound = true end
    end
  end
  return { caster = caster, phys = phys, boe = boe and not bound }
end
local function bagStats(bag, slot)
  local ok, d = pcall(C_TooltipInfo.GetBagItem, bag, slot); return ok and stats(d) or nil
end
local function wornStats(inv)
  local ok, d = pcall(C_TooltipInfo.GetInventoryItem, "player", inv); return ok and stats(d) or nil
end
-- 2 = fits your spec, 1 = only Stamina/armor/resistances, 0 = wrong kind of stats, 1 when unknown
local function fitScore(s, caster)
  if not s then return 1 end
  if caster then
    if s.caster then return 2 elseif s.phys then return 0 else return 1 end
  end
  if s.phys then return 2 elseif s.caster then return 0 else return 1 end
end

local function canUse(slot, c, s, cls, lvl)
  local r = R()
  if slot.weapon or slot.ranged then
    if c ~= 2 or not tContains(r.WEAPONS[cls] or {}, s) then return false end
    if slot.ranged and r.WAND_USERS[cls] and s ~= 19 then return false end
    return true
  end
  if slot.off then
    if c == 4 and s == SHIELD then return r.SHIELD_USERS[cls] and true or false end
    if c == 4 and s == MISC then return true end                 -- held in off hand
    if c == 2 then return (cls == "ROGUE" or cls == "WARRIOR" or cls == "HUNTER" or (cls == "SHAMAN" and lvl >= 40)) and tContains(r.WEAPONS[cls] or {}, s) end
    return false
  end
  if c ~= 4 then return false end
  if slot.any then return s == MISC or s == CLOTH end
  return s == r.armorType(cls, lvl)
end

-- build the list of swaps
local function plan()
  local r = R()
  if not r then return {} end
  local cls, lvl = select(2, UnitClass("player")), UnitLevel("player") or 1
  local spec = ns.gearCurrentSpec and ns.gearCurrentSpec() or nil
  local kinds = r.suffixList(cls, spec)
  local caster = (kinds == r.CASTER or kinds == r.HEAL)
  local mainLoc = GetInventoryItemLink("player", 16) and select(4, instant(GetInventoryItemLink("player", 16)))
  local wearing2h = mainLoc == "INVTYPE_2HWEAPON"
  local cands = {}
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local link = C_Container.GetContainerItemLink(bag, slot)
      if link then
        local itemID, _, _, loc, _, c, s = instant(link)
        for _, sl in ipairs(SLOTS) do
          if sl.loc[loc] and reqLevel(link) <= lvl and canUse(sl, c, s, cls, lvl) then
            local st = bagStats(bag, slot)
            local fit = fitScore(st, caster)
            if fit > 0 then
              cands[#cands + 1] = { bag = bag, slot = slot, link = link, il = ilvl(link), fit = fit, boe = st and st.boe, sl = sl, itemID = itemID }
            end
          end
        end
      end
    end
  end
  -- what's worn now, per inventory slot
  local worn = {}
  for _, sl in ipairs(SLOTS) do
    for _, inv in ipairs(sl.inv) do
      if not worn[inv] then
        local link = GetInventoryItemLink("player", inv)
        worn[inv] = { link = link, il = ilvl(link), fit = link and fitScore(wornStats(inv), caster) or 0 }
      end
    end
  end
  local function beats(a, w)
    if not w.link then return true end
    if a.fit ~= w.fit then return a.fit > w.fit and a.il >= w.il - 3 end   -- right stats win unless far lower level
    return a.il > w.il
  end
  table.sort(cands, function(a, b) if a.fit ~= b.fit then return a.fit > b.fit end return a.il > b.il end)
  local swaps, used = {}, {}
  for _, sl in ipairs(SLOTS) do
    local skip = (sl.weapon == "2h" and not wearing2h and GetInventoryItemLink("player", 16))
      or (sl.weapon == "1h" and wearing2h) or (sl.off and wearing2h)
    if not skip then
      for _, inv in ipairs(sl.inv) do
        local w = worn[inv]
        for _, a in ipairs(cands) do
          local key = a.bag .. ":" .. a.slot
          if a.sl == sl and not used[key] and beats(a, w) then
            used[key] = true
            swaps[#swaps + 1] = { cand = a, inv = inv, worn = w, label = sl.label, gain = a.il - (w.il or 0) }
            break
          end
        end
      end
    end
  end
  return swaps
end
ns.equipBestPlan = plan

-- ===== the window =====
local win, rows = nil, {}
local ROWS = 10
local function makeWin()
  local f = CreateFrame("Frame", "GuildBoardEquipBest", UIParent, "BackdropTemplate")
  f:SetSize(420, 96 + ROWS * 30); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
  f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  f:SetBackdropColor(0.05, 0.05, 0.08, 0.96)
  f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
  tinsert(UISpecialFrames, "GuildBoardEquipBest")
  local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetPoint("TOPLEFT", 12, -10); t:SetText("Guild Board: best gear in your bags")
  local x = CreateFrame("Button", nil, f, "UIPanelCloseButton"); x:SetPoint("TOPRIGHT", 2, 2)
  f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.status:SetPoint("TOPLEFT", 12, -30); f.status:SetWidth(396); f.status:SetJustifyH("LEFT")
  for i = 1, ROWS do
    local r = CreateFrame("Frame", nil, f); r:SetSize(396, 28); r:SetPoint("TOPLEFT", 12, -48 - (i - 1) * 30)
    r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate"); r.check:SetSize(22, 22); r.check:SetPoint("LEFT", 0, 0)
    r.gain = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); r.gain:SetPoint("LEFT", 26, 0); r.gain:SetWidth(32); r.gain:SetJustifyH("LEFT")
    r.top = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.top:SetPoint("TOPLEFT", 60, -1); r.top:SetWidth(336); r.top:SetJustifyH("LEFT"); r.top:SetWordWrap(false)
    r.sub = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.sub:SetPoint("BOTTOMLEFT", 60, 1); r.sub:SetWidth(336); r.sub:SetJustifyH("LEFT"); r.sub:SetWordWrap(false)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
      if not self.swap then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(self.swap.cand.link); GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
  end
  f.equip = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); f.equip:SetSize(110, 24); f.equip:SetPoint("BOTTOMRIGHT", -12, 12); f.equip:SetText("Equip")
  f.refresh = CreateFrame("Button", nil, f, "UIPanelButtonTemplate"); f.refresh:SetSize(90, 24); f.refresh:SetPoint("RIGHT", f.equip, "LEFT", -6, 0); f.refresh:SetText("Check again")
  f.note = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); f.note:SetPoint("BOTTOMLEFT", 12, 18); f.note:SetWidth(190); f.note:SetJustifyH("LEFT")
  f.note:SetTextColor(0.62, 0.62, 0.62); f.note:SetText("Bind-on-equip items start unticked.")
  return f
end

local swaps = {}
local function fill()
  swaps = plan()
  for i, r in ipairs(rows) do
    local s = swaps[i]
    r.swap = s
    if s then
      local g = s.gain
      r.gain:SetText((g >= 8 and GREEN or g > 0 and GOLD or GRAY) .. (g >= 0 and "+" or "") .. g .. "|r")
      r.top:SetText(s.label .. ":  " .. s.cand.link)
      local was = s.worn.link and (GRAY .. "replaces " .. "|r" .. s.worn.link .. GRAY .. " (il " .. s.worn.il .. ")|r") or (GRAY .. "slot is empty|r")
      local why = (s.cand.fit > (s.worn.fit or 0) and s.worn.link) and "  |cff33ff99better stats|r" or ""
      r.sub:SetText(was .. why .. (s.cand.boe and "  |cffff8040binds when equipped|r" or ""))
      r.check:SetChecked(not s.cand.boe)
      r:Show()
    else
      r:Hide()
    end
  end
  win.status:SetText(#swaps == 0 and "You're already wearing your best gear from your bags." or
    (#swaps .. " upgrade" .. (#swaps == 1 and "" or "s") .. " in your bags. Untick any you want to keep off, then Equip."))
  win.equip:SetEnabled(#swaps > 0)
end

local function doEquip()
  if InCombatLockdown() then print("|cff33ff99Guild Board|r: can't change gear in combat."); return end
  local todo = {}
  for i, r in ipairs(rows) do if r:IsShown() and r.check:GetChecked() and r.swap then todo[#todo + 1] = r.swap end end
  local n = 0
  local function step()
    local s = table.remove(todo, 1)
    if not s then
      print(("|cff33ff99Guild Board|r: equipped %d piece%s."):format(n, n == 1 and "" or "s"))
      C_Timer.After(0.6, function() if win and win:IsShown() then fill() end end)
      return
    end
    -- make sure the item is still where we saw it
    if C_Container.GetContainerItemLink(s.cand.bag, s.cand.slot) == s.cand.link and not InCombatLockdown() then
      ClearCursor()
      C_Container.PickupContainerItem(s.cand.bag, s.cand.slot)
      EquipCursorItem(s.inv)
      ClearCursor()
      n = n + 1
    end
    C_Timer.After(0.35, step)
  end
  step()
end

local function open()
  if not R() then print("|cff33ff99Guild Board|r: gear rules not loaded."); return end
  if not win then
    win = makeWin()
    win.equip:SetScript("OnClick", doEquip)
    win.refresh:SetScript("OnClick", fill)
  end
  win:Show(); fill()
end
ns.openEquipBest = open
ns.toggleEquipBest = function() if win and win:IsShown() then win:Hide() else open() end end

-- refresh the open window when bags change
local ev = CreateFrame("Frame")
ev:RegisterEvent("BAG_UPDATE_DELAYED"); ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED"); ev:RegisterEvent("PLAYER_LOGIN")
local pending
ev:SetScript("OnEvent", function(_, e)
  if e == "PLAYER_LOGIN" then
    -- "Equip best gear" button on top of your bags (the combined bag or the backpack, whichever the game uses)
    local function attach(frame)
      if not frame or frame.gbEquipBtn then return end
      local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
      b:SetSize(120, 20); b:SetText("Equip best gear")
      b:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -4, 2)
      b:SetScript("OnClick", ns.toggleEquipBest)
      b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine("Guild Board: equip best gear")
        GameTooltip:AddLine("Shows the gear in your bags that beats what you're wearing. Click Equip to put it on.", 1, 1, 1, true); GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      frame.gbEquipBtn = b
    end
    attach(_G.ContainerFrameCombinedBags); attach(_G.ContainerFrame1)
    -- Bagnon / BagBrother replace the bag window: hook their inventory frame when it opens
    for _, name in ipairs({ "Bagnon", "BagBrother" }) do
      local A = _G[name]
      if type(A) == "table" and type(A.Frames) == "table" and A.Frames.Show and not A.gbHooked then
        A.gbHooked = true
        hooksecurefunc(A.Frames, "Show", function(_, id)
          if id == "inventory" then
            local ok, f = pcall(A.Frames.Get, A.Frames, "inventory")
            if ok and type(f) == "table" and f[0] then attach(f) end
          end
        end)
      end
    end
    return
  end
  if not (win and win:IsShown()) or pending then return end
  pending = true
  C_Timer.After(0.5, function() pending = false; if win and win:IsShown() then fill() end end)
end)
