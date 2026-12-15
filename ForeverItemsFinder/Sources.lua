-- Where an item comes from: combines the generated Data/Sources.lua with what the
-- addon learned while you played (Learn.lua). Pure Lua (no WoW API), so it is testable.
local _, ns = ...

local RANKS = { [1] = "Elite", [2] = "Rare Elite", [3] = "Boss", [4] = "Rare" }
local PROF_FALLBACK = { [164] = "Blacksmithing", [165] = "Leatherworking", [197] = "Tailoring", [202] = "Engineering" }

local function fmtChance(c)
  if not c then return nil end
  if c >= 10 then return string.format("%d%%", math.floor(c + 0.5)) end
  if c >= 1 then return string.format("%.1f%%", c) end
  return string.format("%.2f%%", c)
end
ns.FormatChance = fmtChance

local function levels(l)
  if not l then return "" end
  if l[1] == l[2] or not l[2] then return "lvl " .. l[1] end
  return "lvl " .. l[1] .. "-" .. l[2]
end

local function itemName(id)
  local it = (ns.Items and ns.Items[id]) or (ns.OtherItems and ns.OtherItems[id])
  local n = it and it.n
  n = n or (ns.SourceItemNames and ns.SourceItemNames[id])
  if not n and ns.ItemNameLookup then n = ns.ItemNameLookup(id) end
  return n or ("item " .. id)
end
ns.SourceItemName = itemName

-- Location of a static creature/object record: world points or an instance.
local function staticLoc(rec)
  if rec and rec.u then return { ui = rec.u } end  -- measured on Forever: {uiMapID, x, y}
  if not rec or not rec.m then return nil end
  if rec.p and rec.p2 then  -- herb and ore nodes: points on both continents
    return { world = { m = rec.m, p = rec.p }, world2 = { m = rec.m2, p = rec.p2 } }
  end
  if rec.p then return { world = { m = rec.m, p = rec.p } } end
  return { instance = rec.m }
end

local function instanceName(m)
  local i = ns.Instances and ns.Instances[m]
  return i and i.n
end

local function learnedInstance(rec)
  local L = ForeverItemsFinderDB and ForeverItemsFinderDB.learned
  return rec and rec.inst and L and L.instances and L.instances[rec.inst]
end

local function learnedLoc(rec, static)
  if rec and rec.pts and #rec.pts > 0 then return { ui = rec.pts } end
  local inst = learnedInstance(rec)
  if inst and inst.entrance then return { ui = { inst.entrance } } end
  return staticLoc(static)
end

local function npcName(rec, id)
  local st = ns.SourceNpcs and ns.SourceNpcs[id]
  return (rec and rec.n) or (st and st.n) or ("NPC " .. id)
end

local function learnedDB()
  local db = ForeverItemsFinderDB
  return db and db.learned
end

