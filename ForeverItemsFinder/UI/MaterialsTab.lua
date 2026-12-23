-- Materials tab: every crafting reagent used by a recipe, by category, with where to get it
-- (herb and ore nodes, skinning, fishing, vendors, crafting, mob drops) on the map, and the
-- recipes it is used in.
local _, ns = ...
local W = ns.W

local M = {}
ns.MaterialsTab = M

local function RDB() return ns.RecipeDB end
local function RT() return ns.RecipesTab end
local function F()
  local S = RDB().Store()
  S.mats = S.mats or {}
  return S.mats
end

local TAGS = { "herb", "ore", "skin", "fish", "vendor", "craft", "drop", "quest" }

local function name(id) return ns.SourceItemName and ns.SourceItemName(id) or ("item " .. id) end

local function renderRow(row, id)
  row.icon:SetTexture(RT().ItemIcon(id))
  row.name:SetText("|cff" .. RT().QualityColor(id) .. name(id) .. "|r")
  local m = RDB().Material(id)
  row.skill:SetText("|cffaaaaaa" .. (m and #m.uses or 0) .. "|r")
  row.learn:SetText(RDB().MaterialSummary(id, 2))
  return true
end

local function tooltip(owner, id)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if GameTooltip.SetItemByID then GameTooltip:SetItemByID(id) else GameTooltip:AddLine(name(id)) end
  GameTooltip:Show()
end

function M.ShowDetail()
  local d = M.detail
  if not d then return end
  local id = M.selected
  if not id then return RT().RenderDetail(d, nil) end
  local title = name(id)
  d.onMap = function() RT().ShowOnMap(title, ns.GetSources(id), true) end
  d.mapTip = "Where to get it"
  d.onTrack = function()
    if ns.Tracker then ns.Tracker.Toggle(id); M.ShowDetail() end
  end
  d.trackTip = "Track this material"
  d.linkItem = id
  d.onIconEnter = function(self) tooltip(self, id) end
  d.track:SetEnabled(ns.Tracker ~= nil)
  d.track:SetText((ns.IsTracked and ns.IsTracked(id)) and "Untrack" or "Track")
  d.link:SetEnabled(true)

  local have = 0
  if C_Item and C_Item.GetItemCount then have = C_Item.GetItemCount(id, true) or 0
  elseif GetItemCount then have = GetItemCount(id, true) or 0 end
  local used = RDB().UsedIn(id)
  local sub = RDB().MaterialCategory(id) .. "   used in " .. #used .. " recipes   you have " .. have

  local lines = { { header = "Where to get it" } }
  local src = ns.GetSources(id)
  for _, s in ipairs(src) do lines[#lines + 1] = RT().SourceLine(s, title) end
  if #src == 0 then
    lines[#lines + 1] = { text = "|cff999999Not in the database yet (new on Forever?). Gearscout remembers it when you loot or buy it.|r" }
  end
  lines[#lines + 1] = { header = "Used in (click to open the recipe)" }
  for i, key in ipairs(used) do
    if i > 15 then
      lines[#lines + 1] = { text = string.format("|cffaaaaaa... and %d more|r", #used - 15) }
      break
    end
    local r = RDB().Get(key)
    local count
    for j = 1, #(r.r or {}), 2 do if r.r[j] == id then count = r.r[j + 1] end end
    local need = RDB().SkillOf(key)
    lines[#lines + 1] = {
      text = string.format("%s  |cffaaaaaa%s%s, needs %d|r", r.n, RDB().ProfName(r.p), need and (" " .. need) or "", count or 1),
      icon = r.c and RT().ItemIcon(r.c) or RDB().PROF_ICONS[r.p],
      onClick = function()
        if IsShiftKeyDown() and RT().LinkRecipe(key) then return end
        RT().Open(key)
      end }
  end
  RT().RenderDetail(d, { icon = RT().ItemIcon(id), name = "|cff" .. RT().QualityColor(id) .. title .. "|r",
    sub = sub, lines = lines, title = title })
end

function M.Select(id)
  M.selected = id
  if M.list then M.list:Refresh() end
  M.ShowDetail()
end

function M.Run()
  if not M.panel then return end
  local f = F()
  for _, dd in ipairs({ M.profDrop, M.catDrop, M.tagDrop }) do dd:Refresh() end
  local ids = RDB().FilterMaterials({ text = f.text, cat = f.cat, prof = f.prof, tag = f.tag })
  M.list:SetKeys(ids)
  M.count:SetText(string.format("%d materials", #ids))
  local still = false
  for _, k in ipairs(ids) do if k == M.selected then still = true break end end
  if not still then M.selected = ids[1] end
  M.ShowDetail()
  M.list:Refresh()
end

--- Show one material (from a recipe's reagent list or /fif mats <name>).
function M.Open(id)
  local f = F()
  f.text, f.cat, f.prof, f.tag = "", nil, nil, nil
  if M.box then M.box:SetText("") end
  if ns.ShowTab then ns.ShowTab("materials") end
  M.Run()
  M.selected = id
  for i, k in ipairs(M.list and M.list.keys or {}) do
    if k == id then M.list.offset = math.max(0, i - 3); break end
  end
  if M.list then M.list:Refresh() end
  M.ShowDetail()
end

function M.Search(text)
  local f = F()
  f.text, f.cat, f.prof, f.tag = text or "", nil, nil, nil
  if M.box then M.box:SetText(f.text) end
  M.Run()
end

function M.Create(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints()
  M.panel = p
  local f = F()

  local ok, box = pcall(CreateFrame, "EditBox", "ForeverItemsFinderMaterialSearch", p, "SearchBoxTemplate")
  if not ok or not box then box = CreateFrame("EditBox", nil, p, "InputBoxTemplate") end
  box:SetHeight(22)
  box:SetWidth(190)
  box:SetPoint("TOPLEFT", 18, -32)
  box:SetAutoFocus(false)
  local instr = rawget(box, "Instructions")
  if type(instr) == "table" then instr:SetText("Material name") end
  box:SetText(f.text or "")
  box:HookScript("OnTextChanged", function(self, user)
    if user or (self:GetText() or "") == "" then
      local t = self:GetText() or ""
      if t ~= (F().text or "") then F().text = t; M.Run() end
    end
  end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box:HookScript("OnEscapePressed", function(self) self:ClearFocus() end)
  M.box = box

  M.catDrop = W.Dropdown(p, 160, {
    options = function()
      local out = {}
      for _, c in ipairs(RDB().MaterialCategories(F().prof)) do
        out[#out + 1] = { text = c.name .. "  |cff999999" .. c.count .. "|r", value = c.name }
      end
      return out
    end,
    get = function() return F().cat end,
    set = function(v) F().cat = v; M.Run() end,
    any = "All categories", menuWidth = 200,
  })
  M.catDrop:SetPoint("LEFT", box, "RIGHT", 10, 0)

  M.profDrop = W.Dropdown(p, 160, {
    options = function()
      local out = {}
      for _, pid in ipairs(RDB().PROF_ORDER) do
        out[#out + 1] = { text = RDB().ProfName(pid), value = pid, icon = RDB().PROF_ICONS[pid] }
      end
      return out
    end,
    get = function() return F().prof end,
    set = function(v) F().prof = v; F().cat = nil; M.Run() end,
    any = "Used by any profession", menuWidth = 200,
  })
  M.profDrop:SetPoint("LEFT", M.catDrop, "RIGHT", 6, 0)

  M.tagDrop = W.Dropdown(p, 140, {
    options = function()
      local out = {}
      for _, t in ipairs(TAGS) do
        out[#out + 1] = { text = RDB().MAT_TAG_TEXT[t], value = t, color = RDB().MAT_TAG_COLOR[t] }
      end
      return out
    end,
    get = function() return F().tag end,
    set = function(v) F().tag = v; M.Run() end,
    any = "From anywhere",
  })
  M.tagDrop:SetPoint("LEFT", M.profDrop, "RIGHT", 6, 0)
  W.Tooltip(M.tagDrop, "How you get it", { "Gathered with Herbalism or Mining, skinned, fished, bought from a vendor,",
    "crafted, dropped by mobs or given by a quest." })

  local hint = W.Text(p, "GameFontDisableSmall",
    "Reagents used by profession recipes. Click one to see where to gather, buy or farm it, Shift-click to link it.")
  hint:SetPoint("TOPLEFT", 20, -66)
  M.count = W.Text(p, "GameFontDisableSmall", "", "RIGHT")
  M.count:SetPoint("TOPRIGHT", -20, -66)

  M.list = RT().CreateList(p, {
    render = renderRow,
    onClick = function(id)
      if IsShiftKeyDown() then
        ns.ItemUI.LinkItem(id)
        return
      end
      M.Select(id)
    end,
    onEnter = function(row, id) tooltip(row, id) end,
    emptyText = function() return "No material matches these filters." end,
    selected = function() return M.selected end,
  })
  M.list:SetPoint("TOPLEFT", 10, -84)
  M.list:SetPoint("BOTTOMLEFT", 10, 30)
  M.list:SetPoint("RIGHT", p, "CENTER", 40, 0)

  M.detail = RT().CreateDetail(p)
  M.detail:SetPoint("TOPLEFT", M.list, "TOPRIGHT", 6, 0)
  M.detail:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -10, 30)
  M.detail.empty:SetText("Pick a material on the left.")

  p:SetScript("OnShow", function() M.Run() end)
  return p
end
