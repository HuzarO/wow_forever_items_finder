-- Disenchant tables, cheapest auctions per material and the live ForeverForge price book, plus the
-- Disenchant tab on a stub WoW API. Run: lua5.1 tests/test_disenchant.lua
local function newObject(kind)
  local o = { kind = kind, shown = true, scripts = {}, hooks = {} }
  return setmetatable(o, { __index = function(_, k)
    if not k:match("^%u") or k == "TitleText" or k == "Instructions" then return nil end
    if k == "SetScript" then return function(self, ev, fn) self.scripts[ev] = fn end end
    if k == "SetText" then return function(self, v) self.text = v end end
    if k == "GetText" then return function(self) return rawget(self, "text") end end
    if k == "Show" then return function(self)
      local was = self.shown; self.shown = true
      if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end end
    if k == "Hide" then return function(self) self.shown = false end end
    if k == "SetShown" then return function(self, v) if v then self:Show() else self:Hide() end end end
    if k == "IsShown" or k == "IsVisible" then return function(self) return self.shown end end
    if k == "GetName" then return function(self) return rawget(self, "name") end end
    if k == "GetParent" then return function() return UIParent end end
    if k == "GetHeight" or k == "GetWidth" or k == "GetRight" then return function() return 400 end end
    if k == "CreateFontString" or k == "CreateTexture" then return function() return newObject(k) end end
    return function() end
  end })
