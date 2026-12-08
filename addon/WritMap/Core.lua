local addonName, ns = ...

-- Saved data -----------------------------------------------------------------
local defaults = {
  ids = {},            -- item name -> itemID, learned in game
  selected = {},       -- writ id ("prof:item") -> true, the shopping list
  priceSource = "auto",-- auto | tsm | auctionator | scan
  maxOverMarket = 2.0, -- refuse a buy above this multiple of the reference price
  ahScan = {},         -- itemID -> { price, time } from our own AH searches
  profs = { A = true, B = true, E = true, L = true, T = true },
  tiers = { J = true, E = true, A = true },
}

ns.WRIT_PREFIX = "Craftsman's Writ: "

-- Flatten the hand-in table into one record per writ ---------------------------
ns.WRITS = {}
for hi, h in ipairs(ns.HANDINS) do
  for _, pi in ipairs(h[7]) do
    local w = {
      id = pi[1] .. ":" .. pi[2], prof = pi[1], item = pi[2], writ = ns.WRIT_PREFIX .. pi[2],
      zone = h[1], npc = h[2], x = h[3], y = h[4], flag = h[5], tier = h[6], note = h[8], handin = hi,
    }
    table.insert(ns.WRITS, w)
  end
end
ns.BYWRITNAME = {}
for _, w in ipairs(ns.WRITS) do ns.BYWRITNAME[w.writ:lower()] = w end

-- Item ID lookup ----------------------------------------------------------------
function ns.GetID(name)
  if not name then return nil end
  local db = WritMapDB
  local id = db.ids[name] or ns.SEEDIDS[name]
  if id then return id end
  local ok, iid = pcall(C_Item.GetItemInfoInstant, name)
  if ok and type(iid) == "number" then db.ids[name] = iid; return iid end
  return nil
end

function ns.Learn(itemID)
  if not itemID then return end
  local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)
  if not name and C_Item.GetItemInfo then name = C_Item.GetItemInfo(itemID) end
  if name then WritMapDB.ids[name] = itemID end
  return name
end

-- Prices ------------------------------------------------------------------------
local function tsmPrice(id)
  if not (TSM_API and TSM_API.GetCustomPriceValue) then return nil end
  local ok, v = pcall(TSM_API.GetCustomPriceValue, "dbminbuyout", "i:" .. id)
  if ok and v and v > 0 then return v end
  ok, v = pcall(TSM_API.GetCustomPriceValue, "dbmarket", "i:" .. id)
  if ok and v and v > 0 then return v end
end

local function auctionatorPrice(id)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not (api and api.GetAuctionPriceByItemID) then return nil end
  local ok, v = pcall(api.GetAuctionPriceByItemID, addonName, id)
  if ok and v and v > 0 then return v end
end

local function scanPrice(id)
  local s = WritMapDB.ahScan[id]
  if s and s.price and time() - (s.time or 0) < 6 * 3600 then return s.price end
end

ns.HasTSM = function() return TSM_API and TSM_API.GetCustomPriceValue and true or false end
ns.HasAuctionator = function() return Auctionator and Auctionator.API and Auctionator.API.v1 and true or false end

-- Returns price in copper and the source used.
function ns.Price(name)
  local id = ns.GetID(name)
  if not id then return nil end
  local src = WritMapDB.priceSource
  if src == "tsm" then return tsmPrice(id), "TSM" end
  if src == "auctionator" then return auctionatorPrice(id), "Auctionator" end
  if src == "scan" then return scanPrice(id), "AH" end
  local best, from
  for _, f in ipairs({ { scanPrice, "AH" }, { tsmPrice, "TSM" }, { auctionatorPrice, "Auctionator" } }) do
    local v = f[1](id)
    if v and (not best or v < best) then best, from = v, f[2] end
  end
  return best, from
end

function ns.Cost(w)
  local wp, ip = ns.Price(w.writ), ns.Price(w.item)
  local total = (wp and ip) and (wp + ip) or nil
  return wp, ip, total
end

function ns.Money(c)
  if not c then return "|cff7f7f7f–|r" end
  if GetCoinTextureString then return GetCoinTextureString(math.floor(c + 0.5)) end
  return string.format("%dg %ds", math.floor(c / 10000), math.floor(c % 10000 / 100))
end

ns.TIERCOLOR = { J = "ff1eff00", E = "ff0070dd", A = "ffa335ee" }
function ns.Colored(w, text) return "|c" .. ns.TIERCOLOR[w.tier] .. (text or w.item) .. "|r" end

-- Bags and quest log ----------------------------------------------------------------
function ns.CountInBags(name)
  local id = ns.GetID(name)
  local n = 0
  local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
  for bag = 0, last do
    local slots = C_Container.GetContainerNumSlots(bag) or 0
    for slot = 1, slots do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID then
        local iname = info.itemName or ns.Learn(info.itemID)
        if (id and info.itemID == id) or (iname and iname == name) then
          if iname and not id then WritMapDB.ids[iname] = info.itemID; id = info.itemID end
          n = n + (info.stackCount or 1)
        end
      end
    end
  end
  return n
end

