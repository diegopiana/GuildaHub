-- Tabs/Professions.lua: who has which profession, and who can craft a given recipe.

local _, ns = ...

local UI = ns.UI

local list, search, hint
local MAX_ROWS = 300

local function matches(text, query)
  return text and text:lower():find(query, 1, true) ~= nil
end

local function refresh()
  if not list then return end
  local query = (search:GetText() or ""):lower():match("^%s*(.-)%s*$")
  local members = ns.Members() or {}
  local found = {}

  for key, m in pairs(members) do
    if type(m) == "table" and m.ver then
      local online = ns.Guild.IsOnline(key)
      for _, p in pairs(m.profs or {}) do
        local profName = p.name or "?"
        if query == "" or matches(profName, query) then
          found[#found + 1] = {
            what = profName, sortKey = profName, key = key, m = m, p = p, online = online,
          }
        end
        -- Recipe search needs at least two letters, so one keystroke does not list everything.
        if #query >= 2 and type(p.recipes) == "table" then
          for _, recipeID in ipairs(p.recipes) do
            local recipeName = ns.Profile.RecipeName(recipeID)
            if recipeName and matches(recipeName, query) then
              found[#found + 1] = {
                what = recipeName, sortKey = recipeName, key = key, m = m, p = p, online = online, recipe = true,
              }
            end
          end
        end
      end
    end
  end

  table.sort(found, function(a, b)
    if a.sortKey ~= b.sortKey then return a.sortKey < b.sortKey end
    if a.online ~= b.online then return a.online end
    if (a.p.skill or 0) ~= (b.p.skill or 0) then return (a.p.skill or 0) > (b.p.skill or 0) end
    return a.key < b.key
  end)

  local rows = {}
  for i = 1, math.min(#found, MAX_ROWS) do
    local f = found[i]
    local isSelf = f.key == ns.playerKey
    local recipes = type(f.p.recipes) == "table" and #f.p.recipes or 0
    rows[#rows + 1] = {
      cells = {
        f.recipe and ("|cffffd100" .. f.what .. "|r") or f.what,
        ns.ClassColored(f.key, f.m.class),
        (f.p.name or "?") .. " " .. (f.p.skill or 0) .. "/" .. (f.p.max or 0),
        recipes > 0 and (recipes .. " receitas") or "|cff808080não enviadas|r",
        f.online and "|cff40d040online|r" or "|cff808080offline|r",
      },
      tip = {
        f.key,
        (f.p.name or "?") .. " " .. (f.p.skill or 0) .. "/" .. (f.p.max or 0),
        recipes > 0 and (recipes .. " receitas conhecidas")
          or "Ainda não abriu a janela desta profissão com o addon instalado.",
      },
      whisper = (f.online and not isSelf) and ns.Guild.FullName(f.key) or nil,
    }
  end

  local emptyText = "Nenhuma profissão ou receita encontrada."
  if query == "" then emptyText = "Ninguém da guilda compartilhou profissões ainda." end
  list:SetData(rows, emptyText)

  if #found > MAX_ROWS then
    hint:SetText("Mostrando " .. MAX_ROWS .. " de " .. #found .. " resultados. Digite mais para refinar.")
  else
    hint:SetText("Abra a janela de cada profissão sua uma vez para compartilhar as receitas com a guilda.")
  end
end

local function build(panel)
  local label = UI.Label(panel, "Buscar profissão ou receita:", "GameFontNormal")
  label:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, -8)

  search = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
  search:SetSize(260, 22)
  search:SetAutoFocus(false)
  search:SetMaxLetters(40)
  search:SetPoint("LEFT", label, "RIGHT", 12, 0)
  search:SetScript("OnTextChanged", function()
    ns.Debounce("prof-search", 0.3, refresh)
  end)
  search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

  hint = UI.Label(panel, "", "GameFontDisableSmall")
  hint:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 4, 0)

  list = UI.List(panel, {
    { "Profissão / Receita", 180 }, { "Membro", 115 }, { "Nível", 120 }, { "Receitas", 80 }, { "Status", 50 },
  })
  list:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -36)
  list:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 16)
end

UI.AddTab("professions", "Profissões", build, refresh, { "ROSTER", "MEMBERS" })
