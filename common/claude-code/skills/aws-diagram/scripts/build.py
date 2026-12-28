"""Inject a diagram model into the template. Usage: build.py <model.json> <out.html>"""

import html
import json
import sys
from pathlib import Path

TEMPLATE = Path(__file__).resolve().parent.parent / "template.html"
SLOT = "/*MODEL*/null"
CONTAINER_KEYS = ("vpcs", "groups")


def problems(m):
    ids = [n["id"] for n in m.get("nodes", [])]
    known = set(ids)
    yield from (f"duplicate node id {i}" for i in sorted({i for i in ids if ids.count(i) > 1}))
    placed = [i for v in m.get("vpcs", []) for s in v.get("subnets", []) for i in s.get("nodes", [])]
    placed += [i for v in m.get("vpcs", []) for i in v.get("attached", [])]
    placed += [i for g in m.get("groups", []) for i in g.get("nodes", [])]
    yield from (f"container lists unknown node {i}" for i in placed if i not in known)
    yield from (f"node {i} sits in more than one container" for i in sorted({i for i in placed if placed.count(i) > 1}))
    yield from (f"node {i} sits in no container" for i in ids if i not in placed)
    for e in m.get("edges", []):
        for end in ("from", "to"):
            if e.get(end) is not None and e[end] not in known:
                yield f"edge {e.get('from')}→{e.get('to')} names unknown node {e[end]}"
        if e.get("kind", "config") not in ("config", "inferred", "broken"):
            yield f"edge {e.get('from')}→{e.get('to')} has unknown kind {e['kind']}"


def main(model_path, out_path):
    model = json.loads(Path(model_path).read_text())
    errs = list(problems(model))
    if errs:
        sys.exit("model problems:\n  " + "\n  ".join(errs))
    template = TEMPLATE.read_text()
    if template.count(SLOT) != 1:
        sys.exit(f"template must contain {SLOT} exactly once")
    payload = json.dumps(model, ensure_ascii=False).replace("</", "<\\/")
    title = html.escape(model.get("name", "AWS map"))
    page = template.replace(SLOT, payload).replace("<title>AWS map</title>", f"<title>{title}</title>")
    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    Path(out_path).write_text(page)
    print(f"wrote {out_path} ({len(page) // 1024} KiB, {len(model['nodes'])} nodes, {len(model.get('edges', []))} edges)")


if __name__ == "__main__":
    main(*sys.argv[1:3])
