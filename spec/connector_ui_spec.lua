local wow = require("wow")
local fakeEUI = require("fake_eui")

local function bootWithEUI(eopts, state)
    local rec
    local env, ns = wow.boot(state or wow.defaultState(), nil, {
        beforeLoad = function(env) rec = fakeEUI.install(env, eopts) end,
    })
    return env, ns, rec
end

local function richWorld()
    local s = wow.defaultState()
    wow.putItem(s, 0, 1, 19019, 1)
    wow.putItem(s, 0, 2, 2589, 20)
    wow.putItem(s, 1, 1, 230000, 1, wow.itemLink(230000, "item:230000::::::::80:66::13:1:10256"))
    wow.putItem(s, 1, 2, 6948, 1)
    return s
end

describe("EUIBagsExt connector when an EUI function is gone (API drift)", function()
    local env, Ext
    before_each(function()
        env = wow.boot(wow.defaultState())
        Ext = env.EllesmereUIBagsExt
        local E = env.EllesmereUI
        E.RegisterSkin, E.GetFontPath, E.GetAccentColor, E.L = nil, nil, nil, nil
        E.ShowWidgetTooltip, E.HideWidgetTooltip, E.ShowConfirmPopup = nil, nil, nil
        E._ModuleNS = nil
        env.EUI_CategoryManager = nil
        env.EUI_Bags._searchBox = nil
    end)

    it("degrades quietly everywhere, without throwing", function()
        assert.is_false(Ext:RegisterSkin("x", function() end))
        assert.are.same({ env.STANDARD_TEXT_FONT, "" }, { Ext:GetFont() })
        local r, g, b = Ext:GetAccentColor()
        assert.is_number(r); assert.is_number(g); assert.is_number(b)
        assert.are.equal("Hello", Ext:L("Hello"))
        assert.is_false(Ext:SkinItemButton(env.CreateFrame("ItemButton")))
        assert.is_nil(Ext:ClassifyItem("x", 1))
        assert.are.equal("", Ext:GetBagSearchText())
        assert.is_false(Ext:Confirm({ title = "T", message = "M" }))
        Ext:ShowTooltip(env.CreateFrame("Button"), "hi")
        Ext:HideTooltip()
        assert.is_nil(env.GameTooltip.owner)                   -- never Blizzard's shared tooltip
        assert.are.same({}, env.__errors)
    end)

    it("hands out EUI's pixel size and close glyph, and hooks the bag window", function()
        local lib = env.EllesmereUIBagsExt
        assert.are.equal(0.7111, lib:GetPixelSize())
        assert.are.equal("Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-close.png", lib.CLOSE_ICON)
        local shown = 0
        assert.is_true(lib:HookBagsShown(function() shown = shown + 1 end))
        env.EUI_Bags:Hide()
        env.EUI_Bags:Show()
        assert.are.equal(1, shown)
        local pp = env.EllesmereUI.PP
        env.EllesmereUI.PP = nil                               -- drift: EUI renamed its PP
        assert.are.equal(1, lib:GetPixelSize())
        env.EllesmereUI.PP = pp
    end)

    it("keeps the highest embedded version", function()
        local ns = env.__ns
        local _ = ns
        local lib = env.EllesmereUIBagsExt
        assert.are.equal(3, lib.minor)
        lib.minor = 99
        local chunk = assert(loadfile(wow.ROOT .. "/EllesmereUIBags_Alts/Libs/EUIBagsExt/EUIBagsExt.lua"))
        setfenv(chunk, env)
        chunk()
        assert.are.equal(99, env.EllesmereUIBagsExt.minor)
    end)
end)

