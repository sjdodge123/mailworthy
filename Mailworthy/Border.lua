-- A lock on locked items in the bags: the game's own padlock in the icon's bottom left corner, the icon a little
-- dimmed (operator, 2026-12-26: "replace the blue highlight around the border with the lock symbol from our demo";
-- before, the quest-item border tinted blue; 2026-12-28, over the whole icon until then: "needs to be a bit smaller
-- and not take up the entire in-game icon makes it hard to visually see what im looking at"). A bank-pinned item
-- (Pins.lua) glows: that border in its destination's colour
-- (Palette.lua, the same as its tag and its chip: BA green, BH teal; a lock wins on an item that is both, and its
-- tooltip says so).
-- Textures are created on the game's bag item buttons (CreateTexture isn't
-- hooked by smart navigation and
-- textures aren't returned by GetChildren, so its button scan never sees them)
-- and kept in our own weak table: no field is ever written on a Blizzard frame.
-- Buttons are pooled, so every refresh recomputes from GetBagID / GetID.
-- Refreshed by a post-hook on each container frame's UpdateItems (combined bags
-- and the individual bag frames; the bag addons' buttons through BagAddons.lua and
-- Border.AddRefresher), whenever a lock changes, and when the Mailworthy
-- window shows or hides: the glow shows only while that window is open at the
-- mailbox, the lock's symbol and a pin's glow alike (operator, 2026-11-07: "only when looking at the mailbox with the addon
-- open"; before, any open mailbox lit it, and a CurseForge user, 2026-10-21, found
-- the blue hue all the time noise), unless the "glow everywhere" setting is on.
-- Elsewhere a fresh lock (Alt+click, L3) still glows for FLASH seconds on every
-- stack of that item, so the player sees it worked (operator, 2026-10-21).
-- Hovering a locked or glowing item says why: a tooltip line through
-- TooltipDataProcessor (like the bank alt lines), only while the glow shows.
local _, ns = ...

local Border = {}
ns.Border = Border

-- The padlock Blizzard draws over a bank bag slot that isn't bought (Forever's Camelot/BankFrame.xml, setAllPoints);
-- a client without that atlas gets the group finder's (Blizzard_GroupFinder/Shared/LFGFrame.lua).
Border.LOCK_ATLAS = "bankslot-icon-lock"
Border.LOCK_TEXTURE = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK"
Border.LOCK_SHADE = 0.2 -- how dark the icon goes under it
-- Its size, as a share of the icon's (never under LOCK_LEAST pixels: a shelf's icons are 19), and how far of that the
-- art's own empty margin hangs out of the corner. That corner is the free one: a tag has the top left, the item's
-- count the bottom right.
Border.LOCK_SIZE, Border.LOCK_LEAST, Border.LOCK_OUT = 0.6, 14, { 7 / 54, 3 / 54 }

-- A pin's glow: the quest-item border Blizzard draws on bag slots (TEXTURE_ITEM_QUEST_BORDER),
-- desaturated and tinted, plus an additive copy.
Border.TEXTURE = "Interface\\ContainerFrame\\UI-Icon-QuestBorder"
Border.COLOR = { 0.3, 0.65, 1 } -- the lock's blue, for its line in a tooltip
Border.GLOW_ALPHA = 0.7
Border.FLASH = 3 -- seconds a fresh lock glows away from the mailbox

local borders = setmetatable({}, { __mode = "k" }) -- button -> { textures }
local locks = setmetatable({}, { __mode = "k" }) -- button -> { shade, padlock }
local frames = {}
local flashes = { lock = {}, pin = {} } -- kind -> itemID -> GetTime() until which a fresh lock / pin glows anyway
local decorators = {} -- fn(button, bag, slot): more per-slot drawing (bank alt tags)

--- Draw more on every bag button after each refresh (same hooks, same rules).
function Border.AddDecorator(fn) table.insert(decorators, fn) end

--- Pin a texture or font string of ours on someone else's button at `alpha` (default 1): a skin
--- that fades every region of an item button it doesn't know (EllesmereUI through Baganator's
--- "Ellesmere UI" theme: SetAlpha(0) when it skins the button, again on every restrip; issue #89)
--- leaves it alone. The field is written on our own region, never on the button.
function Border.HoldAlpha(region, alpha)
    region:SetAlpha(alpha or 1)
    region.SetAlpha = function() end
    return region
end

