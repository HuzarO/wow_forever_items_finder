-- Extension points for other modules (item sources, tracking, ...). Pure Lua, no WoW API.
-- The UI reads these lists every time it draws, so registering late is fine.
--
--   ns.UI.AddRowButton{ key=, icon=, tooltip= string|function(id,item), onClick=function(id,item,mouseButton),
--                       isShown=function(id,item) (optional), isActive=function(id,item) (optional, lights the icon) }
--       Small icon button at the right edge of each result row.
--   ns.UI.AddMenuAction{ key=, text= string|function(id,item), onClick=function(id,item), isShown=optional }
--       Entry in the right-click menu of a result row (and the detail panel's action bar).
--   ns.UI.AddDetailSection{ key=, title=, order=number, create=function(parent) return frame end,
--                           update=function(frame,id,item) return heightInPixels (0 hides it) end }
--       Section in the item detail panel.
--   ns.UI.Refresh()  redraws visible rows and the detail panel.
local _, ns = ...

local UI = ns.UI or {}
ns.UI = UI
UI.rowButtons = UI.rowButtons or {}
UI.menuActions = UI.menuActions or {}
UI.detailSections = UI.detailSections or {}

local function upsert(list, def)
  assert(type(def) == "table" and def.key, "ForeverItemsFinder: hook needs a key")
  for i, d in ipairs(list) do
    if d.key == def.key then list[i] = def; return def end
  end
  list[#list + 1] = def
  return def
end

function UI.AddRowButton(def) return upsert(UI.rowButtons, def) end
function UI.AddMenuAction(def) return upsert(UI.menuActions, def) end
function UI.AddDetailSection(def)
  upsert(UI.detailSections, def)
  table.sort(UI.detailSections, function(a, b) return (a.order or 100) < (b.order or 100) end)
  return def
end

--- Replaced by the real UI once it is built; safe to call before.
UI.refreshers = UI.refreshers or {}
function UI.Refresh()
  for _, fn in ipairs(UI.refreshers) do fn() end
end

--- Visible hooks for an item, in registration order.
function UI.VisibleHooks(list, id, item)
  local out = {}
  for _, d in ipairs(list) do
    local show = true
    if d.isShown then
      local ok, res = pcall(d.isShown, id, item)
      show = ok and res and true or false
    end
    if show then out[#out + 1] = d end
  end
  return out
end
