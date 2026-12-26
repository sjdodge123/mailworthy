-- The mail window's notices, over the bindings block (MailWindow.lua): each is a label and 0-2
-- buttons on its right, shown only when it has something to say (UX review A5: one helper for all).
--   setup  nothing is set up yet (no bank alt, no binding): Setup and Not now (SetupUI.lua)
--   ask    a profession barely trained (skill 25 or below) that keeps something in the bags and whose switch
--          was never set: "First Aid is at 5. Leveling it here?" with that switch, Here | Alt | Off. Any
--          answer is saved and it is never asked again (operator, 2026-12-23, pick "Ask once at the
--          mailbox"; a player trained Cooking and First Aid only for quests and everything was banked)
--   held   this character holds what others of the account stored here (Held.lua): "Holding 3 stacks for
--          Androl", with Send back, a toggle for this visit (operator, 2026-12-23, pick "Held list + Send
--          back"): on, they are on the Mailing list to who they are held for
--   stale  prices are old: rescan Auctionator (Stale.lua)
--   owed   pay back: what another player mailed this account beyond what it mailed back (Ledger.lua);
--          only this side ever shows. One line (operator, 2026-11-29: "reduce the real estate the ledger
--          section on the mail window takes up"; media/bank-dock-prototype.html, pick 4A; it was three rows,
--          about 68 px): "You owe Bob 1g 49s", a small meter of what's been paid back so far with a lighter
--          part for what this Send would pay them (the list's mail to that player, at this character's
--          values; 2026-11-22, phase 2 of docs/RECOMMENDATIONS.md), "Send pays 70s", then Ideas (MailIdeas)
--          and Ledger.... Mark part paid is in the ledger window, on each player's row (LedgerUI.lua)
-- Under them, the payback ideas (MailIdeas.lua) and the suggested bindings (MailSuggestions.lua: crafters in
-- the group and your own characters).
local _, ns = ...

local UI = ns.MailWindow
local S = UI.shared
local W = ns.Widgets

local GAP = 4 -- between a notice's buttons

--- A notice: `def` = { height, labelY, buttonY, buttons = { { text, width, onClick, name }, ... } }.
--- Created at login, hidden.
local function banner(def)
    local b = { def = def, buttons = {} }
    local used = 0
    for i, spec in ipairs(def.buttons or {}) do
        b.buttons[i] = W.AutoGrow(W.Button(S.frame, spec[1], spec[2], spec[3], spec[4]))
        b.buttons[i]:Hide()
        used = used + spec[2] + (i > 1 and GAP or 0)
    end
    b.label = W.Label(S.frame, "GameFontHighlightSmall")
    b.label:SetWidth(S.WIDTH - 48 - (used > 0 and used + 12 or 0))
    b.label:SetJustifyH("LEFT")
    b.label:Hide()
    return b
end

--- Show `text` (nil: hide the notice); `texts` (optional) renames its buttons. Returns whether it shows.
local function setBanner(b, text, texts)
    b.label:SetText(text or "")
    for i, button in ipairs(b.buttons) do
        if texts and texts[i] then button:SetText(texts[i]) end
    end
    for _, w in ipairs({ b.label, unpack(b.buttons) }) do
        if text then w:Show() else w:Hide() end
    end
    return text ~= nil
end

--- Place a shown notice with its top at `y`; returns the y under it.
local function placeBanner(b, y)
    S.at(b.label, 24, y + b.def.labelY)
    local x = -24
    for i = #b.buttons, 1, -1 do
        S.at(b.buttons[i], x, y + b.def.buttonY, "TOPRIGHT")
        x = x - W.WidthOf(b.buttons[i], b.def.buttons[i][2]) - GAP
    end
    -- The text has what the buttons, at the width they grew to, leave (the owed line sets its own).
    if not b.def.ownLabel then b.label:SetWidth(S.WIDTH - 48 + (x + 24) - (#b.buttons > 0 and 8 or 0)) end
    return y - b.def.height
end


local stale, owed, setup, ask, held
local asked -- the Config.ProfessionSwitches entry the question on screen is about

--- The width of the owed line's Ledger... button as drawn (MailIdeas puts Ideas left of it).
function S.LedgerWidth() return W.WidthOf(owed.buttons[1], S.LEDGER_WIDTH) end
local meter = {}  -- bg, paid, next (textures), pays (label)
local METER_WIDTH, METER_HEIGHT = 56, 8
local OWED_WIDTH = 140 -- the notice's text at its least; the meter starts after it
local OWED_MAX = 300   -- ... and at its most: a longer one is cut there, so the meter keeps its place on the line
S.LEDGER_WIDTH, S.IDEAS_WIDTH = 70, 70 -- the line's two buttons (MailIdeas places its own)

function S.CreateBanners()
    setup = banner({ height = 32, labelY = 0, buttonY = 2, buttons = {
        { "Setup", 70, function() ns.SetupUI.Show(S.frame) end, "MailworthyMailSetupStart" },
        { "Not now", 76, function() ns.SetupUI.Dismiss() end, "MailworthyMailSetupNot" } } })
    local switch = {}
    for i, mode in ipairs(ns.Valuation.MODES) do
        switch[i] = { ns.SettingsUI.MODE_TEXT[mode], 56, function() UI.AnswerProfession(mode) end,
            "MailworthyMailAsk" .. ns.SettingsUI.MODE_TEXT[mode] }
    end
    ask = banner({ height = 32, labelY = -5, buttonY = 0, buttons = switch })
    if ask.label.SetWordWrap then ask.label:SetWordWrap(false) end -- one line: never onto the notice under it
    for i, mode in ipairs(ns.Valuation.MODES) do
        W.Tip(ask.buttons[i], nil, function() return ns.SettingsUI.ProfessionTip(asked, mode) end)
    end
    held = banner({ height = 28, labelY = -5, buttonY = 0, buttons = {
        { "Send back", 96, function() UI.ToggleSendBack() end, "MailworthyMailSendBack" } } })
    if held.label.SetWordWrap then held.label:SetWordWrap(false) end
    W.Tip(held.buttons[1], "Send back", function() return UI.SEND_BACK_TIP end)
    stale = banner({ height = 32, labelY = 0, buttonY = 0 })
    owed = banner({ height = 28, labelY = -5, buttonY = 0, ownLabel = true, buttons = {
        { "Ledger...", S.LEDGER_WIDTH, function() ns.LedgerUI.Show(S.frame) end, "MailworthyMailLedger" } } })
    owed.label:SetWidth(OWED_WIDTH)
    if owed.label.SetWordWrap then owed.label:SetWordWrap(false) end
    W.Tip(owed.buttons[1], "Mail ledger", function() return UI.OwedTip() end)
    local frame = S.frame
    meter.bg = frame:CreateTexture(nil, "ARTWORK")
    meter.bg:SetColorTexture(0.07, 0.05, 0.08, 0.9)
    meter.paid = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    meter.paid:SetColorTexture(0.71, 0.42, 0.82, 0.95)
    meter.next = frame:CreateTexture(nil, "ARTWORK", nil, 2)
    meter.next:SetColorTexture(0.56, 0.9, 0.69, 0.85)
    for _, t in ipairs({ meter.bg, meter.paid, meter.next }) do t:SetHeight(METER_HEIGHT) end
    meter.pays = W.Label(frame, "GameFontHighlightSmall")
    meter.pays:SetJustifyH("LEFT")
    if meter.pays.SetWordWrap then meter.pays:SetWordWrap(false) end
    for _, w in pairs(meter) do w:Hide() end
    S.CreateIdeas()
    S.CreateSuggestions()
end

--- The profession to ask about for a scan (Config.ProfessionSwitches' entry), or nil: a crafting profession
--- at SetupUI.LOW_SKILL or below whose switch nobody set, on Here, that keeps something of `result` in the
--- bags right now. One at a time: the next is asked once this one is answered.
function UI.AskProfession(result)
    if not ns.Features.On("askProfession") then return nil end
    local settings = result and result.settings or {}
    -- Does this profession keep `item`: the one named on its row, or another that uses it too (linen: the
    -- row says Tailoring, and First Aid keeps it as well; Codex review, 2026-12-24)?
    local function keeps(p, item)
        local r = item.result
        if not r or not r.neededBy or r.ownSkill then return false end
        if r.neededBy == p.name then return true end
        for _, own in ipairs(settings.professions or {}) do
            if type(own) == "table" and tonumber(own.skillLine) == p.key then
                return ns.Valuation.NeededBy(item, { own }, settings.tiers, settings.priceOf) ~= nil
            end
        end
        return false
    end
    for _, p in ipairs(ns.Config.ProfessionSwitches()) do
        if not p.classSkill and not p.set and p.mode == "here" and p.rank and p.rank <= ns.SetupUI.LOW_SKILL then
            for _, item in ipairs(result and result.keep or {}) do
                if keeps(p, item) then return p end
            end
        end
    end
    return nil
end

--- Pure: the question.
function UI.AskText(p)
    if not p then return nil end
    return string.format("%s is at %d. Leveling it here?", tostring(p.name), p.rank)
end

--- Here, Alt or Off pressed on the question: that profession's switch, saved as Settings saves it. Returns true,
--- and what takes it back (Config.RestoreProfessionMode).
function UI.AnswerProfession(mode)
    local p = asked
    if not p or ns.Mailer.Busy() then return false end
    -- Only the question on screen is answered: a profession unlearned, or set elsewhere, since it was drawn
    -- is asked no more (Codex review, 2026-12-24).
    local now = UI.AskProfession(S.result)
    if not now or now.key ~= p.key then
        UI.Refresh()
        return false
    end
    local undo = ns.Config.SetProfessionMode(p.key, mode, "mailbox question")
    if not undo then return false end
    ns.Print(string.format("%s: %s on this character. Settings changes it.", p.name, ns.SettingsUI.MODE_TEXT[mode]))
    if ns.BankAlt then ns.BankAlt.Redraw() end
    ns.Mailer.Dismiss()
    UI.Refresh()
    return true, undo
end

UI.SEND_BACK_TIP = "Puts what this character holds for your others on the list, to go back to them. Nothing goes until you "
    .. "press Send. Off again when the mailbox closes."

--- Pure: what a scan holds for the account's other characters: stacks that stay (`stay`) or are on the list to
--- go back (`back`), merged ones that can't be sent (`mixed`), and their first names in the lists' order.
function UI.HeldCounts(result)
    local n = { stay = 0, back = 0, mixed = 0, names = {} }
    local seen = {}
    local function add(field, stacks, names)
        n[field] = n[field] + stacks
        for _, name in ipairs(names) do
            if not seen[name] then
                seen[name] = true
                n.names[#n.names + 1] = S.firstName(name)
            end
        end
    end
    for _, item in ipairs(result and result.mail or {}) do
        if item.result.sendBack then add("back", item.stacks, { item.result.to }) end
    end
    for _, item in ipairs(result and result.keep or {}) do
        local r = item.result
        if r.heldFor then
            add("stay", item.stacks, r.heldFor)
            if r.mixed then n.mixed = n.mixed + item.stacks end
        end
    end
    return n
end

-- "3 stacks", then up to two names and how many more.
local function heldWho(n)
    local names, more = { n.names[1], n.names[2] }, #n.names - 2
    return ns.Util.ListText(names, "nobody") .. (more > 0 and string.format(" +%d", more) or "")
end
local function stacksText(k) return string.format("%d stack%s", k, k == 1 and "" or "s") end

--- Pure: the held notice, "Holding 3 stacks for Androl and Cid" or "Going back: 3 stacks to Androl"; nil when
--- nothing is held.
function UI.HeldText(n)
    if n.back > 0 then return string.format("Going back: %s to %s", stacksText(n.back), heldWho(n)) end
    if n.stay > 0 then return string.format("Holding %s for %s", stacksText(n.stay), heldWho(n)) end
    return nil
end

--- The Send back button (mouse, or Cross on it): on for this visit, or off.
function UI.ToggleSendBack()
    if ns.Mailer.Busy() or not ns.Held.On() then return end
    ns.lastCommand = "Mailworthy Send back"
    ns.Mailer.Dismiss()
    ns.Held.SetBack(not ns.Held.SendingBack())
    S.pages.mail, S.pages.stay = 1, 1
    UI.Refresh()
    local n = UI.HeldCounts(S.result)
    local text = "Send back off: what is held here stays."
    if ns.Held.SendingBack() then
        text = n.back > 0 and "Send back on: " .. stacksText(n.back) .. " on the list. Check it, then press Send."
            or "Send back on, but nothing held here can go back."
        if n.mixed > 0 then
            text = text .. " " .. stacksText(n.mixed) .. " of several characters' items: split to send back."
        end
    end
    ns.Print(text)
end

--- Pure: the copper this Send would pay `owner` back: the list's mail to that player (any character
--- of theirs, `ownerOf`) at this character's values (`valueOf(link)`: a unit value or nil, as the
--- ledger records a send). Unpriced items count nothing.
function UI.SendShare(mail, owner, ownerOf, valueOf)
    local total = 0
    if not owner then return 0 end
    for _, item in ipairs(mail or {}) do
        local to = item.result and item.result.to
        if to and tostring(ownerOf(to)):lower() == tostring(owner):lower() then
            local unit = valueOf(item.link)
            if unit then total = total + unit * (tonumber(item.count) or 1) end
        end
    end
    return total
end

--- Pure: the meter's line, "Paid back 25s of 1g 74s · this Send pays 70s more, 1g 4s left".
function UI.MeterText(paid, total, share, net)
    local m = ns.Valuation.Money
    local text = string.format("Paid back %s of %s", m(paid), m(total))
    if share and share > 0 then
        local pays = math.min(share, net)
        text = text .. string.format(" |cff8ee6b0· this Send pays %s more, %s left|r", m(pays), m(net - pays))
    end
    return text
end

--- Pure: beside the meter: "Send pays 70s" while the list mails that player something, else what has
--- been paid back so far ("25s of 1g paid back"), else nothing.
function UI.PaysText(paid, total, share, net)
    local m = ns.Valuation.Money
    if share and share > 0 then return "|cff8ee6b0Send pays " .. m(math.min(share, net)) .. "|r" end
    if paid and paid > 0 then return string.format("|cffaaaaaa%s of %s paid back|r", m(paid), m(total)) end
    return ""
end

--- The text beside the meter, for specs.
function UI.MeterLine() return meter.pays and meter.pays:GetText() or "" end

--- The Ledger... button's tooltip: the whole sentence the line shortens, the meter in words, and where
--- Mark paid went.
function UI.OwedTip()
    local m = S.owedMeter
    if not m then return "What other players mailed you beyond what you sent back." end
    return string.format("%s %s. Mark paid and Mark part paid are in the ledger, on each player's row.",
        ns.Ledger.DebtText(m.name, m.net) or "", UI.MeterText(m.paid, m.total, m.share, m.net))
end

--- The pay-back line for the ledger's debts (Ledger.Debts: most first), or nil: "You owe Bob 1g 49s",
--- with "(+1)" when more players are owed; the first name carries the Mailworthy mark (Comms.Mark). The
--- whole sentence is the Ledger... button's tooltip (UI.OwedTip).
function UI.OwedText(debts)
    local d = debts and debts[1]
    if not d then return nil end
    local text = string.format("You owe %s %s", S.withMark(d.name, S.firstName(d.name)), S.money(d.net))
    if #debts > 1 then text = text .. string.format(" |cffaaaaaa(+%d)|r", #debts - 1) end
    return text
end

--- The notices for a scan; sets `shown.setup`, `shown.ask`, `shown.held`, `shown.stale`, `shown.owed`, `shown.suggest` (UI.Layout).
function S.FillBanners(result, ctx, shown)
    shown.setup = setBanner(setup, not ctx.busy and ns.SetupUI.Wanted()
        and "New here? Setup takes four steps: your bank alt, your professions, your friends, the controls." or nil)
    asked = not ctx.busy and UI.AskProfession(result) or nil
    shown.ask = setBanner(ask, UI.AskText(asked))
    if asked then
        for i, mode in ipairs(ns.Valuation.MODES) do W.SetToggled(ask.buttons[i], asked.mode == mode) end
    end
    -- What is held here for the account's other characters, and Send back (Held.lua).
    shown.held = setBanner(held, UI.HeldText(UI.HeldCounts(result)))
    W.SetToggled(held.buttons[1], ns.Held.SendingBack())
    if ctx.busy then held.buttons[1]:Disable() else held.buttons[1]:Enable() end
    local okStale, nudge = pcall(ns.Stale.Current)
    shown.stale = setBanner(stale, okStale and ns.Stale.Text(nudge) or nil)
    local debts = ns.Ledger.On() and ns.Ledger.Debts() or {}
    shown.owed = setBanner(owed, UI.OwedText(debts))
    for _, w in pairs(meter) do w:Hide() end
    local d = debts[1]
    if d then
        local paid, total = ns.Ledger.PaidBack(d.name)
        -- While a send runs the list on screen stays as it was but the ledger counts each mail as it
        -- goes: no "this Send pays" then, or it would count what was already sent again (Codex review).
        local share = ctx.busy and 0
            or UI.SendShare(result and result.mail, d.name, ns.Ledger.Owner, ns.Ledger.UnitValue)
        S.owedMeter = { name = d.name, paid = paid, total = total, share = math.min(share, d.net), net = d.net }
        meter.pays:SetText(UI.PaysText(paid, total, share, d.net))
        for _, w in pairs(meter) do w:Show() end
    else
        S.owedMeter = nil
        meter.pays:SetText("")
    end
    S.FillIdeas(result, ctx, shown) -- payback ideas (MailIdeas.lua), under the owed notice
    -- The suggested bindings: not while a send runs, nor with the switch or the setting off.
    S.FillSuggestions(result, ctx, shown)
end

--- What waits at this mailbox, for the line at the top of the Leather board (BoardNotes.lua), what the player can
--- answer first: { { key, text, new, meter, buttons = { { text, press, on, tip, items } } }, ... }. Each button does
--- what the same one here does. `shown` as S.FillBanners left it. What is held for others isn't among them: it has
--- its own boards there.
function S.Notices(shown)
    local out = {}
    local function add(note)
        note.buttons = note.buttons or {}
        out[#out + 1] = note
    end
    if shown.ask then
        local p, buttons = asked, {}
        for i, mode in ipairs(ns.Valuation.MODES) do
            buttons[i] = { text = ns.SettingsUI.MODE_TEXT[mode], on = p.mode == mode,
                press = function()
                    local ok, undo = UI.AnswerProfession(mode)
                    if not ok then return end
                    ns.Moves.Did(string.format("%s: %s on this character. Settings changes it.", p.name,
                        ns.SettingsUI.MODE_TEXT[mode]), function() ns.Config.RestoreProfessionMode(undo) end)
                    UI.Refresh(true)
                end, tip = function() return ns.SettingsUI.ProfessionTip(p, mode) end }
        end
        add({ key = "ask:" .. tostring(p.key), text = ask.label:GetText(), buttons = buttons })
    end
    if shown.setup then
        add({ key = "setup", text = setup.label:GetText(), buttons = {
            { text = "Setup", press = function() ns.SetupUI.Show(S.frame) end },
            { text = "Not now", press = function() ns.SetupUI.Dismiss() end } } })
    end
    if shown.suggest then
        for _, note in ipairs(S.SuggestionNotices()) do add(note) end
    end
    if shown.owed or shown.ideas then
        local buttons = {}
        local ideas, name = UI.Ideas()
        if shown.ideas and #ideas > 0 then
            buttons[1] = { text = string.format("Ideas (%d)", #ideas), tip = "What you make that they could use.",
                press = function() ns.Board.Pop("ideas") end }
        end
        if shown.owed then
            buttons[#buttons + 1] = { text = "Ledger...", press = function() ns.LedgerUI.Show(S.frame) end,
                tip = function() return UI.OwedTip() end }
        end
        local pays = shown.owed and UI.MeterLine() or ""
        add({ key = "owed", meter = shown.owed and S.owedMeter or nil, buttons = buttons,
            text = shown.owed and (owed.label:GetText() .. (pays ~= "" and (" · " .. pays) or ""))
                or string.format("You make something %s could use.", tostring(name)) })
    end
    if shown.stale then add({ key = "stale", text = stale.label:GetText() }) end
    return out
end

--- Place the notices that show from `y` down (UI.Layout); returns the y under them.
function S.LayoutBanners(y, n)
    if n.setup then y = placeBanner(setup, y) end
    if n.ask then y = placeBanner(ask, y) end
    if n.held then y = placeBanner(held, y) end
    if n.stale then y = placeBanner(stale, y) end
    if n.owed then
        -- One line: the text, the meter, what this Send pays, then Ideas (MailIdeas, when there are any)
        -- and Ledger... on the right.
        local m = S.owedMeter
        if m then
            -- The text at its own width (operator, 2026-11-30: "You owe Gladwrap 2g 6..." in 140 px).
            local textWidth = math.min(OWED_MAX, math.max(OWED_WIDTH, (W.LabelWidth(owed.label) or 0) + 2))
            owed.label:SetWidth(textWidth)
            local x = 24 + textWidth + 6
            S.at(meter.bg, x, y - 8)
            meter.bg:SetWidth(METER_WIDTH)
            local paidW = m.total > 0 and math.floor(METER_WIDTH * m.paid / m.total) or 0
            local nextW = m.total > 0 and math.min(METER_WIDTH - paidW, math.floor(METER_WIDTH * m.share / m.total)) or 0
            S.at(meter.paid, x, y - 8)
            meter.paid:SetWidth(math.max(1, paidW))
            if paidW <= 0 then meter.paid:Hide() end
            S.at(meter.next, x + paidW, y - 8)
            meter.next:SetWidth(math.max(1, nextW))
            if nextW <= 0 then meter.next:Hide() end
            S.at(meter.pays, x + METER_WIDTH + 6, y - 5)
            meter.pays:SetWidth(math.max(1, S.WIDTH - 24 - (x + METER_WIDTH + 6) - 6 - S.LedgerWidth()
                - (n.ideas and (S.IdeasWidth() + GAP) or 0)))
        else
            owed.label:SetWidth(OWED_WIDTH)
        end
        n.owedY = y -- MailIdeas puts its Ideas button on this line
        y = placeBanner(owed, y)
    end
    y = S.LayoutIdeas(y, n)
    return S.LayoutSuggestions(y, n)
end
