# Verifying a build on every flavor

Alpha builds carry in-game checks. `/rlf verify` runs them on the client you are logged into, with
nobody playing, and the results are read back over SSH from the saved variables. A plain run covers the
`core` steps and the `recent` ones; use `/rlf verify all` before a release, and a tag after a change
that touches one area. It is the same pass that fills the Verification table in a PR body. The command
is declared in `.claude/repo.json` (`verify`) and runs on LibGameTest-1.0's `NewVerify`.

## What `/rlf verify` runs

One runner suite named **Verify**, about a minute for `all`. Steps: the integration test, the config
test, the item probe, test rows with the edge audit and options render (all `core`), then highlight
styles and corner indicators, junk coin, quest and quest-starter highlights (`highlights`), summaries
and keep rows until dismissed (`rows`), secondary text on the same line (`text`), the icon skins
(`icons`), the Party Loot minimum quality (`party`), item loot from the chat line to the row (`items`:
public events, merging, gear and price lines, quest color, upgrades, sounds, quality filtering, test
mode), two frames with different Item Loot settings (icon, price and count, font sizes, junk coin,
sounds, options preview, a render time note), Money public events, two frames with different Money settings, their options preview and
two sound overrides (`money`), preview rows staying on their own frame (`rows`), currency gains
through the module's event handler, two frames with different Currency settings and deny lists,
their options preview and the Ethereal Strands click (`currency`), experience gains through the
module's event handler, two frames with different Experience settings and their options preview
(`experience`), travel points through the module's event handler, two frames with different Travel
Points settings and their options preview (`travelpoints`), money sound controls (`sound`).

| Command (own chat line each) | Meaning                                                             |
| ---------------------------- | ------------------------------------------------------------------- |
| `/rlf verify`                | `core` plus the steps tagged `recent`, then a Reload button.        |
| `/rlf verify all`            | Every step: the full regression.                                    |
| `/rlf verify icons text`     | `core` plus the steps with those tags (a mistyped tag is reported). |
| `/rlf verify list`           | Print the steps and their tags; runs nothing.                       |
| `/rlf verify noreload`       | Add to any of the above to skip the prompt; `/reload` to save.      |

- `recent` marks the steps written for the release being verified. When that release ships, drop the
  tag from them: they stay under their area tag and `all`.
- Check what ran and what was skipped before reading a pass as full. `deck.py results` shows only
  counts, failures and notes: an errored or timed-out step is a failure there, and a note says how
  many steps ran. Skip reasons are in the saved suite's `selection`:

  ```bash
  deck.py log --flavor <name> --path global.testResults.Verify.selection.skipped --limit 0
  ```

  `selection.notRun` lists the steps the words left out. In game, `/rlf results` then **Copy text**
  shows the skips too. `0 of 0 entries match` means none were saved.

- It only exists in alpha builds (`--@alpha@` block, `GameTesting/VerifyAll.lua`).
- The run ends with LibGameTest's **Reload** button; click it to save the results.
- LibGameTest-1.0 is pinned to a commit in `.pkgmeta`; move the pin to pick up a library change.
- A step that errors is recorded and the run continues; every setting the run changes is put back.
- It cannot judge how a row looks or how a sound sounds. Check those by eye on one flavor.
- To add a check, register it with `step(name, tags, run)` in `VerifyAll.lua`. Assert through the
  step's context (`t:check`, `t:isTrue`, `t:note`) and change settings with `t.undo:set`. A step ends
  at `t:done()` (`runScenario` calls it for you) and times out after 25 seconds. The fourth argument
  `{ sync = true }` ends it when `run` returns instead; `{ timeout = n }` changes the limit.
  Hard-coded strings in that file need a trailing `-- nocheck` for `check_translations`.

## What each feature PR adds (`public-api` epic)

- Add verify steps for the PR's own changes, tagged with their area and `recent`.
- Drive the module's own entry point (an event handler, `OnItemReadyToShow`) where practical, so the
  module-to-row path is covered.
- Record calls to a service (sound, a message listener) with a stand-in set through `t.undo:set`,
  and leave no made-up data behind.
- Where a client lacks an item, API or atlas, `t:skip(name, reason)` instead of failing.
- List as manual in the PR only what a script cannot check.

## The per-flavor flow

Needs the device set up (`/wow-dev:deck-setup`). Run `deck.py` as in `/wow-dev:flavor-verify`.

1. Record the start time (`date -u +%Y-%m-%dT%H:%M:%SZ`), then `deck.py status` and
   `deck.py deploy --flavors <list>`. Clients should be closed; a changed TOC or XML file list needs a full restart.
2. One flavor at a time, the user: launches it, logs in, types `/rlf verify all`, waits about a minute,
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
