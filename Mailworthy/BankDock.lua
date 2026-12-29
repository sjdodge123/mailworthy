-- The bank dock (operator, 2026-11-29: "a companion dock for the banking window similar to the mail window
-- that shows the items that are marked BH ... a quick toggle ... to flip each item on Bank here or bank
-- alt ... and then i want a deposit all BH items button"; media/bank-dock-prototype.html, view 2). A window of
-- Mailworthy's own beside the bank: what the bags hold that is tagged BH (bank it here: this character's
-- professions' materials, its bank-here pins, and on a bank alt what it holds for later), each row with
-- the Here | Alt switch the mail window's rows have (Routes.Choose: saved for the character), what was
-- flipped to Alt under it ("mailed at your next mailbox visit", so it can be flipped back), and
-- Deposit all. A press on a row keeps the item in the bags, as a press on a mail row does, and the Bank
-- button at its right banks just that one (operator, 2026-12-06: "Unify the UX on the bank, vendor and mail
-- windows"; pick "Press keeps, Sell button": before, a press on a row banked the item; what was kept this
-- visit is listed under Kept, where a press puts it back).
--
-- Deposit is not mail: nothing here sends anything to anyone. What it must never do is USE an item:
-- C_Container.UseContainerItem(bag, slot, nil, bankType, false) is what a right-click on a bag item calls
-- while the bank is open (Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua), and with no bank open the
-- same call eats the food or equips the gear. So, in the order a player would worry about it:
--   * nothing moves without a press, and only what the window lists (the BH tags, valued as the bag tags
--     are: BankAlt.Settings); a Mailworthy-locked item is never listed (a lock: "stays in my bags"; pick 5A);
--   * before EVERY stack: the bank's own event says it is open, a bank window is shown (Dock.Host:
--     BankFrame, out of sight too, or the bank window of a bag addon that hides it), the game says the character bank can be
--     used (C_Bank.CanUseBank) and takes this item (C_Bank.IsItemAllowedInBankType, where the client has
--     it), and combat hasn't started; any of those missing or false and the run stops there, the bank type
--     always passed explicitly. A client without those APIs never deposits;
--   * the slot is re-read right before it moves (Bags.StillThere: same item, same count, not in use, not
--     locked, no quest's need): anything that changed is skipped;
--   * a stack that is still in its slot afterwards wasn't taken (the bank is full): the run stops and says
--     what is still in the bags. This client's bank has no Deposit All of its own to lean on.
--
-- The way in: it opens beside the bank when the bank opens with something to list (switch bankDock), a
-- "Mailworthy: bank (n)" button under the bank window (created at login on UIParent, then parented, like
-- the mail and vendor buttons; switch bankButton), Triangle with a controller while the bank has focus
-- (PadKey "bank" set, switch padBank), and /mw bank. The window is one of Mailworthy's own (Nav + PadKey
-- "settings" set): every control is a button, and a row's Bank button and its two segments are D-pad stops
-- beside it.
--
-- With a bag addon that shows its own bank (operator, 2026-11-29: "is the new bank dock not compatible with
-- bagonator's bank view?" ... "Yes, build it"; BagAddons.BankView, switch bagAddonBank): the game's
-- BankFrame is out of sight there (Baganator hides it; Bagnon, BetterBags and ArkInventory keep it shown
-- under a hidden parent), so the dock sits beside the addon's bank window, the button under it (anchored,
-- on UIParent: nothing of ours goes into the addon's frame; back under BankFrame when the bank closes,
-- so it never shows with a bank looked at away from a banker), and that window counts as the bank window
-- on screen. The game's own answers decide as before: the event and C_Bank.CanUseBank. Triangle stays
-- the addon's there (Baganator binds it on its item buttons): the dock opens by itself.
local _, ns = ...

local Dock = {}
ns.BankDock = Dock

Dock.ROWS = 8          -- item rows a page (both lists share them)
Dock.INTERVAL = 0.25   -- seconds between two stacks
Dock.WAITS = 8         -- intervals to wait for a stack the game still shows locked (on its way)
Dock.TAB_GAP = 48      -- the bank's page tabs hang off its top-right corner: the dock starts past them
Dock.LEFT_GAP = 8      -- between the bank window and the dock on its left (no tabs on that side)
Dock.SETTLE = 0.3      -- seconds after the bank opens to look again for a bag addon's bank window