describe("EUIBagsExt connector with EllesmereUI", function()
    it("delegates looks, house UI and categories to EUI", function()
        local env, _, rec = bootWithEUI()
        local Ext = env.EllesmereUIBagsExt
        assert.is_true(Ext:IsBagsLoaded())
        local path, flag = Ext:GetFont("bags")
        assert.truthy(path:find("Expressway", 1, true))
        assert.are.equal("OUTLINE", flag)
        assert.are.same({ 0.1, 0.2, 0.3 }, { Ext:GetAccentColor() })
        local btn = env.CreateFrame("ItemButton")
        assert.is_true(Ext:SkinItemButton(btn))
        assert.is_true(rec.skinned[btn].anchorIcon)
        assert.is_true(Ext:SetItemBorderColor(btn, 1, 0, 0, 1))
        assert.are.same({ 1, 0, 0, 1 }, rec.borders[btn])
        Ext:Confirm({ title = "T" })
        assert.are.equal("T", rec.popups[#rec.popups].title)
        Ext:ShowTooltip(btn, "x")
        assert.are.equal("x", rec.tooltips[1][2])
        local idx, name = Ext:ClassifyItem(wow.itemLink(19019), 19019)
        assert.are.equal(1, idx)
        assert.are.equal("Weapons / Trinkets", name)
    end)

    it("survives EUI functions that throw", function()
        local env = bootWithEUI({ skinThrows = true, classifyThrows = true })
        local Ext = env.EllesmereUIBagsExt
        assert.is_false(Ext:RegisterSkin("x", function() end))
        assert.is_nil(Ext:ClassifyItem(wow.itemLink(19019), 19019))
        assert.are.same({}, env.__errors)
    end)

    it("places header buttons next to the item count without touching EUI frames", function()
        local env = bootWithEUI()
        local Ext = env.EllesmereUIBagsExt
        local header = env.EUI_Bags.Header
        local before = {}
        for k, v in pairs(header) do before[k] = v end
        local clicked = 0
        assert.is_true(Ext:RegisterHeaderButton("a", { tooltip = "A", onClick = function() clicked = clicked + 1 end, order = 2 }))
        assert.is_true(Ext:RegisterHeaderButton("b", { tooltip = "B", order = 1 }))
        local a, b = Ext:GetHeaderButton("a"), Ext:GetHeaderButton("b")
        assert.are.equal(header, a:GetParent())
        local p, rel = b:GetPoint(1)
        assert.are.equal("LEFT", p)
        assert.are.equal(header.itemCount, rel)
        local _, relA = a:GetPoint(1)
        assert.are.equal(b, relA)                      -- ordered: b then a
        a:Click()
        assert.are.equal(1, clicked)
        -- No field of the EUI header was written (children list aside).
        for k, v in pairs(header) do
            if k ~= "children" and k ~= "regions" and k ~= "points" then assert.are.equal(before[k], v, k) end
        end
        Ext:SetHeaderButtonShown("b", false)
        assert.is_false(b:IsShown())
        local _, relA2 = a:GetPoint(1)
        assert.are.equal(header.itemCount, relA2)      -- re-laid out
    end)

    it("joins EUI's header icon chain, so EUI's later icons and Sell Junk line up left of ours", function()
        local env, _, rec = bootWithEUI({ headerIcons = true })
        local Ext, bags = env.EllesmereUIBagsExt, env.EUI_Bags
        assert.is_true(Ext:RegisterHeaderButton("a", { tooltip = "A", order = 2 }))
        assert.is_true(Ext:RegisterHeaderButton("b", { tooltip = "B", order = 1 }))
        local a, b = Ext:GetHeaderButton("a"), Ext:GetHeaderButton("b")
        local function rel(f) return select(2, f:GetPoint(1)) end
        -- search box <- a <- b <- junk coin: b then a, left to right
        assert.are.same({ "RIGHT", bags._searchBox, "LEFT", -13, 0 }, { a:GetPoint(1) })
        assert.are.equal(a, rel(b))
        assert.are.equal(b, rel(bags._junkBtn))
        -- A round medallion in the gold rim, as EllesmereUI's own icons are.
        assert.are.equal("bag-border", a.rim.atlas)
        assert.are.equal(1, #a.icon.masks)
        rec.merchant = true
        bags:SyncHeaderIcons()
        assert.are.equal(b, rel(bags._junkBtn))
        assert.are.equal(bags._sellJunkBtn, bags._hdrEdge)
        -- Hiding one re-runs EUI's pass; the chain closes the gap.
        Ext:SetHeaderButtonShown("a", false)
        assert.are.equal(bags._searchBox, rel(b))
        assert.are.equal(b, rel(bags._junkBtn))
    end)

    it("checks the chain once and then leaves it alone", function()
        local env, _, rec = bootWithEUI({ headerIcons = true })
        local Ext, bags = env.EllesmereUIBagsExt, env.EUI_Bags
        assert.is_true(Ext:RegisterHeaderButton("a", { tooltip = "A" }))
        local a = Ext:GetHeaderButton("a")
        assert.are.equal(a, select(2, bags._junkBtn:GetPoint(1)))
        rec.chain = "ignores"   -- no second check once the chain held
        bags:SyncHeaderIcons()
        assert.are.equal(bags._searchBox, select(2, a:GetPoint(1)))
    end)

    for _, how in ipairs({ "ignores", "skips" }) do
        it("goes back after the item count for the session when EUI " .. how .. " its link", function()
            local env, _, rec = bootWithEUI({ headerIcons = true, lateHeader = true })
            local Ext, bags = env.EllesmereUIBagsExt, env.EUI_Bags
            rec.chain = how
            fakeEUI.createHeader()
            local bagsNS = env.EllesmereUI._ModuleNS["EllesmereUIBags"]
            local syncProtect = bagsNS.SyncProtectIcon
            assert.is_true(Ext:RegisterHeaderButton("a", { tooltip = "A" }))
            local a = Ext:GetHeaderButton("a")
            local p, rel, rp = a:GetPoint(1)
            assert.are.same({ "LEFT", bags.Header.itemCount, "RIGHT" }, { p, rel, rp })
            assert.are.equal(syncProtect, bagsNS.SyncProtectIcon)   -- EUI's own function again
            assert.are.equal(bags._searchBox, select(2, bags._junkBtn:GetPoint(1)))
            rec.chain = nil
            bags:SyncHeaderIcons()
            Ext:SetHeaderButtonShown("a", true)
            assert.are.equal(bags.Header.itemCount, select(2, a:GetPoint(1)))
        end)
    end

    it("attaches once the header appears (hooked OnShow), if it did not exist yet", function()
        local env = bootWithEUI({ lateHeader = true })
        local Ext = env.EllesmereUIBagsExt
        assert.is_true(Ext:RegisterHeaderButton("late", { tooltip = "L" }))
        assert.is_nil(Ext:GetHeaderButton("late"))
        fakeEUI.createHeader()
        env.EUI_Bags:Show()
        assert.is_table(Ext:GetHeaderButton("late"))
        assert.are.equal(env.EUI_Bags.Header, Ext:GetHeaderButton("late"):GetParent())
    end)

    it("delegates to a native upstream RegisterHeaderButton when EUI ships one", function()
        local env = bootWithEUI()
        local calls = {}
        function env.EUI_Bags:RegisterHeaderButton(key, opts) calls[#calls + 1] = { key, opts } return true end
        assert.is_true(env.EllesmereUIBagsExt:RegisterHeaderButton("n", { tooltip = "N" }))
        assert.are.equal("n", calls[1][1])
        assert.is_nil(env.EllesmereUIBagsExt:GetHeaderButton("n"))
    end)
end)

describe("Header button feature", function()
    it("is off by default and toggles with the setting", function()
        local env, ns = bootWithEUI(nil, richWorld())
        local Ext = env.EllesmereUIBagsExt
        assert.is_nil(Ext:GetHeaderButton("EllesmereUIBags_Alts"))
        ns.db.settings.ui.headerButton = true
        ns.SettingsChanged()
        local btn = Ext:GetHeaderButton("EllesmereUIBags_Alts")
        assert.is_true(btn:IsShown())
        btn:Click()
        assert.is_true(ns.Browser:IsShown())
        btn:Click()
        assert.is_false(ns.Browser:IsShown())
        ns.db.settings.ui.headerButton = false
        ns.SettingsChanged()
        assert.is_false(btn:IsShown())
    end)

    it("explains itself when EUI Bags is missing", function()
        local env, ns = wow.boot(wow.defaultState())
        ns.db.settings.ui.headerButton = true
        ns.SettingsChanged()
        assert.truthy(table.concat(env.__chat, "\n"):find("/alts", 1, true))
        assert.are.same({}, env.__errors)
    end)
end)

describe("Browser", function()
    -- Alice (with warband bank) and Bob, then Alice logs in again with EUI loaded.
    local function world()
        local env = bootWithEUI(nil, richWorld())
        env.__state.bankTabs[2] = { { ID = 12, name = "Mats" } }
        env.__state.bags[12] = { size = 98, slots = {} }
        wow.putItem(env.__state, 12, 1, 190396, 500)
        env.FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 8)
        env.FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 8)
        local env2 = wow.relog(env, { name = "Bob", class = "WARRIOR" })
        wow.putItem(env2.__state, 0, 1, 2589, 3)
        env2.FireEvent("BAG_UPDATE", 0)
        env2.FireEvent("BAG_UPDATE_DELAYED")
        local rec
        local envA, nsA = wow.boot(richWorld(), wow.logout(env2), {
            beforeLoad = function(e) rec = fakeEUI.install(e) end,
        })
        return envA, nsA, rec
    end

    it("is not built before the first open (zero cost unless used)", function()
        local env = wow.boot(wow.defaultState())
        assert.is_nil(env.EllesmereUIBagsAltsBrowser)
    end)

    it("lists characters, warband and renders the selected character's bags", function()
        local env, ns = world()
        env.Slash("")
        local f = env.EllesmereUIBagsAltsBrowser
        assert.is_true(f:IsShown())
        local rows = {}
        for i = 1, f.sideRows.used do rows[#rows + 1] = f.sideRows.items[i].ownerKey end
        assert.are.same({ "*all", "*realm:Blackhand", "Player-1-Alice", "Player-1-Bob", "#warband" }, rows)
        assert.are.equal("Player-1-Alice", ns.Browser:GetState().owner)
        assert.are.equal(4, f.grid.used)
        -- the rich link survives into the button reference
        local found = false
        for i = 1, f.grid.used do
            if f.grid.buttons[i].ref:find("10256", 1, true) then found = true end
        end
        assert.is_true(found)
        assert.are.same({}, env.__errors)
    end)

    it("switches owners and tabs", function()
        local env, ns = world()
        ns.Browser:Open()
        local f = env.EllesmereUIBagsAltsBrowser
        ns.Browser:Select("#warband")
        assert.are.equal(1, f.grid.used)
        assert.are.equal("190396,500", "190396," .. f.grid.buttons[1].__count)
        ns.Browser:Select("Player-1-Bob")
        assert.are.equal(1, f.grid.used)
        ns.Browser:SelectTab("bank")
        assert.are.equal(0, f.grid.used)
        assert.truthy(f.empty.text:find("banker", 1, true))
        ns.Browser:SelectTab("currency")
        assert.are.equal(0, f.currencies.used)
    end)

    it("groups by EUI categories when enabled", function()
        local env, ns = world()
        ns.db.settings.ui.useEUICategories = true
        ns.Browser:Open()
        local f = env.EllesmereUIBagsAltsBrowser
        local titles = {}
        for i = 1, f.grid.usedHeaders do titles[#titles + 1] = f.grid.headers[i].text end
        assert.are.same({ "Weapons / Trinkets", "Armor", "Trade Goods", "Miscellaneous" }, titles)
    end)

    it("searches all characters and loads missing item data event driven", function()
        local env, ns = world()
        env.__state.uncachedItems = { [190396] = true }
        ns.Browser:OpenSearch("ore")
        local f = env.EllesmereUIBagsAltsBrowser
        assert.are.equal(0, f.results.used)
        assert.truthy(f.empty.text:find("loading", 1, true))
        env.ProcessQueue()          -- ITEM_DATA_LOAD_RESULT arrives
        env.RunOnUpdates()          -- coalesced one-shot refresh
        assert.are.equal(1, f.results.used)
        assert.are.equal(190396, f.results.items[1].itemID)
        assert.truthy(f.results.items[1].detail.text:find("Warband", 1, true))
        assert.is_nil(f:GetScript("OnUpdate"))   -- one-shot removed itself

        ns.Browser:SetQuery("cloth")
        assert.are.equal(1, f.results.used)
        assert.are.equal("23", f.results.items[1].total.text)   -- 20 Alice + 3 Bob
        ns.Browser:SetQuery("q:epic")
        assert.are.equal(1, f.results.used)
        ns.Browser:SetQuery("id:6948")
        assert.are.equal(1, f.results.used)
        ns.Browser:SetQuery("nothing-like-this")
        assert.are.equal(0, f.results.used)
        assert.are.same({}, env.__errors)
    end)

    it("listens for item data only while shown", function()
        local _, ns = world()
        ns.Browser:Open()
        assert.is_true(ns.IsEventRegistered(ns.Browser, "ITEM_DATA_LOAD_RESULT"))
        ns.Browser:Close()
        assert.is_false(ns.IsEventRegistered(ns.Browser, "ITEM_DATA_LOAD_RESULT"))
    end)

    it("refreshes on data changes only once per burst and lazily while hidden", function()
        local env, ns = world()
        ns.Browser:Open()
        local renders = 0
        local orig = ns.Browser.Refresh
        ns.Browser.Refresh = function(self) renders = renders + 1; return orig(self) end
        for _ = 1, 10 do ns.Fire("CHAR_UPDATED", "Player-1-Alice", "bags") end
        env.RunOnUpdates()
        assert.are.equal(1, renders)
        ns.Browser:Close()
        ns.Fire("CHAR_UPDATED", "Player-1-Alice", "bags")
        env.RunOnUpdates()
        assert.are.equal(1, renders)
        ns.Browser:Open()
        assert.are.equal(2, renders)
        ns.Browser.Refresh = orig
    end)

    it("links items on shift-click and shows item tooltips", function()
        local env, ns = world()
        ns.Browser:Open()
        local f = env.EllesmereUIBagsAltsBrowser
        local b = f.grid.buttons[1]
        b:RunScript("OnEnter")
        assert.are.equal(b, env.NotGameTooltipEllesmereUIBagsAlts.owner)   -- private tooltip, not GameTooltip
        assert.is_nil(env.GameTooltip.owner)
        b:Click()
        assert.are.equal(0, #env.__clicks)            -- plain click does nothing
        env.__state.modifiers.shift = true
        b:Click()
        assert.are.equal(1, #env.__clicks)
    end)

    local function sideRow(f, owner)
        for i = 1, f.sideRows.used do
            local row = f.sideRows.items[i]
            if row.ownerKey == owner then return row end
        end
    end

    it("deletes another character from the sidebar's context menu after confirmation", function()
        local env, ns, rec = world()
        ns.Browser:Open()
        local f = env.EllesmereUIBagsAltsBrowser
        assert.is_nil(f.delete)                       -- the menu replaces the footer button
        sideRow(f, "Player-1-Bob"):Click("RightButton")
        local menu = env.EllesmereUIBagsAltsMenu
        assert.is_true(menu:IsShown())
        assert.truthy(menu.title.text:find("Bob", 1, true))
        assert.are.equal("Player-1-Alice", ns.Browser:GetState().owner)   -- right-click does not select
        -- a click outside closes the menu and deletes nothing
        menu.catcher:Click()
        assert.is_false(menu:IsShown())
        assert.are.equal(0, #rec.popups)

        sideRow(f, "Player-1-Bob"):Click("RightButton")
        local entry = menu.entries[1]
        assert.are.equal("Delete data", entry.label.text)
        entry:Click()
        assert.is_false(menu:IsShown())
        local popup = rec.popups[#rec.popups]
        assert.truthy(popup.message:find("Bob-Blackhand", 1, true))
        assert.truthy(popup.message:find("Last seen", 1, true))
        popup.onConfirm()
        assert.is_nil(ns.db.chars["Player-1-Bob"])
        env.RunOnUpdates()
        assert.is_nil(sideRow(f, "Player-1-Bob"))
        ns.Index:EnsureBuilt()
        assert.are.equal(20, ns.Index:GetTotal(2589))
        assert.are.same({}, env.__errors)
    end)

    it("offers the current character's entry greyed out, with the reason", function()
        local env, ns, rec = world()
        ns.Browser:Open()
        local f = env.EllesmereUIBagsAltsBrowser
        sideRow(f, "Player-1-Alice"):Click("RightButton")
        local entry = env.EllesmereUIBagsAltsMenu.entries[1]
        entry:Click()
        assert.are.equal(0, #rec.popups)
        assert.is_not_nil(ns.db.chars["Player-1-Alice"])
        entry:RunScript("OnEnter")
        local tooltip = env.NotGameTooltipEllesmereUIBagsAlts
        assert.truthy(tooltip.lines[1][1]:find("cannot be deleted", 1, true))
        -- even when asked directly, as /alts delete does
        ns.Browser:ConfirmDelete("Player-1-Alice")
        assert.are.equal(0, #rec.popups)
    end)

    it("has no menu for the aggregated views and the warband bank", function()
        local env, ns = world()
        ns.Browser:Open()
        local f = env.EllesmereUIBagsAltsBrowser
        sideRow(f, ns.Browser.ALL_OWNER):Click("RightButton")
        sideRow(f, ns.Browser.RealmOwner("Blackhand")):Click("RightButton")
        sideRow(f, ns.WARBAND_OWNER):Click("RightButton")
        assert.is_nil(env.EllesmereUIBagsAltsMenu)
        sideRow(f, ns.WARBAND_OWNER):RunScript("OnEnter")
        assert.is_nil(env.NotGameTooltipEllesmereUIBagsAlts and env.NotGameTooltipEllesmereUIBagsAlts.owner)
        -- characters explain the right-click
        sideRow(f, "Player-1-Bob"):RunScript("OnEnter")
        local tooltip = env.NotGameTooltipEllesmereUIBagsAlts
        assert.truthy(tooltip.lines[#tooltip.lines][1]:find("Right-click", 1, true))
    end)

    it("closes the menu with the browser", function()
        local env, ns = world()
        ns.Browser:Open()
        local f = env.EllesmereUIBagsAltsBrowser
        sideRow(f, "Player-1-Bob"):Click("RightButton")
        ns.Browser:Close()
        ns.Browser:Open()
        assert.is_false(env.EllesmereUIBagsAltsMenu:IsShown())
    end)

    it("tells records of the same name apart and deletes the one right-clicked", function()
        local env, ns, rec = world()
        -- a record of the same character under a name key
        ns.db.chars["Bob Smith-Blackhand"] = { name = "Bob", realm = "Blackhand", class = "WARRIOR",
                                               lastSeen = env.time() - 30 * 86400 }
        ns.Browser:Open()
        local f = env.EllesmereUIBagsAltsBrowser
        assert.truthy(sideRow(f, "Bob Smith-Blackhand").left.text:find("30 days ago", 1, true))
        assert.truthy(sideRow(f, "Player-1-Bob").left.text:find("ago)", 1, true)
            or sideRow(f, "Player-1-Bob").left.text:find("just now", 1, true))
        assert.falsy(sideRow(f, "Player-1-Alice").left.text:find("(", 1, true))

        -- the command does not guess which one is meant
        env.Slash("delete bob")
        assert.truthy(env.__chat[#env.__chat]:find("Several characters are named bob", 1, true))
        assert.are.equal(0, #rec.popups)

        sideRow(f, "Bob Smith-Blackhand"):Click("RightButton")
        env.EllesmereUIBagsAltsMenu.entries[1]:Click()
        assert.truthy(rec.popups[#rec.popups].message:find("30 days ago", 1, true))
        rec.popups[#rec.popups].onConfirm()
        assert.is_nil(ns.db.chars["Bob Smith-Blackhand"])
        assert.is_not_nil(ns.db.chars["Player-1-Bob"])
        env.RunOnUpdates()
        assert.falsy(sideRow(f, "Player-1-Bob").left.text:find("(", 1, true))
        assert.are.same({}, env.__errors)
    end)

    describe("currency tab", function()
        local CURRENCIES = {
            { name = "Dungeon and Raid", header = true },
            { id = 3008, name = "Valorstones", quantity = 1234, icon = 1 },
            { id = 2815, name = "Resonance Crystals", quantity = 900, icon = 2, transferable = true },
            { id = 3028, name = "Restored Coffer Key", quantity = 3, icon = 3, transferable = true },
            { id = 2032, name = "Trader's Tender", quantity = 750, icon = 4, accountWide = true },
            { id = 1792, name = "Honor", quantity = 15000, icon = 5 },
        }

        local function rendered(f)
            local out = {}
            for i = 1, f.grid.usedHeaders do out[#out + 1] = "#" .. f.grid.headers[i].text end
            for i = 1, f.currencies.used do out[#out + 1] = f.currencies.items[i].name.text end
            return out
        end

        it("groups currencies into character-bound, transferable and warband-wide", function()
            local s = wow.defaultState({ currencies = CURRENCIES })
            local env, ns = wow.boot(s)
            ns.Browser:Open()
            ns.Browser:SelectTab("currency")
            local f = env.EllesmereUIBagsAltsBrowser
            assert.are.same({ "#Character-bound", "#Transferable", "#Warband-wide (shared)",
                "Honor", "Valorstones", "Resonance Crystals", "Restored Coffer Key", "Trader's Tender" }, rendered(f))
            -- rows sit below their group header
            local y = {}
            for i = 1, f.currencies.used do y[f.currencies.items[i].name.text] = -f.currencies.items[i].points[1][3] end
            assert.is_true(y["Honor"] < y["Resonance Crystals"])
            assert.is_true(y["Restored Coffer Key"] < y["Trader's Tender"])
            assert.are.same({}, env.__errors)
        end)

        it("hides the warband-wide group when no such currency is stored", function()
            local list = {}
            for i = 1, 4 do list[i] = CURRENCIES[i] end
            local env, ns = wow.boot(wow.defaultState({ currencies = list }))
            ns.Browser:Open()
            ns.Browser:SelectTab("currency")
            local headers = {}
            local f = env.EllesmereUIBagsAltsBrowser
            for i = 1, f.grid.usedHeaders do headers[#headers + 1] = f.grid.headers[i].text end
            assert.are.same({ "Character-bound", "Transferable" }, headers)
        end)

        it("groups an offline character's currencies from the remembered kind", function()
            local env = wow.boot(wow.defaultState({ currencies = CURRENCIES }))
            -- Bob's client knows none of these currencies (no live info)
            local env2, ns2 = wow.relog(env, { name = "Bob" }, { currencies = {} })
            ns2.Browser:Open("Player-1-Alice")
            ns2.Browser:SelectTab("currency")
            local f = env2.EllesmereUIBagsAltsBrowser
            local headers = {}
            for i = 1, f.grid.usedHeaders do headers[#headers + 1] = f.grid.headers[i].text end
            assert.are.same({ "Character-bound", "Transferable", "Warband-wide (shared)" }, headers)
            assert.is_true(ns2.db.currencyMeta[2815].t)
            assert.is_true(ns2.db.currencyMeta[2032].w)
            assert.is_false(ns2.db.currencyMeta[3008].t)
        end)

        it("learns the kind of a currency first seen through CURRENCY_DISPLAY_UPDATE", function()
            local env, ns = wow.boot(wow.defaultState())
            env.__state.currencies = { { id = 3100, name = "New Crest", quantity = 10, transferable = true } }
            env.FireEvent("CURRENCY_DISPLAY_UPDATE", 3100, 10, 10)
            assert.are.same({ t = true, w = false }, ns.db.currencyMeta[3100])
            assert.are.equal(10, ns.GetPlayerChar().currency[3100])
        end)
    end)
end)

describe("Plain look (EUI Bags without EUI's Blizzard skin module)", function()
    it("builds the browser with its own flat look", function()
        local s = wow.defaultState()
        wow.putItem(s, 0, 1, 2589, 20)
        local env, ns = wow.boot(s, nil, { eui = { noSkin = true } })
        assert.is_nil(ns.W.GetSkin())
        ns.Browser:Open()
        local f = env.EllesmereUIBagsAltsBrowser
        assert.is_table(f.backdrop)                          -- flat backdrop instead of EUI's shell
        assert.are.equal(1, f.grid.used)
        assert.is_true(f.grid.buttons[1].euiSkinned)          -- slot look still from EUI Bags
        assert.are.same({}, env.__errors)
    end)
end)

describe("Search box", function()
    it("without EUI's skin module gets the bag header's look (fill + EUI border)", function()
        local env, ns = wow.boot(wow.defaultState(), nil, { eui = { noSkin = true } })
        ns.Browser:Open()
        local box = env.EllesmereUIBagsAltsBrowser.search
        assert.is_table(box.fill)
        assert.are.same({ 0.25, 0.25, 0.25, 1 }, env.__eui.borders[box])
    end)

    it("with the skin module is left to EUI's skin", function()
        local env, ns = wow.boot(wow.defaultState())
        ns.Browser:Open()
        local box = env.EllesmereUIBagsAltsBrowser.search
        assert.is_nil(box.fill)
        local skinned = false
        for _, s in ipairs(env.__eui.skins) do if s[1] == "EditBox" and s[2] == box then skinned = true end end
        assert.is_true(skinned)
    end)
end)
