-------------------------------------------------------------------------------
--  EUIBagsExt.lua  -- extension layer between third-party addons and
--  EllesmereUI Bags.
--
--  Copyright (c) 2026 Blackskyliner. SPDX-License-Identifier: MIT
--
--  One stable, versioned surface for everything a companion addon wants from
--  EUI Bags, so companions never reach into EUI internals themselves:
--      * looks: skin registration, font, accent color, item-slot skin, border,
--        pixel size, close glyph
--      * house UI: widget tooltip, confirm popup, localization
--      * data: category classification of any item link
--      * integration: buttons in the EUI bag header, bag window shown hook
--
--  EllesmereUI Bags (and with it the EllesmereUI core) is a dependency of
--  the companion. Every call still feature-detects the EUI function it uses
--  and degrades quietly when one is missing or changed (an EUI update renames
--  an internal): a companion built on this layer never throws because of EUI.
--  The skin callback only fires when EUI's Blizzard skin module is enabled;
--  callers keep their own plain look for the other case.
--
--  Upstream path: EllesmereUIBags can ship the native half (see
--  ../../../upstream/EllesmereUIBags_ExtAPI.lua). When EUI_Bags exposes
--  RegisterHeaderButton / SkinItemButton natively, this layer delegates to them
--  and the shim code below goes dormant.
--
--  Embedding: copy this file; the highest MINOR loaded wins (LibStub-style
--  guard without the LibStub dependency). ASCII only, Lua 5.1.
-------------------------------------------------------------------------------
local MAJOR, MINOR = "EllesmereUIBagsExt", 3

local lib = _G[MAJOR]
if lib and (lib.minor or 0) >= MINOR then return end
lib = lib or {}
lib.minor = MINOR
_G[MAJOR] = lib

local pcall, type, pairs, ipairs, sort = pcall, type, pairs, ipairs, table.sort

local EUI_ACCENT_DEFAULT = { 0.047, 0.824, 0.624 }   -- EUI green (0cd29f)

-------------------------------------------------------------------------------
--  Detection
-------------------------------------------------------------------------------
local function EUI()
    local e = _G.EllesmereUI
    if type(e) ~= "table" or _G.EUI_CLIENT_BLOCKED then return nil end
    return e
end

function lib:IsEUILoaded()
    return EUI() ~= nil
end

function lib:IsBagsLoaded()
    return EUI() ~= nil and type(_G.EUI_Bags) == "table"
end

-- The Bags module's private namespace, published by EUI for its LOD options.
local function BagsNS()
    local e = EUI()
    local registry = e and e._ModuleNS
    local mns = type(registry) == "table" and registry["EllesmereUIBags"]
    return type(mns) == "table" and mns or nil
end

-------------------------------------------------------------------------------
--  Looks
-------------------------------------------------------------------------------
-- Official EUI API (SKINNING_API.md, apiVersion 1). Returns true if accepted.
function lib:RegisterSkin(name, applyFn)
    local e = EUI()
    if e and type(e.RegisterSkin) == "function" then
        local ok, res = pcall(e.RegisterSkin, name, applyFn)
        return ok and res == true
    end
    return false
end

function lib:GetFont(addonKey)
    local e = EUI()
    if e and type(e.GetFontPath) == "function" then
        local ok, path = pcall(e.GetFontPath, addonKey or "bags")
        if ok and type(path) == "string" then
            local flag = ""
            if type(e.GetFontOutlineFlag) == "function" then
                local ok2, f = pcall(e.GetFontOutlineFlag, addonKey or "bags")
                if ok2 and type(f) == "string" then flag = f end
            end
            return path, flag
        end
    end
    return STANDARD_TEXT_FONT, ""
end

function lib:GetAccentColor()
    local e = EUI()
    if e and type(e.GetAccentColor) == "function" then
        local ok, r, g, b = pcall(e.GetAccentColor)
        if ok and type(r) == "number" then return r, g, b end
    end
    return EUI_ACCENT_DEFAULT[1], EUI_ACCENT_DEFAULT[2], EUI_ACCENT_DEFAULT[3]
end

-- Applies EUI's bag slot look to an item button the caller owns.
-- Returns true when EUI styled it (then use lib:SetItemBorderColor for quality).
function lib:SkinItemButton(btn)
    local bags = _G.EUI_Bags
    if type(bags) == "table" and type(bags.SkinItemButton) == "function" then
        local ok = pcall(bags.SkinItemButton, bags, btn)
        if ok then return true end
    end
    local mns = BagsNS()
    if mns and type(mns.SkinItemButton) == "function" then
        local ok = pcall(mns.SkinItemButton, btn, { anchorIcon = true, flatHighlight = true })
        if ok then return true end
    end
    return false
