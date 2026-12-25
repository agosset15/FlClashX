package core

import (
	"errors"

	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel"
)

type guestConfig struct {
	YAML string `json:"yaml"`
	UA   string `json:"ua"`
}

// Prepared before the guest configuration changes Mihomo's global defaults.
// Guarded by configMu, non-nil only while a guest configuration is installed.
var guestFallback *config.Config

// Keep the normal config.yaml intact, including for Android quick starts.
// The temporary config has no controller, LAN ports or user-supplied overrides.
func handleSetupGuestConfig(input guestConfig) bool {
	configMu.Lock()
	defer configMu.Unlock()
	if !isInit.Load() || isRunning.Load() || guestFallback != nil {
		return false
	}
	cfg, err := parseGuestConfig(input)
	if err != nil {
		return false
	}
	empty, err := config.ParseRawConfig(config.DefaultRawConfig())
	if err != nil {
		return false
	}
	guestFallback = empty
	skipCertVerify.Store(false)
	installConfig(cfg, nil, nil)
	return true
}

// Drop guest credentials even if the native service stops independently of
// Flutter or restoring the selected profile fails.
func clearGuestConfig() {
	if guestFallback != nil {
		installConfig(guestFallback, nil, nil)
		guestFallback = nil
	}
}

var errGuestConfig = errors.New("invalid Telegram guest configuration")

// Even if a subscription changes, only Telegram destinations may reach its
// rules. Use the same geodata shipped with the app for both IPs and domains.
const guestDirectRule = "NOT,((OR,((GEOSITE,telegram),(GEOIP,telegram,no-resolve)))),DIRECT"

// Resolve the endpoint's MetaCubeX lists from bundled geodata. Keeping the
// provider names lets Mihomo evaluate nested RULE-SET expressions unchanged,
// without a GitHub dependency or a persistent provider cache at sign-in.
func guestRuleProvider(provider map[string]any) (map[string]any, error) {
	if provider["type"] == "inline" {
		return provider, nil
	}
	if provider["type"] != "http" || provider["format"] != "mrs" {
		return nil, errGuestConfig
	}
	const raw = "https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/meta/geo/"
	const github = "https://github.com/MetaCubeX/meta-rules-dat/raw/meta/geo/"
	const cdn = "https://cdn.kago.pro/d/mihomo/"
	var rule, behavior string
	switch provider["url"] {
	case cdn + "telegram_domains.mrs", github + "geosite/telegram.mrs", raw + "geosite/telegram.mrs":
		rule, behavior = "GEOSITE,telegram", "domain"
	case cdn + "telegram_ips.mrs", github + "geoip/telegram.mrs", raw + "geoip/telegram.mrs":
		rule, behavior = "GEOIP,telegram,no-resolve", "ipcidr"
	case cdn + "geosite-private.mrs", github + "geosite/private.mrs", raw + "geosite/private.mrs":
		rule, behavior = "GEOSITE,private", "domain"
	default:
		return nil, errGuestConfig
	}
	if provider["behavior"] != behavior {
		return nil, errGuestConfig
	}
	return map[string]any{"type": "inline", "behavior": "classical", "payload": []string{rule}}, nil
}

func parseGuestConfig(input guestConfig) (*config.Config, error) {
	source, err := config.UnmarshalRawConfig([]byte(input.YAML))
	if err != nil || len(source.Rule) < 2 || len(source.Proxy)+len(source.ProxyProvider) == 0 {
		return nil, errGuestConfig
	}
	for _, provider := range source.ProxyProvider {
		if provider["type"] != "inline" {
			return nil, errGuestConfig
		}
	}
	for name, provider := range source.RuleProvider {
		source.RuleProvider[name], err = guestRuleProvider(provider)
		if err != nil {
			return nil, err
		}
	}
	raw := config.DefaultRawConfig()
	raw.Mode = tunnel.Rule
	raw.GlobalUA = input.UA
	raw.GeodataMode = true
	raw.Proxy, raw.ProxyGroup = source.Proxy, source.ProxyGroup
	raw.ProxyProvider, raw.RuleProvider = source.ProxyProvider, source.RuleProvider
	raw.SubRules = source.SubRules
	raw.Rule = append([]string{guestDirectRule}, source.Rule...)
	raw.Profile = config.RawProfile{}
	raw.Tun.Enable = !isAndroid
	raw.Tun.Device = "KAGO"
	raw.DNS.Enable = true
	raw.DNS.EnhancedMode = constant.DNSFakeIP
	raw.DNS.NameServer = []string{"https://dns.google/dns-query", "https://cloudflare-dns.com/dns-query"}
	cfg, err := config.ParseRawConfig(raw)
	if err != nil {
		return nil, err
	}
	var routesProxy bool
	for i, rule := range cfg.Rules {
		if rule.RuleType() == constant.MATCH {
			if i != len(cfg.Rules)-1 || rule.Adapter() != "DIRECT" {
				return nil, errGuestConfig
			}
		} else if target := rule.Adapter(); target != "DIRECT" && target != "REJECT" && target != "PASS" {
			routesProxy = true
		}
	}
	if !routesProxy || cfg.Rules[len(cfg.Rules)-1].RuleType() != constant.MATCH {
		return nil, errGuestConfig
	}
	return cfg, nil
}
