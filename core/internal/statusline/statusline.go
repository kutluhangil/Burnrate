// Package statusline is Burnrate's Claude Code status line hook. Claude Code pipes its status
// line command a JSON payload that holds the subscription's rate_limits; the hook keeps those
// readings (nothing else) and then runs the command the user had before, with the same input,
// so their status line keeps working.
//
// The hook is installed only when the user clicks Allow. Install backs up settings.json, changes
// only its statusLine key and records what was there; Uninstall puts it back exactly.
package statusline

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/limits"
	"github.com/kutluhangil/Burnrate/core/internal/paths"
)

// Paths are the files the hook touches.
type Paths struct {
	Settings string // Claude Code's settings.json
	State    string // the kept readings
	Record   string // what Install changed, for Uninstall and for chaining
	Backup   string // settings.json as it was before Install
}

// DefaultPaths honours CLAUDE_CONFIG_DIR like Claude Code does.
func DefaultPaths() Paths {
	dir, _, _ := strings.Cut(os.Getenv("CLAUDE_CONFIG_DIR"), ",") // the first, as Claude Code does
	if dir = strings.TrimSpace(dir); dir == "" {
		home, _ := os.UserHomeDir()
		dir = filepath.Join(home, ".claude")
	}
	data := paths.DataDir()
	return Paths{
		Settings: filepath.Join(dir, "settings.json"),
		State:    StateFile(),
		Record:   filepath.Join(data, "statusline-install.json"),
		Backup:   filepath.Join(data, "claude-settings.backup.json"),
	}
}

// StateFile is where the hook keeps its readings; the limits reader reads it.
func StateFile() string { return filepath.Join(paths.DataDir(), "statusline.json") }

// record is what Install changed.
type record struct {
	Settings string          `json:"settings"`
	Existed  bool            `json:"existed"`  // settings.json was there before
	Previous json.RawMessage `json:"previous"` // the statusLine value before, null when none
	Written  string          `json:"written"`  // sha256 of the settings.json Install wrote
}

// Status is what the apps show next to the Allow button.
type Status struct {
	Installed bool       `json:"installed"`
	Settings  string     `json:"settings"`
	Chained   bool       `json:"chained"`       // the user's own status line runs behind the hook
	Other     bool       `json:"other_command"` // another status line is set (it will be chained)
	ReadingAt *time.Time `json:"reading_at"`    // the last time the hook learned something
}

const (
	maxPayload   = 4 << 20
	chainTimeout = 10 * time.Second
	// chainEnv marks the commands the hook starts. Another tool may take the status line back
	// and run Burnrate as its own "next" command while Burnrate still chains to that tool: a hook
	// that finds the mark is inside its own chain and stops there instead of looping forever.
	chainEnv = "BURNRATE_STATUSLINE_CHAIN"
)

// Hook keeps the payload's rate limits and runs the previous status line command.
func Hook(p Paths, stdin io.Reader, stdout, stderr io.Writer, now time.Time) int {
	payload, _ := io.ReadAll(io.LimitReader(stdin, maxPayload))
	if next, changed := limits.Merge(limits.ReadStatusLine(p.State), payload, now); changed {
		_ = limits.WriteStatusLine(p.State, next)
	}
	if os.Getenv(chainEnv) != "" {
		return 0
	}
	prev := chainTarget(p)
	if prev == "" {
		return 0
	}
	ctx, cancel := context.WithTimeout(context.Background(), chainTimeout)
	defer cancel()
	cmd := shell(ctx, prev)
	cmd.Stdin, cmd.Stdout, cmd.Stderr = bytes.NewReader(payload), stdout, stderr
	cmd.Env = append(os.Environ(), chainEnv+"=1")
	cmd.WaitDelay = time.Second
	endWholeTree(cmd)
	if err := cmd.Run(); err != nil {
		var exit *exec.ExitError
		if errors.As(err, &exit) {
			return exit.ExitCode()
		}
		fmt.Fprintln(stderr, "burnrate status line:", err)
		return 1
	}
	return 0
}

// Command is the status line command that runs this binary as the hook.
func Command(exe string) string {
	if runtime.GOOS == "windows" {
		return `"` + exe + `" statusline`
	}
	return "'" + strings.ReplaceAll(exe, "'", `'\''`) + "' statusline"
}

func isOurs(command string) bool {
	c := strings.TrimSpace(command)
	return strings.Contains(c, "burnrate-core") && strings.HasSuffix(c, " statusline")
}

