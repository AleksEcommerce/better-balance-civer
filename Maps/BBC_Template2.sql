INSERT OR REPLACE INTO Maps (Domain, File, Name, Description, Image, SortIndex)
SELECT Domain, 'BBC_Template2.lua', 'LOC_BBC_TEMPLATE2_NAME',
       'LOC_BBC_TEMPLATE2_DESC', Image, SortIndex+3
FROM Maps WHERE Domain='Maps:Expansion2Maps' AND File='Continents_Islands.lua';

INSERT OR REPLACE INTO MapSizes
(Domain, MapSizeType, Name, Description, MinPlayers, MaxPlayers, DefaultPlayers,
 MinCityStates, MaxCityStates, DefaultCityStates, SortIndex)
VALUES ('BBC_Template2.lua', 'MAPSIZE_ENORMOUS21', 'LOC_BBC_TEMPLATE2_SIZE',
        'LOC_BBC_TEMPLATE2_DESC', 2, 17, 17, 0, 24, 24, 10);

-- This table has no unique key. Reapplying configuration must not duplicate it.
DELETE FROM MapDomainOverrides
WHERE Map='BBC_Template2.lua' AND ParameterId='MapSize' AND PlayerId IS NULL;

INSERT INTO MapDomainOverrides (Map, ParameterId, Domain)
VALUES ('BBC_Template2.lua', 'MapSize', 'BBC_Template2.lua');

-- Expose only settings used by the terrain pass. Sea level is fixed by the draft.
DELETE FROM Parameters WHERE Key1='Map' AND Key2='BBC_Template2.lua'
    AND ParameterId IN ('WorldAge','Temperature','Rainfall');
INSERT INTO Parameters
(Key1, Key2, ParameterId, Name, Description, Domain, DefaultValue,
 ConfigurationGroup, ConfigurationId, GroupId, SortIndex)
SELECT Key1, 'BBC_Template2.lua', ParameterId, Name, Description, Domain, DefaultValue,
       ConfigurationGroup, ConfigurationId, GroupId, SortIndex
FROM Parameters
WHERE Key1='Map' AND Key2='Continents_Islands.lua'
  AND ParameterId IN ('WorldAge','Temperature','Rainfall');
