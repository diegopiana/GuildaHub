-- Profile.lua: what each member shares with the guild: class, level, roles, professions
-- and the recipes they know.
--
-- Messages:
--   H  proto                                   "I just logged in, tell me about you"
--   P  proto class level roles version          basic profile
--   F  seq total id,skill,max,count,hash,name;… professions (split over several messages)
--   K  profId hash seq total id,id,id…          known recipes of one profession (base 36)
--   Q  targetKey profId                         "please send me your recipes for profId"

local _, ns = ...

local Comm = ns.Comm

local Profile = {}
ns.Profile = Profile

local MAX_RECIPES = 2500
local MAX_PARTS = 80
local CHUNK_BYTES = 200

-- Base 36 keeps recipe ids short on the wire ---------------------------------------

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"

local function toBase36(n)
  if n <= 0 then return "0" end
  local out = ""
  while n > 0 do
    local r = n % 36
    out = DIGITS:sub(r + 1, r + 1) .. out
    n = (n - r) / 36
  end
  return out
end

--- Fingerprint of a sorted id list, to detect "your copy is outdated".
local function hashIds(ids)
  local h = 7
  for i = 1, #ids do h = (h * 31 + ids[i]) % 2147483647 end
  return h
end

-- My own data ----------------------------------------------------------------------

local function cleanName(name)
  return (name:gsub("[,;\t]", " "))
end

--- My professions: array of { id, name, skill, max }.
local function myProfessions()
  local list = {}
  if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then return list end
  local ok, a, b, c, d, e, f = pcall(GetProfessions)
  if not ok then return list end
  local indexes = { a, b, c, d, e, f }
  for i = 1, 6 do
    local index = indexes[i]
    if index then
      local okInfo, name, _, skill, max, _, _, skillLine = pcall(GetProfessionInfo, index)
      name = okInfo and ns.Str(name) or nil
      if name then
        list[#list + 1] = {
          id = ns.Num(skillLine) or (9000 + i),
          name = cleanName(name),
          skill = ns.Num(skill) or 0,
          max = ns.Num(max) or 0,
        }
      end
    end
  end
  return list
end

local function myClassAndLevel()
  local okClass, _, classFile = pcall(UnitClass, "player")
  local okLevel, level = pcall(UnitLevel, "player")
  return (okClass and ns.Str(classFile)) or "", (okLevel and ns.Num(level)) or 0
end

--- Write my own record into the members table so the UI treats me like everyone else.
function Profile.UpdateSelf()
  local m = ns.Member(ns.playerKey, true)
  if not m then return nil end
  local classFile, level = myClassAndLevel()
  m.class = classFile
  m.level = level
  m.roles = ns.RolesToString(ns.char.roles)
  m.ver = ns.VERSION
  m.seen = time()
  m.name = ns.playerName

  local profs = {}
  for _, p in ipairs(myProfessions()) do
    local saved = ns.char.recipes[p.id]
    profs[p.id] = {
      name = p.name,
      skill = p.skill,
      max = p.max,
      count = saved and #saved.ids or 0,
      hash = saved and saved.hash or 0,
      have = saved and saved.hash or nil,
      recipes = saved and saved.ids or nil,
    }
  end
  m.profs = profs
  ns.Signal("MEMBERS")
  return m
end

local lastProfile

