-- The mail window's payback ideas (Paybacks.lua; docs/RECOMMENDATIONS.md, media/recommendations-prototype.html
-- view 2; operator, 2026-11-22): under the owed notice, for a player this account owes who left a needs note,
-- what this character's own professions make that they could use ("Woolen Bag: Aldric's smallest bag holds 6;
-- this one holds 8"), each with its materials and how many the bags have enough for, and "Not for <name>".
-- They fold into an **Ideas (N)** button on the owed notice's line (operator, 2026-11-29: the ledger section
-- on one line, media/bank-dock-prototype.html pick 4A; before, a heading row with Fold, open by default): a
-- press opens a line saying whose they are and up to three rows, remembered (MailworthyDB.ideasOpen).
-- Mailworthy never crafts: once the item is in the bags, its row's pick button offers the player after Me
-- (a payback for this visit).
local _, ns = ...

local UI = ns.MailWindow
local S = UI.shared
local W = ns.Widgets

UI.IDEA_ROWS = 3
S.IDEA_HEAD, S.IDEA_ROW = 20, 34
local NOT_WIDTH = 124

local head = {}  -- fold (the Ideas button on the owed line), label (whose they are, while open)
local rows = {}  -- { label, notFor, idea }
local shownFor   -- the player the ideas on screen are for
local shownList = {}

function UI.Ideas() return shownList, shownFor end

local function nameOf(itemID)
    local f = ns.Paybacks.Facts(itemID)
    return f and f.name or ("item " .. tostring(itemID))
end

