-- Query parsing, filtering, scoring. Pure Lua 5.1, no WoW API, so it can be unit tested.
local _, ns = ...

local lower, find, gsub, match = string.lower, string.find, string.gsub, string.match
local RANGED = { RANGED = true, RANGEDRIGHT = true, THROWN = true }

local function trim(s) return (gsub(s, "^%s*(.-)%s*$", "%1")) end

local function resolveStat(word)
  word = lower(word)
  if ns.STAT_ALIASES[word] then return ns.STAT_ALIASES[word] end
  if ns.StatLabels and ns.StatLabels[word] then return word end
  for _, key in pairs(ns.STAT_ALIASES) do
    if key == word then return key end
  end
  return nil
end

local function qualityFromWord(word)
  word = lower(word)
  local n = tonumber(word)
  if n then return n end
  for q, name in pairs(ns.QUALITY_NAMES) do
    if name == word then return q end
  end
end

local CMP = {
  [">="] = function(a, b) return a >= b end, ["<="] = function(a, b) return a <= b end,
  [">"] = function(a, b) return a > b end, ["<"] = function(a, b) return a < b end,
  ["="] = function(a, b) return a == b end,
}

--- Parse a search string into a query table.
-- Supported: free words (name), +stat, stat>=N, lvl<=N, ilvl>=N, q>=rare, q:epic,
-- slot:head, type:cloth, class:mage, fx:word, sort:stat.
function ns.ParseQuery(text)
  local q = { words = {}, stats = {}, fx = {}, nums = {}, errors = {} }
  for token in string.gmatch(lower(text or ""), "%S+") do
    local key, op, val = match(token, "^([%w_]+)([<>=]=?)(.+)$")
    local pkey, pval = match(token, "^([%w_]+):(.+)$")
    if key then
      local num = tonumber(val)
      if key == "q" or key == "quality" then num = qualityFromWord(val) end
      local field = (key == "lvl" or key == "req" or key == "level") and "rl"
        or (key == "ilvl" and "il") or ((key == "q" or key == "quality") and "q") or nil
      if not num then
        table.insert(q.errors, token)
      elseif field then
        table.insert(q.nums, { field = field, cmp = CMP[op], value = num })
      else
        local stat = resolveStat(key)
        if stat then
          table.insert(q.stats, { key = stat, cmp = CMP[op], value = num })
        else
          table.insert(q.errors, token)
        end
      end
    elseif pkey then
      if pkey == "slot" then
        q.slots = ns.SLOT_ALIASES[pval]
        if not q.slots then table.insert(q.errors, token) end
      elseif pkey == "q" or pkey == "quality" then
        local n = qualityFromWord(pval)
        if n then table.insert(q.nums, { field = "q", cmp = CMP["="], value = n }) else table.insert(q.errors, token) end
      elseif pkey == "type" then
        q.itemType = pval
      elseif pkey == "class" then
        q.class = ns.CLASS_ALIASES[pval]
        if not q.class then table.insert(q.errors, token) end
      elseif pkey == "fx" then
        table.insert(q.fx, pval)
      elseif pkey == "sort" then
        q.sort = resolveStat(pval) or ((pval == "ilvl" or pval == "lvl") and pval) or nil
        if not q.sort then table.insert(q.errors, token) end
      else
        table.insert(q.words, token)
      end
    elseif match(token, "^%+") then
      local stat = resolveStat(token:sub(2))
      if stat then
        table.insert(q.stats, { key = stat, cmp = CMP[">"], value = 0 })
      else
        table.insert(q.errors, token)
      end
    else
      table.insert(q.words, token)
    end
  end
  if not q.sort and q.stats[1] then q.sort = q.stats[1].key end
  return q
end

function ns.ItemTypeName(item)
  if item.c == 2 then return ns.WEAPON_TYPES[item.sc] or "misc" end
  return ns.ARMOR_TYPES[item.sc] or "misc"
end

