# Shadowrocket Business Config

Long-running routing configuration for iPhone Shadowrocket.

## Subscription URL

```text
https://raw.githubusercontent.com/Leo-Kate/shadowrocket-business-config/main/Shadowrocket_Business_Stable.conf
```

Add a configuration from URL in Shadowrocket and paste the address above. Updates to `main` keep the same subscription URL.

## Policy Groups

| Group | Default | Purpose |
| --- | --- | --- |
| `Domestic` | `DIRECT` | Mainland China services and `GEOIP,CN` |
| `PayPal` | `DIRECT` | Mandatory DIRECT for PayPal; rules use literal DIRECT |
| `Apple` | `PROXY` | Apple and iCloud services |
| `Microsoft` | `PROXY` | Microsoft, Office, Outlook, and Windows services |
| `Google` | `PROXY` | Google and Gmail |
| `AI` | `PROXY` | OpenAI, Claude, Gemini, Copilot, and other overseas AI services |
| `Social` | `PROXY` | Meta, Instagram, Threads, Reddit, WhatsApp, X, and LinkedIn |
| `Telegram` | `PROXY` | Telegram domains and IP ranges |
| `YouTube` | `PROXY` | YouTube and video delivery domains |
| `TikTok` | `PROXY` | TikTok, CapCut, and international ByteDance products |
| `Streaming` | `PROXY` | Netflix, Disney, Spotify, and related media services |
| `DNS` | `PROXY` | Application-owned DNS transport containment |
| `Global` | `PROXY` | Other known overseas services |
| `Final` | `PROXY` | Unmatched traffic |

`Auto`, `Fallback`, `Hong Kong`, `Taiwan`, `Japan`, `Singapore`, `Korea`, and `United States` remain available as optional node views, but overseas categories no longer reference them. Those views dynamically select nodes from the subscriptions already installed in Shadowrocket. Regional filters recognize common English, compact country-code, flag, and Chinese node names while preventing country codes inside longer words from matching the wrong region. No nodes are embedded in this repository.

## Required Shadowrocket Mode

- Set Shadowrocket global routing to `Configuration` (`配置`), not `Proxy` (`代理`).
- `Domestic` and `PayPal` are pinned to `DIRECT`. PayPal, ToDesk, and core WeChat domains also use literal `DIRECT` rules before every remote rule set, so an old saved group selection cannot send them to a proxy.
- Update this configuration from its existing URL, activate it, and reconnect Shadowrocket once to close old proxy connections.
- Overseas categories, including `Social`, `TikTok`, `Telegram`, `YouTube`, `DNS`, `Global`, and `Final`, are pinned to `PROXY`. Select the intended fixed node on the home screen for each device; a failed proxy does not fall back to DIRECT.
- Shadowrocket can retain an old manual policy selection after a subscription update. The `policy-select-name` values define clean-import defaults but do not override a selection already saved by the app.

## DNS And IPv6

- DIRECT domains use AliDNS IP-literal DoH so mainland services receive a nearby CDN answer without using an ISP resolver.
- Proxy domains are resolved remotely by the selected proxy server rather than by the DIRECT-domain DoH path.
- `proxy-dns-server` uses Google and Cloudflare IP-literal DoH to resolve node hostnames without system DNS or a bootstrap lookup.
- `dns-fallback-system = false`, `dns-direct-system = false`, and encrypted fallback resolvers prevent system DNS fallback.
- `hijack-dns = *:53` intercepts hard-coded plaintext DNS.
- Port 53, DNS-over-TLS port 853, and common application-owned DoH endpoints are routed through the `DNS` policy group.
- `block-quic = all-proxy` prevents proxied UDP/443 from bypassing an incompatible node.
- `ipv6 = false` and `prefer-ipv6 = false` prevent application IPv6 bypass.
- China IP and `GEOIP,CN` rules use `no-resolve`, so an unknown overseas hostname is not locally resolved merely to test whether its answer is in China.

Application-owned DoH is HTTPS traffic and cannot be generically rewritten without TLS interception. Known providers are pinned to `DNS`; unknown providers fall through the overseas rules and `Final`, both of which default to `PROXY`. The profile's own DIRECT-domain DoH transport is handled by Shadowrocket's resolver, while literal resolver traffic from applications remains covered by routing rules. Azure-backed OpenAI and Copilot endpoints are explicitly placed before the broad Microsoft set.

