-- Mailworthy's own controller bindings. They never touch Blizzard's controller UI.
--
-- Each binding is SetOverrideBindingClick(our frame, true, key, our button):
-- it writes no Blizzard Lua table. alpha1 wrote Triangle into the mail
-- window's footer and tainted gamepad input game-wide; this mechanism carried
-- Triangle through alpha3/alpha4 without one blocked action. A watcher checks
-- every 0.1 s which set is wanted, from read-only state
-- (FrameControlsManager:GetActiveFrame(), InputUtil.IsGamepadUIEnabled()):
--
--   mail    mail window focused, Mailworthy window closed:  Triangle opens it
--   window  mail window focused, Mailworthy window open:    Triangle closes (on the Leather board: to Send, and back),
--           D-pad moves Mailworthy's highlight (Nav), Cross presses (held on a board's item: picks it), Circle closes, Square
--           moves the highlighted row's pick on (switch padPick), R3 folds the window the
--           highlight is in (Widgets.FoldTop; switch padFold), L3 opens the Leather board's board it is in
--   bags    bags focused:  L3 locks / unlocks the selected item (Locks), R3 moves its pin on
--           (Pins); each key has its own switch (padLock, padPin)
--   merchant  merchant window focused:  Triangle opens / closes the vendor window (Vendor)
--   bank      bank window focused:      Triangle opens / closes the bank dock (BankDock)
--   settings  the settings, friends, ledger, locked items, pin warning, summary, vendor or report window open,
--           anywhere (out of combat): D-pad moves,
--           Cross presses, Circle closes it, R3 folds it. Our own window, so no Blizzard
--           panel needs focus; the bindings go as soon as it closes or folds (a folded
--           window is hidden: its bar is the mouse's, and the D-pad is the game's again).
--   board     the vendor window or the bank dock with the Leather board in it, on top of ours: as "window" at a
--           mailbox, Triangle to Vendor all or Deposit all and back (BoardDocks.lua)
--
-- Blizzard binds unused face buttons to nothing while a window is focused and
-- re-applies its bindings on its own refreshes, so ours are re-applied when
-- GetBindingAction(key, true) shows they were replaced (the pattern
-- wow-forever-tweaks uses). Everything is cleared when no set is wanted, and
-- at the start of combat (bindings can't change in combat).
local _, ns = ...

local PadKey = {}
ns.PadKey = PadKey

PadKey.INTERVAL = 0.1
PadKey.SETS = {
    mail = { PAD4 = "MailworthyPadTriangle" },
    window = {
        PAD4 = "MailworthyPadTriangle", PAD1 = "MailworthyPadCross", PAD2 = "MailworthyPadCircle",
        PAD3 = "MailworthyPadSquare", PADRSTICK = "MailworthyPadFold", PADLSTICK = "MailworthyPadOpen",
        PADDUP = "MailworthyPadUp", PADDDOWN = "MailworthyPadDown",
        PADDLEFT = "MailworthyPadLeft", PADDRIGHT = "MailworthyPadRight",
    },
    bags = { PADLSTICK = "MailworthyPadLock", PADRSTICK = "MailworthyPadPin" },
    merchant = { PAD4 = "MailworthyPadVendor" },
    bank = { PAD4 = "MailworthyPadBank" },
    settings = {
        PAD1 = "MailworthyPadCross", PAD2 = "MailworthyPadCircle", PADRSTICK = "MailworthyPadFold",
        PADDUP = "MailworthyPadUp", PADDDOWN = "MailworthyPadDown",
        PADDLEFT = "MailworthyPadLeft", PADDRIGHT = "MailworthyPadRight",
    },
}

PadKey.SETS.board = PadKey.SETS.window

local NAVIGATES = { window = true, settings = true, board = true }
-- A key with a switch of its own (/mw feature): bound only while its feature is on.
PadKey.KEY_FEATURE = { PADLSTICK = "padLock", PADRSTICK = "padPin", PAD3 = "padPick" }
-- The same key under another switch in another set: R3 moves a pin on in the bags, and folds one of our windows.
-- L3 locks in the bags, and opens a board on the Leather board (only while that shows).
PadKey.SET_KEY_FEATURE = { window = { PADRSTICK = "padFold", PADLSTICK = "leatherBoard" }, settings = { PADRSTICK = "padFold" } }
PadKey.SET_KEY_FEATURE.board = PadKey.SET_KEY_FEATURE.window

--- The switch a key of a set is bound under, or nil (always bound).
function PadKey.FeatureFor(set, key)
    local own = PadKey.SET_KEY_FEATURE[set]
    return (own and own[key]) or PadKey.KEY_FEATURE[key]
end

--- Is this key of this set bound (its switch is on; the fold key also needs the windows to fold)?
function PadKey.KeyOn(set, key)
    local feature = PadKey.FeatureFor(set, key)
    if feature and not ns.Features.On(feature) then return false end
    if feature == "leatherBoard" then return ns.Board.Showing() end
    return feature ~= "padFold" or ns.Features.On("windowFold")
end

local watcher, active, elapsed = nil, nil, 0
PadKey.stats = { applies = 0, clears = 0, presses = 0, sets = {} }

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, result = pcall(fn, ...)
    return ok and result or nil
end

local function activeFrame()
    local manager = GamepadMode and GamepadMode.FrameControlsManager
    if type(manager) ~= "table" then return nil end
    return call(manager.GetActiveFrame, manager)
end

local function isBagFrame(frame)
    if frame == nil then return false end
    if frame == rawget(_G, "ContainerFrameCombinedBags") then return true end
    local container = rawget(_G, "ContainerFrameContainer")
    for _, f in ipairs(type(container) == "table" and type(container.ContainerFrames) == "table"
        and container.ContainerFrames or {}) do
        if f == frame then return true end
    end
    return false
end

--- Which binding set is wanted right now (nil = none).
function PadKey.Wanted()
    if InCombatLockdown() or not ns.MailButton.GamepadUI() then return nil end
    -- "settings": our free-standing windows (settings, friends, ledger, locked items, bank alt summary,
    -- report, ...), anywhere: every window Nav.Attach registered except the mailbox one, so a new
    -- window needs no entry here.
    local standalone = ns.Nav.AnyShown(ns.MailWindow and ns.MailWindow.Frame())
    if standalone and ns.Features.On("padNav") then return ns.Board.PadDocked() and "board" or "settings" end
    local focused = activeFrame()
    local mail = rawget(_G, "MailFrame")
    if focused ~= nil and focused == mail and mail:IsShown() then
        local window = ns.MailWindow and ns.MailWindow.Frame()
        if window and window:IsShown() and ns.Features.On("padNav") then return "window" end
        if ns.Features.On("padTriangle") then return "mail" end
    elseif isBagFrame(focused) and (ns.Features.On("padLock") or ns.Features.On("padPin")) then
        return "bags"
    elseif focused ~= nil and focused == rawget(_G, "MerchantFrame") and focused:IsShown() and ns.Features.On("padVendor")
        and ns.Features.On("vendorButton") then
        return "merchant"
    elseif focused ~= nil and focused == rawget(_G, "BankFrame") and focused:IsShown() and ns.Features.On("padBank")
        and ns.Features.On("bankButton") then
        return "bank"
    end
    return nil
end

-- `entering` = PLAYER_REGEN_DISABLED, whose handlers run before combat lockdown
-- starts: clear then even though InCombatLockdown() may already say true.
local function clear(reason, entering)
    if not active then return end
    if InCombatLockdown() and not entering then return end
    pcall(ClearOverrideBindings, watcher)
    ns.Log.Add("pad", "%s bindings cleared (%s)", active, reason)
    PadKey.stats.clears = PadKey.stats.clears + 1
    if NAVIGATES[active] then ns.Nav.Stop() end
    active = nil
end

function PadKey.Check()
    local want = PadKey.Wanted()
    if want ~= active then
        clear(want and ("now " .. want) or "nothing focused for Mailworthy")
        if want == nil then return end
        active = want
        PadKey.stats.sets[want] = (PadKey.stats.sets[want] or 0) + 1
        ns.Log.Add("pad", "%s bindings on", want)
        if NAVIGATES[want] then ns.Nav.Follow(true) end
    end
    if not active then return end -- nothing wanted and nothing bound (most of the time)
    if NAVIGATES[active] then ns.Nav.Follow() end
    for key, buttonName in pairs(PadKey.SETS[active]) do
        local expected = "CLICK " .. buttonName .. ":LeftButton"
        local on = PadKey.KeyOn(active, key)
        local okAction, action = pcall(GetBindingAction, key, true)
        if not on then -- luacheck: ignore 542
            -- this key's switch is off: Blizzard keeps it
        elseif not okAction or action ~= expected then
            local ok, err = pcall(SetOverrideBindingClick, watcher, true, key, buttonName)
            PadKey.stats.applies = PadKey.stats.applies + 1
            if PadKey.stats.applies <= 12 or PadKey.stats.applies % 50 == 0 then
                ns.Log.Add("pad", "%s -> %s (apply #%d, was %q)%s", key, buttonName, PadKey.stats.applies,
                    tostring(action), ok and "" or (": " .. tostring(err)))
            end
        end
    end
end

-- A hidden click target per action. A CLICK binding may deliver a press as
-- down, up or both depending on settings: act on the down, ignore the matching
-- up, and debounce when the state isn't given.
local function padButton(name, fn)
    local b = CreateFrame("Button", name, UIParent)
    b:Hide()
    b:RegisterForClicks("AnyDown", "AnyUp")
    local lastDown, last = -10, -10
    b:SetScript("OnClick", function(_, _, down)
        local now = GetTime()
        if down == false then
            if now - lastDown < 1 then return end
        elseif down == true then
            lastDown = now
        elseif now - last < 0.25 then
            return
        end
        last = now
        PadKey.stats.presses = PadKey.stats.presses + 1
        local ok, err = pcall(fn)
        if not ok then ns.Log.Caught("pad", "%s error: %s", name, tostring(err)) end
    end)
    return b
end

PadKey.HOLD = 0.35 -- seconds until Cross counts as held

-- Cross: like every key it acts on the press, except on an item of the Leather board, where holding it picks the item
-- (BoardSelect.lua). There the press starts a clock: the release before it is the press, the clock running out is the
-- hold, and the highlight moving on cancels both. Blizzard's own gamepad buttons get both edges from the same kind of
-- binding (InputFunctionBinding.lua); when the release never arrives, IsKeyDown says whether the key is still down
-- (docs/BOARD-PLAN.md, "Holding Cross").
local function crossButton()
    local b = padButton("MailworthyPadCross", function() ns.Nav.Press() end)
    local press = b:GetScript("OnClick")
    local waiting, ignoreUp
    local function run(what, fn)
        PadKey.stats.presses = PadKey.stats.presses + 1
        local ok, err = pcall(fn)
        if not ok then ns.Log.Caught("pad", "%s error: %s", what, tostring(err)) end
    end
    local function same()
        return waiting ~= nil and waiting.on == ns.Nav.Current() and waiting.item == ns.Board.CanHold()
    end
    b:SetScript("OnClick", function(self, button, down)
        if down == false then
            if ignoreUp or waiting then
                local quick = same()
                ignoreUp, waiting = nil, nil
                if quick then run("Cross", ns.Nav.Press) end
                return
            end
        elseif down == true then
            ignoreUp, waiting = nil, nil
            local item = ns.Board.CanHold()
            if item then
                local this = { on = ns.Nav.Current(), item = item }
                waiting = this
                C_Timer.After(PadKey.HOLD, function()
                    if waiting ~= this then return end
                    local still = same()
                    waiting = nil
                    if not still then
                        ignoreUp = true -- it went to neither: its release isn't a press on where the highlight is now
                        return
                    end
                    local ok, isDown = pcall(rawget(_G, "IsKeyDown") or function() return true end, "PAD1")
                    if ok and isDown == false then
                        run("Cross", ns.Nav.Press)
                    else
                        ignoreUp = true
                        run("Cross (held)", ns.Board.PadHold)
                    end
                end)
                return
            end
        end
        press(self, button, down)
    end)
    return b
end

function PadKey.Create()
    if watcher then return end
    watcher = CreateFrame("Frame", "MailworthyPadWatcher", UIParent)
    watcher:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < PadKey.INTERVAL then return end
        elapsed = 0
        local ok, err = pcall(PadKey.Check)
        if not ok then ns.Log.Caught("pad", "check error: %s", tostring(err)) end
    end)
    -- The watcher stops ticking while the interface is hidden (Alt+Z, a cinematic hides UIParent),
    -- so it can no longer see focus go: let go now, or Cross (jump) and the D-pad stay ours.
    watcher:SetScript("OnHide", function() clear("interface hidden") end)
    -- Triangle opens and closes the Mailworthy window; on the Leather board it goes to Send and back (Circle closes).
    padButton("MailworthyPadTriangle", function()
        if ns.Board.PadTriangle() then return end
        if active ~= "board" then ns.MailButton.Activate("Triangle") end -- (another window came up over that one)
    end)
    crossButton()
    -- Square on a highlighted mailbox row: its pick moves on (Me / Friend / Guild; UX review U4).
    padButton("MailworthyPadSquare", function() ns.MailWindow.PadPick() end)
    padButton("MailworthyPadCircle", function()
        if ns.Board.PadCircle() then return end -- an item in hand on the Leather board: it stays where it was
        local closed = ns.Nav.CloseTop()
        ns.Log.Add("pad", "Circle closed %s", closed and tostring(closed:GetName()) or "nothing")
        -- Back in the window below (the Mailworthy window under the settings): on the button
        -- that opened the closed one, else its top-left.
        ns.Nav.Follow()
    end)
    for _, dir in ipairs({ "Up", "Down", "Left", "Right" }) do
        padButton("MailworthyPad" .. dir, function() ns.Nav.Move(dir:lower()) end)
    end
    padButton("MailworthyPadLock", function() ns.Locks.ToggleSelectedBagSlot() end)
    padButton("MailworthyPadPin", function() ns.Pins.ToggleSelectedBagSlot() end)
    -- R3 in one of our windows: fold it (pick 4A). Folded, it is hidden: the bindings go at the next tick.
    padButton("MailworthyPadFold", function()
        local folded = ns.Widgets.FoldTop("R3")
        ns.Log.Add("pad", "R3 folded %s", folded and tostring(folded:GetName()) or "nothing")
        ns.Nav.Follow()
    end)
    padButton("MailworthyPadOpen", function() ns.Board.PadOpen() end)
    padButton("MailworthyPadVendor", function() ns.Vendor.Toggle("Triangle") end)
    padButton("MailworthyPadBank", function() ns.BankDock.Toggle("Triangle") end)
    -- Hint under the combined bags (a font string: not a frame, not seen by smart navigation).
    local bags = rawget(_G, "ContainerFrameCombinedBags")
    if type(bags) == "table" and (ns.Features.On("padLock") or ns.Features.On("padPin")) then
        PadKey.bagHint = bags:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        PadKey.bagHint:SetPoint("TOPLEFT", bags, "BOTTOMLEFT", 10, -4)
        PadKey.RefreshHint()
    end
    ns.Log.Add("pad", "controller watcher ready")