--- Can a class at a level equip this item? classId/level may be nil (= ignore).
function ns.CanUse(item, classId, level)
  if level and (item.rl or 0) > level then return false end
  if not classId then return true end
  if item.cl then
    local ok = false
    for _, c in ipairs(item.cl) do if c == classId then ok = true break end end
    if not ok then return false end
  end
  local cls = ns.Classes[classId]
  if not cls then return true end
  local t = ns.ItemTypeName(item)
  if item.c == 4 then
    if t == "misc" or item.sl == "CLOAK" then return true end
    local minLevel = cls.armor[t]
    return minLevel ~= nil and (not level or level >= minLevel)
  end
  if item.c == 2 then
    if item.sl == "WEAPONOFFHAND" and not cls.dualWield then return false end
    if t == "misc" then return true end
    return cls.weapons[t] == true
  end
  return true
end

local function lowerName(item)
  local ln = item._ln
  if not ln then ln = lower(item.n or ""); item._ln = ln end
  return ln
end

--- Stat value as a player thinks of it: "shadow damage" also counts
-- generic spell damage, "healing" also counts spell power.
function ns.StatValue(item, key)
  local s = item.s
  if not s then return 0 end
  local v = s[key] or 0
  if match(key, "^spell_damage_") then
    v = v + (s.spell_damage or 0) + (s.spell_power or 0)
  elseif key == "spell_damage" or key == "healing" then
    v = v + (s.spell_power or 0)
  end
  return v
end

local function matches(item, q)
  local name = lowerName(item)
  for _, w in ipairs(q.words) do
    if not find(name, w, 1, true) then return false end
  end
  if q.slots and not q.slots[item.sl] then return false end
  if q.itemType and ns.ItemTypeName(item) ~= q.itemType then return false end
  for _, n in ipairs(q.nums) do
    if not n.cmp(item[n.field] or 0, n.value) then return false end
  end
  for _, f in ipairs(q.stats) do
    if not f.cmp(ns.StatValue(item, f.key), f.value) then return false end
  end
  if #q.fx > 0 then
    local text = lower(table.concat(item.fx or {}, " "))
    for _, w in ipairs(q.fx) do
      if not find(text, w, 1, true) then return false end
    end
  end
  return true
end

--- Search all items. opts: { classId, level, limit }
function ns.Search(text, opts)
  opts = opts or {}
  local q = ns.ParseQuery(text)
  local classId = q.class or opts.classId
  local out = {}
  for id, item in pairs(ns.Items or {}) do
    if matches(item, q) and ns.CanUse(item, classId, opts.level) then
      out[#out + 1] = { id = id, item = item }
    end
  end
  local sortKey = q.sort
  table.sort(out, function(a, b)
    local va, vb
    if sortKey == "ilvl" or not sortKey then va, vb = a.item.il or 0, b.item.il or 0
    elseif sortKey == "lvl" then va, vb = a.item.rl or 0, b.item.rl or 0
    else va, vb = ns.StatValue(a.item, sortKey), ns.StatValue(b.item, sortKey) end
    if va ~= vb then return va > vb end
    if (a.item.q or 0) ~= (b.item.q or 0) then return (a.item.q or 0) > (b.item.q or 0) end
    return (a.item.n or "") < (b.item.n or "")
  end)
  if opts.limit and #out > opts.limit then
    for i = #out, opts.limit + 1, -1 do out[i] = nil end
  end
  return out, q
end

--- Weighted score of an item for a stat-weight table.
function ns.Score(item, weights)
  local total = 0
  for key, value in pairs(item.s or {}) do
    local w = weights[key]
    if key == "dps" and RANGED[item.sl] then w = weights.ranged_dps end
    if w then total = total + w * value end
  end
  return total
end

--- Best items per equipment group. Returns { {group=, items={ {id,item,score}, ... }}, ... }
function ns.BestGear(classId, specIndex, level, perSlot)
  local spec = ns.Specs[classId] and ns.Specs[classId][specIndex]
  if not spec then return {} end
  perSlot = perSlot or 3
  local groups = {}
  for id, item in pairs(ns.Items or {}) do
    local group = ns.SLOT_GROUP[item.sl]
    if group and ns.CanUse(item, classId, level) then
      local score = ns.Score(item, spec.w)
      if score > 0 then
        groups[group] = groups[group] or {}
        table.insert(groups[group], { id = id, item = item, score = score })
      end
    end
  end
  local result = {}
  for _, group in ipairs(ns.SLOT_ORDER) do
    local list = groups[group]
    if list then
      table.sort(list, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.id < b.id
      end)
      for i = #list, perSlot + 1, -1 do list[i] = nil end
      table.insert(result, { group = group, items = list })
    end
  end
  return result
end

ns.trim = trim
