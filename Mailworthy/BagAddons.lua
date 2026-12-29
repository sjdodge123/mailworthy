-- Mailworthy's bag tags (AH / B / DE / V, BankAlt.lua) and the lock symbol (Border.lua) in the bag
-- addons that replace the game's bags (operator, 2026-11-08: "id like to support the top 3 bag
-- addons"; then "those 3 and add betterbags too"). Picked by CurseForge downloads among bag addons
-- with a Forever 1.60.1 build, read the same day: Bagnon 170.3M, Baganator 41.6M, ArkInventory
-- 14.0M, BetterBags 4.9M (AdiBags has no Forever build of its own). Each through its own public
-- interface, read in its source:
--
--   * Baganator (846): a corner widget (`Baganator.API.RegisterCornerWidget`: onInit(itemButton)
--     once per button, onUpdate(widget, details) whenever the button shows an item), the public
--     `Baganator.CallbackRegistry` "ViewComplete" after every layout pass (an emptied slot gets
--     no onUpdate), `IsCornerWidgetActive` (the player took it out of every corner: nothing drawn)
--     and `RequestItemButtonsRefresh`. The tag sits on our widget, so it follows the corner the
--     player picks. The legend goes under the backpack frame ("Baganator_*BackpackViewFrame*",
--     found from a live button's parents), not in its button row: Baganator calls SetFrameLevel
--     on those, which a font string lacks (Codex review). Live buttons inherit
--     ContainerFrameItemButtonTemplate (GetBagID); another character's (cached) buttons and guild
--     bank buttons don't.
--   * Bagnon (12.1.x, its BagBrother engine): a post-hook on the class method
--     `Bagnon.ContainerItem.Update` (every inventory and bank button, live or cached, runs it on
--     each redraw; `IsCached`, `GetBag`, `GetID`). BagBrother's `Item:Bind` copies the class's
--     methods into each button when it is built, so the hook goes in at our ADDON_LOADED, before
--     Bagnon builds its inventory at PLAYER_ENTERING_WORLD (Bagnon is an OptionalDep: it loads
--     first).
--   * ArkInventory: its documented API, `hooksecurefunc(ArkInventory.API, "ItemFrameUpdated")`
--     (frame, location, window bag, slot), `LocationIsOffline`, `getBlizzardBagIdFromWindowId`,
--     `ItemFrameItemTableGet` (the item's link as `.h`); bag and bank locations only.
--   * BetterBags (its Forever build is BetterBags_Camelot.toc, Interface 16001): its Events module's
--     messages, as its own Masque integration uses them: `item/Updated` (item, decoration) after
--     each item or free-slot draw, `item/Clearing` (item, decoration) when a button is released.
--     The decoration is the ContainerFrameItemButtonTemplate button that shows the item; the item's
--     `currentData` (bagid, slotid, itemInfo.itemID, isItemEmpty), `isFreeSlot` and `kind` are read
--     only. A button drawn empty gets no item/Updated (SetItemFromData returns first), so every
--     drawn button is redrawn from its item's data at `bags/Draw/Backpack/Done` and
--     `bags/Draw/Bank/Done` (sent after each bag draw) and `bags/DesignChanged`. The legend goes
--     under `addon.Bags.Backpack.frame`. BetterBags initialises its events
--     at its own ADDON_LOADED, before ours (an OptionalDep).
--   * ControllerForever (4.2.8, its "CF Bags and Bank"; a player's request, passed on by the operator,
--     2026-12-28: "Also can you make your labels work on Controller Forever bags?"): it has no interface for
--     other addons, so its global window kit is post-hooked. `ControllerForever.Kit.live[<Inv.ID>]` is its one
--     bags window; its grids (`grid`, `fullGrid`, `simpleGrid`, `bankGrids`) keep their tiles in `buttons`,
--     each with the `tile` it shows (`tile.item`: bag, slot, itemID), all read only. A grid's class is local
--     there, so the first `Kit.refresh` of the window finds it from a grid, and its `draw` is hooked. The
--     saved bank away from a banker (`awayGrid`) and the menu's sample window get no tags. `draw` runs for all
--     tiles on every D-pad step: only a tile that changed, or a new scan (BankAlt.Stamp), is drawn again.
--     Its tiles are plain buttons with the top left corner free; the legend goes under its window.
--
-- Every button is drawn by Border.DrawBagSlot / Border.RefreshButton, the one helper the game's
-- bags and Auctionator's views use too: what is in the bag slot right now, cleared when the slot is
-- empty, when the addon shows something else there, or when it shows another character's bags.
-- Textures and font strings live in Border's and BankAlt's weak tables keyed by button; nothing is
-- written on the addons' frames, and no frame is created (the legend font strings are regions).
-- Switches: /mw feature baganatorTags / bagnonTags / arkInventoryTags / betterBagsTags / controllerForeverTags off; each does nothing while
-- its addon isn't loaded. Every call into an addon is pcall'd (README "Beta unknowns").
local _, ns = ...

local BagAddons = {}
ns.BagAddons = BagAddons

BagAddons.LIST = { "baganator", "bagnon", "arkInventory", "betterBags", "controllerForever" }
BagAddons.FEATURE = { baganator = "baganatorTags", bagnon = "bagnonTags", arkInventory = "arkInventoryTags",
    betterBags = "betterBagsTags", controllerForever = "controllerForeverTags" }
BagAddons.NAME = { baganator = "Baganator", bagnon = "Bagnon", arkInventory = "ArkInventory", betterBags = "BetterBags",
    controllerForever = "ControllerForever" }
-- Kept from v0.2x's lock-glow-only widget: Baganator remembers the corner it auto-added under this ID.
BagAddons.BAGANATOR_ID = "mailworthy_lock"
BagAddons.BAGANATOR_LABEL = "Mailworthy tags and lock symbol"

local weak = { __mode = "k" }
local seen = { baganator = setmetatable({}, weak), bagnon = setmetatable({}, weak),
    arkInventory = setmetatable({}, weak), betterBags = setmetatable({}, weak), controllerForever = setmetatable({}, weak) }
    -- button -> true (ArkInventory: { loc, bag, slot }; BetterBags: decoration -> its item)
local installed, legends = {}, {}
local errors = { baganator = 0, bagnon = 0, arkInventory = 0, betterBags = 0, controllerForever = 0 }
local baganatorOwners = setmetatable({}, weak) -- widget -> its item button
local baganatorWidgets = setmetatable({}, weak) -- item button -> our widget
local baganatorLegends = setmetatable({}, weak) -- Baganator's backpack frame -> our legend
local baganatorOwner = {} -- our owner key in Baganator's callback registry

local function logError(key, err)
    errors[key] = errors[key] + 1
    if errors[key] <= 5 then ns.Log.Caught("bagaddons", "%s error: %s", BagAddons.NAME[key], tostring(err)) end
end

--- Is this addon's integration on: its switch, and the tags or the glow at all?
function BagAddons.On(key)
    return ns.Features.On(BagAddons.FEATURE[key]) and (ns.Features.On("slotBorder") or ns.Features.On("bankAltTags"))
end

-- Redraws go over every button seen, shown or not: a bag can be shown again without a draw
-- (BetterBags reopens without one; Codex review), and a hidden button must not keep a glow.

local function count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

-- Legends: the tags explained under each addon's bag window, no hover needed (Blizzard's bags have
-- theirs in BankAlt.lua). Font strings, kept here.

--- A legend font string under `host` (another addon's bag frame: a region, not a field), or nil.
local function makeLegend(host)
    if type(host) ~= "table" or type(host.CreateFontString) ~= "function" then return nil end
    local ok, fs = pcall(host.CreateFontString, host, nil, "OVERLAY", "GameFontHighlightSmall")
    if not ok or type(fs) ~= "table" then return nil end
    fs:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", -10, -4)
    return fs
end

local legendHosts = {} -- key -> the frame its legend sits under

--- The legend under `host`; a new one when the addon swapped its bag frame (BetterBags' design
--- switch replaces its backpack), the old one emptied.
local function legendUnder(key, host)
    if legends[key] and legendHosts[key] ~= host and type(host) == "table" and type(host.CreateFontString) == "function" then
        pcall(legends[key].SetText, legends[key], "")
        legends[key] = nil
    end
    if not legends[key] then
        legends[key] = makeLegend(host)
        legendHosts[key] = legends[key] and host or nil
    end
    return legends[key]
end

local function setLegend(key, fs)
    if not fs then return end
    local text = BagAddons.On(key) and ns.BankAlt.LegendText() or ""
    pcall(fs.SetText, fs, text)
end

-- Baganator ------------------------------------------------------------------------------------------

local function baganatorAPI()
    local b = rawget(_G, "Baganator")
    local api = type(b) == "table" and b.API or nil
    if type(api) == "table" and type(api.RegisterCornerWidget) == "function" then return api end
    return nil
end

--- A live Baganator button's bag and slot, or nil (another character's bags, a guild bank tab).
local function baganatorSlot(button)
    if type(button.GetBagID) ~= "function" or type(button.GetID) ~= "function" then return nil end
    local okBag, bag = pcall(button.GetBagID, button)
    local okSlot, slot = pcall(button.GetID, button)
    if okBag and okSlot and type(bag) == "number" and type(slot) == "number" then return bag, slot end
    return nil
end

--- Is our widget in one of Baganator's corners? (Its Icons settings; true when it can't say.)
local function baganatorActive()
    local api = baganatorAPI()
    if not api or type(api.IsCornerWidgetActive) ~= "function" then return true end
    local ok, active = pcall(api.IsCornerWidgetActive, BagAddons.BAGANATOR_ID)
    return not ok or active ~= false
