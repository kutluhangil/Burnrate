package main

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"sync"
	"time"
)

// snapshot holds the fields the Go side reads; the window gets the core's JSON unchanged.
type snapshot struct {
	Scan struct {
		State string `json:"state"`
	} `json:"scan"`
	Periods map[string]struct {
		Start  string  `json:"start"`
		Cost   float64 `json:"cost"`
		Tokens struct {
			Total int64 `json:"total"`
		} `json:"tokens"`
	} `json:"periods"`
	Daily []struct {
		Date      string `json:"date"`
		Providers map[string]struct {
			Cost    float64 `json:"cost"`
			Tokens  int64   `json:"tokens"`
			ActiveS int64   `json:"active_s"`
		} `json:"providers"`
	} `json:"daily"`
	FX *struct {
		Rates map[string]float64 `json:"rates"`
	} `json:"fx"`
	Limits []limitReading `json:"limits"`
}

type session struct {
	Provider    string    `json:"provider"`
	Project     string    `json:"project"`
	State       string    `json:"state"`
	StartedAt   time.Time `json:"started_at"`
	LastEventAt time.Time `json:"last_event_at"`
	Branch      string    `json:"branch,omitempty"`
	Client      string    `json:"client,omitempty"`
}

type event struct {
	Type      string          `json:"type"`
	Sessions  []session       `json:"sessions"`
	Provider  string          `json:"provider"`
	DurationS int             `json:"duration_s"`
	Source    string          `json:"source"`
	Message   string          `json:"message"`
	raw       json.RawMessage `json:"-"`
}

// coreHandler receives the core's events on the core's reader goroutine.
type coreHandler interface {
	coreEvent(e event)
	coreFailed(err error)
}

// core runs `burnrate-core watch` as a child process with a pipe on standard input, so it saves
// its ledger and exits when the app goes away, and restarts it when it stops unexpectedly.
type core struct {
	binary  string
	handler coreHandler

	opMu   sync.Mutex
	mu     sync.Mutex
	cancel context.CancelFunc
	done   chan struct{}
}

// coreBinary finds burnrate-core: BURNRATE_CORE, then next to the app, then on PATH.
func coreBinary() string {
	if p := os.Getenv("BURNRATE_CORE"); p != "" {
		return p
	}
	name := "burnrate-core" + exeSuffix
	if exe, err := os.Executable(); err == nil {
		p := filepath.Join(filepath.Dir(exe), name)
		if _, err := os.Stat(p); err == nil {
			return p
		}
	}
	if p, err := exec.LookPath(name); err == nil {
		return p
	}
	return ""
}

var errNoCore = errors.New("burnrate-core was not found")

// start (re)starts the core with these flags.
func (c *core) start(flags []string) {
	c.opMu.Lock()
	defer c.opMu.Unlock()
	c.stopLocked()
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	c.mu.Lock()
	c.cancel, c.done = cancel, done
	c.mu.Unlock()
	go func() {
		defer close(done)
		c.loop(ctx, flags)
	}()
}

func (c *core) stop() {
	c.opMu.Lock()
	defer c.opMu.Unlock()
	c.stopLocked()
}

func (c *core) stopLocked() {
	c.mu.Lock()
	cancel, done := c.cancel, c.done
	c.cancel, c.done = nil, nil
	c.mu.Unlock()
	if cancel != nil {
		cancel()
		<-done
	}
}

func (c *core) loop(ctx context.Context, flags []string) {
	if c.binary == "" {
		c.handler.coreFailed(errNoCore)
		return
	}
	wait := time.Second
	for {
		began := time.Now()
		err := c.run(ctx, flags)
		if ctx.Err() != nil {
			return
		}
		if err != nil {
			c.handler.coreFailed(err)
		}
		if time.Since(began) > time.Minute {
			wait = time.Second
		}
		select {
		case <-ctx.Done():
			return
		case <-time.After(wait):
		}
		wait = min(wait*2, time.Minute)
	}
}

func (c *core) run(ctx context.Context, flags []string) error {
	cmd := exec.Command(c.binary, append([]string{"watch", "--exit-on-eof"}, flags...)...)
	hideConsole(cmd)
	stdin, err := cmd.StdinPipe()
	if err != nil {
		return err
	}
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		return err
	}
	if err := cmd.Start(); err != nil {
		return err
	}
	exited := make(chan struct{})
	go func() {
		select {
		case <-ctx.Done():
			_ = stdin.Close() // the core saves its ledger and exits
			select {
			case <-exited:
			case <-time.After(5 * time.Second):
				_ = cmd.Process.Kill()
			}
		case <-exited:
		}
	}()
	readEvents(stdout, c.handler.coreEvent)
	err = cmd.Wait()
	close(exited)
	return err
}

// readEvents decodes one JSON object per line; a line that is not an event is skipped.
func readEvents(r io.Reader, emit func(event)) {
	sc := bufio.NewScanner(r)
	sc.Buffer(make([]byte, 0, 1<<20), 64<<20)
	for sc.Scan() {
		line := sc.Bytes()
		var e event
		if json.Unmarshal(line, &e) != nil || e.Type == "" {
			continue
		}
		e.raw = append(json.RawMessage(nil), line...)
		emit(e)
	}
}
