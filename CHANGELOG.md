# v3.0.5 — 2026-12-28

- Add an optional `Leo-CDN.conf` for devices that have trouble downloading from GitHub Raw. The alternative uses jsDelivr for its own updates and all 22 managed lists. The original profile and routing are unchanged.
- Keep nine individual WeChat IPv4 addresses direct and two additional TikTok domains on the selected proxy when remote lists are missing.
- Prioritize the mainland Bank of China portal and selected mainland shopping and payment sites. Separate overseas banking and insurance hosts from mainland rules.
- Limit the Google China redirects to the intended hostnames. Keep the existing iCloud media, Douyin, Meta, YouTube and DNS policies.
- Check duplicate definitions, conflicting list entries and partial list availability. Reject an additional unconfirmed mainland IP range during refresh.
- Update the profile and its 22 lists at their existing addresses. The home-screen node remains independent.

# v3.0.4 — 2026-12-28

- Route iCloud Shared Albums partitions, Photos, content delivery, setup, gateway, CloudKit, LivePhotosKit and mainland iCloud hosts under `apzones.com` directly before the Apple group. Retain the proxy for Private Relay and other Apple addresses.
- Pin additional Meta media hosts, YouTube links and TikTok shared hosts in the profile. Add mainland Douyin media and live delivery domains after TikTok matching.
- Give DNS ports priority, cover listed encrypted resolver subdomains and DNSPod IPs, and use a second provider for encrypted fallback on the direct path.
- Test critical phone routes with and without remote lists. Keep the same profile URL, 22 list URLs and home-screen nodes.
- Keep seven additional TikTok suffixes and overseas HoYoverse domains out of the mainland list. Retry transient upstream download failures before validation.

# v3.0.3 — 2026-12-15

- Set the profile's `update-url` in `[General]` to the existing raw configuration URL. Leave all routing policies, DNS settings and 22 remote lists unchanged.
- Validate that the profile declares the exact update URL once. Document how to import a fresh copy when an older profile reports an invalid URL.

# v3.0.2 — 2026-12-15

- Refresh 10 of the 22 managed lists at their existing URLs. Keep home-screen nodes independent of routing updates.
- Prioritize WeChat Pay, Alipay, UnionPay, mainland banking, Douyin shopping, Jianying and Bilibili images. Retain nine individual WeChat IPv4 routes.
- Separate TikTok and CapCut API, static and CDN domains from the mainland lists. Cover overseas editions of Bilibili, payments, banking and retail in the proxy list.
- Limit ChinaDomain to domains and suffixes. Preserve reviewed mainland prefixes in ChinaIP and exclude nine unconfirmed or overseas additions from that list.
- Check remote file origins, service coverage, IPv4 overlaps and international routing during weekly refreshes.

# v3.0.1 — 2026-12-15

- Prioritize domestic cloud, audio, maps, sports and Bilibili CDN domains over broad proxy rules.
- Keep Huawei Cloud and Alibaba Cloud API domains direct. Match iCloud by its service domains and remove the broad iCloud keyword when refreshing Apple rules.
- Route overseas editions of Alipay, WeChat Pay and Bilibili, plus verified overseas ICBC and Bank of Communications sites, through the selected proxy.
- Route the TikTok developer API through the TikTok policy.

# v3.0.0 — 2026-12-15

- Prioritize WeChat service domains, mainland banking, Alipay, WeChat Pay, UnionPay and Cloud QuickPass, and common domestic apps.
- Restrict the managed WeChat snapshot to domain and CIDR rules so links opened in WeChat follow their destination's policy.
- Evaluate explicit overseas and managed proxy rules before the general `.cn` fallback. Keep overseas groups pinned to the selected node.
- Prioritize Douyin account, live and video domains. Route TikTok live and CDN hosts through the selected proxy, with host-specific exceptions on shared CDNs.
- Keep Starbucks China and Blued China direct. Narrow the Microsoft short-link rule and let Tencent Cloud traffic follow its service and regional rules.
- Validate representative payment, banking, WeChat, Douyin, TikTok and other overseas service routes during weekly refreshes.

# v2.2.1 — 2026-10-23

