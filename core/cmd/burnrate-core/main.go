// burnrate-core parses local Claude Code, Codex, Antigravity and Gemini CLI logs and reports
// token usage, estimated API cost and active time. See docs/API.md.
package main

import (
	"bufio"
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/engine"
	"github.com/kutluhangil/Burnrate/core/internal/paths"
	"github.com/kutluhangil/Burnrate/core/internal/quota"
	"github.com/kutluhangil/Burnrate/core/internal/report"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
	"github.com/kutluhangil/Burnrate/core/internal/sources/antigravity"
	"github.com/kutluhangil/Burnrate/core/internal/sources/claude"
	"github.com/kutluhangil/Burnrate/core/internal/sources/codex"
	"github.com/kutluhangil/Burnrate/core/internal/sources/gemini"
)

// version is set at build time with -ldflags "-X main.version=…".
var version = "dev"

const usage = `usage: burnrate-core <command> [flags]

commands:
  json      print one snapshot as JSON and exit
  summary   print a table of today, week, month, year and all
  watch     stream snapshot, activity, done and error events as NDJSON
  quota     print the subscription limits once (see --quotas) and exit
  version   print the version

flags:
  --offline          no network: no price list, no exchange rates
  --no-fx            do not download exchange rates (cached rates are still used)
  --quotas           watch: also report subscription limits every 15 minutes (reads the
                     sign-in Claude Code and Codex stored, read-only; runs "agy -p /usage")
  --rescan           forget the ledger and read every log again
  --disable a,b      skip providers (claude, codex, antigravity, gemini)
  --days N           summary only: add a row for the last N days
  --exit-on-eof      watch only: stop when standard input closes (the app's pipe)
`

func main() {
	os.Exit(run(os.Args[1:], os.Stdin, os.Stdout, os.Stderr))
}

func run(args []string, stdin io.Reader, stdout, stderr io.Writer) int {
	if len(args) == 0 {
		fmt.Fprint(stderr, usage)
		return 2
	}
	cmd := args[0]
	fs := flag.NewFlagSet(cmd, flag.ContinueOnError)
	fs.SetOutput(stderr)
	fs.Usage = func() { fmt.Fprint(stderr, usage) }
	offline := fs.Bool("offline", false, "")
	noFX := fs.Bool("no-fx", false, "")
	quotas := fs.Bool("quotas", false, "")
	rescan := fs.Bool("rescan", false, "")
	disable := fs.String("disable", "", "")
	days := fs.Int("days", 0, "")
	exitOnEOF := fs.Bool("exit-on-eof", false, "")
	switch cmd {
	case "version":
		fmt.Fprintln(stdout, version)
		return 0
	case "quota":
		if err := fs.Parse(args[1:]); err != nil {
			return 2
		}
		var r quota.Report
		if *offline {
			r = quota.Report{Type: "quota", FetchedAt: time.Now(), Providers: []quota.Provider{}}
		} else {
			r = quota.Fetch(context.Background(), filterFetchers(quota.Default(), splitList(*disable)), time.Now())
		}
		enc := json.NewEncoder(stdout)
		enc.SetIndent("", "  ")
		_ = enc.Encode(r)
		return 0
	case "json", "summary", "watch":
		if err := fs.Parse(args[1:]); err != nil {
			return 2
		}
	default:
		fmt.Fprint(stderr, usage)
		return 2
	}

	if err := paths.MigrateLegacy(); err != nil {
		fmt.Fprintln(stderr, "moving the UsageAI Bar folders:", err)
	}
	opt := engine.Options{
		LedgerPath: paths.Ledger(),
		CacheDir:   paths.CacheDir(),
		Online:     !*offline,
		Rates:      !*noFX,
		Rescan:     *rescan,
		Disabled:   splitList(*disable),
		Sources:    []sources.Source{claude.Default(), codex.Default(), antigravity.Default(), gemini.Default()},
	}
	if *quotas && cmd == "watch" && !*offline {
		opt.QuotaFetchers = filterFetchers(quota.Default(), opt.Disabled)
	}
	if cmd == "summary" {
		opt.Progress = func(done, total int) {
			if total > 20 && (done == total || done%25 == 0) {
				fmt.Fprintf(stderr, "\rreading logs %d/%d", done, total)
				if done == total {
					fmt.Fprint(stderr, "\r\033[K")
				}
			}
		}
	}
	e, errs := engine.Open(opt)
	for _, err := range errs {
		fmt.Fprintln(stderr, "burnrate-core:", err)
	}

	if cmd == "watch" {
		ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
		defer stop()
		if *exitOnEOF {
			go func() {
				_, _ = io.Copy(io.Discard, bufio.NewReader(stdin))
				stop()
			}()
		}
		if err := e.Watch(ctx, stdout); err != nil {
			fmt.Fprintln(stderr, "burnrate-core:", err)
			return 1
		}
		return 0
	}

	if err := e.ScanAll(); err != nil {
		fmt.Fprintln(stderr, "burnrate-core:", err)
	}
	snap := e.Snapshot()
	if cmd == "json" {
		if err := json.NewEncoder(stdout).Encode(snap); err != nil {
			fmt.Fprintln(stderr, "burnrate-core:", err)
			return 1
		}
		return 0
	}
	rows := report.Rows(snap)
	if *days > 0 {
		rows = append(rows, report.Row{Label: fmt.Sprintf("Last %dd", *days), Period: e.LastDays(*days)})
	}
	report.WriteSummary(stdout, rows, snap)
	return 0
}

func splitList(s string) []string {
	var out []string
	for _, p := range strings.Split(s, ",") {
		if p = strings.TrimSpace(p); p != "" {
			out = append(out, p)
		}
	}
	return out
}

func filterFetchers(fetchers []quota.Fetcher, disabled []string) []quota.Fetcher {
	if len(disabled) == 0 {
		return fetchers
	}
	skip := make(map[string]bool, len(disabled))
	for _, id := range disabled {
		skip[id] = true
	}
	out := make([]quota.Fetcher, 0, len(fetchers))
	for _, f := range fetchers {
		if !skip[f.ID()] {
			out = append(out, f)
		}
	}
	return out
}
