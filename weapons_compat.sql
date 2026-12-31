-- Gathering Storm. Apply after the final Earth 2020 and BBC resource overrides.
-- Do not create units, policies or ice movement if their provider is disabled.

-- Keep Medic -> Supply Convoy. The support helicopter already has its own
-- production cost, gold purchase and TECH_SYNTHETIC_MATERIALS prerequisite.
DELETE FROM UnitUpgrades
WHERE Unit='UNIT_SUPPLY_CONVOY' AND UpgradeUnit='UNIT_AIRB_HELI';

-- Icebreaker grants traversal via a class tag, not via UnitReplaces.
-- Inherit it only when the base submarine actually has that ability.
INSERT OR IGNORE INTO TypeTags (Type, Tag)
SELECT r.CivUniqueUnitType, t.Tag
FROM UnitReplaces r
JOIN Units u ON u.UnitType=r.CivUniqueUnitType
JOIN TypeTags t ON t.Type=r.ReplacesUnitType
JOIN TypeTags ice ON ice.Type='ABILITY_IGNORE_ICE_COST' AND ice.Tag=t.Tag
WHERE r.ReplacesUnitType='UNIT_NUCLEAR_SUBMARINE' AND t.Tag='CLASS_URAN_SUBMARINE';

-- Some mods remove a resource type but leave its old numeric amount.
-- Construction and upkeep are independent. Never infer a new resource.
UPDATE Units_XP2 SET ResourceMaintenanceAmount=0
WHERE ResourceMaintenanceType IS NULL AND ResourceMaintenanceAmount<>0;
UPDATE Units_XP2 SET ResourceCost=0
WHERE ResourceCost<>0 AND UnitType IN
    (SELECT UnitType FROM Units WHERE StrategicResource IS NULL);

-- Policy Pack: Environment snapshots eligible units before later changes.
-- Match its oil/coal rule against the final roster, including unique carriers.
-- Never delete the tag from the ability itself.
DELETE FROM TypeTags
WHERE Tag='CLASS_POWER_RESOURCE_JNR'
  AND EXISTS (SELECT 1 FROM TypeTags WHERE Type='ABILITY_JNR_HYDROGEN_RESOURCE_FREE'
              AND Tag='CLASS_POWER_RESOURCE_JNR')
  AND Type IN (SELECT UnitType FROM Units)
  AND NOT EXISTS (SELECT 1 FROM Units_XP2 x WHERE x.UnitType=TypeTags.Type
                  AND x.ResourceMaintenanceType IN ('RESOURCE_COAL','RESOURCE_OIL')
                  AND x.ResourceMaintenanceAmount>0);
INSERT OR IGNORE INTO TypeTags (Type, Tag)
SELECT x.UnitType, a.Tag
FROM Units_XP2 x JOIN TypeTags a ON a.Type='ABILITY_JNR_HYDROGEN_RESOURCE_FREE'
WHERE a.Tag='CLASS_POWER_RESOURCE_JNR'
  AND x.ResourceMaintenanceType IN ('RESOURCE_COAL','RESOURCE_OIL')
  AND x.ResourceMaintenanceAmount>0;

-- Flying Units defines fixed penalties for individual combat strengths.
-- Fill only missing replacements of covered units. Preserve every existing
-- SHU assignment, including exceptions for units of different strengths.
-- Use the same defensive requirements and preview as the original mod.
CREATE TEMP TABLE BBC_AirliftTargets (UnitType TEXT PRIMARY KEY, Penalty INTEGER);
INSERT INTO BBC_AirliftTargets (UnitType, Penalty)
SELECT u.UnitType, CAST((u.Combat+1)/2 AS INTEGER)
FROM Units u JOIN UnitReplaces r ON r.CivUniqueUnitType=u.UnitType
WHERE u.Combat>0 AND u.Domain='DOMAIN_LAND'
  AND EXISTS (SELECT 1 FROM Units WHERE UnitType='UNIT_AIRB_HELI')
  AND EXISTS (SELECT 1 FROM Modifiers WHERE ModifierId='SHU_ALL_UNITS_LESS_96_ON_AIRB_HELI'
              AND SubjectRequirementSetId='SHU_AIRB_HELI_IS_IN_CONVOY_REQUIREMENTS')
  AND EXISTS (SELECT 1 FROM TypeTags WHERE Type=r.ReplacesUnitType AND Tag GLOB 'CLASS_SHU_*_LESS')
  AND NOT EXISTS (SELECT 1 FROM TypeTags WHERE Type=u.UnitType AND Tag GLOB 'CLASS_SHU_*_LESS');

-- One ability per distinct penalty. The ability is active only while defending
-- a ranged attack in formation on the transport helicopter's tile.
INSERT OR IGNORE INTO Tags (Tag,Vocabulary)
SELECT DISTINCT 'CLASS_BBC_AIRLIFT_'||Penalty,'ABILITY_CLASS' FROM BBC_AirliftTargets;
INSERT OR IGNORE INTO Types (Type,Kind)
SELECT DISTINCT 'ABILITY_BBC_AIRLIFT_'||Penalty,'KIND_ABILITY' FROM BBC_AirliftTargets;
INSERT OR IGNORE INTO UnitAbilities (UnitAbilityType,Description)
SELECT DISTINCT 'ABILITY_BBC_AIRLIFT_'||Penalty,'LOC_LESS_COMBAT_ON_AIRB_HELI_DESC'
FROM BBC_AirliftTargets;
INSERT OR IGNORE INTO TypeTags (Type,Tag)
SELECT DISTINCT 'ABILITY_BBC_AIRLIFT_'||Penalty,'CLASS_BBC_AIRLIFT_'||Penalty FROM BBC_AirliftTargets;
INSERT OR IGNORE INTO TypeTags (Type,Tag)
SELECT UnitType,'CLASS_BBC_AIRLIFT_'||Penalty FROM BBC_AirliftTargets;
INSERT OR IGNORE INTO Modifiers (ModifierId,ModifierType,SubjectRequirementSetId)
SELECT DISTINCT 'BBC_AIRLIFT_'||Penalty,'MODIFIER_UNIT_ADJUST_COMBAT_STRENGTH',
       'SHU_AIRB_HELI_IS_IN_CONVOY_REQUIREMENTS' FROM BBC_AirliftTargets;
INSERT OR IGNORE INTO ModifierArguments (ModifierId,Name,Value)
SELECT DISTINCT 'BBC_AIRLIFT_'||Penalty,'Amount',-Penalty FROM BBC_AirliftTargets;
INSERT OR IGNORE INTO ModifierStrings (ModifierId,Context,Text)
SELECT DISTINCT 'BBC_AIRLIFT_'||Penalty,'Preview','LOC_LESS_COMBAT_ON_AIRB_HELI_STRING'
FROM BBC_AirliftTargets;
INSERT OR IGNORE INTO UnitAbilityModifiers (UnitAbilityType,ModifierId)
SELECT DISTINCT 'ABILITY_BBC_AIRLIFT_'||Penalty,'BBC_AIRLIFT_'||Penalty FROM BBC_AirliftTargets;
DROP TABLE temp.BBC_AirliftTargets;