end

function PadKey.RefreshHint()
    if not PadKey.bagHint then return end
    local parts = {}
    if ns.Features.On("padLock") then
        parts[#parts + 1] = ns.Gamepad.Glyph(ns.Gamepad.STICK_LEFT_PRESS, 14) .. " Mailworthy: lock / unlock item"
    end
    if ns.Features.On("padPin") then
        parts[#parts + 1] = ns.Gamepad.Glyph(ns.Gamepad.STICK_RIGHT_PRESS, 14) .. " pin: bank / vendor"
    end
    PadKey.bagHint:SetText(ns.MailButton.GamepadUI() and table.concat(parts, "   ") or "")
end

--- The hint under the bags as drawn ("" for mouse / keyboard, or with padLock and padPin off).
function PadKey.BagHint()
    return PadKey.bagHint and PadKey.bagHint:GetText() or ""
end

function PadKey.Report()
    local sets = {}
    for name, n in pairs(PadKey.stats.sets) do sets[#sets + 1] = name .. " x" .. n end
    table.sort(sets)
    return string.format("controller bindings: sets %s, applies %d, clears %d, presses %d, PAD4 now %s, PADDUP now %s; "
        .. "highlight followed %d window change(s), %d back to the opener's button, %d row tooltip(s) shown",
        #sets > 0 and table.concat(sets, ", ") or "none", PadKey.stats.applies, PadKey.stats.clears,
        PadKey.stats.presses, tostring(select(2, pcall(GetBindingAction, "PAD4", true))),
        tostring(select(2, pcall(GetBindingAction, "PADDUP", true))), ns.Nav.stats.follows, ns.Nav.stats.returns,
        ns.MailWindow.stats.padTips)
end

ns.On("PLAYER_LOGIN", function() PadKey.Create() end)
ns.On("INPUT_DEVICE_INTERFACE_TRANSITION", function() PadKey.RefreshHint() end)
ns.On("PLAYER_REGEN_DISABLED", function() clear("combat", true) end)
