# CLI UX Patterns

Terminal detection, signal handling, shell completions,
and progressive enhancement for Go CLIs.

## 1. TTY Detection

### Detect Interactive Terminal

```go
package ui

import (
	"os"

	"golang.org/x/term"
)

func StdoutIsTerminal() bool {
	return term.IsTerminal(int(os.Stdout.Fd()))
}

func StdinIsTerminal() bool {
	return term.IsTerminal(int(os.Stdin.Fd()))
}

func StderrIsTerminal() bool {
	return term.IsTerminal(int(os.Stderr.Fd()))
}
```

Use these checks to decide whether to prompt or animate. For
colour, let Lip Gloss decide (see `go-cli.md`, "Styled Output").

### Interactive vs Non-Interactive Mode

```go
package cmd

import (
	"fmt"
	"os"

	"charm.land/huh/v2"
	"github.com/spf13/cobra"
	"myctl/ui"
)

var createCmd = &cobra.Command{
	Use:   "create [name]",
	Short: "Create a resource",
	Args:  cobra.MaximumNArgs(1),
	RunE: func(
		cmd *cobra.Command, args []string,
	) error {
		name := ""
		if len(args) > 0 {
			name = args[0]
		}

		// Interactive mode: prompt if TTY and no args.
		if name == "" && ui.StdinIsTerminal() {
			err := huh.NewInput().
				Title("Resource name").
				Value(&name).
				Run()
			if err != nil {
				return err
			}
		}

		if name == "" {
			return fmt.Errorf(
				"name required (pass as argument " +
					"or run interactively)",
			)
		}

		fmt.Fprintf(os.Stderr, "Creating %s...\n", name)
		return nil
	},
}
```

## 2. Signal Handling

### Graceful Shutdown with Context

```go
package main

import (
	"context"
	"fmt"
	"os"
	"os/signal"
	"syscall"
)

func main() {
	ctx, cancel := signal.NotifyContext(
		context.Background(),
		syscall.SIGINT,
		syscall.SIGTERM,
	)
	defer cancel()

	if err := run(ctx); err != nil {
		if ctx.Err() != nil {
			fmt.Fprintln(os.Stderr, "interrupted")
			os.Exit(130) // 128 + SIGINT(2)
		}
		fmt.Fprintf(os.Stderr, "error: %v\n", err)
		os.Exit(1)
	}
}

func run(ctx context.Context) error {
	// Long-running work respects ctx cancellation.
	select {
	case <-ctx.Done():
		return ctx.Err()
	default:
		return nil
	}
}
```

### Signals in a Bubble Tea Program

Bubble Tea handles signals itself, so do not add a second handler
around it.

| Event | Result |
|-------|--------|
| Ctrl+C typed in the terminal | A `tea.KeyPressMsg`; `Update` must handle it |
| SIGINT from outside | `Run` returns `tea.ErrInterrupted` |
| SIGTERM | Quits normally, `Run` returns no error |
| `tea.WithContext` cancelled | Error wraps `tea.ErrProgramKilled` and the context error |

Return `tea.Interrupt` rather than `tea.Quit` when the user aborts,
so the command can exit 130 instead of reporting success.

## 3. Shell Completions

### Built-in Cobra Completions

```go
package cmd

import "github.com/spf13/cobra"

func init() {
	// Cobra generates completion commands automatically.
	// Users run:
	//   myctl completion bash > /etc/bash_completion.d/myctl
	//   myctl completion zsh > "${fpath[1]}/_myctl"
	//   myctl completion fish > ~/.config/fish/completions/myctl.fish
	//   myctl completion powershell > myctl.ps1
}
```

### Dynamic Completions

```go
package cmd

import "github.com/spf13/cobra"

var getCmd = &cobra.Command{
	Use:   "get <resource>",
	Short: "Get a resource by name",
	Args:  cobra.ExactArgs(1),
	ValidArgsFunction: func(
		cmd *cobra.Command,
		args []string,
		toComplete string,
	) ([]string, cobra.ShellCompDirective) {
		if len(args) != 0 {
			return nil,
				cobra.ShellCompDirectiveNoFileComp
		}
		// Fetch completions dynamically.
		names, err := fetchResourceNames(
			cmd.Context(),
		)
		if err != nil {
			return nil,
				cobra.ShellCompDirectiveError
		}
		return names,
			cobra.ShellCompDirectiveNoFileComp
	},
	RunE: runGet,
}
```

