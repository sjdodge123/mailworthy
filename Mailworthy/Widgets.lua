-- Shared building blocks for Mailworthy's windows. Frames are created at login
-- on UIParent and parented afterwards: creating frames while a gamepad panel is
-- open trips SmartNavigation's CreateFrame hook in our context. No
-- smart-navigation keys are set on anything (controller: Nav + PadKey).
local _, ns = ...

local Widgets = {}
ns.Widgets = Widgets

Widgets.BACKDROP = {
    bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
}

local function backdropped(name)
    local ok, f = pcall(CreateFrame, "Frame", name, UIParent, "BackdropTemplate")
    if not ok then f = CreateFrame("Frame", name, UIParent) end
    f:EnableMouse(true)
    if f.SetBackdrop then
        f:SetBackdrop(Widgets.BACKDROP)
        f:SetBackdropColor(0.05, 0.05, 0.07, 1) -- opaque: a window on top never shows the text below
    end
    f:SetClampedToScreen(true)
    return f
end

local createFold -- below: the window's fold button and its folded bar

--- A dialog-style window with a close button; Escape closes it. Hidden until shown. It folds to its title
--- bar (Widgets.Fold) unless `fold` is false (the pin warning: it asks a question and goes away).
function Widgets.Window(name, width, height, parent, fold)
    local f = backdropped(name)
    if parent then f:SetParent(parent) end
    f:SetSize(width, height)
    f:SetFrameStrata("DIALOG")
    f.CloseButton = CreateFrame("Button", name .. "CloseButton", f, "UIPanelCloseButton")
    f.CloseButton:SetPoint("TOPRIGHT", -6, -6)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, name) end
    f:Hide()
    if fold ~= false and ns.Features.On("windowFold") then createFold(f, name) end
    return f
end

--- Pure: which side of an opener a window of `width` fits on, all in one unit:
--- "right", "left" (both with `gap`), or nil when neither (the caller lays it over the opener).
function Widgets.Side(openerLeft, openerRight, width, screenWidth, gap)
    gap = gap or 8
    if not (openerLeft and openerRight and width and screenWidth) then return nil end
    if openerRight + gap + width <= screenWidth then return "right" end
    if openerLeft - gap - width >= 0 then return "left" end
    return nil
end

--- Whether `region` hangs, anchor by anchor, on `f` (a few steps deep at most).
local function dependsOn(region, f, depth)
    if not region or depth > 8 or type(region.GetNumPoints) ~= "function" then return false end
    for i = 1, region:GetNumPoints() or 0 do
        local _, rel = region:GetPoint(i)
        if rel == f or (rel and rel ~= region and dependsOn(rel, f, depth + 1)) then return true end
    end
    return false
end

--- `opener` was placed beside `f` before (Settings > Mail routing..., then the routing window's
--- Change... back to Settings; Codex review, 2026-11-22): pin `opener` where it is on screen first,
--- or anchoring `f` to it would be circular, which the game refuses.
function Widgets.Unanchor(opener, f)
    if not dependsOn(opener, f, 0) then return false end
    local left, top = opener:GetLeft(), opener:GetTop()
    opener:ClearAllPoints()
    if left and top then
        opener:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    else
        opener:SetPoint("CENTER")
    end
    return true
end

--- Place a window that another Mailworthy window opened (operator, 2026-11-06: popups
--- "overlap the existing menus and you cant read the new popup easily"): beside the opener
--- when it fits on screen, else squarely over it (opaque, so the opener's text never shows
--- through); centred without an opener (/mw, the minimap button). Clamped to the screen.
function Widgets.PlaceBeside(f, opener)
    f:ClearAllPoints()
    if opener and opener ~= f then Widgets.Unanchor(opener, f) end
    local side
    if opener and opener ~= f and opener:IsVisible() then
        local left, right = opener:GetLeft(), opener:GetRight()
        local fScale, oScale = f:GetEffectiveScale(), opener:GetEffectiveScale()
        local screen = UIParent:GetRight()
        local uiScale = UIParent:GetEffectiveScale()
        if left and right and screen and fScale and oScale and uiScale and fScale > 0 then
            local k = oScale / fScale
            side = Widgets.Side(left * k, right * k, f:GetWidth(), screen * uiScale / fScale, 8) or "over"
        else
            side = "over"
        end
    end
    if side == "right" then
        f:SetPoint("TOPLEFT", opener, "TOPRIGHT", 8, 0)
    elseif side == "left" then
        f:SetPoint("TOPRIGHT", opener, "TOPLEFT", -8, 0)
    elseif side == "over" then
        f:SetPoint("TOPLEFT", opener, "TOPLEFT", 0, 0)
    else
        f:SetPoint("CENTER")
    end
    return side or "center"
end

-- Docked windows (AGENTS.md "Windows and labels": "A window that belongs to another window is anchored to
-- it and moves with it") --------------------------------------------------------------------------------
-- The bank dock and the vendor dock sit beside a window that isn't ours: the game's BankFrame or
-- MerchantFrame, or a bag addon's bank window. One placer and one follower for both (tester, 2026-12-03:
-- "mailworthy vendor menu needs to dock to the merchant window": the vendor dock had a copy of the bank
-- dock's placer and none of its following, so a merchant window that came up after the dock left it in
-- the middle of the screen). Anchored only: nothing of ours is parented into the host.

--- Put `f` beside `host`: on its right (`rightGap` away) when it fits on screen, else on its left
--- (`leftGap`), else at the screen's right edge; in the middle of the screen while `host` isn't on screen
--- (nil, or not visible). Returns "right", "left", "screen" or "center". Anchored to the host, so `f` moves
--- with it.
function Widgets.Dock(f, host, rightGap, leftGap)
    f:ClearAllPoints()
    if not (type(host) == "table" and type(host.IsVisible) == "function" and host:IsVisible() == true) then
        f:SetPoint("CENTER")
        return "center"
    end
    local right, screen = host:GetRight(), UIParent:GetRight()
    local left = type(host.GetLeft) == "function" and host:GetLeft() or nil
    local fScale, hScale, uiScale = f:GetEffectiveScale(), host:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if right and screen and fScale and hScale and uiScale and fScale > 0 then
        local k, width, screenWidth = hScale / fScale, f:GetWidth(), screen * uiScale / fScale
        if Widgets.Side(0, right * k, width, screenWidth, rightGap) == "right" then
            f:SetPoint("TOPLEFT", host, "TOPRIGHT", rightGap, 0)
            return "right"
        end
        if left and Widgets.Side(left * k, screenWidth, width, screenWidth, leftGap) == "left" then
            f:SetPoint("TOPRIGHT", host, "TOPLEFT", -leftGap, 0)
            return "left"
        end
    end
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -16, -120)
    return "screen"
