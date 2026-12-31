-- Change only the selected CQUI defaults. Keep game visibility rules and saved choices.
UPDATE CQUI_Settings SET Value = 1
WHERE Setting = 'CQUI_LOC_GOSSIP_TRADE_DEAL' AND Value = 0;

-- Diplomacy, religion, both art theft outcomes and project starts.
UPDATE CQUI_Settings SET Value = 1
WHERE Value = 0 AND Setting IN (
    'CQUI_LOC_GOSSIP_TRADE_RENEGE',
    'CQUI_LOC_GOSSIP_DELEGATION',
    'CQUI_LOC_GOSSIP_EMBASSY',
    'CQUI_LOC_GOSSIP_RESEARCH_AGREEMENT',
    'CQUI_LOC_GOSSIP_INQUISITION_LAUNCHED',
    'CQUI_LOC_GOSSIP_RELIC_RECEIVED',
    'CQUI_LOC_GOSSIP_SPY_GREAT_WORK_HEIST_DETECTED',
    'CQUI_LOC_GOSSIP_SPY_GREAT_WORK_HEIST_UNDETECTED',
    'CQUI_LOC_GOSSIP_PROJECT_STARTED'
);
