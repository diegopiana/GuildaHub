-- UI.lua: the main window, its tabs, and the widgets the tabs share.
-- A tab registers itself with UI.AddTab; its frame is only built the first time it is shown.

local _, ns = ...

local UI = {}
ns.UI = UI

local WIDTH, HEIGHT = 780, 520
local ROW_HEIGHT = 22
local WHISPER_WIDTH, INVITE_WIDTH = 70, 64

local frame
local tabs = {}       -- array of { id, title, build, refresh, panel, button }
local activeTab

-- Shared widgets ---------------------------------------------------------------------

function UI.Label(parent, text, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
  fs:SetText(text or "")
  return fs
end

function UI.Button(parent, text, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(text)
  if onClick then b:SetScript("OnClick", onClick) end
  return b
end

--- A checkbox with a label to its right. `total` is the width it takes in a row.
function UI.Check(parent, text, onChange)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  local label = cb.Text or cb.text
  if not label then
    label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
  end
  label:SetText(text)
  cb.label = label
  cb.total = 24 + 4 + (label:GetStringWidth() or 40)
  cb:SetScript("OnClick", function(self)
    onChange(self:GetChecked() and true or false)
  end)
  return cb
end

--- Three checkboxes (Tank / Healer / DPS) bound to a roles table such as { T = true }.
-- Returns a frame with :SetTable(tbl) and .onChange.
function UI.RoleChecks(parent, onChange)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetHeight(24)
  holder.boxes = {}
  local x = 0
  for _, role in ipairs(ns.ROLE_ORDER) do
    local cb = UI.Check(holder, "|c" .. ns.ROLE_COLOR[role] .. ns.ROLE_NAME[role] .. "|r", function(checked)
      if holder.tbl then holder.tbl[role] = checked or nil end
      if onChange then onChange() end
    end)
    cb:SetPoint("LEFT", holder, "LEFT", x, 0)
    x = x + cb.total + 10
    holder.boxes[role] = cb
  end
  holder:SetWidth(x)
  function holder:SetTable(tbl)
    self.tbl = tbl
    for role, cb in pairs(self.boxes) do cb:SetChecked(tbl[role] and true or false) end
  end
  return holder
end

--- A scrolling table. columns = { { title, width }, … }.
-- list:SetData(rows) where a row is { cells = { … }, tip = { lines }, whisper = name, invite = name }.
function UI.List(parent, columns)
  local list = CreateFrame("Frame", nil, parent)
  list.rows = {}

  local x = 4
  for _, col in ipairs(columns) do
    local head = UI.Label(list, col[1], "GameFontNormalSmall")
    head:SetPoint("TOPLEFT", list, "TOPLEFT", x, 0)
    col.x = x
    x = x + col[2] + 6
  end

  local scroll = CreateFrame("ScrollFrame", nil, list, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -16)
  scroll:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -26, 0)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(WIDTH - 54, 1)
  scroll:SetScrollChild(child)

  local empty = UI.Label(list, "", "GameFontDisable")
  empty:SetPoint("TOP", scroll, "TOP", 0, -40)
  empty:SetWidth(WIDTH - 140)
  list.empty = empty

  local function makeRow(index)
    local row = CreateFrame("Frame", nil, child)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
    row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
    row:EnableMouse(true)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, index % 2 == 0 and 0.05 or 0)

    row.cells = {}
    for i, col in ipairs(columns) do
      local fs = UI.Label(row, "", "GameFontHighlightSmall")
      fs:SetPoint("LEFT", row, "LEFT", col.x, 0)
      fs:SetWidth(col[2])
      fs:SetJustifyH("LEFT")
      fs:SetWordWrap(false)
      row.cells[i] = fs
    end

    row.invite = UI.Button(row, "Convidar", INVITE_WIDTH, function() ns.Invite(row.data and row.data.invite) end)
    row.invite:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.whisper = UI.Button(row, "Sussurrar", WHISPER_WIDTH, function() ns.Whisper(row.data and row.data.whisper) end)
    row.whisper:SetPoint("RIGHT", row.invite, "LEFT", -4, 0)
    row.invite:SetHeight(ROW_HEIGHT - 2)
    row.whisper:SetHeight(ROW_HEIGHT - 2)

    row:SetScript("OnEnter", function(self)
      local tip = self.data and self.data.tip
      if not tip or #tip == 0 then return end
      GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
      GameTooltip:SetText(tip[1])
      for i = 2, #tip do GameTooltip:AddLine(tip[i], 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
  end

  function list:SetData(data, emptyText)
    for i, item in ipairs(data) do
      local row = self.rows[i]
      if not row then
        row = makeRow(i)
        self.rows[i] = row
      end
      row.data = item
      for c = 1, #columns do row.cells[c]:SetText(item.cells[c] or "") end
      row.whisper:SetShown(item.whisper ~= nil)
      row.invite:SetShown(item.invite ~= nil)
      row:Show()
    end
    for i = #data + 1, #self.rows do self.rows[i]:Hide() end
    child:SetHeight(math.max(1, #data * ROW_HEIGHT))
    self.empty:SetText(#data == 0 and (emptyText or "") or "")
  end

  return list
end

--- Show a simple pop-up menu of { text, value } options next to `owner`.
function UI.Menu(owner, title, options, onPick)
  if MenuUtil and type(MenuUtil.CreateContextMenu) == "function" then
    MenuUtil.CreateContextMenu(owner, function(_, root)
      if root.SetScrollMode then root:SetScrollMode(400) end
      root:CreateTitle(title)
      for _, option in ipairs(options) do
        root:CreateButton(option.text, function() onPick(option.value) end)
      end
    end)
    return
  end
  -- No menu system on this client: step to the next option on each click.
  local current = owner.menuIndex or 0
  current = current % #options + 1
  owner.menuIndex = current
  onPick(options[current].value)
end

-- Main window ------------------------------------------------------------------------

local function selectTab(id)
  for _, tab in ipairs(tabs) do
    local selected = tab.id == id
    if selected and not tab.panel then
      tab.panel = CreateFrame("Frame", nil, frame)
      tab.panel:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -62)
      tab.panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 12)
      tab.build(tab.panel)
    end
    if tab.panel then tab.panel:SetShown(selected) end
    tab.button:SetEnabled(not selected)
    if selected then activeTab = tab end
  end
  if activeTab then activeTab.refresh() end
end

local function build()
  frame = CreateFrame("Frame", "GuildaHubFrame", UIParent, "BasicFrameTemplateWithInset")
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:Hide()
  tinsert(UISpecialFrames, "GuildaHubFrame")

  local title = frame.TitleText or (frame.TitleContainer and frame.TitleContainer.TitleText)
  if not title then
    title = UI.Label(frame, "", "GameFontNormal")
    title:SetPoint("TOP", frame, "TOP", 0, -6)
  end
  frame.title = title

  local x = 14
  for _, tab in ipairs(tabs) do
    tab.button = UI.Button(frame, tab.title, 130, function() selectTab(tab.id) end)
    tab.button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -32)
    x = x + 134
  end

  frame:SetScript("OnShow", function()
    title:SetText("GuildaHub" .. (ns.guildName and (" - " .. ns.guildName) or ""))
    ns.Guild.Request()
    selectTab(activeTab and activeTab.id or tabs[1].id)
  end)

  -- Keep the roster fresh while the window is open.
  local since = 0
  frame:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since < 15 then return end
    since = 0
    ns.Guild.Request()
  end)
end

function UI.AddTab(id, title, buildFn, refreshFn, signals)
  local tab = { id = id, title = title, build = buildFn, refresh = refreshFn }
  tabs[#tabs + 1] = tab
  for _, signal in ipairs(signals or {}) do
    ns.Listen(signal, function()
      if frame and frame:IsShown() and activeTab == tab then
        ns.Debounce("refresh-" .. id, 0.3, function()
          if frame:IsShown() and activeTab == tab then tab.refresh() end
        end)
      end
    end)
  end
end

function UI.Toggle()
  if not ns.db then return end
  if not frame then build() end
  if not ns.guildName then
    ns.Print("você precisa estar em uma guilda para usar o GuildaHub (ou aguarde alguns segundos após entrar no jogo).")
    return
  end
  frame:SetShown(not frame:IsShown())
end
