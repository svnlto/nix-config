---
paths:
  - "common/claude-code/**"
---

# Claude Code Integration

Located in `common/claude-code/`, managed via `default.nix`:

- **Settings**: `settings.json` (writable out-of-store symlink) — also
  holds the hook definitions. A `strip-automode` git clean filter
  (`.gitattributes` + `common/git`) drops the runtime-written `autoMode`
  block on stage so it never reaches this public repo — but only once
  `home-manager` has installed the filter config, so a fresh checkout
  before the first switch has no guard
- **Theme**: `custom:system`, because `auto` cannot use `dark-ansi` for
  dark. On macOS the `claude-theme` launchd agent rewrites
  `~/.claude/themes/system.json` on appearance changes (`light` or
  `dark-ansi`) and open sessions reload it; Linux gets a fixed
  `dark-ansi` file. Picking a theme in `/theme` overwrites the setting
- **Notifications**: `preferredNotifChannel` stays `ghostty` although the
  terminal is Rex: Rex shows that channel's OSC 777 notifications, and
  `auto` sends nothing in terminals it does not recognise
- **Skills**: merged by `default.nix` (`selectedSkills`) from upstream
  flake inputs plus local `skills/`, auto-invoked by description match.
  They are linked file by file into a real `~/.claude/skills`, so tools
  can add their own skill there: Rex's comes from `rex skill setup`, run
  once per host, not from Nix
- **Global CLAUDE.md**: user preferences (writable out-of-store symlink)

Upstream skill sources are `flake = false` inputs (`cc-*` in
`flake.nix`), so their revs and hashes live in `flake.lock` and bump via
`nix flake update` / Renovate rather than drifting as inline
`fetchFromGitHub` pins. The one exception: global MCP
servers are jq-deep-merged into `~/.claude.json` by the
`claudeUserMcpServers` activation script, since Claude Code reads global
MCP definitions only from that file's top-level `mcpServers` key, never
from `settings.json`.

## Skill & Agent Evals

Three tiers guard `common/claude-code/{skills,agents}` — see
`common/claude-code/eval/README.md`. An agent binding to a skill merged
from a flake input must be added to `KNOWN_EXTERNAL_SKILLS` in
`eval/lint-skills.py` or the pre-commit lint fails.
