-- Guild Board: tank skull (bigbadjace). OFF until you turn it on: right-click the minimap button > Tank skull.
--   When your group role is Tank and you're in a dungeon or raid, the first enemy you fight each pull gets the skull and your
--   group chat gets one line naming it. It only ever acts for the player who turned it on.
--   If the game refuses the marker or the message, the feature switches itself off and says so.

local _, ns = ...
local GREEN = "|cff33ff99"
local try = ns.try
local done = false
local function on() return ns.db().tankSkull == true end
ns.tankSkullOn = on
ns.toggleTankSkull = function()
  ns.db().tankSkull = not on()
  print(GREEN .. "Guild Board|r Tank skull is " .. (on() and "ON. In a dungeon or raid, with the Tank role, your first target each pull gets the skull." or "OFF."))
end
local function plain(v) return not (issecretvalue and issecretvalue(v)) and v or false end
local function mark()
  if done or not on() then return end
  local inside, kind = try(IsInInstance)
  if not inside or (kind ~= "party" and kind ~= "raid") or not try(IsInGroup) then return end
  if plain(try(UnitGroupRolesAssigned, "player")) ~= "TANK" then return end
  if not plain(try(UnitExists, "target")) or not plain(try(UnitCanAttack, "player", "target")) then return end
  done = true
  SetRaidTarget("target", 8)
  if C_ChatInfo and try(C_ChatInfo.InChatMessagingLockdown) then return end      -- the game mutes addon chat in some fights
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  local where = (LE_PARTY_CATEGORY_INSTANCE and try(IsInGroup, LE_PARTY_CATEGORY_INSTANCE) and "INSTANCE_CHAT") or (try(IsInRaid) and "RAID") or "PARTY"
  if send then send("{skull} Kill first: %t", where) end                         -- the game fills in the target's name
end
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, addon, func)
  if e == "PLAYER_REGEN_ENABLED" then done = false
  elseif e == "PLAYER_REGEN_DISABLED" then ns.safe("tankskull", mark)
  elseif e == "PLAYER_TARGET_CHANGED" then if not done and on() and InCombatLockdown() then ns.safe("tankskull", mark) end
  elseif addon == "GuildBoard" and on() and (tostring(func):find("SetRaidTarget", 1, true) or tostring(func):find("SendChatMessage", 1, true)) then
    ns.db().tankSkull = false
    print(GREEN .. "Guild Board|r: the game won't let addons do the tank skull here, so it's switched off.")
  end
end)