end

-- One physical pixel in UI units (EllesmereUI.PP.mult), as EUI Bags sizes its
-- header separator. 1 without EUI.
function lib:GetPixelSize()
    local e = EUI()
    local pp = e and e.PP
    local mult = type(pp) == "table" and pp.mult
    return type(mult) == "number" and mult > 0 and mult or 1
end

-- EUI's close glyph, as EUI Bags' own close buttons use it.
lib.CLOSE_ICON = "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-close.png"

-- EUI's pixel-perfect 1 px border (EllesmereUI.PanelPP), as the bag header's
-- search box uses. -> true when drawn.
function lib:CreateBorder(frame, r, g, b, a)
    local e = EUI()
    local pp = e and e.PanelPP
    if type(pp) == "table" and type(pp.CreateBorder) == "function" then
        return pcall(pp.CreateBorder, frame, r, g, b, a or 1, 1, "OVERLAY", 7) == true
    end
    return false
end

-- Border color for a button styled by lib:SkinItemButton (quality color etc.).
function lib:SetItemBorderColor(btn, r, g, b, a)
    local bags = _G.EUI_Bags
    if type(bags) == "table" and type(bags.SetItemBorderColor) == "function" then
        if pcall(bags.SetItemBorderColor, bags, btn, r, g, b, a or 1) then return true end
    end
    local mns = BagsNS()
    if mns and type(mns.SetInsetBorderColor) == "function" then
        pcall(mns.SetInsetBorderColor, btn, r, g, b, a or 1)
        return true
    end
    return false
end

-------------------------------------------------------------------------------
--  House UI
-------------------------------------------------------------------------------
function lib:L(s)
    local e = EUI()
    if e and type(e.L) == "function" then
        local ok, t = pcall(e.L, s)
        if ok and type(t) == "string" then return t end
    end
    return s
end

-- EUI's own widget tooltip (never Blizzard's shared GameTooltip).
function lib:ShowTooltip(owner, text)
    local e = EUI()
    if e and type(e.ShowWidgetTooltip) == "function" then
        pcall(e.ShowWidgetTooltip, owner, text)
    end
end

function lib:HideTooltip()
    local e = EUI()
    if e and type(e.HideWidgetTooltip) == "function" then
        pcall(e.HideWidgetTooltip)
    end
end

-- EUI's confirm popup (never StaticPopup: its dialogs are shared with
-- Blizzard code and are a classic taint path).
-- opts = { title, message, confirmText, cancelText, onConfirm, onCancel }
-- -> true when the popup was shown
function lib:Confirm(opts)
    local e = EUI()
    if e and type(e.ShowConfirmPopup) == "function" then
        return pcall(e.ShowConfirmPopup, e, opts) == true
    end
    return false
end

-------------------------------------------------------------------------------
--  Categories
-------------------------------------------------------------------------------
local function CategoryManager()
    local cm = _G.EUI_CategoryManager
    if type(cm) == "table" and type(cm.ClassifyItem) == "function" then return cm end
    return nil
end

-- -> catIndex, catName, groupName  (nil when EUI categories are unavailable)
function lib:ClassifyItem(itemLink, itemID)
    local cm = CategoryManager()
    if not cm then return nil end
    local ok, idx = pcall(cm.ClassifyItem, cm, itemLink, itemID, nil, nil)
    if not ok or type(idx) ~= "number" then return nil end
    local name, group
    if type(cm.GetCategories) == "function" then
        local ok2, cats = pcall(cm.GetCategories, cm)
        local cat = ok2 and type(cats) == "table" and cats[idx]
        if type(cat) == "table" then
            name = cat.name or cat._defaultName
            group = cat.groupName
        end
    end
    return idx, name, group
end

-------------------------------------------------------------------------------
--  Bag header buttons
--  opts = { icon = texture, tooltip = string, onClick = fn(button, mouse), order = n }
-------------------------------------------------------------------------------
local headerButtons = {}      -- key -> button (ours)
local headerOpts = {}         -- key -> opts
local ownButtons = {}         -- button -> true
local showHooked = false
-- Our place in EllesmereUI's header icon chain: nil until joined, then
-- "joined" until a pass shows EllesmereUI continuing from our buttons
-- ("verified") or not ("broken", until the next reload).
local chainState
local passCalled, passLeftmost   -- what our link saw in the running pass
local BUTTON_SIZE, BUTTON_GAP = 22, 6

