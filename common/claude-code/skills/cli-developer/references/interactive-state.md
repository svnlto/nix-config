# Interactive State

Failures that appear once an interactive command talks to a slow
network, writes remote state, or shows text it did not create.

Adapted in part from the `tui-design` skill in
<https://github.com/hyperb1iss/hyperskills> (MIT).

## Failure Modes

| Failure | Response |
|---------|----------|
| Search A finishes after search B and replaces its results | Number each request; drop results that are not from the latest |
| A refresh moves rows and the cursor lands on another item | Track the selected item's ID, not its index |
| A view closes while its work still runs | Cancel the work, and ignore results that arrive later |
| The user cancels a write the server may already have applied | Say the outcome is unknown, then read the real state back |
| Enter pressed twice submits twice | Keep the pending operation in the model; refuse another until it ends |
| The only record of an error is a message that disappears | Keep it reachable, in a log view or on stderr after exit |

## Drop Late Results

```go
package tui

import (
	"context"

	tea "charm.land/bubbletea/v2"
)

type Item struct{ ID, Name string }

type SearchFunc func(context.Context, string) ([]Item, error)

type resultsMsg struct {
	seq   int
	items []Item
	err   error
}

type Model struct {
	search   SearchFunc
	seq      int
	cancel   context.CancelFunc
	items    []Item
	selected string
	err      error
}

func (m Model) startSearch(query string) (Model, tea.Cmd) {
	if m.cancel != nil {
		m.cancel()
	}
	ctx, cancel := context.WithCancel(context.Background())
	m.seq++
	m.cancel = cancel
	seq, search := m.seq, m.search
	return m, func() tea.Msg {
		items, err := search(ctx, query)
		return resultsMsg{seq, items, err}
	}
}

func (m Model) applyResults(msg resultsMsg) Model {
	if msg.seq != m.seq {
		return m
	}
	m.items, m.err = msg.items, msg.err
	return m
}
```

Call `applyResults` from `Update` on `resultsMsg`. Cancelling alone
is not enough: the old request may already have finished.

## Clean Untrusted Text

File names, logs, branch names and API responses can contain escape
sequences that move the cursor, change the title or write to the
clipboard. `ansi.Strip` removes the sequences but leaves characters
such as a bare carriage return, which can overwrite the line.

```go
package tui

import (
	"strings"
	"unicode"

	"github.com/charmbracelet/x/ansi"
)

func cleanLine(s string) string {
	return strings.Map(func(r rune) rune {
		if unicode.IsControl(r) || unicode.Is(unicode.Bidi_Control, r) {
			return -1
		}
		return r
	}, ansi.Strip(s))
}
```

Clean before styling, or the styles are stripped too. This drops
tabs and newlines, so split multi-line text into lines first.