end

--- Keeps `f` docked (Widgets.Dock, with these gaps) to a host that comes and goes: the game shows the
--- merchant and bank windows from another event than the one an addon hears, and a bag addon shows its
--- own bank window a moment after it. Returns `d`:
---   d.Place(host)  -> side: dock `f` to `host` now (when `f` is being shown);
---   d.Follow(host) -> true when the host is another one than last time. Call it at every refresh: a new
---     host, or a host `f` isn't beside yet (it had no place on screen, or no room on either side), gets
---     `f` put beside it while `f` is shown;
---   d.Side(), d.Host(): where `f` was last put, and beside what (/mw report, specs).
function Widgets.Docker(f, rightGap, leftGap)
    local d = {}
    local seen, side
    function d.Place(host)
        seen = host
        side = Widgets.Dock(f, host, rightGap, leftGap)
        return side
    end
    function d.Follow(host)
        local changed = host ~= seen
        seen = host
        -- A folded window's bar is on screen in its place: it is kept beside the host too.
        if host and (f:IsShown() or Widgets.Folded(f)) and (changed or (side ~= "right" and side ~= "left")) then
            d.Place(host)
        end
        return changed
    end
    function d.Side() return side end
    function d.Host() return seen end
    return d
end

Widgets.PAD = 16 -- the button art's edges: text stays inside them

local FONTS = {
    { normal = "GameFontNormal", highlight = "GameFontHighlight", disabled = "GameFontDisable" },
    { normal = "GameFontNormalSmall", highlight = "GameFontHighlightSmall", disabled = "GameFontDisableSmall" },
}

local function setFonts(b, set)
    for _, part in ipairs({ { "SetNormalFontObject", set.normal }, { "SetHighlightFontObject", set.highlight },
        { "SetDisabledFontObject", set.disabled } }) do
        local font = rawget(_G, part[2])
        if font and type(b[part[1]]) == "function" then pcall(b[part[1]], b, font) end
    end
end

local function textWidth(fs)
    local measure = fs.GetUnboundedStringWidth or fs.GetStringWidth
    local ok, w = pcall(measure, fs)
    return ok and tonumber(w) or nil
end

--- Pure: which font a label of `normalWidth` takes on a button of `width`: 1 (normal) when it
--- fits, else 2 (small); the second return is true when even the small one doesn't (the
--- label is then cut with "..." at the button's edge). `smallWidth` is its width in the small font.
function Widgets.FitFont(width, normalWidth, smallWidth)
    local room = width - Widgets.PAD
    if not normalWidth or normalWidth <= room then return 1, false end
    return 2, (smallWidth or normalWidth) > room
end

--- Keep a button's label inside its border (2026-11-07: "button text commonly runs over the
--- button borders"): the normal font when it fits, the small one when it doesn't, and past that
--- the label stops at the edge. Runs after every SetText on our own buttons.
function Widgets.Fit(b)
    local fs = type(b.GetFontString) == "function" and b:GetFontString() or nil
    local least = Widgets.Least(b)
    local width = least or (type(b.GetWidth) == "function" and tonumber((b:GetWidth())) or nil)
    if not fs or not width or width <= 0 then return end
    setFonts(b, FONTS[1])
    if type(fs.SetWidth) == "function" then pcall(fs.SetWidth, fs, 0) end
    local normal = textWidth(fs)
    local font = Widgets.FitFont(width, normal)
    if font == 1 then
        if least then b:SetWidth(least) end
        return
    end
    setFonts(b, FONTS[2])
    local small = textWidth(fs)
    local _, cut = Widgets.FitFont(width, normal, small)
    -- A button that grows (Widgets.AutoGrow) is never cut: it takes the width its label needs.
    if least then
        b:SetWidth(cut and small and (math.ceil(small) + Widgets.PAD) or least)
    elseif cut and type(fs.SetWidth) == "function" then
        pcall(fs.SetWidth, fs, width - Widgets.PAD)
    end
end

-- Buttons that grow with their label (AGENTS.md "Windows and labels": a width is a least): a label that
-- names a player or carries a count ("Not for Gladwrap", "Ideas (3)", "More (2/3)") is never cut. The
-- window that owns one places its neighbours from Widgets.WidthOf, not from a constant.
local grows = setmetatable({}, { __mode = "k" }) -- button -> its least width

--- Let one of our buttons (Widgets.Button) grow past `least` (default: its width now) when its label
--- needs it, after every SetText: the normal font, then the small one, then wider. Returns the button.
function Widgets.AutoGrow(b, least)
    grows[b] = tonumber(least) or (type(b.GetWidth) == "function" and tonumber((b:GetWidth()))) or nil
    if grows[b] then Widgets.Fit(b) end
    return b
end

--- A growing button's least width, or nil for a button that doesn't grow.
function Widgets.Least(b) return grows[b] end

--- A button's width as it is drawn: what it grew to, its least where the client can't say, else `default`.
function Widgets.WidthOf(b, default)
    local w = type(b.GetWidth) == "function" and tonumber((b:GetWidth())) or nil
    return (w and w > 0 and w) or grows[b] or default
end

--- A button as wide as its label needs (operator, 2026-11-30: "i dont like the ... collapsing labels"):
--- the small font, at least `min` wide, the label's own width plus the art's edges past that. For a
--- button its row places by its width (a row's switch: "Me" and "Guild" came out as "..." and "Gu..."
--- at widths written for another font). Returns the width; `min` where the client can't measure.
function Widgets.Grow(b, min)
    local fs = type(b.GetFontString) == "function" and b:GetFontString() or nil
    local width = min
    if fs then
        setFonts(b, FONTS[2])
        if type(fs.SetWidth) == "function" then pcall(fs.SetWidth, fs, 0) end
        local w = textWidth(fs)
        if w and w > 0 then width = math.max(min, math.ceil(w) + Widgets.PAD) end
    end
    b:SetWidth(width)
    return width
