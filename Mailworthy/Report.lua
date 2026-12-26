-- /mw report: one copyable report for bug reports (AGENTS: in-game checks go
-- into one report, not lists of /dump lines). Build, controller, switches, bank
-- alt, settings, locks, the last send, blocked actions and the log. Also the
-- copy box /mw scan uses, and the AH sale-mail reader that measures the house
-- cut (still an assumed 5%, docs/PLAN.md).
--
-- The copy box is created at login on UIParent; the player clicks the text to
-- select it (the game never moves keyboard focus: no SetFocus).
local _, ns = ...

local Report = {}
ns.Report = Report

local reportFrame, reportBox, reportText, reportHeading

local call = ns.Util.Call

local function strings(...)
    local out = {}
    for i = 1, select("#", ...) do out[i] = tostring((select(i, ...))) end
    return table.concat(out, ", ")
end

function Report.Create()
    if reportFrame then return reportFrame end
    local W = ns.Widgets
    reportFrame = W.Window("MailworthyReportFrame", 640, 440)
    -- Over every Mailworthy window: Settings' Report... and the ledger's Export log... open it beside theirs.
    reportFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    reportFrame:SetPoint("CENTER")
    reportHeading = W.Label(reportFrame, "GameFontNormalLarge")
    reportHeading:SetPoint("TOP", 0, -18)
    local hint = W.Label(reportFrame, "GameFontHighlightSmall")
    hint:SetPoint("BOTTOMLEFT", 24, 18)
    hint:SetText("Click the text, Ctrl+C, then paste it where you report the problem")
    -- Done, like every other window: the controller's highlight never starts on the X (Nav.Candidates).
    W.Button(reportFrame, "Done", 100, function() reportFrame:Hide() end, "MailworthyReportDone")
        :SetPoint("BOTTOMRIGHT", -24, 12)
    local scroll = CreateFrame("ScrollFrame", "MailworthyReportScroll", reportFrame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 20, -44)
    scroll:SetPoint("BOTTOMRIGHT", -40, 40)
    reportBox = CreateFrame("EditBox", "MailworthyReportEditBox", scroll)
    reportBox:SetMultiLine(true)
    reportBox:SetMaxLetters(0)
    reportBox:SetAutoFocus(false)
    reportBox:SetFontObject(ChatFontNormal)
    reportBox:SetWidth(560)
    reportBox:SetScript("OnEscapePressed", function() reportFrame:Hide() end)
    reportBox:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(reportText)
            self:HighlightText()
        end
    end)
    reportBox:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    reportBox:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    scroll:SetScrollChild(reportBox)
    ns.Nav.Attach(reportFrame)
    W.FoldOptions(reportFrame, { title = function() return reportHeading:GetText() end, log = "report box" })
    return reportFrame
end

--- Show text in the copy box. `opener`: the Mailworthy window whose button asked: the box opens beside
--- it; without one it opens in the middle of the screen, never beside a window that has since closed
--- (UX review M12); already open, it stays where it is.
function Report.Show(text, heading, opener)
    if not reportFrame then Report.Create() end
    reportText = text
    reportHeading:SetText(heading or "Mailworthy report")
    reportBox:SetText(text)
    local wasShown = reportFrame:IsShown()
    if opener or not wasShown then ns.Widgets.PlaceBeside(reportFrame, opener) end
    reportFrame:Show()
    reportFrame:Raise()
    if wasShown then ns.Nav.Raise(reportFrame) end
end

function Report.Text() return reportText end
function Report.Frame() return reportFrame end