- Pin overseas categories, social media, and application DNS to the device's selected PROXY node.
- Remove category-specific automatic and regional choices so saved group selections cannot rotate the exit independently.
- Retain encrypted split DNS, unsupported-UDP rejection, IPv6 settings, and mandatory PayPal/ToDesk DIRECT rules.
- Validate fixed-node routing across all overseas categories and reject UDP-to-DIRECT fallback.

# v2.2.0 — 2026-10-23

- Pin PayPal and ToDesk domains to literal DIRECT before remote rule sets.
- Pin domestic routing to DIRECT and prevent cached DIRECT selections in overseas groups.
- Carry Tencent/game exceptions and the mdkj.lol proxy exception into the original configuration URL.
- Add routing and priority regressions; preserve existing managed-rule maintenance.

# Changelog

## v2.1.3 - 2026-08-06

- Changed DIRECT-domain resolution from proxy-exit DoH to AliDNS IP-literal DoH so WeChat and other mainland services receive local CDN answers without using ISP DNS.
- Kept proxy-domain resolution remote, retained encrypted Google/Cloudflare node-hostname DNS, and added `no-resolve` to China IP and `GEOIP,CN` rules to prevent local lookups during IP classification.
- Moved the AI managed set before broad Google and Microsoft rules, expanded it to 120 curated rules for Claude, Gemini, Copilot, Perplexity, Grok, Mistral, and other overseas AI services, and removed the generic GitHub API from the AI group.
- Added explicit DIRECT coverage for major mainland AI services including DeepSeek, Doubao, Kimi, Qwen, and Zhipu.
- Corrected preserved Apple and Telegram IPv6 ranges from `IP-CIDR` to `IP-CIDR6` and added inline address-family validation.
- Expanded validation to 46 structural checks, 142 representative routes, and all 119 managed AI domain/keyword first matches.

## v2.1.2 - 2026-08-06

- Added explicit high-priority routing for Azure-backed OpenAI endpoints so broad Microsoft Azure rules cannot capture them after an upstream rule refresh.
- Added four OpenAI Azure regression routes and a priority assertion to the validator.

## v2.1.1 - 2026-08-06

- Added a high-priority TikTok User-Agent rule so the broad China set cannot claim unmatched TikTok traffic.
- Tightened regional country-code filters to accept compact names such as `US01` without matching words such as `Australia` or `Russia`.
- Removed unrelated Snap Kit, Coca-Cola, and shared AppsFlyer hosts from the TikTok policy snapshot.
- Added negative regional-filter tests, managed rule syntax/CIDR validation, TikTok User-Agent validation, and an audited China/overseas overlap set.

## v2.1.0 - 2026-08-06

- Added a dedicated TikTok group and separated international TikTok traffic from the Douyin/ByteDance domestic fallback.
- Added common application-owned DoH endpoints and resolver IPs to the proxied DNS policy.
- Added curated international overrides so preserved legacy DIRECT entries cannot leak clearly overseas traffic.
- Moved broad overseas and China classification after service-specific and legacy rules to preserve selectable policy groups.
- Expanded regional node filters for flags, compact country codes, and Chinese node names.
- Removed overbroad `paypal` and `leak` keyword rules from managed snapshots.
- Added regression checks for rule-layer order, TikTok/Douyin separation, DNS endpoints, regional filters, and LAN `no-resolve` behavior.

## v2.0.0 - 2026-08-06

- Added selectable policy groups with explicit DIRECT/PROXY defaults.
- Added a dedicated PayPal group that defaults to DIRECT.
- Added automatic, fallback, and regional node selection groups.
- Routed application DoH through the DNS group and added encrypted node-hostname DNS.
- Added DNS port containment, proxy-only QUIC blocking, and IPv6 shutdown.
- Added 20 locally mirrored managed rule sets for domestic, overseas, payment, AI, social, and streaming coverage.
- Kept the legacy inline rules as a compatibility layer.
- Added repeatable rule-update and configuration-validation scripts.

## v1.0.0 - 2026-08-06

- Initial stable configuration with critical domestic and overseas rules.
- Added Google and Cloudflare DoH without system DNS fallback.
- Added IPv6 shutdown and a single `FINAL,PROXY` fallback.