end

--- Draw one Baganator button; true when it shows one of our tags.
local function drawBaganator(button, shownID, wanted)
    if not BagAddons.On("baganator") or not baganatorActive() then
        ns.Border.Clear(button)
        return false
    end
    local bag, slot = baganatorSlot(button)
    if bag == nil then
        ns.Border.Clear(button)
        return false
    end
    ns.Border.DrawBagSlot(button, bag, slot, shownID, wanted)
    ns.BankAlt.AnchorTag(button, baganatorWidgets[button])
    return ns.BankAlt.TagShown(button)
end

--- The backpack frame a live button sits in (read only: GetParent / GetName up the chain).
local function baganatorBackpack(button)
    local region = button
    for _ = 1, 12 do
        local ok, parent = pcall(region.GetParent, region)
        if not ok or type(parent) ~= "table" or type(parent.GetParent) ~= "function" then return nil end
        local okName, name = pcall(parent.GetName, parent)
        if okName and type(name) == "string" and name:find("^Baganator_%a*BackpackViewFrame") then return parent end
        region = parent
    end
    return nil
end

--- Baganator's onInit: an empty texture the size of our tag that remembers its button. A texture,
--- not a frame: Baganator may build buttons while a gamepad panel is open (AGENTS.md: no
--- CreateFrame then). It has no image, so it never draws anything itself.
function BagAddons.BaganatorInit(itemButton)
    local widget = itemButton:CreateTexture(nil, "OVERLAY")
    widget:SetSize(18, 11)
    widget:Hide()
    baganatorOwners[widget] = itemButton
    baganatorWidgets[itemButton] = widget
    seen.baganator[itemButton] = true
    return widget
