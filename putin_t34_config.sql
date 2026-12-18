INSERT OR IGNORE INTO PlayerItems (Domain, CivilizationType, LeaderType, Type, Name, Description, Icon, SortIndex)
SELECT DISTINCT player.Domain, player.CivilizationType, player.LeaderType,
       tank.Type, tank.Name, tank.Description, tank.Icon, tank.SortIndex
FROM Players AS player
JOIN PlayerItems AS tank ON tank.Domain = player.Domain
WHERE player.LeaderType = 'LEADER_PUTIN'
  AND tank.LeaderType = 'LEADER_JFD_STALIN'
  AND tank.Type = 'UNIT_JFD_T34';
