-- Core.lua: namespace, saved data, events, small helpers and the slash command.

local ADDON, ns = ...

ns.ADDON = ADDON
ns.VERSION = "0.1.1"
ns.PROTO = 1

-- Helpers ------------------------------------------------------------------------

--- True when the client marks a value as "secret" (Forever hides some values from addons).
function ns.IsSecret(v)
  return type(issecretvalue) == "function" and issecretvalue(v) and true or false
end

--- The value when it is a usable, non-secret string; otherwise nil.
function ns.Str(v)
  if v == nil or ns.IsSecret(v) then return nil end
  if type(v) ~= "string" or v == "" then return nil end
  return v
end

--- The value as a non-secret number; otherwise nil.
function ns.Num(v)
  if v == nil or ns.IsSecret(v) then return nil end
  return tonumber(v)
end

--- Stable key for a character name: the name without any "-Realm" suffix.
function ns.Key(name)
  name = ns.Str(name)
  if not name then return nil end
  return (name:gsub("%-[^%-]*$", ""))
end

function ns.Split(text, sep)
  local out = {}
  for part in (text .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = part end
  return out
end

function ns.Print(msg)
  local frame = DEFAULT_CHAT_FRAME
  if frame and frame.AddMessage then
    frame:AddMessage("|cff33ccffGuildaHub|r: " .. tostring(msg))
  end
end

function ns.After(seconds, fn)
  C_Timer.After(seconds, fn)
end

--- Run fn once after `seconds`, ignoring repeated calls with the same key meanwhile.
local debouncing = {}
function ns.Debounce(key, seconds, fn)
  if debouncing[key] then return end
  debouncing[key] = true
  C_Timer.After(seconds, function()
    debouncing[key] = nil
    fn()
  end)
end

-- Game events --------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

--- Call fn(...) on a game event. Unknown event names are ignored instead of erroring.
function ns.OnEvent(event, fn)
  if not eventHandlers[event] then
    eventHandlers[event] = {}
    pcall(eventFrame.RegisterEvent, eventFrame, event)
  end
  table.insert(eventHandlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
  local list = eventHandlers[event]
  if not list then return end
  for i = 1, #list do list[i](...) end
end)

-- Internal signals (module to module) ----------------------------------------------

local listeners = {}

function ns.Listen(signal, fn)
  listeners[signal] = listeners[signal] or {}
  table.insert(listeners[signal], fn)
end

function ns.Signal(signal, ...)
  local list = listeners[signal]
  if not list then return end
  for i = 1, #list do list[i](...) end
end

-- Saved data -----------------------------------------------------------------------

local function initDB()
  if type(GuildaHubDB) ~= "table" then GuildaHubDB = {} end
  local db = GuildaHubDB
  if type(db.guilds) ~= "table" then db.guilds = {} end
  if db.notify == nil then db.notify = true end

  if type(GuildaHubCharDB) ~= "table" then GuildaHubCharDB = {} end
  local char = GuildaHubCharDB
  if type(char.roles) ~= "table" then char.roles = {} end
  if type(char.need) ~= "table" then char.need = {} end
  if type(char.recipes) ~= "table" then char.recipes = {} end

  ns.db = db
  ns.char = char
end

--- Members table of the current guild, or nil while the guild is not known.
function ns.Members()
  local guild = ns.guildName
  if not guild or not ns.db then return nil end
  local store = ns.db.guilds[guild]
  if type(store) ~= "table" then
    store = { members = {} }
    ns.db.guilds[guild] = store
  end
  if type(store.members) ~= "table" then store.members = {} end
  return store.members
end

--- Saved record for one member (created when `create` is true).
function ns.Member(key, create)
  local members = ns.Members()
  if not members or not key then return nil end
  local m = members[key]
  if not m and create then
    m = { profs = {} }
    members[key] = m
  end
  if m and type(m.profs) ~= "table" then m.profs = {} end
  return m
end

local FORGET_AFTER = 45 * 24 * 3600

local function pruneOldMembers()
  local members = ns.Members()
  if not members then return end
  local now = time()
  for key, m in pairs(members) do
    if key ~= ns.playerKey and (type(m) ~= "table" or (now - (tonumber(m.seen) or 0)) > FORGET_AFTER) then
      members[key] = nil
    end
  end
end

-- Roles ----------------------------------------------------------------------------

ns.ROLE_ORDER = { "T", "H", "D" }
ns.ROLE_NAME = { T = "Tank", H = "Healer", D = "DPS" }
ns.ROLE_COLOR = { T = "ff4d94ff", H = "ff40d040", D = "ffff5555" }

--- "TH" style string from a { T = true, H = true } table.
function ns.RolesToString(set)
  local out = ""
  for _, r in ipairs(ns.ROLE_ORDER) do
    if set and set[r] then out = out .. r end
  end
  return out
end

--- Keep only valid role letters, in canonical order.
function ns.CleanRoles(text)
  text = ns.Str(text) or ""
  local out = ""
  for _, r in ipairs(ns.ROLE_ORDER) do
    if text:find(r, 1, true) then out = out .. r end
  end
  return out
end

--- Coloured "Tank, Healer" text for a roles string.
function ns.RoleText(roles)
  local parts = {}
  for _, r in ipairs(ns.ROLE_ORDER) do
    if roles and roles:find(r, 1, true) then
      parts[#parts + 1] = "|c" .. ns.ROLE_COLOR[r] .. ns.ROLE_NAME[r] .. "|r"
    end
  end
  return table.concat(parts, ", ")
end

--- Name coloured by class file ("WARRIOR"), plain when the class is unknown.
function ns.ClassColored(name, classFile)
  local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if color and color.colorStr then
    return "|c" .. color.colorStr .. name .. "|r"
  end
  return name
end

-- Player actions -------------------------------------------------------------------

--- Open the chat box with a whisper to `name` ready to type.
function ns.Whisper(name)
  name = ns.Str(name)
  if not name then return end
  if ChatFrameUtil and type(ChatFrameUtil.SendTell) == "function" then
    pcall(ChatFrameUtil.SendTell, name)
  elseif type(ChatFrame_SendTell) == "function" then
    pcall(ChatFrame_SendTell, name)
  else
    ns.Print("Use: /w " .. name)
  end
end

function ns.Invite(name)
  name = ns.Str(name)
  if not name then return end
  if C_PartyInfo and type(C_PartyInfo.InviteUnit) == "function" then
    pcall(C_PartyInfo.InviteUnit, name)
  elseif type(InviteUnit) == "function" then
    pcall(InviteUnit, name)
  end
end

-- Start-up -------------------------------------------------------------------------

local function readGuildName()
  if type(IsInGuild) ~= "function" or not IsInGuild() then return nil end
  local ok, name = pcall(GetGuildInfo, "player")
  if ok then return ns.Str(name) end
  return nil
end

--- My character name exactly as chat and addon-message senders give it. Forever names
-- carry a surname ("Ana Smith"): the client returns it either already joined or as the
-- second value of UnitName / UnitNameUnmodified. Also returns the first name alone.
local function readPlayerName()
  local consts = Constants and Constants.CharacterNameSeparatorConsts
  local sep = consts and ns.Str(consts.CHARACTERNAME_SURNAME_SEPARATOR) or " "
  local first
  for _, fn in ipairs({ UnitName or false, UnitNameUnmodified or false }) do
    if fn then
      local ok, name, second = pcall(fn, "player")
      name = ok and ns.Str(name) or nil
      second = ok and ns.Str(second) or nil
      if name then
        local cut = name:find(sep, 1, true)
        if cut and cut > 1 then return name, name:sub(1, cut - 1) end
        if second then return name .. sep .. second, name end
        first = first or name
      end
    end
  end
  return first, first
end

--- Adopt `key` as my own key (used when the game proves a sender is me) and drop the
-- record saved under the previous key.
function ns.SetPlayerKey(key, fullName)
  local old = ns.playerKey
  if not key or key == old then return end
  ns.playerKey = key
  ns.playerName = fullName or key
  local members = ns.Members()
  if members and old then members[old] = nil end
  if ns.LFG and old then ns.LFG.entries[old] = nil end
end

local started = false

--- Wait until the client knows the guild name, then start every module once.
local function tryStart(attempt)
  if started then return end
  local guild = readGuildName()
  if guild then
    started = true
    ns.guildName = guild
    -- Version 0.1.0 saved my own record under the first name alone; remove that copy.
    local members = ns.Members()
    if members and ns.playerFirst and ns.playerFirst ~= ns.playerKey then
      members[ns.playerFirst] = nil
    end
    pruneOldMembers()
    ns.Signal("START")
    return
  end
  if attempt < 30 then
    C_Timer.After(4, function() tryStart(attempt + 1) end)
  end
end

ns.OnEvent("ADDON_LOADED", function(name)
  if name == ADDON then initDB() end
end)

ns.OnEvent("PLAYER_LOGIN", function()
  if not ns.db then initDB() end
  ns.playerName, ns.playerFirst = readPlayerName()
  ns.playerKey = ns.Key(ns.playerName)
  C_Timer.After(5, function() tryStart(1) end)
end)

ns.OnEvent("PLAYER_GUILD_UPDATE", function()
  if not started and ns.playerKey then
    C_Timer.After(2, function() tryStart(29) end)
  end
end)

-- Slash command --------------------------------------------------------------------

SLASH_GUILDAHUB1 = "/gh"
SLASH_GUILDAHUB2 = "/guildahub"
SLASH_GUILDAHUB3 = "/guilda"

SlashCmdList["GUILDAHUB"] = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "avisos" then
    ns.db.notify = not ns.db.notify
    ns.Print("Avisos de procura de grupo no chat: " .. (ns.db.notify and "ligados" or "desligados") .. ".")
  elseif msg == "ajuda" or msg == "help" then
    ns.Print("/gh abre a janela. /gh avisos liga ou desliga os avisos de procura de grupo no chat.")
  else
    ns.UI.Toggle()
  end
end

function GuildaHub_OnAddonCompartmentClick()
  ns.UI.Toggle()
end
