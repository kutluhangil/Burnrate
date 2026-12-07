package main

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/url"
	"runtime"
	"strconv"
	"strings"
	"time"
)

const (
	releaseRepo      = "kutluhangil/UsageAI-Bar"
	latestReleaseURL = "https://api.github.com/repos/" + releaseRepo + "/releases/latest"
)

// UpdateAsset is one downloadable file attached to a GitHub release.
type UpdateAsset struct {
	Name string
	URL  string
}

// UpdateRelease is the latest release parsed from the GitHub API.
type UpdateRelease struct {
	Version string
	Page    string
	Assets  []UpdateAsset
}

// UpdateStatus is returned to the WebView when the user clicks "Check for updates".
type UpdateStatus struct {
	State       string `json:"state"` // "up_to_date", "available", "failed"
	Version     string `json:"version,omitempty"`
	DownloadURL string `json:"download_url,omitempty"`
	PageURL     string `json:"page_url,omitempty"`
}

func normalizeVersion(tag string) string {
	return strings.TrimPrefix(strings.TrimPrefix(strings.TrimSpace(tag), "v"), "V")
}

func versionParts(v string) []int {
	parts := strings.Split(normalizeVersion(v), ".")
	out := make([]int, len(parts))
	for i, p := range parts {
		end := 0
		for end < len(p) && p[end] >= '0' && p[end] <= '9' {
			end++
		}
		if end > 0 {
			out[i], _ = strconv.Atoi(p[:end])
		}
	}
	return out
}

func isNewerVersion(candidate, current string) bool {
	a, b := versionParts(candidate), versionParts(current)
	n := max(len(a), len(b))
	for i := range n {
		x, y := 0, 0
		if i < len(a) {
			x = a[i]
		}
		if i < len(b) {
			y = b[i]
		}
		if x != y {
			return x > y
		}
	}
	return false
}

func isAllowedUpdateURL(raw string) bool {
	u, err := url.Parse(raw)
	if err != nil || u.Scheme != "https" {
		return false
	}
	switch strings.ToLower(u.Hostname()) {
	case "github.com", "objects.githubusercontent.com", "release-assets.githubusercontent.com":
		return true
	default:
		return false
	}
}

func parseRelease(body []byte) (UpdateRelease, bool) {
	var raw struct {
		TagName string `json:"tag_name"`
		HTMLURL string `json:"html_url"`
		Assets  []struct {
			Name string `json:"name"`
			URL  string `json:"browser_download_url"`
		} `json:"assets"`
	}
	if json.Unmarshal(body, &raw) != nil || raw.TagName == "" || !isAllowedUpdateURL(raw.HTMLURL) {
		return UpdateRelease{}, false
	}
	assets := make([]UpdateAsset, 0, len(raw.Assets))
	for _, a := range raw.Assets {
		if a.Name != "" && isAllowedUpdateURL(a.URL) {
			assets = append(assets, UpdateAsset{Name: a.Name, URL: a.URL})
		}
	}
	return UpdateRelease{Version: normalizeVersion(raw.TagName), Page: raw.HTMLURL, Assets: assets}, true
}

func windowsSuffixes(goarch string) []string {
	switch strings.ToLower(goarch) {
	case "arm64":
		return []string{"-windows-arm64-setup.exe", "-arm64-setup.exe", "-setup.exe"}
	default:
		return []string{"-windows-amd64-setup.exe", "-windows-x64-setup.exe", "-amd64-setup.exe", "-setup.exe"}
	}
}

func downloadURL(rel UpdateRelease, suffixes []string) string {
	for _, suffix := range suffixes {
		low := strings.ToLower(suffix)
		for _, a := range rel.Assets {
			if strings.HasSuffix(strings.ToLower(a.Name), low) {
				return a.URL
			}
		}
	}
	return rel.Page
}

var updateHTTPClient = &http.Client{Timeout: 15 * time.Second}

func checkLatestRelease(ctx context.Context, current, goarch, endpoint string) UpdateStatus {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return UpdateStatus{State: "failed"}
	}
	req.Header.Set("Accept", "application/vnd.github+json")
	req.Header.Set("User-Agent", "UsageAI-Bar/"+current)
	resp, err := updateHTTPClient.Do(req)
	if err != nil {
		return UpdateStatus{State: "failed"}
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return UpdateStatus{State: "failed"}
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return UpdateStatus{State: "failed"}
	}
	rel, ok := parseRelease(body)
	if !ok {
		return UpdateStatus{State: "failed"}
	}
	if !isNewerVersion(rel.Version, current) {
		return UpdateStatus{State: "up_to_date", Version: rel.Version, PageURL: rel.Page}
	}
	if goarch == "" {
		goarch = runtime.GOARCH
	}
	return UpdateStatus{
		State:       "available",
		Version:     rel.Version,
		DownloadURL: downloadURL(rel, windowsSuffixes(goarch)),
		PageURL:     rel.Page,
	}
}
