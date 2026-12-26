package statusline

import (
	"context"
	"os/exec"
	"syscall"
)

// shell hands cmd.exe the command as the user wrote it: the usual argument quoting would turn
// its quotes into \", which cmd.exe does not understand. /S strips only the outer pair.
func shell(ctx context.Context, command string) *exec.Cmd {
	cmd := exec.CommandContext(ctx, "cmd")
	cmd.SysProcAttr = &syscall.SysProcAttr{CmdLine: `cmd /S /C "` + command + `"`}
	return cmd
}

// endWholeTree keeps the default on Windows: the timeout ends the command it started.
func endWholeTree(*exec.Cmd) {}
