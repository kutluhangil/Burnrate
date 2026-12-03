package sources

import (
	"bufio"
	"bytes"
	"errors"
	"io"
)

// EachLine calls fn for every complete line (without the newline) read from r, which starts at
// byte offset start. It returns the offset just past the last complete line, so a line still being
// written is read again next time. Lines of any length are supported.
func EachLine(r io.Reader, start int64, fn func(line []byte)) (int64, error) {
	br := bufio.NewReaderSize(r, 1<<20)
	offset := start
	var long []byte
	for {
		chunk, err := br.ReadSlice('\n')
		switch {
		case errors.Is(err, bufio.ErrBufferFull):
			long = append(long, chunk...)
			continue
		case err == nil:
			line := chunk
			if long != nil {
				line = append(long, chunk...)
				long = nil
			}
			offset += int64(len(line))
			fn(bytes.TrimRight(line, "\r\n"))
		case errors.Is(err, io.EOF):
			return offset, nil // a trailing partial line is left for the next read
		default:
			return offset, err
		}
	}
}