## Routing Layers

Rules are evaluated in this order:

1. Mandatory PayPal, ToDesk, Tencent/game, and private-network exceptions; `mdkj.lol` stays proxied
2. Critical domestic services
3. Overseas AI rules before broad Google and Microsoft rules
4. Other critical overseas service rules
5. Service-specific managed rule sets
6. Curated international overrides for legacy DIRECT entries
7. Preserved legacy rules
8. Broad overseas and mainland China rule sets
9. `GEOIP,CN,Domestic,no-resolve`
10. `FINAL,Final`

TikTok-specific rules are evaluated before the shared ByteDance fallback, so TikTok stays proxied while Douyin remains direct. Mainland AI services such as DeepSeek, Doubao, Kimi, Qwen, and Zhipu stay in `Domestic`; overseas AI services are evaluated in `AI` before vendor-wide Google, Microsoft, X, and CDN rules. Broad overseas classification is evaluated before the general `.cn` fallback and broad mainland classification, with audited domestic overlap exceptions above those layers.

Core WeChat domains cover login, message transport, media, file transfer, mini program infrastructure, and payment. The weekly WeChat snapshot accepts exact domains, domain suffixes, and explicit CIDRs. Links opened inside WeChat follow the destination's policy. Mainland banking, Alipay and Ant Group, WeChat Pay, UnionPay and Cloud QuickPass, and common domestic retail, delivery, transport, map, and short-video services have priority rules before the managed rule sets.

The local `rules/` snapshots are sourced from the MIT-licensed [Repcz/Tool](https://github.com/Repcz/Tool) Shadowrocket rules. See `THIRD_PARTY_NOTICES.md`.

## Maintenance

GitHub checks upstream managed rules every Monday at 11:23 Asia/Shanghai. A change must pass the complete validator before the automation updates the single `automation/managed-rules` review pull request. The workflow never pushes an upstream refresh directly to `main`, so the fixed subscription URL changes only after review.

The refresh also runs when its workflow or maintenance scripts change. Review publication has its own regression checks. If repository policy prevents `GITHUB_TOKEN` from creating a new pull request, validated changes stay on the review branch and the run reports an explicit warning with a manual compare link. Existing pull requests continue to be updated. Download, validation, branch publication, and other GitHub API failures still fail the run. This does not enable automatic approval or merging, or change notification preferences.

Refresh managed rule snapshots from their upstream source:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\update-rules.ps1
```

Review the diff and run routing validation before committing. The `v1.0.0` Git tag is the original rollback point.

This profile controls traffic while Shadowrocket is active in Configuration mode. It is not an OS-level always-on VPN or a kill switch when the VPN is stopped. Actual public IP, DNS, and IPv6 behavior must be verified on each device and network; DNS resolver IPs do not have to equal the proxy exit IP. Domestic and explicit DIRECT services intentionally use the local network.

GitHub Actions runs the same configuration validator on every push and pull request, so future rule changes cannot reach `main` with broken policy references, routing order, or representative service regressions.

## Node Safety

Never commit node passwords, UUIDs, private keys, or subscription tokens. Keep node subscriptions private and configured separately in Shadowrocket.

## Personal routing (2026-10-23)

PayPal and ToDesk use the device's current network exit. On a mainland network this is the local mainland IP. DIRECT does not create a mainland IP when the device itself is abroad. ToDesk domain coverage follows its official `*.todesk.com` firewall guidance: https://www.todesk.com/helpcenter/solo-63.html . iOS cannot use Windows process rules; unknown relay IPs may still require a connection-log check on the actual phone. No broad UDP port bypass is enabled.

Clash subscriptions are maintained at the existing Sublink Worker URL separately. Updating Shadowrocket node subscriptions alone does not refresh this routing configuration. Keep global routing on Configuration. The URL above is unchanged.

After updating the configuration on an iPhone, check login, messaging, attachment transfer, a voice call, and a mini program on both Wi-Fi and cellular data. Check that the affected connections show `DIRECT` or `Domestic` and that an overseas site opened inside WeChat follows its own policy.