end

--- Baganator's onUpdate: draw the button; true while our tag shows, so Baganator keeps that corner
--- for it (no other top-left widget on top of the tag), false otherwise.
function BagAddons.BaganatorUpdate(widget, details)
    local button = baganatorOwners[widget]
    if not button then return false end
    local shownID = type(details) == "table" and tonumber(details.itemID) or nil
    local ok, shown = pcall(drawBaganator, button, shownID)
    if not ok then
        logError("baganator", shown)
        return false
    end
    return shown == true
end

--- What Baganator itself says the button shows (its `BGR` details, read only): the item ID, or
--- false for an empty button, or nil when it doesn't say.
local function baganatorShown(button)
    local ok, details = pcall(rawget, button, "BGR")
    if not ok or type(details) ~= "table" then return nil end
    return tonumber(details.itemID) or false
end

local function redrawBaganator(wanted)
    for button in pairs(seen.baganator) do
        do
            local shownID = baganatorShown(button)
            local ok, err
            if shownID == false then
                ok, err = pcall(ns.Border.Clear, button) -- Baganator shows nothing there
            else
                ok, err = pcall(drawBaganator, button, shownID, wanted)
            end
            if not ok then logError("baganator", err) end
            -- One legend per backpack frame (single and category views are two frames).
            local backpack = baganatorSlot(button) and baganatorBackpack(button)
            if backpack and not baganatorLegends[backpack] then baganatorLegends[backpack] = makeLegend(backpack) end
        end
    end
    local text = BagAddons.On("baganator") and baganatorActive() and ns.BankAlt.LegendText() or ""
    for _, fs in pairs(baganatorLegends) do pcall(fs.SetText, fs, text) end
end

function BagAddons.InstallBaganator()
    if installed.baganator then return true end
    local api = baganatorAPI()
    if not api then return false end
    local ok, err = pcall(api.RegisterCornerWidget, BagAddons.BAGANATOR_LABEL, BagAddons.BAGANATOR_ID,
        BagAddons.BaganatorUpdate, BagAddons.BaganatorInit, { corner = "top_left", priority = 1 })
    if not ok then
        ns.Log.Add("bagaddons", "Baganator corner widget failed: %s", tostring(err))
        return false
    end
    installed.baganator = true
    -- After each layout pass: an emptied or reassigned slot gets no onUpdate.
    local registry = rawget(_G, "Baganator").CallbackRegistry
    if type(registry) == "table" and type(registry.RegisterCallback) == "function" then
        pcall(registry.RegisterCallback, registry, "ViewComplete", function()
            local okRedraw, errRedraw = pcall(redrawBaganator)
            if not okRedraw then logError("baganator", errRedraw) end
        end, baganatorOwner)
    end
    ns.Log.Add("bagaddons", "Baganator: tags and lock symbol registered (its settings, Icons, top left corner)")
    return true
end

-- Bagnon ---------------------------------------------------------------------------------------------

local function bagnonClass()
    local b = rawget(_G, "Bagnon")
    if type(b) ~= "table" then return nil end
    local ok, class = pcall(function() return b.ContainerItem end)
    if ok and type(class) == "table" and type(class.Update) == "function" then return class end
    return nil
