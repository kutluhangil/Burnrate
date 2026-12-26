package statusline

import (
	"bytes"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/limits"
)

const hookCmd = "'/Applications/Burnrate.app/Contents/Resources/burnrate-core' statusline"

func testPaths(t *testing.T) Paths {
	dir := t.TempDir()
	return Paths{
		Settings: filepath.Join(dir, "claude", "settings.json"),
		State:    filepath.Join(dir, "data", "statusline.json"),
		Record:   filepath.Join(dir, "data", "statusline-install.json"),
		Backup:   filepath.Join(dir, "data", "claude-settings.backup.json"),
	}
}

func write(t *testing.T, path, s string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(s), 0o600); err != nil {
		t.Fatal(err)
	}
}

func read(t *testing.T, path string) string {
	t.Helper()
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

const userSettings = `{
  "model": "opus",
  "statusLine": {
    "type": "command",
    "command": "npx -y ccstatusline@latest",
    "padding": 0
  },
  "permissions": {
    "allow": ["Bash(ls:*)"]
  }
}
`

func TestInstallChainsAndUninstallRestoresExactly(t *testing.T) {
	p := testPaths(t)
	write(t, p.Settings, userSettings)
	if err := Install(p, hookCmd); err != nil {
		t.Fatal(err)
	}
	got := read(t, p.Settings)
	for _, want := range []string{`"model": "opus"`, `"padding": 0`, `"allow": [`, hookCmd[1:20]} {
		if !strings.Contains(got, want) {
			t.Errorf("settings lost %q:\n%s", want, got)
		}
	}
	if strings.Index(got, `"model"`) > strings.Index(got, `"statusLine"`) ||
		strings.Index(got, `"statusLine"`) > strings.Index(got, `"permissions"`) {
		t.Errorf("keys moved:\n%s", got)
	}
	if info, _ := os.Stat(p.Settings); runtime.GOOS != "windows" && info.Mode().Perm() != 0o600 { // Windows has no such bits
		t.Errorf("mode %v, want 0600", info.Mode().Perm())
	}
	s := Check(p)
	if !s.Installed || !s.Chained || s.Other {
		t.Errorf("status %+v", s)
	}
	if err := Install(p, hookCmd); err != nil { // a second Allow changes nothing
		t.Fatal(err)
	}
	if read(t, p.Settings) != got {
		t.Error("second install rewrote settings")
	}
	if err := Uninstall(p); err != nil {
		t.Fatal(err)
	}
	if read(t, p.Settings) != userSettings {
		t.Errorf("not restored exactly:\n%s", read(t, p.Settings))
	}
	for _, f := range []string{p.Record, p.Backup} {
		if _, err := os.Stat(f); err == nil {
			t.Errorf("%s left behind", f)
		}
	}
}

func TestUninstallAfterUserEditsPutsBackOnlyTheKey(t *testing.T) {
	p := testPaths(t)
	write(t, p.Settings, userSettings)
	if err := Install(p, hookCmd); err != nil {
		t.Fatal(err)
	}
	edited := strings.Replace(read(t, p.Settings), `"model": "opus"`, `"model": "sonnet"`, 1)
	write(t, p.Settings, edited)
	if err := Uninstall(p); err != nil {
		t.Fatal(err)
	}
	got := read(t, p.Settings)
	if !strings.Contains(got, `"model": "sonnet"`) || !strings.Contains(got, "ccstatusline") || strings.Contains(got, "burnrate") {
		t.Errorf("got:\n%s", got)
	}
}

func TestUninstallLeavesAnotherStatusLineAlone(t *testing.T) {
	p := testPaths(t)
	write(t, p.Settings, `{"theme":"dark"}`)
	if err := Install(p, hookCmd); err != nil {
		t.Fatal(err)
	}
	other := `{"theme":"dark","statusLine":{"type":"command","command":"my-line"}}`
	write(t, p.Settings, other)
	if s := Check(p); s.Installed || !s.Other {
		t.Errorf("status %+v", s)
	}
	if err := Uninstall(p); err != nil {
		t.Fatal(err)
	}
	if read(t, p.Settings) != other {
		t.Error("someone else's status line was changed")
	}
}

func TestInstallWithoutSettingsFile(t *testing.T) {
	p := testPaths(t)
	if s := Check(p); s.Installed || s.Other {
		t.Errorf("status %+v", s)
	}
	if err := Install(p, hookCmd); err != nil {
		t.Fatal(err)
	}
	if s := Check(p); !s.Installed || s.Chained {
		t.Errorf("status %+v", s)
	}
	if err := Uninstall(p); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(p.Settings); err == nil {
		t.Error("the settings file Install created is still there")
	}
}

func TestInstallRefusesBrokenSettings(t *testing.T) {
	p := testPaths(t)
	write(t, p.Settings, `{"model": "opus",`)
	if err := Install(p, hookCmd); err == nil {
		t.Fatal("installed into broken JSON")
	}
	if read(t, p.Settings) != `{"model": "opus",` {
		t.Error("broken settings were touched")
	}
}

func TestHookKeepsReadingsAndChains(t *testing.T) {
	p := testPaths(t)
	write(t, p.Settings, `{"statusLine":{"type":"command","command":"wc -c | tr -d ' '"}}`)
	if err := Install(p, hookCmd); err != nil {
		t.Fatal(err)
	}
	payload := `{"cwd":"/secret/project","session_id":"abc","transcript_path":"/x.jsonl","model":{"id":"m"},` +
		`"rate_limits":{"five_hour":{"used_percentage":44,"resets_at":1785007800}}}`
	var out, errOut bytes.Buffer
	now := time.Date(2026, 7, 25, 22, 0, 0, 0, time.UTC)
	if code := Hook(p, strings.NewReader(payload), &out, &errOut, now); code != 0 {
		t.Fatalf("exit %d: %s", code, errOut.String())
	}
	if strings.TrimSpace(out.String()) != "166" { // the previous command saw the same input
		t.Errorf("chained output %q", out.String())
	}
	state := read(t, p.State)
	for _, secret := range []string{"secret", "abc", "x.jsonl", `"m"`} {
		if strings.Contains(state, secret) {
			t.Errorf("state kept %q: %s", secret, state)
		}
	}
	st := limits.ReadStatusLine(p.State)
	if w := st.RateLimits["five_hour"]; w.UsedPercentage != 44 || !st.At.Equal(now) {
		t.Errorf("state %+v", st)
	}
	if s := Check(p); s.ReadingAt == nil || !s.ReadingAt.Equal(now) {
		t.Errorf("status %+v", s)
	}
}

func TestHookWithoutPreviousCommandPrintsNothing(t *testing.T) {
	p := testPaths(t)
	var out, errOut bytes.Buffer
	if code := Hook(p, strings.NewReader(`{}`), &out, &errOut, time.Now()); code != 0 || out.Len() != 0 {
		t.Fatalf("exit %d, out %q", code, out.String())
	}
}

func TestCommandQuotes(t *testing.T) {
	want := `'/Apps/It'\''s here/burnrate-core' statusline`
	if runtime.GOOS == "windows" {
		want = `"/Apps/It's here/burnrate-core" statusline`
	}
	if got := Command("/Apps/It's here/burnrate-core"); got != want {
		t.Errorf("got %s, want %s", got, want)
	}
	if !isOurs(Command("/x/burnrate-core")) || isOurs("npx ccstatusline") {
		t.Error("isOurs")
	}
}

func TestHookMarksTheChainAndStopsInsideIt(t *testing.T) {
	p := testPaths(t)
	// Quotes in the command must reach the shell as they are.
	previous, want := `{"statusLine":{"type":"command","command":"printf %s \"$BURNRATE_STATUSLINE_CHAIN\""}}`, "1"
	if runtime.GOOS == "windows" {
		previous, want = `{"statusLine":{"type":"command","command":"echo \"%BURNRATE_STATUSLINE_CHAIN%\""}}`, `"1"`
	}
	write(t, p.Settings, previous)
	if err := Install(p, hookCmd); err != nil {
		t.Fatal(err)
	}
	var out, errOut bytes.Buffer
	if code := Hook(p, strings.NewReader(`{}`), &out, &errOut, time.Now()); code != 0 || strings.TrimSpace(out.String()) != want {
		t.Fatalf("exit %d, out %q: the chained command should see the mark", code, out.String())
	}
	t.Setenv(chainEnv, "1")
	out.Reset()
	if code := Hook(p, strings.NewReader(`{}`), &out, &errOut, time.Now()); code != 0 || out.Len() != 0 {
		t.Fatalf("exit %d, out %q: a hook inside its own chain must not chain again", code, out.String())
	}
}

func TestHookDoesNotChainOnceAnotherToolTookTheLineBack(t *testing.T) {
	p := testPaths(t)
	write(t, p.Settings, `{"statusLine":{"type":"command","command":"echo other"}}`)
	if err := Install(p, hookCmd); err != nil {
		t.Fatal(err)
	}
	// The other tool puts itself back and runs the hook as its own "next" status line.
	write(t, p.Settings, `{"statusLine":{"type":"command","command":"echo other"}}`)
	var out, errOut bytes.Buffer
	payload := `{"rate_limits":{"five_hour":{"used_percentage":12,"resets_at":1785007800}}}`
	if code := Hook(p, strings.NewReader(payload), &out, &errOut, time.Now()); code != 0 || out.Len() != 0 {
		t.Fatalf("exit %d, out %q: the hook called the other tool back", code, out.String())
	}
	if st := limits.ReadStatusLine(p.State); st.RateLimits["five_hour"].UsedPercentage != 12 {
		t.Errorf("the reading was not kept: %+v", st)
	}
}
