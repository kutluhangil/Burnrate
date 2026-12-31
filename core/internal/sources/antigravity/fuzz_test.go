package antigravity

import "testing"

// The databases hold another program's binary records.
func FuzzRecords(f *testing.F) {
	f.Add([]byte("\x0a\x04abcd\x10\x05"))
	f.Add([]byte("\x0a\xff\xff\xff\xff\xff\xff\xff\xff\x7f"))
	f.Fuzz(func(_ *testing.T, data []byte) {
		parseTurn(data)
		parseStep(data)
		parseTrajectory(data)
		parseTimestamp(data)
	})
}