-- The shown buttons in their order, left to right.
local function ShownHeaderButtons()
    local keys = {}
    for key, btn in pairs(headerButtons) do
        if btn:IsShown() then keys[#keys + 1] = key end
    end
    sort(keys, function(a, b)
        local oa, ob = headerOpts[a].order or 100, headerOpts[b].order or 100
        if oa ~= ob then return oa < ob end
        return a < b
    end)
    for i, key in ipairs(keys) do keys[i] = headerButtons[key] end
    return keys
end

-- Places the shown buttons right to left, the first left of prev, and
-- returns the leftmost (nil when none is shown).
local function ChainHeaderButtons(prev, gap)
    local btns = ShownHeaderButtons()
    for i = #btns, 1, -1 do
        btns[i]:ClearAllPoints()
        btns[i]:SetPoint("RIGHT", prev, "LEFT", -gap, 0)
        prev, gap = btns[i], BUTTON_GAP
    end
    return btns[1]
end

-- Whether EllesmereUI continued its chain from lead: a frame of the header
-- (an icon, or the search box on the WoW Forever look) hangs from it, or it
-- ended the chain as the leftmost icon.
local function ChainContinuesFrom(header, lead)
    if _G.EUI_Bags._hdrEdge == lead then return true end
    for _, child in ipairs({ header:GetChildren() }) do
        if not ownButtons[child] and child:IsShown() then
            for i = 1, child:GetNumPoints() do
                if select(2, child:GetPoint(i)) == lead then return true end
            end
        end
    end
    return false
end

local LayoutAfterCount

-- Run after each EUI_Bags:SyncHeaderIcons until settled: a pass with one of
-- our buttons shown tells whether the chain still works as the API check
-- found it. If not, our link goes and the buttons go back after the item
-- count for the rest of the session.
local function CheckChain(header, bagsNS, link, syncProtect)
    local called, lead = passCalled, passLeftmost
    passCalled, passLeftmost = false, nil
    if chainState ~= "joined" then return end
    if called and not lead then return end   -- none shown: nothing to tell
    if called and ChainContinuesFrom(header, lead) then
        chainState = "verified"
        return
    end
    chainState = "broken"
    if bagsNS.SyncProtectIcon == link then bagsNS.SyncProtectIcon = syncProtect end
    LayoutAfterCount(header)
    _G.EUI_Bags:SyncHeaderIcons()   -- EllesmereUI's own icons without ours
end

-- Our buttons become links of EllesmereUI's header icon chain, so EllesmereUI
-- counts them as its own: the title and item count end short of them, and on
-- the WoW Forever look the search box does. EUI_Bags:SyncHeaderIcons lays the
-- chain right to left and lets its optional icons join through module
-- functions, each placing its icon left of prev and returning it as the next
-- prev; ours follow the Protected Items icon through the same call. The one
-- write to EllesmereUI is that function of its Bags module namespace
-- (scripts/check-api.py checks the call it relies on, CheckChain the running
-- EllesmereUI).
local function JoinHeaderIcons(header)
    if chainState then return chainState ~= "broken" end
    local bags, bagsNS = _G.EUI_Bags, BagsNS()
    local syncProtect = bagsNS and bagsNS.SyncProtectIcon
    if type(syncProtect) ~= "function" or type(bags.SyncHeaderIcons) ~= "function" then
        chainState = "broken"
        return false
    end
    local function link(prev, gap)
        local protect = syncProtect(prev, gap)
        if protect then prev, gap = protect, BUTTON_GAP end
        passCalled, passLeftmost = true, ChainHeaderButtons(prev, gap)
        return passLeftmost or protect
    end
    bagsNS.SyncProtectIcon = link
    chainState = "joined"
    hooksecurefunc(bags, "SyncHeaderIcons", function() CheckChain(header, bagsNS, link, syncProtect) end)
    return true
end

-- Without the chain: right of the item count.
function LayoutAfterCount(header)
    local btns = ShownHeaderButtons()
    local anchor = header.itemCount or header.title
    for i, btn in ipairs(btns) do
        btn:ClearAllPoints()
        if i > 1 then
            btn:SetPoint("LEFT", btns[i - 1], "RIGHT", BUTTON_GAP, 0)
        elseif anchor then
            btn:SetPoint("LEFT", anchor, "RIGHT", BUTTON_GAP + 2, 0)
        else
            btn:SetPoint("LEFT", header, "LEFT", 8, 0)
        end
    end
end

local function LayoutHeaderButtons(header)
    if JoinHeaderIcons(header) then
        _G.EUI_Bags:SyncHeaderIcons()
    else
        LayoutAfterCount(header)
    end
end

-- A round medallion like EllesmereUI's own header icons (the Protected Items
-- lock, the junk coin): the icon cut round on a dark disc inside the bag
-- slots' gold rim (bag-border), 24 px on a 22 px button. The rim's ring sits
-- 1 px up and left of its art's centre (a drop shadow fills the bottom
-- right), so the disc and the icon are centred on the ring.
local ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local function CreateHeaderButton(header, key, opts)
    local btn = CreateFrame("Button", nil, header)
    btn:SetSize(opts.size or BUTTON_SIZE, opts.size or BUTTON_SIZE)
    btn:SetFrameLevel(header:GetFrameLevel() + 5)
    btn:SetAlpha(0.9)
    local disc = btn:CreateTexture(nil, "BACKGROUND")
    disc:SetColorTexture(0.26, 0.23, 0.2)
    disc:SetSize(18, 18)
    disc:SetPoint("CENTER", -1, 1)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(opts.icon or "Interface\\Icons\\INV_Misc_Bag_10")
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)   -- without the icon art's own frame
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", -1, 1)
    local mask = btn:CreateMaskTexture()
    mask:SetTexture(ROUND_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    disc:AddMaskTexture(mask)
    icon:AddMaskTexture(mask)
    local rim = btn:CreateTexture(nil, "OVERLAY")
    rim:SetAtlas("bag-border")
    rim:SetSize(24, 24)
    rim:SetPoint("CENTER")
    btn.icon, btn.rim = icon, rim
    btn:SetScript("OnEnter", function(self)
        self:SetAlpha(1)
        if opts.tooltip then lib:ShowTooltip(self, opts.tooltip) end
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetAlpha(0.9)
        lib:HideTooltip()
    end)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetScript("OnClick", function(self, mouse)
        if opts.onClick then opts.onClick(self, mouse) end
    end)
    headerButtons[key] = btn
    ownButtons[btn] = true
    return btn
end

local function AttachPending()
    local bags = _G.EUI_Bags
    local header = type(bags) == "table" and bags.Header
    if type(header) ~= "table" or not header.GetObjectType then return false end
    for key, opts in pairs(headerOpts) do
        if not headerButtons[key] then CreateHeaderButton(header, key, opts) end
    end
    LayoutHeaderButtons(header)
    return true
end

-- Returns true when the button is (or will be, once the bag header exists) placed.
function lib:RegisterHeaderButton(key, opts)
    if type(key) ~= "string" or type(opts) ~= "table" then return false end
    local bags = _G.EUI_Bags
    if not self:IsBagsLoaded() then return false end
    -- Native upstream API present: delegate entirely.
    if type(bags.RegisterHeaderButton) == "function" then
        local ok, res = pcall(bags.RegisterHeaderButton, bags, key, opts)
        return ok and res ~= false
    end
    headerOpts[key] = opts
    if headerButtons[key] then headerButtons[key]:Show() end
    if not AttachPending() and not showHooked and bags.HookScript then
        showHooked = true
        bags:HookScript("OnShow", function()
            if next(headerOpts) then AttachPending() end
        end)
    end
    return true
end

function lib:SetHeaderButtonShown(key, shown)
    local bags = _G.EUI_Bags
    if type(bags) == "table" and type(bags.SetHeaderButtonShown) == "function" then
        pcall(bags.SetHeaderButtonShown, bags, key, shown)
        return
    end
    local btn = headerButtons[key]
    if not btn then return end
    btn:SetShown(shown and true or false)
    local header = btn:GetParent()
    if header then LayoutHeaderButtons(header) end
end

-- The shim's button for key (nil when EUI's native API owns the buttons).
function lib:GetHeaderButton(key)
    return headerButtons[key]
end

-- Native EUI extension API version (0 = not available, shim in use).
function lib:GetNativeAPIVersion()
    local bags = _G.EUI_Bags
    return type(bags) == "table" and tonumber(bags.extAPIVersion) or 0
end

-------------------------------------------------------------------------------
--  Search
-------------------------------------------------------------------------------
-- Runs fn each time EUI's bag window is shown (HookScript on an addon frame:
-- taints nothing of Blizzard's). -> true when hooked.
function lib:HookBagsShown(fn)
    local bags = _G.EUI_Bags
    if not self:IsBagsLoaded() or type(bags.HookScript) ~= "function" then return false end
    bags:HookScript("OnShow", fn)
    return true
end

function lib:GetBagSearchText()
    local bags = _G.EUI_Bags
    local box = type(bags) == "table" and bags._searchBox
    if type(box) == "table" and box.GetText then
        local ok, text = pcall(box.GetText, box)
        if ok and type(text) == "string" then return text end
    end
    return ""
end