--- The lock's two textures over `over` (an icon; default the whole button): a shade above the icon and under the
--- item's count, and the padlock in its corner. Hidden until Border.ShowMark. The boards' rows use it too (Board.lua).
function Border.LockMark(button, over)
    local shade = button:CreateTexture(nil, "ARTWORK", nil, 1)
    shade:SetColorTexture(0, 0, 0, Border.LOCK_SHADE)
    local lock = button:CreateTexture(nil, "OVERLAY", nil, 6)
    if not ns.Util.Atlas(lock, Border.LOCK_ATLAS) then lock:SetTexture(Border.LOCK_TEXTURE) end
    shade:SetAllPoints(over or button)
    for _, tex in ipairs({ shade, lock }) do
        Border.HoldAlpha(tex)
        tex:Hide()
    end
    return { shade, lock, over = over or button }
end

--- Pure: the padlock's size on an icon `width` wide.
function Border.LockSize(width) return math.max(Border.LOCK_LEAST, math.floor(Border.LOCK_SIZE * width + 0.5)) end

--- Show or hide a mark's textures. The padlock is sized as it shows: a bag addon may resize its buttons.
function Border.ShowMark(mark, shown)
    if shown then
        local ok, width = pcall(function() return tonumber((mark.over:GetWidth())) end) -- (another addon's button)
        local size = Border.LockSize(ok and width and width > 0 and width or 37)
        mark[2]:SetSize(size, size)
        mark[2]:ClearAllPoints()
        mark[2]:SetPoint("BOTTOMLEFT", mark.over, "BOTTOMLEFT", -size * Border.LOCK_OUT[1], -size * Border.LOCK_OUT[2])
    end
    for _, tex in ipairs(mark) do if shown then tex:Show() else tex:Hide() end end
end

--- The lock on any item button, created once, kept in our own weak table; shown or hidden.
function Border.ShowLock(button, shown)
    if not shown and not locks[button] then return end
    locks[button] = locks[button] or Border.LockMark(button)
    Border.ShowMark(locks[button], shown)
end

--- Is the lock drawn on this button now? For specs.
function Border.LockShown(button)
    local mark = locks[button]
    return mark ~= nil and mark[1]:IsShown() and mark[2]:IsShown()
end

--- A pin's glow for any button (ours or the game's bag buttons), created once,
--- kept in our own weak table.
function Border.Glow(button)
    local set = borders[button]
    if set then return set end
    set = {}
    for i, blend in ipairs({ "BLEND", "ADD" }) do
        local tex = button:CreateTexture(nil, "OVERLAY", nil, 6 + i - 1)
        tex:SetTexture(Border.TEXTURE)
        tex:SetAllPoints()
        tex:SetDesaturated(true)
        tex:SetBlendMode(blend)
        Border.HoldAlpha(tex, blend == "ADD" and Border.GLOW_ALPHA or 1)
        tex:Hide()
        set[i] = tex
    end
    borders[button] = set
    return set
end

--- Show the glow in `color`, or hide it.
function Border.Show(button, shown, color)
    if not shown and not borders[button] then return end
    for _, tex in ipairs(Border.Glow(button)) do
        if shown then
            tex:SetVertexColor(color[1], color[2], color[3])
            tex:Show()
        else
            tex:Hide()
        end
    end
end

--- Is this item pinned (Pins.lua: bank or vendor)?
local function pinned(itemID)
    return itemID ~= nil and ns.Pins ~= nil and ns.Pins.Kind(itemID) ~= nil
end

--- Is the Mailworthy window open? It lives under the mail frame's tabs, so it is visible only
--- at a mailbox (IsVisible: hidden with its tab or with the mailbox, its own shown flag stays).
function Border.WindowOpen()
    local window = ns.MailWindow and ns.MailWindow.Frame and ns.MailWindow.Frame()
    if type(window) ~= "table" or type(window.IsVisible) ~= "function" then return false end
    local ok, visible = pcall(window.IsVisible, window)
    return ok and visible == true
end

--- Should locked items show their lock, and pinned ones glow, in the bags right now?
function Border.Wanted()
    return ns.Features.On("slotBorder") and (Border.WindowOpen() or ns.Config.Flag("glowEverywhere"))
end

local function now()
    local ok, t = pcall(GetTime)
    return ok and tonumber(t) or 0
end

