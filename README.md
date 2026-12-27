# Shadowrocket Business Config

Long-running routing configuration for iPhone Shadowrocket.

## Shadowrocket configuration URL

```text
https://raw.githubusercontent.com/Leo-Kate/shadowrocket-business-config/main/Shadowrocket_Business_Stable.conf
```

1. 已有配置能正常更新时，直接在「配置」页更新。首次添加或旧配置提示「错误的 URL」时，保留旧配置，点「＋」粘贴上面的完整地址，下载一份新配置。如提示重名，先备份或重命名旧文件。
2. 查看新文件首行是否为 `v3.0.5`，确认 `[General]` 下的 `update-url` 指向上面的地址。选「使用配置」。
3. 一并刷新配置引用的 22 份远程规则集，无需逐条添加。全局路由选「配置」，首页保留原节点，重连一次。单独更新名单会保留旧主配置的优先规则，例如工行巴黎、莫斯科分行的子域名仍可能走直连。

如果从「＋」也无法下载，在同一部手机、同一网络下用 Safari 打开上面的地址，检查能否读到配置正文。旧文件可能没有保存可用的更新地址，线上发布新版不会自动改写手机里的旧文件。

### 原文件经常更新失败时

在「配置」页点「＋」，把下面的地址作为新配置添加一次。先保留原文件，选择使用 `Leo-CDN.conf`，刷新它引用的规则集，重连后在这个新文件旁点「更新」复测。首页节点保持不变。原文件仍使用原地址，两个文件不会自动切换。

```text
https://cdn.jsdelivr.net/gh/Leo-Kate/shadowrocket-business-config@main/Leo-CDN.conf
```

备用配置和 22 份规则集均由 jsDelivr 分发，规则顺序、节点策略与 DNS 设置和原版相同。缓存可能使新发布的内容晚一些生效。需要立即取得新版或备用地址无法访问时，可以切回原文件。两条地址仅用于公开配置，请勿把私有节点或订阅信息拼到地址中。

Use the original file for GitHub Raw updates or add `Leo-CDN.conf` once for jsDelivr updates. Each profile updates from its own URL. Refresh the active profile and its 22 lists together. The home-screen node stays independent of the profile.

## Policy Groups

| Group | Default | Purpose |
| --- | --- | --- |
| `Domestic` | `DIRECT` | Mainland China services and `GEOIP,CN` |
| `PayPal` | `DIRECT` | Mandatory DIRECT for PayPal; rules use literal DIRECT |
| `Apple` | `PROXY` | Apple services, including Private Relay, subject to the iCloud and China exceptions below |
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

- DIRECT domains use AliDNS DoH with DNSPod as an independent encrypted fallback. Both use IP addresses to avoid an initial hostname lookup.
- For proxied connections, the profile requests remote resolution when the app supplies a hostname and the proxy protocol supports it.
- `proxy-dns-server` specifies Google and Cloudflare DoH for the proxy node's own hostname. Check application DNS separately.
- `dns-fallback-system = false` and `dns-direct-system = false` disable the profile's system resolver fallback and direct system lookups.
- `hijack-dns = *:53` requests interception of port 53 queries that enter the tunnel.
- Port 53, DNS-over-TLS port 853, and common application-owned DoH endpoints are routed through the `DNS` policy group.
- `block-quic = all-proxy` targets proxied QUIC traffic. The profile rejects unsupported UDP relay requests.
- `ipv6 = false` and `prefer-ipv6 = false` configure the tunnel for IPv4. Verify actual IPv6 routing on dual-stack Wi-Fi and cellular networks after reconnecting and waking the phone.
- China IP and `GEOIP,CN` rules use `no-resolve`, so an unknown overseas hostname is not locally resolved merely to test whether its answer is in China.

Application-owned DoH uses HTTPS. The profile routes listed resolver hosts, their subdomains and listed resolver IPs through `DNS`. Other HTTPS endpoints follow ordinary destination rules, including domestic matches. The profile's own resolver handles DIRECT-domain queries. Check the actual DNS path on each device and network.

## Routing Layers

Rules are evaluated in this order:

1. DNS ports, mandatory direct destinations, the subscription service and listed DNS endpoints
2. Critical domestic services
3. Overseas AI rules before broad Google and Microsoft rules
4. Other critical overseas service rules
5. iCloud media exceptions, Apple addresses, social media and TikTok host rules, then the service-specific lists and shared ByteDance fallback
6. Curated international overrides for legacy DIRECT entries
7. Preserved legacy rules
8. Broad overseas and mainland China rule sets
9. `GEOIP,CN,Domestic,no-resolve`
10. `FINAL,Final`

TikTok-specific rules are evaluated before the shared ByteDance fallback, so TikTok stays proxied while Douyin remains direct. Mainland AI services such as DeepSeek, Doubao, Kimi, Qwen, and Zhipu stay in `Domestic`; overseas AI services are evaluated in `AI` before vendor-wide Google, Microsoft, X, and CDN rules. Broad overseas classification is evaluated before the general `.cn` fallback and broad mainland classification, with audited domestic overlap exceptions above those layers.

Core WeChat domains cover login, message transport, media, file transfer, mini program infrastructure, and payment. The weekly WeChat snapshot accepts exact domains, domain suffixes, and explicit CIDRs. Links opened inside WeChat follow the destination's policy. Mainland banking, Alipay and Ant Group, WeChat Pay, UnionPay and Cloud QuickPass, and common domestic retail, delivery, transport, map, and short-video services have priority rules before the managed rule sets.

