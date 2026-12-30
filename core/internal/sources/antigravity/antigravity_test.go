package antigravity

import (
	"database/sql"
	"encoding/binary"
	"path/filepath"
	"testing"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/pricing"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
)

func tag(no, wire uint64) []byte { return binary.AppendUvarint(nil, no<<3|wire) }

func varint(no, v uint64) []byte { return binary.AppendUvarint(tag(no, 0), v) }

func bytesField(no uint64, b []byte) []byte {
	return append(binary.AppendUvarint(tag(no, 2), uint64(len(b))), b...)
}

func cat(parts ...[]byte) []byte {
	var out []byte
	for _, p := range parts {
		out = append(out, p...)
	}
	return out
}

func gen(model, resp string, in, cache, reason, out uint64, at time.Time) []byte {
	usage := cat(varint(1, 1298), varint(2, in), varint(5, cache), varint(9, reason), varint(10, out))
	if resp != "" {
		usage = append(usage, bytesField(11, []byte(resp))...)
	}
	stamp := bytesField(4, cat(varint(1, uint64(at.Unix())), varint(2, uint64(at.Nanosecond()))))
	chat := cat(bytesField(4, usage), bytesField(9, stamp))
	if model != "" {
		chat = append(chat, bytesField(19, []byte(model))...)
	}
	return cat(bytesField(1, chat), bytesField(4, []byte("step-uuid")))
}

func makeDB(t *testing.T, dir string, blobs ...[]byte) string {
	t.Helper()
	path := filepath.Join(dir, "conv-1.db")
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if _, err := db.Exec("CREATE TABLE gen_metadata (idx integer PRIMARY KEY, data blob, size integer NOT NULL DEFAULT 0)"); err != nil {
		t.Fatal(err)
	}
	for i, b := range blobs {
		if _, err := db.Exec("INSERT INTO gen_metadata (idx, data) VALUES (?, ?)", i, b); err != nil {
			t.Fatal(err)
		}
	}
	return path
}

func TestReadStore(t *testing.T) {
	dir := t.TempDir()
	t0 := time.Date(2026, 12, 2, 10, 0, 0, 0, time.UTC)
	path := makeDB(t, dir,
		gen("gemini-3.8-flash-n", "r1", 1000, 4000, 200, 300, t0),
		gen("", "r2", 10, 0, 0, 5, t0.Add(time.Minute)), // inherits the previous model
		gen("", "", 0, 0, 0, 0, t0.Add(2*time.Minute)),  // no tokens: activity only
		[]byte{0xff, 0xff}, // malformed
	)
	s := New(dir, filepath.Join(dir, "missing"))
	files, err := s.Files()
	if err != nil || len(files) != 1 {
		t.Fatalf("files = %v %v", files, err)
	}
	res, err := s.Read(path, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Records) != 2 || len(res.Events) != 3 || res.Skipped != 1 {
		t.Fatalf("records %d events %d skipped %d", len(res.Records), len(res.Events), res.Skipped)
	}
	first := res.Records[0]
	want := pricing.Usage{Input: 1000, Output: 500, CacheRead: 4000, Reasoning: 200}
	if first.Usage != want || first.Model != "gemini-3.8-flash" || first.Prompt != 5000 || !first.At.Equal(t0) {
		t.Errorf("first = %+v", first)
	}
	if res.Records[1].Model != "gemini-3.8-flash" || res.Records[1].Key == first.Key {
		t.Errorf("second = %+v", res.Records[1])
	}
	again, _ := s.Read(path, res.Cursor)
	if again.Records[0].Key != first.Key {
		t.Error("keys must be stable across reads")
	}
}

func TestPriceModel(t *testing.T) {
	for raw, want := range map[string]string{
		"gemini-4-hydrogen-tiered-high":  "gemini-4-hydrogen",
		"gemini-4-neon":                  "gemini-4-neon",
		"gemini-4-argon-trial":           "gemini-4-argon",
		"gemini-flash-worker-agy":        "gemini-4-hydrogen",
		"claude-opus-5-5-medium":         "claude-opus-5-5",
		"gemini-pro-high":                "gemini-pro-high", // too short to be a variant: left alone
		"gemini-pro-orchestrator-g1-pro": "gemini-4-argon",
		"gemini-pro-orchestrator-x9":     "gemini-pro-orchestrator-x9", // unknown alias: left alone
	} {
		if got := PriceModel(raw); got != want {
			t.Errorf("PriceModel(%q) = %q, want %q", raw, got, want)
		}
	}
}

