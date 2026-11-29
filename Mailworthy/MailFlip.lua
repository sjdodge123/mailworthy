-- The mail window's line under the lists after a row's Here | Alt was saved (MailRows.lua, Routes.Choose;
-- operator, 2026-11-29, media/bank-dock-prototype.html): what was saved ("Linen Cloth: to Penny (BA) from
-- now on, on this character."), one press for the whole profession ("All First Aid: Alt": its switch,
-- Config.SetProfessionMode, the fix for a profession this character never means to level), and Undo.
-- It shows until the window closes or another row is flipped; never while a send runs.
local _, ns = ...

local UI = ns.MailWindow
local S = UI.shared
local W = ns.Widgets

local ALL_WIDTH, UNDO_WIDTH, GAP, HEIGHT = 170, 64, 4, 34
local label, allButton, undoButton
-- { itemID, link, where ("here" / "alt"), before (the entry it replaced), pick (the visit's pick it
-- dropped), profession = { id, name } or nil, all = Config.SetProfessionMode's undo once the whole
-- profession was set }
local flip

--- The row flip the line is about, or nil (specs).
function UI.Flip() return flip end

--- Set (Routes.Choose's return) or clear (nil) what the line is about.
function S.SetFlip(saved) flip = saved end

local function nameOf(link)
    return tostring(link):match("%[(.-)%]") or tostring(link)
end

--- Pure: where a saved side sends things, in words: "to Penny (BA)" / "banked here (BH)".
function UI.FlipWhere(where, bankAlt)
    if where == ns.Routes.ALT then
        return bankAlt and ("to " .. S.firstName(bankAlt) .. " (BA)") or "to your bank alt (BA)"
    end
    return "banked here (BH)"
end

--- Pure: the line for a flip: the item, or once the whole profession was set, the profession.
function UI.FlipText(f, bankAlt)
    if not f then return nil end
    if f.all and f.profession then
        return string.format("%s materials: %s from now on, on this character. Settings changes it.",
            tostring(f.profession.name), UI.FlipWhere(f.where, bankAlt))
    end
    return string.format("%s: %s from now on, on this character.", nameOf(f.link), UI.FlipWhere(f.where, bankAlt))
end

--- Pure: the whole-profession button's text for a flip ("All First Aid: Alt"), or nil when there is
--- nothing to offer: no profession keeps the item (a pin), it was already pressed, or the profession's
--- switch (`mode`) is already on that side.
function UI.FlipAllText(f, mode)
    if not f or f.all or not f.profession or mode == f.where then return nil end
    return string.format("All %s: %s", tostring(f.profession.name), f.where == ns.Routes.ALT and "Alt" or "Here")
end

--- The whole profession, as the row was flipped (the line's first button).
function UI.FlipAll()
    if not flip or flip.all or not flip.profession then return false end
    local undo = ns.Config.SetProfessionMode(flip.profession.id, flip.where, "Mailworthy window")
    if not undo then return false end
    flip.all = undo
    ns.Mailer.Dismiss()
    if ns.BankAlt then ns.BankAlt.Redraw() end
    UI.Refresh()
    return true
end

--- Undo: the whole profession first (back to the one row saved), then the row, with the friend or
--- guild rule it was picked for this visit before the flip (Codex review, 2026-11-29).
function UI.FlipUndo()
    if not flip then return false end
    if flip.all then
        if not ns.Config.RestoreProfessionMode(flip.all) then return false end
        flip.all = nil
    else
        if not ns.BankWhere.Restore(flip.itemID, flip.before) then return false end
        if flip.pick ~= nil then ns.Routes.Pick(flip.link, flip.pick) end
        flip = nil
    end
    ns.Mailer.Dismiss()
    if ns.BankAlt then ns.BankAlt.Redraw() end
    UI.Refresh()
    return true
end

--- At login: the line and its two buttons, hidden.
function S.CreateFlip()
    local frame = S.frame
    label = W.Label(frame, "GameFontHighlightSmall")
    label:SetJustifyH("LEFT")
    allButton = W.Button(frame, "", ALL_WIDTH, function() UI.FlipAll() end, "MailworthyMailFlipAll")
    undoButton = W.Button(frame, "Undo", UNDO_WIDTH, function() UI.FlipUndo() end, "MailworthyMailFlipUndo")
    W.Tip(allButton, "The whole profession", function()
        local f = flip
        if not (f and f.profession) then return "" end
        return string.format("Every %s material on this character: %s. One switch per profession, also in Settings.",
            tostring(f.profession.name), f.where == ns.Routes.ALT and "mailed to your bank alt to hold (BA)"
                or "kept to bank on this character (BH)")
    end)
    W.Tip(undoButton, "Undo", "Put it back the way it was.")
    for _, w in ipairs({ label, allButton, undoButton }) do w:Hide() end
    frame:HookScript("OnHide", function()
        flip = nil
        S.ForgetCycle()
    end)
end

--- The line for the scan on screen; returns whether it shows (UI.Layout's `n.flip`).
function S.FillFlip(ctx)
    local text = not ctx.busy and UI.FlipText(flip, ctx.bankAlt) or nil
    if not text then
        for _, w in ipairs({ label, allButton, undoButton }) do w:Hide() end
        return false
    end
    local all = UI.FlipAllText(flip, flip.profession and ns.Config.ProfessionMode(flip.profession.id))
    label:SetText(text)
    label:SetWidth(S.WIDTH - 48 - UNDO_WIDTH - 12 - (all and (ALL_WIDTH + GAP) or 0))
    label:Show()
    undoButton:Show()
    if all then
        allButton:SetText(all)
        allButton:Show()
    else
        allButton:Hide()
    end
    return true
end

--- Place the line with its top at `y` when it shows (`n.flip`); returns the y under it.
function S.LayoutFlip(y, n)
    if not n.flip then return y end
    S.at(label, 24, y - 2)
    S.at(undoButton, -24, y, "TOPRIGHT")
    S.at(allButton, -24 - UNDO_WIDTH - GAP, y, "TOPRIGHT")
    return y - HEIGHT
end
