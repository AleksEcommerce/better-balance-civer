UPDATE Units
SET Cost = 110,
    PopulationCost = 1,
    PrereqPopulation = 2
WHERE UnitType = 'UNIT_RB_PORTYZENEN';

-- The unit's population cost now applies in all cities through the standard training rules.
DELETE FROM TraitModifiers
WHERE TraitType = 'TRAIT_CIVILIZATION_UNIT_RB_PORTYZENEN'
  AND ModifierId = 'PORTYZENEN_LOSE_POPULATION_IN_FOUNDED_CITIES';

DELETE FROM UnitAbilityModifiers
WHERE UnitAbilityType = 'ABILITY_PORTYZENEN'
  AND ModifierId = 'PORTYZENEN_COMBAT_BONUS_FOREST_AND_BOLOTO';

DELETE FROM RequirementSetRequirements
WHERE RequirementSetId = 'PORTYZENEN_PLOT_IS_OWNER_OR_ADJACENT_REQUIREMENTS'
  AND RequirementId = 'UNIT_ADJACENT_TO_OWNER_TERRITORY_REQUIREMENT';