--- Is this item in its feedback flash (locked moments ago, away from the mailbox)?
function Border.Flashing(itemID)
    if itemID == nil then return false end
    for _, list in pairs(flashes) do
        local until_ = list[itemID]
        if until_ ~= nil and now() < until_ then return true end
    end
    return false
end

--- Start (on) or end a lock's or a pin's flash: each its own, so one never ends the other's.
local function flash(kind, itemID, on)
    local list = flashes[kind]
    list[itemID] = nil
    if on and ns.Features.On("slotBorder") and not Border.Wanted() then
        list[itemID] = now() + Border.FLASH
        local after = C_Timer and C_Timer.After
        if type(after) == "function" then
            pcall(after, Border.FLASH, function()
                if list[itemID] ~= nil and now() >= list[itemID] then
                    list[itemID] = nil
                    Border.RefreshAll()
                end
            end)
        end
    end
    Border.RefreshAll()
end

--- A lock changed: a new lock away from the mailbox flashes for FLASH seconds. A new pin too
--- (Border.OnPinChanged).
function Border.OnLockChanged(itemID, locked)
    if itemID == nil then return Border.RefreshAll() end -- several at once (Locks.SetItems)
    flash("lock", itemID, locked)
end

--- A pin changed (Pins.OnChanged): a new pin flashes green as a new lock shows its symbol a moment.
function Border.OnPinChanged(itemID, kind)
    if itemID == nil then return end
    flash("pin", itemID, kind ~= nil)
end

--- Why an item has the lock. The controller's key is the game's own icon for the left stick press, so
--- it reads L3 on a PlayStation controller and LS on an Xbox one (Gamepad.Glyph).
function Border.Tooltip()
    return "Locked in Mailworthy: it stays in your bags and is never mailed. "
        .. "Alt+click it (" .. ns.Gamepad.Glyph(ns.Gamepad.STICK_LEFT_PRESS, 14) .. " on a controller) to unlock."
end

