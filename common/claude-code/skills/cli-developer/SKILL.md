---
name: cli-developer
description: >-
  Go CLI development with Cobra: command hierarchies, flags, config, output
  formats, error handling and exit codes, shell completions, and Charm v2 for
  prompts and styled output (Huh, Lip Gloss, Glamour, spinners). Use when
  building or extending a Go CLI, adding subcommands such as doctor, setup or
  update, prompting for input, or fixing missing colours or piped output. Use
  for Go code that combines Cobra with a Bubble Tea UI. NOT for designing or
  reviewing how a terminal interface looks and behaves (layout, panels,
  keybindings, focus, colour scheme, rendering glitches): that is `tui-design`.
license: MIT
metadata:
  author: https://github.com/Jeffallan
  version: "3.0.0"
  domain: devops
  role: specialist
  scope: implementation
  output-format: code
  related-skills: tui-design, architecture-designer
---

# CLI Developer

## Core Workflow

1. **Analyze** — Understand user workflows, input sources
   (flags, env, config files), and output expectations
   (human vs machine)
2. **Design** — Plan command hierarchy, flag inheritance,
   and interaction patterns (interactive prompts vs
   non-interactive flags)
3. **Implement** — Build with Cobra for commands and Charm v2
   for prompts and styled output. For anything with layout,
   focus or keybindings, load the `tui-design` skill first
4. **Polish** — Add shell completions, error handling,
   help text, and TTY detection for graceful degradation
5. **Test** — Verify cross-platform (Windows, macOS,
   Linux), interactive and non-interactive modes, piped
   input/output, and signal handling

## Quick-Start Examples

### Cobra Root Command + Subcommand

```go
package main

import (
	"fmt"
	"os"

	"github.com/spf13/cobra"
)

var verbose bool

var rootCmd = &cobra.Command{
	Use:   "myctl",
	Short: "Manage resources from the terminal",
	PersistentPreRunE: func(
		cmd *cobra.Command, args []string,
	) error {
		// Shared setup: load config, init logger.
		return nil
	},
}

var listCmd = &cobra.Command{
	Use:   "list",
	Short: "List all resources",
	Args:  cobra.NoArgs,
	RunE: func(
		cmd *cobra.Command, args []string,
	) error {
		if verbose {
			fmt.Fprintln(os.Stderr, "fetching resources...")
		}
		fmt.Println("resource-1\nresource-2")
		return nil
	},
}

func init() {
	rootCmd.PersistentFlags().BoolVarP(
		&verbose, "verbose", "v", false,
		"enable verbose output",
	)
	rootCmd.AddCommand(listCmd)
}

func main() {
	if err := rootCmd.Execute(); err != nil {
		os.Exit(1)
	}
}
```

## Charm v2

Check `go.mod` first and match the major version in use. New code
uses v2; v1 and v2 packages do not mix in one program.

| Library | Import |
|---------|--------|
| Bubble Tea | `tea "charm.land/bubbletea/v2"` |
| Bubbles | `charm.land/bubbles/v2/<component>` |
| Lip Gloss | `charm.land/lipgloss/v2` |
| Huh | `charm.land/huh/v2` |
| Glamour | `charm.land/glamour/v2` |

v1 habits that break in v2:

- `View()` returns `tea.View`, built with `tea.NewView(s)`
- Key presses arrive as `tea.KeyPressMsg`; `tea.KeyMsg` also
  matches releases
- `tea.WithAltScreen()` is gone: set `v.AltScreen = true` on
  the view
- Component sizes are set with methods (`SetWidth`), not fields

The `tui-design` skill's Go reference covers the Bubble Tea and
Bubbles API in depth.

## Reference Guide

Load detailed guidance based on context:

| Topic | Reference | Load When |
|-------|-----------|-----------|
| Go CLI | `references/go-cli.md` | Cobra, Viper, Huh prompts, styled output, Markdown, version info |
| Design Patterns | `references/design-patterns.md` | Command hierarchy, config, output format |
| UX Patterns | `references/ux-patterns.md` | TTY detection, signals, completions, spinners, testing |
| Interactive State | `references/interactive-state.md` | Async results, cancelling writes, showing untrusted text |

## Constraints

### MUST DO

- Keep startup time under 50ms
- Support `--help` and `--version` flags
- Handle Ctrl+C gracefully via context
- Validate input early with `cobra.ExactArgs` / `cobra.NoArgs`
- Support both interactive and non-interactive modes
- Test cross-platform (Windows, macOS, Linux)
- Print styled text through `lipgloss.Println` or
  `lipgloss.Fprintln`, which adapt colour to the output
- Log diagnostics to stderr, not stdout

### MUST NOT DO

- Send styled strings through `fmt.Println`: v2 styles always
  contain colour codes, even when piped
- Hardcode paths — use `os.UserConfigDir()` and XDG
- Block the Bubble Tea update loop on network or file I/O —
  run it in a `tea.Cmd` instead
- Print file names, logs or API text to a terminal without
  stripping control characters
- Skip shell completions
- Mix stdout data with stderr diagnostics
