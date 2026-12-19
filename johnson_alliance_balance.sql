-- Standard base is 1 displayed point per turn. Add another displayed point
-- only for Johnson. Native alliance points use ALLIANCE_POINTS_MULTIPLIER.
INSERT OR IGNORE INTO Modifiers (ModifierId, ModifierType)
VALUES ('BBC_JOHNSON_ALLIANCE_BASE_POINT', 'MODIFIER_PLAYER_ADJUST_ALLIANCE_POINTS');
INSERT OR IGNORE INTO ModifierArguments (ModifierId, Name, Value)
VALUES ('BBC_JOHNSON_ALLIANCE_BASE_POINT', 'Amount',
        COALESCE((SELECT CAST(Value AS INTEGER) FROM GlobalParameters
                  WHERE Name = 'ALLIANCE_POINTS_MULTIPLIER'), 4));
INSERT OR IGNORE INTO TraitModifiers (TraitType, ModifierId)
SELECT TraitType, 'BBC_JOHNSON_ALLIANCE_BASE_POINT'
FROM Traits WHERE TraitType = 'TRAIT_LEADER_JOHNSON';
-- Keep Earth 2020's existing trade bonus: +0.5 displayed points for an active
-- trade direction with an ally, rather than a stacking bonus per Trader unit.
