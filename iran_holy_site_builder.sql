-- Retire the old native grant so that only the gameplay script creates Builders.
DELETE FROM TraitModifiers WHERE ModifierId = 'BBC_IRAN_HOLY_SITE_BUILDER';
DELETE FROM ModifierArguments WHERE ModifierId = 'BBC_IRAN_HOLY_SITE_BUILDER';
DELETE FROM Modifiers WHERE ModifierId = 'BBC_IRAN_HOLY_SITE_BUILDER';
DELETE FROM RequirementSetRequirements WHERE RequirementSetId = 'BBC_IRAN_HOLY_SITE_REQUIREMENTS';
DELETE FROM RequirementSets WHERE RequirementSetId = 'BBC_IRAN_HOLY_SITE_REQUIREMENTS';
DELETE FROM RequirementArguments WHERE RequirementId = 'BBC_IRAN_CITY_HAS_HOLY_SITE';
DELETE FROM Requirements WHERE RequirementId = 'BBC_IRAN_CITY_HAS_HOLY_SITE';
