-- Bank here or on the alt, remembered (operator, 2026-11-29: "a quick toggle on both the mail window and
-- bank window to flip each item on Bank here or bank alt"; media/bank-dock-prototype.html, pick 2A:
-- "remembered for that item on this character until you flip it back"). Before, a bank-here row's Alt
-- lasted one mailbox visit (Routes.Pick), so an item this character never means to bank had to be
-- flipped again at every mailbox.
--
-- One saved choice per item, per character (MailworthyCharDB.bankWhere[itemID] = { where, link,
-- profession, at }), only where it differs from the item's own rule:
--   "alt"   on what this character banks itself (BH: its profession uses it, or a bank-here pin): Send
--           mails it to the bank alt, as the row's Alt did for one visit;
--   "here"  on a material its profession's switch sends to the bank alt (Config.ProfessionMode "alt"):
--           it stays, to bank on this character.
-- It decides nothing by itself: Bags.Evaluate reads it per item and applies it through the same checks
-- as the visit's pick (Routes.AltOffered: never a hard keep, item data not loaded yet, a failed price
-- call or a binding naming this character, and only while the bank alt takes this visit's mail), so a
-- saved Alt that can't be honoured leaves the item where its own rule puts it. `profession` is the
-- switch it was saved against (a skill line ID): setting that profession's switch clears its rows
-- (Config.SetProfessionMode), which then follow the profession again.
local _, ns = ...

local Where = {}
ns.BankWhere = Where

Where.HERE, Where.ALT = "here", "alt"
Where.BUSY = "Sending: that can't change until it's done."

local changed = ns.Util.Signal("bank where")
Where.OnChanged = changed.Add

local function store()
    if type(MailworthyCharDB) ~= "table" then return {} end
    return ns.Util.Store(MailworthyCharDB, "bankWhere")
end

--- The saved entry for an item ({ where, link, profession, at }), or nil.
function Where.Entry(itemID)
    local entry = itemID and store()[itemID]
    if type(entry) ~= "table" or (entry.where ~= Where.HERE and entry.where ~= Where.ALT) then return nil end
    return entry
end

--- Where this character banks an item, when the player saved it: "here", "alt" or nil.
function Where.Get(itemID)
    local entry = Where.Entry(itemID)
    return entry and entry.where or nil
end

local function fire(itemID, where)
    changed.Fire(itemID, where)
    if ns.Bags then ns.Bags.InputsChanged("bank where") end
end

--- Save where this character banks an item ("here" / "alt"), or forget it (nil: its own rule again).
--- `profession`: the skill line ID of the profession that keeps it, if one does. Not while a send
--- runs (what is on its way was previewed). Returns true when it was saved, and the entry before.
function Where.Set(itemID, where, link, profession, how)
    if not itemID then return false end
    if ns.Mailer and ns.Mailer.Busy() then
        ns.Print(Where.BUSY)
        return false
    end
    if where ~= nil and where ~= Where.HERE and where ~= Where.ALT then return false end
    local before = Where.Entry(itemID)
    store()[itemID] = where and { where = where, link = link, profession = tonumber(profession), at = time() } or nil
    ns.Log.Add("where", "%s (item %s) banks %s on this character, by %s", tostring(link), tostring(itemID),
        where or "by its own rule", tostring(how))
    fire(itemID, where)
    return true, before
end

--- Put back an entry as it was (an Undo): `entry` from Where.Set's second return or
--- Where.ClearProfession, nil for none.
function Where.Restore(itemID, entry)
    if not itemID or (ns.Mailer and ns.Mailer.Busy()) then return false end
    store()[itemID] = type(entry) == "table" and entry or nil
    fire(itemID, entry and entry.where or nil)
    return true
end

--- Forget the rows saved against a profession's switch (its skill line ID): they follow the profession
--- again. Returns what it removed, { [itemID] = entry }.
function Where.ClearProfession(profession)
    local removed, any = {}, false
    profession = tonumber(profession)
    if not profession then return removed end
    for itemID, entry in pairs(store()) do
        if type(entry) == "table" and tonumber(entry.profession) == profession then removed[itemID] = entry end
    end
    for itemID in pairs(removed) do
        store()[itemID] = nil
        any = true
    end
    if any then fire(nil, nil) end
    return removed
end

--- Is a side saved for any item on this character?
function Where.Any()
    for itemID in pairs(store()) do
        if Where.Entry(itemID) then return true end
    end
    return false
end

--- The saved items, by name: { { itemID, link, name, where } }.
function Where.List()
    local list = {}
    for itemID in pairs(store()) do
        local entry = Where.Entry(itemID)
        if entry then
            local link = type(entry.link) == "string" and entry.link or nil
            list[#list + 1] = { itemID = itemID, link = link, name = ns.Locks.NameOf(itemID, link), where = entry.where }
        end
    end
    table.sort(list, function(a, b)
        if a.name:lower() ~= b.name:lower() then return a.name:lower() < b.name:lower() end
        return tostring(a.itemID) < tostring(b.itemID)
    end)
    return list
end

--- For /mw report.
function Where.Describe()
    local list = {}
    for _, entry in ipairs(Where.List()) do list[#list + 1] = string.format("%d %s %s", entry.itemID, entry.where, entry.name) end
    return #list > 0 and table.concat(list, ", ") or "none"
end
