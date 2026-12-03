package antigravity

import "strings"

// Antigravity records routing and effort variants and product aliases instead of public model
// IDs. PriceModel maps them to the public model whose list price applies; anything it cannot
// map is returned unchanged and stays unpriced.
//
// Sources: `agy models` (effort suffixes), CodexBar's Antigravity reader (-tiered, -thinking,
// Gemini 3.1 Pro aliases), cc-switch (gemini-flash-worker-agy bills as gemini-4-hydrogen) and
// quota-nexus (gemini-3.8-flash-n is Gemini 3.8 Flash). Orchestrator records are named after the
// planner: "Orchestrator (Argon)" is gemini-pro-orchestrator-g1-pro (openmausbot's Antigravity
// driver; the model picker label).
var aliases = map[string]string{
	"gemini-pro-default":             "gemini-3.1-pro-preview",
	"gemini-pro-agent":               "gemini-3.1-pro-preview",
	"gemini-3.1-pro":                 "gemini-3.1-pro-preview",
	"gemini-3.7-flash-safety-le":     "gemini-3.7-flash",
	"gemini-3.8-flash-n":             "gemini-3.8-flash",
	"gemini-flash-worker-agy":        "gemini-4-hydrogen",
	"gemini-pro-orchestrator-neon":   "gemini-4-neon",
	"gemini-pro-orchestrator-g1-pro": "gemini-4-argon",
}

// variantSuffixes are stripped repeatedly, longest first, until an alias or a bare model remains.
var variantSuffixes = []string{"-thinking", "-tiered", "-xhigh", "-medium", "-trial", "-high", "-low", "-r"}

func PriceModel(raw string) string {
	m := strings.ToLower(strings.TrimSpace(raw))
	for {
		if a, ok := aliases[m]; ok {
			return a
		}
		cut := false
		for _, s := range variantSuffixes {
			if base, ok := strings.CutSuffix(m, s); ok && base != "" && strings.Count(base, "-") >= 2 {
				m, cut = base, true
				break
			}
		}
		if !cut {
			return m
		}
	}
}

// RenameModel lets the engine apply aliases learned later to models already in the ledger.
func (s *Source) RenameModel(model string) string { return PriceModel(model) }
