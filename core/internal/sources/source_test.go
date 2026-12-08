package sources

import (
	"os"
	"path/filepath"
	"testing"
)

func TestProject(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)
	t.Setenv("USERPROFILE", home)
	for dir, want := range map[string]string{
		home:                                 Home,
		home + string(os.PathSeparator):      Home,
		filepath.Join(home, "Neural-Vault"):  "Neural-Vault",
		filepath.Join(home, "a", "Burnrate"): "Burnrate",
	} {
		if got := Project(dir); got != want {
			t.Errorf("Project(%q) = %q, want %q", dir, got, want)
		}
	}
}