end

local function bagnonLegend()
    if legends.bagnon then return legends.bagnon end
    local b = rawget(_G, "Bagnon")
    local frames = type(b) == "table" and b.Frames
    if type(frames) ~= "table" or type(frames.Get) ~= "function" then return nil end
    local ok, frame = pcall(frames.Get, frames, "inventory")
    -- Before it is built, Get returns the registry entry (a plain table, no CreateFontString).
    if not ok then return nil end
    return legendUnder("bagnon", frame)
end

local function drawBagnon(button, wanted)
    if not BagAddons.On("bagnon") then
        ns.Border.Clear(button)
        return
    end
    local okCached, cached = pcall(button.IsCached, button)
    local okBag, bag = pcall(button.GetBag, button)
    local okSlot, slot = pcall(button.GetID, button)
    if not (okCached and okBag and okSlot) or cached or type(bag) ~= "number" or type(slot) ~= "number" then
        ns.Border.Clear(button) -- another character's bags (Bagnon's offline view)
        return
    end
    local info = rawget(button, "info") -- read only: the item Bagnon shows on it
    local shownID = type(info) == "table" and tonumber(info.itemID) or nil
    ns.Border.DrawBagSlot(button, bag, slot, shownID, wanted)
end

--- The post-hook on Bagnon.ContainerItem.Update (self = the item button).
function BagAddons.BagnonUpdate(button)
    if type(button) ~= "table" then return end
    seen.bagnon[button] = true
    local ok, err = pcall(drawBagnon, button)
    if not ok then logError("bagnon", err) end
    if not legends.bagnon then setLegend("bagnon", bagnonLegend()) end
end

local function redrawBagnon(wanted)
    for button in pairs(seen.bagnon) do
        do
            local ok, err = pcall(drawBagnon, button, wanted)
            if not ok then logError("bagnon", err) end
        end
    end
    setLegend("bagnon", bagnonLegend())
end

function BagAddons.InstallBagnon()
    if installed.bagnon then return true end
    local class = bagnonClass()
    if not class then return false end
    if rawget(class, "__bindList") ~= nil then
        ns.Log.Add("bagaddons", "Bagnon built its buttons before Mailworthy loaded: no tags on them until /reload")
    end
    local ok, err = pcall(hooksecurefunc, class, "Update", BagAddons.BagnonUpdate)
    if not ok then
        ns.Log.Add("bagaddons", "Bagnon hook failed: %s", tostring(err))
        return false
    end
    installed.bagnon = true
    ns.Log.Add("bagaddons", "Bagnon: tags and lock symbol hooked (ContainerItem.Update)")
    return true
end

-- ArkInventory ---------------------------------------------------------------------------------------

local function arkAPI()
    local a = rawget(_G, "ArkInventory")
    local api = type(a) == "table" and a.API or nil
    if type(api) == "table" and type(api.ItemFrameUpdated) == "function" then return api end
    return nil
end

--- ArkInventory's location IDs whose bags are the game's containers (Bag 1, Bank 3, its Const).
local function arkContainerLocation(loc)
    local a = rawget(_G, "ArkInventory")
    local ids = type(a) == "table" and type(a.Const) == "table" and type(a.Const.Location) == "table"
        and a.Const.Location or {}
    return loc == (tonumber(ids.Bag) or 1) or loc == (tonumber(ids.Bank) or 3)
end

local function arkLegend()
    if legends.arkInventory then return legends.arkInventory end
    local a = rawget(_G, "ArkInventory")
    local ids = type(a) == "table" and type(a.Const) == "table" and type(a.Const.Location) == "table"
        and a.Const.Location or {}
    return legendUnder("arkInventory", rawget(_G, "ARKINV_Frame" .. tostring(tonumber(ids.Bag) or 1)))
end

local function drawArk(frame, loc, bagWindow, slot, wanted)
    local api = arkAPI()
    if not api or not BagAddons.On("arkInventory") or not arkContainerLocation(loc) or type(slot) ~= "number" then
        ns.Border.Clear(frame)
        return
    end
    local okOffline, offline = pcall(api.LocationIsOffline, loc)
    local okBag, bag = pcall(api.getBlizzardBagIdFromWindowId, loc, bagWindow)
    if not (okOffline and okBag) or offline ~= false or type(bag) ~= "number" then
        ns.Border.Clear(frame) -- another character's bags, or a bank away from the bank
        return
    end
    local okItem, i = pcall(api.ItemFrameItemTableGet, frame)
    local shownID = okItem and type(i) == "table" and ns.Border.LinkID(i.h) or nil
    ns.Border.DrawBagSlot(frame, bag, slot, shownID, wanted)
end