end

--- A button of ours under one of Blizzard's windows (the Mailworthy button at the mailbox, "Mailworthy:
--- sell V (12)" at a merchant, "Mailworthy: bank (12)" at the bank: UIPanelButtonTemplate, created on
--- UIParent, not by Widgets.Button): as wide as its text needs in its own font after every SetText,
--- never under `least` (UX review M4: with a count and a controller glyph the text crossed the art).
function Widgets.FitHost(b, least)
    local function fit(self)
        local fs = type(self.GetFontString) == "function" and self:GetFontString() or nil
        local w = fs and textWidth(fs) or nil
        self:SetWidth(math.max(least, w and (math.ceil(w) + 24) or least))
    end
    if type(hooksecurefunc) == "function" then pcall(hooksecurefunc, b, "SetText", fit) end
    fit(b)
    return b
end

--- The y under a label that may wrap: `y` less its drawn height and `gap`, never less than `least` (the
--- gap the code guessed before: where the client can't measure, the layout is as it was).
function Widgets.Under(fs, y, least, gap)
    local h = Widgets.TextHeight(fs)
    return y - math.max(least, h and (h + (gap or 4)) or least)
end

--- A label's height as drawn, wrapped lines and all (nil where the client can't measure): what sits under
--- a label that may wrap is placed from this, not from a guessed gap.
function Widgets.TextHeight(fs)
    if type(fs) ~= "table" or type(fs.GetStringHeight) ~= "function" then return nil end
    local ok, h = pcall(fs.GetStringHeight, fs)
    h = ok and tonumber(h) or nil
    return h and h > 0 and math.ceil(h) or nil
end

--- A switch's segments side by side: each `{ button, width }` whose button shows is anchored by its LEFT
--- to `anchor`'s `point`, the first `x` from it, the next where the one before ends. One placer for the
--- mailbox rows' switch and the bank dock's (UX review M5). Returns the x past the last one.
function Widgets.PlaceSegments(segments, anchor, point, x)
    for _, seg in ipairs(segments) do
        local button, width = seg[1], seg[2]
        if button and width then
            button:ClearAllPoints()
            button:SetPoint("LEFT", anchor, point, x, 0)
            x = x + width
        end
    end
    return x
end

--- A list row's name and its status ("x9 in your bags", "not in your bags"): the status in its own
--- label, right-aligned left of the row's button at its own width, the name on one line in what is left.
--- One line holding both was cut from the right, and the cut ate the status: the reason the window
--- exists (UX review M6). `row.text` and `row.status` are labels of `win.frame`.
function Widgets.NameAndStatus(win, row, name, status, y, buttonWidth)
    row.text:SetText(name)
    row.status:SetText(status)
    -- The name keeps 60 px: a status wider than what is left is the one that is cut, on one line, and the
    -- two never overlap (Codex review, 2026-11-30).
    local room = win.width - 28 - 24 - buttonWidth - 10 - 10
    local statusWidth = math.min(Widgets.LabelWidth(row.status) or 150, math.max(1, room - 60))
    row.status:SetWidth(statusWidth)
    if type(row.status.SetWordWrap) == "function" then pcall(row.status.SetWordWrap, row.status, false) end
    win.at(row.status, -24 - buttonWidth - 10, y - 5, "TOPRIGHT")
    win.at(row.text, 28, y - 5)
    row.text:SetWidth(room - statusWidth)
end

--- A label's own width on one line (nil where the client can't measure).
function Widgets.LabelWidth(fs)
    local w = type(fs) == "table" and textWidth(fs) or nil
    return w and w > 0 and math.ceil(w) or nil
end

