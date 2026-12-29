-- Remove Pozhezhne Kriplennya from both Ukrainian and fallback names.
DELETE FROM NamedVolcanoCivilizations WHERE NamedVolcanoType = 'NAMED_VOLCANO_STR_UKRAINE_4';
DELETE FROM NamedVolcanoes WHERE NamedVolcanoType = 'NAMED_VOLCANO_STR_UKRAINE_4';
