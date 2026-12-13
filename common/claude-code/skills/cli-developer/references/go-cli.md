# Go CLI Reference

Patterns for building Go CLIs with Cobra and Charm v2.

## 1. Cobra Command Structure

### Root Command with Config Loading

```go
package cmd

import (
	"fmt"
	"os"
	"path/filepath"

	"github.com/spf13/cobra"
	"github.com/spf13/viper"
)

var cfgFile string

var rootCmd = &cobra.Command{
	Use:   "myctl",
	Short: "Manage resources from the terminal",
	Long: `myctl is a CLI for managing cloud resources.

It supports interactive and non-interactive workflows,
shell completions, and machine-readable output.`,
	SilenceUsage:  true,
	SilenceErrors: true,
	PersistentPreRunE: func(
		cmd *cobra.Command, args []string,
	) error {
		return initConfig()
	},
}

func Execute() {
	if err := rootCmd.Execute(); err != nil {
		fmt.Fprintf(os.Stderr, "error: %v\n", err)
		os.Exit(1)
	}
}

func init() {
	rootCmd.PersistentFlags().StringVar(
		&cfgFile, "config", "",
		"config file (default $XDG_CONFIG_HOME/myctl/config.yaml)",
	)
	rootCmd.PersistentFlags().BoolP(
		"verbose", "v", false,
		"enable verbose output on stderr",
	)
	rootCmd.PersistentFlags().StringP(
		"output", "o", "text",
		"output format: text, json, yaml",
	)
}

func initConfig() error {
	if cfgFile != "" {
		viper.SetConfigFile(cfgFile)
	} else {
		configDir, err := os.UserConfigDir()
		if err != nil {
			return fmt.Errorf("config dir: %w", err)
		}
		viper.AddConfigPath(
			filepath.Join(configDir, "myctl"),
		)
		viper.SetConfigName("config")
		viper.SetConfigType("yaml")
	}

	viper.SetEnvPrefix("MYCTL")
	viper.AutomaticEnv()

	if err := viper.ReadInConfig(); err != nil {
		if _, ok := err.(viper.ConfigFileNotFoundError); !ok {
			return fmt.Errorf("config: %w", err)
		}
	}
	return nil
}
```

### Subcommand with Argument Validation

```go
package cmd

import (
	"context"
	"fmt"
	"os/signal"
	"syscall"

	"github.com/spf13/cobra"
)

var deleteCmd = &cobra.Command{
	Use:   "delete <resource-id>",
	Short: "Delete a resource by ID",
	Args:  cobra.ExactArgs(1),
	RunE: func(cmd *cobra.Command, args []string) error {
		ctx, cancel := signal.NotifyContext(
			cmd.Context(),
			syscall.SIGINT, syscall.SIGTERM,
		)
		defer cancel()

		force, _ := cmd.Flags().GetBool("force")
		return deleteResource(ctx, args[0], force)
	},
}

func init() {
	deleteCmd.Flags().BoolP(
		"force", "f", false,
		"skip confirmation prompt",
	)
	rootCmd.AddCommand(deleteCmd)
}

func deleteResource(
	ctx context.Context, id string, force bool,
) error {
	if !force {
		fmt.Printf("Delete %s? [y/N]: ", id)
		// Use Huh for interactive confirmation.
	}
	select {
	case <-ctx.Done():
		return ctx.Err()
	default:
		return nil // Proceed with deletion.
	}
}
```

### Command Groups

```go
func init() {
	rootCmd.AddGroup(
		&cobra.Group{ID: "core", Title: "Core Commands:"},
		&cobra.Group{ID: "admin", Title: "Admin Commands:"},
	)

	listCmd.GroupID = "core"
	getCmd.GroupID = "core"
	deleteCmd.GroupID = "admin"
	configCmd.GroupID = "admin"

	rootCmd.AddCommand(listCmd, getCmd, deleteCmd, configCmd)
}
```

## 2. Huh Prompts

Use Huh for questions with a bounded answer. Prompt only when
stdin is a terminal, and accept every answer as a flag too.
Cancelling returns `huh.ErrUserAborted`: exit without acting.

