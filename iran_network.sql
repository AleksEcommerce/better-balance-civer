-- Only gameplay grants these abilities to an individual Iranian spy.
INSERT INTO Types (Type, Kind) VALUES
 ('ABILITY_BBC_IRAN_NETWORK', 'KIND_ABILITY'),
 ('ABILITY_BBC_IRAN_ARRIVAL', 'KIND_ABILITY');
INSERT INTO TypeTags (Type, Tag) VALUES
 ('ABILITY_BBC_IRAN_NETWORK','CLASS_SPY'),
 ('ABILITY_BBC_IRAN_ARRIVAL','CLASS_SPY');
INSERT INTO UnitAbilities (UnitAbilityType, Name, Description, Inactive, Permanent) VALUES
 ('ABILITY_BBC_IRAN_NETWORK','LOC_BBC_NETWORK_NAME','LOC_BBC_NETWORK_DESCRIPTION',1,0),
 ('ABILITY_BBC_IRAN_ARRIVAL','LOC_BBC_NETWORK_NAME','LOC_BBC_NETWORK_DESCRIPTION',1,0);

-- Disguise affects establishment only. Do not shorten travel or alter success odds.
INSERT INTO Modifiers (ModifierId, ModifierType) VALUES
 ('BBC_IRAN_ARRIVAL','MODIFIER_PLAYER_UNIT_ADJUST_SPY_ESTABLISH_TIME');
INSERT INTO ModifierArguments (ModifierId, Name, Value) VALUES
 ('BBC_IRAN_ARRIVAL','ReductionPercent',100);
INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId) VALUES
 ('ABILITY_BBC_IRAN_ARRIVAL','BBC_IRAN_ARRIVAL');

-- Use the same per-operation effect as Linguist, limited to offensive missions.
INSERT INTO Modifiers (ModifierId, ModifierType)
 SELECT 'BBC_IRAN_FAST_' || OperationType,'MODIFIER_PLAYER_UNIT_ADJUST_SPY_OPERATION_TIME'
 FROM UnitOperations WHERE Offensive=1 AND OperationType GLOB 'UNITOPERATION_SPY_*';
INSERT INTO ModifierArguments (ModifierId, Name, Value)
 SELECT 'BBC_IRAN_FAST_' || OperationType,'OperationType',OperationType
 FROM UnitOperations WHERE Offensive=1 AND OperationType GLOB 'UNITOPERATION_SPY_*';
INSERT INTO ModifierArguments (ModifierId, Name, Value)
 SELECT ModifierId,'ReductionPercent',15 FROM Modifiers WHERE ModifierId GLOB 'BBC_IRAN_FAST_*';
INSERT INTO UnitAbilityModifiers (UnitAbilityType, ModifierId)
 SELECT 'ABILITY_BBC_IRAN_NETWORK',ModifierId FROM Modifiers WHERE ModifierId GLOB 'BBC_IRAN_FAST_*';
