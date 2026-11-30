# Verifying a build on every flavor

Alpha builds carry in-game checks. `/rlf verify` runs all of them on the client you are logged into,
with nobody playing, and the results are read back over SSH from the saved variables. Use it before
a release and after any change that touches flavor-specific API use. It is the same pass that fills
the Verification table in a PR body.

## What `/rlf verify` runs

One runner suite named **Verify**, about a minute long, 85 checks. Steps in order: the integration
test, the config test, the item probe, test rows with the edge audit, options render, highlight
styles and corner indicators, junk coin, quest and quest-starter highlights, summaries, keep rows
until dismissed, secondary text on the same line, the Party Loot minimum quality, money sound controls.

| Command (own chat line each) | Meaning                                                |
| ---------------------------- | ------------------------------------------------------ |
| `/rlf verify`                | Run it, then show a Reload button.                     |
| `/rlf verify noreload`       | Run it without the prompt; `/reload` yourself to save. |

- It only exists in alpha builds (`--@alpha@` block, `GameTesting/VerifyAll.lua`).
- **Reload is a button on purpose.** `ReloadUI` is protected and addon code may not call it; it works
  only from a click. Do not use `StaticPopup_Show` for the prompt: on a gamepad client it made
  Blizzard's popup code call a protected function and BugGrabber blamed the addon. The prompt is our own frame.
- A step that errors is recorded and the run continues; every setting the run changes is put back.
- It cannot judge how a row looks or how a sound sounds. Check those by eye on one flavor.
- To add a check, add a step to `buildSteps()` in `VerifyAll.lua`. Hard-coded strings in that file
  need a trailing `-- nocheck` for `check_translations`.

## The per-flavor flow

Needs the device set up (`/wow-dev:deck-setup`). Run `deck.py` as in `/wow-dev:flavor-verify`.

1. Record the start time (`date -u +%Y-%m-%dT%H:%M:%SZ`), then `deck.py status` and
   `deck.py deploy --flavors <list>`. Clients should be closed; a changed TOC or XML file list needs a full restart.
2. One flavor at a time, the user: launches it, logs in, types `/rlf verify`, waits about a minute,
   clicks **Reload**, and says which flavor it was.
3. Read it with `deck.py results --flavor <name> --quiet` (look at the suites **Verify**, **Smoke
   Test**, **Smoke Test: Items**, **Integration Test**) and `deck.py bugs --flavor <name> --since <start>`.
4. If a log-in item cache was cold, the Smoke Test count rises after the first logout (it skips
   `GetItemInfo` checks on uncached items). Re-read after the user exits the client when a note says
   "Item not cached".
5. When all flavors are done: `deck.py matrix --since <start>` should print `all clean`.

A result whose version differs from `deck.py status` for that flavor is stale: report it as stale.
Only mark a flavor verified after reading its saved results on the build you are checking.

## Recording it in a PR

Fill the Verification table in the PR body with `gh pr edit --body-file`, one row per flavor:

| Column                            | Source                                                                        |
| --------------------------------- | ----------------------------------------------------------------------------- |
| Build checked                     | the version string and interface number in the results                        |
| Smoke, Items, Integration, Verify | successes/failures per suite                                                  |
| Errors naming the addon           | the `bugs` count since the start time                                         |
| Notes                             | what did not run, e.g. Vendor not installed, no `GetAtlasInfo` on Classic Era |

## Known limits

- The Vendor path only has real items to evaluate on a flavor where Vendor is installed and the bags
  hold something it would sell. Say so in the notes column when it did not run with items.
- Classic Era has no `C_Texture.GetAtlasInfo`; atlas existence checks fall back and cannot answer.
