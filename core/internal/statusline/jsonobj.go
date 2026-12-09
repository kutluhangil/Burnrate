package statusline

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
)

// object is a JSON object that keeps its keys in file order, so changing one key leaves the rest
// of the user's settings where they were.
type object []field

type field struct {
	key string
	val json.RawMessage
}

var errNotObject = errors.New("not a JSON object")

func parseObject(data []byte) (object, error) {
	if len(bytes.TrimSpace(data)) == 0 {
		return object{}, nil
	}
	dec := json.NewDecoder(bytes.NewReader(data))
	if tok, err := dec.Token(); err != nil || tok != json.Delim('{') {
		return nil, errNotObject
	}
	var o object
	for dec.More() {
		tok, err := dec.Token()
		if err != nil {
			return nil, err
		}
		key, ok := tok.(string)
		if !ok {
			return nil, errNotObject
		}
		var raw json.RawMessage
		if err := dec.Decode(&raw); err != nil {
			return nil, err
		}
		o = append(o, field{key, raw})
	}
	if tok, err := dec.Token(); err != nil || tok != json.Delim('}') {
		return nil, errNotObject
	}
	if _, err := dec.Token(); err != io.EOF {
		return nil, errNotObject
	}
	return o, nil
}

func (o object) get(key string) (json.RawMessage, bool) {
	for _, f := range o {
		if f.key == key {
			return f.val, true
		}
	}
	return nil, false
}

// set replaces key in place, or adds it at the end.
func (o object) set(key string, val json.RawMessage) object {
	for i, f := range o {
		if f.key == key {
			out := append(object(nil), o...)
			out[i].val = val
			return out
		}
	}
	return append(append(object(nil), o...), field{key, val})
}

func (o object) del(key string) object {
	out := make(object, 0, len(o))
	for _, f := range o {
		if f.key != key {
			out = append(out, f)
		}
	}
	return out
}

// encode writes the object indented by two spaces, as Claude Code writes its settings.
func (o object) encode() []byte {
	if len(o) == 0 {
		return []byte("{}\n")
	}
	var b bytes.Buffer
	b.WriteString("{")
	for i, f := range o {
		if i > 0 {
			b.WriteString(",")
		}
		key, _ := json.Marshal(f.key)
		b.WriteString("\n  ")
		b.Write(key)
		b.WriteString(": ")
		if err := json.Indent(&b, f.val, "  ", "  "); err != nil {
			b.Write(f.val)
		}
	}
	b.WriteString("\n}\n")
	return b.Bytes()
}
