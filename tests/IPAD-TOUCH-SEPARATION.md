# R0.2 experimental touch separation — iPad Air 5 M1 / iPadOS 16.5.1 / Dopamine rootless

## Safety and setup

- Baseline commit: fdc09d51f441c165da0db20441fe6ce1dd7c0226.
- Keep the previously working 0.1.2 DEB on another device or local storage.
- The experiment uses the existing package ID and preferences; installing the
  newer DEB replaces the installed tweak, not the GitHub release. They cannot
  be installed side-by-side. Restore 0.1.2 explicitly if needed.
- Experimental CI builds on macos-15-intel (cross-compiling iPhoneOS arm64 + arm64e) and uploads an artifact only. It has
  read-only contents permission, never publishes Releases or gh-pages, and
  runs only on experimental/touch-separation.
- Install through Sileo, respring, fully close/reopen test apps. In Settings →
  全局画板, enable Safari only and turn on 实验笔指分流 (default OFF).
- Open Safari and tap the floating ball once (or Volume Up → Volume Down).
  No additional mode toggle should be needed between writing and scrolling.
  Home screen retains legacy behavior. If no eligible host window is found,
  log present.fallback and retain original full-screen window.

## Test matrix (record PASS / FAIL / NOT RUN, and actual behavior)

| ID | Steps | Expected |
|---|---|---|
| TS01 | Write in Safari with Pencil | Visible complete strokes; no page scroll or link activation |
| TS02 | Keep panel open, finger scroll Safari vertically/horizontally | Native page scroll, no drawing |
| TS03 | Finger tap ordinary links, buttons, and input controls | Native tap and keyboard; no unwanted mark |
| TS04 | Pinch with two fingers | Native zoom; no mark |
| TS05 | Hold Pencil on canvas, separately move a finger; then reverse order | Pencil draws, finger gesture does not become a stroke; record whether host supports simultaneous pan |
| TS06 | Pencil tap or drag a link/image | No host navigation, context menu, text selection, or drag |
| TS07 | Finger tap and drag toolbar handle; undo, clear, brush, gear, width, colors | Original controls work; undo/clear safe during a stroke |
| TS08 | Pencil tap toolbar buttons | No canvas stroke; button behavior preserved |
| TS09 | Draw across toolbar boundary and lift | Existing stroke finishes; no toolbar action |
| TS10 | Pick text tool; create/edit/delete a label; close keyboard | Native label editing; no crash |
| TS11 | Turn off experimental switch, return and reopen panel | Original full-window mode restored |
| TS12 | Rotate, resize Split View, enter Slide Over, change active scene | Correct visible bounds; no stuck gestures or phantom window |
| TS13 | Switch between Safari and a second enabled app; visit disabled app | Correct per-app activation; disabled app unaffected |
| TS14 | Lock/unlock, close panel, press volume shortcut repeatedly | Original unlock behavior; no orphan gesture |
| TS15 | Trigger a host modal/dialog or change active window | Never draw invisibly or dismiss an unrelated modal |
| TS16 | Reopen legacy mode, run existing IPAD-SMOKE-TEST | Baseline feature parity |
| TS17 | Repeated Pencil lifts, canceled strokes, interrupted app lifecycle | No stale stroke, no host input lock |

## Logs and limitations

Capture [Dr4wReborn] messages around present.shown (mode=pencil-separation),
present.fallback (no-eligible-host), scene transitions, and any crash report.
No coordinates, host content, or finger data are logged by this experiment.
Record whether any strokes leak to Safari gestures, including active simultaneous
finger gestures. UIKit host recognizer ordering and multitouch arbitration vary
between apps; the opt-in mode must not be called device-verified until these
cases pass. Existing stroke rendering uses fixed selected width; pressure
support is not added. Embedded annotation is screen/view-relative, not anchored
to document lines: scrolling moves content under the stationary annotation.
Native host modals may cover annotation (intentional); protected system surfaces,
SpringBoard, and ambiguous host windows use the legacy behavior.

## Rollback

Turn off 实验笔指分流 in Settings and close/reopen the panel. If Settings or
SpringBoard crashes, disable the tweak using the existing jailbreak manager,
then restore the known-good 0.1.2 package and respring. Do not merge the
experimental workflow into main until the device matrix and CI are green.

## R0.2.1 follow-up: Pencil writes but fingers cannot scroll

The toolbar handle now shows the **actual** mode, not the preference:
- Green 分流: same-window overlay is active. Try a finger drag on blank Safari
  content outside the toolbar, then open the gear menu. 底层手指事件：已到达
  means a direct contact reached the host hierarchy (not proof that scrolling
  succeeded); 未观察到 means no such contact was observed.
- Gray 传统: gear menu explains whether the requested mode could not locate a
  host, or whether it was never requested. Close any Safari modal/keyboard and
  use 本次尝试笔指分流 to retry directly for this panel session. This clears
  the current drawing and does not change global preferences.
- Record the actual mode, probe result, whether a finger draws/does nothing/
  scrolls, and whether a Pencil stroke activates any host gesture.
- Host candidates are restricted to eligible normal windows. A non-content
  key window may fall back to exactly one eligible host; multiple ambiguous
  candidates still use the visible traditional fallback.
- Check both sequential and simultaneous input; native gesture recognizer
  ordering remains hardware-dependent. The direct probe stores one boolean
  per panel and neither claims nor delays direct touches.
