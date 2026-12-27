-- Guild Board: two "don't miss this" alerts (both asked for by Blexas).
--   Quest items: when an item that starts a quest lands in your bags, a popup and a chat line say so. /gb questitems turns it off.
--   Iconic talents: when a signature talent (Bestial Wrath, Shadowform, Ice Block...) can be bought with the points you have, you get
--     a line, and so does the guild. It asks the game's own talent tree, so Legacy's early talent points count and trees you never
--     put points in stay quiet. Each talent is announced once per character. Shown with the ding alerts.

local _, ns = ...
local SEP = ns.SEP or "^"
local GREEN, GOLD = "|cff33ff99", "|cffffd100"
local try = ns.try
local function db() return ns.db() end

-- ===== items that start a quest =====
local told, firstScan = {}, true
local function questInfo(b, s)
  if C_Container and C_Container.GetContainerItemQuestInfo then
    local q = try(C_Container.GetContainerItemQuestInfo, b, s)
    if type(q) == "table" then return q.questID, q.isActive end
  else
    local _, id, active = try(GetContainerItemQuestInfo, b, s); return id, active
  end
end
local function scanBags()
  if db().questItemsOff then return end
  local slots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local quiet = firstScan
  firstScan = false
  for b = 0, 5 do
    for s = 1, tonumber((try(slots, b))) or 0 do
      local id, active = questInfo(b, s)
      if id and not active and not told[id] and not (C_QuestLog and try(C_QuestLog.IsQuestFlaggedCompleted, id)) then
        told[id] = true
        local info = C_Container and try(C_Container.GetContainerItemInfo, b, s)
        local link = info and info.hyperlink or "An item in your bags"
        print(GREEN .. "Guild Board|r: " .. link .. " starts a quest. Right-click it in your bags to pick the quest up.")
        if not quiet and RaidNotice_AddMessage and RaidWarningFrame then
          RaidNotice_AddMessage(RaidWarningFrame, (info and info.itemName or link:match("%[(.-)%]") or "That item") .. " starts a quest!", { r = 1, g = 0.82, b = 0 })
        end
      end
    end
  end
end
ns.toggleQuestItems = function()
  db().questItemsOff = not db().questItemsOff or nil
  print(GREEN .. "Guild Board|r quest item reminders are " .. (db().questItemsOff and "OFF" or "ON"))
end

-- ===== iconic talents =====
local ICONIC = {
  WARRIOR = "Mortal Strike,Bloodthirst,Shield Slam,Sweeping Strikes,Death Wish,Last Stand,Concussion Blow",
  PALADIN = "Holy Shock,Holy Shield,Repentance,Blessing of Sanctuary,Seal of Command,Divine Favor,Templar's Bulwark",
  HUNTER = "Bestial Wrath,Summon Hawk,Intimidation,Trueshot Aura,Scatter Shot,Wyvern Sting,Counterattack",
  ROGUE = "Preparation,Adrenaline Rush,Blade Flurry,Cold Blood,Hemorrhage,Premeditation,Ghostly Strike,Riposte",
  PRIEST = "Shadowform,Power Infusion,Lightwell,Vampiric Embrace,Silence,Mind Flay,Inner Focus",
  SHAMAN = "Stormstrike,Elemental Mastery,Mana Tide Totem,Nature's Swiftness,Rage of the Farseer,Maelstrom Weapon",
  MAGE = "Ice Block,Ice Barrier,Combustion,Arcane Power,Presence of Mind,Blast Wave,Pyroblast,Cold Snap",
  WARLOCK = "Conflagrate,Siphon Life,Dark Pact,Soul Link,Demonic Sacrifice,Shadowburn",
  DRUID = "Moonkin Form,Swiftmend,Nature's Swiftness,Leader of the Pack,Feral Charge,Insect Swarm",
}
local KNOWN = {}
for _, list in pairs(ICONIC) do for n in list:gmatch("[^,]+") do KNOWN[n] = true end end

local function readyNow()      -- iconic talents you own or could buy right now: { name = "own" | "ready" }; nil if the tree isn't loaded
  local cfg = C_ClassTalents and C_Traits and try(C_ClassTalents.GetActiveConfigID)
  local info = cfg and try(C_Traits.GetConfigInfo, cfg)
  if not (info and info.treeIDs) then return nil end
  local out = {}
  for _, tree in ipairs(info.treeIDs) do
    for _, id in ipairs(try(C_Traits.GetTreeNodes, tree) or {}) do
      local n = try(C_Traits.GetNodeInfo, cfg, id)
      if n and n.isVisible ~= false and ((n.currentRank or 0) > 0 or n.canPurchaseRank) then
        local name = ns.traitName(cfg, id, n)
        if name and KNOWN[name] then out[name] = (n.currentRank or 0) > 0 and "own" or "ready" end
      end
    end
  end
  return out
end
local function checkTalents()
  local now = readyNow()
  if not now then return end
  if type(db().iconicSeen) ~= "table" then db().iconicSeen = {} end
  local seen, first = db().iconicSeen[ns.me()], false
  if type(seen) ~= "table" then seen, first = {}, true; db().iconicSeen[ns.me()] = seen end
  local new = {}
  for name, state in pairs(now) do
    if not seen[name] then seen[name] = true; if state == "ready" and not first then new[#new + 1] = name end end
  end
  if #new == 0 then return end
  table.sort(new)
  if ns.dingAlertsOn and ns.dingAlertsOn() then ns.announce(GOLD .. table.concat(new, " and ") .. "|r is ready to learn. You have the talent points for it!") end
  if not ns.inInstance() then ns.send("IT" .. SEP .. table.concat(new, ",")) end
end
ns.handlers.IT = function(sender, f)
  if sender == ns.me() or not (ns.dingAlertsOn and ns.dingAlertsOn()) then return end
  local names = {}
  for n in tostring(f[1] or ""):gmatch("[^,]+") do if KNOWN[n] and #names < 3 then names[#names + 1] = n end end     -- only names on our own list
  if #names > 0 then ns.announce(ns.display(sender) .. " can learn " .. table.concat(names, " and ") .. " now!") end
end

local bagWait, talentWait, ready
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP", "TRAIT_CONFIG_UPDATED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e)
  if e == "PLAYER_ENTERING_WORLD" then
    if ready == nil then ready = false; C_Timer.After(15, function() ready = true; ns.safe("questitems", scanBags); ns.safe("dings", checkTalents) end) end
  elseif not ready then return
  elseif e == "BAG_UPDATE_DELAYED" then
    if bagWait then return end
    bagWait = true; C_Timer.After(1, function() bagWait = nil; ns.safe("questitems", scanBags) end)
  else
    if talentWait then return end
    talentWait = true; C_Timer.After(4, function() talentWait = nil; ns.safe("dings", checkTalents) end)
  end
end)
