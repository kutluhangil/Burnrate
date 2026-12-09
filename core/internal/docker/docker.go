// Package docker reads Docker through the docker CLI with read-only subcommands only: info, ps,
// stats --no-stream and system df. Nothing here starts, stops or removes anything.
package docker

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"math"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"sort"
	"strconv"
	"strings"
	"time"
)

// States of a Report.
const (
	NotInstalled = "not_installed"
	// NotRunning: installed, but the daemon does not answer (Docker Desktop is closed).
	NotRunning = "not_running"
	Running    = "running"
)

// Report is what `burnrate-core docker` prints.
type Report struct {
	Type          string      `json:"type"` // "docker"
	ReadAt        time.Time   `json:"read_at"`
	State         string      `json:"state"`
	ServerVersion string      `json:"server_version,omitempty"`
	Containers    []Container `json:"containers"`
	Projects      []Project   `json:"projects"`
	Disk          []DiskUsage `json:"disk"`
}

// Container is one row of `docker ps -a`, with usage from `docker stats` when it is running.
type Container struct {
	ID    string `json:"id"`
	Name  string `json:"name"`
	Image string `json:"image"`
	// running, exited, paused, restarting, created, dead.
	State string `json:"state"`
	// Docker's own sentence, e.g. "Up 31 hours (healthy)".
	Status string `json:"status"`
	// healthy, unhealthy, starting; empty when the image defines no health check.
	Health         string `json:"health,omitempty"`
	ComposeProject string `json:"compose_project,omitempty"`
	Ports          string `json:"ports,omitempty"`
	// Only running containers have usage.
	CPUPercent       *float64 `json:"cpu_percent,omitempty"`
	MemoryBytes      *uint64  `json:"memory_bytes,omitempty"`
	MemoryLimitBytes *uint64  `json:"memory_limit_bytes,omitempty"`
}

// Project groups containers by Compose project; containers outside Compose have Name "".
type Project struct {
	Name       string `json:"name"`
	Containers int    `json:"containers"`
	Running    int    `json:"running"`
	Unhealthy  int    `json:"unhealthy"`
}

// DiskUsage is one row of `docker system df`.
type DiskUsage struct {
	// Images, Containers, Local Volumes or Build Cache.
	Kind             string `json:"kind"`
	Total            int    `json:"total"`
	Active           int    `json:"active"`
	SizeBytes        uint64 `json:"size_bytes"`
	ReclaimableBytes uint64 `json:"reclaimable_bytes"`
}

