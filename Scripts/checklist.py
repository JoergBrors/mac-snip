#!/usr/bin/env python3
"""Maps XCTest results to the checklist in docs/TESTING.md.

Usage: checklist.py <xcodebuild test log> <report.md> [--update-doc]
Exit code 1 if an automated check failed or an expected test did not run.
"""
import datetime
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
DOC = ROOT / "docs" / "TESTING.md"
BEGIN, END = "<!-- checklist:begin -->", "<!-- checklist:end -->"

# number: (check, coverage, tests, what still has to be done by hand)
CHECKS = {
    1: ("Capture shortcut while Safari is active", "partial", ["testCarbonRegistration", "testEachShortcutTriggersItsActionAndRepeatIsIgnored"], "press the shortcut in Safari"),
    2: ("Capture shortcut while VS Code is active", "partial", ["testCarbonRegistration"], "press the shortcut in VS Code"),
    3: ("Capture shortcut while Microsoft Teams is active", "partial", ["testCarbonRegistration"], "press the shortcut in Teams"),
    4: ("Paste into Microsoft Word", "partial", ["testRealPasteboardGetsPNGAndTIFF"], "paste in Word"),
    5: ("Paste into Microsoft Outlook", "partial", ["testRealPasteboardGetsPNGAndTIFF"], "paste in Outlook"),
    6: ("Context menu with 5 s delay", "live", ["testDelayStartsAfterSelectionAndCapturesAfterwards", "testCheck06And07CapturesContentShownDuringDelay"], "open a real context menu"),
    7: ("Tooltip with 3 s delay", "live", ["testDelayStartsAfterSelectionAndCapturesAfterwards", "testCheck06And07CapturesContentShownDuringDelay"], "show a real tooltip"),
    8: ("Selection overlay absent from image", "live", ["testCheck08SelectionOverlayNotInImage"], ""),
    9: ("Countdown panel and frame absent from image", "live", ["testCheck09CountdownAndFrameNotInImage"], ""),
    10: ("Capture on external monitor", "live", ["testNegativeCoordinatesProduceDisplayLocalSource", "testCheck10SecondaryDisplays"], ""),
    11: ("Capture across two monitors", "live", ["testMixedScalingAcrossDisplaysUsesHighestScale", "testCheck11AcrossTwoDisplays"], ""),
    12: ("Retina plus non-Retina displays", "live", ["testMixedScalingAcrossDisplaysUsesHighestScale", "testCheck12MixedScaleFactors"], ""),
    13: ("Escape cancels selection", "full", ["testCheck13EscapeClosesRealOverlay", "testEscapeDuringSelectionLeavesClipboardUntouched"], ""),
    14: ("Cancel during countdown (menu and shortcut)", "partial", ["testSecondShortcutPressCancelsCountdown", "testFrameRemovedOnCancel"], "click the menu entry"),
    15: ("Change screenshot folder", "partial", ["testBookmarkSurvivesNewInstance"], "use the folder dialog"),
    16: ("Settings persist after restart", "partial", ["testPersistenceRoundTrip", "testBookmarkSurvivesNewInstance"], "restart the app"),
    17: ("Disconnect target monitor during countdown", "simulated", ["testDisplayChangeDuringCountdownAborts"], "unplug a monitor"),
    18: ("Revoke Screen Recording permission", "simulated", ["testMissingPermission"], "revoke it in System Settings"),
    19: ("Disconnect storage drive", "full", ["testCheck19EjectedVolumeIsReported", "testSaveFailureStillCopies"], ""),
    20: ("Launch at login", "manual", [], "enable it, log out and in"),
    21: ("Window capture with and without shadow", "live", ["testCheck21WindowCaptureWithAndWithoutShadow"], "judge the appearance"),
    22: ("Paste into Slack, a browser and Preview", "partial", ["testRealPasteboardGetsPNGAndTIFF"], "paste in each app"),
}


def parse(log):
    results, reasons = {}, {}
    for name, state in re.findall(r"Test Case '-\[\S+ (\w+)\]' (passed|failed|skipped)", log):
        if results.get(name) != "failed":
            results[name] = state
    for name, reason in re.findall(r"-\[\S+ (\w+)\] : Test skipped(?: -|:) ([^\n]+)", log):
        reasons[name] = reason.strip()
    return results, reasons


def verdict(tests, results, reasons):
    if not tests:
        return "manual only"
    states = {t: results.get(t, "missing") for t in tests}
    for bad in ("failed", "missing"):
        names = [t for t, s in states.items() if s == bad]
        if names:
            return f"**{bad.upper()}**: {', '.join(names)}"
    skipped = [t for t, s in states.items() if s == "skipped"]
    if not skipped:
        return "passed"
    why = "; ".join(sorted({reasons.get(t, "no reason given") for t in skipped}))
    prefix = "skipped" if len(skipped) == len(tests) else "logic passed, real check skipped"
    return f"{prefix} ({why})"


def manual_results(doc):
    """Keeps what people entered in the last column."""
    found = {}
    for line in doc.splitlines():
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) >= 3 and cells[0].isdigit():
            found[int(cells[0])] = cells[-1]
    return found


def main():
    log_path, report_path = sys.argv[1], pathlib.Path(sys.argv[2])
    results, reasons = parse(pathlib.Path(log_path).read_text(errors="replace"))
    doc = DOC.read_text()
    manual = manual_results(doc)
    commit = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"], capture_output=True, text=True).stdout.strip()
    dirty = subprocess.run(["git", "-C", str(ROOT), "status", "--porcelain"], capture_output=True, text=True).stdout.strip()
    stamp = f"Last automated run: {datetime.date.today().isoformat()}, commit `{commit}`{' with local changes' if dirty else ''}."
    rows = ["| # | Check | Coverage | Automated result | Still by hand | Manual result |", "| --- | --- | --- | --- | --- | --- |"]
    bad = 0
    for number, (title, coverage, tests, hand) in CHECKS.items():
        outcome = verdict(tests, results, reasons)
        bad += outcome.startswith("**")
        rows.append(f"| {number} | {title} | {coverage} | {outcome} | {hand or '–'} | {manual.get(number, 'not run')} |")
    table = "\n".join(rows)
    report_path.parent.mkdir(parents=True, exist_ok=True)
    shots = sorted((report_path.parent / "screenshots").glob("*.png"))
    gallery = "".join(f"\n### {s.stem}\n\n![{s.stem}](screenshots/{s.name})\n" for s in shots)
    section = f"\n## Screenshots ({len(shots)})\n{gallery}" if shots else "\nNo screenshots were produced.\n"
    report_path.write_text(f"# Checklist report\n\n{stamp}\n\n{table}\n{section}")
    print(f"{stamp}\n\n{table}\n\nScreenshots: {len(shots)}")
    if "--update-doc" in sys.argv:
        head, rest = doc.split(BEGIN, 1)
        tail = rest.split(END, 1)[1]
        DOC.write_text(f"{head}{BEGIN}\n{stamp}\n\n{table}\n{END}{tail}")
        print(f"Updated {DOC.relative_to(ROOT)}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