func TestTurnTimeFromStep(t *testing.T) {
	dir := t.TempDir()
	t0 := time.Date(2026, 12, 2, 9, 0, 0, 0, time.UTC)
	turnNoTime := cat(bytesField(1, bytesField(4, cat(varint(2, 7), varint(10, 3)))), bytesField(4, []byte("step-1")))
	path := makeDB(t, dir, turnNoTime)
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	step := cat(bytesField(1, cat(varint(1, uint64(t0.Unix())))), bytesField(12, []byte("step-1")))
	other := cat(bytesField(1, cat(varint(1, uint64(t0.Add(3*time.Minute).Unix())))), bytesField(12, []byte("step-2")))
	for i, b := range [][]byte{step, other} {
		if i == 0 {
			if _, err := db.Exec("CREATE TABLE steps (idx integer PRIMARY KEY, metadata blob)"); err != nil {
				t.Fatal(err)
			}
		}
		if _, err := db.Exec("INSERT INTO steps (idx, metadata) VALUES (?, ?)", i, b); err != nil {
			t.Fatal(err)
		}
	}
	db.Close()
	res, err := New(dir).Read(path, sources.Cursor{})
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Records) != 1 || !res.Records[0].At.Equal(t0) || res.Records[0].Model != "antigravity-unknown" {
		t.Fatalf("records = %+v", res.Records)
	}
	if len(res.Events) != 3 {
		t.Fatalf("events = %d, want 2 steps + 1 turn", len(res.Events))
	}
	for i := 1; i < len(res.Events); i++ {
		if res.Events[i].At.Before(res.Events[i-1].At) {
			t.Fatalf("events not sorted at %d: %v before %v", i, res.Events[i].At, res.Events[i-1].At)
		}
	}
}

func TestFileURI(t *testing.T) {
	for in, want := range map[string]string{
		"/Users/a b/conv.db":   "file:///Users/a%20b/conv.db?mode=ro",
		"C:/Users/a b/conv.db": "file:///C:/Users/a%20b/conv.db?mode=ro",
	} {
		if got := fileURI(in, "mode=ro"); got != want {
			t.Errorf("fileURI(%q) = %q, want %q", in, got, want)
		}
	}
}

func TestSubAgentJoinsParentSession(t *testing.T) {
	const parent = "5372b599-b6ca-4597-9b2c-6fe85fb330ac"
	t0 := time.Date(2026, 12, 8, 14, 7, 0, 0, time.UTC)
	for name, tc := range map[string]struct {
		meta []byte
		want string
	}{
		"sub-agent": {cat(bytesField(3, []byte("49608d13-0000-4000-8000-000000000000")), bytesField(6, []byte(parent)),
			bytesField(7, []byte("file:///Users/k/Neural-Vault"))), parent},
		"conversation": {bytesField(6, []byte("conv-1")), "conv-1"}, // not a UUID: the file name stays
		"no metadata":  {nil, "conv-1"},
	} {
		t.Run(name, func(t *testing.T) {
			dir := t.TempDir()
			path := makeDB(t, dir, gen("gemini-4-neon", "r1", 10, 0, 0, 5, t0))
			if tc.meta != nil {
				db, err := sql.Open("sqlite", path)
				if err != nil {
					t.Fatal(err)
				}
				if _, err := db.Exec("CREATE TABLE trajectory_metadata_blob (id text PRIMARY KEY, data blob)"); err != nil {
					t.Fatal(err)
				}
				if _, err := db.Exec("INSERT INTO trajectory_metadata_blob (id, data) VALUES ('main', ?)", tc.meta); err != nil {
					t.Fatal(err)
				}
				db.Close()
			}
			res, err := New(dir).Read(path, sources.Cursor{})
			if err != nil {
				t.Fatal(err)
			}
			if res.Agent != (name == "sub-agent") {
				t.Errorf("agent = %v", res.Agent)
			}
			if len(res.Records) != 1 || res.Records[0].Session != tc.want || res.Events[0].Session != tc.want {
				t.Fatalf("session = %+v, want %s", res.Records, tc.want)
			}
			if wantProject := map[string]string{"sub-agent": "Neural-Vault"}[name]; res.Project != wantProject {
				t.Errorf("project = %q, want %q", res.Project, wantProject)
			}
			// The record key stays per conversation store, so two sub-agents never collide.
			if res.Records[0].Key != sources.Key("antigravity", "conv-1", "r1") {
				t.Errorf("key = %v", res.Records[0].Key)
			}
		})
	}
}