// Size turns "8.515GB", "19.6MiB" or "0B" into bytes. Docker mixes SI and binary units.
func Size(text string) (uint64, bool) {
	text = strings.TrimSpace(text)
	split := strings.IndexFunc(text, func(r rune) bool { return (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') })
	if split <= 0 {
		return 0, false
	}
	multipliers := map[string]float64{
		"B": 1, "kB": 1e3, "KB": 1e3, "MB": 1e6, "GB": 1e9, "TB": 1e12,
		"KiB": 1 << 10, "MiB": 1 << 20, "GiB": 1 << 30, "TiB": 1 << 40,
	}
	m, ok := multipliers[text[split:]]
	if !ok {
		return 0, false
	}
	v, err := strconv.ParseFloat(strings.TrimSpace(text[:split]), 64)
	if err != nil || v < 0 {
		return 0, false
	}
	return uint64(math.Round(v * m)), true
}

// label finds a label by its exact name in docker's "a=b,c=d" list.
func label(labels, name string) string {
	for _, pair := range strings.Split(labels, ",") {
		if value, ok := strings.CutPrefix(pair, name+"="); ok {
			return value
		}
	}
	return ""
}

// ParsePS reads one `docker ps --format '{{json .}}'` line. A line that does not parse is skipped.
func ParsePS(line []byte) (Container, bool) {
	var ps struct {
		ID           string `json:"ID"`
		Names        string `json:"Names"`
		Image        string `json:"Image"`
		State        string `json:"State"`
		Status       string `json:"Status"`
		HealthStatus string `json:"HealthStatus"`
		Labels       string `json:"Labels"`
		Ports        string `json:"Ports"`
	}
	if json.Unmarshal(line, &ps) != nil || ps.ID == "" {
		return Container{}, false
	}
	c := Container{ID: ps.ID, Name: ps.Names, Image: ps.Image, State: ps.State, Status: ps.Status,
		ComposeProject: label(ps.Labels, "com.docker.compose.project"), Ports: ps.Ports}
	switch ps.HealthStatus {
	case "healthy", "unhealthy", "starting":
		c.Health = ps.HealthStatus
	}
	return c, true
}

type usage struct {
	id          string
	cpu         float64
	used, limit uint64
}

// parseStats reads one `docker stats` line.
func parseStats(line []byte) (usage, bool) {
	var s struct {
		ID       string `json:"ID"`
		CPUPerc  string `json:"CPUPerc"`
		MemUsage string `json:"MemUsage"`
	}
	if json.Unmarshal(line, &s) != nil || s.ID == "" {
		return usage{}, false
	}
	cpu, err := strconv.ParseFloat(strings.TrimSuffix(strings.TrimSpace(s.CPUPerc), "%"), 64)
	if err != nil {
		return usage{}, false
	}
	usedText, limitText, ok := strings.Cut(s.MemUsage, "/")
	if !ok {
		return usage{}, false
	}
	used, ok1 := Size(usedText)
	limit, ok2 := Size(limitText)
	if !ok1 || !ok2 {
		return usage{}, false
	}
	return usage{id: s.ID, cpu: cpu, used: used, limit: limit}, true
}

// ParseDF reads one `docker system df` line.
func ParseDF(line []byte) (DiskUsage, bool) {
	var df struct {
		Type        string `json:"Type"`
		TotalCount  string `json:"TotalCount"`
		Active      string `json:"Active"`
		Size        string `json:"Size"`
		Reclaimable string `json:"Reclaimable"`
	}
	if json.Unmarshal(line, &df) != nil {
		return DiskUsage{}, false
	}
	total, err1 := strconv.Atoi(df.TotalCount)
	active, err2 := strconv.Atoi(df.Active)
	size, ok1 := Size(df.Size)
	// "8.515GB (99%)": the share in brackets is not part of the size.
	reclaimable, ok2 := Size(strings.Fields(df.Reclaimable + " ")[0])
	if err1 != nil || err2 != nil || !ok1 || !ok2 {
		return DiskUsage{}, false
	}
	return DiskUsage{Kind: df.Type, Total: total, Active: active, SizeBytes: size, ReclaimableBytes: reclaimable}, true
}

func lines(out []byte) [][]byte {
	var all [][]byte
	sc := bufio.NewScanner(bytes.NewReader(out))
	sc.Buffer(make([]byte, 64<<10), 4<<20)
	for sc.Scan() {
		if line := bytes.TrimSpace(sc.Bytes()); len(line) > 0 {
			all = append(all, append([]byte(nil), line...))
		}
	}
	return all
}

// Summarize joins stats onto ps by short container id and groups the containers by Compose project.
func Summarize(serverVersion string, ps, stats, df []byte, now time.Time) Report {
	r := Report{Type: "docker", ReadAt: now, State: Running, ServerVersion: serverVersion,
		Containers: []Container{}, Projects: []Project{}, Disk: []DiskUsage{}}
	var usages []usage
	for _, line := range lines(stats) {
		if u, ok := parseStats(line); ok {
			usages = append(usages, u)
		}
	}
	for _, line := range lines(ps) {
		c, ok := ParsePS(line)
		if !ok {
			continue
		}
		for _, u := range usages {
			if strings.HasPrefix(c.ID, u.id) || strings.HasPrefix(u.id, c.ID) {
				cpu, used, limit := u.cpu, u.used, u.limit
				c.CPUPercent, c.MemoryBytes, c.MemoryLimitBytes = &cpu, &used, &limit
				break
			}
		}
		r.Containers = append(r.Containers, c)
	}
	r.Projects = projects(r.Containers)
	for _, line := range lines(df) {
		if d, ok := ParseDF(line); ok {
			r.Disk = append(r.Disk, d)
		}
	}
	return r
}

// projects counts containers per Compose project, named projects first by name, then the rest.
func projects(containers []Container) []Project {
	index := map[string]int{}
	out := []Project{}
	for _, c := range containers {
		i, ok := index[c.ComposeProject]
		if !ok {
			i = len(out)
			index[c.ComposeProject] = i
			out = append(out, Project{Name: c.ComposeProject})
		}
		out[i].Containers++
		if c.State == "running" {
			out[i].Running++
		}
		if c.Health == "unhealthy" {
			out[i].Unhealthy++
		}
	}
	sort.SliceStable(out, func(a, b int) bool {
		if (out[a].Name == "") != (out[b].Name == "") {
			return out[b].Name == ""
		}
		return out[a].Name < out[b].Name
	})
	return out
}

// Runner runs one read-only docker subcommand and returns its standard output.
type Runner func(ctx context.Context, args ...string) ([]byte, error)

// Reader finds the docker CLI and reads it.
type Reader struct {
	// CLI returns the docker binary, or "" when it is not installed.
	CLI func() string
	// DesktopInstalled reports Docker Desktop being installed without a CLI on the PATH yet.
	DesktopInstalled func() bool
	Run              func(cli string) Runner
}

// New reads the docker CLI installed on this machine.
func New() *Reader {
	return &Reader{CLI: findCLI, DesktopInstalled: desktopInstalled, Run: cliRunner}
}

const jsonFormat = "{{json .}}"

// Read reports Docker's state now.
func (r *Reader) Read(ctx context.Context, now time.Time) Report {
	empty := Report{Type: "docker", ReadAt: now, Containers: []Container{}, Projects: []Project{}, Disk: []DiskUsage{}}
	cli := r.CLI()
	if cli == "" {
		empty.State = NotInstalled
		if r.DesktopInstalled() {
			empty.State = NotRunning
		}
		return empty
	}
	run := r.Run(cli)
	quick := func(args ...string) []byte {
		c, cancel := context.WithTimeout(ctx, 3*time.Second)
		defer cancel()
		out, err := run(c, args...)
		if err != nil {
			return nil
		}
		return out
	}
	info := quick("info", "--format", "{{json .ServerVersion}}")
	var version string
	if info == nil || json.Unmarshal(bytes.TrimSpace(info), &version) != nil || version == "" {
		empty.State = NotRunning
		return empty
	}
	ps := quick("ps", "-a", "--format", jsonFormat)
	running := false
	for _, line := range lines(ps) {
		if c, ok := ParsePS(line); ok && c.State == "running" {
			running = true
			break
		}
	}
	var stats []byte
	// `stats --no-stream` measures for about a second before it answers; skip it when nothing runs.
	if running {
		c, cancel := context.WithTimeout(ctx, 6*time.Second)
		stats, _ = run(c, "stats", "--no-stream", "--format", jsonFormat)
		cancel()
	}
	df := quick("system", "df", "--format", jsonFormat)
	return Summarize(version, ps, stats, df, now)
}

// findCLI looks on the PATH, then where Docker Desktop, Homebrew, OrbStack and Colima put docker:
// apps opened from Finder or the Start menu get a bare PATH.
func findCLI() string {
	if p, err := exec.LookPath("docker"); err == nil {
		return p
	}
	home, _ := os.UserHomeDir()
	var candidates []string
	switch runtime.GOOS {
	case "darwin":
		candidates = []string{"/usr/local/bin/docker", "/opt/homebrew/bin/docker",
			"/Applications/Docker.app/Contents/Resources/bin/docker",
			filepath.Join(home, ".docker", "bin", "docker"), filepath.Join(home, ".orbstack", "bin", "docker")}
	case "windows":
		candidates = []string{filepath.Join(os.Getenv("ProgramFiles"), "Docker", "Docker", "resources", "bin", "docker.exe")}
	default:
		candidates = []string{"/usr/bin/docker", "/usr/local/bin/docker", "/snap/bin/docker"}
	}
	for _, p := range candidates {
		if info, err := os.Stat(p); err == nil && !info.IsDir() {
			return p
		}
	}
	return ""
}

func desktopInstalled() bool {
	var p string
	switch runtime.GOOS {
	case "darwin":
		p = "/Applications/Docker.app"
	case "windows":
		p = filepath.Join(os.Getenv("ProgramFiles"), "Docker", "Docker")
	default:
		return false
	}
	_, err := os.Stat(p)
	return err == nil
}

// maxOutput caps what one subcommand may print.
const maxOutput = 8 << 20

var errTooLong = errors.New("docker printed too much")

func cliRunner(cli string) Runner {
	return func(ctx context.Context, args ...string) ([]byte, error) {
		cmd := exec.CommandContext(ctx, cli, args...)
		hideWindow(cmd)
		out, err := cmd.Output()
		if len(out) > maxOutput {
			return nil, errTooLong
		}
		return out, err
	}
}