// Install points Claude Code's status line at command, keeping the previous one to chain.
func Install(p Paths, command string) error {
	data, err := os.ReadFile(p.Settings)
	existed := err == nil
	if err != nil && !errors.Is(err, fs.ErrNotExist) {
		return err
	}
	obj, err := parseObject(data)
	if err != nil {
		return fmt.Errorf("%s is not valid JSON; it was left as it is", p.Settings)
	}
	prev, hasPrev := obj.get("statusLine")
	if hasPrev && isOurs(commandOf(prev)) {
		return nil
	}
	line := object{}
	if hasPrev {
		if o, err := parseObject(prev); err == nil {
			line = o // keep padding and the like
		}
	}
	line = line.set("type", json.RawMessage(`"command"`))
	quoted, _ := json.Marshal(command)
	line = line.set("command", quoted)
	out := obj.set("statusLine", compact(line.encode())).encode()

	rec := record{Settings: p.Settings, Existed: existed, Previous: json.RawMessage("null"), Written: digest(out)}
	if hasPrev {
		rec.Previous = prev
	}
	if existed {
		if err := writeFile(p.Backup, data, 0o600); err != nil {
			return err
		}
	}
	recJSON, _ := json.MarshalIndent(rec, "", "  ")
	if err := writeFile(p.Record, recJSON, 0o600); err != nil {
		return err
	}
	mode := fs.FileMode(0o644)
	if info, err := os.Stat(p.Settings); err == nil {
		mode = info.Mode().Perm()
	}
	return writeFile(p.Settings, out, mode)
}

// Uninstall restores the status line Install replaced. When settings.json is still exactly what
// Install wrote, the backup comes back byte for byte; otherwise only the statusLine key is put
// back, and only if it is still the hook. The kept readings go too.
func Uninstall(p Paths) error {
	defer func() {
		_ = os.Remove(p.Record)
		_ = os.Remove(p.Backup)
		_ = os.Remove(p.State)
	}()
	cur, err := os.ReadFile(p.Settings)
	if errors.Is(err, fs.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	mode := fs.FileMode(0o644)
	if info, err := os.Stat(p.Settings); err == nil {
		mode = info.Mode().Perm()
	}
	rec, hasRec := readRecord(p)
	if hasRec && digest(cur) == rec.Written {
		if !rec.Existed {
			return os.Remove(p.Settings)
		}
		if backup, err := os.ReadFile(p.Backup); err == nil {
			return writeFile(p.Settings, backup, mode)
		}
	}
	obj, err := parseObject(cur)
	if err != nil {
		return fmt.Errorf("%s is not valid JSON; it was left as it is", p.Settings)
	}
	line, ok := obj.get("statusLine")
	if !ok || !isOurs(commandOf(line)) {
		return nil
	}
	if hasRec && len(rec.Previous) > 0 && string(rec.Previous) != "null" {
		obj = obj.set("statusLine", rec.Previous)
	} else {
		obj = obj.del("statusLine")
	}
	return writeFile(p.Settings, obj.encode(), mode)
}

// Check reports whether the hook is installed.
func Check(p Paths) Status {
	s := Status{Settings: p.Settings}
	if data, err := os.ReadFile(p.Settings); err == nil {
		if obj, err := parseObject(data); err == nil {
			if line, ok := obj.get("statusLine"); ok {
				cmd := commandOf(line)
				s.Installed = isOurs(cmd)
				s.Other = !s.Installed && cmd != ""
			}
		}
	}
	s.Chained = s.Installed && previousCommand(p) != ""
	if st := limits.ReadStatusLine(p.State); !st.At.IsZero() {
		at := st.At
		s.ReadingAt = &at
	}
	return s
}

// chainTarget is the command to run after the hook: the previous status line, but only while the
// hook still owns Claude Code's status line. When another tool has taken it over and calls the
// hook itself, running "the previous one" would call that tool again.
func chainTarget(p Paths) string {
	data, err := os.ReadFile(p.Settings)
	if err != nil {
		return ""
	}
	obj, err := parseObject(data)
	if err != nil {
		return ""
	}
	if line, ok := obj.get("statusLine"); !ok || !isOurs(commandOf(line)) {
		return ""
	}
	return previousCommand(p)
}

func previousCommand(p Paths) string {
	rec, ok := readRecord(p)
	if !ok {
		return ""
	}
	if cmd := commandOf(rec.Previous); !isOurs(cmd) {
		return cmd
	}
	return ""
}

func readRecord(p Paths) (record, bool) {
	var rec record
	data, err := os.ReadFile(p.Record)
	if err != nil || json.Unmarshal(data, &rec) != nil {
		return record{}, false
	}
	return rec, true
}

// commandOf returns the command of a statusLine value of type command.
func commandOf(raw json.RawMessage) string {
	var v struct {
		Type    string `json:"type"`
		Command string `json:"command"`
	}
	if json.Unmarshal(raw, &v) != nil || v.Type != "command" {
		return ""
	}
	return v.Command
}

func shell(ctx context.Context, command string) *exec.Cmd {
	if runtime.GOOS == "windows" {
		return exec.CommandContext(ctx, "cmd", "/C", command)
	}
	return exec.CommandContext(ctx, "/bin/sh", "-c", command)
}

func compact(data []byte) json.RawMessage {
	var b bytes.Buffer
	if json.Compact(&b, data) != nil {
		return data
	}
	return b.Bytes()
}

func digest(data []byte) string {
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])
}

// writeFile replaces path atomically.
func writeFile(path string, data []byte, mode fs.FileMode) error {
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return err
	}
	tmp, err := os.CreateTemp(dir, ".burnrate-*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if _, err := tmp.Write(data); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Chmod(mode); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmp.Name(), path)
}
