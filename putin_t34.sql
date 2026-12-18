INSERT OR IGNORE INTO LeaderTraits (LeaderType, TraitType)
SELECT 'LEADER_PUTIN', TraitType
FROM Units
WHERE UnitType = 'UNIT_JFD_T34' AND TraitType IS NOT NULL
  AND EXISTS (SELECT 1 FROM Leaders WHERE LeaderType = 'LEADER_PUTIN');

-- Russia's S&T T-34 is a civilization-wide unlock. Move it to the other
-- registered Russian leaders so Putin uses only JFD's T-34, including upgrades.
-- Keep the original unlock if JFD's tank is not installed/available to Putin.
INSERT OR IGNORE INTO LeaderTraits (LeaderType, TraitType)
SELECT cl.LeaderType, 'TRAIT_CIVILIZATION_UNIT_RUSSIAN_T34'
FROM CivilizationLeaders AS cl
WHERE cl.CivilizationType = 'CIVILIZATION_RUSSIA'
  AND cl.LeaderType <> 'LEADER_PUTIN'
  AND EXISTS (SELECT 1 FROM Traits WHERE TraitType = 'TRAIT_CIVILIZATION_UNIT_RUSSIAN_T34')
  AND EXISTS (SELECT 1 FROM LeaderTraits WHERE LeaderType = 'LEADER_PUTIN' AND TraitType = 'TRAIT_LEADER_UNIT_JFD_T34');

DELETE FROM CivilizationTraits
WHERE CivilizationType = 'CIVILIZATION_RUSSIA'
  AND TraitType = 'TRAIT_CIVILIZATION_UNIT_RUSSIAN_T34'
  AND EXISTS (SELECT 1 FROM LeaderTraits WHERE LeaderType = 'LEADER_PUTIN' AND TraitType = 'TRAIT_LEADER_UNIT_JFD_T34');

DELETE FROM LeaderTraits
WHERE LeaderType = 'LEADER_PUTIN'
  AND TraitType = 'TRAIT_CIVILIZATION_UNIT_RUSSIAN_T34'
  AND EXISTS (SELECT 1 FROM LeaderTraits WHERE LeaderType = 'LEADER_PUTIN' AND TraitType = 'TRAIT_LEADER_UNIT_JFD_T34');