--- Pure: this character's profession switches in words (Config.ProfessionSwitches): "Tailoring 150 here,
--- First Aid 5 off", or "no crafting profession".
function Report.ProfessionsText(switches)
    local parts = {}
    for _, p in ipairs(switches or {}) do
        parts[#parts + 1] = string.format("%s%s %s", tostring(p.name), p.rank and (" " .. p.rank) or "", tostring(p.mode))
    end
    return #parts > 0 and table.concat(parts, ", ") or "no crafting profession"
end

function Report.Build()
    local name, realm, faction = ns.Characters.Current()
    local v = ns.Bags.PrepareSettings(ns.Bags.Settings())
    local lines = {
        string.format("Mailworthy %s report at %s", ns.VERSION, date("%Y-%m-%d %H:%M")),
        "build: " .. strings(call(GetBuildInfo)),
        string.format("character: %s (%s, %s)%s", tostring(name), tostring(realm), tostring(faction),
            ns.BankAlt.IsBankAlt() and " - the bank alt" or ""),
        "realm: " .. ns.Characters.RealmText(),
        "bank alt: " .. tostring(ns.Config.BankAlt() or "none set"),
        string.format("server: launch day %s (realm first seen %s)", tostring(ns.Config.ServerDay()),
            date("%Y-%m-%d", ns.Config.FirstSeen())),
        ns.Bags.SettingsLine(v, { extra = {
            "tags " .. (ns.Config.Flag("tagsEverywhere") and "every character" or ("bank alt only, here: " .. tostring(ns.BankAlt.Mode()))),
            "lock symbol " .. (ns.Config.Flag("glowEverywhere") and "always" or "with the Mailworthy window open"),
            "item tooltips " .. ns.Config.Tooltips(),
            "bags 0-" .. ns.Bags.LastBag() } }),
        "send: " .. ns.Bags.SendText(v),
        "prices: " .. (ns.Prices.SourceText() or "none")
            .. (ns.Prices.DisenchantAddon() and (", " .. ns.Prices.DisenchantAddon() .. " installed") or ""),
        string.format("controller: %s, labelStyle=%s", ns.MailButton.GamepadUI() and "on" or "off",
            tostring(ns.Gamepad.LabelStyle())),
        "api: " .. ns.Gamepad.Presence(),
        "features: " .. ns.Features.Describe(),
        ns.PadKey.Report(),
        "locked items (this character): " .. ns.Locks.Describe(),
        "pinned items (account): " .. ns.Pins.Describe(),
        string.format("pins here: %s; pin warning %s; profession materials here: %s", ns.Pins.ModeText(),
            ns.Config.Flag("hidePinWarning") and "off" or "on", Report.ProfessionsText(ns.Config.ProfessionSwitches())),
        "bank here / alt saved on rows (this character): " .. ns.BankWhere.Describe(),
        "held for my others (this character): " .. ns.Held.Describe(),
        "last send: " .. tostring(ns.Mailer.Status() or "none this session"),
        string.format("first mail note: %s; players mailed (every realm): %d",
            ns.Features.On("firstMailNote") and "on" or "off", ns.FirstMail.Count()),
    }
    for _, entry in pairs(MailworthyDB.characters) do lines[#lines + 1] = "known character: " .. ns.Characters.Describe(entry) end
    for _, l in ipairs(ns.Routes.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Guild.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Comms.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Version.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Stale.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Conjured.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.ClassSkills.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.BankDock.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Vendor.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Widgets.FoldReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Board.ReportLines()) do lines[#lines + 1] = l end
    -- Errors Mailworthy caught this session (Log.Caught): each has its line in the log below.
    lines[#lines + 1] = string.format("errors caught this session: %d", ns.Log.CaughtCount())
    for _, l in ipairs(ns.Recipes.ReportLines()) do lines[#lines + 1] = l end
    -- Hand down bags (HandDown.lua): what this client answers about the bags, and each alt's as recorded.
    local okHand, hand = pcall(ns.HandDown.ReportLines)
    for _, l in ipairs(okHand and hand or { "hand down bags: error: " .. tostring(hand) }) do lines[#lines + 1] = l end
    -- Send food to who eats it (Food.lua): the talents call, who counts as what, each food in the bags.
    local okFood, food = pcall(ns.Food.ReportLines)
    for _, l in ipairs(okFood and food or { "food routing: error: " .. tostring(food) }) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Ammo.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.TierCheck.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Ledger.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Auctions.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Contributions.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.BagAddons.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.BankAlt.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.AuctionatorTags.ReportLines()) do lines[#lines + 1] = l end
    for _, l in ipairs(ns.Prices.ReportLines()) do lines[#lines + 1] = l end
    lines[#lines + 1] = "mail tabs: " .. ns.MailWindow.TabState() .. "; Inbox: " .. tostring(ns.MailWindow.OnInbox())
    for _, l in ipairs(ns.Blocked.Lines()) do lines[#lines + 1] = l end
    lines[#lines + 1] = "log:"
    for _, l in ipairs(ns.Log.Lines()) do lines[#lines + 1] = l end
    return table.concat(lines, "\n")
end

function Report.Open()
    Report.Show(Report.Build(), "Mailworthy report")
end

-- AH sale mails: the house cut (consignment) as a share of the sale. Never logs
-- the buyer's name. Each invoice is logged once per mailbox visit.
local seen = {}
ns.On("MAIL_SHOW", function() seen = {} end)
ns.On("MAIL_INBOX_UPDATE", function()
    for i = 1, tonumber((call(GetInboxNumItems))) or 0 do
        local invoiceType, itemName, _, bid, buyout, deposit, consignment, _, _, _, count = call(GetInboxInvoiceInfo, i)
        local key = tostring(i) .. tostring(itemName) .. tostring(buyout)
        if invoiceType and not seen[key] then
            seen[key] = true
            local base = tonumber(buyout) and tonumber(buyout) > 0 and tonumber(buyout) or tonumber(bid)
            ns.Log.Add("invoice", "%s %q x%s: bid %s, buyout %s, deposit %s, house cut %s%s", tostring(invoiceType),
                tostring(itemName), tostring(count), tostring(bid), tostring(buyout), tostring(deposit),
                tostring(consignment), (base and tonumber(consignment))
                    and string.format(" (%.2f%%)", 100 * tonumber(consignment) / base) or "")
        end
    end
end)

ns.On("PLAYER_LOGIN", function() Report.Create() end)
