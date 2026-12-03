-- The mail window's line under the lists after a row's Here | Alt was saved (MailRows.lua, Routes.Choose;
-- operator, 2026-11-29, media/bank-dock-prototype.html): what was saved, the whole profession in one press,
-- and Undo (Widgets.FlipLine, FlipLine.lua: the bank dock shows the same line). It shows until the window
-- closes or another row is flipped; never while a send runs.
local _, ns = ...

local UI = ns.MailWindow
local S = UI.shared
local W = ns.Widgets

local line

--- The row flip the line is about, or nil (specs).
function UI.Flip() return line and line.Get() end

--- Set (Routes.Choose's return) or clear (nil) what the line is about.
function S.SetFlip(saved)
    if line then line.Set(saved) end
end

UI.FlipWhere, UI.FlipText, UI.FlipAllText = W.FlipWhere, W.FlipText, W.FlipAllText
function UI.FlipAll() return line.All() end
function UI.FlipUndo() return line.Undo() end

--- A folded window was closed (its bar's X, Escape, the mailbox closing): what its OnHide clears.
function S.FlipClosed()
    if line then line.Set(nil) end
    S.ForgetCycle()
end

--- At login: the line and its two buttons, hidden.
function S.CreateFlip()
    line = W.FlipLine({ frame = S.frame, width = S.WIDTH, name = "MailworthyMailFlip", at = S.at, after = function()
        ns.Mailer.Dismiss()
        if ns.BankAlt then ns.BankAlt.Redraw() end
        UI.Refresh()
    end })
    -- Closed: the line goes. Folded (Widgets.Fold), it stays for when the window opens again, as it was
    -- (Codex review, 2026-12-03: Undo was gone after a fold); S.FlipClosed when a folded window closes.
    S.frame:HookScript("OnHide", function()
        if W.Folded(S.frame) then return end
        line.Set(nil)
        S.ForgetCycle()
    end)
end

--- The line for the scan on screen; returns whether it shows (UI.Layout's `n.flip`).
function S.FillFlip(ctx)
    return line.Fill(ctx.busy, ctx.bankAlt)
end

--- Place the line with its top at `y` when it shows (`n.flip`); returns the y under it.
function S.LayoutFlip(y, n)
    return line.Layout(y, n.flip)
end
