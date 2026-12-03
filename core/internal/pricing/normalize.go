package pricing

import (
	"regexp"
	"strings"
)

var (
	dateSuffix    = regexp.MustCompile(`-(20\d{6}|\d{4}-\d{2}-\d{2})$`)
	contextSuffix = regexp.MustCompile(`\[[0-9a-z]+\]$`) // claude-opus-5-5[1m]
	versionDot    = regexp.MustCompile(`(\d)\.(\d)`)
)

// Normalize maps a model name from a log to a catalog id. It returns "" for names that are not
// real models (Claude Code's "<synthetic>" placeholder). Bare aliases such as "opus" stay as they
// are and therefore stay unpriced: which model they meant on a given day is unknown.
func Normalize(model string) string {
	m := strings.ToLower(strings.TrimSpace(model))
	if m == "" || strings.HasPrefix(m, "<") {
		return ""
	}
	if i := strings.LastIndexByte(m, '/'); i >= 0 { // anthropic/claude-…, models/gemini-…
		m = m[i+1:]
	}
	for _, prefix := range []string{"global.anthropic.", "us.anthropic.", "eu.anthropic.", "anthropic."} {
		m = strings.TrimPrefix(m, prefix)
	}
	m = contextSuffix.ReplaceAllString(m, "")
	m = strings.TrimSuffix(m, "-v1:0")
	m = dateSuffix.ReplaceAllString(m, "")
	if strings.HasPrefix(m, "claude-") {
		m = versionDot.ReplaceAllString(m, "$1-$2") // claude-fable-5.2 → claude-fable-5-2
	}
	return m
}
