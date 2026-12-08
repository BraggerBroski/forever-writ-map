local addonName, ns = ...

-- Auction house shopping: search each needed writ scroll and crafted item, then buy the
-- cheapest listing one click at a time (the game requires a click for every purchase).
local Shop = { queue = {}, idx = 1, state = "idle", msg = "" }
ns.Shop = Shop

local SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }

function Shop.Build()
  local need = {}
  local order = {}
  local active = {}
  for _, w in ipairs(ns.ActiveWrits()) do active[w.id] = true end
  for _, w in ipairs(ns.WRITS) do
    if WritMapDB.selected[w.id] then
      if not active[w.id] then
        if not need[w.writ] then need[w.writ] = { name = w.writ, need = 0, w = w, kind = "writ" }; table.insert(order, need[w.writ]) end
        need[w.writ].need = need[w.writ].need + 1
      end
      if not need[w.item] then need[w.item] = { name = w.item, need = 0, w = w, kind = "item" }; table.insert(order, need[w.item]) end
      need[w.item].need = need[w.item].need + 1
    end
  end
  for _, e in ipairs(order) do e.have = ns.CountInBags(e.name) end
  Shop.queue, Shop.idx, Shop.state, Shop.msg = order, 1, "idle", ""
  Shop.Skip()
  ns.Refresh()
end

-- Moves to the next entry that still needs buying.
function Shop.Skip()
  while Shop.queue[Shop.idx] and Shop.queue[Shop.idx].have >= Shop.queue[Shop.idx].need do Shop.idx = Shop.idx + 1 end
  Shop.state = Shop.queue[Shop.idx] and "idle" or "done"
end

function Shop.Current() return Shop.queue[Shop.idx] end

local function ahOpen() return AuctionHouseFrame and AuctionHouseFrame:IsShown() end

function Shop.Search()
  local e = Shop.Current()
  if not e then return end
  if not ahOpen() then Shop.msg = "Open the auction house first."; ns.Refresh(); return end
  e.price, e.auctionID, e.kind2 = nil, nil, nil
  local id = ns.GetID(e.name)
  if id then
    e.id = id
    Shop.state, Shop.msg = "searching", "Searching for " .. e.name .. "…"
    C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(id), SORTS, true)
  else
    Shop.state, Shop.msg = "browsing", "Looking up " .. e.name .. "…"
    C_AuctionHouse.SendBrowseQuery({ searchString = e.name, sorts = SORTS, filters = {}, itemClassFilters = {} })
  end
  ns.Refresh()
end

local function checkBrowse()
  local e = Shop.Current()
  if not e or Shop.state ~= "browsing" then return end
  local results = C_AuctionHouse.GetBrowseResults() or {}
  local pending = false
  for _, r in ipairs(results) do
    local info = C_AuctionHouse.GetItemKeyInfo(r.itemKey)
    if not info then pending = true
    elseif info.itemName == e.name then
      WritMapDB.ids[e.name] = r.itemKey.itemID
      Shop.Search()
      return
    end
  end
  if not pending then Shop.state, Shop.msg = "none", "No listings found for " .. e.name .. "."; ns.Refresh() end
end

local function bestRef(e)
  -- reference price for the safety check: TSM or Auctionator, never our own scan
  local src = WritMapDB.priceSource
  WritMapDB.priceSource = ns.HasTSM() and "tsm" or "auctionator"
  local v = ns.Price(e.name)
  WritMapDB.priceSource = src
  return v
end

local function gotPrice(e, price)
  e.price = price
  WritMapDB.ahScan[e.id] = { price = price, time = time() }
  local ref = bestRef(e)
  e.tooHigh = ref and price > ref * (WritMapDB.maxOverMarket or 2) or false
  Shop.state = "ready"
  Shop.msg = e.tooHigh and ("Cheapest is over " .. WritMapDB.maxOverMarket .. "x the usual price. Shift-click Buy to buy anyway.") or ""
  ns.Refresh()
end

