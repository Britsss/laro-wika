"""Run the local native scene studio and publish its captures to the gallery."""
import json
import shutil
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
STUDIO = ROOT.parent / "design/native-scene-studio"
OUTPUT = ROOT / "output/scene-gallery"
SIZES = ("390x844", "720x1280")
DESKTOP = "1200x800"


def replace_once(text, anchor, updated):
    if text.count(anchor) != 1:
        raise RuntimeError(f"Scene studio changed around {anchor!r}. Review the capture adapter.")
    return text.replace(anchor, updated, 1)


def catalog(role, tabs, conditions, extra_groups, required_groups):
    key = role.lower()
    source = json.loads((STUDIO / "scenes.json").read_text(encoding="utf-8"))
    extra = json.loads((HERE / f"{key}-scenes.json").read_text(encoding="utf-8"))
    by_id = {row["id"]: row for row in source}
    by_id.update({row["id"]: {"group": f"{role} workspace", **row} for row in extra})
    categories = {scene_id: category for category, ids in conditions.items() for scene_id in ids.split()}
    rows = []
    for tab, cases in tabs.items():
        for scene_id in cases.split():
            rows.append(dict(by_id[scene_id], tab=tab, condition=categories.get(scene_id, "Screen")))
        for group, append in extra_groups.items():
            if append["tab"] == tab:
                for row in source:
                    if row["group"] == group and append["include"](row):
                        rows.append(dict(row, tab=tab, condition=append["condition"](row)))
    included = {row["id"] for row in rows}
    if len(included) != len(rows):
        raise RuntimeError("Duplicate workspace scene")
    missing = [row["id"] for row in source if row["group"] in required_groups and row["id"] not in included]
    if missing:
        raise RuntimeError("Assign workspace scenes to a tab: " + ", ".join(missing))
    return rows


def prepare(directory, role, rows, adapt_walk=lambda walk: walk):
    (directory / "scenes.json").write_text(json.dumps(rows, ensure_ascii=False), encoding="utf-8")
    for name in ("starter.json", "reset.inc"):
        shutil.copyfile(STUDIO / name, directory / name)
    seed = (STUDIO / "seed.ts").read_text(encoding="utf-8")
    seed = replace_once(seed, "  await act('reading',{page:1,complete:true});", """  for (const [lesson_id,page] of [
    ['55555555-5555-4555-8555-555555555555',1], ['66666666-6666-4666-8666-666666666666',1],
    ['77777777-7777-4777-8777-777777777777',1], [practiceId,1]
  ] as const) await act('reading',{lesson_id,page,complete:true});""")
    (directory / "seed.ts").write_text(seed, encoding="utf-8")
    walk = (STUDIO / "walk.gd").read_text(encoding="utf-8")
    walk = replace_once(walk, "\t\t\tawait workspace_scene()", """\t\t\troot.get_node("Motion").set_reduced(true, false)
\t\t\tawait workspace_scene()
\t\t\tif fixture_error.is_empty():
\t\t\t\tawait gallery_state()""")
    walk = adapt_walk(walk) + "\n" + (HERE / f"{role.lower()}-states.gd.inc").read_text(encoding="utf-8")
    (directory / "walk.gd").write_text(walk, encoding="utf-8")


def publish(captures, role, rows, desktop_tabs, description, conditions):
    destination = OUTPUT / f"{role.lower()}-workspace"
    views = {size: json.loads((captures / size / "observations.json").read_text(encoding="utf-8"))
             for size in (*SIZES, DESKTOP)}
    scenes = []
    files = []
    for row in rows:
        scene_id = row["id"]
        item = dict(id=scene_id, role=role, flow=row["tab"], title=row["title"], condition=row["condition"],
                    route=row["path"], screen=row["route"], simulation=True, captures=[])
        for size in (*SIZES, DESKTOP) if scene_id in desktop_tabs else SIZES:
            observation = views[size].get(scene_id, {})
            width, height = map(int, size.split("x"))
            if observation.get("route") != row["route"] or observation.get("viewport") != [width, height]:
                raise RuntimeError(f"{scene_id}/{size}: unexpected native capture {observation.get('error', observation.get('route'))}")
            filename = f"{scene_id}-{size}.webp"
            frame = captures / size / f"{scene_id}.webp"
            if not frame.is_file():
                raise RuntimeError(f"{scene_id}/{size}: missing screenshot")
            files.append((frame, filename))
            item["captures"].append(dict(id=size, width=width, height=height, path=f"images/{filename}", label=f"{width} × {height}"))
        scenes.append(item)
    manifest = dict(title="Laro’t Wika Scene Gallery", area=f"{role} workspace", description=description,
                    conditions=conditions, scenes=scenes)
    images = destination / "images"
    images.mkdir(parents=True, exist_ok=True)
    for frame, filename in files:
        shutil.copyfile(frame, images / filename)
    for name in ("Fredoka.ttf", "Fredoka-OFL.txt"):
        shutil.copyfile(ROOT / "apps/student-godot/assets" / name, destination / name)
    data = json.dumps(manifest, ensure_ascii=False, indent=2)
    (destination / "coverage.json").write_text(data, encoding="utf-8")
    (destination / "coverage.js").write_text(f"window.galleryCoverage = {data};\n", encoding="utf-8")
    for viewer in (OUTPUT, OUTPUT / "teacher-workspace", OUTPUT / "student-workspace", OUTPUT / "website"):
        if (viewer / "coverage.js").is_file():
            shutil.copyfile(HERE / "viewer/index.html.in", viewer / "index.html")
            for name in ("style.css", "gallery.js"):
                shutil.copyfile(HERE / "viewer" / name, viewer / name)
    print(f"Generated {len(scenes)} {role.lower()} states and {len(files)} screenshots. Open {destination / 'index.html'}")


def capture(role, rows, desktop_tabs, description, conditions, adapt_walk=lambda walk: walk):
    sys.path.insert(0, str(STUDIO))
    import studio

    if not (ROOT / "node_modules/@electric-sql/pglite").is_dir():
        raise RuntimeError("Install the repository dependencies with pnpm install first.")
    work = ROOT / "output"
    work.mkdir(exist_ok=True)
    frames = Path(tempfile.mkdtemp(prefix=f"{role.lower()}-gallery-", dir=work))
    studio.CACHE = frames
    studio.install = lambda: None
    studio.HERE = frames
    prepare(frames, role, rows, adapt_walk)
    for size in (*SIZES, DESKTOP):
        width, height = map(int, size.split("x"))
        cases = ",".join(row["id"] for row in rows if size != DESKTOP or row["id"] in desktop_tabs)
        studio.launch(cases, width, height, "native", "capture", frames / size)
    publish(frames, role, rows, desktop_tabs, description, conditions)