-- Writs the player can hand in now: a writ scroll in bags, or the writ quest in the log.
function ns.ActiveWrits()
  local out, seen = {}, {}
  local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
  for bag = 0, last do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID then
        local name = info.itemName or ns.Learn(info.itemID)
        local w = name and ns.BYWRITNAME[name:lower()]
        if w and not seen[w.id] then seen[w.id] = true; WritMapDB.ids[name] = info.itemID; table.insert(out, w) end
      end
    end
  end
  if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
      local q = C_QuestLog.GetInfo(i)
      local w = q and not q.isHeader and q.title and ns.BYWRITNAME[q.title:lower()]
      if w and not seen[w.id] then seen[w.id] = true; table.insert(out, w) end
    end
  end
  return out
end

-- Maps and routes ---------------------------------------------------------------
local zoneCache = {}
function ns.ZoneID(zone)
  if zoneCache[zone] ~= nil then return zoneCache[zone] or nil end
  local found
  for _, cont in ipairs({ 1414, 1415 }) do
    local kids = C_Map.GetMapChildrenInfo and C_Map.GetMapChildrenInfo(cont, Enum.UIMapType.Zone, false)
    for _, m in ipairs(kids or {}) do if m.name == zone then found = m.mapID end end
  end
  if not found then
    local id = ns.ZONEMAP[zone]
    local info = id and C_Map.GetMapInfo(id)
    if info then found = id end
  end
  zoneCache[zone] = found or false
  return found
end

local function worldPos(mapID, x, y)
  if not (mapID and x and C_Map.GetWorldPosFromMapPos) then return nil end
  local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x / 100, y / 100))
  if ok and cont and pos then return cont, pos.x, pos.y end
end

function ns.PlayerWorld()
  local m = C_Map.GetBestMapForUnit("player")
  local p = m and C_Map.GetPlayerMapPosition(m, "player")
  if not p then return nil end
  local x, y = p:GetXY()
  return worldPos(m, x * 100, y * 100)
end

-- Builds the stop list for the given writs, grouped per hand-in NPC, ordered from the
-- player's position by nearest neighbour then improved with 2-opt within each continent.
-- Crossing to the other continent costs a fixed penalty (boat or zeppelin).
function ns.BuildRoute(writs)
  local stops, byHandin = {}, {}
  for _, w in ipairs(writs) do
    local s = byHandin[w.handin]
    if not s then
      local mapID = ns.ZoneID(w.zone)
      local c, wx, wy = worldPos(mapID, w.x, w.y)
      s = { zone = w.zone, npc = w.npc, x = w.x, y = w.y, mapID = mapID, cont = c, wx = wx, wy = wy, writs = {}, flag = w.flag }
      byHandin[w.handin] = s
      table.insert(stops, s)
    end
    table.insert(s.writs, w)
  end
  local pc, px, py = ns.PlayerWorld()
  local CROSS = 20000
  local function d(a, b)
    if not (a.wx and b.wx) then return CROSS * 2 end
    local dd = math.sqrt((a.wx - b.wx) ^ 2 + (a.wy - b.wy) ^ 2)
    if a.cont ~= b.cont then dd = dd + CROSS end
    return dd
  end
  local cur = { cont = pc, wx = px, wy = py }
  local order, left = {}, {}
  for i, s in ipairs(stops) do left[i] = s end
  while #left > 0 do
    local bi, bd = 1, math.huge
    for i, s in ipairs(left) do local v = d(cur, s); if v < bd then bi, bd = i, v end end
    cur = table.remove(left, bi)
    table.insert(order, cur)
  end
  -- 2-opt (path, fixed start at the player)
  local start = { cont = pc, wx = px, wy = py }
  local improved, guard = true, 0
  while improved and guard < 50 do
    improved, guard = false, guard + 1
    for i = 1, #order - 1 do
      for k = i + 1, #order do
        local a = (i == 1) and start or order[i - 1]
        local b, c, e = order[i], order[k], order[k + 1]
        local before = d(a, b) + (e and d(c, e) or 0)
        local after = d(a, c) + (e and d(b, e) or 0)
        if after + 1 < before then
          local l, r = i, k
          while l < r do order[l], order[r] = order[r], order[l]; l, r = l + 1, r - 1 end
          improved = true
        end
      end
    end
  end
  return order
end

function ns.SetWaypoint(stop)
  if not stop or not stop.x then return false end
  local mapID = stop.mapID or ns.ZoneID(stop.zone)
  local title = stop.npc .. " (" .. #stop.writs .. " writ" .. (#stop.writs > 1 and "s" or "") .. ")"
  if TomTom and TomTom.AddWaypoint and mapID then
    pcall(TomTom.AddWaypoint, TomTom, mapID, stop.x / 100, stop.y / 100, { title = title, persistent = false, minimap = true, world = true })
  end
  if mapID and C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(mapID) then
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, stop.x / 100, stop.y / 100))
  end
  print(string.format("|cffffd100WritMap:|r waypoint set: %s, %s %.1f, %.1f", title, stop.zone, stop.x, stop.y))
  return true
end

-- Events ------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name == addonName then
    WritMapDB = WritMapDB or {}
    for k, v in pairs(defaults) do if WritMapDB[k] == nil then WritMapDB[k] = type(v) == "table" and CopyTable(v) or v end end
    if ns.OnLoaded then ns.OnLoaded() end
  end
end)

SLASH_WRITMAP1, SLASH_WRITMAP2 = "/writ", "/writmap"
SlashCmdList.WRITMAP = function(msg)
  msg = (msg or ""):lower()
  if msg == "route" then ns.ShowTab("route")
  elseif msg == "shop" then ns.ShowTab("shop")
  else ns.Toggle() end
end
