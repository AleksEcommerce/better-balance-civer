INSERT OR IGNORE INTO PlayerItems (Domain, CivilizationType, LeaderType, Type, Name, Description, Icon, SortIndex)
SELECT DISTINCT player.Domain, player.CivilizationType, player.LeaderType,
       haida.Type, haida.Name, haida.Description, haida.Icon, haida.SortIndex
FROM Players AS player
JOIN PlayerItems AS haida ON haida.Domain = player.Domain
WHERE player.CivilizationType = 'CIVILIZATION_ENGLAND'
  AND haida.CivilizationType = 'CIVILIZATION_CANADA'
  AND haida.Type = 'UNIT_CANADA_HMCS_HAIDA';
