--------------------------------------------------------------------------------
--  spec/helpers/fake_eui.lua
--  Minimal stand-in for the EllesmereUI surfaces the connector touches, with
--  the same names and signatures as the real code (checked by
--  scripts/check-api.py against the EllesmereUI source).
--------------------------------------------------------------------------------
local M = {}

function M.install(env, opts)
    opts = opts or {}
    local rec = { skins = {}, tooltips = {}, popups = {}, skinned = {}, borders = {} }
    local S = {}
    for _, prim in ipairs({ "Shell", "Panel", "Button", "WhiteButtonLabel", "EditBox", "ScrollBar", "CloseButton", "Tab" }) do
        S[prim] = function(frame) table.insert(rec.skins, { prim, frame }) end
    end
    S.GetAccentColor = function() return 1, 0.5, 0 end

    local EUI = {
        _skinRegistry = {},
        _ModuleNS = {},
        -- Without EUI's Blizzard skin module (opts.noSkin) the core only
        -- queues the registration and the callback never fires.
        RegisterSkin = function(name, fn)
            if opts.skinThrows then error("boom") end
            table.insert(rec.skins, { "register", name })
            if not opts.noSkin then fn(S) end
            return true
        end,
        GetFontPath = function(key) return "Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.ttf", key end,
        GetFontOutlineFlag = function() return "OUTLINE" end,
        GetAccentColor = function() return 0.1, 0.2, 0.3 end,
        L = function(s) return s end,
        PP = { mult = 0.7111 },
        PanelPP = { mult = 1, CreateBorder = function(frame, r, g, b, a)
            rec.borders[frame] = { r, g, b, a }
        end },
        ShowWidgetTooltip = function(owner, text) table.insert(rec.tooltips, { owner, text }) end,
        HideWidgetTooltip = function() rec.tooltipHidden = true end,
        -- EllesmereUI_ClientGate.lua / EllesmereUI_Lite.lua and EllesmereUI.lua:
        -- Forever groups characters by ruleset instead of realm.
        IS_FOREVER = env.__state.client == "forever",
    }
    function EUI.RealmGroupName()
        if not EUI.IS_FOREVER then return env.GetRealmName() end
        return env.__state.player.ruleset
    end
    -- EllesmereUI_UICore.lua: "First Last" on Forever, the name elsewhere.
    function EUI.WithSurname(name, surname)
        if not EUI.IS_FOREVER or type(surname) ~= "string" or surname == "" then return name end
        return name .. " " .. surname
    end
    function EUI:ShowConfirmPopup(o) table.insert(rec.popups, o) end
    EUI._ModuleNS["EllesmereUIBags"] = {
        SkinItemButton = function(btn, o) rec.skinned[btn] = o; return {} end,
        SetInsetBorderColor = function(btn, r, g, b, a) rec.borders[btn] = { r, g, b, a } end,
    }
    env.EllesmereUI = EUI

    -- EUI_Bags: global frame; the header exists after EUI's StartAddon.
    local bags = env.CreateFrame("Frame", "EUI_MainBagFrame", env.UIParent)
    bags:Hide()
    env.EUI_Bags = bags
    function M.createHeader()
        local header = env.CreateFrame("Frame", nil, bags)
        header.title = header:CreateFontString(nil, "OVERLAY")
        header.itemCount = header:CreateFontString(nil, "OVERLAY")
        bags.Header = header
        bags._searchBox = env.CreateFrame("EditBox", "EUI_BagSearchBox", header)
        if opts.headerIcons then
            -- EUI_Bags_Select.lua: the icons right to left from the search box,
            -- the optional ones joining through module functions (Protected
            -- Items, off here), Sell Junk left of the junk coin while a
            -- merchant is open; the leftmost shown one goes to _hdrEdge.
            local bagsNS = EUI._ModuleNS["EllesmereUIBags"]
            bagsNS.SyncProtectIcon = function() return nil end
            bags._junkBtn = env.CreateFrame("Button", nil, header)
            bags._sellJunkBtn = env.CreateFrame("Button", nil, header)
            bags._sellJunkBtn:Hide()
            function bags:SyncHeaderIcons()
                local prev, gap = self._searchBox, 13
                -- rec.chain breaks the chain as a changed EllesmereUI might:
                -- "skips" the module call, "ignores" its result.
                local protect = rec.chain ~= "skips" and bagsNS.SyncProtectIcon and bagsNS.SyncProtectIcon(prev, gap)
                if protect and rec.chain ~= "ignores" then prev, gap = protect, 6 end
                self._junkBtn:ClearAllPoints()
                self._junkBtn:SetPoint("RIGHT", prev, "LEFT", -gap, 0)
                self._sellJunkBtn:ClearAllPoints()
                self._sellJunkBtn:SetPoint("RIGHT", self._junkBtn, "LEFT", -6, 0)
                self._sellJunkBtn:SetShown(rec.merchant == true)
                self._hdrEdge = self._sellJunkBtn:IsShown() and self._sellJunkBtn or self._junkBtn
            end
            bags:SyncHeaderIcons()
        end
        return header
    end
    if not opts.lateHeader then M.createHeader() end

    env.EUI_CategoryManager = {
        GetCategories = function() return {
            { name = "Weapons / Trinkets" }, { name = "Armor" }, { name = "Trade Goods" }, { name = "Miscellaneous" },
        } end,
        ClassifyItem = function(_, link, itemID)
            if opts.classifyThrows then error("classify failed") end
            if not link then return nil end
            if itemID == 19019 then return 1 end
            if itemID == 230000 then return 2 end
            if itemID == 2589 or itemID == 2592 or itemID == 190396 then return 3 end
            return 4
        end,
    }
    return rec
end

return M
