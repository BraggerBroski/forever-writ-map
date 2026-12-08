local addonName, ns = ...

local ICON = {
  A = "Interface\\Icons\\Trade_Alchemy", B = "Interface\\Icons\\Trade_BlackSmithing", E = "Interface\\Icons\\Trade_Engineering",
  L = "Interface\\Icons\\INV_Misc_ArmorKit_17", T = "Interface\\Icons\\Trade_Tailoring",
}
local ROWS, ROWH = 16, 22
local UI = { tab = "writs", sort = "tier", route = {}, routeIdx = 1 }
ns.UI = UI

local main = CreateFrame("Frame", "WritMapFrame", UIParent, "BasicFrameTemplateWithInset")
main:SetSize(700, 520)
main:SetPoint("CENTER")
main:SetMovable(true); main:EnableMouse(true); main:RegisterForDrag("LeftButton")
main:SetScript("OnDragStart", main.StartMoving); main:SetScript("OnDragStop", main.StopMovingOrSizing)
main:SetClampedToScreen(true)
main:Hide()
tinsert(UISpecialFrames, "WritMapFrame")
main.title = main:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
main.title:SetPoint("TOP", 0, -5)
main.title:SetText("|cffffd100Writ Map|r")

local function button(parent, text, w, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w or 100, 22); b:SetText(text)
  b:RegisterForClicks("AnyUp")
  b:SetScript("OnClick", onClick)
  return b
end

-- Tabs
local tabs = {}
local function addTab(key, label, x)
  local b = button(main, label, 110, function() ns.ShowTab(key) end)
  b:SetPoint("TOPLEFT", 12 + x, -30)
  tabs[key] = b
end
addTab("writs", "Writs", 0); addTab("shop", "Shopping", 116); addTab("route", "Route", 232)

-- Toolbar row (contents change per tab)
local bar = CreateFrame("Frame", nil, main); bar:SetPoint("TOPLEFT", 12, -58); bar:SetPoint("TOPRIGHT", -12, -58); bar:SetHeight(26)
local status = main:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
status:SetPoint("BOTTOMLEFT", 16, 14); status:SetPoint("BOTTOMRIGHT", -16, 14); status:SetJustifyH("LEFT")

-- Writs tab toolbar
local wbar = CreateFrame("Frame", nil, bar); wbar:SetAllPoints()
local profBtns = {}
local px = 0
for _, k in ipairs({ "A", "B", "E", "L", "T" }) do
  local b = CreateFrame("Button", nil, wbar)
  b:SetSize(24, 24); b:SetPoint("LEFT", px, 0); px = px + 28
  b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints(); b.tex:SetTexture(ICON[k])
  b:SetScript("OnClick", function() WritMapDB.profs[k] = not WritMapDB.profs[k]; ns.Refresh() end)
  b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(ns.PROF[k]); GameTooltip:Show() end)
  b:SetScript("OnLeave", GameTooltip_Hide)
  profBtns[k] = b
end
local tierBtns = {}
for _, k in ipairs({ "J", "E", "A" }) do
  local b = button(wbar, ns.TIERNAME[k], 84, function() WritMapDB.tiers[k] = not WritMapDB.tiers[k]; ns.Refresh() end)
  b:SetPoint("LEFT", px + 6, 0); px = px + 88
  tierBtns[k] = b
end
local sortBtn = button(wbar, "Sort: tier", 110, function()
  UI.sort = ({ tier = "rep", rep = "total", total = "tier" })[UI.sort]; ns.Refresh()
end)
sortBtn:SetPoint("LEFT", px + 6, 0)
local srcBtn = button(wbar, "Prices: auto", 120, function()
  local nxt = { auto = "tsm", tsm = "auctionator", auctionator = "scan", scan = "auto" }
  WritMapDB.priceSource = nxt[WritMapDB.priceSource] or "auto"; ns.Refresh()
end)
srcBtn:SetPoint("RIGHT", 0, 0)

