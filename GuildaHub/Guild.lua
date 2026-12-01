-- Guild.lua: the guild roster as the game reports it (who exists, who is online, where).

local _, ns = ...

local Guild = {}
ns.Guild = Guild

Guild.roster = {}   -- array of { key, name, level, class, zone, online, rank }
Guild.byKey = {}    -- key -> roster entry

local RECENT = 180

--- Ask the server for a fresh roster (the server answers at most every ~10 seconds).
function Guild.Request()
  if C_GuildInfo and type(C_GuildInfo.GuildRoster) == "function" then
    pcall(C_GuildInfo.GuildRoster)
  elseif type(GuildRoster) == "function" then
    pcall(GuildRoster)
  end
end

local function scan()
  if type(GetNumGuildMembers) ~= "function" or type(GetGuildRosterInfo) ~= "function" then return end
  local okCount, total = pcall(GetNumGuildMembers)
  total = okCount and ns.Num(total) or 0
  if total == 0 then return end

  local roster, byKey = {}, {}
  for i = 1, total do
    local ok, name, rank, _, level, _, zone, _, _, online, _, classFile = pcall(GetGuildRosterInfo, i)
    name = ok and ns.Str(name) or nil
    local key = ns.Key(name)
    if key and not byKey[key] then
      local entry = {
        key = key,
        name = name,
        rank = ns.Str(rank),
        level = ns.Num(level),
        zone = ns.Str(zone),
        online = (not ns.IsSecret(online)) and online and true or false,
        class = ns.Str(classFile),
      }
      roster[#roster + 1] = entry
      byKey[key] = entry
    end
  end
  Guild.roster = roster
  Guild.byKey = byKey
  ns.Signal("ROSTER")
end

--- Online according to the roster, or heard from over the addon channel very recently.
function Guild.IsOnline(key)
  local entry = Guild.byKey[key]
  if entry then return entry.online end
  local m = ns.Member(key)
  return m ~= nil and (time() - (tonumber(m.seen) or 0)) < RECENT
end

--- Best name to whisper or invite: the roster's full name, else the last sender name.
function Guild.FullName(key)
  local entry = Guild.byKey[key]
  if entry then return entry.name end
  local m = ns.Member(key)
  return m and ns.Str(m.name) or key
end

ns.Listen("START", function()
  ns.OnEvent("GUILD_ROSTER_UPDATE", function()
    ns.Debounce("guild-scan", 0.5, scan)
  end)
  Guild.Request()
  C_Timer.After(3, scan)
end)
