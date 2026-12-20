-- Opt-in: solo tests and existing unrestricted saves keep their normal behavior.
DELETE FROM Parameters WHERE ParameterId = 'BBCOriginalTrio';
INSERT INTO Parameters
    (ParameterId, Name, Description, Domain, DefaultValue,
     ConfigurationGroup, ConfigurationId, GroupId, SortIndex,
     SupportsSinglePlayer, SupportsLANMultiplayer, SupportsInternetMultiplayer,
     SupportsHotSeat, SupportsPlayByCloud, ChangeableAfterGameStart)
VALUES
    ('BBCOriginalTrio', 'LOC_BBC_TRIO_OPTION', 'LOC_BBC_TRIO_OPTION_DESCRIPTION',
     'bool', 0, 'Game', 'BBC_REQUIRE_ORIGINAL_TRIO', 'AdvancedOptions', 2050,
     0, 1, 1, 0, 0, 0);
