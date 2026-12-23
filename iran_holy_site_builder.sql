-- Iran receives one Builder in each city once its Holy Site is complete.
-- Permanent per-city grant follows the native Intercontinental Builder pattern.
INSERT OR IGNORE INTO Requirements (RequirementId, RequirementType)
VALUES ('BBC_IRAN_CITY_HAS_HOLY_SITE', 'REQUIREMENT_CITY_HAS_DISTRICT');
INSERT OR IGNORE INTO RequirementArguments (RequirementId, Name, Value)
VALUES ('BBC_IRAN_CITY_HAS_HOLY_SITE', 'DistrictType', 'DISTRICT_HOLY_SITE');
INSERT OR IGNORE INTO RequirementSets (RequirementSetId, RequirementSetType)
VALUES ('BBC_IRAN_HOLY_SITE_REQUIREMENTS', 'REQUIREMENTSET_TEST_ALL');
INSERT OR IGNORE INTO RequirementSetRequirements (RequirementSetId, RequirementId)
VALUES ('BBC_IRAN_HOLY_SITE_REQUIREMENTS', 'BBC_IRAN_CITY_HAS_HOLY_SITE');
INSERT OR IGNORE INTO Modifiers (ModifierId, ModifierType, RunOnce, Permanent, SubjectRequirementSetId)
VALUES ('BBC_IRAN_HOLY_SITE_BUILDER', 'MODIFIER_PLAYER_CITIES_GRANT_UNIT_IN_CITY', 0, 1, 'BBC_IRAN_HOLY_SITE_REQUIREMENTS');
INSERT OR IGNORE INTO ModifierArguments (ModifierId, Name, Value) VALUES
('BBC_IRAN_HOLY_SITE_BUILDER', 'UnitType', 'UNIT_BUILDER'),
('BBC_IRAN_HOLY_SITE_BUILDER', 'Amount', 1);
INSERT OR IGNORE INTO TraitModifiers (TraitType, ModifierId)
SELECT TraitType, 'BBC_IRAN_HOLY_SITE_BUILDER' FROM Traits
WHERE TraitType = 'TRAIT_CIVILIZATION_IRAN';