local W = ns.Widgets
local P = ns.Palette
-- 580 wide (operator, 2026-11-30: a reason wrapped onto its item's name at 440, "H..." for Here): a row's
-- two lines each stay on one line, and its switch is as wide as its labels need (W.Grow).
local WIDTH, ROW = 580, 30
local SEG_MIN = { 44, 36 } -- Here, Alt: the least each takes, and its width where the client can't measure
local BANK_MIN = 44        -- a row's Bank button: the least it takes
local SEG_GAP = 6          -- between a row, its Bank button and its switch
local win, frame, button, pager, flip
local body             -- the list's widgets: the Leather board stands in their place (BoardDocks.lua)
local boardAll, boardSwitch -- the board's Deposit all, and the list's way to the board
local buttonHost       -- the frame the bank button sits under
local docker           -- Widgets.Docker: keeps the dock beside the bank window on screen
local rows = {}
local hereHead, altHead, keptHead, emptyLabel, statusLabel, freeLabel, depositButton, doneButton
local open = false     -- the bank is open (BANKFRAME_OPENED .. BANKFRAME_CLOSED)
local moving = false
local run              -- the run going: { of = stacks, done = in the bank so far, stop = Stop was pressed }
local refused = {}     -- itemID -> true: the bank didn't take it this visit; it goes last in the next run
local runs = 0         -- counts runs and bank closings: a step of an older run never moves anything
-- the items the window lists: what Deposit all banks, what goes to the alt, and what was kept in the bags
-- (`result`: the scan they are from, for the board)
local listed = { here = {}, alt = {}, kept = {} }
local kept = {}        -- itemID -> true: kept (locked) from this dock since the bank opened
local status           -- { text, warn }: the line after a run
local last = "none this session" -- the last run, for /mw report
local visits = 0       -- counts bank openings
local lastVisit        -- what the dock did at the last one and why (Dock.OpenDecision), for /mw report

function Dock.Frame() return frame end
function Dock.Button() return button end
-- A run is over. The bank closed meanwhile: the window goes now (it waits for a run; Codex review, 2026-12-29: it stayed
-- up). What was said is in chat.
local function runOver()
    if frame and not open then W.Close(frame) end
    Dock.Refresh()
end

--- Is a run going: items on their way into the bank, or out of it (Stored.lua).
function Dock.Busy() return moving or ns.Stored.Busy() end
--- The items the window lists (`here`: to bank; `alt`: flipped to the bank alt; `kept`: kept in the bags
--- from the dock this visit, locked), for specs.
function Dock.Listed() return listed end
function Dock.StatusText() return status and status.text or nil end

-- The game's bank ------------------------------------------------------------------------

local call = ns.Util.Call

local function bankType()
    local enum = rawget(_G, "Enum")
    return type(enum) == "table" and type(enum.BankType) == "table" and enum.BankType.Character or nil
end

local function bankFrame()
    local f = rawget(_G, "BankFrame")
    return type(f) == "table" and type(f.IsShown) == "function" and f or nil
end

--- The bank window: the game's BankFrame when it is on screen, else the one a bag addon shows in its
--- place (BagAddons.BankView; switch bagAddonBank), else BankFrame shown where nobody sees it (Bagnon,
--- BetterBags and ArkInventory keep it shown under a hidden parent; so may an addon unknown here): the
--- frame and whose it is ("Blizzard", "Baganator", ..., "Blizzard, hidden"), or nil. A window, not proof
--- of a bank: Dock.Blocker asks the game.
function Dock.Host()
    local f = bankFrame()
    local shown = f ~= nil and f:IsShown() == true
    if shown and f:IsVisible() == true then return f, "Blizzard" end
    if ns.BagAddons and ns.Features.On("bagAddonBank") then
        local view, name = ns.BagAddons.BankView()
        if view then return view, name end
    end
    if shown then return f, "Blizzard, hidden" end
    return nil
end

Dock.NO_WINDOW = "the bank is open, but no bank window Mailworthy knows is on screen"

--- Why nothing can be deposited right now, or nil when the bank is open and usable: every check must
--- say yes, and a client that can't answer one never deposits.
function Dock.Blocker()
    if not open then return "the bank isn't open" end
    if not bankFrame() then return "this client has no BankFrame" end
    if not Dock.Host() then return Dock.NO_WINDOW end
    local kind, bank = bankType(), rawget(_G, "C_Bank")
    if kind == nil or type(bank) ~= "table" or type(bank.CanUseBank) ~= "function" then
        return "this client can't say whether the bank is usable"
    end
    if call(bank.CanUseBank, kind) ~= true then return "the bank can't be used right now" end
    if type(C_Container) ~= "table" or type(C_Container.UseContainerItem) ~= "function" then
        return "this client can't move items"
    end
    return nil
end

--- True while the bank is open and usable.
function Dock.AtBank() return Dock.Blocker() == nil end

--- The character bank's tabs as container IDs, in their order, as Blizzard's own bank asks for them
--- (Camelot/BankFrame.lua: C_Bank.FetchPurchasedBankTabData, each with `.ID`); nil when the client can't say.
function Dock.Tabs()
    local kind, bank = bankType(), rawget(_G, "C_Bank")
    if kind == nil or type(bank) ~= "table" then return nil end
    local ids = {}
    for _, tab in ipairs(ns.Util.Table(call(bank.FetchPurchasedBankTabData, kind))) do
        if type(tab) == "table" and type(tab.ID) == "number" then ids[#ids + 1] = tab.ID end
    end
    return #ids > 0 and ids or nil
end

--- Free slots in the character bank's tabs, or nil when the client can't say.
function Dock.FreeSlots()
    local kind, bank = bankType(), rawget(_G, "C_Bank")
    if kind == nil or type(bank) ~= "table" or type(bank.FetchPurchasedBankTabIDs) ~= "function" then return nil end
    local ids = call(bank.FetchPurchasedBankTabIDs, kind)
    if type(ids) ~= "table" or type(C_Container) ~= "table" or type(C_Container.GetContainerNumFreeSlots) ~= "function" then
        return nil
    end
    local free, any = 0, false
    for _, id in ipairs(ids) do
        local n = call(C_Container.GetContainerNumFreeSlots, id)
        if type(n) == "number" then free, any = free + n, true end
    end
    return any and free or nil
end

-- Does the game let this bag slot's item into the character bank? Unknown (no such API here, or it
-- errors) counts as yes: C_Bank.CanUseBank has answered, and a refused item simply stays in its slot,
-- which the run notices.
local function allowed(stack)
    local bank, kind = rawget(_G, "C_Bank"), bankType()
    local location = rawget(_G, "ItemLocation")
    if type(bank) ~= "table" or type(bank.IsItemAllowedInBankType) ~= "function" or type(location) ~= "table"
        or type(location.CreateFromBagAndSlot) ~= "function" then
        return true
    end
    local ok, where = pcall(location.CreateFromBagAndSlot, location, stack.bag, stack.slot)
    if not ok or where == nil then return true end
    local okAllowed, yes = pcall(bank.IsItemAllowedInBankType, kind, where)
    return not okAllowed or yes ~= false
end

-- The list ---------------------------------------------------------------------------------

--- Pure: an item's row kind for the dock: "here" (its bag tag is BH: Deposit banks it), "alt" (a banked
--- row, Routes.BankBase, that goes to the bank alt: listed so it can be flipped back), or nil.
--- `tag`: BankAlt.Tag of its verdict.
function Dock.Kind(item, tag)
    if type(item) ~= "table" or type(item.result) ~= "table" then return nil end
    if tag == P.BH and not item.locked then return "here" end
    if item.bankRow and tag == P.BA then return "alt" end
    return nil
end

