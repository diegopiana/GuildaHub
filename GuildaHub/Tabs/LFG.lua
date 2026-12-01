-- Tabs/LFG.lua: announce that you want a group (or need players) and see who else does.

local _, ns = ...

local UI = ns.UI
local LFG = ns.LFG

local list, dungeonButton, modePlayer, modeGroup, rolesLabel, roleChecks, goButton, filterButton, status
local dungeon = "ANY"
local mode = "P"
local roleFilter = nil

local FILTERS = {
  { text = "Todas as funções", value = "ALL" },
  { text = "Tank", value = "T" },
  { text = "Healer", value = "H" },
  { text = "DPS", value = "D" },
}

local function rolesTable()
  return mode == "G" and ns.char.need or ns.char.roles
end

local function refresh()
  if not list then return end

  local mine = LFG.mine
  if mine then
    dungeon, mode = mine.dungeon, mine.mode
  end
  dungeonButton:SetText(ns.DungeonName(dungeon))
  modePlayer:SetChecked(mode == "P")
  modeGroup:SetChecked(mode == "G")
  rolesLabel:SetText(mode == "G" and "O grupo precisa de:" or "Eu jogo de:")
  roleChecks:SetTable(rolesTable())
  goButton:SetText(mine and "Parar anúncio" or "Anunciar")
  status:SetText(mine and ("|cff40d040Anunciando para a guilda:|r " .. ns.DungeonName(mine.dungeon)
    .. " - " .. LFG.Describe(mine)) or "Você não está anunciando.")

  local rows = {}
  for _, e in ipairs(LFG.List(roleFilter)) do
    local isSelf = e.key == ns.playerKey
    rows[#rows + 1] = {
      cells = {
        ns.ClassColored(e.key, e.class),
        e.level > 0 and tostring(e.level) or "",
        e.mode == "G" and "|cffffd100Montando grupo|r" or "Procura grupo",
        LFG.Describe(e),
        ns.DungeonName(e.dungeon),
      },
      tip = { e.key, ns.DungeonName(e.dungeon), LFG.Describe(e) },
      whisper = (not isSelf) and e.name or nil,
      invite = (not isSelf) and e.name or nil,
    }
  end
  list:SetData(rows, "Ninguém da guilda está procurando grupo agora.\nSeja o primeiro: escolha a masmorra e clique em Anunciar.")
end

--- Re-send my announcement when I change something while it is active.
local function updateIfActive()
  if LFG.mine then
    local ok, reason = LFG.Start(mode, dungeon, ns.RolesToString(rolesTable()))
    if not ok then
      LFG.Stop(true)
      ns.Print(reason)
    end
  end
  refresh()
end

local function build(panel)
  local options = {}
  for _, d in ipairs(ns.DUNGEONS) do options[#options + 1] = { text = d.name, value = d.key } end

  local where = UI.Label(panel, "Atividade:", "GameFontNormal")
  where:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, -8)

  dungeonButton = UI.Button(panel, "", 220, function(self)
    UI.Menu(self, "Atividade", options, function(value)
      dungeon = value
      updateIfActive()
    end)
  end)
  dungeonButton:SetPoint("LEFT", where, "RIGHT", 8, 0)

  modePlayer = UI.Check(panel, "Procuro grupo", function()
    mode = "P"
    updateIfActive()
  end)
  modePlayer:SetPoint("LEFT", dungeonButton, "RIGHT", 16, 0)

  modeGroup = UI.Check(panel, "Estou montando grupo", function()
    mode = "G"
    updateIfActive()
  end)
  modeGroup:SetPoint("LEFT", modePlayer, "LEFT", modePlayer.total + 12, 0)

  rolesLabel = UI.Label(panel, "", "GameFontNormal")
  rolesLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, -40)
  rolesLabel:SetWidth(140)
  rolesLabel:SetJustifyH("LEFT")

  roleChecks = UI.RoleChecks(panel, function()
    if mode == "P" then ns.Profile.Broadcast(false) end
    updateIfActive()
  end)
  roleChecks:SetPoint("LEFT", rolesLabel, "RIGHT", 8, 0)

  goButton = UI.Button(panel, "Anunciar", 130, function()
    if LFG.mine then
      LFG.Stop(true)
    else
      local ok, reason = LFG.Start(mode, dungeon, ns.RolesToString(rolesTable()))
      if not ok then ns.Print(reason) end
    end
    refresh()
  end)
  goButton:SetPoint("LEFT", roleChecks, "RIGHT", 16, 0)

  filterButton = UI.Button(panel, FILTERS[1].text, 140, function(self)
    UI.Menu(self, "Mostrar", FILTERS, function(value)
      roleFilter = value ~= "ALL" and value or nil
      for _, f in ipairs(FILTERS) do
        if f.value == value then self:SetText(f.text) end
      end
      refresh()
    end)
  end)
  filterButton:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -2, -36)

  status = UI.Label(panel, "", "GameFontHighlightSmall")
  status:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 0)

  list = UI.List(panel, {
    { "Jogador", 115 }, { "Nv", 26 }, { "Tipo", 90 }, { "Funções", 175 }, { "Atividade", 145 },
  })
  list:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -70)
  list:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 16)
end

UI.AddTab("lfg", "Procurar Grupo", build, refresh, { "LFG" })
