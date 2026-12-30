// Package sources defines what every log reader (Claude, Codex, Antigravity, Gemini) returns.
package sources

import (
	"hash/fnv"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/pricing"
)

// Source reads one tool's local logs. Read must only return what is new since the cursor;
// for files that cannot be read incrementally it may return everything again, as long as
// every record carries a Key so the ledger can drop the repeats.
type Source interface {
	ID() string
	Files() ([]string, error)
	Read(path string, from Cursor) (Result, error)
}

// Stater is implemented by sources whose data spans several files on disk (a SQLite database
// and its write-ahead log). Scan uses it instead of os.Stat to decide whether to read again.
type Stater interface {
	Stat(path string) (size int64, mod time.Time, err error)
}

// Cursor is how far a file has been read.
type Cursor struct {
	Size      int64
	ModTime   time.Time
	Offset    int64     // bytes consumed, always at a line boundary
	LastEvent time.Time // last activity seen, so active time continues across reads
	State     string    // source-specific context needed to resume mid-file (e.g. session and model)
}

// Unchanged reports whether a file with this size and modification time needs no reading.
func (c Cursor) Unchanged(size int64, mod time.Time) bool {
	return c.Size == size && c.ModTime.Equal(mod)
}

// Record is one billed model request.
type Record struct {
	Key     uint64 // identity across files (resumed sessions copy history); 0 means unique
	At      time.Time
	Session string
	Model   string
	Usage   pricing.Usage
	Prompt  int64 // input + cache read + cache write of the request, for long-context tiers
	Agent   bool  // made by a sub-agent the user did not start by hand (Claude Code sidechains)
}

// Event is any user or assistant activity, used for active time.
type Event struct {
	At      time.Time
	Session string
}

// Result is what one read of one file produced.
type Result struct {
	Records []Record
	Events  []Event
	Cursor  Cursor
	Project string
	Skipped int       // lines that could not be parsed
	TurnEnd time.Time // last "turn finished" marker seen (Claude end_turn, Codex task_complete)
	Branch  string    // git branch of the session's folder, latest seen; empty when unknown
	Client  string    // how the tool was started (cli, claude-vscode…), latest seen
	Agent   bool      // the file is the log of a sub-agent
}

// Key hashes identifying parts into a record key.
func Key(parts ...string) uint64 {
	h := fnv.New64a()
	for _, p := range parts {
		_, _ = h.Write([]byte(p))
		_, _ = h.Write([]byte{0})
	}
	if k := h.Sum64(); k != 0 {
		return k
	}
	return 1
}

// ModelRenamer is implemented by sources that store a model under a different name than the log
// shows (aliases). The engine applies it to the stored ledger on open, so a new alias also
// reprices days read before it was known.
type ModelRenamer interface {
	RenameModel(model string) string
}

// Home is the project name of work done in the home folder itself: that is not a project, and
// the user name would read as one.
const Home = "~"

// Project names the project of a working directory: its folder name, or Home for the home folder.
func Project(dir string) string {
	dir = filepath.Clean(filepath.FromSlash(dir))
	if home, err := os.UserHomeDir(); err == nil && strings.EqualFold(dir, filepath.Clean(home)) {
		return Home
	}
	return filepath.Base(dir)
}
