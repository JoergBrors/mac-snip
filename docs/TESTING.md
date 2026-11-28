# Testing

`make test` runs unit and integration tests. They use mocks or private resources and need no Screen Recording
permission. `make uitest` runs the GUI launch test on a logged-in Mac (not part of CI).
Current results are recorded in [IMPLEMENTATION_STATUS.md](../IMPLEMENTATION_STATUS.md).

## Manual integration checklist

Install with `make install`, grant permission, then record results here.

| # | Check | Result |
| --- | --- | --- |
| 1 | ⌃⌥W capture while Safari is active | not run |
| 2 | ⌃⌥W capture while VS Code is active | not run |
| 3 | ⌃⌥W capture while Microsoft Teams is active | not run |
| 4 | Paste into Microsoft Word | not run |
| 5 | Paste into Microsoft Outlook | not run |
| 6 | Context menu with 5 s delay | not run |
| 7 | Tooltip with 3 s delay | not run |
| 8 | Selection overlay absent from image | not run |
| 9 | Countdown panel absent from image | not run |
| 10 | Capture on external monitor | not run |
| 11 | Capture across two monitors | not run |
| 12 | Retina plus non-Retina displays | not run |
| 13 | Escape cancels selection | not run |
| 14 | Cancel during countdown (menu and ⌃⌥W) | not run |
| 15 | Change screenshot folder | not run |
| 16 | Settings persist after restart | not run |
| 17 | Disconnect target monitor during countdown | not run |
| 18 | Revoke Screen Recording permission | not run |
| 19 | Disconnect storage drive | not run |
| 20 | Launch at login | not run |
| 21 | Window capture with and without shadow | not run |
| 22 | Paste into Slack, a browser and Preview | not run |
