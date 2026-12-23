-- STRUDELER'S CIVILIZATIONS: UKRAINE, Workshop 2815366070.
-- Its two legacy aliases reference atlas names instead of icon names.
-- Reserve their targets before the source XML loads so its FK checks succeed.
-- The paired cleanup removes only these invalid aliases and unused placeholders.
INSERT OR IGNORE INTO Icons (Name) VALUES
('ICON_ATLAS_GOVERNOR_STR_UKRAINE_NESTOR_MAKHNO_LOCAL_SOVIETS_FILL'),
('ICON_ATLAS_GOVERNOR_STR_UKRAINE_NESTOR_MAKHNO_LOCAL_SOVIETS_SLOT');
