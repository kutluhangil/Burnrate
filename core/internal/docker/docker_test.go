package docker

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func fixture(t *testing.T, name string) []byte {
	t.Helper()
	b, err := os.ReadFile(filepath.Join("..", "..", "testdata", "quotadeck", "docker", name))
	if err != nil {
		t.Fatal(err)
	}
	return b
}

var now = time.Date(2026, 12, 9, 21, 0, 0, 0, time.UTC)

func TestSizesInSIAndBinaryUnits(t *testing.T) {
	for text, want := range map[string]uint64{
		"0B": 0, "16.4kB": 16_400, "8.515GB": 8_515_000_000, " 19.6MiB ": 20_552_090, "15.53GiB": 16_675_210_527,
	} {
		if got, ok := Size(text); !ok || got != want {
			t.Errorf("Size(%q) = %d, %v; want %d", text, got, ok, want)
		}
	}
	for _, bad := range []string{"12 parsecs", "GB", "", "-1GB"} {
		if _, ok := Size(bad); ok {
			t.Errorf("Size(%q) should fail", bad)
		}
	}
}

func summary(t *testing.T) Report {
	return Summarize("29.0.0", fixture(t, "ps.jsonl"), fixture(t, "stats.jsonl"), fixture(t, "df.jsonl"), now)
}

func TestACorruptLineDropsOnlyItself(t *testing.T) {
	r := summary(t)
	if len(r.Containers) != 4 || len(r.Disk) != 4 {
		t.Fatalf("containers %d, disk %d", len(r.Containers), len(r.Disk))
	}
	if r.State != Running || r.ServerVersion != "29.0.0" || r.Type != "docker" {
		t.Fatalf("header %+v", r)
	}
}

func TestContainersCarryComposeHealthAndUsage(t *testing.T) {
	r := summary(t)
	web := r.Containers[2]
	if web.Name != "shop-web-1" || web.ComposeProject != "shop" || web.Health != "unhealthy" {
		t.Fatalf("web %+v", web)
	}
	if web.CPUPercent == nil || *web.CPUPercent != 112.4 || *web.MemoryBytes != 480<<20 {
		t.Fatalf("web usage %+v", web)
	}
	portainer := r.Containers[0]
	if portainer.ComposeProject != "" || portainer.Health != "" || portainer.CPUPercent == nil || *portainer.CPUPercent != 0.05 {
		t.Fatalf("portainer %+v", portainer)
	}
	exited := r.Containers[3]
	if exited.State != "exited" || exited.CPUPercent != nil {
		t.Fatalf("exited %+v", exited)
	}
}

func TestProjectsGroupComposeFirst(t *testing.T) {
	got := summary(t).Projects
	want := []Project{{Name: "shop", Containers: 2, Running: 2, Unhealthy: 1}, {Name: "", Containers: 2, Running: 1}}
	if len(got) != len(want) || got[0] != want[0] || got[1] != want[1] {
		t.Fatalf("projects %+v", got)
	}
}

func TestDiskUsageDropsThePercentage(t *testing.T) {
	d, ok := ParseDF([]byte(strings.Split(string(fixture(t, "df.jsonl")), "\n")[0]))
	want := DiskUsage{Kind: "Images", Total: 9, Active: 0, SizeBytes: 8_515_000_000, ReclaimableBytes: 8_515_000_000}
	if !ok || d != want {
		t.Fatalf("got %+v", d)
	}
}

func TestLabelsAreLookedUpByExactName(t *testing.T) {
	labels := "com.docker.compose.project.working_dir=/x,com.docker.compose.project=shop"
	if got := label(labels, "com.docker.compose.project"); got != "shop" {
		t.Fatalf("got %q", got)
	}
	if got := label("", "com.docker.compose.project"); got != "" {
		t.Fatalf("got %q", got)
	}
}

// fake answers the read-only subcommands from the fixtures and records what was asked.
func fake(t *testing.T, infoErr error, asked *[]string) func(string) Runner {
	return func(string) Runner {
		return func(_ context.Context, args ...string) ([]byte, error) {
			*asked = append(*asked, args[0])
			switch args[0] {
			case "info":
				return []byte(`"29.0.0"`), infoErr
			case "ps":
				return fixture(t, "ps.jsonl"), nil
			case "stats":
				return fixture(t, "stats.jsonl"), nil
			case "system":
				return fixture(t, "df.jsonl"), nil
			}
			t.Fatalf("unexpected docker %v", args)
			return nil, nil
		}
	}
}

func TestReadUsesOnlyReadOnlyCommands(t *testing.T) {
	var asked []string
	r := (&Reader{CLI: func() string { return "/bin/docker" }, Run: fake(t, nil, &asked)}).Read(context.Background(), now)
	if r.State != Running || len(r.Containers) != 4 {
		t.Fatalf("report %+v", r)
	}
	if strings.Join(asked, ",") != "info,ps,stats,system" {
		t.Fatalf("asked %v", asked)
	}
}

func TestADaemonThatDoesNotAnswerIsNotRunning(t *testing.T) {
	var asked []string
	r := (&Reader{CLI: func() string { return "/bin/docker" }, Run: fake(t, errors.New("cannot connect"), &asked)}).
		Read(context.Background(), now)
	if r.State != NotRunning || len(r.Containers) != 0 || r.Containers == nil {
		t.Fatalf("report %+v", r)
	}
	if strings.Join(asked, ",") != "info" {
		t.Fatalf("asked %v", asked)
	}
}

func TestNoCLIIsNotInstalledUnlessDesktopIsThere(t *testing.T) {
	r := &Reader{CLI: func() string { return "" }, DesktopInstalled: func() bool { return false }}
	if got := r.Read(context.Background(), now).State; got != NotInstalled {
		t.Fatalf("got %s", got)
	}
	r.DesktopInstalled = func() bool { return true }
	if got := r.Read(context.Background(), now).State; got != NotRunning {
		t.Fatalf("got %s", got)
	}
}

// TestGoldenReport keeps core/testdata/docker-v1.json, which the Swift tests decode, in step with
// the Go encoding. BURNRATE_UPDATE_GOLDEN=1 rewrites it.
func TestGoldenReport(t *testing.T) {
	got, err := json.MarshalIndent(summary(t), "", "  ")
	if err != nil {
		t.Fatal(err)
	}
	got = append(got, '\n')
	path := filepath.Join("..", "..", "testdata", "docker-v1.json")
	if os.Getenv("BURNRATE_UPDATE_GOLDEN") == "1" {
		if err := os.WriteFile(path, got, 0o644); err != nil {
			t.Fatal(err)
		}
	}
	want, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if string(got) != string(want) {
		t.Fatalf("%s is out of date; run with BURNRATE_UPDATE_GOLDEN=1", path)
	}
}