-- Returns a list of sources for itemId. Each source:
--   kind  : "boss" | "drop" | "object" | "world" | "vendor" | "quest" | "craft" | "container"
--   text  : one line for lists ("Drop: Hogger (lvl 11 Elite)")
--   where : zone/instance name or nil (filled in at runtime for world points by MapPins)
--   chance: drop chance in % or nil
--   loc   : nil | {world={m=continent,p={x,y,...}}} | {instance=mapId} | {ui={{map,x,y},...}}
--   learned: true when recorded in game on Forever
--   detail: optional extra lines
function ns.GetSources(itemId, depth)
  local out = {}
  depth = depth or 0

  -- Learned on Forever first: these are certain.
  local L = learnedDB()
  local li = L and L.items and L.items[itemId]
  if li then
    for _, s in ipairs(li) do
      if s.k == "d" then
        local npc = L.npcs and L.npcs[s.id] or {}
        local loots = npc.loots or 0
        local chance = loots > 0 and math.min(100, 100 * (s.c or 0) / loots) or nil
        local inst = learnedInstance(npc)
        out[#out + 1] = { kind = "drop", learned = true, npc = s.id, chance = chance, seen = s.c,
          text = "Drop: " .. npcName(npc, s.id), where = inst and inst.n, bossName = string.lower(npcName(npc, s.id)),
          detail = { string.format("Seen %d time(s) in %d loot(s) of this NPC", s.c or 0, loots) },
          loc = learnedLoc(npc, ns.SourceNpcs and ns.SourceNpcs[s.id]) }
      elseif s.k == "e" then
        local enc = L.encounters and L.encounters[s.id] or {}
        local inst = enc.inst and L.instances and L.instances[enc.inst]
        local kills = enc.kills or 0
        out[#out + 1] = { kind = "boss", learned = true, encounter = s.id,
          chance = kills > 0 and math.min(100, 100 * (s.c or 0) / kills) or nil,
          text = "Boss: " .. (enc.n or ("encounter " .. s.id)) .. " (" .. ((inst and inst.n) or "?") ..
            ((inst and inst.raid) and ", raid" or "") .. ")",
          where = inst and inst.n, bossName = string.lower(enc.n or ""), learnedBoss = true,
          detail = { string.format("Dropped %d time(s) in %d kill(s) you were in (whole group's loot)", s.c or 0, kills) },
          loc = inst and inst.entrance and { ui = { inst.entrance } } or nil }
      elseif s.k == "o" then
        local obj = L.objects and L.objects[s.id] or {}
        out[#out + 1] = { kind = "object", learned = true, text = "Container: " .. (obj.n or ("object " .. s.id)),
          loc = learnedLoc(obj) }
      elseif s.k == "v" then
        local npc = L.npcs and L.npcs[s.id] or {}
        out[#out + 1] = { kind = "vendor", learned = true, npc = s.id,
          text = "Vendor: " .. npcName(npc, s.id) .. (s.cost and ("  " .. s.cost) or ""),
          loc = learnedLoc(npc, ns.SourceNpcs and ns.SourceNpcs[s.id]) }
      elseif s.k == "q" then
        local q = L.quests and L.quests[s.id] or {}
        out[#out + 1] = { kind = "quest", learned = true, quest = s.id,
          text = "Quest: " .. (q.n or ("quest " .. s.id)) .. (s.choice and " (choice)" or ""),
          loc = learnedLoc(q) }
      end
    end
  end

  -- NPCs already listed from what was learned in game
  local learnedNpc = {}
  for _, o in ipairs(out) do if o.npc then learnedNpc[o.kind .. o.npc] = o end end

  -- Bosses from the game's own Encounter Journal (Journal.lua). Matched to Classic-DB
  -- drops by boss name, so a vanilla boss is listed once, with its chance.
  local J = ForeverItemsFinderDB and ForeverItemsFinderDB.journal
  local jBoss = {}
  if J and J.items and J.items[itemId] then
    for _, encId in ipairs(J.items[itemId]) do
      local enc = J.encounters and J.encounters[encId]
      local inst = enc and J.instances and J.instances[enc.i]
      if enc then
        local entrance = J.entrances and J.entrances[enc.i]
        jBoss[string.lower(enc.n or "")] = { inst = inst, entrance = entrance }
        out[#out + 1] = { kind = "boss", journal = true, encounter = encId,
          text = "Boss: " .. (enc.n or "?") .. " (" .. ((inst and inst.n) or "?") .. ((inst and inst.raid) and ", raid" or "") .. ")",
          where = inst and inst.n, loc = entrance and { ui = { entrance } } or nil, bossName = string.lower(enc.n or "") }
      end
    end
  end

  local list = ns.Sources and ns.Sources[itemId]
  if list then
    for _, s in ipairs(list) do
      local k = s[1]
      local dup = (k == "d" and learnedNpc["drop" .. s[2]]) or (k == "v" and learnedNpc["vendor" .. s[2]])
      if dup then
        if k == "d" and s[3] then
          dup.detail = dup.detail or {}
          dup.detail[#dup.detail + 1] = "Database chance: " .. fmtChance(s[3])
        end
      elseif k == "d" then
        local npc = ns.SourceNpcs[s[2]] or {}
        local bits = {}
        if npc.l then bits[1] = levels(npc.l) end
        if npc.r and RANKS[npc.r] then bits[#bits + 1] = RANKS[npc.r] end
        out[#out + 1] = { kind = "drop", npc = s[2], chance = s[3],
          text = "Drop: " .. (npc.n or ("NPC " .. s[2])) .. (#bits > 0 and (" (" .. table.concat(bits, " ") .. ")") or ""),
          detail = s[4] and { string.format("Chance measured on WoW: Forever over %d looted corpses (Forever Drop Tables)", s[4]) } or nil,
          where = npc.m and instanceName(npc.m), loc = staticLoc(npc) }
      elseif k == "o" then
        local obj = ns.SourceObjects[s[2]] or {}
        local label = (obj.g == "herb" and "Herb: ") or (obj.g == "ore" and "Mining: ") or "Container: "
        out[#out + 1] = { kind = obj.g and "gather" or "object", chance = (not obj.g) and s[3] or nil,
          text = label .. (obj.n or ("object " .. s[2])),
          detail = obj.g and { obj.g == "herb" and "Gathered with Herbalism. Click Map to see where it grows."
            or "Mined with Mining. Click Map to see where the nodes are." } or nil,
          where = obj.m and instanceName(obj.m), loc = staticLoc(obj) }
      elseif k == "sk" then
        out[#out + 1] = { kind = "skin",
          text = string.format("Skinning: %d kinds of creature, lvl %d-%d", s[2], s[3], s[4]) }
      elseif k == "k" then
        local npc = ns.SourceNpcs[s[2]] or {}
        out[#out + 1] = { kind = "skin", npc = s[2], chance = s[3],
          text = "Skin: " .. (npc.n or ("NPC " .. s[2])) .. (npc.l and (" (" .. levels(npc.l) .. ")") or ""),
          where = npc.m and instanceName(npc.m), loc = staticLoc(npc) }
      elseif k == "f" then
        out[#out + 1] = { kind = "fishing", text = "Fishing: " .. (s[2] ~= "" and s[2] or "pools and open water") }
      elseif k == "w" then
        out[#out + 1] = { kind = "world",
          text = string.format("World drop: random mobs lvl %d-%d (%d kinds of creature)", s[3], s[4], s[2]) }
      elseif k == "v" then
        local npc = ns.SourceNpcs[s[2]] or {}
        out[#out + 1] = { kind = "vendor", npc = s[2],
          text = "Vendor: " .. (npc.n or ("NPC " .. s[2])) .. (npc.t and (" <" .. npc.t .. ">") or "")
            .. (s[3] == 1 and " (limited stock)" or ""),
          where = npc.m and instanceName(npc.m), loc = staticLoc(npc) }
      elseif k == "q" then
        local q = ns.SourceQuests[s[2]] or {}
        local giver = q.g and ns.SourceNpcs[q.g[1]]
        local gobj = (not giver) and q.go and ns.SourceObjects[q.go[1]]
        local bits = {}
        if q.l and q.l > 0 then bits[#bits + 1] = "lvl " .. q.l end
        if q.f == "A" then bits[#bits + 1] = "Alliance" elseif q.f == "H" then bits[#bits + 1] = "Horde" end
        if s[3] == 1 then bits[#bits + 1] = "reward choice" end
        local detail
        if giver then detail = { "Quest giver: " .. giver.n } elseif gobj then detail = { "Starts at: " .. gobj.n } end
        out[#out + 1] = { kind = "quest", quest = s[2],
          text = "Quest: " .. (q.n or ("quest " .. s[2])) .. (#bits > 0 and (" (" .. table.concat(bits, ", ") .. ")") or ""),
          detail = detail, loc = staticLoc(giver or gobj),
          where = (giver or gobj) and (giver or gobj).m and instanceName((giver or gobj).m) }
      elseif k == "c" then
        local c = ns.SourceCrafts[s[2]] or {}
        local prof = c.pn or (ns.Professions and ns.Professions[c.p]) or PROF_FALLBACK[c.p] or "Profession"
        local detail = {}
        if c.r and #c.r > 0 then
          local parts = {}
          for i = 1, #c.r, 2 do parts[#parts + 1] = c.r[i + 1] .. "x " .. itemName(c.r[i]) end
          detail[#detail + 1] = "Reagents: " .. table.concat(parts, ", ")
        end
        local recipeSources
        if c.rc then
          detail[#detail + 1] = "Recipe: " .. itemName(c.rc)
          if depth == 0 then
            recipeSources = ns.GetSources(c.rc, 1)
            for i = 1, math.min(3, #recipeSources) do
              detail[#detail + 1] = "   " .. recipeSources[i].text ..
                (recipeSources[i].chance and ("  " .. fmtChance(recipeSources[i].chance)) or "")
            end
          end
        elseif c.t then
          detail[#detail + 1] = "Recipe: learned from a " .. prof .. " trainer"
        end
        out[#out + 1] = { kind = "craft", spell = s[2], profession = prof,
          text = "Crafted: " .. prof .. ((c.s and c.s > 0) and (" (" .. c.s .. ")") or "") .. " - " .. (c.n or "?"),
          detail = detail, recipeSources = recipeSources,
          loc = recipeSources and recipeSources[1] and recipeSources[1].loc or nil }
      elseif k == "i" then
        out[#out + 1] = { kind = "container", chance = s[3], text = "Inside: " .. itemName(s[2]) }
      elseif k == "b" then
        local e = ns.SourceEncounters[s[2]] or {}
        local m = e.m and ns.Instances and ns.Instances[e.m]
        local detail = {}
        if s[4] == 1 then detail[#detail + 1] = "Added to this boss in WoW: Forever" end
        out[#out + 1] = { kind = "boss", chance = (s[3] and s[3] > 0) and s[3] or nil,
          text = "Boss: " .. (e.n or "?") .. " (" .. (e.i or "?") .. (e.raid and ", raid" or "") .. ")",
          where = e.i, bossName = string.lower(e.n or ""), detail = detail,
          loc = m and { instance = e.m } or nil }
      end
    end
  end
  if next(jBoss) then
    local keep = {}
    local matched = {}
    for _, o in ipairs(out) do
      if o.kind == "drop" and not o.learned and o.npc then
        local npc = ns.SourceNpcs and ns.SourceNpcs[o.npc]
        local jb = npc and jBoss[string.lower(npc.n or "")]
        if jb then
          matched[string.lower(npc.n)] = true
          o.where = o.where or (jb.inst and jb.inst.n)
          if not o.loc and jb.entrance then o.loc = { ui = { jb.entrance } } end
        end
      end
    end
    for _, o in ipairs(out) do
      if not (o.journal and matched[o.bossName]) then keep[#keep + 1] = o end
    end
    out = keep
  end
  -- A boss learned from the group's loot history replaces both your own corpse loot of
  -- the same NPC and the Classic-DB entry (whose chance is kept as a detail line).
  local learnedBoss = {}
  for _, o in ipairs(out) do if o.learnedBoss and o.bossName ~= "" then learnedBoss[o.bossName] = o end end
  if next(learnedBoss) then
    local keep = {}
    for _, o in ipairs(out) do
      local name = o.bossName
      if not name and o.kind == "drop" and o.npc and not o.learned then
        local npc = ns.SourceNpcs and ns.SourceNpcs[o.npc]
        name = npc and string.lower(npc.n or "")
      end
      local lb = name and not o.learnedBoss and learnedBoss[name]
      if lb then
        if not o.learned and o.chance then
          lb.detail[#lb.detail + 1] = "Database chance: " .. fmtChance(o.chance)
        end
        if not lb.loc then lb.loc = o.loc end
      else
        keep[#keep + 1] = o
      end
    end
    out = keep
  end
  return out
end

function ns.HasSources(itemId)
  local J = ForeverItemsFinderDB and ForeverItemsFinderDB.journal
  if J and J.items and J.items[itemId] then return true end
  if ns.Sources and ns.Sources[itemId] then return true end
  local L = learnedDB()
  return L and L.items and L.items[itemId] and true or false
end

-- Short lines for item tooltips.
function ns.SourceSummary(itemId, maxLines)
  local src = ns.GetSources(itemId)
  local lines = {}
  for i = 1, math.min(maxLines or 3, #src) do
    local s = src[i]
    local t = s.text
    if s.chance then t = t .. "  " .. fmtChance(s.chance) end
    if s.where then t = t .. " - " .. s.where end
    lines[#lines + 1] = t
  end
  if #src > (maxLines or 3) then lines[#lines + 1] = string.format("... and %d more (Alt-click item)", #src - (maxLines or 3)) end
  return lines, src
end
