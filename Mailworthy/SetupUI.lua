-- Quick setup (operator, 2026-11-29: "a quick setup button on the mail screen that provides a step by step on
-- setting up common controls and bindings"; media/bank-dock-prototype.html, view 3). One window, four steps and
-- a summary, buttons only:
--   1 Bank alt        one of this account's characters here, "this character is it", or none
--   2 Professions     a Here / Alt / Off switch per crafting profession of this character (the fix for one
--                     trained once and never leveled), and Sell what I gather
--   3 Friends, guild  the bindings it would suggest (this account's other crafters, one press each), the
--                     guild's rules on or off, Add a binding... (the Mail routing window)
--   4 Controls        the presses worth knowing, mouse and controller, and where pinned items bank
--   Done              what is now set
-- It decides nothing of its own: every press calls what Settings and Mail routing already call (Config,
-- Routes, Guild, Pins), and saves at once, so closing it half way loses nothing. It opens where it was
-- left (the step is kept for the session).
--
-- The way in: Setup in the mail window's title bar and in the bank dock's (for the mouse: not D-pad
-- stops, so the controller's start and its Up-to-Send shortcut stay as they were; Codex review,
-- 2026-11-29), Settings > Bags and more > Quick setup... (the controller's way), /mw setup, and, the first
-- time the mail window opens with nothing set up (no bank alt, no binding), a one-line notice with Setup
-- and Not now (MailBanners). MailworthyDB.setupDone / setupDismissed end that notice.
-- Keyboard/mouse: click. Controller: the D-pad moves Mailworthy's own highlight, Cross presses, Circle
-- closes (PadKey "settings" set, Nav); nothing needs typing.
local _, ns = ...

local UI = {}
ns.SetupUI = UI

UI.STEPS = { "alt", "professions", "routing", "controls", "done" }
-- What the Setup buttons say it is (the mail window's and the bank dock's: one sentence, said once).
UI.TIP = "Four steps: your bank alt, what you are leveling, your friends and guild, and the presses worth knowing."
UI.STEP_TEXT = { alt = "1 Bank alt", professions = "2 Professions", routing = "3 Friends", controls = "4 Controls" }
UI.CHOICES, UI.PROFESSIONS, UI.SUGGESTIONS = 5, 5, 3

local W = ns.Widgets
local WIDTH, ROW, TOP = 460, 26, -74
local win, frame, views
local step = "alt"
local stepButtons, backButton, nextButton, stepNote = {}, nil, nil, nil
local heads, leads = {}, {}
local choiceRows, altPager, hereButton, noneButton = {}, nil, nil, nil
local professionRows, professionNone, gatherButton = {}, nil, nil
local bindingsLine, suggestionRows, guildLine, guildToggle, addButton = nil, {}, nil, nil, nil
local controlsText, pinButton = nil, nil
local opensButtons = {}
local summaryText
-- The bindings made in this window since it opened (key -> true): only those does its Bound button take
-- back in one press. One made elsewhere (its own cap, scope or Gear switch) is Mail routing's to change
-- (Codex review, 2026-11-29: a press deleted it, and Bind made a default one in its place).
local boundHere = {}

function UI.Frame() return frame end
--- The step showing: "alt", "professions", "routing", "controls" or "done".
function UI.Step() return step end
--- Pure: a folded setup window's line (Widgets.Fold): "step 3 of 4", "done" on the last page.
function UI.FoldLine(current)
    for i, s in ipairs(UI.STEPS) do
        if s == current and i < #UI.STEPS then return string.format("step %d of %d", i, #UI.STEPS - 1) end
    end
    return "done"
end
function UI.Views() return views end
--- Step 3's "Your bindings: ..." line (specs measure the rows under it).
function UI.BindingsLine() return bindingsLine end
--- The summary as shown on the last page, for specs.
function UI.Summary() return summaryText and summaryText:GetText() end

local function at(widget, x, y, point) win.at(widget, x, y, point) end

--- Pure: the step after (`dir` 1) or before (-1) `current`, staying inside the list.
function UI.NextStep(current, dir)
    for i, s in ipairs(UI.STEPS) do
        if s == current then return UI.STEPS[math.max(1, math.min(#UI.STEPS, i + dir))] end
    end
    return UI.STEPS[1]
end

--- Is there nothing set up yet on this character's realm (no bank alt, no binding of the player's own)?
--- The mail window's first-time notice shows only then.
function UI.NothingSet()
    return ns.Config.BankAlt() == nil and #ns.Routes.Personal() == 0
end

--- Should the mail window show its "New here?" notice?
function UI.Wanted()
    return type(MailworthyDB) == "table" and MailworthyDB.setupDone ~= true and MailworthyDB.setupDismissed ~= true
        and UI.NothingSet()
end

--- Not now, on the notice: it doesn't come back.
function UI.Dismiss()
    MailworthyDB.setupDismissed = true
    if ns.MailWindow then ns.MailWindow.RefreshIfShown() end
end

local function changed()
    UI.Refresh()
    if ns.MailWindow then ns.MailWindow.RefreshIfShown() end
    if ns.BankDock and ns.BankDock.Frame() and ns.BankDock.Frame():IsShown() then ns.BankDock.Refresh() end
    if ns.SettingsUI then ns.SettingsUI.RefreshIfShown() end
    if ns.RoutesUI then ns.RoutesUI.RefreshIfShown() end
    if ns.BankAlt then ns.BankAlt.Redraw() end
end

--- Go to a step.
function UI.SetStep(s)
    for _, known in ipairs(UI.STEPS) do
        if known == s then step = s end
    end
    if step == "done" then MailworthyDB.setupDone = true end
    UI.Refresh()
    if step == "done" and ns.MailWindow then ns.MailWindow.RefreshIfShown() end
end

-- Step 1: the bank alt ------------------------------------------------------------------------

--- Pure: a known character's line: "Penny Ledgerwick  mage 6".
function UI.ChoiceText(c)
    local detail = c.known and (tostring(c.class or "?"):lower() .. " " .. tostring(c.level or "?")) or "not seen yet"
    return tostring(c.name) .. "  |cffaaaaaa" .. detail .. "|r"
end

local function pickAlt(name)
    if ns.Mailer.Busy() then return end
    local saved = ns.Config.SetBankAlt(name)
    if saved then ns.Print("Bank alt: " .. saved .. ". Mail goes only to this character.") end
    changed()
end

local function createAlt()
    for i = 1, UI.CHOICES do
        local b = views.Add("alt", W.Button(frame, "", WIDTH - 48, function()
            local c = choiceRows[i].choice
            if c then pickAlt(c.name) end
        end, "MailworthySetupChoice" .. i))
        choiceRows[i] = { button = b }
    end
    altPager = W.Pager(frame, "MailworthySetupAltPage", function() UI.Refresh() end)
    hereButton = views.Add("alt", W.Button(frame, "This character is my bank alt", WIDTH - 48, function()
        if ns.Mailer.Busy() then return end
        if ns.Config.IsBankAltHere() then ns.Config.ClearBankAlt() else ns.Config.SetBankAltHere() end
        changed()
    end, "MailworthySetupHere"))
    W.Tip(hereButton, nil, "This character receives the mail: nothing is mailed away from it. Use it on the bank alt itself,"
        .. " above all when it plays on a second WoW account.")
    noneButton = views.Add("alt", W.Button(frame, "No bank alt", WIDTH - 48, function()
        if ns.Mailer.Busy() then return end
        ns.Config.ClearBankAlt()
        changed()
    end, "MailworthySetupNone"))
    W.Tip(noneButton, nil, "Without a bank alt only your bindings mail; what is worth selling stays in your bags, tagged.")
end

local function fillAlt(y)
    local bankAlt, here = ns.Config.BankAlt(), ns.Config.IsBankAltHere()
    local choices = ns.Config.Choices()
    local _, _, first = altPager.Clamp(#choices, UI.CHOICES)
    for i, r in ipairs(choiceRows) do
        local c = choices[first + i]
        r.choice = c
        if c then
            r.button:SetText(UI.ChoiceText(c))
            W.SetToggled(r.button, bankAlt ~= nil and not here and c.name == bankAlt)
            at(r.button, 24, y)
            y = y - ROW
        else
            r.button:Hide()
        end
    end
    if altPager.Update() then
        at(altPager.next, -24, y, "TOPRIGHT")
        y = y - ROW
    end
    y = y - 4
    W.SetToggled(hereButton, here)
    at(hereButton, 24, y)
    y = y - ROW
    W.SetToggled(noneButton, bankAlt == nil)
    at(noneButton, 24, y)
    return y - ROW
end

-- Step 2: the professions -----------------------------------------------------------------------

UI.LOW_SKILL = 25 -- a profession at or under this is pointed out: trained once, perhaps never meant to be leveled

--- Pure: the line under a profession's switch: what its state does, with a nudge for one barely trained
--- that still keeps its materials here.
function UI.ProfessionNote(p)
    local does = (p.mode == "here" and (p.classSkill and "kept in your bags, to use here" or "kept to bank on this character (BH)"))
        or (p.mode == "alt" and "mailed to your bank alt to hold (BA)")
        or "valued like anything else: sold if it pays, else left for the vendor"
    local text = "Its " .. tostring(p.mats) .. ": " .. does .. "."
    if not p.classSkill and p.mode == "here" and p.rank and p.rank <= UI.LOW_SKILL then
        text = "|cff33ff99Skill " .. p.rank .. ": not leveling it here? Pick Alt or Off.|r " .. text
    end
    return text
end

local function professions()
    local list = ns.Config.ProfessionSwitches()
    for i = #list, UI.PROFESSIONS + 1, -1 do list[i] = nil end
    return list
end

local function createProfessions()
    professionNone = views.Add("professions", W.Label(frame, "GameFontDisableSmall"))
    professionNone:SetText("No crafting profession on this character: nothing to choose here.")
    for i = 1, UI.PROFESSIONS do
        local r = { buttons = {} }
        r.label = views.Add("professions", W.Label(frame, "GameFontHighlight"))
        r.note = views.Add("professions", W.Label(frame, "GameFontHighlightSmall"))
        r.note:SetWidth(WIDTH - 56)
        r.note:SetJustifyH("LEFT")
        for _, mode in ipairs(ns.Valuation.MODES) do
            local b = views.Add("professions", W.Button(frame, ns.SettingsUI.MODE_TEXT[mode], 56, function()
                local p = professions()[i]
                if not p or (p.classSkill and mode == "alt") then return end
                if ns.Config.SetProfessionMode(p.key, mode, "setup") then changed() end
            end, "MailworthySetupProf" .. i .. ns.SettingsUI.MODE_TEXT[mode]))
            W.Tip(b, nil, function() return ns.SettingsUI.ProfessionTip(professions()[i], mode) end)
            r.buttons[mode] = b
        end
        professionRows[i] = r
    end
    gatherButton = views.Add("professions", W.Button(frame, "", 200, function()
        ns.Config.Set("sellGathered", not ns.Config.Get("sellGathered"))
        changed()
    end, "MailworthySetupGather"))
    W.Tip(gatherButton, nil, "On: what this character's gathering professions bring in is mailed to be sold, not kept for"
        .. " its crafting professions.")
end

local function fillProfessions(y)
    local list = professions()
    if #list == 0 then
        at(professionNone, 28, y - 4)
        y = y - ROW
    else
        professionNone:Hide()
    end
    for i, r in ipairs(professionRows) do
        local p = list[i]
        if p then
            r.label:SetText(ns.SettingsUI.ProfessionText(p))
            at(r.label, 28, y - 5)
            for j, mode in ipairs(ns.Valuation.MODES) do
                local b = r.buttons[mode]
                W.SetToggled(b, p.mode == mode)
                at(b, 256 + (j - 1) * 60, y)
                if p.classSkill and mode == "alt" then b:Hide() end
            end
            y = y - ROW
            r.note:SetText(UI.ProfessionNote(p))
            at(r.note, 28, y)
            y = W.Under(r.note, y, 30) -- First Aid's note with its nudge is three lines
        else
            r.label:Hide()
            r.note:Hide()
            for _, b in pairs(r.buttons) do b:Hide() end
        end
    end
    local gathering = ns.Valuation.GatheringProfessions(ns.Characters.Professions())
    if #gathering > 0 then
        local on = ns.Config.Get("sellGathered") == true
        gatherButton:SetText("Sell what I gather: " .. (on and "on" or "off"))
        W.SetToggled(gatherButton, on)
        at(gatherButton, 24, y)
        y = y - ROW
    else
        gatherButton:Hide()
    end
    return y
end

-- Step 3: friends and the guild --------------------------------------------------------------------

--- The bindings setup would suggest: this account's other characters here with a crafting profession, a
--- line each (the first UI.SUGGESTIONS): { name, profession, professionName, key, bound }. The rows of the
--- Suggested bindings window (Routes.AltCrafters; operator, 2026-12-06, pick 1A: "Quick setup's step 3 lists
--- the same rows"): never the bank alt, a profession this character has itself, one another binding of the
--- player's names, or a pair they said "Not for" to. Whatever Settings > Suggestions says: a press opened this.
function UI.Suggestions()
    local ok, list = pcall(ns.Routes.AltCrafters, ns.Config.BankAlt())
    if not ok then ns.Log.Caught("setup", "alt crafters error: %s", tostring(list)) end
    if not ok or type(list) ~= "table" then return {} end
    for i = #list, UI.SUGGESTIONS + 1, -1 do list[i] = nil end
    return list
end

-- Bindings named in step 3's line before "and N more" (Codex review, 2026-12-24: with 100 to a list the
-- line could push the step's buttons off the screen). Mail routing lists them all.
UI.BINDINGS_NAMED = 12

--- Pure: "Your bindings: Enchanting to Bob, Leatherworking to Vela" / "No bindings yet: ...".
function UI.BindingsText(routes)
    if #routes == 0 then return "No bindings yet: everything worth selling goes to your bank alt." end
    local parts = {}
    for i, r in ipairs(routes) do
        if i > UI.BINDINGS_NAMED then
            return string.format("Your bindings: %s and %d more (Add a binding... lists them all).",
                table.concat(parts, ", "), #routes - UI.BINDINGS_NAMED)
        end
        parts[#parts + 1] = tostring(ns.Routes.What(r)) .. " to " .. (tostring(r.to):match("^(%S+)") or tostring(r.to))
    end
    return "Your bindings: " .. table.concat(parts, ", ") .. "."
end

local function createRouting()
    bindingsLine = views.Add("routing", W.Label(frame, "GameFontHighlightSmall"))
    bindingsLine:SetWidth(WIDTH - 56)
    bindingsLine:SetJustifyH("LEFT")
    for i = 1, UI.SUGGESTIONS do
        local r = {}
        r.label = views.Add("routing", W.Label(frame, "GameFontHighlight"))
        r.label:SetWidth(WIDTH - 56 - 90)
        r.label:SetJustifyH("LEFT")
        r.button = views.Add("routing", W.Button(frame, "Bind", 80, function()
            local s = r.suggestion
            if not s or ns.Mailer.Busy() then return end
            if not s.bound then
                local route, why = ns.Routes.Add(s.name, s.profession)
                if route then boundHere[s.key] = true else ns.Print("Not bound: " .. tostring(why) .. ".") end
            elseif boundHere[s.key] then
                ns.Routes.Remove(s.key)
                boundHere[s.key] = nil
            end
            changed()
        end, "MailworthySetupBind" .. i))
        W.Tip(r.button, nil, function()
            local s = r.suggestion
            if not s then return "" end
            if not s.bound then
                return "Mail your " .. s.professionName .. " materials to " .. s.name .. " instead of the bank alt."
            end
            return "Bound: your " .. s.professionName .. " materials go to " .. s.name .. ". "
                .. (boundHere[s.key] and "Press to take it back." or "Change or remove it in Mail routing (Add a binding...).")
        end)
        suggestionRows[i] = r
    end
    guildLine = views.Add("routing", W.Label(frame, "GameFontHighlightSmall"))
    guildLine:SetWidth(WIDTH - 56 - 150)
    guildLine:SetJustifyH("LEFT")
    guildToggle = views.Add("routing", W.Button(frame, "", 140, function()
        local t = ns.Guild.Template()
        if not t or ns.Mailer.Busy() then return end
        ns.Guild.SetUse(t.use ~= true)
        changed()
    end, "MailworthySetupGuild"))
    W.Tip(guildToggle, nil, "Your guild's rules send some materials to its crafters. Nothing goes to the guild until this is on.")
    addButton = views.Add("routing", W.Button(frame, "Add a binding...", 150, function() ns.RoutesUI.Show(frame) end,
        "MailworthySetupAdd"))
    W.Tip(addButton, nil, "Someone else, or a class (lockboxes to a rogue): the Mail routing window.")
end

local function fillRouting(y)
    bindingsLine:SetText(UI.BindingsText(ns.Routes.Personal()))
    at(bindingsLine, 28, y)
    -- Under the line as drawn (operator's screenshot, 2026-12-11: ten bindings wrapped onto four lines
    -- and ran over the first row), two lines at least as before.
    y = W.Under(bindingsLine, y, 34, 8)
    local list = UI.Suggestions()
    for i, r in ipairs(suggestionRows) do
        local s = list[i]
        r.suggestion = s
        if s then
            r.label:SetText(string.format("%s  |cffaaaaaa%s, your character|r", s.name, s.professionName))
            r.button:SetText(s.bound and "Bound" or "Bind")
            W.SetToggled(r.button, s.bound)
            at(r.label, 28, y - 5)
            at(r.button, -24, y, "TOPRIGHT")
            y = y - ROW
        else
            r.label:Hide()
            r.button:Hide()
        end
    end
    y = y - 6
    local on = ns.Guild.On()
    local template = on and ns.Guild.Template() or nil
    local text, toggle = ns.RoutesUI.GuildLineText(on, on and ns.Guild.Mine() or nil, template)
    guildLine:SetText("Guild rules. " .. text)
    at(guildLine, 28, y - 4)
    if toggle then
        guildToggle:SetText(toggle)
        W.SetToggled(guildToggle, template.use == true)
        at(guildToggle, -24, y, "TOPRIGHT")
    else
        guildToggle:Hide()
    end
    y = y - ROW - 6
    at(addButton, 24, y)
    return y - ROW
end

-- Step 4: the controls ---------------------------------------------------------------------------------

--- Pure: the presses worth knowing, for the mouse or (`pad`) the controller.
function UI.ControlsText(pad)
    local G = ns.Gamepad
    local function glyph(key) return G.Glyph(key) end
    local lines
    if pad then
        lines = {
            "|cffffd100Keep an item in your bags (lock):|r " .. glyph(G.FACE_BOTTOM) .. " on its row, or "
                .. glyph(G.STICK_LEFT_PRESS) .. " on it in a bag.",
            "|cffffd100Bank it here or on the alt:|r " .. glyph(G.FACE_LEFT) .. " on its row moves the Here | Alt switch.",
            "|cffffd100Always bank an item (pin):|r " .. glyph(G.STICK_RIGHT_PRESS)
                .. " on it in a bag. Again: always vendor it.",
            "|cffffd100Skip the bank alt this visit:|r Skip once, on its To: line.",
            "|cffffd100Everything else|r says what it does when the highlight is on it.",
        }
    else
        lines = {
            "|cffffd100Keep an item in your bags (lock):|r click its row, or Alt+click it in a bag.",
            "|cffffd100Bank it here or on the alt:|r click Here or Alt on its row. It is remembered.",
            "|cffffd100Always bank an item (pin):|r Ctrl+Alt+click it in a bag. Again: always vendor it.",
            "|cffffd100Skip the bank alt this visit:|r Skip once, on its To: line.",
            "|cffffd100Everything else|r says what it does in its tooltip.",
        }
    end
    return table.concat(lines, "\n")
end

-- The vendor window and the bank window, optional (operator, 2026-12-03: "make the vendor and bank sell
-- windows optional parts of the setup page, on by default"; picks: off = "Doesn't open by itself", on
-- "Step 4, Controls", worded "Open at a merchant: on / Open at the bank: on"). Config.Opens holds it.
UI.OPENS = {
    { key = "vendor", name = "MailworthySetupVendor", label = "Open at a merchant",
        tip = "On: the Mailworthy: vendor window opens beside a merchant when you have items tagged V."
            .. " Off: it stays closed until you press \"Mailworthy: sell V\" under the merchant window%s." },
    { key = "bank", name = "MailworthySetupBank", label = "Open at the bank",
        tip = "On: the Mailworthy: bank window opens beside the bank when you have items to bank here."
            .. " Off: it stays closed until you press \"Mailworthy: bank\" under the bank window%s." },
}

--- Pure: a switch's label, "Open at a merchant: on".
function UI.OpensText(o, on)
    return o.label .. ": " .. (on and "on" or "off")
end

--- Pure: its explanation; with a controller (`pad`), Triangle is named beside the button.
function UI.OpensTip(o, pad)
    return string.format(o.tip, pad and (" or " .. ns.Gamepad.Glyph(ns.Gamepad.FACE_TOP)) or "")
end

local function createControls()
    controlsText = views.Add("controls", W.Label(frame, "GameFontHighlightSmall"))
    controlsText:SetWidth(WIDTH - 56)
    controlsText:SetJustifyH("LEFT")
    pinButton = views.Add("controls", W.Button(frame, "", 200, function()
        if ns.Pins.SetMode(ns.Pins.Mode() == ns.Pins.HERE and ns.Pins.BANK or ns.Pins.HERE, "setup") then changed() end
    end, "MailworthySetupPins"))
    W.Tip(pinButton, nil, function() return ns.SettingsUI.PinTip() end)
    for i, o in ipairs(UI.OPENS) do
        -- As wide as its label needs (AGENTS "Windows and labels"); the second is placed from the first's width.
        local b = views.Add("controls", W.AutoGrow(W.Button(frame, "", 170, function()
            ns.Config.SetOpens(o.key, not ns.Config.Opens(o.key))
            changed()
        end, o.name)))
        W.Tip(b, nil, function() return UI.OpensTip(o, ns.MailButton.GamepadUI()) end)
        opensButtons[i] = b
    end
end

local function fillControls(y)
    controlsText:SetText(UI.ControlsText(ns.MailButton.GamepadUI()))
    at(controlsText, 28, y)
    y = y - 5 * 16 - 10
    pinButton:SetText(ns.SettingsUI.PinText())
    W.SetToggled(pinButton, ns.Pins.Mode() == ns.Pins.HERE)
    at(pinButton, 24, y)
    y = y - ROW
    local x = 24
    for i, o in ipairs(UI.OPENS) do
        local b, on = opensButtons[i], ns.Config.Opens(o.key)
        b:SetText(UI.OpensText(o, on))
        W.SetToggled(b, on)
        local width = W.WidthOf(b, 170)
        -- A font wide enough to push the second one past the window's edge: it goes under the first.
        if x > 24 and x + width > WIDTH - 24 then x, y = 24, y - ROW end
        at(b, x, y)
        x = x + width + 8
    end
    return y - ROW
end

-- Done -----------------------------------------------------------------------------------------------------

--- Pure: what is now set, a line each. `s`: { bankAlt, here, professions (Config.ProfessionSwitches),
--- bindings (count), guild ("on" / "off" / nil: no template), pins (Pins.ModeText) }.
function UI.SummaryText(s)
    local lines = {}
    lines[#lines + 1] = "Bank alt: |cffffffff" .. (s.here and "this character" or s.bankAlt or "none") .. "|r"
    local profs = {}
    for _, p in ipairs(s.professions or {}) do profs[#profs + 1] = string.format("%s |cffffffff%s|r", p.name, p.mode) end
    lines[#lines + 1] = "Professions: " .. (#profs > 0 and table.concat(profs, ", ") or "|cffffffffnone to keep for|r")
    lines[#lines + 1] = string.format("Bindings: |cffffffff%d|r%s", s.bindings or 0,
        s.guild and (" · guild rules |cffffffff" .. s.guild .. "|r") or "")
    lines[#lines + 1] = "Pinned items: |cffffffff" .. tostring(s.pins) .. "|r"
    return table.concat(lines, "\n")
end

local function createDone()
    summaryText = views.Add("done", W.Label(frame, "GameFontHighlight"))
    summaryText:SetWidth(WIDTH - 56)
    summaryText:SetJustifyH("LEFT")
end

local function fillDone(y)
    local template = ns.Guild.On() and ns.Guild.Template() or nil
    summaryText:SetText(UI.SummaryText({ bankAlt = ns.Config.BankAlt(), here = ns.Config.IsBankAltHere(),
        professions = professions(), bindings = #ns.Routes.Personal(),
        guild = template and (template.use == true and "on" or "off") or nil, pins = ns.Pins.ModeText() }))
    at(summaryText, 28, y)
    return y - 4 * 16 - 10
end

-- The window ---------------------------------------------------------------------------------------------------

local HEAD = {
    alt = { "Who is your bank alt?", "What is worth selling is mailed there. Your characters on this realm and faction:" },
    professions = { "What are you leveling on this character?",
        "Mailworthy keeps a profession's materials until you outgrow them. Tell it which ones you mean." },
    routing = { "Send materials to a crafter?", "A binding mails a profession's materials to one player instead of the bank alt." },
    controls = { "The presses worth knowing", "The rest explains itself." },
    done = { "All set", "Open Setup again any time to change these." },
}

function UI.Create()
    if frame then return frame end
    win = W.Shell({ name = "MailworthySetupFrame", width = WIDTH, height = 300, title = "Mailworthy setup", log = "setup",
        refresh = function() UI.Refresh() end, summary = function() return UI.FoldLine(step) end })
    frame = win.frame
    views = W.Views()
    local all = { "alt", "professions", "routing", "controls", "done" }
    -- Each as wide as its text needs, one after another ("2 Professions" dropped to the small font
    -- beside three tabs in the normal one, and was cut in a wider font).
    local x = 24
    for i, s in ipairs({ "alt", "professions", "routing", "controls" }) do
        local b = views.Add(all, W.AutoGrow(W.Button(frame, UI.STEP_TEXT[s], 100, function() UI.SetStep(s) end,
            "MailworthySetupStep" .. i)))
        at(b, x, -44)
        x = x + W.WidthOf(b, 100) + 4
        stepButtons[s] = b
    end
    -- Tabs that grew past the window: the window gets wider with them (AGENTS: widen first; Codex review,
    -- 2026-11-30: in a wide font "4 Controls" ended outside the 460 px frame).
    UI.TabsWidth = x - 4 + 24
    if UI.TabsWidth > WIDTH then frame:SetWidth(UI.TabsWidth) end
    for _, s in ipairs(all) do
        heads[s] = views.Add(s, W.Label(frame, "GameFontNormal"))
        heads[s]:SetText(HEAD[s][1])
        leads[s] = views.Add(s, W.Label(frame, "GameFontHighlightSmall"))
        leads[s]:SetWidth(WIDTH - 56)
        leads[s]:SetJustifyH("LEFT")
        leads[s]:SetText(HEAD[s][2])
    end
    createAlt()
    createProfessions()
    createRouting()
    createControls()
    createDone()
    backButton = views.Add(all, W.Button(frame, "Back", 90, function() UI.SetStep(UI.NextStep(step, -1)) end, "MailworthySetupBack"))
    stepNote = views.Add(all, W.Label(frame, "GameFontDisableSmall"))
    nextButton = views.Add(all, W.Button(frame, "Next", 100, function()
        if step == "done" then frame:Hide() else UI.SetStep(UI.NextStep(step, 1)) end
    end, "MailworthySetupNext"))
    return frame
end

function UI.Refresh()
    if not frame then return end
    views.Show(step)
    for s, b in pairs(stepButtons) do W.SetToggled(b, s == step) end
    at(heads[step], 24, TOP)
    at(leads[step], 28, TOP - 20)
    local y = TOP - 54
    if step == "alt" then
        y = fillAlt(y)
    else
        altPager.next:Hide()
    end
    if step == "professions" then y = fillProfessions(y) end
    if step == "routing" then y = fillRouting(y) end
    if step == "controls" then y = fillControls(y) end
    if step == "done" then y = fillDone(y) end
    y = y - 10
    local i = 0
    for n, s in ipairs(UI.STEPS) do
        if s == step then i = n end
    end
    if step == "alt" then backButton:Hide() end
    at(backButton, 24, y)
    stepNote:SetText(step == "done" and "" or string.format("Step %d of 4. Every press saves at once.", i))
    -- Between Back (24..114, hidden on the first step) and Next (100 wide at the right edge), on one line
    -- or two: at 124 with no width it ran under Next.
    local noteX = step == "alt" and 28 or 124
    at(stepNote, noteX, y - 6)
    stepNote:SetWidth(WIDTH - noteX - 24 - 100 - 8)
    nextButton:SetText(step == "done" and "Close" or step == "controls" and "Finish" or "Next")
    at(nextButton, -24, y, "TOPRIGHT")
    win.Finish(y, false)
end

function UI.RefreshIfShown()
    if frame and frame:IsShown() then UI.Refresh() end
end

--- `opener`: the Mailworthy window whose Setup button opened it (placed beside that), or nil (centred).
--- It opens on the step it was left at; from "done", on the first again.
function UI.Show(opener)
    if not frame then UI.Create() end
    if step == "done" then step = "alt" end
    if not frame:IsShown() then boundHere = {} end
    win.Show(opener)
    UI.Refresh()
    ns.Log.Add("ui", "setup shown (%s)", step)
end

function UI.Toggle(opener)
    if frame and frame:IsShown() then frame:Hide() else UI.Show(opener) end
end

ns.On("PLAYER_LOGIN", function()
    UI.Create()
    -- What it shows is Settings' and Mail routing's too: a binding removed there, a bank alt picked there,
    -- shows here at once (Codex review, 2026-11-29: Bound stayed lit after its binding was removed).
    ns.Bags.OnInputsChanged(function() UI.RefreshIfShown() end)
    ns.Pins.OnChanged(function() UI.RefreshIfShown() end)
end)