### Flag Value Completions

```go
package cmd

import "github.com/spf13/cobra"

func init() {
	createCmd.Flags().StringP(
		"env", "e", "",
		"target environment",
	)
	_ = createCmd.RegisterFlagCompletionFunc(
		"env",
		func(
			cmd *cobra.Command,
			args []string,
			toComplete string,
		) ([]string, cobra.ShellCompDirective) {
			return []string{
					"dev\tDevelopment",
					"staging\tStaging",
					"prod\tProduction",
				},
				cobra.ShellCompDirectiveNoFileComp
		},
	)
}
```

## 4. Progress Indicators

Draw on stderr so stdout stays clean. Ctrl+C cancels the work and
waits for it to stop; a second Ctrl+C leaves at once.

```go
package ui

import (
	"context"
	"fmt"
	"os"

	"charm.land/bubbles/v2/spinner"
	tea "charm.land/bubbletea/v2"
	"golang.org/x/term"
)

type workDoneMsg struct{ err error }

type spinnerModel struct {
	spinner   spinner.Model
	title     string
	work      tea.Cmd
	cancel    context.CancelFunc
	cancelled bool
	done      bool
	err       error
}

func RunWithSpinner(
	ctx context.Context,
	title string,
	work func(context.Context) error,
) error {
	if !term.IsTerminal(int(os.Stderr.Fd())) {
		fmt.Fprintf(os.Stderr, "%s...\n", title)
		return work(ctx)
	}

	ctx, cancel := context.WithCancel(ctx)
	defer cancel()

	final, err := tea.NewProgram(spinnerModel{
		spinner: spinner.New(spinner.WithSpinner(spinner.Dot)),
		title:   title,
		cancel:  cancel,
		work:    func() tea.Msg { return workDoneMsg{work(ctx)} },
	}, tea.WithOutput(os.Stderr)).Run()
	if err != nil {
		return err
	}
	return final.(spinnerModel).err
}

func (m spinnerModel) Init() tea.Cmd {
	return tea.Batch(m.spinner.Tick, m.work)
}

func (m spinnerModel) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	switch msg := msg.(type) {
	case workDoneMsg:
		m.done, m.err = true, msg.err
		return m, tea.Quit
	case tea.KeyPressMsg:
		if msg.String() != "ctrl+c" {
			return m, nil
		}
		if m.cancelled {
			return m, tea.Interrupt
		}
		m.cancelled, m.title = true, "Cancelling"
		m.cancel()
		return m, nil
	}
	var cmd tea.Cmd
	m.spinner, cmd = m.spinner.Update(msg)
	return m, cmd
}

func (m spinnerModel) View() tea.View {
	if m.done {
		return tea.NewView("")
	}
	return tea.NewView(m.spinner.View() + " " + m.title + "...")
}
```

When the total is known, use `charm.land/bubbles/v2/progress` with
the same structure.

## 5. Piped Input

### Read from Stdin or File

```go
package input

import (
	"bufio"
	"fmt"
	"io"
	"os"

	"golang.org/x/term"
)

func ReadInput(filename string) ([]byte, error) {
	if filename != "" && filename != "-" {
		return os.ReadFile(filename)
	}

	// Check if stdin has data (piped).
	if !term.IsTerminal(int(os.Stdin.Fd())) {
		return io.ReadAll(os.Stdin)
	}

	return nil, fmt.Errorf(
		"no input: pipe data or pass --file",
	)
}

func ReadLines(r io.Reader) ([]string, error) {
	var lines []string
	scanner := bufio.NewScanner(r)
	for scanner.Scan() {
		lines = append(lines, scanner.Text())
	}
	return lines, scanner.Err()
}
```

### Streaming Output

```go
package output

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"os"
)

func StreamJSON(items <-chan any, w io.Writer) error {
	bw := bufio.NewWriter(w)
	defer bw.Flush()

	enc := json.NewEncoder(bw)
	for item := range items {
		if err := enc.Encode(item); err != nil {
			return err
		}
	}
	return nil
}

func StreamLines(lines <-chan string) {
	bw := bufio.NewWriter(os.Stdout)
	defer bw.Flush()

	for line := range lines {
		fmt.Fprintln(bw, line)
	}
}
```

