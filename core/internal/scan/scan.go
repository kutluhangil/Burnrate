// Package scan brings the ledger up to date with every source's files.
package scan

import (
	"os"
	"runtime"
	"sync"
	"time"

	"github.com/kutluhangil/UsageAI-Bar/core/internal/ledger"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/model"
	"github.com/kutluhangil/UsageAI-Bar/core/internal/sources"
)

// Progress is called after each file with the number done and the number to read.
type Progress func(done, total int)

type job struct {
	src  sources.Source
	path string
	from sources.Cursor
}

type outcome struct {
	job
	res sources.Result
	err error
}

// Run reads new data from every source into l and returns how many files changed.
// Files are parsed in parallel; results are applied to the ledger one at a time.
func Run(l *ledger.Ledger, srcs []sources.Source, progress Progress) int {
	var jobs []job
	for _, src := range srcs {
		id := src.ID()
		paths, err := src.Files()
		state := ledger.SourceState{State: model.SourceOK, Files: len(paths)}
		switch {
		case err != nil:
			state.State, state.Error = model.SourceError, err.Error()
		case len(paths) == 0:
			state.State = model.SourceMissing
		}
		present := make(map[string]bool, len(paths))
		for _, p := range paths {
			present[p] = true
			size, mod, err := stat(src, p)
			if err != nil {
				continue
			}
			cur := l.Files[p].Cursor
			if cur.Unchanged(size, mod) {
				continue
			}
			jobs = append(jobs, job{src: src, path: p, from: cur})
		}
		if err == nil {
			l.Forget(present, id)
		}
		l.Sources[id] = state
	}
	if len(jobs) == 0 {
		return 0
	}

	work := make(chan job)
	results := make(chan outcome)
	var wg sync.WaitGroup
	for range min(runtime.NumCPU(), len(jobs)) {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for j := range work {
				res, err := j.src.Read(j.path, j.from)
				results <- outcome{job: j, res: res, err: err}
			}
		}()
	}
	go func() {
		for _, j := range jobs {
			work <- j
		}
		close(work)
		wg.Wait()
		close(results)
	}()

	done := 0
	for o := range results {
		done++
		id := o.src.ID()
		st := l.Sources[id]
		st.Skipped += o.res.Skipped
		if o.err != nil {
			st.Error = o.err.Error()
		}
		if (o.err != nil || st.Skipped > 0) && st.State == model.SourceOK {
			st.State = model.SourcePartial
		}
		l.Sources[id] = st
		if o.err == nil || len(o.res.Records)+len(o.res.Events) > 0 {
			l.Apply(id, o.path, o.res)
		}
		if progress != nil {
			progress(done, len(jobs))
		}
	}
	return len(jobs)
}

func stat(src sources.Source, path string) (int64, time.Time, error) {
	if s, ok := src.(sources.Stater); ok {
		return s.Stat(path)
	}
	info, err := os.Stat(path)
	if err != nil {
		return 0, time.Time{}, err
	}
	return info.Size(), info.ModTime(), nil
}