--- What the bags hold for the dock, valued as the bag tags are (BankAlt.Settings): { here = {items},
--- alt = {items}, kept = {items kept in the bags from the dock this visit, locked}, result = the scan }, each list
--- by name.
function Dock.Items()
    local out = { here = {}, alt = {}, kept = {} }
    local result = ns.Bags.Evaluate(ns.BankAlt.Settings())
    out.result = result
    -- (of what can't be mailed only a soulbound item the player moved here is BH: Moves.OnlyBound)
    for _, list in ipairs({ result.keep, result.mail, result.unmailable }) do
        for _, item in ipairs(list) do
            local kind = Dock.Kind(item, ns.BankAlt.Tag(ns.BankAlt.Verdict(item)))
            if kind then
                out[kind][#out[kind] + 1] = item
            elseif item.locked and kept[item.itemID] then
                out.kept[#out.kept + 1] = item
            end
        end
    end
    local function name(item) return (tostring(item.link):match("%[(.-)%]") or tostring(item.link)):lower() end
    local function byName(a, b)
        if name(a) ~= name(b) then return name(a) < name(b) end
        return tostring(a.itemID) < tostring(b.itemID)
    end
    table.sort(out.here, byName)
    table.sort(out.alt, byName)
    table.sort(out.kept, byName)
    return out
end

--- Pure: the bag stacks of `items`, in bag order: { bag, slot, itemID, link, count }.
function Dock.Stacks(items)
    local stacks = {}
    for _, item in ipairs(items or {}) do
        for _, s in ipairs(item.slots or {}) do
            stacks[#stacks + 1] = { bag = s.bag, slot = s.slot, itemID = item.itemID, link = item.link, count = s.count,
                bound = item.bound == true }
        end
    end
    table.sort(stacks, function(a, b)
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return stacks
end

-- The dock's words for Bags.StillThere's checks (the log shows them).
local RECHECK = { looseLink = true, words = ns.Bags.RECHECK_WORDS }

--- Is this stack still what was listed? (the bag slot re-read right before it moves.)
function Dock.StillThere(stack)
    return ns.Bags.StillThere(stack, RECHECK)
end

--- Pure: the line after a run. `what`: the one item it was about.
function Dock.RunText(banked, skipped, left, why, what)
    local text = what and banked > 0 and left == 0 and (what .. " is in your bank.")
        or string.format("Banked %d stack%s.", banked, banked == 1 and "" or "s")
    if skipped > 0 then text = text .. string.format(" Skipped %d that changed.", skipped) end
    if why then text = text .. " Stopped: " .. why .. "." end
    if left > 0 then text = text .. string.format(" %d still in your bags.", left) end
    return text
end

-- Is the stack still sitting in its slot (`true`), still there but on its way (the game's own lock:
-- "moving"), or gone / changed (`false`)?
local function stillInSlot(stack)
    local info = ns.Locks.ItemAt(stack.bag, stack.slot)
    if type(info) ~= "table" or info.itemID ~= stack.itemID then return false end
    if (tonumber(info.stackCount) or 1) ~= stack.count then return false end
    return info.isLocked and "moving" or true
end

--- Pure: `stacks` with those the bank refused before (`refused`: itemID -> true) at the end, the rest in their order: one
--- it won't take mustn't stop the next run too before the others have gone.
function Dock.RefusedLast(stacks, before)
    local first, rest = {}, {}
    for _, stack in ipairs(stacks) do
        local to = before[stack.itemID] and rest or first
        to[#to + 1] = stack
    end
    for _, stack in ipairs(rest) do first[#first + 1] = stack end
    return first
end

--- Stop pressed (the board's Deposit all, while it goes): the run ends before its next stack.
function Dock.Stop()
    if not run then return ns.Stored.Stop() end
    run.stop = true
    return true
end
--- The run going, for the board's lines ({ of, done }), or nil.
function Dock.Run() return run end

--- Bank these stacks, one every INTERVAL seconds, each through every check above. Stops when the bank
--- closes (for good: reopening it doesn't resume the run), combat starts or a stack isn't taken (the bank
--- is full, or it refuses that item). A stack counts as banked only once it has left its slot. `what`: the one item
--- they are, for the line after it.
function Dock.Deposit(stacks, what)
    if Dock.Busy() or #stacks == 0 then return false end
    -- Folded (Widgets.Fold): the list isn't on screen, so nothing is banked, whatever asked (Codex review, 2026-12-03).
    if W.Folded(frame) then return false end
    local blocked = Dock.Blocker()
    if blocked then
        status = { text = "Nothing banked: " .. blocked .. ".", warn = true }
        Dock.Refresh()
        return false
    end
    moving = true
    runs = runs + 1
    stacks = Dock.RefusedLast(stacks, refused)
    local mine = runs
    run = { of = #stacks, done = 0 }
    local i, banked, skipped, waits, sent, count = 0, 0, 0, 0, nil, nil
    local function finish(why)
        moving, run = false, nil
        local text = Dock.RunText(banked, skipped, math.max(0, #stacks - banked - skipped), why, what)
        status = { text = text, warn = why ~= nil }
        last = text
        ns.Log.Add("bank", "%s", text)
        ns.Print(text)
        runOver()
    end
    local function step()
        -- The bank closed since this run began (Codex review, 2026-11-29: reopened before the next step, the
        -- old run went on without a press), the bank can't be used, or combat: nothing more moves.
        local why = (mine ~= runs and "the bank closed") or Dock.Blocker() or (InCombatLockdown() and "combat") or nil
        -- The stack sent before this one, first (Codex review: an interrupted run counted it as banked):
        -- gone from its slot, still on its way (wait, while the run may go on), or the bank didn't take it.
        if sent then
            local there = stillInSlot(sent)
            if there == "moving" and not why and waits < Dock.WAITS then
                waits = waits + 1
                return C_Timer.After(Dock.INTERVAL, step)
            elseif there then
                banked = banked - 1
                refused[sent.itemID] = true
                return finish(why or (Dock.FreeSlots() == 0 and "the bank is full")
                    or ("the bank didn't take " .. tostring(sent.link)))
            end
        end
        if sent then
            count()
            run.done = banked
            ns.Board.RunMoved("bank", sent)
        end
        sent, waits = nil, 0
        if why then return finish(why) end
        if run.stop and i < #stacks then return finish("you stopped it") end
        i = i + 1
        local stack = stacks[i]
        if not stack then return finish() end
        -- No stop for "no free slot" here: a stack may still merge into one the bank already holds (Codex
        -- review). One that isn't taken is noticed on the next step, above.
        local ok, changed = Dock.StillThere(stack)
        if ok and not allowed(stack) then ok, changed = false, "the bank doesn't take it" end
        if ok then
            count = ns.Moves.Doing(ns.Moves.BANK, stack.itemID)
            local okUse, err = pcall(C_Container.UseContainerItem, stack.bag, stack.slot, nil, bankType(), false)
            if okUse then
                banked, sent = banked + 1, stack
            else
                skipped = skipped + 1
                ns.Log.Add("bank", "banking %s failed: %s", tostring(stack.link), tostring(err))
            end
        else
            skipped = skipped + 1
            ns.Log.Add("bank", "skipped %s (bag %d slot %d): %s", tostring(stack.link), stack.bag, stack.slot, tostring(changed))
        end
        C_Timer.After(Dock.INTERVAL, step)
    end
    ns.Log.Add("bank", "banking %d stack(s)", #stacks)
    Dock.Refresh() -- "Banking...": the switches and the flip line are off until it is done
    step()
    return true
end

-- The window ----------------------------------------------------------------------------------

--- Pure: a folded dock's line: "5 stacks to bank here".
function Dock.FoldLine(stacks)
    if (stacks or 0) == 0 then return "nothing to bank here" end
    return string.format("%d stack%s to bank here", stacks, stacks == 1 and "" or "s")
end

--- Pure: the bank button's text.
function Dock.ButtonText(n, pad)
    local text = n > 0 and string.format("Mailworthy: bank (%d)", n) or "Mailworthy: bank"
    return pad and (text .. " " .. ns.Gamepad.Glyph(ns.Gamepad.FACE_TOP, 14)) or text
end

--- Pure: a row's reason: why the item is banked here, or where it goes instead.
function Dock.WhyText(item, kind, bankAlt)
    local r = item.result or {}
    if kind == "kept" then return "kept: locked, it stays in your bags. Press it to put it back on the list." end
    if kind == "alt" then
        return string.format("to %s (BA), at your next mailbox visit",
            bankAlt and (tostring(bankAlt):match("^(%S+)") or bankAlt) or "your bank alt")
    end
    if r.pinned then return "you pinned it" end
    if ns.Valuation.BankForCraft(r) then return ns.MailWindow.WhyKept(r) end
    return tostring(r.reason or "bank it here"):gsub("^bank: ", "")
end

--- Pure: a row's tooltip: its reason in full (the row cuts a long one at its edge), then what a press does.
function Dock.RowTip(item, kind, bankAlt)
    return Dock.WhyText(item, kind, bankAlt) .. "\n"
        .. (kind == "here" and "Press: keep it in your bags (locked: never banked, mailed or sold). Bank, at its"
            .. " right, banks just this item."
            or kind == "kept" and "Press: unlock it and put it back on the list."
            or "Flip it to Here to bank it on this character.")
end

--- Pure: the Deposit button's text. `blocked`: Dock.Blocker's reason, or nil.
function Dock.DepositText(stacks, busy, blocked)
    if busy then return "Banking..." end
    if stacks == 0 then return "Nothing to bank" end
    if blocked == Dock.NO_WINDOW then return "Bank window not found" end
    if blocked then return "Open the bank to deposit" end
    return string.format("Deposit all (%d stack%s)", stacks, stacks == 1 and "" or "s")
end

local function stackCount(items)
    local n = 0
    for _, item in ipairs(items) do n = n + #(item.slots or {}) end
    return n
end

--- A folded dock's line, from the bags as they are now.
function Dock.FoldText()
    if Dock.Busy() then return "banking" end
    return Dock.FoldLine(stackCount(Dock.Items().here))
end

-- A row's Here | Alt: one of its two segments pressed.
local function choose(item, state)
    if not item or Dock.Busy() or (ns.Mailer and ns.Mailer.Busy()) then return false end
    if state == (item.pickState or ns.Routes.MINE) then return false end
    ns.lastCommand = "Mailworthy bank dock switch"
    local saved = ns.Routes.Choose(item, state, "bank dock")
    if not saved then return false end
    flip.Set(saved)
    status = nil
    if ns.BankAlt then ns.BankAlt.Redraw() end
    Dock.Refresh()
    return true
end

-- A row pressed (operator, 2026-12-06: "Unify the UX on the bank, vendor and mail windows"; pick "Press
-- keeps, Sell button": "Bank dock the same: press keeps it in the bags, a small Bank button deposits one,
-- Here | Alt stays"): an item to bank here is kept in the bags (`keep`: locked; Locks: saved, never banked,
-- mailed or sold), one kept here is unlocked and goes back on the list. Not during a run, a send or combat
-- of the mailer's.
local function keepItem(item, keep)
    if not item or Dock.Busy() or (ns.Mailer and ns.Mailer.Busy()) then return false end
    local locked = ns.Locks.IsItemLocked(item.itemID)
    if keep == locked then return false end
    ns.lastCommand = "Mailworthy bank dock row"
    ns.Locks.ToggleItem(item.itemID, item.link, "bank dock")
    kept[item.itemID] = keep or nil
    status = nil
    if ns.BankAlt then ns.BankAlt.Redraw() end
    Dock.Refresh()
    return true
end

--- Pure: does this row get its Here | Alt? A banked row whose Alt the scan offers (`item.alt`:
--- Routes.AltOffered, so never after a failed price call; Codex
--- review, 2026-11-29), and a bank alt that takes mail (`hold`: Bags.HoldReason, nil when one does).
function Dock.CanSwitch(item, hold)
    return type(item) == "table" and item.bankRow ~= nil and item.alt == true and hold == nil
end

local function createRow(i)
    local row = { segs = {} }
    local b = CreateFrame("Button", "MailworthyBankRow" .. i, body)
    b:SetHeight(ROW - 2)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0.06)
    row.button = b
    row.icon = b:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT", 8, 0)
    row.name = W.Label(b, "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 40, -2)
    row.name:SetJustifyH("LEFT")
    row.why = W.Label(b, "GameFontHighlightSmall")
    row.why:SetPoint("BOTTOMLEFT", 40, 2)
    row.why:SetJustifyH("LEFT")
    -- One line each: a long reason is cut at the row's edge, never wrapped onto the name above it
    -- (operator, 2026-11-30: "i dont like the tooltips overlapping here"); the row's tooltip has it whole.
    for _, label in ipairs({ row.name, row.why }) do
        if label.SetWordWrap then label:SetWordWrap(false) end
    end
    -- A press keeps the item in the bags, as a press on a mail row does; on a kept row it puts it back. A
    -- row going to the bank alt has its switch for that.
    b:SetScript("OnClick", function()
        if not row.item or Dock.Busy() then return end
        if row.kind == "here" then keepItem(row.item, true) elseif row.kind == "kept" then keepItem(row.item, false) end
    end)
    W.Tip(b, function() return row.item and (tostring(row.item.link):match("%[(.-)%]") or "") or "" end, function()
        if not row.item then return "" end
        return Dock.RowTip(row.item, row.kind, ns.Config.BankAlt())
    end)
    -- Bank, at the row's right: just this item, now (what a press on the row did before 2026-12-06).
    row.bank = W.Button(body, "Bank", BANK_MIN, function()
        if row.item and row.kind == "here" and not Dock.Busy() then Dock.Deposit(Dock.Stacks({ row.item })) end
    end, "MailworthyBankRow" .. i .. "Bank")
    row.bank:SetHeight(20)
    local bankWidth = W.Grow(row.bank, BANK_MIN)
    row.bank:Hide()
    W.Tip(row.bank, nil, "Bank: moves just this item into your bank now. Deposit all banks every stack listed. To"
        .. " keep an item in your bags, press its row.")
    local placed = {}
    for j, state in ipairs({ ns.Routes.MINE, ns.Routes.ALT }) do
        local seg = W.Button(body, j == 1 and "Here" or "Alt", SEG_MIN[j], function() choose(row.item, state) end,
            "MailworthyBankRow" .. i .. (j == 1 and "Here" or "Alt"))
        seg:SetHeight(20)
        placed[j] = { seg, W.Grow(seg, SEG_MIN[j]) }
        seg:Hide()
        W.Tip(seg, nil, j == 1 and "Here: bank it on this character (BH). Remembered until you change it."
            or "Alt: mail it to your bank alt (BA) at the mailbox. Remembered until you change it.")
        row.segs[j] = seg
    end
    -- The row takes what its Bank button and its switch leave: 16 px each side of the window, the button
    -- beside the row and the switch at the right edge.
    local x = W.PlaceSegments({ { row.bank, bankWidth } }, b, "RIGHT", SEG_GAP)
    x = W.PlaceSegments(placed, b, "RIGHT", x + SEG_GAP)
    local width = WIDTH - 32 - x
    b:SetWidth(width)
    row.name:SetWidth(width - 44)
    row.why:SetWidth(width - 44)
    b:Hide()
    rows[i] = row
end

-- Deposit all: the list has one and the board has one (`onBoard`), which is Stop while it goes.
local function createAll(parent, width, name, onBoard)
    local b = W.Button(parent, "", width, function()
        if Dock.Busy() then return onBoard and Dock.Stop() end
        if onBoard then ns.Board.Ready() end
        if #listed.here > 0 then Dock.Deposit(Dock.Stacks(listed.here)) end
    end, name)
    W.Tip(b, "Deposit all", "Moves every stack listed under To bank here into your bank, one after another."
        .. " Each is checked again right before it moves; it stops when the bank closes or fills up.")
    return b
end

--- Pure: the board's line about the bank's room, or nil when the client doesn't say.
function Dock.RoomText(free, stacks)
    if free == nil then return nil end
    if free == 0 and stacks > 0 then return "Your bank has no free slot: only what fits on a stack there goes in." end
    return string.format("%d free slot%s in your bank.", free, free == 1 and "" or "s")
end

-- The lines beside the board's Deposit all, and its words (Board.Texts).
local function boardTexts(total, fees)
    local n, blocked, free = stackCount(listed.here), Dock.Blocker(), open and Dock.FreeSlots() or nil
    local out = ns.Stored.Run() -- items on their way out (Stored.lua)
    local on = run or out
    if on then
        total:SetText(string.format("%d of %d stack%s %s", on.done, on.of, on.of == 1 and "" or "s",
            out and "out of your bank" or "in your bank"))
        fees:SetText("")
    else
        total:SetText(n > 0 and string.format("%d stack%s for your bank", n, n == 1 and "" or "s") or "")
        if status then
            fees:SetText((status.warn and "|cffffb060" or "|cffb6ff9a") .. status.text .. "|r")
        else
            fees:SetText(blocked and (blocked:sub(1, 1):upper() .. blocked:sub(2) .. ".") or Dock.RoomText(free, n) or "")
        end
    end
    boardAll:SetText(on and (on.stop and "Stopping..." or "Stop") or Dock.DepositText(n, false, blocked))
    if on and not on.stop or not on and n > 0 and not blocked then boardAll:Enable() else boardAll:Disable() end
end

function Dock.Create()
    if frame then return frame end
    -- Folded (Widgets.Fold): "Mailworthy: bank · 5 stacks to bank here". It opens by itself, so a fold is
    -- remembered (pick 3A); no fold while Deposit all is going.
    win = W.Shell({ name = "MailworthyBankDock", width = WIDTH, height = 200, title = "Mailworthy: bank", log = "bank dock",
        sub = "What your bags hold that is tagged BH: bank it here. Press a row to keep it in your bags; flip it to"
            .. " Alt to mail it to your bank alt instead.",
        summary = Dock.FoldText, busy = Dock.Busy, remember = true, refresh = function() Dock.Refresh() end })
    frame = win.frame
    body = ns.Board.ListFrame(frame, "MailworthyBankList")
    docker = W.Docker(frame, Dock.TAB_GAP, Dock.LEFT_GAP)
    hereHead = W.Label(body, "GameFontNormal")
    altHead = W.Label(body, "GameFontNormal")
    altHead:SetText("Going to your bank alt")
    keptHead = W.Label(body, "GameFontNormal")
    keptHead:SetText("Kept  |cffaaaaaalocked: it stays in your bags; press a row to put it back|r")
    emptyLabel = W.Label(body, "GameFontDisableSmall")
    statusLabel = W.Label(body, "GameFontHighlightSmall")
    statusLabel:SetWidth(WIDTH - 56)
    statusLabel:SetJustifyH("LEFT")
    freeLabel = W.Label(body, "GameFontDisableSmall")
    for i = 1, Dock.ROWS do createRow(i) end
    pager = W.Pager(body, "MailworthyBankPage", function() Dock.Refresh() end)
    flip = W.FlipLine({ frame = body, width = WIDTH, name = "MailworthyBankFlip", at = win.at,
        busy = Dock.Busy, after = function()
        status = nil
        if ns.BankAlt then ns.BankAlt.Redraw() end
        Dock.Refresh()
    end })
    depositButton = createAll(body, 220, "MailworthyBankDeposit", false)
    doneButton = win.Done("MailworthyBankDone")
    local setupButton = W.Button(frame, "Setup", 64, function() ns.SetupUI.Toggle(frame) end, "MailworthyBankSetup")
    setupButton:SetPoint("TOPRIGHT", W.TitleRight(frame), -14) -- left of the window's "-" (Widgets.Fold)
    ns.Nav.Skip(setupButton) -- for the mouse; the controller: Settings > Bags and more > Quick setup...
    W.Tip(setupButton, "Quick setup", function() return ns.SetupUI.TIP end)
    boardSwitch = ns.Board.AddDock("bank", { win = win, body = body, title = "Mailworthy: bank", verb = "Deposit all",
        extra = setupButton, beside = Dock.Host, gaps = { Dock.LEFT_GAP, Dock.TAB_GAP },
        resized = function() docker.Place((Dock.Host())) end, busy = Dock.Busy, dismiss = function() status = nil end,
        refresh = function() Dock.Refresh() end, lock = function(item, on) kept[item.itemID], status = on or nil, nil end,
        texts = boardTexts, act = "Bank", canAct = Dock.AtBank,
        actTip = "Moves just this item into your bank now. Deposit all moves all of them. Press the item to keep it in your bags.",
        one = function(item) Dock.Deposit(Dock.Stacks({ item }), ns.Util.LinkName(item.link) or tostring(item.link)) end,
        createMain = function(parent, width, mainName)
            boardAll = createAll(parent, width, mainName, true)
            return boardAll
        end,
        -- Out of the bank again (BoardStored.lua: a press on Send back, or on Take out).
        out = function(entries, back)
            if W.Folded(frame) then return false end
            status = nil
            local went = ns.Stored.Take(entries, back, function(after)
                status = (after.warn or not after.undo) and after or nil -- (once is enough: the line with Undo says the rest)
                ns.Print(after.text)
                runOver()
            end)
            if went then Dock.Refresh() end
            return went
        end })
    -- Closed: the flip's line goes. Folded, it stays for when the window opens again, as it was; closed
    -- while folded (its bar's X, the bank closing), it goes too (Codex review, 2026-12-03: the next visit
    -- offered the last one's Undo). With a controller, Triangle on the game's own bank window opens a folded
    -- dock: beside a bag addon's bank window that key is the addon's, so the dock doesn't fold there.
    frame:HookScript("OnHide", function()
        if not W.Folded(frame) then flip.Set(nil) end
    end)
    W.FoldOptions(frame, { closed = function() flip.Set(nil) end, padBack = function()
        local _, whose = Dock.Host()
        return whose == "Blizzard" and ns.Features.On("padBank") and ns.Features.On("bankButton")
    end })
    -- The way in at the bank: created on UIParent, then parented (MailButton's reason).
    local bank = bankFrame()
    if bank and ns.Features.On("bankButton") and not InCombatLockdown() then
        button = CreateFrame("Button", "MailworthyBankButton", UIParent, "UIPanelButtonTemplate")
        button:SetParent(bank)
        button:SetSize(170, 22)
        W.FitHost(button, 170)
        button:SetPoint("TOPLEFT", bank, "BOTTOMLEFT", 6, -3)
        buttonHost = bank
        button:SetScript("OnClick", function() Dock.Toggle("bank button") end)
        ns.Log.Add("bank", "button created under BankFrame")
    else
        ns.Log.Add("bank", "no bank button (%s)", ns.Features.On("bankButton") and "no BankFrame, or combat"
            or "/mw feature bankButton on, then /reload")
    end
    return frame
end

-- The button under the bank window on screen. Under the game's BankFrame it is its child, as at login.
-- Under a bag addon's bank window it is only anchored there, on UIParent, and shown by us; when the bank
-- closes it goes back under BankFrame, hidden with it.
local function attach(host)
    if not button then return end
    local bank = bankFrame()
    local target = host and host:IsVisible() == true and host or bank
    if not target or target == buttonHost then return end
    local ok, err = pcall(function()
        button:ClearAllPoints()
        button:SetParent(target == bank and bank or UIParent)
        button:SetPoint("TOPLEFT", target, "BOTTOMLEFT", 6, -3)
        button:Show()
    end)
    if ok then
        buttonHost = target
        ns.Log.Add("bank", "button under %s", target == bank and "BankFrame" or "a bag addon's bank window")
    else -- tried again at the next refresh; never left floating where the window was
        buttonHost = nil
        button:Hide()
        ns.Log.Add("bank", "the button couldn't be placed: %s", tostring(err))
    end
end

-- Docked to the bank window (operator, 2026-11-30: "this window should dock to my bank window"): on its
-- right, past its page tabs (Baganator's bank tabs hang off the same edge); with no room there, on its
-- left; with room on neither side, at the screen's right edge. Anchored to the bank window, so it moves
-- with it (Widgets.Docker: the placer and the follower the vendor dock uses too).
--
-- Follow the bank window: a bag addon shows its own a moment after the bank's event (Baganator hides
-- BankFrame on the next frame the first time), so this runs at every refresh and twice after the bank
-- opens. True when the window changed (the dock, if shown, was put beside the new one).
local function follow()
    local host = open and Dock.Host() or nil
    attach(host)
    return docker ~= nil and docker.Follow(host)
end

local function fillRow(row, item, kind, hold, bankAlt)
    row.item, row.kind = item, kind
    row.icon:SetTexture(item.icon)
    row.name:SetText(ns.MailWindow.ItemText(item.link, item.count, item.stacks))
    local why = Dock.WhyText(item, kind, bankAlt)
    row.why:SetText(P.Hex(kind == "kept" and { 0.6, 0.6, 0.6 } or kind == "alt" and P.BA.fg or P.BH.fg) .. why .. "|r")
    if kind == "here" then
        row.bank:Show()
        if Dock.Busy() then row.bank:Disable() else row.bank:Enable() end
    else
        row.bank:Hide() -- going to the bank alt, or kept: nothing to bank
    end
    local switch = kind ~= "kept" and Dock.CanSwitch(item, hold)
    for j, seg in ipairs(row.segs) do
        if switch then
            W.SetToggled(seg, (j == 2) == (kind == "alt"))
            seg:Show()
        else
            seg:Hide()
        end
    end
    row.button:Show()
end

-- What the board shows of the list (Board.DrawDock).
local function forBoard()
    local n, free = stackCount(listed.here), open and Dock.FreeSlots() or nil
    return { items = listed.here, note = string.format("%d stack%s", n, n == 1 and "" or "s")
        .. (free and string.format(" · %d free slot%s", free, free == 1 and "" or "s") or ""), stored = listed.stored }
end

function Dock.Refresh()
    follow()
    local shown = frame ~= nil and frame:IsShown()
    -- One scan a refresh: for the button's count (while the bank is open) and for the window.
    local items = not Dock.Busy() and ((button and open) or shown) and Dock.Items() or nil
    if button then
        button:SetText(Dock.ButtonText(open and stackCount((items or listed).here) or 0, ns.MailButton.GamepadUI()))
    end
    if not shown then return end
    if items then
        listed = items
        listed.stored = open and ns.Board.Wanted("bank") and ns.Stored.Groups() or nil
    end
    if ns.Board.DrawDock("bank", listed.result, forBoard()) then return end
    if math.abs((frame:GetWidth() or WIDTH) - WIDTH) > 1 then -- (it was the board's)
        frame:SetWidth(WIDTH)
        docker.Place((Dock.Host()))
    end
    local hold, bankAlt = ns.Bags.HoldReason(), ns.Config.BankAlt()
    local all = {}
    for _, item in ipairs(listed.here) do all[#all + 1] = { item = item, kind = "here" } end
    for _, item in ipairs(listed.alt) do all[#all + 1] = { item = item, kind = "alt" } end
    for _, item in ipairs(listed.kept or {}) do all[#all + 1] = { item = item, kind = "kept" } end
    local _, _, first = pager.Clamp(#all, Dock.ROWS)
    local nStacks = stackCount(listed.here)
    -- Short: a heading is one line, never past the window's edge in a wide font (Codex review, 2026-12-06);
    -- what Bank does is on the button and in the row's tooltip.
    hereHead:SetText(string.format("To bank here  |cffaaaaaapress a row to keep it; %d stack%s|r", nStacks,
        nStacks == 1 and "" or "s"))
    win.at(hereHead, 22, -78)
    local y = -98
    altHead:Hide()
    keptHead:Hide()
    if #listed.here == 0 and first == 0 then -- its own line, above what goes to the bank alt
        emptyLabel:SetText((Dock.AtBank() or Dock.Blocker() == Dock.NO_WINDOW) and "Nothing in your bags is tagged BH."
            or "Open your bank to deposit.")
        win.at(emptyLabel, 28, y)
        emptyLabel:Show()
        y = y - 20
    else
        emptyLabel:Hide()
    end
    local altShown, keptShown = false, false
    for i, row in ipairs(rows) do
        local entry = all[first + i]
        if entry then
            if entry.kind == "alt" and not altShown then
                altShown = true
                y = y - 6
                win.at(altHead, 22, y)
                altHead:Show()
                y = y - 20
            end
            if entry.kind == "kept" and not keptShown then
                keptShown = true
                y = y - 6
                win.at(keptHead, 22, y)
                keptHead:Show()
                y = y - 20
            end
            fillRow(row, entry.item, entry.kind, hold, bankAlt)
            win.at(row.button, 16, y)
            y = y - ROW
        else
            row.item, row.kind = nil, nil
            row.button:Hide()
            row.bank:Hide()
            for _, seg in ipairs(row.segs) do seg:Hide() end
        end
    end
    y = y - 6
    if pager.Update() then
        win.at(pager.next, -24, y, "TOPRIGHT")
        y = y - 28
    end
    y = flip.Layout(y, flip.Fill(Dock.Busy(), bankAlt))
    if status then
        statusLabel:SetText((status.warn and "|cffffb060" or "|cffb6ff9a") .. status.text .. "|r")
        win.at(statusLabel, 28, y)
        statusLabel:Show()
        y = y - 32
    else
        statusLabel:Hide()
    end
    local free = Dock.FreeSlots()
    if free ~= nil and open then
        freeLabel:SetText(string.format("%d free bank slot%s", free, free == 1 and "" or "s"))
        win.at(freeLabel, 28, y)
        freeLabel:Show()
        y = y - 18
    else
        freeLabel:Hide()
    end
    depositButton:SetText(Dock.DepositText(nStacks, moving, Dock.Blocker()))
    win.at(depositButton, 24, y)
    win.at(doneButton, -24, y, "TOPRIGHT")
    if boardSwitch then
        win.at(boardSwitch, -24 - W.WidthOf(doneButton, 100) - 6, y, "TOPRIGHT")
        if Dock.Busy() then boardSwitch:Disable() else boardSwitch:Enable() end
    end
    win.Finish(y, false)
end

--- The shown row button holding `itemID`, its segment for "here" / "alt", its Bank button ("bank"), or nil
--- (specs).
function Dock.RowFor(itemID, side)
    for _, row in ipairs(rows) do
        if row.button:IsShown() and row.item and row.item.itemID == itemID then
            if not side then return row.button end
            if side == "bank" then return row.bank:IsShown() and row.bank or nil end
            local seg = row.segs[side == "alt" and 2 or 1]
            return seg:IsShown() and seg or nil
        end
    end
    return nil
end

-- `auto`: it opened by itself. Left folded before (pick 3A: Widgets.FoldRemembered), its bar comes up
-- instead, docked where the window would be.
local function show(source, auto)
    status = nil
    pager.page = 1
    local side = docker.Place(Dock.Host())
    if auto and W.FoldRemembered(frame) then
        W.ShowFolded(frame)
        Dock.Refresh()
        return "folded"
    end
    frame:Show()
    frame:Raise()
    Dock.Refresh()
    ns.Log.Add("ui", "bank dock shown by %s (%s; %d to bank, %d to the alt)", tostring(source), side, #listed.here, #listed.alt)
end

-- Why it opened by itself, or didn't (AGENTS "Stability": the vendor dock's line, Vendor.OpenDecision).

--- Pure: does the dock open by itself at a bank, and the reason in words. `s` = { feature (switch bankDock), opens
--- (Quick setup's "Open at the bank"), shown (it is open already), here, alt (items listed), stored (items in the bank
--- for another character, on the board) }.
function Dock.OpenDecision(s)
    if not s.feature then return false, "switched off (/mw feature bankDock on)" end
    if not s.opens then return false, "\"Open at the bank\" is off (Quick setup)" end
    if s.shown then return false, "it was open already" end
    if (s.here or 0) + (s.alt or 0) + (s.stored or 0) <= 0 then return false, "nothing to bank" end
    return true, "opened"
end

--- Pure: the line a bank opening leaves: what there was to bank, then what the dock did. `stored`: how many items the
--- bank holds for other characters.
function Dock.VisitText(items, did, stored)
    local n, alt = stackCount(items.here or {}), stackCount(items.alt or {})
    return string.format("%d stack%s to bank%s%s: %s", n, n == 1 and "" or "s",
        alt > 0 and string.format(", %d for the bank alt", alt) or "",
        (stored or 0) > 0 and string.format(", %d item%s in it for your characters", stored, stored == 1 and "" or "s") or "",
        tostring(did))
end
--- What the dock did at the last bank opening (specs, /mw report), or nil before the first.
function Dock.LastVisit() return lastVisit end

--- The bank button, Triangle at the bank, or /mw bank: open or close the dock.
function Dock.Toggle(source)
    ns.lastCommand = tostring(source)
    if not frame then Dock.Create() end
    if W.Unfold(frame, source) then return end -- folded: the button, or Triangle, opens it as it was
    if frame:IsShown() then
        frame:Hide()
        return
    end
    show(source)
end

--- /mw report: what the client's bank answers, and the last run.
function Dock.ReportLines()
    local bank, f = rawget(_G, "C_Bank"), bankFrame()
    local free = Dock.FreeSlots()
    local _, whose = Dock.Host()
    return { string.format("bank dock: BankFrame %s, window %s, C_Bank.CanUseBank %s, bank type %s, open %s, blocker %s,"
        .. " free slots %s, button %s, last placed %s, opens by itself %s",
        f and "yes" or "no", whose or "none", type(bank) == "table" and type(bank.CanUseBank) == "function" and "yes" or "no",
        tostring(bankType()), tostring(open), tostring(Dock.Blocker()), free ~= nil and tostring(free) or "unknown",
        button and "yes" or "no", docker and docker.Side() or "never",
        ns.Config.Opens("bank") and "on" or "off (Quick setup)"), "bank dock last run: " .. last,
        "bank dock last visit: " .. (lastVisit or "none this session"), "in the bank for others: " .. ns.Stored.Describe(open) }
end

ns.On("PLAYER_LOGIN", function()
    Dock.Create()
    ns.BankWhere.OnChanged(function()
        if frame and frame:IsShown() and not Dock.Busy() then Dock.Refresh() end
    end)
    -- A lock toggled anywhere (Alt+click, L3, the Locks window): an item kept here and unlocked elsewhere
    -- goes back on the list, one locked elsewhere leaves it (as the vendor dock's).
    ns.Locks.OnChanged(function(itemID, locked)
        for id in pairs(kept) do -- (without an item ID: several at once)
            if not locked and (itemID == nil or itemID == id) and not ns.Locks.IsItemLocked(id) then kept[id] = nil end
        end
        if frame and frame:IsShown() and not Dock.Busy() then Dock.Refresh() end
    end)
end)
ns.On("BANKFRAME_OPENED", function()
    open = true
    kept, refused = {}, {}
    visits = visits + 1
    if not frame then return end
    -- Beside the bank when there is something to list (switch bankDock); the button is always there.
    -- Unless Quick setup switched that off (Config.Opens; operator, 2026-12-03): then only a press opens it.
    lastVisit = "the bag scan didn't finish: see the log's error line"
    local items = Dock.Items()
    lastVisit = Dock.VisitText(items, "opening it didn't finish: see the log's error line")
    local stored = ns.Board.Chosen() and ns.Stored.Count(ns.Stored.Groups()) or 0
    local opens, did = Dock.OpenDecision({ feature = ns.Features.On("bankDock"), opens = ns.Config.Opens("bank"),
        shown = frame:IsShown(), here = #items.here, alt = #items.alt, stored = stored })
    if opens and show("the bank opening", true) == "folded" then did = "opened folded, as you left it" end
    lastVisit = Dock.VisitText(items, did, stored)
    ns.Log.Add("bank", "bank visit %d: %s", visits, lastVisit)
    Dock.Refresh()
    -- A bag addon's bank window comes up after this event: look again on the next frame and a moment later.
    local function again()
        if open and follow() then Dock.Refresh() end
    end
    C_Timer.After(0, again)
    C_Timer.After(Dock.SETTLE, again)
end)
ns.On("BANKFRAME_CLOSED", function()
    open = false
    kept = {} -- the lock outlives the visit; the Kept list doesn't
    ns.Moves.CountStays()
    runs = runs + 1 -- a run in progress is over, whatever opens next
    if frame and not Dock.Busy() then W.Close(frame) end -- the window, or its folded bar
    Dock.Refresh()
end)
ns.On("BAG_UPDATE_DELAYED", function()
    if open and not Dock.Busy() then Dock.Refresh() end
end)
ns.On("INPUT_DEVICE_INTERFACE_TRANSITION", function() Dock.Refresh() end)