-- Shopping toolbar
local sbar = CreateFrame("Frame", nil, bar); sbar:SetAllPoints()
local cheapBtn = button(sbar, "Pick 10 cheapest per rep", 170, function() ns.PickCheapest(10) end)
cheapBtn:SetPoint("LEFT", 0, 0)
local clearBtn = button(sbar, "Clear list", 90, function() wipe(WritMapDB.selected); ns.Shop.Build() end)
clearBtn:SetPoint("LEFT", cheapBtn, "RIGHT", 6, 0)
local rebuildBtn = button(sbar, "Recount bags", 100, function() ns.Shop.Build() end)
rebuildBtn:SetPoint("LEFT", clearBtn, "RIGHT", 6, 0)
local buyBtn = button(sbar, "Search", 140, function() ns.Shop.Buy(IsShiftKeyDown()) end)
buyBtn:SetPoint("RIGHT", 0, 0)

-- Route toolbar
local rbar = CreateFrame("Frame", nil, bar); rbar:SetAllPoints()
local buildBtn = button(rbar, "Build route", 110, function() ns.BuildRouteNow() end)
buildBtn:SetPoint("LEFT", 0, 0)
local nextBtn = button(rbar, "Next waypoint", 120, function()
  local s = UI.route[UI.routeIdx]
  if s then ns.SetWaypoint(s); UI.routeIdx = UI.routeIdx + 1; ns.Refresh() end
end)
nextBtn:SetPoint("LEFT", buildBtn, "RIGHT", 6, 0)

-- Header + list
local header = main:CreateFontString(nil, "OVERLAY", "GameFontNormal")
header:SetPoint("TOPLEFT", 16, -92); header:SetJustifyH("LEFT")
local scroll = CreateFrame("ScrollFrame", "WritMapScroll", main, "FauxScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 12, -110); scroll:SetPoint("BOTTOMRIGHT", -34, 34)
scroll:SetScript("OnVerticalScroll", function(self, off) FauxScrollFrame_OnVerticalScroll(self, off, ROWH, ns.Refresh) end)

local rows = {}
for i = 1, ROWS do
  local r = CreateFrame("Button", nil, main)
  r:SetHeight(ROWH); r:SetPoint("TOPLEFT", 14, -110 - (i - 1) * ROWH); r:SetPoint("RIGHT", scroll, "RIGHT", 0, 0)
  r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate"); r.check:SetSize(20, 20); r.check:SetPoint("LEFT", 0, 0)
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 24, 0)
  r.a = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.a:SetPoint("LEFT", 46, 0); r.a:SetWidth(210); r.a:SetJustifyH("LEFT"); r.a:SetWordWrap(false)
  r.b = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.b:SetPoint("LEFT", 260, 0); r.b:SetWidth(180); r.b:SetJustifyH("LEFT"); r.b:SetWordWrap(false)
  r.c = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.c:SetPoint("RIGHT", -4, 0); r.c:SetWidth(200); r.c:SetJustifyH("RIGHT"); r.c:SetWordWrap(false)
  rows[i] = r
end

local function visible(w) return WritMapDB.profs[w.prof] and WritMapDB.tiers[w.tier] end

local function writList()
  local out = {}
  for _, w in ipairs(ns.WRITS) do if visible(w) then table.insert(out, w) end end
  local big = 1e15
  local function key(w)
    local _, _, t = ns.Cost(w)
    if UI.sort == "rep" then return t and t / ns.TIERS[w.tier] or big end
    return t or big
  end
  local tord = { J = 1, E = 2, A = 3 }
  table.sort(out, function(a, b)
    if UI.sort ~= "tier" then local ka, kb = key(a), key(b); if ka ~= kb then return ka < kb end end
    if a.tier ~= b.tier then return tord[a.tier] < tord[b.tier] end
    if a.prof ~= b.prof then return a.prof < b.prof end
    return a.item < b.item
  end)
  return out
end

function ns.PickCheapest(n)
  local saved = UI.sort; UI.sort = "rep"
  local list = writList(); UI.sort = saved
  wipe(WritMapDB.selected)
  local got = 0
  for _, w in ipairs(list) do
    local _, _, t = ns.Cost(w)
    if t and w.x and got < n then WritMapDB.selected[w.id] = true; got = got + 1 end
  end
  ns.Shop.Build()
  if got == 0 then status:SetText("No prices yet. Load TSM or Auctionator data, or search the auction house first.") end
end

function ns.BuildRouteNow()
  local writs = ns.ActiveWrits()
  if #writs == 0 then
    for _, w in ipairs(ns.WRITS) do if WritMapDB.selected[w.id] then table.insert(writs, w) end end
  end
  local located = {}
  for _, w in ipairs(writs) do if w.x then table.insert(located, w) end end
  UI.route = ns.BuildRoute(located)
  UI.routeIdx = 1
  UI.unlocated = #writs - #located
  ns.Refresh()
