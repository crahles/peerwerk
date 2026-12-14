package main

import (
	"bytes"
	"crypto/ecdh"
	"crypto/rand"
	"fmt"
	"net/netip"
	"strings"
	"testing"
	"time"

	"golang.zx2c4.com/wireguard/conn/bindtest"
	"golang.zx2c4.com/wireguard/device"
	"golang.zx2c4.com/wireguard/tun/tuntest"
)

// Both the interface and the UDP transport are in memory. No host routes or sockets.
func TestEngineRoundTrip(t *testing.T) {
	var keys [2]*ecdh.PrivateKey
	for i := range keys {
		key, err := ecdh.X25519().GenerateKey(rand.Reader)
		if err != nil {
			t.Fatal(err)
		}
		keys[i] = key
	}
	transport := bindtest.NewChannelBinds()
	var handles [2]int32
	interfaces := [2]*tuntest.ChannelTUN{tuntest.NewChannelTUN(), tuntest.NewChannelTUN()}
	ips := [2]netip.Addr{netip.MustParseAddr("10.0.0.1"), netip.MustParseAddr("10.0.0.2")}
	for i, iface := range interfaces {
		other := 1 - i
		config := fmt.Sprintf("private_key=%x\nreplace_peers=true\npublic_key=%x\nendpoint=127.0.0.1:%d\nallowed_ip=%s/32\n",
			keys[i].Bytes(), keys[other].PublicKey().Bytes(), i+1, ips[other])
		handle := startDevice(iface.TUN(), transport[i], config)
		if handle < 0 {
			t.Fatal("Unable to start test device")
		}
		defer wgTurnOff(handle)
		handles[i] = handle
	}

	// No user packets or persistent keepalives. Prove an explicit health
	// check can establish a session with just the configured peer.
	if requestHandshake(handles[0], "invalid") || requestHandshake(handles[0], strings.Repeat("0", 64)) {
		t.Fatal("Accepted a malformed or unknown peer")
	}
	key := fmt.Sprintf("%x", keys[1].PublicKey().Bytes())
	if !requestHandshake(handles[0], key) {
		t.Fatal("Handshake request failed")
	}
	waitForHandshake := func(previous string) string {
		t.Helper()
		deadline := time.Now().Add(8 * time.Second)
		for {
			status, err := tunnelHandles[handles[0]].IpcGet()
			if err != nil {
				t.Fatal("Unable to read handshake status")
			}
			for line := range strings.SplitSeq(status, "\n") {
				if stamp, ok := strings.CutPrefix(line, "last_handshake_time_sec="); ok && stamp != "0" && stamp != previous {
					return stamp
				}
			}
			if time.Now().After(deadline) {
				t.Fatal("No authenticated reply to the handshake request")
			}
			time.Sleep(10 * time.Millisecond)
		}
	}
	first := waitForHandshake("")

	// ChannelBind has no destination on port 99. Restore only this peer's
	// endpoint, as the provider does, then require a fresh authenticated reply.
	setEndpoint := func(port int) {
		t.Helper()
		if err := tunnelHandles[handles[0]].IpcSet(fmt.Sprintf("public_key=%s\nendpoint=127.0.0.1:%d\n", key, port)); err != nil {
			t.Fatal("Endpoint update failed")
		}
	}
	setEndpoint(99)
	time.Sleep(device.RekeyTimeout + 50*time.Millisecond)
	if requestHandshake(handles[0], key) {
		t.Fatal("Probe unexpectedly reached the unavailable destination")
	}
	setEndpoint(1)
	if !requestHandshake(handles[0], key) {
		t.Fatal("Could not request a handshake after endpoint recovery")
	}
	waitForHandshake(first)

	for i, iface := range interfaces {
		packet := tuntest.Ping(ips[1-i], ips[i])
		select {
		case iface.Outbound <- packet:
		case <-time.After(5 * time.Second):
			t.Fatal("Interface blocked")
		}
		select {
		case received := <-interfaces[1-i].Inbound:
			if !bytes.Equal(packet, received) {
				t.Fatal("Packet mismatch")
			}
		case <-time.After(5 * time.Second):
			t.Fatal("Packet not delivered")
		}
	}
}