## 6. Colour Environment Variables

Lip Gloss printing already honours these. Handle them yourself only
for colour written another way.

| Variable | Effect |
|----------|--------|
| `NO_COLOR` | Disables colour; wins over `CLICOLOR_FORCE` |
| `CLICOLOR_FORCE` | Keeps colour when piped, for example in CI |
| `TERM=dumb` | No styling |

The library reads these as booleans, so `NO_COLOR=1` works and
`NO_COLOR=yes` does not.

## 7. Help Text

### Custom Help Template

```go
package cmd

import "github.com/spf13/cobra"

func init() {
	rootCmd.SetUsageTemplate(`Usage:
  {{.CommandPath}} [command] [flags]

{{if .HasAvailableSubCommands}}Commands:
{{range .Commands}}{{if .IsAvailableCommand}}  {{rpad .Name .NamePadding}} {{.Short}}
{{end}}{{end}}{{end}}
{{if .HasAvailableLocalFlags}}Flags:
{{.LocalFlags.FlagUsages | trimTrailingWhitespaces}}
{{end}}
{{if .HasAvailableInheritedFlags}}Global Flags:
{{.InheritedFlags.FlagUsages | trimTrailingWhitespaces}}
{{end}}
Use "{{.CommandPath}} [command] --help" for more info.
`)
}
```

### Example Annotations

```go
var deployCmd = &cobra.Command{
	Use:   "deploy <env>",
	Short: "Deploy to an environment",
	Example: `  # Deploy to staging
  myctl deploy staging

  # Deploy with dry run
  myctl deploy production --dry-run

  # Deploy specific version
  myctl deploy staging --version v1.2.3`,
	Args: cobra.ExactArgs(1),
	RunE: runDeploy,
}
```

## 8. Testing

### Test Commands without Running main()

```go
package cmd_test

import (
	"bytes"
	"testing"

	"myctl/cmd"
)

func TestListCommand(t *testing.T) {
	stdout := &bytes.Buffer{}
	stderr := &bytes.Buffer{}

	root := cmd.NewRootCmd()
	root.SetOut(stdout)
	root.SetErr(stderr)
	root.SetArgs([]string{"list", "--output", "json"})

	err := root.Execute()
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}

	if stdout.Len() == 0 {
		t.Error("expected output, got empty")
	}
}
```

### Test Interactive Models

Send messages to `Update` and check the resulting state. No
terminal needed.

```go
package ui

import (
	"context"
	"testing"

	"charm.land/bubbles/v2/spinner"
	tea "charm.land/bubbletea/v2"
)

func TestCtrlCCancelsWork(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	m := spinnerModel{spinner: spinner.New(), cancel: cancel}

	next, _ := m.Update(tea.KeyPressMsg{Code: 'c', Mod: tea.ModCtrl})

	if ctx.Err() == nil {
		t.Error("ctrl+c did not cancel the work context")
	}
	if !next.(spinnerModel).cancelled {
		t.Error("model does not show cancellation")
	}
}
```

### Golden File Tests for Output

```go
package output_test

import (
	"bytes"
	"os"
	"path/filepath"
	"testing"

	"myctl/output"
)

func TestPrintJSON(t *testing.T) {
	p := output.NewPrinter("json")
	buf := &bytes.Buffer{}
	p.SetWriter(buf)

	items := []output.Item{
		{Name: "foo", Status: "Running", Age: "2d"},
	}
	if err := p.Print(items); err != nil {
		t.Fatal(err)
	}

	golden := filepath.Join("testdata", "list.json")
	if os.Getenv("UPDATE_GOLDEN") != "" {
		os.WriteFile(golden, buf.Bytes(), 0644)
		return
	}

	expected, err := os.ReadFile(golden)
	if err != nil {
		t.Fatal(err)
	}
	if buf.String() != string(expected) {
		t.Errorf(
			"output mismatch:\ngot:\n%s\nwant:\n%s",
			buf.String(), expected,
		)
	}
}
```