end

local function setRow(r, show) if show then r:Show() else r:Hide() end end

function ns.Refresh()
  if not main:IsShown() or not WritMapDB then return end
  for k, b in pairs(tabs) do b:SetEnabled(k ~= UI.tab) end
  wbar:SetShown(UI.tab == "writs"); sbar:SetShown(UI.tab == "shop"); rbar:SetShown(UI.tab == "route")
  local data, total = {}, 0
  if UI.tab == "writs" then
    for k, b in pairs(profBtns) do b.tex:SetDesaturated(not WritMapDB.profs[k]); b:SetAlpha(WritMapDB.profs[k] and 1 or .45) end
    for k, b in pairs(tierBtns) do b:SetText((WritMapDB.tiers[k] and "|c" .. ns.TIERCOLOR[k] or "|cff7f7f7f") .. ns.TIERNAME[k] .. "|r") end
    sortBtn:SetText(({ tier = "Sort: tier", rep = "Sort: per rep", total = "Sort: total" })[UI.sort])
    srcBtn:SetText("Prices: " .. ({ auto = "lowest", tsm = "TSM", auctionator = "Auctionator", scan = "my AH scans" })[WritMapDB.priceSource])
    header:SetText("Writ / item                                  Hand-in                                        Writ + item  (per 100 rep)")
    data = writList()
    local n = 0; for _ in pairs(WritMapDB.selected) do n = n + 1 end
    local srcs = {}
    if ns.HasTSM() then table.insert(srcs, "TSM") end
    if ns.HasAuctionator() then table.insert(srcs, "Auctionator") end
    status:SetText(string.format("%d writs shown · %d on your shopping list · price data: %s", #data, n, #srcs > 0 and table.concat(srcs, ", ") or "none found (install TSM or Auctionator, or scan at the AH)"))
  elseif UI.tab == "shop" then
    local e = ns.Shop.Current()
    local st = ns.Shop.state
    buyBtn:SetText(st == "confirm" and "Confirm buy" or (st == "ready" and "Buy " .. ns.Money(e and e.price)) or (st == "done" and "All bought") or "Search")
    buyBtn:SetEnabled(st ~= "done" and st ~= "searching" and st ~= "browsing" and st ~= "buying" and st ~= "pricing")
    header:SetText("To buy                                          Have / need                            Cheapest found")
    data = ns.Shop.queue
    status:SetText(ns.Shop.msg ~= "" and ns.Shop.msg or (#data == 0 and "Tick writs on the Writs tab (or Pick 10 cheapest) to build a shopping list." or "Click Search, then Buy. Each purchase needs its own click."))
  else
    header:SetText("#  Hand-in                                      Zone and coordinates                      Writs")
    data = UI.route
    status:SetText(#data == 0 and "Build route uses writs in your bags and quest log (or your shopping list). TomTom arrows are used if installed."
      or string.format("%d stops. Next: %d.%s", #data, math.min(UI.routeIdx, #data), (UI.unlocated or 0) > 0 and (" " .. UI.unlocated .. " writ(s) have no known hand-in spot.") or ""))
  end
  total = #data
  FauxScrollFrame_Update(scroll, total, ROWS, ROWH)
  local off = FauxScrollFrame_GetOffset(scroll)
  for i = 1, ROWS do
    local r, d = rows[i], data[i + off]
    setRow(r, d ~= nil)
    if d then
      r.check:Hide(); r:SetScript("OnClick", nil); r:SetScript("OnEnter", nil); r:SetScript("OnLeave", nil)
      if UI.tab == "writs" then
        local w = d
        local wp, ip, t = ns.Cost(w)
        r.check:Show(); r.check:SetChecked(WritMapDB.selected[w.id] and true or false)
        r.check:SetScript("OnClick", function(self) WritMapDB.selected[w.id] = self:GetChecked() or nil; ns.Shop.Build() end)
        r.icon:SetTexture(ICON[w.prof])
        r.a:SetText(ns.Colored(w))
        r.b:SetText(w.npc .. " |cff9d9d9d" .. w.zone .. "|r")
        r.c:SetText(t and (ns.Money(t) .. " |cff9d9d9d(" .. ns.Money(math.floor(t / ns.TIERS[w.tier] * 100)) .. ")|r") or ("|cff7f7f7f" .. (wp and "item ?" or ip and "writ ?" or "no price") .. "|r"))
        r:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          GameTooltip:AddLine(ns.Colored(w)); GameTooltip:AddLine(ns.PROF[w.prof] .. " · " .. ns.TIERNAME[w.tier] .. " · " .. ns.TIERS[w.tier] .. " rep", 1, 1, 1)
          GameTooltip:AddDoubleLine("Writ scroll", ns.Money(wp), 1, .82, 0, 1, 1, 1); GameTooltip:AddDoubleLine("Item", ns.Money(ip), 1, .82, 0, 1, 1, 1)
          GameTooltip:AddLine(w.npc .. ", " .. w.zone .. (w.x and string.format(" %.1f, %.1f", w.x, w.y) or " (spot not recorded)"), .8, .8, .8)
          if w.flag == "u" then GameTooltip:AddLine("Unverified hand-in", 1, .4, .4) end
          if w.note ~= "" then GameTooltip:AddLine(w.note, .7, .7, .7) end
          GameTooltip:AddLine("Click to set a waypoint", .5, .5, .5)
          GameTooltip:Show()
        end)
        r:SetScript("OnLeave", GameTooltip_Hide)
        r:SetScript("OnClick", function() ns.SetWaypoint({ zone = w.zone, npc = w.npc, x = w.x, y = w.y, writs = { w } }) end)
      elseif UI.tab == "shop" then
        local e = d
        r.icon:SetTexture(e.kind == "writ" and "Interface\\Icons\\INV_Scroll_03" or ICON[e.w.prof])
        local isCur = (i + off) == ns.Shop.idx
        r.a:SetText((isCur and "|cffffd100> |r" or "") .. ns.Colored(e.w, e.name))
        r.b:SetText(string.format("%s%d / %d|r", e.have >= e.need and "|cff1eff00" or "|cffffffff", e.have, e.need))
        r.c:SetText(e.price and ns.Money(e.price) or "|cff7f7f7f–|r")
        r:SetScript("OnClick", function() ns.Shop.idx = i + off; ns.Shop.state = "idle"; ns.Shop.Search() end)
      else
        local s = d
        r.icon:SetTexture(ICON[s.writs[1].prof])
        local done = (i + off) < UI.routeIdx
        r.a:SetText(string.format("%s%d. %s|r", done and "|cff7f7f7f" or "|cffffd100", i + off, s.npc))
        r.b:SetText(string.format("%s %.1f, %.1f", s.zone, s.x, s.y))
        local names = {}
        for _, w in ipairs(s.writs) do table.insert(names, ns.Colored(w)) end
        r.c:SetText(table.concat(names, ", "))
        r:SetScript("OnClick", function() ns.SetWaypoint(s); UI.routeIdx = i + off + 1; ns.Refresh() end)
      end
    end
  end
end

function ns.ShowTab(t) UI.tab = t; main:Show(); if t == "shop" then ns.Shop.Build() end; ns.Refresh() end
function ns.Toggle() if main:IsShown() then main:Hide() else main:Show(); ns.Refresh() end end
main:SetScript("OnShow", function() ns.Refresh() end)

-- Auction house hook: a button on the AH frame opens the shopping tab beside it.
function ns.OnAuctionShow()
  if AuctionHouseFrame and not UI.ahBtn then
    UI.ahBtn = button(AuctionHouseFrame, "Writ shopping", 120, function()
      main:ClearAllPoints(); main:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 4, 0); ns.ShowTab("shop")
    end)
    UI.ahBtn:SetPoint("TOPRIGHT", AuctionHouseFrame, "TOPRIGHT", -30, -1)
  end
end

function ns.OnBagsChanged(event)
  if UI.tab == "shop" and main:IsShown() then
    for _, e in ipairs(ns.Shop.queue) do e.have = ns.CountInBags(e.name) end
  end
  if event == "QUEST_TURNED_IN" and #UI.route > 0 then ns.BuildRouteNow() end
  ns.Refresh()
end

function ns.OnLoaded()
  print("|cffffd100WritMap|r loaded. Type /writ to open, /writ route for turn-in routes.")
end
