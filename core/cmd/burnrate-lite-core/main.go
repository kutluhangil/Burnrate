// burnrate-lite-core is the core of Burnrate Lite, the sandboxed App Store edition: `watch` alone,
// over the folders the user opened to the app. The subscription quota calls, the Docker reader and
// the status line hook are never linked in. The app names the folders with CLAUDE_CONFIG_DIR,
// CODEX_HOME, COPILOT_HOME and BURNRATE_GEMINI_DIR, Claude Code's state file (read for its limits
// alone) with BURNRATE_CLAUDE_CONFIG, and turns off every tool without one.
package main

import (
	"context"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
	"strings"
	"syscall"

	"github.com/kutluhangil/Burnrate/core/internal/engine"
	"github.com/kutluhangil/Burnrate/core/internal/forecast"
	"github.com/kutluhangil/Burnrate/core/internal/limits"
	"github.com/kutluhangil/Burnrate/core/internal/paths"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
	"github.com/kutluhangil/Burnrate/core/internal/sources/antigravity"
	"github.com/kutluhangil/Burnrate/core/internal/sources/claude"
	"github.com/kutluhangil/Burnrate/core/internal/sources/codex"
	"github.com/kutluhangil/Burnrate/core/internal/sources/copilot"
	"github.com/kutluhangil/Burnrate/core/internal/sources/gemini"
)

func main() {
	os.Exit(run(os.Args[1:], os.Stdin, os.Stdout, os.Stderr))
}

func run(args []string, stdin io.Reader, stdout, stderr io.Writer) int {
	fs := flag.NewFlagSet("watch", flag.ContinueOnError)
	fs.SetOutput(stderr)
	offline := fs.Bool("offline", false, "no price list and no exchange rates")
	noFX := fs.Bool("no-fx", false, "no exchange rates")
	disable := fs.String("disable", "", "providers to skip, comma-separated")
	plan := fs.String("plan", "", "estimate limits from a plan: claude=pro|max-5x|max-20x")
	exitOnEOF := fs.Bool("exit-on-eof", false, "stop when standard input closes")
	if len(args) == 0 || args[0] != "watch" {
		fmt.Fprintln(stderr, "usage: burnrate-lite-core watch [flags]")
		return 2
	}
	if err := fs.Parse(args[1:]); err != nil {
		return 2
	}
	e, errs := engine.Open(engine.Options{
		LedgerPath: paths.Ledger(),
		CacheDir:   paths.CacheDir(),
		Online:     !*offline,
		Rates:      !*noFX,
		Disabled:   strings.FieldsFunc(*disable, func(r rune) bool { return r == ',' }),
		Sources: []sources.Source{claude.Default(), codex.Default(), antigravity.Default(), gemini.Default(),
			copilot.Default()},
		Plans:  forecast.ParsePlans(*plan),
		Limits: limits.New(limits.Default("")),
	})
	for _, err := range errs {
		fmt.Fprintln(stderr, "burnrate-lite-core:", err)
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	if *exitOnEOF {
		go func() {
			_, _ = io.Copy(io.Discard, stdin)
			stop()
		}()
	}
	if err := e.Watch(ctx, stdout); err != nil {
		fmt.Fprintln(stderr, "burnrate-lite-core:", err)
		return 1
	}
	return 0
}
