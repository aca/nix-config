// Show waybar only while a Super key is held: reads key events from
// /dev/input (needs the "input" group) because mango does not report
// modifier state to clients. Sends SIGUSR1 (waybar on-sigusr1=SHOW) on
// press and SIGUSR2 (on-sigusr2=HIDE) on release.
package main

import (
	"encoding/binary"
	"io"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"sync"
	"syscall"
	"time"
)

const (
	evKey        = 1
	keyLeftMeta  = 125
	keyRightMeta = 126
)

type keyEvent struct {
	code  uint16
	value int32
}

// struct input_event on 64-bit: 16-byte timeval + type u16 + code u16 + value s32
func watch(path string, ch chan<- keyEvent, done func()) {
	defer done()
	f, err := os.Open(path)
	if err != nil {
		return
	}
	defer f.Close()
	buf := make([]byte, 24)
	for {
		if _, err := io.ReadFull(f, buf); err != nil {
			return
		}
		typ := binary.LittleEndian.Uint16(buf[16:18])
		code := binary.LittleEndian.Uint16(buf[18:20])
		value := int32(binary.LittleEndian.Uint32(buf[20:24]))
		if typ == evKey && (code == keyLeftMeta || code == keyRightMeta) && value != 2 {
			ch <- keyEvent{code, value}
		}
	}
}

func main() {
	// pkill's "waybar" pattern below also matches this process; ignore the signals
	signal.Ignore(syscall.SIGUSR1, syscall.SIGUSR2)

	events := make(chan keyEvent)
	var mu sync.Mutex
	open := map[string]bool{}
	scan := func() {
		paths, _ := filepath.Glob("/dev/input/event*")
		for _, p := range paths {
			mu.Lock()
			if !open[p] {
				open[p] = true
				go watch(p, events, func() {
					mu.Lock()
					delete(open, p)
					mu.Unlock()
				})
			}
			mu.Unlock()
		}
	}
	scan()

	tick := time.Tick(10 * time.Second) // pick up hotplugged keyboards
	held := map[uint16]bool{}
	for {
		select {
		case <-tick:
			scan()
		case e := <-events:
			if e.value == 1 {
				if len(held) == 0 {
					exec.Command("pkill", "-USR1", "waybar").Run()
				}
				held[e.code] = true
			} else {
				delete(held, e.code)
				if len(held) == 0 {
					exec.Command("pkill", "-USR2", "waybar").Run()
				}
			}
		}
	}
}
