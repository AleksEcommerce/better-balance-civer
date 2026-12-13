-- 125 establishment progress per turn gives 4-turn establishment.
-- Preserve Victor's standard 3-turn establishment time.
UPDATE Governors
SET TransitionStrength = 125
WHERE GovernorType <> 'GOVERNOR_THE_DEFENDER';