The local `rules/` snapshots are sourced from the MIT-licensed [Repcz/Tool](https://github.com/Repcz/Tool) Shadowrocket rules. See `THIRD_PARTY_NOTICES.md`.

### What to check on the phone

共享相册取视频和社媒上传分两步进行。配置将共享相册分区主机、照片与内容域名、iCloud 设置和网关、CloudKit、LivePhotosKit 及[中国大陆 iCloud 服务](https://support.apple.com/zh-cn/101555)的 `apzones.com` 设为直连。其他应用使用这些相同主机时也会直连。`www.icloud.com`、`mail.icloud.com`、隐私中继和 Apple IP 段沿用代理，原有中国区例外保留。共享相册编号主机的通配规则需要支持 `DOMAIN-WILDCARD` 的小火箭版本（[2.2.65 起](https://t.me/ShadowrocketNews/960)）。

先在一台手机上保持小火箭开启，在「照片」里播放一段未缓存的共享相册视频，拖到后半段。再在 Instagram 里选另一段未缓存的视频，确认能预览，无需公开发布。播放已缓存的视频无法检验云端取回。抖音需在锁屏唤醒、后台切回和 Wi-Fi 切换后复测。若失败，只记录时间、域名、策略和错误类型，隐藏完整链接、账号、节点与相册内容。

| 在 Wi-Fi 和蜂窝网络下分别检查 | 新连接应显示的策略 |
| --- | --- |
| 微信消息、图片、小程序、微信支付页面 | `DIRECT` 或 `Domestic → DIRECT` |
| 共享相册的 `p*-sharedstreams.icloud.com` 和 `*.icloud-content.com` | `DIRECT` |
| Instagram 或 Facebook 的上传及媒体连接 | `Social → PROXY` |
| YouTube 的上传、视频和 API | `YouTube → PROXY` 或 `Google → PROXY` |
| 支付宝、云闪付、国内银行首页、抖音直播、剪映 | `Domestic → DIRECT` 或 `DIRECT` |
| TikTok、CapCut 国际版 | `TikTok → PROXY` |
| WhatsApp、Telegram | 对应分组 → `PROXY` |

检查首页和连接记录就可以，无需付款。直连使用手机当前网络的出口。规则按每条连接的域名或 IP 匹配，App 内打开的第三方网站会单独判断。中行同一主机 `www.bankofchina.com` 上的国内外页面共用直连策略。支付宝和银联共享的支付服务保留直连。海外独立域名按各自规则处理。

## Maintenance

GitHub checks upstream managed rules every Monday at 11:23 Asia/Shanghai. A change must pass the complete validator before the automation updates the `automation/managed-rules` review branch. The fixed configuration URL follows `main` after review.

The refresh limits ChinaDomain to host and suffix rules and removes known international services. ChinaIP and service-specific lists own the IP rules. Check newly added and removed ranges against regional allocations and routing announcements before merging. The validator rejects overlap with the reviewed exclusions even when the upstream prefix length changes. Review the pinned prefixes periodically.

The main profile duplicates nine reviewed WeChat IPv4 host routes from the WeChat list. Each uses a single /32 so these connections still go direct if the list is unavailable. New ranges and changes to existing prefixes require review before publication.

The refresh also runs when its workflow or maintenance scripts change. Review publication has its own regression checks. If repository policy prevents `GITHUB_TOKEN` from creating a new pull request, validated changes stay on the review branch and the run reports an explicit warning with a manual compare link. Existing pull requests continue to be updated. Download, validation, branch publication, and other GitHub API failures still fail the run. This does not enable automatic approval or merging, or change notification preferences.

Refresh managed rule snapshots from their upstream source:

```powershell
pwsh -NoProfile -File .\scripts\update-rules.ps1
pwsh -NoProfile -File .\scripts\validate-config.ps1
pwsh -NoProfile -File .\scripts\sync-cdn-profile.ps1
pwsh -NoProfile -File .\scripts\sync-cdn-profile.ps1 -Check
pwsh -NoProfile -File .\scripts\test-update-review-pr.ps1
```

Edit only the source profile, regenerate `Leo-CDN.conf`, and include both in the same commit. CI compares the alternate profile byte for byte after substituting the 23 download addresses. A rules-only refresh uses the same list files. Review the diff and run routing validation before committing. The `v1.0.0` Git tag is the original rollback point.

This profile controls traffic while Shadowrocket is active in Configuration mode. It is not an OS-level always-on VPN or a kill switch when the VPN is stopped. Actual public IP, DNS, and IPv6 behavior must be verified on each device and network; DNS resolver IPs do not have to equal the proxy exit IP. Domestic and explicit DIRECT services intentionally use the local network.

GitHub Actions runs the same configuration validator on pushes and pull requests. It checks policy references, routing order, remote-list content and representative service domains. For critical phone destinations it checks the built-in rules alone and every matching list that could win if earlier lists are missing. The tests simulate rule matching. Verify the actual network exit on the iPhone.

## Node Safety

Never commit node passwords, UUIDs, private keys, or subscription tokens. Keep node subscriptions private and configured separately in Shadowrocket.

## Personal routing (2026-10-23)

PayPal and ToDesk use the device's current network exit. On a mainland network this is the local mainland IP. DIRECT does not create a mainland IP when the device itself is abroad. ToDesk domain coverage follows its official `*.todesk.com` firewall guidance: https://www.todesk.com/helpcenter/solo-63.html . iOS cannot use Windows process rules; unknown relay IPs may still require a connection-log check on the actual phone. No broad UDP port bypass is enabled.

Clash subscriptions are maintained at the existing Sublink Worker URL separately. Updating Shadowrocket node subscriptions alone does not refresh this routing configuration. Keep global routing on Configuration. The URL above is unchanged.

After updating the configuration on an iPhone, check login, messaging, attachment transfer, a voice call, and a mini program on both Wi-Fi and cellular data. Check that the affected connections show `DIRECT` or `Domestic` and that an overseas site opened inside WeChat follows its own policy.
