-- frame: EUI_MainBagFrame
-- delay: 1000
-- EllesmereUI's bag window at a merchant: our header button next to EUI's own
-- header icons, Sell Junk included.
local ns = EllesmereUIBagsAlts._ns
ns.db.settings.ui.headerButton = true
ns.SettingsChanged()
if EUI_Bags:IsShown() then ToggleAllBags() end
ToggleAllBags()
A_Admin.FireEvent("MERCHANT_SHOW")
EUI_Bags:ClearAllPoints()
EUI_Bags:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