--- The post-hook on ArkInventory.API.ItemFrameUpdated(frame, loc_id, bag_id, slot_id).
function BagAddons.ArkUpdated(frame, loc, bagWindow, slot)
    if type(frame) ~= "table" then return end
    seen.arkInventory[frame] = { loc, bagWindow, slot }
    local ok, err = pcall(drawArk, frame, loc, bagWindow, slot)
    if not ok then logError("arkInventory", err) end
    if not legends.arkInventory then setLegend("arkInventory", arkLegend()) end
end

local function redrawArk(wanted)
    for frame, at in pairs(seen.arkInventory) do
        do
            local ok, err = pcall(drawArk, frame, at[1], at[2], at[3], wanted)
            if not ok then logError("arkInventory", err) end
        end
    end
    setLegend("arkInventory", arkLegend())
end

function BagAddons.InstallArkInventory()
    if installed.arkInventory then return true end
    local api = arkAPI()
    if not api then return false end
    local ok, err = pcall(hooksecurefunc, api, "ItemFrameUpdated", BagAddons.ArkUpdated)
    if not ok then
        ns.Log.Add("bagaddons", "ArkInventory hook failed: %s", tostring(err))
        return false
    end
    installed.arkInventory = true
    ns.Log.Add("bagaddons", "ArkInventory: tags and lock symbol hooked (API.ItemFrameUpdated)")
    return true
end

-- BetterBags ----------------------------------------------------------------------------------------

local function betterBagsAddon()
    local libStub = rawget(_G, "LibStub")
    if type(libStub) ~= "table" and type(libStub) ~= "function" then return nil end
    local okLib, ace = pcall(libStub, "AceAddon-3.0", true)
    if not okLib or type(ace) ~= "table" or type(ace.GetAddon) ~= "function" then return nil end
    local ok, addon = pcall(ace.GetAddon, ace, "BetterBags", true)
    return ok and type(addon) == "table" and addon or nil
end

local function betterBagsEvents()
    local addon = betterBagsAddon()
    if not addon or type(addon.GetModule) ~= "function" then return nil end
    local ok, events = pcall(addon.GetModule, addon, "Events", true)
    if ok and type(events) == "table" and type(events.RegisterMessage) == "function" then return events end
    return nil
end

local function betterBagsLegend()
    local addon = betterBagsAddon()
    local ok, frame = pcall(function() return addon.Bags.Backpack.frame end)
    if not ok then return nil end
    return legendUnder("betterBags", frame)
end

--- Draw one BetterBags decoration from its item (read only).
local function drawBetterBags(item, decoration, wanted)
    if not BagAddons.On("betterBags") or type(item) ~= "table" then
        ns.Border.Clear(decoration)
        return
    end
    local data = item.currentData
    local info = type(data) == "table" and data.itemInfo or nil
    -- Kind 2 is the guild bank (BetterBags Next): its "bagid" is a tab, not a container.
    if item.isFreeSlot or item.kind == 2 or type(data) ~= "table" or data.isItemEmpty
        or type(data.bagid) ~= "number" or type(data.slotid) ~= "number" then
        ns.Border.Clear(decoration)
        return
    end
    ns.Border.DrawBagSlot(decoration, data.bagid, data.slotid, type(info) == "table" and tonumber(info.itemID) or nil,
        wanted)
end

--- BetterBags' item/Updated (ctx, item, decoration).
function BagAddons.BetterBagsUpdated(_, item, decoration)
    if type(decoration) ~= "table" then return end
    seen.betterBags[decoration] = item
    local ok, err = pcall(drawBetterBags, item, decoration)
    if not ok then logError("betterBags", err) end
    if not legends.betterBags then setLegend("betterBags", betterBagsLegend()) end
end

--- BetterBags' item/Clearing (ctx, item, decoration): the button goes back to its pool.
function BagAddons.BetterBagsClearing(_, _, decoration)
    if type(decoration) ~= "table" then return end
    seen.betterBags[decoration] = nil
    local ok, err = pcall(ns.Border.Clear, decoration)
    if not ok then logError("betterBags", err) end
end

local function redrawBetterBags(wanted)
    for decoration, item in pairs(seen.betterBags) do
        do
            local ok, err = pcall(drawBetterBags, item, decoration, wanted)
            if not ok then logError("betterBags", err) end
        end
    end
    setLegend("betterBags", betterBagsLegend())
end

