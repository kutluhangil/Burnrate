package ledger

import "math/bits"

// Minutes is a bit set of the 1,440 minutes of a day (a little more on a DST day folds onto 1,439).
type Minutes [23]uint64

func (m *Minutes) Set(i int) {
	i = min(max(i, 0), 1439)
	m[i/64] |= 1 << (i % 64)
}

func (m Minutes) Has(i int) bool { return m[i/64]&(1<<(i%64)) != 0 }

// Or returns the union of two sets.
func (m Minutes) Or(o Minutes) Minutes {
	for i := range m {
		m[i] |= o[i]
	}
	return m
}

// Count returns how many minutes are set.
func (m Minutes) Count() int {
	n := 0
	for _, w := range m {
		n += bits.OnesCount64(w)
	}
	return n
}
