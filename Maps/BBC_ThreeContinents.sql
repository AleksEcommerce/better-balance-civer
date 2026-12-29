-- Register only in Gathering Storm, alongside the original map.
INSERT OR REPLACE INTO Maps (Domain, File, Name, Description, Image, SortIndex)
SELECT Domain, 'BBC_ThreeContinents.lua', 'LOC_BBC_THREE_NAME',
       'LOC_BBC_THREE_DESC', Image, SortIndex+1
FROM Maps WHERE Domain='Maps:Expansion2Maps' AND File='Continents_Islands.lua';

INSERT OR REPLACE INTO Parameters
(Key1, Key2, ParameterId, Name, Description, Domain, DefaultValue,
 ConfigurationGroup, ConfigurationId, GroupId, SortIndex)
SELECT Key1, 'BBC_ThreeContinents.lua', ParameterId, Name, Description, Domain,
       DefaultValue, ConfigurationGroup, ConfigurationId, GroupId, SortIndex
FROM Parameters WHERE Key1='Map' AND Key2='Continents_Islands.lua';

-- The fixed template has its own size domain. This leaves procedural maps alone.
INSERT OR REPLACE INTO Maps (Domain, File, Name, Description, Image, SortIndex)
SELECT Domain, 'BBC_Template1.lua', 'LOC_BBC_TEMPLATE1_NAME',
       'LOC_BBC_TEMPLATE1_DESC', Image, SortIndex+2
FROM Maps WHERE Domain='Maps:Expansion2Maps' AND File='Continents_Islands.lua';

INSERT OR REPLACE INTO MapSizes
(Domain, MapSizeType, Name, Description, MinPlayers, MaxPlayers, DefaultPlayers,
 MinCityStates, MaxCityStates, DefaultCityStates, SortIndex)
VALUES ('BBC_Template1.lua', 'MAPSIZE_ENORMOUS21', 'LOC_BBC_TEMPLATE1_SIZE',
        'LOC_BBC_TEMPLATE1_DESC', 2, 17, 17, 0, 24, 24, 10);

INSERT OR REPLACE INTO MapDomainOverrides (Map, ParameterId, Domain)
VALUES ('BBC_Template1.lua', 'MapSize', 'BBC_Template1.lua');
