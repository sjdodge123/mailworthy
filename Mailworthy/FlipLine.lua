-- The line a window shows after a row's Here | Alt was saved (Routes.Choose; operator, 2026-11-29,
-- media/bank-dock-prototype.html): what was saved ("Linen Cloth: to Penny (BA) from now on, on this
-- character."), one press for the whole profession ("All First Aid: Alt": its switch,
-- Config.SetProfessionMode, the fix for a profession this character never means to level), and Undo.
-- One builder for the mail window (MailFlip.lua) and the bank dock (BankDock.lua): the same words, the
-- same two buttons, the same undo.
local _, ns = ...

local W = ns.Widgets

local ALL_WIDTH, UNDO_WIDTH, GAP, HEIGHT = 170, 64, 4, 34

local function nameOf(link)
    return tostring(link):match("%[(.-)%]") or tostring(link)
end

local function firstName(name)
    return tostring(name):match("^(%S+)") or tostring(name)
end

--- Pure: where a saved side sends things, in words: "to Penny (BA)" / "banked here (BH)".
function W.FlipWhere(where, bankAlt)
    if where == ns.Routes.ALT then
        return bankAlt and ("to " .. firstName(bankAlt) .. " (BA)") or "to your bank alt (BA)"
    end
    return "banked here (BH)"
end

--- Pure: the line for a flip (Routes.Choose's return, with `all` once the whole profession was set):
--- the item, or the profession.
function W.FlipText(f, bankAlt)
    if not f then return nil end
    if f.all and f.profession then
        return string.format("%s materials: %s from now on, on this character. Settings changes it.",
            tostring(f.profession.name), W.FlipWhere(f.where, bankAlt))
    end
    return string.format("%s: %s from now on, on this character.", nameOf(f.link), W.FlipWhere(f.where, bankAlt))
end

--- Pure: the whole-profession button's text for a flip ("All First Aid: Alt"), or nil when there is
--- nothing to offer: no profession keeps the item (a pin), it was already pressed, or the profession's
--- switch (`mode`) is already on that side.
function W.FlipAllText(f, mode)
    if not f or f.all or not f.profession or mode == f.where then return nil end
    return string.format("All %s: %s", tostring(f.profession.name), f.where == ns.Routes.ALT and "Alt" or "Here")
end

--- A flip line on a window. `o`: frame, width (the window's), name (its buttons are name .. "All" and
--- name .. "Undo"), at(widget, x, y, point) (the window's placer), after() (the window's redraw, after
--- All or Undo changed something), busy() (optional: true while the window is moving items; All and Undo
--- do nothing then). Create it at login. Returns the line:
---   Set(saved) / Get()      what it is about (Routes.Choose's return; nil: nothing)
---   All() / Undo()          the two buttons
---   Fill(busy, bankAlt)     its text and buttons for a redraw; returns whether it shows
---   Layout(y, shown)        places it with its top at `y`; returns the y under it
function W.FlipLine(o)
    local line, flip = {}, nil
    local label = W.Label(o.frame, "GameFontHighlightSmall")
    label:SetJustifyH("LEFT")
    local allButton = W.AutoGrow(W.Button(o.frame, "", ALL_WIDTH, function() line.All() end, o.name .. "All"))
    local undoButton = W.Button(o.frame, "Undo", UNDO_WIDTH, function() line.Undo() end, o.name .. "Undo")
    W.Tip(allButton, "The whole profession", function()
        local f = flip
        if not (f and f.profession) then return "" end
        return string.format("Every %s material on this character: %s. One switch per profession, also in Settings.",
            tostring(f.profession.name), f.where == ns.Routes.ALT and "mailed to your bank alt to hold (BA)"
                or "kept to bank on this character (BH)")
    end)
    W.Tip(undoButton, "Undo", "Put it back the way it was.")
    for _, w in ipairs({ label, allButton, undoButton }) do w:Hide() end

    function line.Get() return flip end
    function line.Set(saved) flip = saved end

    --- The whole profession, as the row was flipped.
    function line.All()
        if not flip or flip.all or not flip.profession or (o.busy and o.busy()) then return false end
        local undo = ns.Config.SetProfessionMode(flip.profession.id, flip.where, o.name)
        if not undo then return false end
        flip.all = undo
        o.after()
        return true
    end

    --- Undo: the whole profession first (back to the one row saved), then the row, with the friend or
    --- guild rule it was picked for this visit before the flip (Codex review, 2026-11-29).
    function line.Undo()
        if not flip or (o.busy and o.busy()) then return false end
        if flip.all then
            if not ns.Config.RestoreProfessionMode(flip.all) then return false end
            flip.all = nil
        else
            if not ns.BankWhere.Restore(flip.itemID, flip.before) then return false end
            if flip.pick ~= nil then ns.Routes.Pick(flip.link, flip.pick) end
            flip = nil
        end
        o.after()
        return true
    end

    function line.Fill(busy, bankAlt)
        local text = not busy and W.FlipText(flip, bankAlt) or nil
        if not text then
            for _, w in ipairs({ label, allButton, undoButton }) do w:Hide() end
            return false
        end
        local all = W.FlipAllText(flip, flip.profession and ns.Config.ProfessionMode(flip.profession.id))
        label:SetText(text)
        label:Show()
        undoButton:Show()
        if all then
            allButton:SetText(all)
            allButton:Show()
        else
            allButton:Hide()
        end
        -- The text has what the buttons leave, the All button at the width its profession's name made it.
        label:SetWidth(o.width - 48 - UNDO_WIDTH - 12 - (all and (W.WidthOf(allButton, ALL_WIDTH) + GAP) or 0))
        return true
    end

    function line.Layout(y, shown)
        if not shown then return y end
        o.at(label, 24, y - 2)
        o.at(undoButton, -24, y, "TOPRIGHT")
        o.at(allButton, -24 - UNDO_WIDTH - GAP, y, "TOPRIGHT")
        return y - HEIGHT
    end

    return line
end
