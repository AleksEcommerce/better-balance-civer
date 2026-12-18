-- Retain Druzhina combat abilities and resource requirements.
UPDATE Units SET Cost = 200, Maintenance = 3
WHERE UnitType = 'UNIT_RUSSIAN_DRUZHINA';
