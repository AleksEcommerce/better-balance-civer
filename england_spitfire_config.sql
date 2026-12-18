INSERT OR IGNORE INTO PlayerItems (Domain, CivilizationType, LeaderType, Type, Name, Description, Icon, SortIndex)
SELECT DISTINCT player.Domain, player.CivilizationType, player.LeaderType,
       spitfire.Type, spitfire.Name, spitfire.Description, spitfire.Icon, spitfire.SortIndex
FROM Players AS player
JOIN PlayerItems AS spitfire ON spitfire.Domain = player.Domain
WHERE player.CivilizationType = 'CIVILIZATION_ENGLAND'
  AND spitfire.LeaderType = 'LEADER_JFD_CHURCHILL'
  AND spitfire.Type = 'UNIT_JFD_SPITFIRE';
