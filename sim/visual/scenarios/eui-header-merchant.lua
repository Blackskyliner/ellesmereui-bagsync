-- frame: EUI_MainBagFrame
-- delay: 1000
-- EllesmereUI's bag window at a merchant, as narrow as its grid goes (eight
-- columns): our header button in EUI's own icon row, Sell Junk included,
-- with the title and item count ending short of it.
local ns = EllesmereUIBagsAlts._ns
ns.db.settings.ui.headerButton = true
ns.SettingsChanged()
EllesmereUI._bagsDB.profile.bagColumns = 8
if EUI_Bags:IsShown() then ToggleAllBags() end
ToggleAllBags()
A_Admin.FireEvent("MERCHANT_SHOW")
EUI_Bags:RefreshInventory()
EUI_Bags:ClearAllPoints()
EUI_Bags:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
