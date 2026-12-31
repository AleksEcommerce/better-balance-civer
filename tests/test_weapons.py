"""Run with python3 tests/test_weapons.py /path/to/DebugGameplay.sqlite.
The snapshot stays read-only. This integration test assumes the full mod pack.
"""
import sqlite3
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
src = sqlite3.connect(Path(sys.argv[1]).resolve().as_uri() + '?mode=ro', uri=True)
db = sqlite3.connect(':memory:')
src.backup(db)
src.close()
db.execute("PRAGMA foreign_keys=ON")
# Firaxis supplies Make_Hash in game. Use unique synthetic IDs only in this test.
ids = {}
db.create_function("Make_Hash", 1, lambda key: ids.setdefault(key, -9000000-len(ids)))
sql = (root / "weapons_compat.sql").read_text()
rows = lambda q: db.execute(q).fetchall()
one = lambda q: rows(q)[0][0]
before = rows("SELECT UnitType, StrategicResource, ResourceMaintenanceType FROM Units JOIN Units_XP2 USING(UnitType) ORDER BY 1")

for run in range(2):
    db.executescript(sql)
    assert not rows("PRAGMA foreign_key_check")
    assert before == rows("SELECT UnitType, StrategicResource, ResourceMaintenanceType FROM Units JOIN Units_XP2 USING(UnitType) ORDER BY 1")
    assert not rows("""SELECT UnitType FROM Units JOIN Units_XP2 USING(UnitType)
        WHERE (StrategicResource IS NULL AND ResourceCost<>0)
           OR (ResourceMaintenanceType IS NULL AND ResourceMaintenanceAmount<>0)""")
    assert rows("SELECT UpgradeUnit FROM UnitUpgrades WHERE Unit='UNIT_MEDIC'")==[('UNIT_SUPPLY_CONVOY',)]
    assert not rows("SELECT Unit FROM UnitUpgrades WHERE UpgradeUnit='UNIT_AIRB_HELI'")
    assert rows("""SELECT CanTrain, Cost, PrereqTech, BaseMoves, ResourceMaintenanceType, ResourceMaintenanceAmount
        FROM Units JOIN Units_XP2 USING(UnitType) WHERE UnitType='UNIT_AIRB_HELI'""")==[
        (1,480,'TECH_SYNTHETIC_MATERIALS',7,'RESOURCE_OIL',1)]
    assert one("""SELECT count(*) FROM UnitReplaces r JOIN TypeTags t ON t.Type=r.CivUniqueUnitType
        JOIN TypeTags a ON a.Tag=t.Tag AND a.Type='ABILITY_IGNORE_ICE_COST'
        WHERE r.ReplacesUnitType='UNIT_NUCLEAR_SUBMARINE' AND t.Tag='CLASS_URAN_SUBMARINE'""")==6
    fuel = set(rows("""SELECT UnitType FROM Units_XP2 WHERE ResourceMaintenanceType IN
        ('RESOURCE_OIL','RESOURCE_COAL') AND ResourceMaintenanceAmount>0"""))
    tagged = set(rows("""SELECT Type FROM TypeTags JOIN Units ON UnitType=Type
        WHERE Tag='CLASS_POWER_RESOURCE_JNR'"""))
    assert fuel == tagged and len(fuel)==73
    penalties = rows("""SELECT u.UnitType,u.Combat,CAST(a.Value AS INT) FROM Units u
        JOIN TypeTags t ON t.Type=u.UnitType JOIN TypeTags b ON t.Tag=b.Tag
        JOIN UnitAbilityModifiers am ON b.Type=am.UnitAbilityType
        JOIN Modifiers m ON am.ModifierId=m.ModifierId
        JOIN ModifierArguments a ON a.ModifierId=m.ModifierId AND a.Name='Amount'
        WHERE t.Tag GLOB 'CLASS_BBC_AIRLIFT_*'
        AND m.SubjectRequirementSetId='SHU_AIRB_HELI_IS_IN_CONVOY_REQUIREMENTS'""")
    assert len(penalties)==len(set(k for k,_,_ in penalties))==27
    assert all(value==-((combat+1)//2) for _,combat,value in penalties)
    assert not rows("""SELECT t.Type FROM TypeTags t JOIN TypeTags b ON b.Type=t.Type
        WHERE t.Tag GLOB 'CLASS_BBC_AIRLIFT_*' AND b.Tag GLOB 'CLASS_SHU_*_LESS'""")

# Do not remove CLASS_RANGED blindly. It also provides shared unit abilities.
assert rows("SELECT Range,BaseMoves,PromotionClass FROM Units WHERE UnitType='UNIT_ROCKET_ARTILLERY'")==[(8,4,'PROMOTION_CLASS_BBC_ROCKET')]
assert one("SELECT COUNT(DISTINCT Level) FROM UnitPromotions WHERE PromotionClass='PROMOTION_CLASS_BBC_ROCKET'")==4
assert one("""SELECT COUNT(*) FROM TypeTags WHERE Type='UNIT_ROCKET_ARTILLERY'
            AND Tag GLOB 'BBC_CLASS_ROCKET_*'""")==5
extra = rows("""SELECT DISTINCT a.Type,m.ModifierId FROM TypeTags a
    JOIN UnitAbilities b ON a.Type=b.UnitAbilityType JOIN UnitAbilityModifiers m ON a.Type=m.UnitAbilityType
    WHERE a.Tag='CLASS_RANGED' AND b.Inactive=0 AND NOT EXISTS
    (SELECT 1 FROM TypeTags t WHERE t.Type=a.Type AND t.Tag='CLASS_MELEE')""")
assert not extra, extra

# Check the actual ability links, not just displayed capacity.
carriers = rows("""SELECT UnitType,AirSlots,CanFormMilitaryFormation FROM Units
    JOIN Units_XP2 USING(UnitType) JOIN TypeTags ON Type=UnitType
    WHERE PromotionClass='PROMOTION_CLASS_NAVAL_CARRIER' AND Tag='CLASS_NAVAL_CARRIER'""")
assert len(carriers)==6
for mode,value in [('FLEET',1),('ARMADA',2)]:
    result=rows(f"""SELECT CAST(a.Value AS INT) FROM TypeTags t
        JOIN UnitAbilityModifiers am ON am.UnitAbilityType=t.Type
        JOIN ModifierArguments a ON a.ModifierId=am.ModifierId AND a.Name='Amount'
        WHERE t.Type='ABILITY_AIRCRAFT_CARRIER_{mode}_AIRCRAFT_SLOT' AND t.Tag='CLASS_NAVAL_CARRIER'""")
    assert result==[(value,)]
for unit,slots,can_form in carriers:
    assert can_form and slots==(5 if unit=='UNIT_FORD_CARRIER' else 4)
    print(unit, slots, slots+1, slots+2)
print("PASS: transport, ice, fuel, airlift, resource costs, rockets and carriers")
