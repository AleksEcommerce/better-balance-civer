INSERT OR IGNORE INTO PlayerItems (Domain, CivilizationType, LeaderType, Type, Name, Description, Icon, SortIndex)
SELECT DISTINCT player.Domain, player.CivilizationType, player.LeaderType,
       red_army.Type, red_army.Name, red_army.Description, red_army.Icon, red_army.SortIndex
FROM Players AS player
JOIN PlayerItems AS red_army ON red_army.Domain = player.Domain
WHERE player.LeaderType = 'LEADER_PUTIN'
  AND red_army.LeaderType = 'LEADER_JFD_STALIN'
  AND red_army.Type = 'UNIT_JFD_RED_ARMY';
