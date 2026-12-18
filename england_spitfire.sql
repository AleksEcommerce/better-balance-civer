INSERT OR IGNORE INTO CivilizationTraits (CivilizationType, TraitType)
SELECT 'CIVILIZATION_ENGLAND', TraitType
FROM Units
WHERE UnitType = 'UNIT_JFD_SPITFIRE' AND TraitType IS NOT NULL
  AND EXISTS (SELECT 1 FROM Civilizations WHERE CivilizationType = 'CIVILIZATION_ENGLAND');