```go
package ui

import "charm.land/huh/v2"

func Confirm(prompt string) (bool, error) {
	var confirmed bool
	err := huh.NewConfirm().
		Title(prompt).
		Affirmative("Yes").
		Negative("No").
		Value(&confirmed).
		Run()
	return confirmed, err
}

type DeployConfig struct {
	Environment string
	Replicas    string
}

func RunDeployForm() (DeployConfig, error) {
	cfg := DeployConfig{Replicas: "3"}
	err := huh.NewForm(huh.NewGroup(
		huh.NewSelect[string]().
			Title("Environment").
			Options(huh.NewOptions("dev", "staging", "prod")...).
			Value(&cfg.Environment),
		huh.NewInput().
			Title("Replicas").
			Validate(huh.ValidateNotEmpty()).
			Value(&cfg.Replicas),
	)).Run()
	return cfg, err
}
```

## 3. Styled Output

Lip Gloss v2 styles are pure: `Render` always emits colour codes.
`lipgloss.Println` and `lipgloss.Fprintln` adapt them to the
output. They strip colour when piped and honour `NO_COLOR`,
`CLICOLOR_FORCE` and `TERM=dumb`.

```go
package ui

import (
	"os"

	"charm.land/lipgloss/v2"
)

var (
	TitleStyle   = lipgloss.NewStyle().Bold(true).Foreground(lipgloss.Color("205"))
	ErrorStyle   = lipgloss.NewStyle().Bold(true).Foreground(lipgloss.Color("196"))
	SuccessStyle = lipgloss.NewStyle().Foreground(lipgloss.Color("78"))
)

func PrintTitle(s string) {
	lipgloss.Println(TitleStyle.Render(s))
}

func PrintError(msg string) {
	lipgloss.Fprintln(os.Stderr, ErrorStyle.Render("error: "+msg))
}
```

## 4. Markdown with Glamour

Glamour v2 no longer detects the background, so pick the style.

```go
package ui

import (
	"os"

	"charm.land/glamour/v2"
	"charm.land/lipgloss/v2"
	"golang.org/x/term"
)

func PrintMarkdown(md string) error {
	fd := int(os.Stdout.Fd())
	if !term.IsTerminal(fd) {
		_, err := os.Stdout.WriteString(md)
		return err
	}

	width, _, err := term.GetSize(fd)
	if err != nil || width <= 0 {
		width = 80
	}
	style := "light"
	if lipgloss.HasDarkBackground(os.Stdin, os.Stdout) {
		style = "dark"
	}

	r, err := glamour.NewTermRenderer(
		glamour.WithStandardStyle(style),
		glamour.WithWordWrap(width),
	)
	if err != nil {
		return err
	}
	out, err := r.Render(md)
	if err != nil {
		return err
	}
	_, err = lipgloss.Print(out)
	return err
}
```

## 5. Version and Build Info

### Embed at Build Time

```go
package version

import (
	"fmt"
	"runtime"
)

var (
	Version = "dev"
	Commit  = "unknown"
	Date    = "unknown"
)

func Full() string {
	return fmt.Sprintf(
		"%s (commit: %s, built: %s, %s/%s)",
		Version, Commit, Date,
		runtime.GOOS, runtime.GOARCH,
	)
}
```

```makefile
VERSION ?= $(shell git describe --tags --always)
COMMIT  ?= $(shell git rev-parse --short HEAD)
DATE    ?= $(shell date -u +%Y-%m-%dT%H:%M:%SZ)
LDFLAGS := -s -w \
  -X myctl/version.Version=$(VERSION) \
  -X myctl/version.Commit=$(COMMIT) \
  -X myctl/version.Date=$(DATE)

build:
	go build -ldflags "$(LDFLAGS)" -o bin/myctl .
```

### Version Command

```go
package cmd

import (
	"fmt"

	"myctl/version"

	"github.com/spf13/cobra"
)

var versionCmd = &cobra.Command{
	Use:   "version",
	Short: "Print version information",
	Args:  cobra.NoArgs,
	Run: func(cmd *cobra.Command, args []string) {
		fmt.Println(version.Full())
	},
}

func init() {
	rootCmd.AddCommand(versionCmd)
}
```
