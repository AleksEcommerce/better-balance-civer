INSERT OR REPLACE INTO Maps (Domain, File, Name, Description, Image, SortIndex)
SELECT Domain, 'BBC_Template3.lua', 'LOC_BBC_TEMPLATE3_NAME',
       'LOC_BBC_TEMPLATE3_DESC', Image, SortIndex+4
FROM Maps WHERE Domain='Maps:Expansion2Maps' AND File='Continents_Islands.lua';

INSERT OR REPLACE INTO MapSizes
(Domain, MapSizeType, Name, Description, MinPlayers, MaxPlayers, DefaultPlayers,
 MinCityStates, MaxCityStates, DefaultCityStates, SortIndex)
VALUES ('BBC_Template3.lua', 'MAPSIZE_ENORMOUS21', 'LOC_BBC_TEMPLATE3_SIZE',
        'LOC_BBC_TEMPLATE3_DESC', 17, 17, 17, 24, 24, 24, 10);

-- This table has no unique key. Reapplying configuration must not duplicate it.
DELETE FROM MapDomainOverrides
WHERE Map='BBC_Template3.lua' AND ParameterId='MapSize' AND PlayerId IS NULL;

INSERT INTO MapDomainOverrides (Map, ParameterId, Domain)
VALUES ('BBC_Template3.lua', 'MapSize', 'BBC_Template3.lua');

DELETE FROM Parameters WHERE Key1='Map' AND Key2='BBC_Template3.lua' AND ParameterId='BBC_TestVision';
INSERT INTO Parameters (Key1,Key2,ParameterId,Name,Description,Domain,DefaultValue,ConfigurationGroup,ConfigurationId,GroupId,SortIndex)
VALUES ('Map','BBC_Template3.lua','BBC_TestVision','LOC_BBC_TEST_VISION','LOC_BBC_TEST_VISION_DESC','bool',0,'Map','BBC_TEST_VISION','MapOptions',290);
