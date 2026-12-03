package main

import (
	"bytes"
	"encoding/json"
	"testing"

	"github.com/kutluhangil/UsageAI-Bar/core/internal/model"
)

func TestJSONPrintsASnapshot(t *testing.T) {
	var out, errOut bytes.Buffer
	if code := run([]string{"json"}, &out, &errOut); code != 0 {
		t.Fatalf("exit %d: %s", code, errOut.String())
	}
	var s model.Snapshot
	if err := json.Unmarshal(out.Bytes(), &s); err != nil {
		t.Fatal(err)
	}
	if s.V != model.Version {
		t.Fatalf("v = %d", s.V)
	}
}

func TestUnknownCommandShowsUsage(t *testing.T) {
	var out, errOut bytes.Buffer
	if code := run([]string{"nope"}, &out, &errOut); code != 2 {
		t.Fatalf("exit %d", code)
	}
	if !bytes.Contains(errOut.Bytes(), []byte("usage:")) {
		t.Fatalf("stderr = %q", errOut.String())
	}
}
