-- Keep the standard river requirement and add food to farms owned by this city.
UPDATE Buildings SET RequiresAdjacentRiver = 1 WHERE BuildingType = 'BUILDING_WATER_MILL';
INSERT OR IGNORE INTO Requirements (RequirementId, RequirementType)
VALUES ('BBC_WATER_MILL_PLOT_HAS_FARM', 'REQUIREMENT_PLOT_IMPROVEMENT_TYPE_MATCHES');
INSERT OR IGNORE INTO RequirementArguments (RequirementId, Name, Value)
VALUES ('BBC_WATER_MILL_PLOT_HAS_FARM', 'ImprovementType', 'IMPROVEMENT_FARM');
INSERT OR IGNORE INTO RequirementSets (RequirementSetId, RequirementSetType)
VALUES ('BBC_WATER_MILL_FARM_REQUIREMENTS', 'REQUIREMENTSET_TEST_ALL');
INSERT OR IGNORE INTO RequirementSetRequirements (RequirementSetId, RequirementId)
VALUES ('BBC_WATER_MILL_FARM_REQUIREMENTS', 'BBC_WATER_MILL_PLOT_HAS_FARM');
INSERT OR IGNORE INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId)
VALUES ('BBC_WATER_MILL_FARM_FOOD', 'MODIFIER_CITY_PLOT_YIELDS_ADJUST_PLOT_YIELD', 'BBC_WATER_MILL_FARM_REQUIREMENTS');
INSERT OR IGNORE INTO ModifierArguments (ModifierId, Name, Value) VALUES
('BBC_WATER_MILL_FARM_FOOD', 'YieldType', 'YIELD_FOOD'),
('BBC_WATER_MILL_FARM_FOOD', 'Amount', 1);
INSERT OR IGNORE INTO BuildingModifiers (BuildingType, ModifierId)
VALUES ('BUILDING_WATER_MILL', 'BBC_WATER_MILL_FARM_FOOD');
