# Phase 0: Web Export Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Duelverse runs as a Godot web export — a full bot match playable in Chrome served from `http://127.0.0.1:8060`.

**Architecture:** Add a Web export preset (Godot auto-falls-back to the GL Compatibility renderer on web; the project's Forward+ setting stays for desktop). Serve the build with a tiny Python server that sends the COOP/COEP headers Godot's threaded web build requires. Fix the one browser-specific behavior: pointer lock must be requested from inside a user input event, so guard the `_ready()` capture and let the existing click-to-capture handler cover the countdown phase too.

**Tech Stack:** Godot 4.6.3 (at `/Applications/Godot.app/Contents/MacOS/Godot`), Python 3 stdlib http.server, Chrome.

**Context notes for the implementer:**
- Export templates are NOT installed on this machine (`~/Library/Application Support/Godot/export_templates/` is empty).
- The repo has unrelated uncommitted changes in `scripts/`. Commit ONLY the files each task names — never `git add -A`.
- Regression check used throughout: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/sim_test.gd` must print `[sim] PASS`. Don't pipe its output through `sort` or other buffering filters.

---

### Task 1: Install web export templates

**Files:** none in repo (installs to `~/Library/Application Support/Godot/export_templates/4.6.3.stable/`)

- [ ] **Step 1: Download the official 4.6.3-stable templates archive (~1 GB)**

```bash
curl -L -o /tmp/godot_templates.tpz \
  https://github.com/godotengine/godot/releases/download/4.6.3-stable/Godot_v4.6.3-stable_export_templates.tpz
```

- [ ] **Step 2: Extract only the web templates into the versioned templates dir**

The `.tpz` is a zip with a `templates/` prefix; `-j` strips it.

```bash
mkdir -p "$HOME/Library/Application Support/Godot/export_templates/4.6.3.stable"
unzip -o -j /tmp/godot_templates.tpz "templates/web_*" \
  -d "$HOME/Library/Application Support/Godot/export_templates/4.6.3.stable/"
```

- [ ] **Step 3: Verify**

Run: `ls "$HOME/Library/Application Support/Godot/export_templates/4.6.3.stable/"`
Expected: files including `web_dlink_nothreads_release.zip`, `web_release.zip`, `web_debug.zip` (names vary slightly; at minimum `web_release.zip` must exist).

No commit (nothing in repo changed).

---

### Task 2: Web export preset + first export

**Files:**
- Create: `export_presets.cfg`
- Create: `.gitignore`

- [ ] **Step 1: Create `export_presets.cfg`**

```ini
[preset.0]

name="Web"
platform="Web"
runnable=true
advanced_options=false
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter=""
exclude_filter=""
export_path="build/web/index.html"

[preset.0.options]

custom_template/debug=""
custom_template/release=""
variant/extensions_support=false
variant/thread_support=true
vram_texture_compression/for_desktop=true
vram_texture_compression/for_mobile=false
html/export_icon=true
html/custom_html_shell=""
html/head_include=""
html/canvas_resize_policy=2
html/focus_canvas_on_start=true
html/experimental_virtual_keyboard=false
progressive_web_app/enabled=false
```

(If Godot warns about unknown/missing option keys during export, that's fine — it fills defaults and rewrites the file.)

- [ ] **Step 2: Create `.gitignore`**

```gitignore
build/
.godot/
```

- [ ] **Step 3: Export headlessly**

```bash
mkdir -p build/web
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-release "Web" build/web/index.html
```

Expected: exit code 0; warnings are OK, errors are not.

- [ ] **Step 4: Verify the build artifacts exist**

Run: `ls build/web/`
Expected: `index.html`, `index.js`, `index.wasm`, `index.pck` (plus icons/worker files).

- [ ] **Step 5: Commit**

```bash
git add export_presets.cfg .gitignore
git commit -m "Phase 0: web export preset + gitignore for build artifacts"
```

---

### Task 3: Local web server with COOP/COEP headers

Godot's threaded web build needs `SharedArrayBuffer`, which browsers only enable
under cross-origin isolation. Plain `python3 -m http.server` will NOT work.

**Files:**
- Create: `scripts/serve_web.py`
- Modify: `README.md` (Dev section)

- [ ] **Step 1: Write `scripts/serve_web.py`**

```python
#!/usr/bin/env python3
"""Serve build/web with the COOP/COEP headers Godot web exports need.

Usage: python3 scripts/serve_web.py [port]   (default 8060)
"""
import functools
import http.server
import os
import sys

ROOT = os.path.join(os.path.dirname(__file__), "..", "build", "web")


class Handler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8060
    handler = functools.partial(Handler, directory=os.path.abspath(ROOT))
    server = http.server.ThreadingHTTPServer(("127.0.0.1", port), handler)
    print(f"Serving Duelverse at http://127.0.0.1:{port}")
    server.serve_forever()


if __name__ == "__main__":
    main()
```

- [ ] **Step 2: Verify the headers**

```bash
python3 scripts/serve_web.py 8060 &
sleep 1
curl -sI http://127.0.0.1:8060/index.html | grep -i cross-origin
kill %1
```

Expected output includes both:
```
Cross-Origin-Opener-Policy: same-origin
Cross-Origin-Embedder-Policy: require-corp
```

- [ ] **Step 3: Add to README Dev section**

In `README.md`, under `## Dev`, add:

```markdown
- Web build: export with `--headless --export-release "Web" build/web/index.html`,
  then `python3 scripts/serve_web.py` and open http://127.0.0.1:8060
```

- [ ] **Step 4: Commit**

```bash
git add scripts/serve_web.py README.md
git commit -m "Phase 0: local web server with COOP/COEP headers"
```

---

### Task 4: Pointer lock from a user gesture (web requirement)

Browsers reject pointer-lock requests made outside a user input event.
`match_manager.gd:33` captures the mouse in `_ready()` — fails on web with a
console error. The existing `_unhandled_input` click-to-capture (line 125) only
runs during `Phase.FIGHT`, so a web player clicking during the 3 s countdown
wouldn't get captured either.

**Files:**
- Modify: `scripts/match_manager.gd:33` and `scripts/match_manager.gd:125`

- [ ] **Step 1: Guard the `_ready()` capture**

In `scripts/match_manager.gd`, change:

```gdscript
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
```
(the one in `_ready()`, line 33) to:

```gdscript
	if not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
```

- [ ] **Step 2: Let click-to-capture work during countdown too**

In `_unhandled_input`, change:

```gdscript
	elif event is InputEventMouseButton and not paused and phase == Phase.FIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
```
to:

```gdscript
	elif event is InputEventMouseButton and not paused and phase != Phase.OVER:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
```

- [ ] **Step 3: Regression-check desktop behavior**

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/sim_test.gd
```
Expected: prints `[sim] PASS`.

- [ ] **Step 4: Re-export the web build**

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-release "Web" build/web/index.html
```
Expected: exit 0.

- [ ] **Step 5: Commit**

```bash
git add scripts/match_manager.gd
git commit -m "Phase 0: request pointer lock from input events (web requirement)"
```

---

### Task 5: Manual verification in Chrome

**Files:** none (verification only)

- [ ] **Step 1: Serve and open**

```bash
python3 scripts/serve_web.py 8060 &
open -a "Google Chrome" http://127.0.0.1:8060
```

- [ ] **Step 2: Human checklist (report results, don't claim success without them)**

1. Game loads to the main menu (no infinite spinner; if it hangs, open DevTools console and capture errors).
2. Start a duel on Neon City; click once in the countdown — cursor locks.
3. WASD/mouse/fire/reload all work; Esc pauses and frees the cursor; clicking re-locks.
4. Sound plays after the first click (browser autoplay policy delays it until a gesture — that's expected).
5. Finish a full match to the victory screen.
6. Note the feel: if FPS is visibly poor on Neon City, record it as a known issue for a later perf pass (the web build runs GL Compatibility, not Forward+ — some visual differences are expected and acceptable for Phase 0).

- [ ] **Step 3: If all checks pass, mark Phase 0 done in the roadmap**

In `docs/superpowers/specs/2026-06-12-full-game-roadmap.md`, change the
`## Phase 0 — Web export baseline (~small)` heading to
`## Phase 0 — Web export baseline — DONE (2026-06-12)` and commit:

```bash
git add docs/superpowers/specs/2026-06-12-full-game-roadmap.md
git commit -m "Phase 0 complete: Duelverse playable in browser"
```