function BagAddons.InstallBetterBags()
    if installed.betterBags then return true end
    local events = betterBagsEvents()
    if not events then return false end
    local ok, err = pcall(events.RegisterMessage, events, "item/Updated", BagAddons.BetterBagsUpdated)
    if ok then ok, err = pcall(events.RegisterMessage, events, "item/Clearing", BagAddons.BetterBagsClearing) end
    -- After each bag draw: a button BetterBags drew empty (or reused for an empty slot) sends no
    -- item/Updated, so its tag and glow are cleared here from its item's current data.
    -- bags/DesignChanged: the classic / Next switch replaces the backpack and draws it without a
    -- draw-done message; the legend moves to the new frame at once (Codex review).
    for _, done in ipairs({ "bags/Draw/Backpack/Done", "bags/Draw/Bank/Done", "bags/DesignChanged" }) do
        if ok then
            ok, err = pcall(events.RegisterMessage, events, done, function()
                local okRedraw, errRedraw = pcall(redrawBetterBags)
                if not okRedraw then logError("betterBags", errRedraw) end
            end)
        end
    end
    if not ok then
        ns.Log.Add("bagaddons", "BetterBags messages failed: %s", tostring(err))
        return false
    end
    installed.betterBags = true
    ns.Log.Add("bagaddons", "BetterBags: tags and lock symbol on its item/Updated messages")
    return true
end

-- ControllerForever ----------------------------------------------------------------------------------

--- Its window kit and the ID of its bags window, or nil (not loaded, or its Bags part is off).
local function cfKit()
    local cf = rawget(_G, "ControllerForever")
    if type(cf) ~= "table" or type(cf.Inv) ~= "table" then return nil end
    local kit = cf.Kit
    if type(kit) ~= "table" or type(kit.refresh) ~= "function" or type(kit.live) ~= "table" then return nil end
    return kit, cf.Inv.ID
end

local function cfWindow()
    local kit, id = cfKit()
    local inst = kit and id ~= nil and kit.live[id]
    return type(inst) == "table" and inst or nil
end

--- fn(grid) for each of the window's grids that show live slots (the full or the simple one, the bank's two).
local function eachCFGrid(inst, fn)
    local bank = type(inst.bankGrids) == "table" and inst.bankGrids or {}
    local done = {}
    for _, grid in pairs({ a = inst.grid, b = inst.fullGrid, c = inst.simpleGrid, d = bank.bank, e = bank.bags }) do
        if type(grid) == "table" and type(grid.buttons) == "table" and not done[grid] then
            done[grid] = true
            fn(grid)
        end
    end
end

local cfDrawn = setmetatable({}, weak) -- tile button -> the tile it was last tagged for
local cfSwapped = setmetatable({}, weak) -- tile button -> its item's `crNow` then (see drawCF)
local cfStamp -- the tags' scan those tags came from
local cfHooked = setmetatable({}, weak) -- its grid class, once its draw is hooked

local function clearCF()
    for button in pairs(seen.controllerForever) do pcall(ns.Border.Clear, button) end
    for _, t in ipairs({ seen.controllerForever, cfDrawn }) do for k in pairs(t) do t[k] = nil end end
    setLegend("controllerForever", legends.controllerForever)
end

--- Tag a grid's tiles that changed since they were last tagged. In a fight its tiles keep their places: one
--- whose slot got another item shows that item, still under the old one's ID, with a new `item.crNow` at each
--- change (its fight.refreshTiles; Codex review, 2026-12-28). What it shows then is what is in the slot.
local function drawCF(inst, grid, wanted)
    if not BagAddons.On("controllerForever") then
        if next(seen.controllerForever) then clearCF() end
        return
    end
    local stamp, fresh = ns.BankAlt.Stamp(), false
    if stamp ~= cfStamp then
        cfStamp = stamp
        for button in pairs(cfDrawn) do cfDrawn[button] = nil end
    end
    for _, button in ipairs(grid.buttons) do
        local tile = button.tile
        local item = type(tile) == "table" and type(tile.item) == "table" and tile.item or nil
        local swapped = item and item.crNow or nil
        if tile == nil then
            if cfDrawn[button] then
                ns.Border.Clear(button)
                cfDrawn[button] = nil
            end
        elseif cfDrawn[button] ~= tile or cfSwapped[button] ~= swapped then
            seen.controllerForever[button] = true
            -- Without an item: the empty slots' count, a bank bag slot.
            if item and type(item.bag) == "number" and type(item.slot) == "number" then
                ns.Border.DrawBagSlot(button, item.bag, item.slot, not swapped and tonumber(item.itemID) or nil, wanted)
            else
                ns.Border.Clear(button)
            end
            cfDrawn[button], cfSwapped[button], fresh = tile, swapped, true
        end
    end
    if fresh then setLegend("controllerForever", legendUnder("controllerForever", inst.frame)) end
end

--- The post-hook on its grids' draw: other windows of its (Auction House, item picker) draw with it too, and
--- it readies the closed bags window for the next fight; opening that one draws it again.
function BagAddons.ControllerForeverDrawn(drawn)
    local inst = cfWindow()
    if not inst or not inst.open then return end
    local ok, err = pcall(eachCFGrid, inst, function(grid)
        if grid == drawn then drawCF(inst, grid) end
    end)
    if not ok then logError("controllerForever", err) end
end

