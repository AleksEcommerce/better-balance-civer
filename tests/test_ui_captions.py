"""Check every BBC UI context, including instance templates, without launching Civ VI."""
from pathlib import Path
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
manifest = ET.parse(root / "BetterBalance.modinfo")
path = "UI/BBC_Captions.xml"
assert manifest.findtext("./InGameActions/UpdateText[@id='BBC_UICaptions']/File") == path
assert path in [f.text for f in manifest.findall("./Files/File")]
labels = {}
for row in ET.parse(root / path).findall("./LocalizedText/Replace"):
    name = row.get("Tag"), row.get("Language")
    assert name not in labels and (row.findtext("Text") or "").strip(), name
    labels[name] = row.findtext("Text")

used = set()
count = contexts = 0
for file in root.rglob("*.xml"):
    context = ET.parse(file).getroot()
    if context.tag != "Context":
        continue
    contexts += 1
    for control in context.iter():
        for attr in ("String", "ToolTip"):
            key = control.get(attr, "")
            assert key.isascii(), (file, attr, key)
            if key.startswith("LOC_BBC_UI_"):
                for lang in ("ru_RU", "en_US"):
                    assert (key, lang) in labels, (file, key, lang)
                used.add(key)
                count += 1
assert used and used == {key for key, lang in labels}
print(f"BBC captions OK: {contexts} contexts, {count} references, {len(used)} keys")
