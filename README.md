<h1 align="center">claude-toolbox</h1>

<p align="center">
  <img src="toolbox-pictures/pixel_character_white_bg.gif" alt="Claude toolbox pixel character" width="180" />
</p>

A lightweight Claude Code status line setup that shows live usage, cost, context usage, and git state directly in your terminal UI.
This repository is also a growing toolbox: over time, it may include additional Claude-related tools, scripts, and workflow tricks.

![Claude status bar screenshot](toolbox-pictures/claude-status-bar.png)

## Features

- Shows active Claude model name.
- Displays running session cost in USD with color thresholds.
- Renders context window usage (`ctx`) as a visual bar.
- Shows 5-hour and 7-day OAuth utilization bars with reset timers.
- Displays git branch plus staged (`+`) and modified (`~`) file counts.
- Uses short-term caching to reduce API calls.

## Project Structure

- `.claude/settings.json` configures Claude Code to run the custom status line command.
- `.claude/statusline.sh` builds and prints the full status line.
- `toolbox-pictures/claude-status-bar.png` is the screenshot used in this README.

## Requirements

For Windows, run Claude Code with **Git Bash** (or another bash-compatible shell) so the script works as expected.

Required tools:

- `bash`
- `jq`
- `curl`
- `python` (for time parsing)
- `git` (optional but required for git status segment)

## Setup

1. Clone this repository.
2. Ensure `.claude/settings.json` contains:

```json
{
  "statusLine": {
    "type": "command",
    "command": "bash .claude/statusline.sh",
    "padding": 0
  }
}
```

3. Make sure the script is executable in environments that require it:

```bash
chmod +x .claude/statusline.sh
```

4. Start Claude Code from the project directory.

## Status Line Segments

Example output shape:

```text
Sonnet 4.6 | $0.000 | ctx ███░░░░░ 35% | 5h █░░░░░░░ 7% (↺4h 10m) | 7d ████░░░░ 51% (↺2d 8h) ⎇ main +2 ~5
```

Meaning of each part:

- **Model**: current Claude model display name.
- **Cost**: current total session cost.
- **ctx**: context window usage percentage.
- **5h / 7d**: Anthropic OAuth utilization windows.
- **(↺...)**: estimated time until each usage window resets.
- **⎇ branch +N ~M**: git branch, staged files, modified files.

## How It Works

`statusline.sh` reads structured JSON from Claude Code stdin, extracts core fields with `jq`, fetches OAuth usage from the Anthropic API (cached for 60 seconds), and formats all metrics into a single colored line.

The script also checks the current git repo and appends branch/change info when available.

## Customization

You can edit `.claude/statusline.sh` to tune behavior:

- **Bar width**: change `width=8` in `make_bar()`.
- **Color thresholds**: adjust percentage cutoffs in `make_bar()` and cost cutoffs in the cost section.
- **Cache duration**: change `CACHE_AGE=60`.
- **Usage labels**: modify `FIVE_LABEL` and `SEVEN_LABEL` formatting.
- **Git segment**: customize symbols or counts in the git block.

## Notes

- The script reads OAuth credentials from `$HOME/.claude/.credentials.json`.
- If usage data is unavailable, usage bars fall back to `0%`.
- If not in a git repo, the git segment is omitted automatically.
