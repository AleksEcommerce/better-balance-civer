-- Each row gives the opinion change in both directions. Zero is neutral.
CREATE TEMP TABLE BBC_LeaderDiplomacyPairs (
    FirstLeader TEXT NOT NULL,
    SecondLeader TEXT NOT NULL,
    FirstOpinion INTEGER NOT NULL,
    SecondOpinion INTEGER NOT NULL
);

INSERT INTO BBC_LeaderDiplomacyPairs VALUES
    ('LEADER_JOHNSON', 'LEADER_TRUMP', 4, 3),
    ('LEADER_JOHNSON', 'LEADER_MERKEL', 1, 1),
    ('LEADER_JOHNSON', 'LEADER_STR_UKRAINE_VOLODYMYR_ZELENSKYY', 2, 2),
    ('LEADER_TRUMP', 'LEADER_ABE', 3, 4),
    ('LEADER_TRUMP', 'LEADER_NETANYAHU', 4, 5),
    ('LEADER_TRUMP', 'LEADER_SALMAN', 3, 3),
    ('LEADER_TRUMP', 'LEADER_PENA_NIETO', -2, -1),
    ('LEADER_TRUMP', 'LEADER_XI', -4, -4),
    ('LEADER_TRUMP', 'LEADER_ROUHANI', -5, -4),
    ('LEADER_PUTIN', 'LEADER_RB_LUK', 4, 5),
    ('LEADER_PUTIN', 'LEADER_XI', 3, 2),
    ('LEADER_PUTIN', 'LEADER_STR_UKRAINE_VOLODYMYR_ZELENSKYY', -5, -5),
    ('LEADER_PUTIN', 'LEADER_ERDOGAN', 1, 1),
    ('LEADER_MERKEL', 'LEADER_STR_UKRAINE_VOLODYMYR_ZELENSKYY', 3, 4),
    ('LEADER_XI', 'LEADER_KIM', 2, 4),
    ('LEADER_XI', 'LEADER_MODI', -3, -3),
    ('LEADER_XI', 'LEADER_ABE', -3, -3),
    ('LEADER_MODI', 'LEADER_ABE', 3, 3),
    ('LEADER_ROUHANI', 'LEADER_NETANYAHU', -5, -5),
    ('LEADER_ROUHANI', 'LEADER_SALMAN', -4, -4),
    ('LEADER_MOON', 'LEADER_KIM', 1, 0),
    ('LEADER_MOON', 'LEADER_WIDODO', 2, 2),
    ('LEADER_MACRON', 'LEADER_MERKEL', 3, 3),
    ('LEADER_MACRON', 'LEADER_STR_UKRAINE_VOLODYMYR_ZELENSKYY', 2, 3),
    ('LEADER_MACRON', 'LEADER_JOHNSON', 1, 1);

-- Only create relationships for leaders present in the loaded ruleset.
CREATE TEMP TABLE BBC_LeaderOpinions AS
WITH Directions AS (
    SELECT FirstLeader AS Source, SecondLeader AS Target, FirstOpinion AS Amount FROM BBC_LeaderDiplomacyPairs
    UNION ALL
    SELECT SecondLeader, FirstLeader, SecondOpinion FROM BBC_LeaderDiplomacyPairs
)
SELECT Source AS SourceLeader, Target AS TargetLeader, Amount,
       'BBC_DIPLO_TRAIT_' || Source AS TraitId,
       'BBC_DIPLO_TARGET_' || Target AS TargetId,
       'BBC_DIPLO_OPINION_' || Source || '_TOWARD_' || Target AS ModifierId
FROM Directions
JOIN Leaders AS SourceDefinition ON SourceDefinition.LeaderType = Source
JOIN Leaders AS TargetDefinition ON TargetDefinition.LeaderType = Target
WHERE Amount <> 0;

INSERT INTO Types (Type, Kind)
SELECT DISTINCT TraitId, 'KIND_TRAIT' FROM BBC_LeaderOpinions;

INSERT INTO Traits (TraitType)
SELECT DISTINCT TraitId FROM BBC_LeaderOpinions;

INSERT INTO LeaderTraits (LeaderType, TraitType)
SELECT DISTINCT SourceLeader, TraitId FROM BBC_LeaderOpinions;

INSERT INTO Requirements (RequirementId, RequirementType)
SELECT DISTINCT TargetId, 'REQUIREMENT_PLAYER_LEADER_TYPE_MATCHES' FROM BBC_LeaderOpinions;

INSERT INTO RequirementArguments (RequirementId, Name, Value)
SELECT DISTINCT TargetId, 'LeaderType', TargetLeader FROM BBC_LeaderOpinions;

INSERT INTO RequirementSets (RequirementSetId, RequirementSetType)
SELECT DISTINCT TargetId, 'REQUIREMENTSET_TEST_ALL' FROM BBC_LeaderOpinions;

INSERT INTO RequirementSetRequirements (RequirementSetId, RequirementId)
SELECT DISTINCT TargetId, TargetId FROM BBC_LeaderOpinions
UNION
SELECT DISTINCT TargetId, 'REQUIRES_PLAYERS_HAVE_MET' FROM BBC_LeaderOpinions
UNION
SELECT DISTINCT TargetId, 'REQUIRES_MAJOR_CIV_OPPONENT' FROM BBC_LeaderOpinions;

INSERT INTO Modifiers (ModifierId, ModifierType, SubjectRequirementSetId)
SELECT ModifierId, 'MODIFIER_PLAYER_DIPLOMACY_SIMPLE_MODIFIER', TargetId FROM BBC_LeaderOpinions;

INSERT INTO ModifierArguments (ModifierId, Name, Value)
SELECT ModifierId, 'InitialValue', Amount FROM BBC_LeaderOpinions
UNION ALL
SELECT ModifierId, 'SimpleModifierDescription',
       CASE WHEN Amount > 0 THEN 'LOC_BBC_DIPLO_FRIENDLY_TIES' ELSE 'LOC_BBC_DIPLO_RIVALRY' END
FROM BBC_LeaderOpinions;

INSERT INTO TraitModifiers (TraitType, ModifierId)
SELECT TraitId, ModifierId FROM BBC_LeaderOpinions;

DROP TABLE BBC_LeaderOpinions;
DROP TABLE BBC_LeaderDiplomacyPairs;
