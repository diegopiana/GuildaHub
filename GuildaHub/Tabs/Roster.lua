-- Tabs/Roster.lua: every guild member with level, role and professions.

local _, ns = ...

local UI = ns.UI

local list, roleChecks, onlyOnline, filterButton, summary
local roleFilter = nil   -- nil = everyone, or "T" / "H" / "D"

local FILTERS = {
  { text = "Todas as funções", value = "ALL" },
  { text = "Tank", value = "T" },
  { text = "Healer", value = "H" },
  { text = "DPS", value = "D" },
}

local function professionText(m)
  local parts = {}
  for _, p in pairs(m.profs or {}) do
    parts[#parts + 1] = (p.name or "?") .. " " .. (p.skill or 0)
  end
  table.sort(parts)
  return parts
end

local function refresh()
  if not list then return end
  roleChecks:SetTable(ns.char.roles)

  local members = ns.Members() or {}
  local people, seen = {}, {}

  local function add(key, fullName, level, class, zone, online, m)
    people[#people + 1] = {
      key = key, name = fullName, level = level, class = class, zone = zone, online = online, m = m,
    }
  end

  for _, r in ipairs(ns.Guild.roster) do
    seen[r.key] = true
    local m = members[r.key]
    add(r.key, r.name, r.level or (m and m.level), r.class or (m and m.class), r.zone, r.online, m)
  end
  -- Members heard over the addon channel that the roster has not listed (yet).
  for key, m in pairs(members) do
    if not seen[key] and m.ver and (time() - (tonumber(m.seen) or 0)) < 600 then
      add(key, m.name or key, m.level, m.class, nil, true, m)
    end
  end

  local onlineCount, addonCount = 0, 0
  local rows = {}
  table.sort(people, function(a, b)
    if a.online ~= b.online then return a.online end
    local aAddon = (a.m and a.m.ver ~= nil) and true or false
    local bAddon = (b.m and b.m.ver ~= nil) and true or false
    if aAddon ~= bAddon then return aAddon end
    return a.key < b.key
  end)

  for _, p in ipairs(people) do
    local m = p.m
    local hasAddon = (m and m.ver ~= nil) and true or false
    if p.online then onlineCount = onlineCount + 1 end
    if hasAddon then addonCount = addonCount + 1 end

    local roles = hasAddon and m.roles or ""
    local visible = (not onlyOnline:GetChecked() or p.online)
      and (not roleFilter or roles:find(roleFilter, 1, true))
    if visible then
      local profs = hasAddon and professionText(m) or {}
      local isSelf = p.key == ns.playerKey
      local name = ns.ClassColored(p.key, p.class)
      if not p.online then name = "|cff808080" .. p.key .. "|r" end

      local tip = { p.key }
      if hasAddon then
        tip[#tip + 1] = "Função: " .. (roles ~= "" and ns.RoleText(roles) or "não informada")
        for _, text in ipairs(profs) do tip[#tip + 1] = text end
        tip[#tip + 1] = "|cff808080GuildaHub " .. m.ver .. "|r"
      else
        tip[#tip + 1] = "|cff808080Sem o GuildaHub instalado.|r"
      end

      rows[#rows + 1] = {
        cells = {
          name,
          p.level and p.level > 0 and tostring(p.level) or "",
          hasAddon and (roles ~= "" and ns.RoleText(roles) or "|cff808080não informada|r") or "|cff606060sem addon|r",
          table.concat(profs, ", "),
          p.online and (p.zone or "") or "|cff808080offline|r",
        },
        tip = tip,
        whisper = (p.online and not isSelf) and p.name or nil,
        invite = (p.online and not isSelf) and p.name or nil,
      }
    end
  end

  summary:SetText(onlineCount .. " online, " .. addonCount .. " com o GuildaHub")
  list:SetData(rows, "Nenhum membro para mostrar com esses filtros.")
end

local function build(panel)
  local mine = UI.Label(panel, "Minha função:", "GameFontNormal")
  mine:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, -8)

  roleChecks = UI.RoleChecks(panel, function()
    ns.Profile.Broadcast(false)
    refresh()
  end)
  roleChecks:SetPoint("LEFT", mine, "RIGHT", 8, 0)

  filterButton = UI.Button(panel, FILTERS[1].text, 140, function(self)
    UI.Menu(self, "Mostrar", FILTERS, function(value)
      roleFilter = value ~= "ALL" and value or nil
      for _, f in ipairs(FILTERS) do
        if f.value == value then self:SetText(f.text) end
      end
      refresh()
    end)
  end)
  filterButton:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -2, -4)

  onlyOnline = UI.Check(panel, "Só online", refresh)
  onlyOnline:SetChecked(true)
  onlyOnline:SetPoint("RIGHT", filterButton, "LEFT", -(onlyOnline.total - 14), 0)

  summary = UI.Label(panel, "", "GameFontDisableSmall")
  summary:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 0)

  list = UI.List(panel, {
    { "Nome", 135 }, { "Nv", 26 }, { "Função", 110 }, { "Profissões", 185 }, { "Local", 95 },
  })
  list:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -36)
  list:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 16)
end

UI.AddTab("roster", "Membros", build, refresh, { "ROSTER", "MEMBERS" })