--- Announce my profile to the guild. Skipped when nothing changed, unless `force`.
function Profile.Broadcast(force)
  local m = Profile.UpdateSelf()
  if not m then return end

  local entries = {}
  for id, p in pairs(m.profs) do
    entries[#entries + 1] = table.concat({ id, p.skill, p.max, p.count, p.hash, p.name }, ",")
  end
  table.sort(entries)

  local signature = table.concat({ m.class, m.level, m.roles, table.concat(entries, ";") }, "|")
  if not force and signature == lastProfile then return end
  lastProfile = signature

  Comm.Send(Comm.Pack("P", ns.PROTO, m.class, m.level, m.roles, ns.VERSION), "P")

  -- Professions, packed into as few messages as fit.
  local parts, current = {}, ""
  for _, entry in ipairs(entries) do
    if #current > 0 and #current + #entry + 1 > CHUNK_BYTES then
      parts[#parts + 1] = current
      current = ""
    end
    current = (#current > 0) and (current .. ";" .. entry) or entry
  end
  parts[#parts + 1] = current
  for i, part in ipairs(parts) do
    Comm.Send(Comm.Pack("F", i, #parts, part), "F" .. i)
  end
end

local lastRecipeSend = {}

--- Send the recipes I know for one profession (at most once every 45 seconds).
local function sendRecipes(profId)
  local saved = ns.char.recipes[profId]
  if not saved or #saved.ids == 0 then return end
  local now = GetTime()
  if lastRecipeSend[profId] and now - lastRecipeSend[profId] < 45 then return end
  lastRecipeSend[profId] = now

  local parts, current = {}, ""
  for _, id in ipairs(saved.ids) do
    local text = toBase36(id)
    if #current > 0 and #current + #text + 1 > CHUNK_BYTES then
      parts[#parts + 1] = current
      current = ""
    end
    current = (#current > 0) and (current .. "," .. text) or text
  end
  parts[#parts + 1] = current
  if #parts > MAX_PARTS then return end
  for i, part in ipairs(parts) do
    Comm.Send(Comm.Pack("K", profId, saved.hash, i, #parts, part), "K" .. profId .. ":" .. i)
  end
end

-- Reading my recipes from the open profession window -----------------------------------

local function viewingSomeoneElse()
  local C = C_TradeSkillUI
  for _, fn in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
    if type(C[fn]) == "function" then
      local ok, yes = pcall(C[fn])
      if ok and yes then return true end
    end
  end
  return false
end

local function scanOpenProfession()
  local C = C_TradeSkillUI
  if not (C and C.GetBaseProfessionInfo and C.GetAllRecipeIDs and C.GetRecipeInfo) then return end
  if not (ProfessionsFrame and ProfessionsFrame:IsShown()) then return end
  if viewingSomeoneElse() then return end

  local info = C.GetBaseProfessionInfo()
  if type(info) ~= "table" then return end
  local openId = ns.Num(info.professionID)
  local openName = ns.Str(info.professionName)
  if not openId or openId == 0 then return end

  -- Match the open window to one of my professions, by id or (as a fallback) by name.
  local profId
  for _, p in ipairs(myProfessions()) do
    if p.id == openId or (openName and p.name == cleanName(openName)) then
      profId = p.id
      break
    end
  end
  if not profId then return end

  local all = C.GetAllRecipeIDs()
  if type(all) ~= "table" or #all == 0 then return end
  local ids = {}
  for _, recipeID in ipairs(all) do
    local recipe = C.GetRecipeInfo(recipeID)
    if type(recipe) == "table" and recipe.learned and type(recipeID) == "number" then
      ids[#ids + 1] = recipeID
      if #ids >= MAX_RECIPES then break end
    end
  end
  if #ids == 0 then return end
  table.sort(ids)

  local hash = hashIds(ids)
  local saved = ns.char.recipes[profId]
  if saved and saved.hash == hash and #saved.ids == #ids then return end

  ns.char.recipes[profId] = { ids = ids, hash = hash }
  lastRecipeSend[profId] = nil
  sendRecipes(profId)
  Profile.Broadcast(true)
end

local function scanSoon()
  ns.Debounce("recipe-scan", 1.5, function() pcall(scanOpenProfession) end)
end

-- Recipe names -----------------------------------------------------------------------

local nameCache = {}

--- Localised name of a recipe (a spell id), or nil while the client has not loaded it.
function Profile.RecipeName(recipeID)
  local cached = nameCache[recipeID]
  if cached then return cached end
  local name
  if C_Spell and C_Spell.GetSpellName then
    local ok, value = pcall(C_Spell.GetSpellName, recipeID)
    name = ok and ns.Str(value) or nil
  end
  if not name and C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo then
    local ok, recipe = pcall(C_TradeSkillUI.GetRecipeInfo, recipeID)
    name = ok and type(recipe) == "table" and ns.Str(recipe.name) or nil
  end
  if name then
    nameCache[recipeID] = name
  elseif C_Spell and C_Spell.RequestLoadSpellData then
    pcall(C_Spell.RequestLoadSpellData, recipeID)
  end
  return name
end

-- Incoming messages ------------------------------------------------------------------

local profSets = {}     -- senderKey -> set of profession ids seen in the current F series
local recipeParts = {}  -- senderKey -> profId -> { hash, total, parts, got }
local requested = {}    -- "key:profId" -> GetTime() of the last request

--- Ask a member for their recipes after a random pause, unless someone else's request
-- (or their own broadcast) already brought them in.
local function requestRecipes(key, profId)
  local tag = key .. ":" .. profId
  local now = GetTime()
  if requested[tag] and now - requested[tag] < 120 then return end
  requested[tag] = now
  C_Timer.After(3 + math.random() * 17, function()
    local m = ns.Member(key)
    local p = m and m.profs[profId]
    if not p or p.count == 0 or p.have == p.hash then return end
    Comm.Send(Comm.Pack("Q", key, profId), "Q" .. tag)
  end)
end

Comm.Handle("P", function(key, _, f)
  local m = ns.Member(key, true)
  if not m then return end
  local classFile = (f[3] or ""):match("^%u+$")
  m.class = classFile and #classFile <= 20 and classFile or m.class
  m.level = math.max(0, math.min(999, tonumber(f[4]) or 0))
  m.roles = ns.CleanRoles(f[5])
  m.ver = (f[6] or ""):sub(1, 12)
  ns.Signal("MEMBERS")
end)

Comm.Handle("F", function(key, _, f)
  local m = ns.Member(key, true)
  local seq, total = tonumber(f[2]), tonumber(f[3])
  if not m or not seq or not total or seq < 1 or seq > total or total > 10 then return end
  if seq == 1 then profSets[key] = {} end
  local set = profSets[key]
  if not set then return end

  for entry in (f[4] or ""):gmatch("[^;]+") do
    local id, skill, max, count, hash, name = entry:match("^(%d+),(%d+),(%d+),(%d+),(%d+),(.*)$")
    id = tonumber(id)
    if id and name ~= "" then
      local p = m.profs[id]
      if type(p) ~= "table" then
        p = {}
        m.profs[id] = p
      end
      p.name = name:sub(1, 40)
      p.skill = tonumber(skill) or 0
      p.max = tonumber(max) or 0
      p.count = math.min(tonumber(count) or 0, MAX_RECIPES)
      p.hash = tonumber(hash) or 0
      set[id] = true
      if p.count == 0 then
        p.recipes, p.have = nil, nil
      elseif p.have ~= p.hash then
        requestRecipes(key, id)
      end
    end
  end

  if seq == total then
    for id in pairs(m.profs) do
      if not set[id] then m.profs[id] = nil end
    end
    profSets[key] = nil
  end
  ns.Signal("MEMBERS")
end)

Comm.Handle("K", function(key, _, f)
  local m = ns.Member(key, true)
  local profId, hash = tonumber(f[2]), tonumber(f[3])
  local seq, total = tonumber(f[4]), tonumber(f[5])
  if not m or not profId or not hash or not seq or not total then return end
  if seq < 1 or seq > total or total > MAX_PARTS then return end

  recipeParts[key] = recipeParts[key] or {}
  local buffer = recipeParts[key][profId]
  if not buffer or buffer.hash ~= hash or buffer.total ~= total then
    buffer = { hash = hash, total = total, parts = {}, got = 0 }
    recipeParts[key][profId] = buffer
  end
  if not buffer.parts[seq] then
    buffer.parts[seq] = f[6] or ""
    buffer.got = buffer.got + 1
  end
  if buffer.got < total then return end

  local ids = {}
  for i = 1, total do
    for text in buffer.parts[i]:gmatch("[^,]+") do
      local id = tonumber(text, 36)
      if id and #ids < MAX_RECIPES then ids[#ids + 1] = id end
    end
  end
  recipeParts[key][profId] = nil

  local p = m.profs[profId]
  if type(p) ~= "table" then
    p = { name = "?", skill = 0, max = 0, count = #ids, hash = hash }
    m.profs[profId] = p
  end
  p.recipes = ids
  p.have = hash
  ns.Signal("MEMBERS")
end)

Comm.Handle("Q", function(_, _, f)
  if f[2] ~= ns.playerKey then return end
  local profId = tonumber(f[3])
  if profId then sendRecipes(profId) end
end)

Comm.Handle("H", function()
  -- Many members answer a login at once, so wait a random moment and answer only once.
  ns.Debounce("hello-reply", 2 + math.random() * 6, function()
    Profile.Broadcast(true)
    ns.Signal("HELLO_REPLY")
  end)
end)

-- Start-up ---------------------------------------------------------------------------

ns.Listen("COMM_READY", function()
  Profile.UpdateSelf()
  Comm.Send(Comm.Pack("H", ns.PROTO), "H")
  Profile.Broadcast(true)

  local function changed()
    ns.Debounce("profile-changed", 10, function() Profile.Broadcast(false) end)
  end
  ns.OnEvent("PLAYER_LEVEL_UP", changed)
  ns.OnEvent("SKILL_LINES_CHANGED", changed)
  ns.OnEvent("TRADE_SKILL_SHOW", scanSoon)
  ns.OnEvent("TRADE_SKILL_LIST_UPDATE", scanSoon)
  ns.OnEvent("TRADE_SKILL_DATA_SOURCE_CHANGED", scanSoon)
  ns.OnEvent("NEW_RECIPE_LEARNED", scanSoon)

  -- The profession events are not all confirmed on Forever, so also look every few seconds.
  C_Timer.NewTicker(4, function()
    if ProfessionsFrame and ProfessionsFrame:IsShown() then scanSoon() end
  end)
end)
