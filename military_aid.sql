-- Per-unit corrections for different builder policies and spent charges.
WITH RECURSIVE n(i) AS (SELECT -16 UNION ALL SELECT i+1 FROM n WHERE i<16)
INSERT INTO Modifiers(ModifierId,ModifierType)
 SELECT 'BBC_AID_CHARGE_'||i,'MODIFIER_UNIT_ADJUST_BUILDER_CHARGES' FROM n WHERE i<>0;
INSERT INTO ModifierArguments(ModifierId,Name,Value)
 SELECT ModifierId,'Amount',substr(ModifierId,length('BBC_AID_CHARGE_')+1)
 FROM Modifiers WHERE ModifierId GLOB 'BBC_AID_CHARGE_*';

-- Scope the AI's opinion to the supplier. Lua skips duplicate leaders.
INSERT INTO Requirements(RequirementId,RequirementType)
 SELECT DISTINCT 'BBC_AID_IS_'||LeaderType,'REQUIREMENT_PLAYER_LEADER_TYPE_MATCHES'
 FROM CivilizationLeaders WHERE LeaderType NOT GLOB 'LEADER_MINOR*';
INSERT INTO RequirementArguments(RequirementId,Name,Value)
 SELECT RequirementId,'LeaderType',substr(RequirementId,length('BBC_AID_IS_')+1)
 FROM Requirements WHERE RequirementId GLOB 'BBC_AID_IS_*';
INSERT INTO RequirementSets(RequirementSetId,RequirementSetType)
 SELECT RequirementId,'REQUIREMENTSET_TEST_ALL' FROM Requirements WHERE RequirementId GLOB 'BBC_AID_IS_*';
INSERT INTO RequirementSetRequirements(RequirementSetId,RequirementId)
 SELECT RequirementId,RequirementId FROM Requirements WHERE RequirementId GLOB 'BBC_AID_IS_*';
INSERT INTO Modifiers(ModifierId,ModifierType,SubjectRequirementSetId)
 SELECT 'BBC_AID_'||sign||'_'||Value,'MODIFIER_PLAYER_DIPLOMACY_SIMPLE_MODIFIER',RequirementId
 FROM RequirementArguments CROSS JOIN (SELECT 'THANKS' AS sign UNION ALL SELECT 'OPPOSE')
 WHERE RequirementId GLOB 'BBC_AID_IS_*' AND Name='LeaderType';
INSERT INTO ModifierArguments(ModifierId,Name,Value)
 SELECT ModifierId,field,CASE field
    WHEN 'InitialValue' THEN CASE WHEN ModifierId GLOB 'BBC_AID_THANKS_*' THEN 3 ELSE -3 END
    WHEN 'ReductionTurns' THEN 10
    WHEN 'ReductionValue' THEN CASE WHEN ModifierId GLOB 'BBC_AID_THANKS_*' THEN 1 ELSE -1 END
    ELSE CASE WHEN ModifierId GLOB 'BBC_AID_THANKS_*' THEN 'LOC_BBC_AID_THANKS' ELSE 'LOC_BBC_AID_OPPOSE' END END
 FROM Modifiers CROSS JOIN (SELECT 'InitialValue' AS field UNION ALL SELECT 'ReductionTurns'
    UNION ALL SELECT 'ReductionValue' UNION ALL SELECT 'SimpleModifierDescription')
 WHERE SubjectRequirementSetId GLOB 'BBC_AID_IS_*';
INSERT INTO ModifierStrings(ModifierId,Context,Text)
 SELECT ModifierId,'Sample','LOC_TOOLTIP_SAMPLE_DIPLOMACY_ALL' FROM Modifiers
 WHERE SubjectRequirementSetId GLOB 'BBC_AID_IS_*';
