"""Trims a raw simulator recording to the scene markers and writes the touch JSON.

Format: /tmp/ryadom-promo/recordings/FORMAT.md. The simulator writes frames only
when the screen changes, so the clip is resampled to a constant 60 fps. The launch
(home screen, white first frame) is cut: the clip starts at the scene's start marker.

usage: cut.py <name> <theme> <raw.mov> <test.log> <touches.jsonl> <t0> <start> <end> <out-dir>
<start>/<end> are wall-clock times; empty means "take them from the test log".
"""
import json
import subprocess
import sys
from pathlib import Path

W, H = 1206, 2622


def test_events(log: str):
    events = []
    for line in Path(log).read_text(errors="replace").splitlines():
        if "PROMO_EVENT " in line:
            events.append(json.loads(line.split("PROMO_EVENT ", 1)[1]))
    return events


def main() -> None:
    name, theme, raw, log, touch_log, t0, start, end, out = sys.argv[1:10]
    t0, out = float(t0), Path(out)
    events = test_events(log) if Path(log).exists() else []
    app = [json.loads(l) for l in Path(touch_log).read_text().splitlines() if l.strip()] if Path(touch_log).exists() else []
    start = float(start) if start else next(e["t"] for e in events if e["kind"] == "start")
    end = float(end) if end else next(e["t"] for e in events if e["kind"] == "end")
    duration = end - start

    touches, extra = [], []
    for a in app:
        if a.get("kind", "touch") == "touch":
            moved = abs(a["endX"] - a["x"]) * W + abs(a["endY"] - a["y"]) * H > 30
            item = {"kind": "swipe" if moved else "tap", "t": a["t"] - start, "x": a["x"] * W, "y": a["y"] * H,
                    "duration": a["endT"] - a["t"]}
            if moved:
                item.update(toX=a["endX"] * W, toY=a["endY"] * H)
            touches.append(item)
        else:
            extra.append({**a, "t": a["t"] - start})
    # The keyboard, menus and system sheets are other windows; for those the UI test's
    # own log is used: the touch lands between the tap() call and its return.
    for e in events:
        if e["kind"] == "tap":
            seen = any(e["before"] - 0.05 <= a["t"] <= e["t"] + 0.05 for a in app if a.get("kind", "touch") == "touch")
            if e.get("key") or e.get("system") or not seen:
                touches.append({"kind": "tap", "t": (e["before"] + e["t"]) / 2 - start,
                                "x": e["x"] * W, "y": e["y"] * H, "duration": 0.08})
        elif e["kind"] == "type":
            touches.append({"kind": "typing", "t": e["before"] - start, "x": e["x"] * W, "y": e["y"] * H,
                            "duration": e["t"] - e["before"]})
        elif e["kind"] == "push":
            extra.append({"kind": "push", "t": e["t"] - start})
    rnd = lambda d: {k: (round(v, 3) if isinstance(v, float) else v) for k, v in d.items()}
    touches = [rnd(t) for t in sorted(touches, key=lambda t: t["t"]) if 0 <= t["t"] <= duration]
    extra = [rnd(e) for e in sorted(extra, key=lambda e: e["t"]) if 0 <= e["t"] <= duration]

    out.mkdir(parents=True, exist_ok=True)
    begin = start - t0
    cfr = out / f".{name}-{theme}.cfr.mp4"
    # 1) Constant 60 fps over the whole raw file: a still screen writes no frames, so frames are repeated by
    #    their timestamps, and the last one is held a little longer. 2) An exact cut of that file.
    #    simctl writes decode timestamps that do not follow the real frame times; they are ignored (+igndts),
    #    otherwise frames land seconds away from where they belong.
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-fflags", "+igndts", "-i", raw,
                    "-vf", "tpad=stop_mode=clone:stop_duration=5,fps=60", "-c:v", "libx264", "-crf", "10", "-preset", "veryfast",
                    "-pix_fmt", "yuv420p", "-an", str(cfr)], check=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-ss", f"{begin:.3f}", "-i", str(cfr), "-t", f"{duration:.3f}",
                    "-c:v", "libx264", "-crf", "16", "-preset", "slow", "-pix_fmt", "yuv420p", "-r", "60",
                    "-movflags", "+faststart", "-an", str(out / f"{name}-{theme}.mp4")], check=True)
    cfr.unlink()
    meta = {"scene": name, "theme": theme, "fps": 60, "width": W, "height": H, "duration": round(duration, 3),
            "touches": touches}
    if extra:
        meta["events"] = extra
    (out / f"{name}-{theme}.json").write_text(json.dumps(meta, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
