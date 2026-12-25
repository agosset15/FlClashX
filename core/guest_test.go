package core

import (
	"net/netip"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/metacubex/mihomo/component/geodata"
	"github.com/metacubex/mihomo/component/profile/cachefile"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel"
)

const guestFixture = `mode: global
mixed-port: 7777
allow-lan: true
external-controller: 0.0.0.0:9090
proxies:
  - {name: guest, type: socks5, server: 127.0.0.1, port: 1080}
proxy-groups:
  - {name: Telegram, type: select, proxies: [guest]}
rules:
  - DOMAIN-SUFFIX,t.me,Telegram
  - IP-CIDR,149.154.160.0/20,guest,no-resolve
  - DOMAIN-SUFFIX,example.org,guest
  - MATCH,DIRECT
`

func guestHome(t *testing.T) {
	t.Helper()
	// Applying a config also replaces Mihomo's process-wide inner tunnel.
	runningApplies(t)
	isRunning.Store(false)
	home := constant.Path.HomeDir()
	for _, file := range []string{"GEOIP.dat", "GEOSITE.dat"} {
		data, err := os.ReadFile(filepath.Join("..", "assets", "data", file))
		if err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(home, file), data, 0600); err != nil {
			t.Fatal(err)
		}
	}
}

func TestGuestLifecycle(t *testing.T) {
	guestHome(t)
	// Windows cannot remove an open database. Only close a cache this
	// test created, as other core tests share the same process.
	if db := cachefile.Cache().DB; db != nil && db.Path() == constant.Path.Cache() {
		t.Cleanup(func() { _ = db.Close() })
	}
	withCurrentConfig(t, nil)
	defer isInit.Store(isInit.Swap(true))
	if err := os.WriteFile(runningConfigPath(), []byte("mode: direct"), 0600); err != nil {
		t.Fatal(err)
	}
	// Match the sign-in endpoint's nested rule sets, without any real
	// credentials or external downloads.
	yaml := strings.Split(guestFixture, "rules:")[0] + `rule-providers:
  telegram_domains:
    type: http
    format: mrs
    behavior: domain
    url: https://cdn.kago.pro/d/mihomo/telegram_domains.mrs
  telegram_ips:
    type: http
    format: mrs
    behavior: ipcidr
    url: https://cdn.kago.pro/d/mihomo/telegram_ips.mrs
  geosite-private:
    type: http
    format: mrs
    behavior: domain
    url: https://cdn.kago.pro/d/mihomo/geosite-private.mrs
rules:
  - OR,((RULE-SET,telegram_domains),(RULE-SET,telegram_ips)),Telegram
  - DOMAIN-SUFFIX,dns.google,Telegram
  - MATCH,DIRECT
`
	if _, err := parseGuestConfig(guestConfig{YAML: strings.ReplaceAll(yaml, "cdn.kago.pro", "example.org")}); err == nil {
		t.Fatal("accepted unknown remote rules")
	}
	if !handleSetupGuestConfig(guestConfig{YAML: yaml, UA: "test"}) {
		t.Fatal("guest setup failed")
	}
	defer clearGuestConfig()
	mode := tunnel.Global
	if err := updateConfig(&UpdateParams{Mode: &mode}); err != nil {
		t.Fatal(err)
	}
	if currentConfig.General.Mode != tunnel.Rule || currentConfig.Proxies["guest"] == nil {
		t.Fatal("normal config update replaced guest rules")
	}
	checkGuestRoute(t, currentConfig.Rules, "t.me", "", "Telegram")
	checkGuestRoute(t, currentConfig.Rules, "", "149.154.167.50", "Telegram")
	checkGuestRoute(t, currentConfig.Rules, "dns.google", "", "DIRECT")
	handleStopListener()
	if guestFallback != nil || currentConfig.Proxies["guest"] != nil || lookupProxy("guest") != nil {
		t.Fatal("guest proxy survived listener stop")
	}
	if data, err := os.ReadFile(runningConfigPath()); err != nil || string(data) != "mode: direct" {
		t.Fatal("guest session changed the persisted config")
	}
}

func TestGuestRules(t *testing.T) {
	guestHome(t)
	cfg, err := parseGuestConfig(guestConfig{YAML: guestFixture})
	if err != nil {
		t.Fatal(err)
	}
	// Normally set by hub.ApplyConfig when the parsed configuration goes live.
	defer geodata.SetGeodataMode(geodata.GeodataMode())
	geodata.SetGeodataMode(cfg.General.GeodataMode)
	if cfg.General.Mode != tunnel.Rule || cfg.General.MixedPort != 0 || cfg.General.AllowLan || cfg.Controller.ExternalController != "" {
		t.Fatal("guest config inherited inbound or global settings")
	}
	for _, tc := range []struct{ host, ip, want string }{
		{"t.me", "", "Telegram"},
		{"", "149.154.167.50", "guest"},
		{"example.org", "", "DIRECT"},
		{"", "1.1.1.1", "DIRECT"},
		{"telegram.org", "", "DIRECT"}, // Allowed by the guard, absent from the subscription.
	} {
		checkGuestRoute(t, cfg.Rules, tc.host, tc.ip, tc.want)
	}
	for _, invalid := range []string{
		"", "<html>error</html>", "rules: [DIRECT]",
		strings.ReplaceAll(guestFixture, "MATCH,DIRECT", "MATCH,guest"),
		strings.ReplaceAll(guestFixture, "t.me,Telegram", "t.me,missing"),
		strings.ReplaceAll(guestFixture, "MATCH,DIRECT", "DOMAIN,example.org,DIRECT"),
	} {
		if _, err := parseGuestConfig(guestConfig{YAML: invalid}); err == nil {
			t.Error("accepted invalid guest config")
		}
	}
}

func checkGuestRoute(t *testing.T, rules []constant.Rule, host, ip, want string) {
	t.Helper()
	addr, _ := netip.ParseAddr(ip)
	md := &constant.Metadata{Host: host, DstIP: addr}
	for _, rule := range rules {
		if ok, target := rule.Match(md, constant.RuleMatchHelper{}); ok {
			if target != want {
				t.Errorf("%s %s routed to %q, want %q", host, ip, target, want)
			}
			return
		}
	}
	t.Errorf("no route for %s %s", host, ip)
}