--- The post-hook on Kit.refresh, until the bags window has drawn once: its grids' class is known then.
function BagAddons.ControllerForeverRefreshed(shown)
    if next(cfHooked) or type(shown) ~= "table" or shown ~= cfWindow() then return end
    local ok, err = pcall(eachCFGrid, shown, function(grid)
        local meta = getmetatable(grid)
        local class = type(meta) == "table" and meta.__index
        if type(class) == "table" and type(rawget(class, "draw")) == "function" and not cfHooked[class] then
            hooksecurefunc(class, "draw", BagAddons.ControllerForeverDrawn)
            cfHooked[class] = true
        end
        drawCF(shown, grid)
    end)
    if not ok then logError("controllerForever", err) end
end

--- Everything on screen again. A closed window's tiles are only forgotten: opening it draws every one.
local function redrawCF(wanted)
    for button in pairs(cfDrawn) do cfDrawn[button] = nil end
    local inst = cfWindow()
    if not BagAddons.On("controllerForever") then return clearCF() end
    if not inst or not inst.open then return end
    local ok, err = pcall(eachCFGrid, inst, function(grid) drawCF(inst, grid, wanted) end)
    if not ok then logError("controllerForever", err) end
end

function BagAddons.InstallControllerForever()
    if installed.controllerForever then return true end
    local kit = cfKit()
    if not kit then return false end
    local ok, err = pcall(hooksecurefunc, kit, "refresh", BagAddons.ControllerForeverRefreshed)
    if not ok then
        ns.Log.Add("bagaddons", "ControllerForever hook failed: %s", tostring(err))
        return false
    end
    installed.controllerForever = true
    ns.Log.Add("bagaddons", "ControllerForever: tags and lock symbol hooked (its bags window)")
    return true
end

-- All of them -------------------------------------------------------------------------------------------

local INSTALL = { baganator = BagAddons.InstallBaganator, bagnon = BagAddons.InstallBagnon,
    arkInventory = BagAddons.InstallArkInventory, betterBags = BagAddons.InstallBetterBags,
    controllerForever = BagAddons.InstallControllerForever }

function BagAddons.Install()
    for _, key in ipairs(BagAddons.LIST) do
        if not installed[key] and BagAddons.On(key) then INSTALL[key]() end
    end
end

function BagAddons.Installed(key) return installed[key] == true end

--- Border.RefreshAll's refresher: redraw every shown button of the installed addons (lock changes,
--- the Mailworthy window opening or closing, bag updates, new prices).
function BagAddons.RefreshAll(wanted)
    if installed.baganator then
        redrawBaganator(wanted)
        local api = baganatorAPI()
        if api and type(api.RequestItemButtonsRefresh) == "function" then pcall(api.RequestItemButtonsRefresh) end
    end
    if installed.bagnon then redrawBagnon(wanted) end
    if installed.arkInventory then redrawArk(wanted) end
    if installed.betterBags then redrawBetterBags(wanted) end
    if installed.controllerForever then redrawCF(wanted) end
end

local function loaded(name)
    local addons = rawget(_G, "C_AddOns")
    local isLoaded = type(addons) == "table" and addons.IsAddOnLoaded or rawget(_G, "IsAddOnLoaded")
    if type(isLoaded) ~= "function" then return nil end
    local ok, yes = pcall(isLoaded, name)
    return ok and yes and true or false
end

local function version(name)
    local addons = rawget(_G, "C_AddOns")
    local get = type(addons) == "table" and addons.GetAddOnMetadata or rawget(_G, "GetAddOnMetadata")
    if type(get) ~= "function" then return nil end
    local ok, v = pcall(get, name, "Version")
    return ok and v or nil
end

local PRESENT = { baganator = baganatorAPI, bagnon = bagnonClass, arkInventory = arkAPI, betterBags = betterBagsEvents,
    controllerForever = cfKit }

