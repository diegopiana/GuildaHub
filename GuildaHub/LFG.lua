-- LFG.lua: who in the guild is looking for a group right now.
--
-- Messages:
--   L  mode dungeonKey roles level class   an announcement, repeated every minute while active
--   X                                      "I am no longer looking"
--
-- mode "P": a player looking for a group; roles = what they play.
-- mode "G": someone forming a group;      roles = what the group still needs.
-- Nothing here is saved: an announcement disappears when it stops being repeated.

local _, ns = ...

local Comm = ns.Comm

local LFG = {}
ns.LFG = LFG

LFG.entries = {}   -- key -> { key, name, mode, dungeon, roles, level, class, t }
LFG.mine = nil     -- { mode, dungeon, roles } while I am announcing

local HEARTBEAT = 60
local EXPIRES = 150

local function announce()
  local mine = LFG.mine
  if not mine then return end
  local m = ns.Profile.UpdateSelf() or {}
  Comm.Send(Comm.Pack("L", mine.mode, mine.dungeon, mine.roles, m.level or 0, m.class or ""), "L")
  LFG.entries[ns.playerKey] = {
    key = ns.playerKey,
    name = ns.playerName,
    mode = mine.mode,
    dungeon = mine.dungeon,
    roles = mine.roles,
    level = m.level or 0,
    class = m.class,
    t = GetTime(),
    own = true,
  }
  ns.Signal("LFG")
end

--- Start (or update) my announcement. Returns false with a reason when it cannot start.
function LFG.Start(mode, dungeon, roles)
  if not ns.guildName then return false, "Você precisa estar em uma guilda." end
  if roles == "" then
    return false, mode == "G" and "Marque pelo menos uma função que o grupo precisa."
      or "Marque pelo menos uma função que você joga."
  end
  LFG.mine = { mode = mode == "G" and "G" or "P", dungeon = dungeon, roles = roles }
  announce()
  return true
end

function LFG.Stop(silent)
  if not LFG.mine then return end
  LFG.mine = nil
  LFG.entries[ns.playerKey] = nil
  Comm.Send("X", "L")
  ns.Signal("LFG")
  if not silent then ns.Print("seu anúncio de procura de grupo foi encerrado.") end
end

--- Sorted list of current announcements, optionally only those involving one role.
function LFG.List(role)
  local out = {}
  for _, e in pairs(LFG.entries) do
    if not role or e.roles:find(role, 1, true) then out[#out + 1] = e end
  end
  table.sort(out, function(a, b)
    if a.dungeon ~= b.dungeon then return ns.DungeonName(a.dungeon) < ns.DungeonName(b.dungeon) end
    return a.key < b.key
  end)
  return out
end

--- "Procura grupo: Tank, Healer" / "Precisa de: Healer" for one announcement.
function LFG.Describe(e)
  if e.mode == "G" then return "Precisa de: " .. ns.RoleText(e.roles) end
  return "Joga de: " .. ns.RoleText(e.roles)
end

Comm.Handle("L", function(key, sender, f)
  local mode = f[2] == "G" and "G" or "P"
  local dungeon = ns.DUNGEON_BY_KEY[f[3] or ""] and f[3] or "OTHER"
  local roles = ns.CleanRoles(f[4])
  if roles == "" then return end
  local classFile = (f[6] or ""):match("^%u+$")

  local old = LFG.entries[key]
  LFG.entries[key] = {
    key = key,
    name = sender,
    mode = mode,
    dungeon = dungeon,
    roles = roles,
    level = math.max(0, math.min(999, tonumber(f[5]) or 0)),
    class = classFile,
    t = GetTime(),
  }
  ns.Signal("LFG")

  local isNews = not old or old.mode ~= mode or old.dungeon ~= dungeon or old.roles ~= roles
  if isNews and ns.db.notify then
    local who = ns.ClassColored(key, classFile)
    if mode == "G" then
      ns.Print(who .. " está montando grupo para " .. ns.DungeonName(dungeon)
        .. " e precisa de " .. ns.RoleText(roles) .. ". (/gh)")
    else
      ns.Print(who .. " procura grupo para " .. ns.DungeonName(dungeon)
        .. " como " .. ns.RoleText(roles) .. ". (/gh)")
    end
  end
end)

Comm.Handle("X", function(key)
  if LFG.entries[key] then
    LFG.entries[key] = nil
    ns.Signal("LFG")
  end
end)

--- Close my announcement when it is no longer needed.
local function checkGroup()
  local mine = LFG.mine
  if not mine or type(IsInGroup) ~= "function" then return end
  if mine.mode == "P" and IsInGroup() then
    LFG.Stop(true)
    ns.Print("você entrou em um grupo; seu anúncio foi encerrado.")
  elseif mine.mode == "G" and type(GetNumGroupMembers) == "function" and not (IsInRaid and IsInRaid()) then
    local ok, count = pcall(GetNumGroupMembers)
    if ok and (ns.Num(count) or 0) >= 5 then
      LFG.Stop(true)
      ns.Print("o grupo está completo; seu anúncio foi encerrado.")
    end
  end
end

ns.Listen("HELLO_REPLY", announce)

ns.Listen("COMM_READY", function()
  ns.OnEvent("GROUP_ROSTER_UPDATE", function() ns.Debounce("lfg-group", 1, checkGroup) end)
  ns.OnEvent("PLAYER_LOGOUT", function()
    if LFG.mine and C_ChatInfo and C_ChatInfo.SendAddonMessage then
      pcall(C_ChatInfo.SendAddonMessage, "GuildaHub", "X", "GUILD")
    end
  end)

  C_Timer.NewTicker(HEARTBEAT, announce)
  C_Timer.NewTicker(15, function()
    local now, changed = GetTime(), false
    for key, e in pairs(LFG.entries) do
      if not e.own and now - e.t > EXPIRES then
        LFG.entries[key] = nil
        changed = true
      end
    end
    if changed then ns.Signal("LFG") end
  end)
end)