end
local allFrames = {}
CreateFrame = function(kind, name)
  local f = newObject(kind); f.name = name; allFrames[#allFrames + 1] = f; return f
end
UIParent, GameTooltip, UISpecialFrames, SlashCmdList = newObject("UIParent"), newObject("Tooltip"), {}, {}
UnitClass = function() return "Priest", "PRIEST", 5 end
UnitLevel = function() return 60 end
local shift = false
IsShiftKeyDown, IsControlKeyDown = function() return shift end, function() return false end
local NOW = 1000000
time = function() return NOW end
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function runTimers() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end

local ns = {}
for _, f in ipairs({ "ForeverItemsFinder/Core.lua", "ForeverItemsFinder/UIHooks.lua", "tests/fixtures/Items.lua",
  "ForeverItemsFinder/Classes.lua", "ForeverItemsFinder/Search.lua", "ForeverItemsFinder/Disenchant.lua" }) do
  assert(loadfile(f))("ForeverItemsFinder", ns)
end
local D = ns.Disenchant
local NEXUS = 20725

-- tables: band edges, weapons, what cannot be disenchanted
local function ids(q, c, il)
  local out = {}
  for _, r in ipairs(D.Results(q, c, il) or {}) do out[r.id] = r end
  return out
end
assert(ids(4, 4, 55)[14343] and not ids(4, 4, 55)[NEXUS], "epic 55 gives shards")
assert(ids(4, 4, 56)[NEXUS].avg == 1 and ids(4, 4, 60)[NEXUS].max == 1)
assert(ids(4, 2, 61)[NEXUS].avg == 1.5, "epic 61 gives 1 to 2 crystals")
assert(ids(3, 4, 55)[14343].chance == 1 and not ids(3, 4, 55)[NEXUS])
assert(math.abs(ids(3, 4, 60)[NEXUS].chance - 0.005) < 1e-9 and ids(3, 4, 60)[14344])
assert(ids(2, 4, 60)[16204].chance == 0.75 and ids(2, 2, 60)[16203].chance == 0.75, "weapons swap dust and essence")
assert(ids(2, 4, 28)[11082] and ids(2, 2, 28)[10939] and not ids(2, 2, 28)[11082], "weapon essence at 21 to 30")
assert(not ids(2, 4, 15)[10978], "no shard up to 15")
assert(D.Results(1, 4, 60) == nil and D.Results(5, 4, 60) == nil and D.Results(4, 7, 60) == nil)
for q = 2, 4 do for _, c in ipairs({ 2, 4 }) do for il = 1, 100 do
  local sum = 0
  for _, r in ipairs(D.Results(q, c, il)) do sum = sum + r.chance end
  assert(math.abs(sum - 1) < 1e-9, "chances add up to 100%")
end end end

-- no ForeverForge
assert(select(2, D.Book()) == "missing" and not D.AuctionOpen())

-- items of our own next to the fixture
local function item(id, q, il, c) ns.Items[id] = { n = "Item " .. id, q = q, il = il, rl = 60, c = c or 4, sc = 1, sl = "HEAD", s = {} } end
item(1, 4, 60); item(2, 4, 70); item(3, 3, 60); item(4, 4, 70); item(5, 4, 70); item(6, 2, 60)
local book = { latestFull = NOW - 3600, items = {
  ["20725"] = { low = 360000, qty = 10, t = NOW - 100 }, ["14344"] = { low = 50000, qty = 5, t = NOW - 100 },
  ["1"] = { low = 300000, qty = 1, t = NOW - 3600 },
  ["2:77"] = { low = 420000, qty = 2, t = NOW - 60 }, ["2:78"] = { low = 390000, qty = 1, t = NOW - 60 },
  ["3"] = { low = 1000, qty = 3, t = NOW - 60 },
  ["4"] = { low = 100, qty = 1, t = NOW - 7200 },   -- gone at the last scan
  ["5"] = { low = 100, qty = 1, t = NOW - 60 },     -- cannot be disenchanted
  ["6"] = { low = 100, qty = 1, t = NOW - 60 },     -- materials without a price
} }
local on = {}
ForeverForge = { NoDisenchant = function(id) return id == 5 end }
ForeverForgeAuction = { Market = { Book = function() return book end }, On = function(_, name, fn) on[name] = fn end,
  IsOpen = function() return true end, Window = { frame = newObject("Frame") } }

local list = D.Deals(D.Book(), { material = NEXUS, minChance = 0.05, now = NOW })
assert(#list == 2 and list[1].id == 2 and list[2].id == 1, "cheapest per crystal first")
assert(list[1].each == 260000 and list[1].price == 390000 and list[1].qty == 3, "suffixes merged, cheapest kept")
assert(list[1].value == 513000 and list[1].profit == 123000, "1.5 crystals less the 5% cut")
assert(#D.Deals(book, { material = NEXUS, now = NOW }) == 3, "rare items with a 0.5% chance")
assert(#D.Deals(book, { material = NEXUS, minChance = 0.05, days = 1, now = NOW }) == 3, "older prices on request")
assert(#D.Deals(book, { material = NEXUS, quality = 3, now = NOW }) == 1)
assert(#D.Deals(book, { material = NEXUS, kind = 2, now = NOW }) == 0)
local any = D.Deals(book, { now = NOW })
assert(#any == 4 and any[1].id == 2 and any[#any].id == 6 and any[#any].profit == nil, "best profit first, unknown last")
assert(#D.Deals(book, { profitable = true, now = NOW }) == 3)
assert(D.Deals(book, { sort = "price", asc = false, now = NOW })[1].id == 2)

-- the tab
local loader
for line in io.lines("ForeverItemsFinder/ForeverItemsFinder_Forever.toc") do
  local path = line:match("^(UI\\[%w_]+%.lua)%s*$")
  if path then
    local before = #allFrames
    assert(loadfile("ForeverItemsFinder/" .. path:gsub("\\", "/")))("ForeverItemsFinder", ns)
    if #allFrames > before then loader = allFrames[#allFrames] end
  end
end
loader.scripts.OnEvent(loader, "ADDON_LOADED", "ForeverItemsFinder")
SlashCmdList.FOREVERITEMSFINDER("de")
local T = ns.DisenchantTab
assert(ForeverItemsFinderDB.tab == "disenchant" and #T.list.entries == 2, "tab opens on Nexus Crystal")
local row = T.list.rows[1]
assert(row.cols.gives.text == "100% for 1 to 2" and row.cols.each.text:find("26|cff", 1, true))
row.scripts.OnEnter(row)

-- a new price shows up without a reload, once per burst, and not while the tab is closed
book.items["1"].low, book.items["1"].t = 100000, NOW
on.BROWSE_UPDATED(); on.MARKET_UPDATED()
assert(#timers == 1)
runTimers()
assert(T.list.entries[1].id == 1 and T.list.entries[1].each == 100000, "live price")
ns.ShowTab("search")
on.MARKET_UPDATED()
assert(#timers == 0, "nothing to do while closed")
ns.ShowTab("disenchant")

-- header click flips and changes the sort
T.list.headers.price.scripts.OnClick(T.list.headers.price)
assert(T.list.entries[1].id == 1)
T.list.headers.price.scripts.OnClick(T.list.headers.price)
assert(T.list.entries[1].id == 2)

-- shift-click searches ForeverForge's window and does not open the chat as well
local linked, opened
ChatEdit_InsertLink = function(l) linked = l; return false end
ChatFrame_OpenChat = function() opened = true end
C_Item = { GetItemInfo = function(id) return "Item " .. id, "|Hitem:" .. id .. "|h[Item " .. id .. "]|h" end }
shift = true
row.scripts.OnClick(row, "LeftButton")
assert(linked and linked:find("item:2", 1, true) and not opened)
ForeverForgeAuction.IsOpen = function() return false end
row.scripts.OnClick(row, "LeftButton")
assert(opened, "chat opens when the auction house is closed")

-- a ForeverForge we cannot read, or none, says so instead of failing
ForeverForgeAuction.Market.Book = function() error("x") end
T.Run()
assert(T.problem == "changed" and #T.list.entries == 0 and T.list.empty.text:find("cannot read", 1, true))
ForeverForgeAuction = nil
T.Run()
assert(T.problem == "missing" and T.list.empty.text:find("ForeverForge Auction", 1, true))
assert(T.Money(360045) == "36|cffffd700g|r 0|cffc7c7cfs|r")
print("disenchant test OK")