-- Bank windows ---------------------------------------------------------------------------------------
-- A bag addon that replaces the bags replaces the bank too, so the bank dock (BankDock.lua) had no window
-- to sit beside (operator, 2026-11-29: "is the new bank dock not compatible with bagonator's bank view?").
-- What each does to the game's BankFrame, read in its source the same day:
--   * Baganator (870) hides it for good (ViewManagement/Initialize.lua, HideDefaultBank: Hide, then
--     SetParent to a hidden frame): BankFrame:IsShown() is false, and the dock's check never passed;
--   * Bagnon (12.1.14, BagBrother core/features/uiOverrides.lua), BetterBags (core/init.lua) and
--     ArkInventory (Core/ArkInventory.lua, BlizzardAPIHook; a 3.12.16 alpha snapshot, not its Forever
--     release) leave it shown and put it under a hidden parent: IsShown() true, IsVisible() false.
-- Here: the window such an addon shows as the bank, read only (a lookup and IsVisible, both pcall'd). It
-- is NOT proof that a bank is open: Baganator's, Bagnon's and ArkInventory's also open away from a banker,
-- on a bank the addon remembers. BankDock asks the game for that (its own event and C_Bank.CanUseBank).

local function visible(f)
    if type(f) ~= "table" or type(f.IsVisible) ~= "function" then return false end
    local ok, yes = pcall(f.IsVisible, f)
    return ok and yes == true
end

-- Baganator: "Baganator_SingleViewBankViewFrame<skin>" / "Baganator_CategoryViewBankViewFrame<skin>",
-- one pair per skin it has shown (SetupBankView), each name put in UISpecialFrames: found there, so the
-- skin's key and the view type (its settings) needn't be known. Hiding the view closes the bank
-- (BankView.lua, OnHide: C_Bank.CloseBankFrame).
local function baganatorBankView()
    if baganatorAPI() == nil and loaded("Baganator") ~= true then return nil end
    local special = rawget(_G, "UISpecialFrames")
    if type(special) ~= "table" then return nil end
    for _, name in ipairs(special) do
        if type(name) == "string" and name:find("^Baganator_%a+ViewBankViewFrame") then
            local f = rawget(_G, name)
            if visible(f) then return f end
        end
    end
    return nil
end

-- Bagnon: its frame registry, `Bagnon.Frames:Get("bank")` (core/api/frames.lua): a plain table until the
-- bank frame is built at the first bank visit, a frame (`[0]`) after.
local function bagnonBankView()
    local b = rawget(_G, "Bagnon")
    if type(b) ~= "table" then return nil end
    local frames = b.Frames
    if type(frames) ~= "table" or type(frames.Get) ~= "function" then return nil end
    local f = frames:Get("bank")
    return type(f) == "table" and f[0] ~= nil and visible(f) and f or nil
end

-- ArkInventory: "ARKINV_Frame<location>", the bank's location from its Const (3), as its bags' is for the legend.
local function arkBankView()
    local a = rawget(_G, "ArkInventory")
    if type(a) ~= "table" then return nil end
    local ids = type(a.Const) == "table" and type(a.Const.Location) == "table" and a.Const.Location or {}
    local f = rawget(_G, "ARKINV_Frame" .. tostring(tonumber(ids.Bank) or 3))
    return visible(f) and f or nil
end

-- BetterBags: `addon.Bags.Bank.frame` (core/bagsystem.lua; nil with its Enable Bank Bags off), as
-- `addon.Bags.Backpack.frame` is for the legend.
local function betterBagsBankView()
    local addon = betterBagsAddon()
    if not addon then return nil end
    local f = addon.Bags.Bank.frame
    return visible(f) and f or nil
end

local BANK_VIEW = { baganator = baganatorBankView, bagnon = bagnonBankView, arkInventory = arkBankView,
    betterBags = betterBagsBankView }

--- The bank window a bag addon shows right now: the frame and the addon's name, or nil (none of them
--- loaded, none of their bank windows on screen, or an addon whose bank window isn't known here).
function BagAddons.BankView()
    for _, key in ipairs(BagAddons.LIST) do
        local find = BANK_VIEW[key]
        if find then
            local ok, f = pcall(find) -- an error: that addon has no bank window to find (its bank is off)
            if ok and f then return f, BagAddons.NAME[key] end
        end
    end
    return nil
end

--- /mw report: one line per bag addon.
function BagAddons.ReportLines()
    local lines = {}
    for _, key in ipairs(BagAddons.LIST) do
        local name = BagAddons.NAME[key]
        local present = PRESENT[key]() ~= nil or loaded(name) == true
        local text
        if not present then
            text = "not loaded"
        else
            local v = version(name)
            text = string.format("%s, switch %s=%s, %s, %d button(s) seen, %d error(s)%s",
                v and ("v" .. tostring(v)) or "loaded", BagAddons.FEATURE[key],
                ns.Features.On(BagAddons.FEATURE[key]) and "on" or "off",
                installed[key] and "hooked" or "not hooked", count(seen[key]), errors[key],
                (legends[key] or (key == "baganator" and next(baganatorLegends))) and ", legend shown under its bags"
                    or "")
        end
        lines[#lines + 1] = "bag addon: " .. name .. " " .. text
    end
    return lines
end

ns.Border.AddRefresher(function(wanted) BagAddons.RefreshAll(wanted) end)

-- At our ADDON_LOADED (after Core's Init): before Bagnon builds its buttons. PLAYER_LOGIN again for
-- an addon loaded after us (Install is idempotent). ControllerForever's Bags part is an addon of its own: also
-- when that loads later in the session.
ns.On("ADDON_LOADED", function(name)
    if name == ns.NAME then BagAddons.Install() end
    if name == "ControllerForever_Bags" and BagAddons.On("controllerForever") then BagAddons.InstallControllerForever() end
end)
ns.On("PLAYER_LOGIN", function() BagAddons.Install() end)
