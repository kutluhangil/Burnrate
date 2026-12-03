package quota

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"time"
)

// Antigravity asks the Antigravity CLI for its limits (`agy -p /usage --output-format json`).
// The command runs no model. Without a saved Google sign-in the CLI opens a browser to sign in,
// so it is run only when one exists (the files are checked, never read), and after a failure it
// is not run again until the app restarts.
type Antigravity struct {
	Binary   func() (string, error)
	SignedIn func() bool
	broken   string // why agy failed; set once, then the CLI is left alone
}

func NewAntigravity() *Antigravity {
	return &Antigravity{SignedIn: googleSignInSaved, Binary: func() (string, error) {
		if p, err := exec.LookPath("agy"); err == nil {
			return p, nil
		}
		// Apps started from the Dock do not see the shell's PATH.
		home, _ := os.UserHomeDir()
		p := filepath.Join(home, ".local", "bin", "agy")
		if _, err := os.Stat(p); err != nil {
			return "", errors.New("agy not found")
		}
		return p, nil
	}}
}

func (*Antigravity) ID() string { return "antigravity" }

// googleSignInSaved reports whether the Google sign-in the CLI shares with Gemini CLI exists.
func googleSignInSaved() bool {
	home, err := os.UserHomeDir()
	if err != nil {
		return false
	}
	for _, name := range []string{"oauth_creds.json", "google_accounts.json"} {
		if info, err := os.Stat(filepath.Join(home, ".gemini", name)); err == nil && info.Size() > 0 {
			return true
		}
	}
	return false
}

type agyUsage struct {
	Status  string `json:"status"`
	Command struct {
		Data struct {
			Groups []struct {
				Name    string `json:"name"`
				Buckets []struct {
					ID                string   `json:"id"`
					Name              string   `json:"name"`
					Window            string   `json:"window"`
					RemainingFraction *float64 `json:"remaining_fraction"`
					ResetTime         string   `json:"reset_time"`
				} `json:"buckets"`
			} `json:"groups"`
		} `json:"data"`
	} `json:"command"`
}

func (a *Antigravity) Fetch(ctx context.Context) Provider {
	if a.broken != "" {
		return Provider{State: StateError, Error: a.broken}
	}
	bin, err := a.Binary()
	if err != nil || (a.SignedIn != nil && !a.SignedIn()) {
		return Provider{State: StateMissing}
	}
	ctx, cancel := context.WithTimeout(ctx, 20*time.Second)
	defer cancel()
	out, err := exec.CommandContext(ctx, bin, "-p", "/usage", "--output-format", "json").Output()
	p := Provider{State: StateError}
	if err == nil {
		p = parseAgy(out)
	}
	if p.State != StateOK {
		a.broken = "agy /usage did not answer; open Antigravity once, then restart the app"
		return Provider{State: StateError, Error: a.broken}
	}
	return p
}

func parseAgy(out []byte) Provider {
	var u agyUsage
	if err := json.Unmarshal(out, &u); err != nil {
		return failed(err)
	}
	p := Provider{State: StateOK}
	for _, g := range u.Command.Data.Groups {
		for _, b := range g.Buckets {
			if b.RemainingFraction == nil {
				continue
			}
			id := b.ID
			label := g.Name
			switch b.Window {
			case "5h":
				label += ", 5 hours"
			case "weekly":
				label += ", week"
			}
			win := Window{ID: id, Label: label, UsedPercent: percent((1 - *b.RemainingFraction) * 100)}
			// Untouched buckets report the Unix epoch as their reset time.
			if t, err := time.Parse(time.RFC3339, b.ResetTime); err == nil && t.Year() > 2000 {
				win.ResetsAt = &t
			}
			p.Windows = append(p.Windows, win)
		}
	}
	return p
}