--- Pure: an idea's line. "Woolen Bag: Aldric's smallest bag holds 6; this one holds 8 (up to 4). Each: 3 Bolt
--- of Woolen Cloth, 1 Coarse Thread; you have enough for 4." `nameOf(itemID)`: an item's name (the game's).
function UI.IdeaText(idea, nameOf_)
    nameOf_ = nameOf_ or nameOf
    local parts = {}
    local ids = {}
    for id in pairs(idea.reagents or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do parts[#parts + 1] = idea.reagents[id] .. " " .. nameOf_(id) end
    local want = idea.want and idea.want > 1 and string.format(" (up to %d)", idea.want) or ""
    local can
    if idea.canMake > 0 then
        can = string.format("you have enough for %d", math.min(idea.canMake, idea.want or idea.canMake))
    else
        local missing = {}
        for _, m in ipairs(idea.missing or {}) do missing[#missing + 1] = m.need .. " " .. nameOf_(m.itemID) end
        table.sort(missing)
        can = "|cffff6b5bmissing " .. ns.Util.ListText(missing, "materials") .. "|r"
    end
    return string.format("|cffffd100%s|r: %s%s. Each: %s; %s.", idea.name, idea.why, want,
        #parts > 0 and table.concat(parts, ", ") or "?", can)
end

function S.CreateIdeas()
    local frame = S.frame
    head.fold = W.AutoGrow(W.Button(frame, "Ideas", S.IDEAS_WIDTH, function()
        MailworthyDB.ideasOpen = not MailworthyDB.ideasOpen or nil
        UI.Refresh(true)
    end, "MailworthyMailIdeas"))
    W.Tip(head.fold, "Payback ideas", function()
        local names = {}
        for _, idea in ipairs(shownList) do names[#names + 1] = idea.name end
        return string.format("What you make that %s could use: %s. Press to open or fold them.",
            tostring(shownFor and (shownFor:match("^(%S+)") or shownFor) or "they"), ns.Util.ListText(names, "nothing right now"))
    end)
    head.label = W.Label(frame, "GameFontHighlightSmall")
    head.label:SetJustifyH("LEFT")
    for _, w in pairs(head) do w:Hide() end
    for i = 1, UI.IDEA_ROWS do
        local row = {}
        row.label = W.Label(frame, "GameFontHighlightSmall")
        row.label:SetJustifyH("LEFT")
        row.label:SetWidth(S.WIDTH - 52 - NOT_WIDTH - 8)
        row.notFor = W.AutoGrow(W.Button(frame, "Not for them", NOT_WIDTH, function()
            if not row.idea or not shownFor then return end
            ns.Paybacks.Decline(shownFor, row.idea.itemID)
            ns.Log.Add("ui", "payback idea declined: %s for %s", tostring(row.idea.itemID), tostring(shownFor))
            UI.Refresh(true)
        end, "MailworthyMailIdeaNot" .. i))
        W.Tip(row.notFor, "Not for them", "Never suggest this item for this player again.")
        row.label:Hide()
        row.notFor:Hide()
        rows[i] = row
    end
end

--- The block for a scan; sets `shown.ideas` = { rows, folded } or nil (UI.Layout).
function S.FillIdeas(_, _, shown)
    for _, w in pairs(head) do w:Hide() end
    for _, row in ipairs(rows) do
        row.idea = nil
        row.label:Hide()
        row.notFor:Hide()
    end
    shown.ideas, shownFor, shownList = nil, nil, {}
    if not ns.Paybacks.On() then return end
    local ok, list = pcall(ns.Paybacks.ForDebts)
    if not ok then
        ns.Log.Caught("ui", "payback ideas error: %s", tostring(list))
        return
    end
    local d
    for _, entry in ipairs(list) do
        if #entry.ideas > 0 then d = entry break end
    end
    if not d then return end
    shownFor, shownList = d.name, d.ideas
    local first = d.name:match("^(%S+)") or d.name
    local folded = MailworthyDB.ideasOpen ~= true
    -- On the owed line, which names the player owed most: ideas for another player carry that player's
    -- name, folded too (Codex review, 2026-11-29: "You owe Bob ... Ideas (1)" opened Alice's).
    local owed = S.owedMeter and S.owedMeter.name
    local same = owed ~= nil and tostring(owed):lower() == d.name:lower()
    head.fold:SetText(same and string.format("Ideas (%d)", #d.ideas) or string.format("%s (%d)", first, #d.ideas))
    W.SetToggled(head.fold, not folded)
    head.fold:Show()
    if not folded then
        head.label:SetText(string.format("|cffd99bf0Payback ideas for %s|r: what you make that they could use", first))
        head.label:Show()
    end
    local n = 0
    if not folded then
        for i, row in ipairs(rows) do
            local idea = d.ideas[i]
            if idea then
                row.idea = idea
                row.label:SetText(UI.IdeaText(idea, nameOf))
                row.notFor:SetText("Not for " .. first)
                row.label:Show()
                row.notFor:Show()
                n = n + 1
            end
        end
    end
    shown.ideas = { rows = n, folded = folded }
end

--- The Ideas button's width as drawn ("Ideas (3)", "Gladwrap (3)"): the owed line leaves it room.
function S.IdeasWidth() return W.WidthOf(head.fold, S.IDEAS_WIDTH) end

--- Place the block from `y` down (MailBanners); returns the y under it.
function S.LayoutIdeas(y, n)
    local b = n.ideas
    if not b then return y end
    if n.owedY then -- on the owed notice's line, left of Ledger...
        S.at(head.fold, -24 - S.LedgerWidth() - 4, n.owedY, "TOPRIGHT")
    else -- no owed line (the ledger switched off since): a line of its own
        S.at(head.fold, -24, y, "TOPRIGHT")
        y = y - 26
    end
    if b.folded then return y end
    S.at(head.label, 28, y - 2)
    head.label:SetWidth(S.WIDTH - 52)
    y = y - S.IDEA_HEAD
    for i = 1, b.rows do
        S.at(rows[i].label, 28, y)
        rows[i].label:SetWidth(S.WIDTH - 52 - W.WidthOf(rows[i].notFor, NOT_WIDTH) - 8)
        S.at(rows[i].notFor, -24, y + 2, "TOPRIGHT")
        y = W.Under(rows[i].label, y, S.IDEA_ROW, 8) -- an idea with missing materials is three lines, not two
    end
    return y - 4
end
