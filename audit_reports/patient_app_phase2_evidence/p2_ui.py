import os, re, subprocess, sys, time, xml.etree.ElementTree as ET

DEVICE = "0025565BN000479"
OUT_DIR = r"D:\careid\audit_reports\patient_app_phase2_evidence"
os.makedirs(OUT_DIR, exist_ok=True)

def adb(*args, text=True):
    cmd = ["adb", "-s", DEVICE] + list(args)
    return subprocess.run(cmd, capture_output=True, text=text, encoding="utf-8", errors="replace")

def dump_ui(name="current"):
    adb("shell", "uiautomator", "dump", "/sdcard/window_dump.xml")
    xml_path = os.path.join(OUT_DIR, f"{name}.xml")
    adb("pull", "/sdcard/window_dump.xml", xml_path)
    if not os.path.exists(xml_path):
        print(f"ERROR: dump failed for {name}")
        return []
    tree = ET.parse(xml_path)
    root = tree.getroot()
    items = []
    for node in root.iter("node"):
        txt = (node.attrib.get("text") or "").strip()
        desc = (node.attrib.get("content-desc") or "").strip()
        cls = (node.attrib.get("class") or "").strip()
        clickable = node.attrib.get("clickable") == "true"
        enabled = node.attrib.get("enabled") == "true"
        bounds = node.attrib.get("bounds", "")
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds)
        if not m:
            continue
        x1, y1, x2, y2 = map(int, m.groups())
        cx, cy = (x1 + x2) // 2, (y1 + y2) // 2
        if txt or desc or clickable:
            items.append({
                "text": txt, "desc": desc, "cls": cls.split(".")[-1],
                "clickable": clickable, "enabled": enabled,
                "cx": cx, "cy": cy, "w": x2 - x1, "h": y2 - y1
            })
    return items

def print_ui(items):
    for i, it in enumerate(items):
        label = it["text"] or it["desc"]
        if len(label) > 90:
            label = label[:87] + "..."
        label = label.replace("\n", " | ")
        c = "C" if it["clickable"] else " "
        e = "E" if it["enabled"] else "D"
        print(f"{i:02d} [{c}{e}] ({it['cx']:4d},{it['cy']:4d}) {it['cls']:14s} {label}")

def shot(name):
    p = os.path.join(OUT_DIR, f"{name}.png")
    with open(p, "wb") as f:
        subprocess.run(["adb", "-s", DEVICE, "exec-out", "screencap", "-p"], stdout=f, stderr=subprocess.DEVNULL)
    return p if os.path.exists(p) and os.path.getsize(p) > 0 else None

def tap(x, y, wait=1.5):
    adb("shell", "input", "tap", str(x), str(y))
    time.sleep(wait)

def swipe(x1, y1, x2, y2, ms=350, wait=1.0):
    adb("shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(ms))
    time.sleep(wait)

def key(code, wait=1.0):
    adb("shell", "input", "keyevent", str(code))
    time.sleep(wait)

def type_text(txt, wait=0.7):
    escaped = txt.replace(" ", "%s").replace("&", "\\&").replace("@", "\\@")
    adb("shell", "input", "text", escaped)
    time.sleep(wait)

if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "dump"
    if cmd == "snap":
        name = sys.argv[2]
        p = shot(name)
        items = dump_ui(name)
        print(f"SHOT={p}")
        print_ui(items)
    elif cmd == "shot":
        print(f"SAVED {shot(sys.argv[2])}")
    elif cmd == "tap":
        w = float(sys.argv[4]) if len(sys.argv) > 4 else 1.5
        tap(int(sys.argv[2]), int(sys.argv[3]), w)
        print(f"TAPPED ({sys.argv[2]},{sys.argv[3]})")
    elif cmd == "swipe":
        x1, y1, x2, y2 = map(int, sys.argv[2:6])
        swipe(x1, y1, x2, y2)
        print(f"SWIPED ({x1},{y1})->({x2},{y2})")
    elif cmd == "back":
        key(4, 1.2)
        print("BACK")
    elif cmd == "type":
        type_text(sys.argv[2])
        print("TYPED")
    elif cmd == "key":
        key(int(sys.argv[2]), 1.0)
        print(f"KEY {sys.argv[2]}")
