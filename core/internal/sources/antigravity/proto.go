package antigravity

import (
	"errors"
	"net/url"
)

var errMalformed = errors.New("antigravity: malformed protobuf")

// field is one protobuf field: varints in num, length-delimited payloads in buf.
type field struct {
	no   uint64
	wire uint64
	num  uint64
	buf  []byte
}

// eachField walks the top-level fields of a protobuf message.
func eachField(b []byte, fn func(f field)) error {
	for len(b) > 0 {
		key, n := uvarint(b)
		if n == 0 {
			return errMalformed
		}
		b = b[n:]
		f := field{no: key >> 3, wire: key & 7}
		switch f.wire {
		case 0:
			v, n := uvarint(b)
			if n == 0 {
				return errMalformed
			}
			f.num, b = v, b[n:]
		case 1:
			if len(b) < 8 {
				return errMalformed
			}
			b = b[8:]
		case 2:
			l, n := uvarint(b)
			if n == 0 || uint64(len(b)-n) < l {
				return errMalformed
			}
			f.buf, b = b[n:n+int(l)], b[n+int(l):]
		case 5:
			if len(b) < 4 {
				return errMalformed
			}
			b = b[4:]
		default:
			return errMalformed
		}
		fn(f)
	}
	return nil
}

// uvarint decodes a varint and returns it with the bytes used, or 0 bytes if invalid.
func uvarint(b []byte) (uint64, int) {
	var v uint64
	for i := 0; i < len(b) && i < 10; i++ {
		v |= uint64(b[i]&0x7f) << (7 * i)
		if b[i] < 0x80 {
			return v, i + 1
		}
	}
	return 0, 0
}

// turn is the part of a gen_metadata row we use. Field numbers follow Antigravity's
// conversation store as documented by CodexBar's AntigravityProtoReader.
type turn struct {
	model      string // chat.19
	responseID string // chat.4.11
	input      int64  // chat.4.2: input not read from cache
	cacheRead  int64  // chat.4.5
	reasoning  int64  // chat.4.9
	output     int64  // chat.4.10, without reasoning
	seconds    int64  // chat.9.4.1 (older stores); newer ones keep the time on the step
	nanos      int64  // chat.9.4.2
	stepUUID   string // root.4, joins steps.metadata.12
	hasUsage   bool
}

func parseTurn(data []byte) (turn, bool) {
	var t turn
	found := false
	err := eachField(data, func(f field) {
		if f.no == 4 && f.wire == 2 {
			t.stepUUID = string(f.buf)
		}
		if f.no != 1 || f.wire != 2 {
			return
		}
		found = true
		_ = eachField(f.buf, func(c field) {
			switch {
			case c.no == 19 && c.wire == 2:
				t.model = string(c.buf)
			case c.no == 4 && c.wire == 2:
				t.hasUsage = true
				_ = eachField(c.buf, func(u field) {
					switch {
					case u.no == 2 && u.wire == 0:
						t.input = int64(u.num)
					case u.no == 5 && u.wire == 0:
						t.cacheRead = int64(u.num)
					case u.no == 9 && u.wire == 0:
						t.reasoning = int64(u.num)
					case u.no == 10 && u.wire == 0:
						t.output = int64(u.num)
					case u.no == 11 && u.wire == 2:
						t.responseID = string(u.buf)
					}
				})
			case c.no == 9 && c.wire == 2:
				_ = eachField(c.buf, func(g field) {
					if g.no == 4 && g.wire == 2 {
						t.seconds, t.nanos = parseTimestamp(g.buf)
					}
				})
			}
		})
	})
	return t, err == nil && found
}

// parseStep returns a step's UUID (metadata.12) and time (metadata.1).
func parseStep(meta []byte) (uuid string, sec, nanos int64) {
	_ = eachField(meta, func(f field) {
		switch {
		case f.no == 12 && f.wire == 2:
			uuid = string(f.buf)
		case f.no == 1 && f.wire == 2:
			sec, nanos = parseTimestamp(f.buf)
		}
	})
	return uuid, sec, nanos
}

// parseTrajectory reads the store's trajectory metadata: root is the conversation it belongs to
// (field 6: the store's own id, or its parent's for a sub-agent; only a UUID is accepted) and
// workspace the folder it worked in (field 7, a file:// URI), or "".
func parseTrajectory(meta []byte) (root, workspace string) {
	_ = eachField(meta, func(f field) {
		switch {
		case f.no == 6 && f.wire == 2 && isUUID(f.buf):
			root = string(f.buf)
		case f.no == 7 && f.wire == 2:
			if u, err := url.Parse(string(f.buf)); err == nil && u.Scheme == "file" && u.Path != "" {
				workspace = u.Path
			}
		}
	})
	return root, workspace
}

func isUUID(b []byte) bool {
	if len(b) != 36 {
		return false
	}
	for i, c := range b {
		switch i {
		case 8, 13, 18, 23:
			if c != '-' {
				return false
			}
		default:
			if !('0' <= c && c <= '9' || 'a' <= c && c <= 'f') {
				return false
			}
		}
	}
	return true
}

// parseTimestamp reads a google.protobuf.Timestamp; out-of-range values give zero.
func parseTimestamp(b []byte) (sec, nanos int64) {
	_ = eachField(b, func(f field) {
		switch {
		case f.no == 1 && f.wire == 0:
			sec = int64(f.num)
		case f.no == 2 && f.wire == 0:
			nanos = int64(f.num)
		}
	})
	if sec <= 0 || sec >= 253_402_300_800 || nanos < 0 || nanos > 999_999_999 {
		return 0, 0
	}
	return sec, nanos
}
