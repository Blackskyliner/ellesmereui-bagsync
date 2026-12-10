-- Shared setup for screenshot scenarios (prepended to every scenario file).
-- Fixture data, browser at the screen's top-left corner, default scale.
local ns = EllesmereUIBagsAlts._ns

-- The simulator's own WoW Forever character is a level 20 leveller in green
-- gear whose items it has no icons for. The screenshots show a level 60
-- character in epic gear instead: the item set the simulator equips on
-- retail, the only epics its Forever item table knows. This runs before the
-- first scan, which is the browser opening.
if ns.Compat.IS_FOREVER then
    A_Admin.SetPlayerLevel(60)
    for _, slot in ipairs({ 4, 17 }) do A_Admin.UnequipItem(slot) end
    for slot, id in pairs({ [1] = 211993, [2] = 230637, [3] = 211991, [5] = 211996, [6] = 211990,
                            [7] = 211992, [8] = 211995, [9] = 211989, [10] = 211994, [11] = 225748,
                            [12] = 215135, [13] = 218715, [14] = 236914, [15] = 211988, [16] = 229181 }) do
        A_Admin.EquipItem(slot, id)
    end
end

EUIAltsSimFixture.Install()

function VisualScene(owner, tab, query)
    ns.Browser:Open(owner)
    if tab then ns.Browser:SelectTab(tab) end
    ns.Browser:SetQuery(query or "")
    local f = EllesmereUIBagsAltsBrowser
    if query then
        f.search:SetText(query)
        -- The client fires OnTextChanged(userInput=false) on SetText (hiding
        -- the template's "Search" instructions); the simulator does not.
        f.search:GetScript("OnTextChanged")(f.search, false)
    end
    f:SetScale(1)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
    ns.Browser:Refresh()
    return f
end

-- Hover the first element of a pool (or a grid button) matching pred.
function VisualHover(list, count, pred)
    for i = 1, count do
        local e = list[i]
        if pred(e) then
            e:GetScript("OnEnter")(e)
            return e
        end
    end
    error("VisualHover: nothing matched")
end
