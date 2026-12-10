//go:build !windows

package statusline

import (
	"os/exec"
	"syscall"
)

// endWholeTree puts the chained command in its own process group, so a timeout ends everything
// it started instead of only the shell.
func endWholeTree(cmd *exec.Cmd) {
	cmd.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	cmd.Cancel = func() error { return syscall.Kill(-cmd.Process.Pid, syscall.SIGKILL) }
}
