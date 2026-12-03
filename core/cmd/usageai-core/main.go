// usageai-core parses local Claude Code, Codex and Antigravity logs and reports token usage,
// estimated API cost and active time. See docs/API.md.
package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"os"
	"time"

	"github.com/kutluhangil/UsageAI-Bar/core/internal/ledger"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/model"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/paths"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/pricing"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/report"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/scan"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/sources"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/sources/antigravity"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/sources/claude"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/sources/codex"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/sources/gemini"
)

// version is set at build time with -ldflags "-X main.version=…".
var version = "dev"

const usage = `usage: usageai-core <command> [flags]

commands:
  json      print one snapshot as JSON and exit
  summary   print a table of today, week, month, year and all
  watch     stream snapshot and activity events as NDJSON
  version   print the version

flags (json, summary):
  --offline   do not refresh prices from models.dev
  --rescan    forget the ledger and read every log again
  --days N    summary only: add a row for the last N days
`

func main() {
	os.Exit(run(os.Args[1:], os.Stdout, os.Stderr))
}

func run(args []string, stdout, stderr io.Writer) int {
	if len(args) == 0 {
		fmt.Fprint(stderr, usage)
		return 2
	}
	cmd := args[0]
	fs := flag.NewFlagSet(cmd, flag.ContinueOnError)
	fs.SetOutput(stderr)
	offline := fs.Bool("offline", false, "")
	rescan := fs.Bool("rescan", false, "")
	days := fs.Int("days", 0, "")
	switch cmd {
	case "version":
		fmt.Fprintln(stdout, version)
		return 0
	case "json", "summary":
		if err := fs.Parse(args[1:]); err != nil {
			return 2
		}
	case "watch":
		fmt.Fprintln(stderr, "usageai-core: watch is not implemented yet")
		return 1
	default:
		fmt.Fprint(stderr, usage)
		return 2
	}

	snap, l, cat, err := refresh(!*offline, *rescan, cmd == "summary", stderr)
	if err != nil {
		fmt.Fprintln(stderr, "usageai-core:", err)
	}
	if cmd == "json" {
		if err := json.NewEncoder(stdout).Encode(snap); err != nil {
			fmt.Fprintln(stderr, "usageai-core:", err)
			return 1
		}
		return 0
	}
	rows := report.Rows(snap)
	if *days > 0 {
		now := time.Now().In(l.Location())
		start := now.AddDate(0, 0, -(*days - 1)).Format(time.DateOnly)
		rows = append(rows, report.Row{Label: fmt.Sprintf("Last %dd", *days),
			Period: report.Range(l, cat, start, now.Format(time.DateOnly))})
	}
	report.WriteSummary(stdout, rows, snap)
	return 0
}

// refresh loads the ledger and prices, reads new log data, saves and reports.
func refresh(online, rescan, showProgress bool, stderr io.Writer) (model.Snapshot, *ledger.Ledger, *pricing.Catalog, error) {
	loc := time.Local
	path := paths.Ledger()
	l, _, loadErr := ledger.Load(path, loc)
	if rescan {
		l = ledger.New(loc)
	}
	cat, priceErr := pricing.Load(context.Background(), paths.CacheDir(), online)
	if priceErr != nil {
		fmt.Fprintln(stderr, "usageai-core:", priceErr)
	}
	var progress scan.Progress
	if showProgress {
		progress = func(done, total int) {
			if total > 20 && (done == total || done%25 == 0) {
				fmt.Fprintf(stderr, "\rreading logs %d/%d", done, total)
				if done == total {
					fmt.Fprintln(stderr)
				}
			}
		}
	}
	if scan.Run(l, []sources.Source{claude.Default(), codex.Default(), antigravity.Default(), gemini.Default()}, progress) > 0 {
		if err := l.Save(path); err != nil {
			return report.Build(l, cat, time.Now()), l, cat, err
		}
	}
	return report.Build(l, cat, time.Now()), l, cat, loadErr
}
