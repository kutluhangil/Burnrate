// Package scan brings the ledger up to date with every source's files.
package scan

import (
	"os"
	"runtime"
	"sync"
	"time"

	"github.com/kutluhangil/Burnrate/core/internal/ledger"
	"github.com/kutluhangil/Burnrate/core/internal/model"
	"github.com/kutluhangil/Burnrate/core/internal/sources"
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

	done := 0
	for o := range read(jobs) {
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

// FillProjects reads every known file of the given sources from the start once and files its
// records by project, for a ledger kept before projects were. Totals are not touched.
func FillProjects(l *ledger.Ledger, srcs []sources.Source) {
	var jobs []job
	for _, src := range srcs {
		paths, err := src.Files()
		if err != nil {
			continue
		}
		for _, p := range paths {
			if _, known := l.Files[p]; known {
				jobs = append(jobs, job{src: src, path: p})
			}
		}
	}
	seen := map[uint64]struct{}{}
	for o := range read(jobs) {
		if o.err == nil || len(o.res.Records) > 0 {
			l.FillProjects(o.src.ID(), o.path, o.res, seen)
		}
	}
	l.ProjectsFilled = true
}

// FillSeries reads every known file of the given sources from the start once and files its
// recent records in the series and the sessions list, for a ledger kept before either was.
// Files untouched since the retention window began cannot hold a recent record and are skipped.
func FillSeries(l *ledger.Ledger, srcs []sources.Source, now time.Time) {
	var jobs []job
	for _, src := range srcs {
		paths, err := src.Files()
		if err != nil {
			continue
		}
		for _, p := range paths {
			f, known := l.Files[p]
			if known && now.Sub(f.Cursor.ModTime) <= ledger.Retention {
				jobs = append(jobs, job{src: src, path: p})
			}
		}
	}
	seen := map[uint64]struct{}{}
	for o := range read(jobs) {
		if o.err == nil || len(o.res.Records) > 0 {
			l.FillSeries(o.src.ID(), o.path, o.res, seen, now)
		}
	}
	l.SeriesFilled = true
}

// read parses the jobs in parallel and delivers the results one at a time.
func read(jobs []job) <-chan outcome {
	results := make(chan outcome)
	if len(jobs) == 0 {
		close(results)
		return results
	}
	work := make(chan job)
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
	return results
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
