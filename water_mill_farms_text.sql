-- Append to the existing description, retaining standard and resource-mod bonuses.
UPDATE LocalizedText
SET Text = Text || '[NEWLINE]Все фермы этого города получают дополнительно +1 [ICON_Food] пищи. Для строительства требуется река рядом с центром города.'
WHERE Tag = 'LOC_BUILDING_WATER_MILL_DESCRIPTION' AND Language = 'ru_RU'
  AND instr(Text, 'Все фермы этого города получают дополнительно') = 0;
UPDATE LocalizedText
SET Text = Text || '[NEWLINE]All Farms in this city receive an additional +1 [ICON_Food] Food. Requires a river adjacent to the City Center.'
WHERE Tag = 'LOC_BUILDING_WATER_MILL_DESCRIPTION' AND Language = 'en_US'
  AND instr(Text, 'All Farms in this city receive an additional') = 0;