function Shop.Buy(force)
  local e = Shop.Current()
  if not e then return end
  if Shop.state == "confirm" then
    C_AuctionHouse.ConfirmCommoditiesPurchase(e.id, 1)
    Shop.state, Shop.msg = "buying", "Buying " .. e.name .. "…"
    ns.Refresh(); return
  end
  if Shop.state ~= "ready" or not e.price then Shop.Search(); return end
  if e.tooHigh and not force then Shop.msg = "Price looks high. Shift-click Buy to confirm."; ns.Refresh(); return end
  if e.kind2 == "commodity" then
    C_AuctionHouse.StartCommoditiesPurchase(e.id, 1)
    Shop.state, Shop.msg = "pricing", "Checking final price…"
  else
    C_AuctionHouse.PlaceBid(e.auctionID, e.price)
    Shop.state, Shop.msg = "buying", "Buying " .. e.name .. "…"
  end
  ns.Refresh()
end

local function afterPurchase()
  local e = Shop.Current()
  if not e then return end
  e.have = e.have + 1
  Shop.msg = "Bought " .. e.name .. "."
  if e.have >= e.need then Shop.idx = Shop.idx + 1; Shop.Skip(); if Shop.Current() then Shop.Search() end
  else Shop.Search() end
  ns.Refresh()
end

local f = CreateFrame("Frame")
for _, ev in ipairs({ "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "ITEM_KEY_ITEM_INFO_RECEIVED", "ITEM_SEARCH_RESULTS_UPDATED",
  "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_PRICE_UPDATED", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED",
  "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "BAG_UPDATE_DELAYED", "QUEST_TURNED_IN", "QUEST_ACCEPTED" }) do
  pcall(f.RegisterEvent, f, ev)
end
f:SetScript("OnEvent", function(_, event, a1, a2)
  local e = Shop.Current()
  if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
    checkBrowse()
  elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
    if e and Shop.state == "searching" and a1 and a1.itemID == e.id then
      local n = C_AuctionHouse.GetNumItemSearchResults(a1) or 0
      for i = 1, n do
        local r = C_AuctionHouse.GetItemSearchResultInfo(a1, i)
        if r and r.buyoutAmount and r.buyoutAmount > 0 and not r.containsOwnerItem then
          e.kind2, e.auctionID = "item", r.auctionID
          gotPrice(e, r.buyoutAmount)
          return
        end
      end
      if C_AuctionHouse.HasFullItemSearchResults and not C_AuctionHouse.HasFullItemSearchResults(a1) then return end
      Shop.state, Shop.msg = "none", "No buyouts listed for " .. e.name .. "."; ns.Refresh()
    end
  elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
    if e and Shop.state == "searching" and a1 == e.id then
      local n = C_AuctionHouse.GetNumCommoditySearchResults(a1) or 0
      for i = 1, n do
        local r = C_AuctionHouse.GetCommoditySearchResultInfo(a1, i)
        if r and r.unitPrice and not r.containsOwnerItem then e.kind2 = "commodity"; gotPrice(e, r.unitPrice); return end
      end
      Shop.state, Shop.msg = "none", "No listings for " .. e.name .. "."; ns.Refresh()
    end
  elseif event == "COMMODITY_PRICE_UPDATED" then
    if e and Shop.state == "pricing" then
      Shop.state = "confirm"
      Shop.msg = "Final price " .. ns.Money(a2 or a1) .. ". Click Confirm to buy."
      ns.Refresh()
    end
  elseif event == "COMMODITY_PURCHASE_SUCCEEDED" or event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
    if Shop.state == "buying" then afterPurchase() end
  elseif event == "COMMODITY_PURCHASE_FAILED" then
    Shop.state, Shop.msg = "idle", "Purchase failed. Search again."; ns.Refresh()
  elseif event == "AUCTION_HOUSE_SHOW" then
    if ns.OnAuctionShow then ns.OnAuctionShow() end
  elseif event == "AUCTION_HOUSE_CLOSED" then
    Shop.state = "idle"; ns.Refresh()
  elseif event == "BAG_UPDATE_DELAYED" or event == "QUEST_TURNED_IN" or event == "QUEST_ACCEPTED" then
    if ns.OnBagsChanged then ns.OnBagsChanged(event) end
  end
end)
