-- Comm.lua: guild-only addon messages. Everything is sent on the GUILD addon channel, so
-- only guild members running the addon ever receive it.
--
-- A message is tab-separated text: COMMAND <tab> field <tab> field ...
-- Sends go through a queue (one per second) because the client throttles addon messages
-- and blocks them completely in some situations (for example inside instances).

local _, ns = ...

local Comm = {}
ns.Comm = Comm

local PREFIX = "GuildaHub"
local SEP = "\t"
local MAX_LENGTH = 250
local MAX_QUEUE = 300
local MAX_TRIES = 40

local queue = {}
local handlers = {}

local function lockedDown()
  local C = C_ChatInfo
  if not (C and C.InChatMessagingLockdown) then return false end
  local ok, locked = pcall(C.InChatMessagingLockdown)
  return ok and locked and true or false
end

--- Build a message from its fields.
function Comm.Pack(...)
  return table.concat({ ... }, SEP)
end

--- Queue a message for the guild. With a `key`, a queued message with the same key is
-- replaced instead of sent twice (used for things that are re-announced, like profiles).
function Comm.Send(text, key)
  if type(text) ~= "string" or #text == 0 or #text > MAX_LENGTH then return end
  if key then
    for i = 1, #queue do
      if queue[i].key == key then
        queue[i].text = text
        return
      end
    end
  end
  if #queue >= MAX_QUEUE then return end
  queue[#queue + 1] = { text = text, key = key, tries = 0 }
end

--- Register the function that receives one command: fn(senderKey, senderName, fields).
function Comm.Handle(command, fn)
  handlers[command] = fn
end

local function pump()
  local item = queue[1]
  if not item then return end
  if type(IsInGuild) ~= "function" or not IsInGuild() then
    queue = {}
    return
  end
  if lockedDown() then return end

  local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, item.text, "GUILD")
  local success = Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success or 0
  local sent = ok and (result == nil or result == true or result == success)
  item.tries = item.tries + 1
  if sent or not ok or item.tries >= MAX_TRIES then
    table.remove(queue, 1)
  end
end

local function onAddonMessage(prefix, text, channel, sender)
  if ns.IsSecret(prefix) or prefix ~= PREFIX then return end
  if ns.IsSecret(channel) or channel ~= "GUILD" then return end
  text = ns.Str(text)
  sender = ns.Str(sender)
  if not text or not sender then return end
  if not ns.guildName then return end

  local key = ns.Key(sender)
  if not key or key == ns.playerKey then return end

  -- The game echoes my own guild messages back. If the sender is me under a name form
  -- I did not expect, adopt that form instead of listing myself twice.
  if type(UnitIsUnit) == "function" then
    local ok, same = pcall(UnitIsUnit, sender, "player")
    if ok and not ns.IsSecret(same) and same then
      ns.SetPlayerKey(key, sender)
      ns.Profile.UpdateSelf()
      return
    end
  end

  local fields = ns.Split(text, SEP)
  local handler = handlers[fields[1]]
  if not handler then return end

  local m = ns.Member(key, true)
  if m then
    m.seen = time()
    m.name = sender
  end
  handler(key, sender, fields)
end

ns.Listen("START", function()
  if not (C_ChatInfo and C_ChatInfo.SendAddonMessage and C_ChatInfo.RegisterAddonMessagePrefix) then
    ns.Print("este cliente não oferece mensagens de addon; a sincronização com a guilda está desligada.")
    return
  end
  pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
  ns.OnEvent("CHAT_MSG_ADDON", onAddonMessage)
  C_Timer.NewTicker(1, pump)
  ns.Signal("COMM_READY")
end)