--- Why a pinned item glows (R3 / RS by the player's controller, like the lock's line): where this
--- character banks it (`where`: Pins.BANK / Pins.HERE), and, when it stays for a reason that beats
--- any pin (`stays`: soulbound, a quest's...), that instead.
function Border.PinTooltip(where, stays)
    local unpin = " Ctrl+Alt+click it (" .. ns.Gamepad.Glyph(ns.Gamepad.STICK_RIGHT_PRESS, 14) .. " on a controller) to unpin."
    if stays then return "Pinned in Mailworthy, but it stays: " .. tostring(stays) .. ", which a pin can't change." .. unpin end
    if where == ns.Pins.VENDOR then
        return "Pinned in Mailworthy (V): it stays for the vendor, never mailed; the vendor window sells it." .. unpin
    end
    if where == ns.Pins.SELL then
        return "Pinned in Mailworthy (AH): it goes to your bank alt to be sold, every time." .. unpin
    end
    if where == ns.Pins.HERE then
        return "Pinned in Mailworthy (BH): it stays on this character, to bank here ("
            .. tostring(ns.Pins.WHY[ns.Pins.HereBecause()] or "you chose that for it") .. ")." .. unpin
    end
    return "Pinned in Mailworthy (BA): Send mails it to your bank alt every time." .. unpin
end

--- Pure: the short pin line (Settings: Item tooltips: short), by where the pin banks it.
function Border.ShortPinTooltip(where, stays)
    if stays then return "Pinned in Mailworthy, but it stays: " .. tostring(stays) .. "." end
    local letters = where == ns.Pins.VENDOR and "V" or where == ns.Pins.HERE and "BH"
        or where == ns.Pins.SELL and "AH" or "BA"
    return "Pinned in Mailworthy (" .. letters .. ")."
end

--- The tooltip line that says why an item is marked and its colour, or nil when it isn't (or
--- the player turned item tooltips off: Config.Tooltips). "short": one sentence, no how-to.
function Border.TooltipLine(itemID)
    if itemID == nil or not ns.Features.On("slotBorder") then return nil end
    if not (Border.Wanted() or Border.Flashing(itemID)) then return nil end
    local size = ns.Config.Tooltips()
    if size == "off" then return nil end
    if ns.Locks.IsItemLocked(itemID) then
        if size == "short" then return "Locked in Mailworthy.", Border.COLOR end
        return Border.Tooltip() .. (pinned(itemID) and " It is pinned too: the lock wins while it lasts." or ""), Border.COLOR
    end
    if pinned(itemID) then
        -- A hard keep (soulbound, a quest's, ...) beats the pin: the glow says why nothing happens.
        local item = ns.BankAlt and ns.BankAlt.ItemFor and ns.BankAlt.ItemFor(itemID)
        local r = item and item.result
        local stays = r and not r.pinned and not r.sellPin and ns.Valuation.HardKeep(r) and r.reason or nil
        local text = size == "short" and Border.ShortPinTooltip(ns.Pins.Effective(itemID), stays)
            or Border.PinTooltip(ns.Pins.Effective(itemID), stays)
        return text, ns.Pins.Palette(itemID).fg
    end
    return nil
end

local function onTooltip(tooltip, data)
    if tooltip ~= rawget(_G, "GameTooltip") then return end
    local id = type(data) == "table" and tonumber(data.id) or nil
    -- A row of the Mailworthy window says it itself ("Click to unlock": MailWindow.TooltipLines).
    if id and ns.MailWindow and ns.MailWindow.TooltipItem(tooltip) == id then return end
    local line, color = Border.TooltipLine(id)
    if not line then return end
    tooltip:AddLine(line, color[1], color[2], color[3], true)
end

function Border.InstallTooltip()
    local processor, enum = rawget(_G, "TooltipDataProcessor"), rawget(_G, "Enum")
    local itemType = type(enum) == "table" and type(enum.TooltipDataType) == "table" and enum.TooltipDataType.Item
    if type(processor) ~= "table" or type(processor.AddTooltipPostCall) ~= "function" or itemType == nil then
        ns.Log.Add("border", "TooltipDataProcessor missing: no lock tooltip line")
        return false
    end
    local ok, err = pcall(processor.AddTooltipPostCall, itemType, function(tooltip, data)
        local okLine, errLine = pcall(onTooltip, tooltip, data)
        if not okLine then ns.Log.Caught("border", "tooltip error: %s", tostring(errLine)) end
    end)
    ns.Log.Add("border", "lock tooltip line %s", ok and "installed" or ("failed: " .. tostring(err)))
    return ok
end

--- Every button of one container frame. Forever's EnumerateValidItems (BaseContainerFrameMixin)
--- runs to GetBagSize() and yields `index, Items[index]` even when that button is nil: the
--- combined bags' size counts every bag's slots, Items only the buttons laid out so far (v0.22.0
--- logged "Border.lua:113: attempt to index local 'button'" at every login). Missing buttons are
--- skipped; the ones after them are still drawn.
function Border.RefreshFrame(frame)
    if type(frame) ~= "table" or type(frame.EnumerateValidItems) ~= "function" then return end
    local ok, iter, state, start = pcall(frame.EnumerateValidItems, frame)
    if not ok or type(iter) ~= "function" then return end
    local wanted = Border.Wanted()
    for _, button in iter, state, start do
        if type(button) == "table" then
            local okBag, bag = pcall(button.GetBagID, button)
            local okSlot, slot = pcall(button.GetID, button)
            Border.RefreshButton(button, okBag and okSlot and bag or nil, okBag and okSlot and slot or nil, nil,
                wanted)
        end
    end
end

--- The one drawing helper for any item button (Blizzard's bags, the bag addons in BagAddons.lua,
--- Auctionator's views): the lock or a pin's glow (by `itemID`, else the item at bag / slot) and the
--- decorators (BankAlt's AH / B / DE / V tag), all kept in our own weak tables keyed by button.
--- `bag` / `slot` may be nil (a view with no bag slot): decorators then find the item by `link`,
--- then `itemID`. Called with only `button`, it clears everything we drew on that button.
function Border.RefreshButton(button, bag, slot, itemID, wanted, link)
    if wanted == nil then wanted = Border.Wanted() end
    if ns.Features.On("slotBorder") then
        if itemID == nil and bag ~= nil and slot ~= nil then
            local info = ns.Locks.ItemAt(bag, slot)
            itemID = info and info.itemID
        end
        local locked = itemID ~= nil and ns.Locks.IsItemLocked(itemID)
        local pin = not locked and pinned(itemID)
        local lit = (locked or pin) and (wanted or Border.Flashing(itemID))
        Border.ShowLock(button, locked and lit)
        Border.Show(button, pin and lit, pin and ns.Pins.Palette(itemID).fg)
    end
    for _, fn in ipairs(decorators) do
        local okDecorate, err = pcall(fn, button, bag, slot, itemID, link)
        if not okDecorate then ns.Log.Caught("border", "decorator error: %s", tostring(err)) end
    end
end

--- Clear the lock, the glow and every decorator on a button (an empty slot, another character's bags).
function Border.Clear(button)
    Border.RefreshButton(button, nil, nil, nil, false, nil)
end

--- Pure: the item ID in an item link, or nil.
function Border.LinkID(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

--- A bag addon's button for a live bag slot: draw what is in that slot now. `shownID` is the item
--- the addon says the button shows (nil when it didn't say): when the slot holds something else
--- (a recycled button drawn before the addon caught up, another character's bags laid over the
--- same slot numbers) or nothing, the button is cleared instead. Returns the drawn item's ID.
function Border.DrawBagSlot(button, bag, slot, shownID, wanted)
    local info = bag ~= nil and slot ~= nil and ns.Locks.ItemAt(bag, slot) or nil
    local itemID = info and tonumber(info.itemID)
    if itemID == nil or (shownID ~= nil and shownID ~= itemID) then
        Border.Clear(button)
        return nil
    end
    Border.RefreshButton(button, bag, slot, itemID, wanted, info.hyperlink)
    return itemID
end

local refreshers = {} -- fn(wanted): redraw the buttons another bag view keeps (BagAddons)

--- Run `fn(wanted)` on every RefreshAll, after the game's bags.
function Border.AddRefresher(fn) table.insert(refreshers, fn) end

--- Whether a container frame is closed: nothing on it to redraw. Opening one redraws it anyway:
--- ContainerFrame_GenerateFrame -> Update -> AddItemsForRefresh -> UpdateItems (Forever's
--- ContainerFrame.lua), which our hook follows.
local function closed(frame)
    if type(frame.IsShown) ~= "function" then return false end
    local ok, shown = pcall(frame.IsShown, frame)
    return ok and shown == false
end

--- Redraw every open bag frame. Closed ones are skipped: on the bank alt each redraw re-reads
--- every slot and its tags re-evaluate the bags, and it runs at every bag update and every
--- Auctionator database update during a scan (BugGrabber via rl-companion, 2026-11-07: 37 calls
--- from Auctionator's incremental scan in one session).
function Border.RefreshAll()
    for _, frame in ipairs(frames) do
        if not closed(frame) then Border.RefreshFrame(frame) end
    end
    local wanted
    for _, fn in ipairs(refreshers) do
        if wanted == nil then wanted = Border.Wanted() end
        local ok, err = pcall(fn, wanted)
        if not ok then ns.Log.Caught("border", "refresher error: %s", tostring(err)) end
    end
end

local function containerFrames()
    local list = {}
    local combined = rawget(_G, "ContainerFrameCombinedBags")
    if type(combined) == "table" then list[#list + 1] = combined end
    local container = rawget(_G, "ContainerFrameContainer")
    for _, frame in ipairs(type(container) == "table" and type(container.ContainerFrames) == "table"
        and container.ContainerFrames or {}) do
        list[#list + 1] = frame
    end
    return list
end

function Border.Install()
    -- The hooks serve the lock, a pin's glow and the bank alt tags: either switch keeps them.
    if not ns.Features.On("slotBorder") and not ns.Features.On("bankAltTags") then
        ns.Log.Add("border", "slot border and bank alt tags off (/mw feature slotBorder on, then /reload)")
        return
    end
    local hooked = 0
    for _, frame in ipairs(containerFrames()) do
        if type(frame.UpdateItems) == "function" then
            local ok = pcall(hooksecurefunc, frame, "UpdateItems", function(self)
                local okRefresh, err = pcall(Border.RefreshFrame, self)
                if not okRefresh then ns.Log.Caught("border", "refresh error: %s", tostring(err)) end
            end)
            if ok then
                hooked = hooked + 1
                frames[#frames + 1] = frame
            end
        end
    end
    if ns.Features.On("slotBorder") then Border.InstallTooltip() end
    ns.Locks.OnChanged(Border.OnLockChanged)
    ns.Pins.OnChanged(Border.OnPinChanged)
    ns.Log.Add("border", "UpdateItems hooked on %d container frames", hooked)
end

ns.On("PLAYER_LOGIN", function() Border.Install() end)
-- MailWindow refreshes the glow when its window shows or hides; the mailbox closing hides it.
ns.On("MAIL_CLOSED", function() Border.RefreshAll() end)