-- Toggled-on look (operator, 2026-11-08: "make sure this button has a highlight when toggled
-- on. same with any other toggled button"): a green fill inside the button's border, under its
-- text, kept in our own table. Made with the button (at login), so nothing is created later.
Widgets.TOGGLED_COLOR = { 0.2, 0.8, 0.35, 0.45 }
local toggles = setmetatable({}, { __mode = "k" }) -- button -> { glow = texture, on = bool }

function Widgets.Button(parent, text, width, onClick, name)
    local b = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    if type(hooksecurefunc) == "function" then
        pcall(hooksecurefunc, b, "SetText", function(self) Widgets.Fit(self) end)
    end
    Widgets.Fit(b)
    local glow = b:CreateTexture(nil, "BORDER")
    glow:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
    glow:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
    local c = Widgets.TOGGLED_COLOR
    glow:SetColorTexture(c[1], c[2], c[3], c[4])
    glow:Hide()
    toggles[b] = { glow = glow, on = false }
    return b
end

--- Show a toggle button (one of ours, made by Widgets.Button) as on or off.
function Widgets.SetToggled(b, on)
    local t = toggles[b]
    if not t then return end
    t.on = on == true
    if t.on then t.glow:Show() else t.glow:Hide() end
end

--- Is this button shown as toggled on? (specs, /mw report)
function Widgets.IsToggled(b)
    local t = toggles[b]
    return t ~= nil and t.on and t.glow:IsShown() == true
end

function Widgets.Label(parent, font)
    return parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
end

--- The controller legend line: "(Cross) press   (Circle) close   D-pad move".
function Widgets.Legend(extra, fold)
    local text = string.format("%s press    %s close    D-pad move", ns.Gamepad.Glyph(ns.Gamepad.FACE_BOTTOM),
        ns.Gamepad.Glyph(ns.Gamepad.FACE_RIGHT))
    -- `fold`: the window folds, and the controller's key for it is on (pick 4A: R3).
    if fold and ns.Features.On("padFold") then
        text = text .. "    " .. ns.Gamepad.Glyph(ns.Gamepad.STICK_RIGHT_PRESS) .. " fold"
    end
    return extra and (text .. "    " .. extra) or text
end

--- A window's footer: the Mailworthy mark's key while a marked name shows (Comms.Mark: what the
--- icon means, readable without hovering) and the controller legend with a controller, joined by
--- `sep` (default: spaces; the mailbox window stacks them).
function Widgets.Footer(pad, marked, sep, fold)
    local parts = {}
    if marked then parts[#parts + 1] = ns.Comms.MARK_KEY end
    if pad then parts[#parts + 1] = Widgets.Legend(nil, fold) end
    return table.concat(parts, sep or "    ")
end

--- The "<" of a two-way pager (QoL pass, 2026-11-09): a small button left of a list's page button
--- (`nextButton`, whose text is "2/5  >"), shown and hidden with it. Create it at login.
function Widgets.PagerBack(parent, nextButton, name, onClick)
    local b = Widgets.Button(parent, "<", 26, onClick, name)
    b:SetPoint("RIGHT", nextButton, "LEFT", -4, 0)
    b:Hide()
    nextButton:HookScript("OnShow", function() b:Show() end)
    nextButton:HookScript("OnHide", function() b:Hide() end)
    return b
end

-- Window skeleton (UX review A4, 2026-11-15) ------------------------------------------------
-- Every Mailworthy window had the same lines: Widgets.Window on FULLSCREEN_DIALOG, a title and a
-- sub line, a local at(), the controller legend at the bottom, Show(opener) (placed beside the
-- opener, refreshed, raised, logged), RefreshIfShown and the end of every Refresh (footer, height,
-- Nav.Revalidate). Widgets.Shell is that once; Widgets.ListWindow adds a paged list of rows.

--- A window: `o` = { name, width, height, title, sub (text, optional), strata (default
--- FULLSCREEN_DIALOG), log (what Show logs), refresh = fn(win) }. Returns `win`: win.frame, win.title,
--- win.sub, win.legend, win.at(widget, x, y, point), win.Done(name, text), win.Finish(bottomY,
--- marked), win.Show(opener, prepare), win.Refresh(), win.RefreshIfShown(). Create it at login.
function Widgets.Shell(o)
    local win = {}
    local frame = Widgets.Window(o.name, o.width, o.height or 300, nil, o.fold)
    frame:SetFrameStrata(o.strata or "FULLSCREEN_DIALOG")
    frame:SetPoint("CENTER")
    win.frame, win.width = frame, o.width
    win.title = Widgets.Label(frame, "GameFontNormalLarge")
    win.title:SetPoint("TOP", 0, -18)
    win.title:SetText(o.title or "")
    if o.sub then
        win.sub = Widgets.Label(frame, "GameFontHighlightSmall")
        win.sub:SetPoint("TOPLEFT", 28, -44)
        win.sub:SetWidth(o.width - 56)
        win.sub:SetJustifyH("LEFT")
        win.sub:SetText(o.sub)
    end
    win.legend = Widgets.Label(frame, "GameFontHighlightSmall")
    win.legend:SetPoint("BOTTOM", 0, 14)
    function win.at(widget, x, y, point)
        widget:ClearAllPoints()
        widget:SetPoint(point or "TOPLEFT", frame, point or "TOPLEFT", x, y)
    end
    --- The window's close button: "Done" in every window (UX review U6).
    function win.Done(name, text)
        win.done = Widgets.Button(frame, text or "Done", 100, function() frame:Hide() end, name)
        return win.done
    end
    --- The end of a Refresh: the window ends under the row of buttons at `bottomY`, the footer says
    --- what the Mailworthy mark means while one shows (`marked`), and the highlight moves on if its
    --- button went away.
    function win.Finish(bottomY, marked)
        frame:SetHeight(-bottomY + 22 + 40)
        win.legend:SetText(Widgets.Footer(ns.MailButton.GamepadUI(), marked == true, nil, Widgets.CanFold(frame)))
        Widgets.FoldSync(frame)
        ns.Nav.Revalidate()
    end
    function win.Refresh()
        if o.refresh then o.refresh(win) end
    end
    function win.RefreshIfShown()
        if frame:IsShown() then win.Refresh() end
    end
    --- `opener`: the Mailworthy window whose button opened it (placed beside that), or nil (centred).
    --- `prepare(wasShown)` resets what a fresh open resets (page 1, ...) before the refresh.
    function win.Show(opener, prepare)
        local wasShown = frame:IsShown()
        Widgets.PlaceBeside(frame, opener)
        if prepare then prepare(wasShown) end
        win.Refresh()
        frame:Show()
        frame:Raise()
        -- Already open (no OnShow): the controller still moves to it, over the window that opened it.
        if wasShown then ns.Nav.Raise(frame) end
        if o.log then ns.Log.Add("ui", "%s shown", o.log) end
    end
    ns.Nav.Attach(frame)
    -- Folded, the bar says the window's title and `o.summary()`; `o.busy()` true: no fold now (a run is
    -- going); `o.remember`: a window that opens by itself comes back folded (Widgets.FoldRemembered).
    Widgets.FoldOptions(frame, { title = function() return win.title:GetText() end, summary = o.summary,
        busy = o.busy, remember = o.remember, refresh = function() win.Refresh() end, log = o.log })
    if o.log then ns.Log.Add("ui", "%s created", o.log) end
    return win
end

--- A two-way pager: `name` is the "%d/%d  >" button, `name .. "Back"` the "<" left of it (shown and
--- hidden with it). Each press moves a page, wrapping at both ends, then calls `onChange()`.
--- pager.Clamp(count, perPage) -> page, pages, first index - 1; pager.Update() shows it when there
--- is more than one page (and says so).
function Widgets.Pager(parent, name, onChange, width)
    local p = { page = 1, pages = 1 }
    p.next = Widgets.Button(parent, "", width or 70, function()
        p.page = p.page + 1
        onChange()
    end, name)
    p.back = Widgets.PagerBack(parent, p.next, name .. "Back", function()
        p.page = p.page - 1
        onChange()
    end)
    function p.Clamp(count, perPage)
        p.pages = math.max(1, math.ceil((count or 0) / perPage))
        if p.page > p.pages then p.page = 1 end
        if p.page < 1 then p.page = p.pages end -- back from the first page: the last
        return p.page, p.pages, (p.page - 1) * perPage
    end
    function p.Update()
        if p.pages > 1 then
            p.next:SetText(string.format("%d/%d  >", p.page, p.pages))
            p.next:Show()
        else
            p.next:Hide()
        end
        return p.pages > 1
    end
    return p
end

--- A window of rows with a pager, an empty-state line and a bottom row of buttons (Locked items,
--- Pinned items, Mail ledger). `o` takes Shell's fields and: rows (per page), rowHeight, top (the
--- first row's y), makeRow(win, i) -> row (row.widgets: what the row shows), fillRow(row, entry, y),
--- list() -> entries, emptyText, pagerName, doneName, below(win, y) -> y of the bottom row (lines
--- under the list; default y - 10), left (buttons on the bottom row from the left), marked() ->
--- whether a name on screen carries the Mailworthy mark, onPage(win) (a page turn, before the redraw).
--- The pager sits on the bottom row, left of
--- Done (the list's last row, never the heading line: UX review U5).
--- Returns the Shell's `win` with win.rows, win.pager, win.empty, win.entries.
function Widgets.ListWindow(o)
    local win
    local shell = {}
    for k, v in pairs(o) do shell[k] = v end
    shell.refresh = function()
        if o.before then o.before(win) end
        local entries = o.list()
        win.entries = entries
        local _, _, first = win.pager.Clamp(#entries, o.rows)
        local shown = 0
        for i, row in ipairs(win.rows) do
            for _, w in ipairs(row.widgets) do w:Hide() end
            local e = entries[first + i]
            row.entry = e
            if e then
                o.fillRow(row, e, o.top - shown * o.rowHeight, i)
                for _, w in ipairs(row.widgets) do w:Show() end
                shown = shown + 1
            end
        end
        local y = o.top - shown * o.rowHeight
        if #entries == 0 then
            win.at(win.empty, 28, y - 4)
            win.empty:Show()
            y = y - 26
        else
            win.empty:Hide()
        end
        local bottom = o.below and o.below(win, y) or (y - 10)
        local x = 24
        for _, b in ipairs(o.left or {}) do
            win.at(b, x, bottom)
            x = x + (tonumber((b:GetWidth())) or 100) + 8
        end
        if win.pager.Update() then win.at(win.pager.next, -24 - 100 - 8, bottom, "TOPRIGHT") end
        win.at(win.done, -24, bottom, "TOPRIGHT")
        win.Finish(bottom, o.marked and o.marked() or false)
    end
    win = Widgets.Shell(shell)
    win.rows = {}
    for i = 1, o.rows do
        local row = o.makeRow(win, i)
        row.widgets = row.widgets or {}
        for _, w in ipairs(row.widgets) do w:Hide() end
        win.rows[i] = row
    end
    win.empty = Widgets.Label(win.frame, "GameFontHighlightSmall")
    win.empty:SetWidth(o.width - 56)
    win.empty:SetJustifyH("LEFT")
    win.empty:SetText(o.emptyText or "")
    win.empty:Hide()
    win.pager = Widgets.Pager(win.frame, o.pagerName, function()
        if o.onPage then o.onPage(win) end -- what a page turn resets (the ledger's armed Mark paid)
        win.Refresh()
    end)
    win.pager.next:Hide()
    win.Done(o.doneName)
    return win
end

--- One window, several views (UX review A4): `spec` = { view = { widget, ... }, ... }; a widget may
--- be in several views. views.Show(name) hides every widget of the other views and the `pooled`
--- ones (rows the view's own fill code shows), then shows this view's.
--- views.Buttons(name) -> the sorted global names of the view's buttons (specs).
function Widgets.Views(spec, pooled)
    local v = { spec = spec or {}, pooled = pooled or {} }
    --- Put `widget` in the view `name` (or in each of a list of views); returns the widget.
    function v.Add(name, widget)
        for _, n in ipairs(type(name) == "table" and name or { name }) do
            v.spec[n] = v.spec[n] or {}
            table.insert(v.spec[n], widget)
        end
        return widget
    end
    function v.Show(name)
        v.current = name
        local keep = {}
        for _, w in ipairs(v.spec[name] or {}) do keep[w] = true end
        for other, list in pairs(v.spec) do
            if other ~= name then
                for _, w in ipairs(list) do
                    if not keep[w] then w:Hide() end
                end
            end
        end
        for _, w in ipairs(v.pooled) do w:Hide() end
        for _, w in ipairs(v.spec[name] or {}) do w:Show() end
    end
    function v.Current() return v.current end
    function v.Buttons(name)
        local names = {}
        for _, w in ipairs(v.spec[name] or {}) do
            if type(w.IsObjectType) == "function" and w:IsObjectType("Button") and w:GetName() then
                names[#names + 1] = w:GetName()
            end
        end
        table.sort(names)
        return names
    end
    return v
end

-- Explanations (UX review U8) -----------------------------------------------------------------
-- A short label on the button, the full explanation in its tooltip: on mouse-over, and for the
-- controller while Mailworthy's highlight is on it (Nav.OnSelect), as the mail window's rows do.
-- Our own buttons and GameTooltip only.
local tips = setmetatable({}, { __mode = "k" }) -- button -> { title, text } (strings or fn(button))

local function tipLines(b)
    local t = tips[b]
    local title = type(t.title) == "function" and t.title(b) or t.title or b:GetText()
    local text = type(t.text) == "function" and t.text(b) or t.text
    return title, text
end

--- Show a button's explanation (mouse-over, or the controller's highlight on it).
function Widgets.ShowTip(b)
    local tip = rawget(_G, "GameTooltip")
    if not tips[b] or type(tip) ~= "table" then return end
    local title, text = tipLines(b)
    tip:SetOwner(b, "ANCHOR_RIGHT")
    tip:SetText(title or "")
    if text and text ~= "" then tip:AddLine(text, 1, 1, 1, true) end
    tip:Show()
end

local function hideTip(b)
    local tip = rawget(_G, "GameTooltip")
    if type(tip) == "table" and tip:GetOwner() == b then tip:Hide() end
end

--- Give one of our buttons an explanation: `title` (default: its label) and `text`, each a string
--- or fn(button) -> string, read each time it shows.
function Widgets.Tip(b, title, text)
    tips[b] = { title = title, text = text }
    b:HookScript("OnEnter", function(self) Widgets.ShowTip(self) end)
    b:HookScript("OnLeave", function(self) hideTip(self) end)
    return b
end

--- The explanation a button shows (specs, /mw report), or nil.
function Widgets.TipText(b)
    if not tips[b] then return nil end
    local _, text = tipLines(b)
    return text
end

--- The title of a button's explanation (specs), or nil: its label unless Widgets.Tip was given one.
function Widgets.TipTitle(b)
    if not tips[b] then return nil end
    return (tipLines(b))
end

local function onNavSelect(button)
    if Widgets.DisarmAll then Widgets.DisarmAll(button) end
    local tip = rawget(_G, "GameTooltip")
    if button and tips[button] then
        Widgets.ShowTip(button)
    elseif type(tip) == "table" and tips[tip:GetOwner() or false] then
        tip:Hide()
    end
end

local listening = false
ns.On("PLAYER_LOGIN", function()
    if listening or not ns.Nav then return end
    listening = true
    ns.Nav.OnSelect(onNavSelect)
end)

-- Two presses (UX review U7) -------------------------------------------------------------------
-- Remove, Forget and Publish took one press; Mark paid took two. One helper for the two-press
-- buttons: the first press says `confirmText` for 3 seconds, a second press within them acts. The
-- highlight moving to another button (Nav.Select), the window closing or the time running out
-- cancels it. The mail window uses the same helper.
Widgets.CONFIRM_SECONDS = 3
local confirms = setmetatable({}, { __mode = "k" }) -- button -> { text, confirm, armedAt, token }

--- Back to the first press's label (the row now shows another thing, the window closed, ...).
function Widgets.Disarm(b)
    local c = confirms[b]
    if not c or not c.armedAt then return end
    c.armedAt = nil
    b:SetText(c.text)
    if c.disarmed then c.disarmed(b) end
end
--- `fn(b)` when a ConfirmButton's question is over, answered or not: for a window that says more about it beside it.
function Widgets.OnDisarm(b, fn) if confirms[b] then confirms[b].disarmed = fn end end

--- Disarm every two-press button but `except` (the highlight moved to another button).
function Widgets.DisarmAll(except)
    for b in pairs(confirms) do
        if b ~= except then Widgets.Disarm(b) end
    end
end

--- Is the button waiting for its second press?
function Widgets.Armed(b)
    local c = confirms[b]
    return c ~= nil and c.armedAt ~= nil
end

--- Change a two-press button's label (shown at once unless it is waiting for its second press).
function Widgets.SetConfirmText(b, text)
    local c = confirms[b]
    if not c then return b:SetText(text) end
    c.text = text
    if not c.armedAt then b:SetText(text) end
end

--- A button that acts on its second press: `onConfirm(button)`; `onArm(button)` (optional) runs on
--- the first (a hint line). `needs()` (optional): asked at each first press; false acts on that press, with no
--- question (the vendor dock's Vendor all asks only when a run would push stacks out of the Buyback tab).
--- Create it at login.
function Widgets.ConfirmButton(parent, text, confirmText, width, onConfirm, name, onArm, needs)
    local c = { text = text, confirm = confirmText or "Sure?", token = 0 }
    local b
    b = Widgets.Button(parent, text, width, function(self)
        if not c.armedAt and needs and not needs() then return onConfirm(self) end
        local now = tonumber(GetTime and GetTime()) or 0
        if c.armedAt and now - c.armedAt <= Widgets.CONFIRM_SECONDS then
            Widgets.Disarm(self)
            return onConfirm(self)
        end
        c.armedAt, c.token = now, c.token + 1
        local token = c.token
        self:SetText(c.confirm)
        if onArm then onArm(self) end
        ns.Util.After(Widgets.CONFIRM_SECONDS, function()
            if c.token == token then Widgets.Disarm(b) end
        end)
    end, name)
    confirms[b] = c
    if parent and type(parent.HookScript) == "function" then
        parent:HookScript("OnHide", function() Widgets.Disarm(b) end)
    end
    return b
end

-- Folding (a tester, 2026-12-03: the vendor window "needs to be collapsible, all of the windows should be";
-- the operator's picks the same day on media/collapsible-windows-prototype.html: "all As") ------------------
-- Every window but the pin warning has a small "-" left of its X (pick 2A; the Suggested block's fold is the
-- same button with the same name). A press folds the window to a bar where its title bar was: the title and
-- one line (pick 1A: `summary`), "+" to open it again as it was, X and Escape to close it. Pick 3A: a window
-- that opens by itself (`remember`: the mail window, the bank dock, the vendor dock) comes back folded until
-- it is opened again, saved for the account (MailworthyDB.folded); a window opened by a press always opens
-- unfolded. Pick 4A: the "-" is for the mouse (Nav.Skip, like Setup in a title bar), the controller folds the
-- window its highlight is in with R3 (PadKey, Widgets.FoldTop). Pick 5A: all of them.
--
-- How: the folded window is HIDDEN and a bar of its own stands in its place, anchored to it (so a docked
-- window's bar stays docked and a window opened beside it stays beside it). Hidden is what makes it safe
-- and simple: nothing on it can be pressed (a folded window can't send, sell or deposit: its list isn't on
-- screen), the controller lets go of it as of a closed one (PadKey reads Nav.AnyShown), and whatever opens
-- the window opens it unfolded (its OnShow). Both frames are made with the window, at login; nothing is
-- parented into a Blizzard frame that the window itself isn't a child of. Switch: windowFold.
Widgets.FOLD_HEIGHT = 44
local folds = setmetatable({}, { __mode = "k" }) -- window -> { name, bar, button, open, title, sum, o, folded }

local function foldStore()
    if type(MailworthyDB) ~= "table" then return nil end
    MailworthyDB.folded = type(MailworthyDB.folded) == "table" and MailworthyDB.folded or {}
    return MailworthyDB.folded
end

--- Does this window fold (it has the button: not the pin warning, not with /mw feature windowFold off)?
function Widgets.CanFold(f) return folds[f] ~= nil end
--- A window's fold button, or nil.
function Widgets.FoldButton(f) return folds[f] and folds[f].button or nil end

--- Is this window folded right now (its bar stands in its place)?
function Widgets.Folded(f)
    local fold = folds[f]
    return fold ~= nil and fold.folded == true
end

--- A folded window's bar (specs, /mw report), or nil for a window that doesn't fold.
function Widgets.FoldBar(f) return folds[f] and folds[f].bar or nil end

-- With the controller UI on, a fold needs a way back that is a key (AGENTS "Input": every feature works with
-- a controller, no required typing). A window whose way back is Triangle at its host says whether that key
-- is there (`padBack`): at the bank with a bag addon's own bank window it isn't (the addon keeps Triangle;
-- Codex review, 2026-12-03: R3 folded the dock and nothing but the mouse opened it again, at every visit
-- once remembered). Without it the window doesn't fold there and opens unfolded.
local function stuck(fold)
    return fold.o.padBack ~= nil and ns.MailButton.GamepadUI() and fold.o.padBack() ~= true
end

--- Did the player leave this window folded (pick 3A)? Only a window that opens by itself is remembered:
--- its opening-by-itself path shows it folded (Widgets.ShowFolded) instead of open. Never where the
--- controller couldn't open it again.
function Widgets.FoldRemembered(f)
    local fold, store = folds[f], foldStore()
    return fold ~= nil and fold.o.remember == true and store ~= nil and store[fold.name] == true and not stuck(fold)
end

--- Can this window be folded right now: it folds, no run of its own is going, and with a controller there
--- is a key to open it again?
function Widgets.FoldAllowed(f)
    local fold = folds[f]
    if not fold then return false end
    if fold.o.busy ~= nil and fold.o.busy() == true then return false end
    return not stuck(fold)
end

local function remember(fold, folded)
    local store = foldStore()
    if store and fold.o.remember then store[fold.name] = folded and true or nil end
end

--- Pure: the bar's line after the title, or "" for none.
function Widgets.FoldLine(summary)
    summary = type(summary) == "string" and summary or ""
    return summary ~= "" and ("· " .. summary) or ""
end

--- Redraw a folded window's bar: its title and its one line (pick 1A).
function Widgets.FoldSummary(f)
    local fold = folds[f]
    if not fold then return end
    local okTitle, title = pcall(function() return fold.o.title and fold.o.title() end)
    local okSum, sum = pcall(function() return fold.o.summary and fold.o.summary() end)
    if not okTitle then ns.Log.Caught("ui", "%s: fold title error: %s", fold.name, tostring(title)) end
    if not okSum then ns.Log.Caught("ui", "%s: fold summary error: %s", fold.name, tostring(sum)) end
    fold.title:SetText(okTitle and title or "")
    fold.sum:SetText(Widgets.FoldLine(okSum and sum or nil))
end

--- The bar's two texts (specs, /mw report): title, line.
function Widgets.FoldText(f)
    local fold = folds[f]
    if not fold then return nil end
    return fold.title:GetText(), fold.sum:GetText()
end

--- What a window says folded and when it may fold: `o` = { title = fn() -> text, summary = fn() -> text or
--- nil, busy = fn() -> true while a run is going (no fold then), remember = true for a window that opens by
--- itself, show = fn() (open it again as it was; default: Show, then `refresh()`), refresh = fn(), log = text,
--- padBack = fn() -> true while the controller has a key that opens it again (Triangle at its host),
--- closed = fn() (a folded window was closed: what its own OnHide clears when it closes unfolded) }.
function Widgets.FoldOptions(f, o)
    local fold = folds[f]
    if not fold then return end
    for k, v in pairs(o or {}) do fold.o[k] = v end
end

--- The "-" is off while the window's run is going (Send, Vendor all, Deposit all: Stop stays on screen),
--- and where a controller couldn't open the window again.
function Widgets.FoldSync(f)
    local fold = folds[f]
    if not fold then return end
    if Widgets.FoldAllowed(f) then fold.button:Enable() else fold.button:Disable() end
end

-- A folded window is closed (its bar's X, Escape, or its host closing): the bar goes, and the window's own
-- cleanup runs as it does when it closes unfolded. What was remembered stays.
local function closeFolded(fold, why)
    if not fold.folded then return end
    fold.folded = false
    if fold.bar:IsShown() then fold.bar:Hide() end
    if fold.o.closed then
        local ok, err = pcall(fold.o.closed)
        if not ok then ns.Log.Caught("ui", "%s: closed-while-folded error: %s", fold.name, tostring(err)) end
    end
    ns.Log.Add("ui", "%s closed while folded (%s)", fold.o.log or fold.name, tostring(why))
end

-- The bar up in the window's place: under the same parent (the mail window hangs on the mail tab showing,
-- and so does its bar) and on the same strata.
local function showBar(f, fold, parent)
    local bar = fold.bar
    local ok, err = pcall(function()
        parent = parent or UIParent
        if bar:GetParent() ~= parent then bar:SetParent(parent) end
        bar:SetFrameStrata(f:GetFrameStrata())
    end)
    if not ok then ns.Log.Add("ui", "%s: fold bar not placed: %s", fold.name, tostring(err)) end
    local was = bar:IsShown()
    bar:Show() -- its OnShow draws the line
    if was then Widgets.FoldSummary(f) end
    bar:Raise()
end

--- Fold a shown window to its bar. False when it doesn't fold, isn't shown, or its run is going.
function Widgets.Fold(f, how)
    local fold = folds[f]
    if not fold or fold.folded or not f:IsShown() then return false end
    if not Widgets.FoldAllowed(f) then return false end
    local parent = f:GetParent() -- before Hide: the mail window goes back under the Send tab when it hides
    fold.folded = true           -- before Hide: an OnHide listener can tell a fold from a close (Widgets.Folded)
    showBar(f, fold, parent)
    f:Hide()
    remember(fold, true)
    ns.Log.Add("ui", "%s folded (%s)", fold.o.log or fold.name, tostring(how))
    return true
end

--- A window that opens by itself and was left folded (Widgets.FoldRemembered): its bar instead of the
--- window. The caller has placed the window (hidden) where it would open.
function Widgets.ShowFolded(f)
    local fold = folds[f]
    if not fold then return false end
    if f:IsShown() then return Widgets.Fold(f, "opened folded") end
    fold.folded = true
    showBar(f, fold, f:GetParent())
    ns.Log.Add("ui", "%s opened folded (remembered)", fold.o.log or fold.name)
    return true
end

--- Open a folded window again, as it was ("+", or whatever opens the window: its button, Triangle).
function Widgets.Unfold(f, how)
    local fold = folds[f]
    if not fold or not fold.folded then return false end
    fold.folded = false
    fold.bar:Hide()
    remember(fold, false)
    ns.Log.Add("ui", "%s unfolded (%s)", fold.o.log or fold.name, tostring(how))
    if fold.o.show then
        fold.o.show()
    else
        f:Show()
        if fold.o.refresh then fold.o.refresh() end
        if type(f.Raise) == "function" then f:Raise() end
    end
    return true
end

--- The window is over, folded or not (its mailbox, bank or merchant closed): the window and its bar go.
--- What was remembered stays: it comes back as it was left.
function Widgets.Close(f)
    local fold = folds[f]
    if fold then closeFolded(fold, "its host closed") end
    if f:IsShown() then f:Hide() end
end

--- The controller's fold (pick 4A: R3): the window its highlight is in. Returns that window when it folded.
function Widgets.FoldTop(how)
    local root = ns.Nav.Root()
    if root and Widgets.Fold(root, how or "R3") then return root end
    return nil
end

--- Where a title bar's own button (Setup) goes: the x of its right edge from the window's TOPRIGHT, left of
--- the "-" when the window folds.
function Widgets.TitleRight(f)
    return folds[f] and -68 or -40
end

--- /mw report: which windows are folded now, and which are remembered folded.
function Widgets.FoldReportLines()
    local now, saved = {}, {}
    for _, fold in pairs(folds) do
        if fold.folded then now[#now + 1] = fold.name end
    end
    for name in pairs(foldStore() or {}) do saved[#saved + 1] = name end
    table.sort(now)
    table.sort(saved)
    return { string.format("window fold: %s; folded now: %s; remembered folded: %s",
        ns.Features.On("windowFold") and "on" or "off", #now > 0 and table.concat(now, ", ") or "none",
        #saved > 0 and table.concat(saved, ", ") or "none") }
end

createFold = function(f, name)
    local fold = { name = name, o = {}, folded = false }
    folds[f] = fold
    local b = Widgets.Button(f, "-", 24, function() Widgets.Fold(f, "the fold button") end, name .. "Fold")
    b:SetPoint("TOPRIGHT", -40, -11) -- clear of the X (32 wide at -6)
    -- For the mouse: above every other button, as a D-pad stop it would take the controller's top-left start
    -- and, in the mail window, the top row's Up-to-Send shortcut (pick 4A; the title bar's Setup button is
    -- skipped for the same reason). The controller: R3.
    ns.Nav.Skip(b)
    Widgets.Tip(b, "Fold", function()
        if stuck(fold) then return "Not here with a controller: no key would open this window again." end
        return "Fold this window to its title bar. It stays where it is; + opens it again as it was."
            .. (ns.MailButton.GamepadUI() and ns.Features.On("padFold")
                and ("\n" .. ns.Gamepad.Name(ns.Gamepad.STICK_RIGHT_PRESS) .. " on a controller.") or "")
    end)
    fold.button = b
    local bar = backdropped(name .. "Folded")
    bar:SetHeight(Widgets.FOLD_HEIGHT)
    bar:SetFrameStrata("DIALOG")
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    fold.bar = bar
    local close = CreateFrame("Button", name .. "FoldedClose", bar, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function() bar:Hide() end)
    fold.open = Widgets.Button(bar, "+", 24, function() Widgets.Unfold(f, "the fold button") end, name .. "Unfold")
    fold.open:SetPoint("TOPRIGHT", -40, -11)
    Widgets.Tip(fold.open, "Open", function()
        local _, line = Widgets.FoldText(f)
        return "Open this window again, as it was." .. (line and line ~= "" and ("\n" .. line:gsub("^· ", "")) or "")
    end)
    fold.title = Widgets.Label(bar, "GameFontNormal")
    fold.title:SetPoint("LEFT", 18, 0)
    -- One line, cut last at the "+" (AGENTS "Windows and labels"); the "+" button's tooltip has it whole.
    fold.sum = Widgets.Label(bar, "GameFontHighlightSmall")
    fold.sum:SetPoint("LEFT", fold.title, "RIGHT", 8, 0)
    fold.sum:SetPoint("RIGHT", fold.open, "LEFT", -8, 0)
    fold.sum:SetJustifyH("LEFT")
    if fold.sum.SetWordWrap then fold.sum:SetWordWrap(false) end
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, name .. "Folded") end
    -- The bar hidden by its X or Escape (its own shown flag is off; hidden with its parent, it isn't): the
    -- window is closed. What was remembered stays (pick 3A: "until you open it again").
    bar:SetScript("OnHide", function(self)
        if fold.folded and not self:IsShown() then closeFolded(fold, "its bar closed") end
    end)
    -- On screen (again: the mail window's bar comes and goes with its tab): the line as the bags are now.
    bar:SetScript("OnShow", function() Widgets.FoldSummary(f) end)
    bar:Hide()
    -- The window itself shown, by anything: it is open, so not folded, and no longer remembered folded.
    f:HookScript("OnShow", function()
        if fold.folded then
            fold.folded = false
            bar:Hide()
        end
        -- Opened unfolded only because a controller couldn't have opened it again: what was left stays.
        if not stuck(fold) then remember(fold, false) end
    end)
end

-- A folded window's line follows the bags and what a scan reads (locks, pins, bindings...), while its bar is
-- on screen: a mail window left folded has no bar away from the mailbox, and its line is a bag scan, not to
-- be run at every bag update of the session (each shot of a bow is one). The bar's OnShow draws it again.
local function refreshFolded()
    for f, fold in pairs(folds) do
        if fold.folded and fold.bar:IsVisible() then Widgets.FoldSummary(f) end
    end
end
ns.On("BAG_UPDATE_DELAYED", refreshFolded)
ns.On("PLAYER_LOGIN", function()
    if ns.Bags and ns.Bags.OnInputsChanged then
        ns.Bags.OnInputsChanged(function(_, lazy)
            if not lazy then refreshFolded() end
        end)
    end
end)
