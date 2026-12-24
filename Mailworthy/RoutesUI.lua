-- The Mail routing window (/mw routing, friends or bindings; the settings' Mail routing... button, the
-- Mailworthy window's Mail routing... button; media/settings-routing-prototype.png, operator 2026-11-22:
-- "go with B, move them, call it Mail routing"; before, the friends window), one view at a time:
--   list (always where it opens), in the order Mailworthy routes: the player's own bindings, each with
--     its price cap stepper, scope (all my characters / this character), for an Enchanting binding its
--     Gear switch on a third line ("Gear: all green and blue" / "Gear: only when disenchanting pays
--     more"; media/disenchant-binding-prototype.png), where the mail goes (the friend, or the
--     character of theirs that has the profession, as their own Mailworthy reported) and Remove;
--     then "Add a binding..." and, while one of this account's other crafters isn't bound yet,
--     "Suggested (N)..." (the Suggested bindings window, SuggestUI.lua);
--     the guild's rules (whose template, its rules, "Guild rules: on / off"
--     in one press, Guild...); the bank alt (who gets the rest, Change... / Choose...: the settings'
--     picker); Mail ledger... on the bottom row;
--   add, step 1: pick a player (party, guild, own characters, Mailworthy users;
--     online first; their professions shown); step 2: pick the profession (theirs
--     suggested). Binding saves and returns to the list; Back goes one step back.
--     A row the player already bound to that player reads "Healing potions: Bound", lit, and removes
--     that binding on its second press ("Sure?"), staying on step 2 (operator, 2026-12-11: a press on
--     one said "Not bound: already bound.", a dead end; pick "Bound, remove there").
--     For a guild rule, step 1 lists this character and the guild's members only and
--     the rule goes to the draft, back in the guild view;
--   guild (/mw guild, the settings' Guild button; 2026-11-07: "I want a new button for
--     guild inside the mailworthy settings, seems weird its in the friends tab"): who
--     shared the guild's template, "Guild rules: on / off" in one press, and its rules
--     (why one is left out here); for the guild master and officers (Guild.lua) the
--     rules being edited, each with its cap stepper and Remove (the Enchanting rule with its
--     Gear switch too; a member reads it on the rule's cap line), "Add a rule...",
--     "Publish to guild".
-- Every control is a
-- button, so the controller drives it (PadKey "settings" set, Nav); nothing needs typing.
local _, ns = ...


local UI = {}
ns.RoutesUI = UI

UI.BINDING_ROWS, UI.CANDIDATE_ROWS, UI.PROFESSION_ROWS = 4, 6, 12 -- class items, healing and mana potions, Food, 8 professions
local WIDTH = 560
local BIND_ROW, LIST_ROW = 50, 26
local GEAR_LINE = 26     -- an Enchanting row's third line: the Gear switch
local CAP_WIDTH = 220
local BIND_TOP = -92
local GUILD_LINE = -66   -- the guild template line in the guild view
local GUILD_HELP = -96   -- what the rules do, under it
local GUILD_TOP = -138   -- the first rule row in the guild view
local LIST_TOP = -72
-- "Guild rules": the name its switch and the list's heading have (operator, 2026-12-10, pick 7A; it was
-- "Guild materials" while a template held materials only).
UI.TITLE = { routing = "Mail routing", guild = "Guild rules" }
UI.SUB = "Where your mail goes, in order: your bindings, the guild's rules, then the bank alt."
local GUILD_TEXT_WIDTH = WIDTH - 56 - 140 - 90 - 12 -- the list's guild line, left of its two buttons

local W = ns.Widgets

local win, frame, views, bindHead, stepLabel, chosenLabel, emptyBindings, bindPager, candPager, refreshButton
local addButton, backButton, doneButton, ledgerButton, guildButton, hint
local suggestedButton -- the list's Suggested (N)...: this account's other crafters not bound yet (SuggestUI)
local guildLabel, guildToggle, publishButton
local guildHead, guildLine, guildListToggle, bankHead, bankLine, changeAltButton -- the list's guild and bank alt lines
local bindingRows, candidateRows, professionRows = {}, {}, {}
local candidates, picked = {}, nil
local foodStep = false -- step 2's Food row was pressed: the rows are the kinds of eater (UI.FoodOptions)
local rowBound = {} -- step 2's rows as drawn: the key of the binding a row would remove, or nil (it binds)
local view = "list"
local guildFromList = false -- the guild view was opened from the list (its Guild... button): Back returns there
local marked -- a name on screen carries the Mailworthy mark: the footer says what it means
local target = "me" -- what the add view makes: "me" (a binding) or "guild" (a template rule)

function UI.Frame() return frame end
--- The line under the step label (the picked player, or the guild view's help).
function UI.ChosenLabel() return chosenLabel end
function UI.Picked() return picked end
--- "list" (the bindings), "add" (step 1: a player; step 2, once picked: the profession) or
--- "guild" (the guild template: on / off, its rules; the editor for the guild master and officers).
function UI.View() return view end
--- The hint line's label (specs measure the footer under it).
function UI.HintLabel() return hint end
--- Whether a name in the current view carries the Mailworthy mark (its key is in the footer).
function UI.Marked() return marked end
--- The footer line (the mark's key, the controller legend), for specs.
function UI.Footer() return win and win.legend:GetText() end
--- What the add view makes: "me" (a binding) or "guild" (a guild template rule).
function UI.Target() return target end
--- The buttons each view shows (Widgets.Views), for specs.
function UI.Views() return views end

local function setHint(text) if hint then hint:SetText(text or "") end end

-- `text` (default: the name) with the Mailworthy mark when `name` runs Mailworthy (Comms.Mark).
local function withMark(name, text)
    local out, m = ns.Comms.Mark(name, text)
    marked = marked or m
    return out
end

local function at(widget, x, y, point) win.at(widget, x, y, point) end

--- Pure: the cap as the rule it is: "10s each or more: to my bank alt", or "no price cap".
function UI.CapText(route)
    if not route.cap then return "no price cap" end
    return ns.Valuation.Money(route.cap) .. " each or more: to my bank alt"
end

--- Pure: a guild rule in force has no buttons: its cap line also says the Gear switch when the
--- guild set it ("10s each or more: to my bank alt; gear only when disenchanting pays more").
function UI.GuildCapText(rule)
    local text = UI.CapText(rule)
    if ns.Routes.TakesGear(rule) and rule.gear == ns.Routes.GEAR_DE then
        text = text .. "; gear only when disenchanting pays more"
    end
    return text
end

--- Pure: what the footer says after a press on a binding's Gear switch (short: the list view's
--- footer line is narrow) or on a draft rule's.
function UI.GearHint(route, draft)
    local on = route and route.gear == ns.Routes.GEAR_DE
    if draft then
        return (on and "Enchanting: gear only when disenchanting pays more." or "Enchanting: all green and blue gear.")
            .. " Publish to guild to send the change."
    end
    return on and "Other gear follows your normal rule." or "All green and blue gear goes."
end

--- What the bound player mailed this account beyond what it mailed back (Ledger.lua), as a
--- grey suffix for their binding row, or "" (only this side ever shows).
function UI.OwedText(name)
    if not ns.Ledger.On() then return "" end
    local net = ns.Ledger.Net(name)
    if net <= 0 then return "" end
    return " |cffaaaaaa(you've received " .. ns.Valuation.Money(net) .. " more from them)|r"
end

--- Pure: the guild template line's text and its toggle's ("Guild rules: on" / "off" / "Use guild
--- rules" before the player chose), or nil toggle when there is no template. `fromText` shows in
--- place of the author's name (with the Mailworthy mark).
function UI.GuildText(template, canPublish, fromText, extra)
    if not template then
        return canPublish and "No guild template yet: add a rule for each profession, then Publish to guild."
            or "No guild template yet: your guild master or an officer makes it here.", nil
    end
    local n = #(template.rules or {}) + (tonumber(extra) or 0) -- `extra`: its food and potion rules
    local text = string.format("Guild template from %s: %d rule%s", fromText or tostring(template.from), n, n == 1 and "" or "s")
    if template.use == nil then return text .. " |cff33ff99(new)|r", "Use guild rules" end
    return text, template.use and "Guild rules: on" or "Guild rules: off"
end

-- A binding row's buttons act on what the row shows: row.kind "route" (a binding: Routes),
-- "draft" (a guild template rule being edited: Guild), "guild" (a guild rule in force: no buttons).
local function createBindingRows()
    for i = 1, UI.BINDING_ROWS do
        local row = {}
        row.text = W.Label(frame, "GameFontHighlight")
        row.text:SetWidth(420)
        row.text:SetJustifyH("LEFT")
        -- Two presses (UX review U7): "Sure?" for 3 seconds, the second press removes.
        row.remove = W.ConfirmButton(frame, "Remove", "Sure?", 80, function()
            if not row.key then return end
            if row.kind == "draft" then
                ns.Guild.DraftRemove(row.key)
                setHint("Rule removed. Publish to guild to send the change.")
                UI.Refresh()
            elseif ns.Routes.Remove(row.key) then
                setHint("Binding removed.")
                UI.Refresh()
                ns.MailWindow.RefreshIfShown()
            end
        end, "MailworthyFriendsRemove" .. i, function()
            setHint(row.kind == "draft" and "Press Remove again to take this rule out of the draft."
                or "Press Remove again to remove this binding.")
            UI.Refresh()
        end)
        row.cap = W.Label(frame, "GameFontHighlightSmall")
        row.cap:SetWidth(CAP_WIDTH)
        row.cap:SetJustifyH("LEFT")
        local function step(dir)
            if not row.key then return end
            if row.kind == "draft" then ns.Guild.DraftStepCap(row.key, dir) else ns.Routes.StepCap(row.key, dir) end
            UI.Refresh()
        end
        row.capDown = W.Button(frame, "-", 26, function() step(-1) end, "MailworthyFriendsCapDown" .. i)
        row.capUp = W.Button(frame, "+", 26, function() step(1) end, "MailworthyFriendsCapUp" .. i)
        row.scope = W.Button(frame, "", 150, function()
            if row.key and row.kind == "route" then
                local moved, why = ns.Routes.ToggleScope(row.key)
                if moved then setHint("") elseif why then setHint("|cffff8040Not changed: " .. why .. ".|r") end
            end
            UI.Refresh()
        end, "MailworthyFriendsScope" .. i)
        -- The Gear switch (an Enchanting binding or draft rule only): one press, the text is the rule.
        row.gear = W.Button(frame, "", 300, function()
            if not row.key then return end
            if row.kind == "draft" then
                if not ns.Guild.DraftToggleGear(row.key) then return end
                setHint(UI.GearHint(ns.Guild.DraftGet(row.key), true))
            elseif row.kind == "route" then
                if not ns.Routes.ToggleGear(row.key) then return end
                setHint(UI.GearHint(ns.Routes.Get(row.key)))
                ns.MailWindow.RefreshIfShown()
            end
            UI.Refresh()
        end, "MailworthyFriendsGear" .. i)
        row.widgets = { row.text, row.remove, row.cap, row.capDown, row.capUp, row.scope, row.gear }
        bindingRows[i] = row
    end
    emptyBindings = W.Label(frame, "GameFontHighlightSmall")
    emptyBindings:SetWidth(WIDTH - 56)
    emptyBindings:SetJustifyH("LEFT")
    bindPager = W.Pager(frame, "MailworthyFriendsBindPage", function() UI.Refresh() end)
    addButton = W.Button(frame, "Add a binding...", 140, function()
        target = view == "guild" and "guild" or "me"
        view, picked = "add", nil
        setHint("")
        UI.Reload(target == "guild" and "guild rule" or "binding")
        UI.Refresh()
    end, "MailworthyFriendsAdd")
    -- Beside it on the list (operator, 2026-12-06, media/alt-bindings-prototype.html pick 1A): the Suggested
    -- bindings window, while one of this account's other characters has a crafting profession not bound yet.
    -- It carries a count: it grows with it, never cut.
    suggestedButton = W.AutoGrow(W.Button(frame, ns.SuggestUI.ButtonText(0), 130, function() ns.SuggestUI.Show(frame) end,
        "MailworthyFriendsSuggested"), 130)
    W.Tip(suggestedButton, nil, "Your other characters here with a crafting profession: bind its materials to them in one press.")
end

-- Places a binding's row; returns the height its first line took past one line (0 where the client can't
-- measure): a line on two ("... to Bob (you've received 12g 40s more from them)") landed on the cap line
-- and its - / + (UX review M1).
local function placeRow(row, y)
    at(row.text, 28, y - 4)
    at(row.remove, -24, y, "TOPRIGHT")
    local extra = (y - 4 - 24) - W.Under(row.text, y - 4, 24)
    y = y - extra
    at(row.cap, 28, y - 28)
    at(row.capDown, 252, y - 24)
    at(row.capUp, 282, y - 24)
    at(row.scope, -24, y - 24, "TOPRIGHT")
    at(row.gear, 24, y - 24 - GEAR_LINE)
    return extra
end

-- "Guild rules: on / off" (or "Use guild rules"), in the guild view and on the list's guild line.
local function toggleGuildRules()
    local was = ns.Guild.InUse()
    if ns.Guild.ToggleUse() then
        setHint(was and "Guild rules off: your materials no longer follow the guild template."
            or "Guild rules on: the guild's rules apply after your own bindings and professions.")
        ns.MailWindow.RefreshIfShown()
    end
    UI.Refresh()
end

local function createGuild()
    guildLabel = W.Label(frame, "GameFontHighlight")
    guildLabel:SetWidth(WIDTH - 56 - 160)
    guildLabel:SetJustifyH("LEFT")
    guildToggle = W.Button(frame, "", 140, toggleGuildRules, "MailworthyFriendsGuildRules")
    -- Two presses (UX review U7): it goes to every member of the guild.
    publishButton = W.ConfirmButton(frame, "Publish to guild", "Sure?", 150, function()
        local ok, err = ns.Guild.Publish()
        if not ok then
            setHint("|cffff8040Not published: " .. tostring(err) .. ".|r")
        else
            local text = "Guild template published: " .. ns.Guild.RulesText(ns.Guild.AllRules()) .. "."
            setHint(text)
            ns.Print(text .. " Members who turn the guild rules on mail these materials, food and potions.")
        end
        UI.Refresh()
    end, "MailworthyFriendsPublish", function()
        setHint("Press again to send these rules to every member of your guild.")
        UI.Refresh()
    end)
end

local function createAdd()
    stepLabel = W.Label(frame, "GameFontHighlight")
    stepLabel:SetPoint("TOPLEFT", 28, -46)
    stepLabel:SetWidth(WIDTH - 250)
    stepLabel:SetJustifyH("LEFT")
    refreshButton = W.Button(frame, "Refresh list", 100, function()
        UI.Reload("refresh")
        UI.Refresh()
    end, "MailworthyFriendsRefresh")
    refreshButton:SetPoint("TOPRIGHT", -24, -42)
    candPager = W.Pager(frame, "MailworthyFriendsPage", function() UI.Refresh() end)
    chosenLabel = W.Label(frame, "GameFontHighlightSmall")
    chosenLabel:SetPoint("TOPLEFT", 28, LIST_TOP - 2)
    chosenLabel:SetWidth(WIDTH - 56)
    chosenLabel:SetJustifyH("LEFT")
    for i = 1, UI.CANDIDATE_ROWS do
        local b = W.Button(frame, "", WIDTH - 48, function() UI.Pick(i) end, "MailworthyFriendsPick" .. i)
        b:SetPoint("TOPLEFT", 24, LIST_TOP - (i - 1) * LIST_ROW)
        b:Hide()
        candidateRows[i] = b
    end
    for i = 1, UI.PROFESSION_ROWS do
        -- A row that binds acts on its first press; one that shows a binding (": Bound") removes it on
        -- the second, like every Remove (Widgets.ConfirmButton's `needs`).
        local b = W.ConfirmButton(frame, "", "Sure?", WIDTH - 48, function() UI.Bind(i) end,
            "MailworthyFriendsProfession" .. i, function()
                setHint("Press again to remove this binding.")
                UI.Refresh()
            end, function() return rowBound[i] ~= nil end)
        b:SetPoint("TOPLEFT", 24, LIST_TOP - 24 - (i - 1) * LIST_ROW)
        b:Hide()
        professionRows[i] = b
    end
    backButton = W.Button(frame, "Back", 100, function()
        if view == "add" and picked and foodStep then
            foodStep = false -- back to what the player can get
        elseif view == "add" and picked then
            picked = nil
        elseif view == "add" and target == "guild" then
            view = "guild"
        else
            view = "list"
        end
        setHint("")
        UI.Refresh()
    end, "MailworthyFriendsBack")
end

function UI.Create()
    if frame then return frame end
    win = W.Shell({ name = "MailworthyFriendsFrame", width = WIDTH, height = 400, title = UI.TITLE.routing,
        sub = UI.SUB, log = "mail routing window", refresh = function() UI.Refresh() end })
    frame = win.frame
    bindHead = W.Label(frame, "GameFontNormal")
    bindHead:SetText("Your bindings")
    createBindingRows()
    createGuild()
    createAdd()
    hint = W.Label(frame, "GameFontHighlightSmall")
    hint:SetJustifyH("LEFT")
    hint:SetWidth(WIDTH - 56)
    doneButton = win.Done("MailworthyFriendsDone")
    ledgerButton = W.Button(frame, "Mail ledger...", 120, function() ns.LedgerUI.Show(frame) end, "MailworthyFriendsLedger")
    W.Tip(ledgerButton, nil, "What other players mailed you beyond what you mailed back, and the whole mail log.")
    -- The list's guild line: whose template, Guild rules: on / off, and Guild... (the guild view; its
    -- Back returns here). 2026-11-07: "I want a new button for guild inside the mailworthy settings":
    -- since 2026-11-22 it is Settings > Mail routing... > Guild....
    guildHead = W.Label(frame, "GameFontNormal")
    guildHead:SetText("Guild rules")
    guildLine = W.Label(frame, "GameFontHighlight")
    guildLine:SetWidth(GUILD_TEXT_WIDTH)
    guildLine:SetJustifyH("LEFT")
    guildListToggle = W.Button(frame, "", 140, toggleGuildRules, "MailworthyFriendsListGuildRules") -- 140, as its twins
    W.Tip(guildListToggle, nil, "Turn the guild's rules on or off for your materials: they apply after your own bindings.")
    guildButton = W.Button(frame, "Guild...", 90, function() UI.OpenGuild(true) end, "MailworthyFriendsGuild")
    W.Tip(guildButton, nil, "The guild's template and its rules; the guild master and officers edit it here.")
    -- The bank alt line: who gets the rest worth selling; Change... opens the settings' picker.
    bankHead = W.Label(frame, "GameFontNormal")
    bankHead:SetText("Bank alt: the rest worth selling")
    bankLine = W.Label(frame, "GameFontHighlight")
    bankLine:SetWidth(WIDTH - 56 - 110)
    bankLine:SetJustifyH("LEFT")
    changeAltButton = W.Button(frame, "Change...", 96, function() ns.SettingsUI.Show(frame, "pick") end,
        "MailworthyFriendsChangeAlt")
    W.Tip(changeAltButton, nil, "Pick the character that receives the mail, or say this character is the bank alt.")
    local pooled = { emptyBindings, bindPager.next, candPager.next, refreshButton, guildToggle, publishButton,
        addButton, backButton, guildListToggle, suggestedButton }
    for _, row in ipairs(bindingRows) do
        for _, w in ipairs(row.widgets) do pooled[#pooled + 1] = w end
    end
    for _, b in ipairs(candidateRows) do pooled[#pooled + 1] = b end
    for _, b in ipairs(professionRows) do pooled[#pooled + 1] = b end
    views = W.Views({
        list = { win.sub, bindHead, addButton, guildHead, guildLine, guildButton, bankHead, bankLine, changeAltButton,
            ledgerButton, doneButton },
        guild = { stepLabel, guildLabel, chosenLabel, doneButton },
        add = { stepLabel, chosenLabel, backButton, doneButton },
    }, pooled)
    views.Show("list")
    return frame
end

--- Re-read who can be bound (the roster is asked for and other Mailworthys are asked to say
--- hello). For a guild rule: this character (its author), then guild members only.
local function gather(reason)
    candidates = ns.Routes.Candidates()
    -- You first (2026-11-14): bind a profession to yourself, one you have or plan to pick up.
    local me = ns.Routes.Me()
    if me and target ~= "guild" then table.insert(candidates, 1, me) end
    if target == "guild" then
        local members = { ns.Routes.Me() }
        for _, c in ipairs(candidates) do
            if c.sources.guild then members[#members + 1] = c end
        end
        candidates = members
    end
    ns.Log.Add("ui", "friends window: %d candidates (%s)", #candidates, tostring(reason))
end

function UI.Reload(reason)
    ns.Routes.RequestRoster()
    if ns.Comms then ns.Comms.Ask() end
    gather(reason)
end

function UI.Candidates() return candidates end

local function show(widgets, on)
    for _, w in ipairs(widgets) do
        if on then w:Show() else w:Hide() end
    end
end

--- Rows for `list` from `top`; `kindOf(r)` names each row's kind. Returns the y below the last row,
--- and below the pager, which sits under the list's last row when there is more than one page
--- (UX review U5: never on the heading line the D-pad has to walk back up to).
local function fillRows(list, top, kindOf, emptyText)
    local _, _, first = bindPager.Clamp(#list, UI.BINDING_ROWS)
    local shown, y = 0, top
    for i, row in ipairs(bindingRows) do
        local r = list[first + i]
        local kind = r and kindOf(r) or nil
        local key = r and (kind == "draft" and ns.Guild.RuleId(r) or r.key) or nil
        if key ~= row.key or kind ~= row.kind then W.Disarm(row.remove) end -- the row shows another one now
        row.kind, row.key = kind, key
        show(row.widgets, false)
        if r then
            if row.kind == "draft" then
                local me = tostring(r.to):lower() == tostring(ns.PlayerName()):lower()
                row.text:SetText(ns.Routes.What(r) .. " |cffffd100to " .. withMark(r.to) .. "|r"
                    .. (me and " |cffaaaaaa(you)|r" or ""))
            elseif row.kind == "guild" then
                local why = ns.Guild.Why(r, ns.Routes.Personal(), ns.Characters.Professions(), ns.PlayerName())
                row.text:SetText(ns.Routes.What(r) .. " |cffffd100to " .. withMark(r.to) .. "|r"
                    .. (why and (" |cffaaaaaa(not here: " .. why .. ")|r") or ""))
            else
                local to, crafter = ns.Routes.Recipient(r)
                row.text:SetText(ns.Routes.What(r) .. " |cffffd100to " .. withMark(r.to) .. "|r"
                    .. (crafter and (" |cffaaaaaa(delivered to " .. withMark(to) .. ")|r") or "") .. UI.OwedText(r.to))
            end
            -- A guild rule in force has no buttons: its cap line is wider and says the Gear switch.
            row.cap:SetWidth(row.kind == "guild" and (WIDTH - 56) or CAP_WIDTH)
            row.cap:SetText(row.kind == "guild" and UI.GuildCapText(r) or UI.CapText(r))
            row.scope:SetText(ns.Routes.SCOPES[r.scope] or tostring(r.scope))
            show({ row.text, row.cap }, true)
            show({ row.remove, row.capDown, row.capUp }, row.kind ~= "guild")
            show({ row.scope }, row.kind == "route")
            local gear = row.kind ~= "guild" and ns.Routes.GearText(r) or nil
            if gear then
                row.gear:SetText(gear)
                W.SetToggled(row.gear, r.gear == ns.Routes.GEAR_DE)
                row.gear:Show()
            end
            shown = shown + 1
            local extra = placeRow(row, y) -- once its text is set: a first line on two lines takes more
            y = y - BIND_ROW - (gear and GEAR_LINE or 0) - extra
        end
    end
    if #list == 0 then
        emptyBindings:SetText(emptyText)
        at(emptyBindings, 28, top - 4)
        emptyBindings:Show()
    else
        emptyBindings:Hide()
    end
    y = y - (shown == 0 and 30 or 0)
    if bindPager.Update() then
        at(bindPager.next, -24, y + 2, "TOPRIGHT")
        y = y - 28
    end
    return y
end

--- The hint on its own line above the bottom row (when it says something); returns the bottom row's y:
--- under the hint as drawn (Codex review, 2026-12-03: a hint on three lines, "Potions now go to Bob (healing
--- potions only: a warrior has no mana). Remove it any time; ...", ran into Back and Done), two lines at least.
local function hintLine(y)
    local text = hint:GetText()
    if text and text ~= "" then
        at(hint, 28, y - 6)
        hint:Show()
        return W.Under(hint, y - 6, 38, 8)
    end
    hint:Hide()
    return y - 10
end

--- Pure: the list's guild line and its toggle's text (nil: no toggle). `on`: the guild template
--- feature; `guild`: the player's guild, or nil; `fromText`: the author (with the Mailworthy mark).
function UI.GuildLineText(on, guild, template, fromText, extra)
    if not on then return "Switched off (/mw feature guildTemplate on).", nil end
    if not guild then return "Not in a guild.", nil end
    if not template then return "No guild template yet.", nil end
    local n = #(template.rules or {}) + (tonumber(extra) or 0) -- `extra`: its food and potion rules
    local text = string.format("From %s: %d rule%s", fromText or tostring(template.from), n, n == 1 and "" or "s")
    local _, toggle = UI.GuildText(template, false, fromText, extra)
    return text .. (template.use == nil and " |cff33ff99(new)|r" or ""), toggle
end

--- The list's guild and bank alt lines, from `y` (under Add a binding...); returns the y under them.
local function fillListLines(y)
    at(guildHead, 20, y)
    y = y - 22
    local on = ns.Guild.On()
    local template = on and ns.Guild.Template() or nil
    local text, toggle = UI.GuildLineText(on, on and ns.Guild.Mine() or nil, template,
        template and withMark(template.from) or nil, on and #ns.Guild.ExtraRules() or 0)
    guildLine:SetText(text)
    at(guildLine, 28, y - 4)
    at(guildButton, -24, y, "TOPRIGHT")
    if toggle then
        guildListToggle:SetText(toggle)
        W.SetToggled(guildListToggle, ns.Guild.InUse())
        at(guildListToggle, -24 - 90 - 6, y, "TOPRIGHT")
        guildListToggle:Show()
    else
        guildListToggle:Hide()
    end
    y = y - 32
    at(bankHead, 20, y)
    y = y - 22
    local bankAlt = ns.Config.BankAlt()
    local mark
    if bankAlt then
        local _, m = ns.Comms.Mark(bankAlt)
        marked = marked or m
        mark = m and ns.Comms.MARK or nil
    end
    bankLine:SetText(ns.SettingsUI.BankAltText(bankAlt, ns.Config.IsBankAltHere(), ns.Config.Choices(), mark))
    at(bankLine, 28, y - 4)
    changeAltButton:SetText(bankAlt and "Change..." or "Choose...")
    at(changeAltButton, -24, y, "TOPRIGHT")
    return y - 30
end

--- Pure: what the guild view says under the template line.
function UI.GuildHelp(canPublish)
    if canPublish then
        return "Members who turn the guild rules on mail each profession's own materials to the player named "
            .. "(you too). Their own bindings and professions come first. Food and potions go only while they "
            .. "suit that player's level."
    end
    return "With the guild rules on, each profession's own materials go to the player named. "
        .. "Your own bindings and professions come first. Food and potions go only while they suit that "
        .. "player's level."
end

--- The guild view's head: the template line with its one-press toggle, then what the rules do.
local function fillGuildHead(canPublish)
    local name = ns.Guild.Mine()
    stepLabel:SetText("|cffffd100Guild template|r" .. (name and (" for " .. name) or ""))
    local text, toggle
    if not ns.Guild.On() then
        text = "The guild template is switched off (/mw feature guildTemplate on)."
    elseif not name then
        text = "Not in a guild (or the game hasn't said which yet)."
    else
        local template = ns.Guild.Template()
        text, toggle = UI.GuildText(template, canPublish, template and withMark(template.from) or nil,
            #ns.Guild.ExtraRules())
    end
    guildLabel:SetText(text)
    at(guildLabel, 28, GUILD_LINE - 4)
    guildLabel:Show()
    if toggle then
        guildToggle:SetText(toggle)
        W.SetToggled(guildToggle, ns.Guild.InUse())
        at(guildToggle, -24, GUILD_LINE, "TOPRIGHT")
        guildToggle:Show()
    else
        guildToggle:Hide()
    end
    chosenLabel:SetText(name and ns.Guild.On() and UI.GuildHelp(canPublish) or "")
    at(chosenLabel, 28, GUILD_HELP)
    chosenLabel:Show()
end

local function fillCandidates()
    local _, _, first = candPager.Clamp(#candidates, UI.CANDIDATE_ROWS)
    local shown = 0
    for i, b in ipairs(candidateRows) do
        local c = candidates[first + i]
        if c then
            b:SetText(ns.Routes.CandidateText(c, withMark(c.name)))
            b:Show()
            shown = shown + 1
        else
            b:Hide()
        end
    end
    refreshButton:Show()
    if #candidates == 0 then
        stepLabel:SetText("|cffaaaaaa1 of 2|r  Nobody to " .. (target == "guild" and "name yet" or "bind yet"))
        chosenLabel:SetText(target == "guild" and "The guild roster may take a moment: press Refresh list."
            or ("Join a group, be in a guild (the roster may take a moment), or log in on another of "
            .. "your characters once, then press Refresh list."))
        chosenLabel:Show()
        return LIST_TOP - 40
    end
    stepLabel:SetText("|cffaaaaaa1 of 2|r  |cffffd100" .. (target == "guild" and "Which guild member gets them?"
        or "Who should get your materials?") .. "|r")
    return LIST_TOP - shown * LIST_ROW
end

-- What one of step 2's options stands for, as a binding's key names it ("potions:healing", "food:tank",
-- "class:MAGE", a profession's ID); "food" for the Food row, which only leads to the kinds of eater.
local function whatOf(p)
    if type(p) ~= "table" then return nil end
    if p.food then return "food" end
    return (p.potions and ns.Routes.POTIONS[p.potions]) or (p.foodGroup and ns.Routes.FOOD[p.foodGroup])
        or (p.class and ("class:" .. tostring(p.class))) or p.id
end

--- The player's own saved binding that step 2's option `p` stands for with `candidate` as its player: its
--- key and the binding, or nil. Never a short-lived one (a press on its row saves it: Routes.Add), never a
--- guild rule, never the Food row (it only leads to the kinds of eater).
function UI.BoundKey(candidate, p)
    local name = candidate and ns.Routes.Clean(candidate.name) or nil
    if not name or type(p) ~= "table" or p.food then return nil end
    local what = whatOf(p)
    if not what then return nil end
    local key = ns.Routes.Key(what, name)
    local r = ns.Routes.Get(key)
    if not r or ns.Routes.TEMP[r.scope] then return nil end
    return key, r
end

-- Step 2's rows the player already bound to `candidate`: `bound` (the binding's key) and the name the list
-- has for it with what it is ("Healing potions: Bound"; operator, 2026-12-11, pick "Bound, remove there").
local function markBound(list, candidate)
    for _, p in ipairs(list) do
        local key, r = UI.BoundKey(candidate, p)
        if key then p.bound, p.text = key, ns.Routes.What(r) .. ": Bound" end
    end
    return list
end

--- Step 2's choices for the picked player: their class's items first when their class is known
--- (operator, 2026-11-08: a mage-only scroll to a mage friend; not for guild rules, which are
--- per profession), then potions (a tester, 2026-12-03; the operator's pick 5A: under the class row),
--- a row for each kind (operator, 2026-12-04: "Two rows replace it", "Healing
--- potions / Mana potions"; no Mana potions row for a warrior or a rogue: "No Mana row for them"), then
--- Food (Food.lua; operator, 2026-12-09, pick 5A: one row, which then asks what the player eats:
--- UI.FoodOptions). Potions and Food are guild rules too since 2026-12-10 (media/guild-food-prototype.html;
--- before: never, the potions sheet's pick 4A and the food sheet's 6A), then
--- every crafting profession. { { id, class, potions ("healing" / "mana"), food, toClass, text, suggested,
--- bound }, ... }; `bound`: the key of the player's own binding the row already is (UI.BoundKey; its text
--- then says so; never for a guild rule).
function UI.Options(candidate, forGuild)
    local list = {}
    local class = candidate and ns.Classes.Token(candidate.class)
    if class and not forGuild then
        local name = ns.Classes.Name(class)
        -- With the class's own skill items (ClassSkills.lua): "Rogue items (lockboxes, and what only a rogue can use)".
        local skillItems = ns.ClassSkills.ItemsText(class)
        list[#list + 1] = { class = class, suggested = true,
            text = skillItems and string.format("%s items (%s, and what only a %s can use)", name, skillItems, name:lower())
                or string.format("%s items (only a %s can use them)", name, name:lower()) }
    end
    do -- (a guild rule too: operator, 2026-12-10, "the health/mana pots dont have guild equivalents")
        -- This character as the player (Routes.Me: no class on it): its own class.
        local toClass = class or (candidate and candidate.sources and candidate.sources.me and ns.Classes.Mine()) or nil
        for _, kind in ipairs(ns.Potions.KINDS) do
            if ns.Potions.Offered(kind, toClass) then
                list[#list + 1] = { potions = kind, toClass = toClass, text = ns.Potions.NAMES[kind] }
            end
        end
        if ns.Features.On(ns.Food.FEATURE) then
            list[#list + 1] = { food = true, toClass = toClass, text = "Food (the buffed food they eat: pick which next)" }
        end
    end
    local suggested = {}
    for _, p in ipairs(candidate and ns.Routes.Suggested(candidate) or {}) do suggested[p.id] = true end
    for _, p in ipairs(ns.Routes.Professions()) do
        list[#list + 1] = { id = p.id, text = p.name .. " (" .. p.mats .. ")", suggested = suggested[p.id] == true }
    end
    return forGuild and list or markBound(list, candidate)
end

--- Step 2 after its Food row: the kinds of eater a food binding can name (Food.GROUPS), the one the
--- player's class most likely is lit (a friend's talents aren't known: the press says which).
--- { { foodGroup, toClass, text, suggested, bound }, ... } (`bound` as UI.Options).
function UI.FoodOptions(candidate, forGuild)
    local class = candidate and ns.Classes.Token(candidate.class)
    local toClass = class or (candidate and candidate.sources and candidate.sources.me and ns.Classes.Mine()) or nil
    local likely = ns.Food.GroupFor(toClass)
    local list = {}
    for _, group in ipairs(ns.Food.GROUPS) do
        list[#list + 1] = { foodGroup = group, toClass = toClass, suggested = group == likely,
            text = ns.Food.GROUP_NAMES[group] .. " (" .. ns.Food.GROUP_MATS[group] .. ")" }
    end
    return forGuild and list or markBound(list, candidate)
end

--- Step 2's rows right now: what the player can get, or after the Food row what they eat.
local function stepOptions()
    if foodStep then return UI.FoodOptions(picked, target == "guild") end
    return UI.Options(picked, target == "guild")
end

local function fillProfessions()
    local first = withMark(picked.name, tostring(picked.name):match("^(%S+)") or picked.name)
    stepLabel:SetText("|cffaaaaaa2 of 2|r  |cffffd100" .. (foodStep and ("What does " .. first .. " eat?")
        or ("What should " .. first .. " get" .. (target == "guild" and " from the guild" or "") .. "?")) .. "|r")
    chosenLabel:SetText(ns.Routes.CandidateText(picked, withMark(picked.name)))
    chosenLabel:Show()
    local shown = 0
    local options = stepOptions()
    for i, b in ipairs(professionRows) do
        local p = options[i]
        -- Another binding on this row now, or none: a "Sure?" armed for the one before is cancelled.
        if (p and p.bound or nil) ~= rowBound[i] then W.Disarm(b) end
        rowBound[i] = p and p.bound or nil
        if p then
            W.SetConfirmText(b, p.text)
            -- suggested: the green fill (UX review U6: one way to show it); bound: a toggle that is on.
            W.SetToggled(b, p.suggested or p.bound ~= nil)
            b:Show()
            shown = shown + 1
        else
            b:Hide()
        end
    end
    if hint:GetText() == nil or hint:GetText() == "" then
        setHint("Over the cap (" .. ns.Valuation.Money(ns.Routes.DEFAULT_CAP) .. " each to start) a material goes to "
            .. "your bank alt instead.")
    end
    return LIST_TOP - 24 - shown * LIST_ROW
end

--- Step 2 is left: none of its rows waits for a second press, none stands for a binding.
function UI.ForgetRows()
    for i, b in ipairs(professionRows) do
        W.Disarm(b)
        rowBound[i] = nil
    end
end

--- Show the widgets of the current view, place the footer under the last row, size the window.
function UI.Refresh()
    if not frame then return end
    local list, guild, add = view == "list", view == "guild", view == "add"
    marked = false
    if not (add and picked) then UI.ForgetRows() end
    win.title:SetText((guild or (add and target == "guild")) and UI.TITLE.guild or UI.TITLE.routing)
    views.Show(view)
    local y
    if list then
        local top = BIND_TOP
        at(bindHead, 20, top + 22)
        y = fillRows(ns.Routes.Personal(), top, function() return "route" end,
            "None yet: press Add a binding to pick a player, then the profession whose materials they get.")
        addButton:SetText("Add a binding...")
        addButton:Show()
        at(addButton, 24, y)
        local open = #ns.Suggest.Open(ns.Suggest.Alts())
        if open > 0 then
            suggestedButton:SetText(ns.SuggestUI.ButtonText(open))
            at(suggestedButton, 24 + W.WidthOf(addButton, 140) + 8, y)
            suggestedButton:Show()
        end
        y = fillListLines(y - 34)
        y = hintLine(y)
        at(ledgerButton, 24, y)
        at(doneButton, -24, y, "TOPRIGHT")
    elseif guild then
        local canPublish = ns.Guild.On() and ns.Guild.CanPublish()
        fillGuildHead(canPublish)
        local template = ns.Guild.On() and ns.Guild.Template() or nil
        if canPublish then
            y = fillRows(ns.Guild.DraftAll() or {}, GUILD_TOP, function() return "draft" end,
                "No rules yet: press Add a rule to pick yourself or a guild member, then the profession whose "
                .. "materials they get.")
        else
            y = fillRows(template and ns.Guild.AllRules() or {}, GUILD_TOP, function() return "guild" end,
                template and "This template has no rules." or "")
        end
        y = hintLine(y)
        if canPublish then
            addButton:SetText("Add a rule...")
            W.SetConfirmText(publishButton, ns.Guild.DraftChanged() and "Publish to guild" or "Send again")
            at(addButton, 24, y)
            at(publishButton, 174, y)
            show({ addButton, publishButton }, true)
        end
        if guildFromList then
            at(backButton, -134, y, "TOPRIGHT")
            backButton:Show()
        end
        at(doneButton, -24, y, "TOPRIGHT")
    else
        at(chosenLabel, 28, LIST_TOP - 2) -- the guild view moves it under its template line
        if picked then
            y = fillProfessions()
        else
            chosenLabel:Hide()
            y = fillCandidates()
        end
        y = hintLine(y)
        -- Step 1's pager on the bottom row, left of Back (UX review U5: never on the heading line).
        if not picked and candPager.Update() then at(candPager.next, -134 - 100 - 8, y, "TOPRIGHT") end
        at(backButton, -134, y, "TOPRIGHT")
        backButton:Show()
        at(doneButton, -24, y, "TOPRIGHT")
    end
    win.Finish(y, marked)
end

--- Step 1: a player.
function UI.Pick(i)
    local c = candidates[(candPager.page - 1) * UI.CANDIDATE_ROWS + i]
    if not c then return end
    picked, foodStep = c, false
    setHint("")
    UI.Refresh()
end


--- Step 2: the profession; a binding is saved for all the account's characters here, a
--- guild rule goes to the draft (published with Publish to guild).
function UI.Bind(i)
    local p = picked and stepOptions()[i]
    if not p or not picked then return end
    -- A row is pressed for the binding it shows, or for none, as drawn. Changed since (a Remove in the
    -- mail window, a binding made elsewhere, rows that moved up or down): redraw, and the next press is
    -- for what it then says. A "Sure?" never binds, and never removes another binding than the one it
    -- asked about; a first press never removes.
    if (p.bound or nil) ~= rowBound[i] then
        setHint("")
        UI.Refresh()
        return
    end
    if p.food then -- the Food row: which kind of eater, next
        foodStep = true
        setHint(target == "guild" and "Each member's own characters come first: a food one of them is best for never goes to the guild."
            or "Your own characters come first: a food one of them is best for never goes to a binding.")
        UI.Refresh()
        return
    end
    if p.bound then -- the player's own binding (never a guild rule: UI.Options): the second press
        if ns.Routes.Remove(p.bound) then
            setHint("Binding removed.")
            UI.Refresh()
            ns.MailWindow.RefreshIfShown()
        end
        return
    end
    if target == "guild" and not p.class then
        -- A profession's rule, or a food or potion rule (its kind's name; the member's class: no Mana
        -- potions rule for a warrior or a rogue).
        local what = (p.foodGroup and ns.Routes.FOOD[p.foodGroup]) or (p.potions and ns.Routes.POTIONS[p.potions]) or p.id
        local rule, err = ns.Guild.DraftAdd(picked.name, what, p.toClass)
        if not rule then
            setHint("|cffff8040Not added: " .. tostring(err) .. ".|r")
            return
        end
        setHint(string.format("%s to %s%s. Publish to guild to send it.", ns.Routes.What(rule), rule.to,
            err and (" (was " .. tostring(err) .. ")") or ""))
        picked, view, foodStep = nil, "guild", false
        UI.Refresh()
        return
    end
    if target == "guild" then return end -- a class's items are never a guild rule
    local route, err
    if p.potions then
        route, err = ns.Routes.Add(picked.name, ns.Routes.POTIONS[p.potions], { class = p.toClass })
    elseif p.foodGroup then
        route, err = ns.Routes.Add(picked.name, ns.Routes.FOOD[p.foodGroup], { class = p.toClass })
    else
        route, err = ns.Routes.Add(picked.name, p.class or p.id)
    end
    if not route then
        setHint("|cffff8040Not bound: " .. tostring(err) .. ".|r")
        return
    end
    local text = ns.Routes.IsMe(route.to)
        and string.format("%s now stay with you%s. Remove it any time.", ns.Routes.What(route),
            route.scope == "character" and "" or ": your other characters mail them here")
        or string.format("%s now go to %s. Remove it any time; at the mailbox, Skip once drops it for one visit.",
            ns.Routes.What(route), route.to)
    setHint(text)
    ns.Print(text)
    picked, view, foodStep = nil, "list", false
    UI.Refresh()
    ns.MailWindow.RefreshIfShown()
end

--- `opener`: the Mailworthy window whose button opened it (placed beside that), or nil (centred).
--- It opens on the list, bindings or none (Add a binding... is one press from there).
function UI.Show(opener)
    if not frame then UI.Create() end
    win.Show(opener, function()
        picked, target, guildFromList, foodStep = nil, "me", false, false
        view = "list"
        bindPager.page, candPager.page = 1, 1
        setHint("")
        UI.Reload("shown")
    end)
end

--- The guild view: the template, on / off, and for the guild master and officers its editor.
--- `fromList`: opened from this window's list (its Back returns there).
function UI.OpenGuild(fromList)
    picked, target, view, guildFromList, foodStep = nil, "guild", "guild", fromList == true, false
    bindPager.page, candPager.page = 1, 1
    setHint("")
    ns.Routes.RequestRoster()
    if ns.Guild.On() and not ns.Guild.Template() then ns.Guild.Ask("guild window") end
    UI.Refresh()
    ns.Log.Add("ui", "guild window shown")
end

--- The guild view (/mw guild, the settings' Guild button). `opener` as for UI.Show.
function UI.ShowGuild(opener)
    if not frame then UI.Create() end
    -- Through the Shell's Show: already open, the controller's highlight still moves to it.
    win.Show(opener, function() UI.OpenGuild(false) end)
end

function UI.Toggle()
    if frame and frame:IsShown() then frame:Hide() else UI.Show() end
end

function UI.RefreshIfShown()
    if frame and frame:IsShown() then UI.Refresh() end
end

local function reloadIfShown(reason)
    if frame and frame:IsShown() and view == "add" and not picked then
        gather(reason)
        UI.Refresh()
    end
end

ns.On("PLAYER_LOGIN", function() UI.Create() end)
ns.On("GUILD_ROSTER_UPDATE", function() reloadIfShown("roster") end)
ns.On("GROUP_ROSTER_UPDATE", function() reloadIfShown("group") end)
ns.On("CHAT_MSG_ADDON", function(prefix)
    if ns.Comms and prefix == ns.Comms.PREFIX then reloadIfShown("hello") end
end)
-- Any other view: a new Mailworthy user can be a name on screen (Comms.Mark).
ns.Comms.OnMarksChanged(function()
    if frame and frame:IsShown() and not (view == "add" and not picked) then UI.Refresh() end
end)
