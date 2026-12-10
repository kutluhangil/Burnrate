package statusline

import "os/exec"

// endWholeTree keeps the default on Windows: the timeout ends the command it started.
func endWholeTree(*exec.Cmd) {}
