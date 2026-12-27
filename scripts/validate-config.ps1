[CmdletBinding()]
param(
    [string]$ConfigPath
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $ConfigPath) {
    $ConfigPath = Join-Path $repoRoot 'Shadowrocket_Business_Stable.conf'
}
$rulesDir = Join-Path $repoRoot 'rules'
$lines = Get-Content -LiteralPath $ConfigPath -Encoding UTF8
$failures = New-Object System.Collections.Generic.List[string]

function Add-Check {
    param(
        [string]$Name,
        [bool]$Passed,
        [string]$Detail
    )

    if (-not $Passed) {
        $script:failures.Add("$Name`: $Detail")
    }
    [pscustomobject]@{ Check = $Name; Pass = $Passed; Detail = $Detail }
}

$sections = @()
$section = ''
$general = @{}
$duplicateDefinitions = @()
$rewrites = @()
$updateUrlCount = 0
$groups = @{}
$rules = @()

for ($index = 0; $index -lt $lines.Count; $index++) {
    $trimmed = $lines[$index].Trim()

    if ($trimmed -match '^\[([^]]+)\]$') {
        $section = $Matches[1]
        $sections += [pscustomobject]@{ Name = $section; Line = $index + 1 }
        continue
    }

    if (-not $trimmed -or $trimmed.StartsWith('#')) {
        continue
    }

    # Also reject a second update address pasted into another section.
    if ($trimmed -match '^update-url\s*=') { $updateUrlCount++ }

    if ($section -eq 'General' -and $trimmed.Contains('=')) {
        $pair = $trimmed.Split('=', 2)
        $name = $pair[0].Trim().ToLowerInvariant()
        if ($general.ContainsKey($name)) { $duplicateDefinitions += "General $name" }
        $general[$name] = $pair[1].Trim()
        continue
    }

    if ($section -eq 'Proxy Group' -and $trimmed.Contains('=')) {
        $pair = $trimmed.Split('=', 2)
        $name = $pair[0].Trim()
        $parts = @($pair[1].Split(',') | ForEach-Object { $_.Trim() })
        $members = @($parts | Select-Object -Skip 1 | Where-Object { -not $_.Contains('=') })
        $options = @($parts | Select-Object -Skip 1 | Where-Object { $_.Contains('=') })
        if ($groups.ContainsKey($name)) { $duplicateDefinitions += "Proxy Group $name" }
        $groups[$name] = [pscustomobject]@{
            Name = $name
            Type = $parts[0].ToLowerInvariant()
            Members = $members
            Options = $options
            Line = $index + 1
        }
        continue
    }

    if ($section -eq 'URL Rewrite') { $rewrites += $trimmed }

    if ($section -eq 'Rule') {
        $parts = @($trimmed.Split(',') | ForEach-Object { $_.Trim() })
        $type = $parts[0].ToUpperInvariant()
        $value = if ($parts.Count -gt 1) { $parts[1] } else { '' }
        $policy = if ($type -eq 'FINAL') {
            $value
        }
        elseif ($parts.Count -gt 2) {
            $parts[2]
        }
        else {
            ''
        }
        $rules += [pscustomobject]@{
            Type = $type
            Value = $value
            Policy = $policy
            Raw = $trimmed
            Line = $index + 1
        }
    }
}

$checks = @()
$sectionNames = ($sections | ForEach-Object { $_.Name }) -join ','
$checks += Add-Check 'sections' ($sectionNames -eq 'General,Proxy Group,Rule,Host,URL Rewrite') $sectionNames

$checks += Add-Check 'duplicate-definitions' ($duplicateDefinitions.Count -eq 0) ($duplicateDefinitions -join ', ')

# Probe the actual 302 patterns, including lookalikes that an unescaped dot accepts.
$rewriteErrors = @()
foreach ($label in @('g', 'google')) {
    $target = "https://www.$label.cn/search?q=test"
    $hits = @($rewrites | Where-Object { $target -match ($_ -split '\s+')[0] })
    if ($hits.Count -ne 1) { $rewriteErrors += $target; continue }
    $pattern, $replacement, $status = $hits[0] -split '\s+'
    if ($status -ne '302' -or ($target -replace $pattern, $replacement) -cne 'https://www.google.com/search?q=test' -or
        ("http://$label.cn" -replace $pattern, $replacement) -cne 'https://www.google.com') {
        $rewriteErrors += $label
    }
    foreach ($other in @("https://www-$label.cn/", "https://$($label)xcn/", "https://$label.cn.example.org/")) {
        if ($other -match $pattern) { $rewriteErrors += $other }
    }
}
$checks += Add-Check 'google-url-rewrite' ($rewrites.Count -eq 2 -and !$rewriteErrors) "rules=$($rewrites.Count); errors=$($rewriteErrors -join ', ')"

$expectedUpdateUrl = 'https://raw.githubusercontent.com/Leo-Kate/shadowrocket-business-config/main/Shadowrocket_Business_Stable.conf'
$checks += Add-Check 'profile-update-url' (
    $updateUrlCount -eq 1 -and $general['update-url'] -ceq $expectedUpdateUrl
) "entries=$updateUrlCount, matches=$($general['update-url'] -ceq $expectedUpdateUrl)"

$checks += Add-Check 'dns-main' (
    $general['dns-server'] -eq 'https://223.5.5.5/dns-query'
) $general['dns-server']
$checks += Add-Check 'dns-fallback' (
    $general['fallback-dns-server'] -eq 'https://1.12.12.12/dns-query'
) $general['fallback-dns-server']
$checks += Add-Check 'proxy-dns' (
    $general['proxy-dns-server'] -eq 'https://8.8.8.8/dns-query, https://1.1.1.1/dns-query'
) $general['proxy-dns-server']
$checks += Add-Check 'dns-system-disabled' (
    $general['dns-fallback-system'] -eq 'false' -and
    $general['dns-direct-system'] -eq 'false'
) "fallback=$($general['dns-fallback-system']); direct=$($general['dns-direct-system'])"
$checks += Add-Check 'dns-routing-separation' (
    $general['dns-direct-fallback-proxy'] -eq 'false' -and
    $general['use-local-host-item-for-proxy'] -eq 'false'
) "direct-fallback=$($general['dns-direct-fallback-proxy']); proxy-local-map=$($general['use-local-host-item-for-proxy'])"
$checks += Add-Check 'dns-hijack' ($general['hijack-dns'] -eq '*:53') $general['hijack-dns']
$checks += Add-Check 'ipv6-disabled' (
    $general['ipv6'] -eq 'false' -and
    $general['prefer-ipv6'] -eq 'false'
) "ipv6=$($general['ipv6']); prefer=$($general['prefer-ipv6'])"
$checks += Add-Check 'quic-proxy-block' ($general['block-quic'] -eq 'all-proxy') $general['block-quic']

$expectedDefaults = [ordered]@{
    Domestic = 'DIRECT'
    PayPal = 'DIRECT'
    Apple = 'PROXY'
    Microsoft = 'PROXY'
    Google = 'PROXY'
    AI = 'PROXY'
    Social = 'PROXY'
    Telegram = 'PROXY'
    YouTube = 'PROXY'
    TikTok = 'PROXY'
    Streaming = 'PROXY'
    DNS = 'PROXY'
    Global = 'PROXY'
    Final = 'PROXY'
}

foreach ($entry in $expectedDefaults.GetEnumerator()) {
    $exists = $groups.ContainsKey($entry.Key)
    $defaultOption = if ($exists) {
        $groups[$entry.Key].Options | Where-Object { $_ -like 'policy-select-name=*' } | Select-Object -First 1
    }
    else {
        $null
    }
    $actual = if ($defaultOption) { ([string]$defaultOption).Split('=', 2)[1] } else { '' }
    $checks += Add-Check "group-$($entry.Key)" ($exists -and $actual -eq $entry.Value) "default=$actual"
}

# Critical applications must not depend on a mutable policy selection.
foreach ($name in @('Domestic', 'PayPal')) {
    $checks += Add-Check "pinned-$name" (
        $groups[$name].Members.Count -eq 1 -and $groups[$name].Members[0] -eq 'DIRECT'
    ) ($groups[$name].Members -join ',')
}
# A single selected node must carry every overseas category, including app-owned DNS.
foreach ($name in @('Apple', 'Microsoft', 'Google', 'AI', 'Social', 'Telegram', 'YouTube', 'TikTok', 'Streaming', 'DNS', 'Global', 'Final')) {
    $checks += Add-Check "fixed-proxy-$name" (
        $groups[$name].Members.Count -eq 1 -and $groups[$name].Members[0] -eq 'PROXY'
    ) ($groups[$name].Members -join ',')
}
$checks += Add-Check 'udp-no-direct-fallback' ($general['udp-policy-not-supported-behaviour'] -eq 'REJECT') $general['udp-policy-not-supported-behaviour']
$criticalDomains = @(
    'paypal.com', 'paypalobjects.com', 'paypal.cn', 'paypal.me', 'paypalcorp.com',
    'paypal-mktg.com', 'paypal.work', 'todesk.com', 'qq.com', 'wechat.com',
    'wechatos.net', 'servicewechat.com', 'weixin.com', 'weixinbridge.com',
    'qpic.cn', 'qlogo.cn', 'tenpay.com', 'serviceweixin.com', 'wechatapp.com',
    'wxpayui.com', 'wechatpay.cn', 'wechatpay.com'
)
$firstRemoteSet = ($rules | Where-Object { $_.Type -eq 'RULE-SET' } | Select-Object -First 1).Line
foreach ($domain in $criticalDomains) {
    $first = $rules | Where-Object { $_.Type -eq 'DOMAIN-SUFFIX' -and $_.Value -eq $domain } | Select-Object -First 1
    $checks += Add-Check "mandatory-$domain" (
        $null -ne $first -and $first.Policy -eq 'DIRECT' -and $first.Line -lt $firstRemoteSet
    ) "policy=$($first.Policy); line=$($first.Line)"
}
$proxyGroupsWithDirect = @($groups.Values | Where-Object {
    $_.Type -eq 'select' -and $_.Name -notin @('Domestic', 'PayPal') -and 'DIRECT' -in $_.Members
})
$checks += Add-Check 'overseas-no-direct-fallback' ($proxyGroupsWithDirect.Count -eq 0) "groups=$($proxyGroupsWithDirect.Count)"

$reservedPolicies = @('DIRECT', 'PROXY', 'REJECT', 'REJECT-NO-DROP', 'REJECT-TINYGIF')
$groupReferenceErrors = @()
foreach ($group in $groups.Values) {
    if ($group.Type -notin @('select', 'url-test', 'fallback', 'load-balance', 'random')) {
        $groupReferenceErrors += "Line $($group.Line): unsupported group type $($group.Type)"
    }
    foreach ($member in $group.Members) {
        if ($member -notin $reservedPolicies -and -not $groups.ContainsKey($member)) {
            $groupReferenceErrors += "Line $($group.Line): unknown member $member"
        }
    }
}
$checks += Add-Check 'group-references' ($groupReferenceErrors.Count -eq 0) "errors=$($groupReferenceErrors.Count)"

$regionSamples = [ordered]@{
    'Hong Kong' = @('🇭🇰 香港 01', 'HK01')
    'Taiwan' = @('🇹🇼 台灣 01', 'TW01')
    'Japan' = @('🇯🇵 日本 01', 'JP01')
    'Singapore' = @('🇸🇬 新加坡 01', 'SG01')
    'Korea' = @('🇰🇷 韓國 01', 'KR01')
    'United States' = @('🇺🇸 美国 01', 'US01')
}
$regionNegativeSamples = [ordered]@{
    'Hong Kong' = @('SHK Premium')
    'Taiwan' = @('Network Premium')
    'Japan' = @('JPGallery 01')
    'Singapore' = @('SGateway 01')
    'Korea' = @('Ukraine 01')
    'United States' = @('Australia 01', 'Austria 01', 'Russia 01')
}
$regionFilterErrors = @()
foreach ($entry in $regionSamples.GetEnumerator()) {
    if (-not $groups.ContainsKey($entry.Key)) {
        $regionFilterErrors += "$($entry.Key): missing group"
        continue
    }

    $filterOption = $groups[$entry.Key].Options |
        Where-Object { $_ -like 'policy-regex-filter=*' } |
        Select-Object -First 1
    $pattern = if ($filterOption) { ([string]$filterOption).Split('=', 2)[1] } else { '' }
    try {
        foreach ($sample in $entry.Value) {
            if (-not [regex]::IsMatch($sample, $pattern)) {
                $regionFilterErrors += "$($entry.Key): does not match $sample"
            }
        }
        foreach ($sample in $regionNegativeSamples[$entry.Key]) {
            if ([regex]::IsMatch($sample, $pattern)) {
                $regionFilterErrors += "$($entry.Key): unexpectedly matches $sample"
            }
        }
    }
    catch {
        $regionFilterErrors += "$($entry.Key): invalid regex $pattern"
    }
}
$checks += Add-Check 'region-node-filters' ($regionFilterErrors.Count -eq 0) "errors=$($regionFilterErrors.Count)"

$allowedRuleTypes = @(
    'DOMAIN', 'DOMAIN-SUFFIX', 'DOMAIN-KEYWORD', 'DOMAIN-WILDCARD', 'IP-CIDR', 'IP-CIDR6',
    'IP-ASN', 'GEOIP', 'FINAL', 'USER-AGENT', 'RULE-SET', 'DST-PORT'
)
$ruleErrors = @()
foreach ($rule in $rules) {
    if ($rule.Type -notin $allowedRuleTypes) {
        $ruleErrors += "Line $($rule.Line): unsupported type $($rule.Type)"
    }
    if ($rule.Policy -notin $reservedPolicies -and -not $groups.ContainsKey($rule.Policy)) {
        $ruleErrors += "Line $($rule.Line): unknown policy $($rule.Policy)"
    }
}
$checks += Add-Check 'rule-references' ($ruleErrors.Count -eq 0) "errors=$($ruleErrors.Count)"

$inlineCidrErrors = @()
foreach ($rule in @($rules | Where-Object { $_.Type -in @('IP-CIDR', 'IP-CIDR6') })) {
    $cidrParts = @($rule.Value.Split('/'))
    $parsedAddress = $null
    $prefixLength = 0
    $validAddress = $cidrParts.Count -eq 2 -and
        [Net.IPAddress]::TryParse($cidrParts[0], [ref]$parsedAddress) -and
        [int]::TryParse($cidrParts[1], [ref]$prefixLength)

    if ($validAddress) {
        $isIpv4 = $parsedAddress.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetwork
        $maxPrefix = if ($isIpv4) { 32 } else { 128 }
        $validAddress = $prefixLength -ge 0 -and $prefixLength -le $maxPrefix
        $validAddress = $validAddress -and (
            ($rule.Type -eq 'IP-CIDR' -and $isIpv4) -or
            ($rule.Type -eq 'IP-CIDR6' -and -not $isIpv4)
        )
    }

    if (-not $validAddress) {
        $inlineCidrErrors += "Line $($rule.Line): $($rule.Raw)"
    }
}
$checks += Add-Check 'inline-cidr-syntax' ($inlineCidrErrors.Count -eq 0) "errors=$($inlineCidrErrors.Count); first=$($inlineCidrErrors | Select-Object -First 1)"

$inlineResolveErrors = @($rules | Where-Object {
    $_.Type -in @('IP-CIDR', 'IP-CIDR6', 'IP-ASN') -and
    $_.Raw -notmatch ',no-resolve$'
})
$checks += Add-Check 'inline-ip-no-resolve' (
    $inlineResolveErrors.Count -eq 0
) "errors=$($inlineResolveErrors.Count); first=$($inlineResolveErrors | Select-Object -First 1 -ExpandProperty Raw)"

$tencentAsnDirectRules = @($rules | Where-Object {
    $_.Type -eq 'IP-ASN' -and $_.Value -eq '132203' -and $_.Policy -in @('DIRECT', 'Domestic')
})
$checks += Add-Check 'tencent-asn-no-direct-rule' (
    $tencentAsnDirectRules.Count -eq 0
) "direct rules for AS132203=$($tencentAsnDirectRules.Count)"

$finalRules = @($rules | Where-Object { $_.Type -eq 'FINAL' })
$chinaGeoRules = @($rules | Where-Object { $_.Type -eq 'GEOIP' -and $_.Value.ToUpperInvariant() -eq 'CN' })
$checks += Add-Check 'single-final' (
    $finalRules.Count -eq 1 -and
    $finalRules[0].Policy -eq 'Final' -and
    $rules[-1].Type -eq 'FINAL'
) "count=$($finalRules.Count); policy=$($finalRules[0].Policy); last=$($rules[-1].Type)"
$checks += Add-Check 'geoip-cn' (
    $chinaGeoRules.Count -eq 1 -and
    $chinaGeoRules[0].Policy -eq 'Domestic' -and
    $chinaGeoRules[0].Raw -match ',no-resolve$' -and
    $chinaGeoRules[0].Line -lt $finalRules[0].Line
) "count=$($chinaGeoRules.Count); policy=$($chinaGeoRules[0].Policy); rule=$($chinaGeoRules[0].Raw)"

$legacyStartLine = [Array]::IndexOf($lines, '# Baidu/iqiyi') + 1
$legacyEndLine = [Array]::IndexOf($lines, '# LAN') + 1
$legacyInternationalRule = $rules | Where-Object {
    $_.Type -eq 'RULE-SET' -and $_.Value -match '/LegacyInternational\.list$'
} | Select-Object -First 1
$proxySetRule = $rules | Where-Object {
    $_.Type -eq 'RULE-SET' -and $_.Value -match '/Proxy\.list$'
} | Select-Object -First 1
$chinaDomainSetRule = $rules | Where-Object {
    $_.Type -eq 'RULE-SET' -and $_.Value -match '/ChinaDomain\.list$'
} | Select-Object -First 1
$chinaIpSetRule = $rules | Where-Object {
    $_.Type -eq 'RULE-SET' -and $_.Value -match '/ChinaIP\.list$'
} | Select-Object -First 1
$checks += Add-Check 'routing-layer-order' (
    $legacyStartLine -gt 0 -and
    $legacyEndLine -gt $legacyStartLine -and
    $legacyInternationalRule.Line -lt $legacyStartLine -and
    $proxySetRule.Line -gt $legacyEndLine -and
    $proxySetRule.Line -lt $chinaDomainSetRule.Line -and
    $chinaDomainSetRule.Line -lt $chinaIpSetRule.Line -and
    $chinaIpSetRule.Line -lt $chinaGeoRules[0].Line -and
    $chinaGeoRules[0].Line -lt $finalRules[0].Line
) "legacy=$legacyStartLine-$legacyEndLine; proxy=$($proxySetRule.Line); china-domain=$($chinaDomainSetRule.Line); china-ip=$($chinaIpSetRule.Line)"

$tiktokUserAgentRules = @($rules | Where-Object {
    $_.Type -eq 'USER-AGENT' -and
    $_.Value -eq 'TikTok*' -and
    $_.Policy -eq 'TikTok'
})
$checks += Add-Check 'tiktok-user-agent' (
    $tiktokUserAgentRules.Count -eq 1 -and
    $tiktokUserAgentRules[0].Line -lt $chinaDomainSetRule.Line
) "count=$($tiktokUserAgentRules.Count); line=$($tiktokUserAgentRules[0].Line); china-domain=$($chinaDomainSetRule.Line)"

$tiktokSetRules = @($rules | Where-Object {
    $_.Type -eq 'RULE-SET' -and $_.Value -match '/TikTok\.list$'
})
$sharedByteDanceDomains = @(
    'byteimg.com', 'bytedance.com', 'bytedance.net', 'pstatp.com', 'snssdk.com',
    'bytecdn.com', 'bytecdn.net', 'bytedcdn.com', 'bytedancevod.com', 'bytevcloudvod.com',
    'bytefcdn.com', 'bytetos.com', 'volccdn.com', 'bytegoofy.com', 'bytegecko.com',
    'bytescm.com', 'bytednsdoc.com', 'zijieapi.com', 'huoshanstatic.com', 'applogcdn.com'
)
$sharedByteDanceRules = @($rules | Where-Object {
    $_.Type -eq 'DOMAIN-SUFFIX' -and $_.Value -in $sharedByteDanceDomains
})
$earlyOrProxiedByteDanceRules = @($sharedByteDanceRules | Where-Object {
    $_.Policy -ne 'Domestic' -or $_.Line -le $tiktokSetRules[0].Line
})
$checks += Add-Check 'tiktok-before-shared-bytedance' (
    $tiktokSetRules.Count -eq 1 -and
    $tiktokSetRules[0].Policy -eq 'TikTok' -and
    @($sharedByteDanceRules.Value | Sort-Object -Unique).Count -eq $sharedByteDanceDomains.Count -and
    $earlyOrProxiedByteDanceRules.Count -eq 0
) "TikTok list count=$($tiktokSetRules.Count); shared suffixes=$($sharedByteDanceRules.Value -join ', '); early or proxied shared rules=$($earlyOrProxiedByteDanceRules.Count)"

$microsoftSetRule = $rules | Where-Object {
    $_.Type -eq 'RULE-SET' -and $_.Value -match '/Microsoft\.list$'
} | Select-Object -First 1
$aiSetRules = @($rules | Where-Object {
    $_.Type -eq 'RULE-SET' -and $_.Value -match '/AI\.list$'
})
$broadGoogleRule = $rules | Where-Object {
    $_.Type -eq 'DOMAIN-SUFFIX' -and
    $_.Value.ToLowerInvariant() -eq 'google.com' -and
    $_.Policy -eq 'Google'
} | Select-Object -First 1
$lastDomesticAiRule = $rules | Where-Object {
    $_.Type -eq 'DOMAIN-SUFFIX' -and
    $_.Value.ToLowerInvariant() -eq 'bigmodel.cn' -and
    $_.Policy -eq 'Domestic'
} | Select-Object -First 1
$checks += Add-Check 'ai-rule-priority' (
    $aiSetRules.Count -eq 1 -and
    $null -ne $lastDomesticAiRule -and
    $null -ne $broadGoogleRule -and
    $null -ne $microsoftSetRule -and
    $lastDomesticAiRule.Line -lt $aiSetRules[0].Line -and
    $aiSetRules[0].Line -lt $broadGoogleRule.Line -and
    $aiSetRules[0].Line -lt $microsoftSetRule.Line
) "ai-count=$($aiSetRules.Count); domestic=$($lastDomesticAiRule.Line); ai=$($aiSetRules[0].Line); google=$($broadGoogleRule.Line); microsoft=$($microsoftSetRule.Line)"

$aiAzureDomains = @(
    'openaicom-api-bdcpf8c6d2e9atf6.z01.azurefd.net',
    'openaicomproductionae4b.blob.core.windows.net',
    'production-openaicom-storage.azureedge.net',
    'openaiapi-site.azureedge.net'
)
$aiAzureOverrideErrors = @()
foreach ($domain in $aiAzureDomains) {
    $matches = @($rules | Where-Object {
        $_.Policy -eq 'AI' -and
        $_.Value.ToLowerInvariant() -eq $domain -and
        $_.Line -lt $microsoftSetRule.Line
    })
    if ($matches.Count -ne 1) {
        $aiAzureOverrideErrors += "$domain matches=$($matches.Count)"
    }
}
$checks += Add-Check 'ai-azure-overrides' (
    $null -ne $microsoftSetRule -and $aiAzureOverrideErrors.Count -eq 0
) "errors=$($aiAzureOverrideErrors.Count); microsoft-line=$($microsoftSetRule.Line); first=$($aiAzureOverrideErrors | Select-Object -First 1)"

$localRuleSets = @{}
$ruleSetErrors = @()
foreach ($rule in @($rules | Where-Object { $_.Type -eq 'RULE-SET' })) {
    try {
        $fileName = [IO.Path]::GetFileName(([Uri]$rule.Value).AbsolutePath)
        if ($rule.Value -cne "https://raw.githubusercontent.com/Leo-Kate/shadowrocket-business-config/main/rules/$fileName") {
            $ruleSetErrors += "Line $($rule.Line): unexpected source for $fileName"
        }
        $localPath = Join-Path $rulesDir $fileName
        if (-not (Test-Path -LiteralPath $localPath)) {
            $ruleSetErrors += "Line $($rule.Line): missing local mirror $fileName"
            continue
        }
        if ($localRuleSets.ContainsKey($rule.Value)) { $ruleSetErrors += "duplicate RULE-SET $fileName" }
        $localRuleSets[$rule.Value] = $localPath
    }
    catch {
        $ruleSetErrors += "Line $($rule.Line): invalid URL $($rule.Value)"
    }
}
$checks += Add-Check 'rule-set-mirrors' ($ruleSetErrors.Count -eq 0) "sets=$($localRuleSets.Count); errors=$($ruleSetErrors.Count); first=$($ruleSetErrors[0])"
$checks += Add-Check 'managed-rule-count' ($localRuleSets.Count -eq 22) "sets=$($localRuleSets.Count)"

$wechatSets = @($rules | Where-Object { $_.Type -eq 'RULE-SET' -and $_.Value -match '/WeChat\.list$' })
$unsafeWechatRules = @(Get-Content -LiteralPath (Join-Path $rulesDir 'WeChat.list') -Encoding UTF8 |
    ForEach-Object { $_.Trim() } |
    Where-Object { $_ -and -not $_.StartsWith('#') -and $_ -notmatch '^(DOMAIN(-SUFFIX)?|IP-CIDR6?),' })
$checks += Add-Check 'wechat-service-scope' (
    $wechatSets.Count -eq 1 -and $wechatSets[0].Policy -eq 'DIRECT' -and
    $unsafeWechatRules.Count -eq 0
) "sets=$($wechatSets.Count); unsafe=$($unsafeWechatRules.Count)"

$cnFallback = @($rules | Where-Object { $_.Type -eq 'DOMAIN-SUFFIX' -and $_.Value -eq 'cn' })
$checks += Add-Check 'cn-fallback-priority' (
    $cnFallback.Count -eq 1 -and $cnFallback[0].Policy -eq 'Domestic' -and
    $proxySetRule.Line -lt $cnFallback[0].Line -and $cnFallback[0].Line -lt $chinaDomainSetRule.Line
) "count=$($cnFallback.Count)"

$unsafeManagedRules = @(
    @{ File = 'AI.list'; Rule = 'DOMAIN,api.github.com' },
    @{ File = 'Apple.list'; Rule = 'DOMAIN-KEYWORD,icloud' },
    @{ File = 'PayPal.list'; Rule = 'DOMAIN-KEYWORD,paypal' },
    @{ File = 'Bilibili.list'; Rule = 'DOMAIN-SUFFIX,biliapi.net' },
    @{ File = 'Bilibili.list'; Rule = 'DOMAIN,apiintl.biliapi.net' },
    @{ File = 'Bilibili.list'; Rule = 'DOMAIN-SUFFIX,apiintl.biliapi.net' },
    @{ File = 'Bilibili.list'; Rule = 'DOMAIN-SUFFIX,bilibili.tv' },
    @{ File = 'Bilibili.list'; Rule = 'DOMAIN-SUFFIX,biliintl.co' },
    @{ File = 'Bilibili.list'; Rule = 'DOMAIN-SUFFIX,biliintl.com' },
    @{ File = 'Prevent_DNS_Leaks.list'; Rule = 'DOMAIN-KEYWORD,leak' },
    @{ File = 'Proxy.list'; Rule = 'DOMAIN-KEYWORD,leak' },
    @{ File = 'TikTok.list'; Rule = 'DOMAIN,api.snapkit.com' },
    @{ File = 'TikTok.list'; Rule = 'DOMAIN,cocacola.co.jp' },
    @{ File = 'TikTok.list'; Rule = 'DOMAIN,engagements.appsflyer.com' },
    @{ File = 'TikTok.list'; Rule = 'DOMAIN-SUFFIX,bytedance.com' },
    @{ File = 'TikTok.list'; Rule = 'DOMAIN-SUFFIX,bytedance.net' },
    @{ File = 'TikTok.list'; Rule = 'DOMAIN-SUFFIX,pstatp.com' }
)
$unsafeManagedHits = @()
foreach ($entry in $unsafeManagedRules) {
    $localPath = Join-Path $rulesDir $entry.File
    if (Test-Path -LiteralPath $localPath) {
        $hit = Get-Content -LiteralPath $localPath -Encoding UTF8 |
            Where-Object { $_.Trim() -eq $entry.Rule }
        if ($hit) {
            $unsafeManagedHits += "$($entry.File):$($entry.Rule)"
        }
    }
}
$checks += Add-Check 'managed-rule-safety-filters' ($unsafeManagedHits.Count -eq 0) "hits=$($unsafeManagedHits.Count)"

$requiredAppleRules = @(
    'DOMAIN-SUFFIX,icloud.com',
    'DOMAIN-SUFFIX,icloud.com.cn',
    'DOMAIN-SUFFIX,icloud-content.com',
    'DOMAIN,www-cdn.icloud.com.akadns.net'
)
$appleRules = @(Get-Content -LiteralPath (Join-Path $rulesDir 'Apple.list') -Encoding UTF8 |
    ForEach-Object { $_.Trim() })
$missingAppleRules = @($requiredAppleRules | Where-Object { $_ -notin $appleRules })
$checks += Add-Check 'managed-icloud-coverage' ($missingAppleRules.Count -eq 0) "missing=$($missingAppleRules -join ', ')"

$requiredAiRules = @(
    'DOMAIN-SUFFIX,anthropic.com',
    'DOMAIN-SUFFIX,claude.ai',
    'DOMAIN-SUFFIX,claudeusercontent.com',
    'DOMAIN-SUFFIX,gemini.google.com',
    'DOMAIN-SUFFIX,githubcopilot.com',
    'DOMAIN,copilotprodattachments.blob.core.windows.net',
    'DOMAIN-SUFFIX,copilot.cloud.microsoft',
    'DOMAIN-SUFFIX,perplexity.ai',
    'DOMAIN-SUFFIX,pplx.ai',
    'DOMAIN-SUFFIX,grok.x.com',
    'DOMAIN-SUFFIX,mistral.ai',
    'DOMAIN-SUFFIX,huggingface.co'
)
$aiRulePath = Join-Path $rulesDir 'AI.list'
$activeAiRules = @(
    Get-Content -LiteralPath $aiRulePath -Encoding UTF8 |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ -and -not $_.StartsWith('#') }
)
$missingAiRules = @($requiredAiRules | Where-Object { $_ -notin $activeAiRules })
$checks += Add-Check 'managed-ai-coverage' ($missingAiRules.Count -eq 0) "missing=$($missingAiRules.Count); first=$($missingAiRules | Select-Object -First 1)"

$managedAllowedTypes = @(
    'DOMAIN', 'DOMAIN-SUFFIX', 'DOMAIN-KEYWORD', 'DOMAIN-WILDCARD',
    'DOMAIN-REGEX', 'IP-CIDR', 'IP-CIDR6', 'IP-ASN', 'USER-AGENT',
    'PROCESS-NAME', 'URL-REGEX', 'DEST-PORT', 'DST-PORT', 'PROTOCOL',
    'AND', 'OR', 'NOT'
)
# Older profiles can receive new lists before they receive inline exceptions.
$localServices = @('4008-517-517.cn', 'mcd.cn', 'mcdonalds.com.cn', 'samsung.com.cn',
    'visa.cn', 'shanghaidisneyresort.com', 'xn--bnq297cix3a.cn')
$localConflicts = @()
$managedRuleErrors = @()
foreach ($localPath in @($localRuleSets.Values | Sort-Object -Unique)) {
    $listName = Split-Path -Leaf $localPath
    $lineNumber = 0
    foreach ($line in Get-Content -LiteralPath $localPath -Encoding UTF8) {
        $lineNumber++
        $trimmed = $line.Trim()
        if (-not $trimmed -or $trimmed.StartsWith('#')) {
            continue
        }

        $parts = @($trimmed.Split(',') | ForEach-Object { $_.Trim() })
        $type = $parts[0].ToUpperInvariant()
        if ($type -notin $managedAllowedTypes) {
            $managedRuleErrors += "$(Split-Path -Leaf $localPath):$lineNumber unsupported $type"
            continue
        }
        if ($parts.Count -lt 2 -or -not $parts[1]) {
            $managedRuleErrors += "$(Split-Path -Leaf $localPath):$lineNumber missing value"
            continue
        }
        if ($listName -in @('Proxy.list', 'Disney.list') -and $type -like 'DOMAIN*') {
            $domain = $parts[1].TrimEnd('.').ToLowerInvariant()
            # Neither list currently needs arbitrary patterns. Review any new
            # ones before assuming they are safe for all service subdomains.
            if ($type -in @('DOMAIN-WILDCARD', 'DOMAIN-REGEX')) {
                $localConflicts += "$listName requires review: $trimmed"
            }
            foreach ($site in $localServices) {
                if (($type -eq 'DOMAIN-KEYWORD' -and ("www.$site".Contains($domain) -or "shop.$site".Contains($domain))) -or
                    ($type -in @('DOMAIN', 'DOMAIN-SUFFIX') -and ($domain -eq $site -or $domain.EndsWith(".$site"))) -or
                    ($type -eq 'DOMAIN-SUFFIX' -and $site.EndsWith(".$domain"))) {
                    $localConflicts += "$listName $trimmed"
                    break
                }
            }
        }
        if (@($parts | Select-Object -Skip 2 | Where-Object { $_ -in $reservedPolicies }).Count -gt 0) {
            $managedRuleErrors += "$(Split-Path -Leaf $localPath):$lineNumber embeds a policy"
        }

        if ($type -in @('IP-CIDR', 'IP-CIDR6')) {
            $cidrParts = @($parts[1].Split('/'))
            $parsedAddress = $null
            $prefixLength = 0
            $validAddress = $cidrParts.Count -eq 2 -and
                [Net.IPAddress]::TryParse($cidrParts[0], [ref]$parsedAddress) -and
                [int]::TryParse($cidrParts[1], [ref]$prefixLength)
            if ($validAddress) {
                $isIpv4 = $parsedAddress.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetwork
                $maxPrefix = if ($isIpv4) { 32 } else { 128 }
                $validAddress = $prefixLength -ge 0 -and $prefixLength -le $maxPrefix
                $validAddress = $validAddress -and (
                    ($type -eq 'IP-CIDR' -and $isIpv4) -or
                    ($type -eq 'IP-CIDR6' -and -not $isIpv4)
                )
            }
            if (-not $validAddress) {
                $managedRuleErrors += "$(Split-Path -Leaf $localPath):$lineNumber invalid CIDR $($parts[1])"
            }
        }
        elseif ($type -eq 'IP-ASN' -and $parts[1] -notmatch '^\d+$') {
            $managedRuleErrors += "$(Split-Path -Leaf $localPath):$lineNumber invalid ASN $($parts[1])"
        }

        if ($type -in @('IP-CIDR', 'IP-CIDR6', 'IP-ASN') -and 'no-resolve' -notin $parts) {
            $managedRuleErrors += "$(Split-Path -Leaf $localPath):$lineNumber missing no-resolve"
        }
    }
}
$managedRuleDetail = if ($managedRuleErrors.Count) { $managedRuleErrors[0] } else { 'none' }
$checks += Add-Check 'managed-rule-syntax' ($managedRuleErrors.Count -eq 0) "errors=$($managedRuleErrors.Count); first=$managedRuleDetail"
$checks += Add-Check 'domestic-service-overlap' (!$localConflicts) "conflicts=$($localConflicts.Count); first=$($localConflicts[0])"

$chinaDomainKeys = @{}
$domesticScopeErrors = @()
foreach ($line in Get-Content -LiteralPath (Join-Path $rulesDir 'ChinaDomain.list') -Encoding UTF8) {
    if (-not $line.Trim() -or $line.Trim().StartsWith('#')) { continue }
    if ($line.Trim() -notmatch '^DOMAIN(-SUFFIX)?,[^,\s]+$' -or $line -match ',[\d.]+$') {
        $domesticScopeErrors += $line
        continue
    }
    $parts = @($line.Trim().Split(',') | ForEach-Object { $_.Trim().ToLowerInvariant() })
    if ($parts.Count -ge 2 -and $parts[0] -in @('domain', 'domain-suffix', 'domain-keyword')) {
        $chinaDomainKeys["$($parts[0])|$($parts[1])"] = $true
    }
}
$checks += Add-Check 'domestic-domain-only' (
    $chinaDomainKeys.Count -gt 0 -and $domesticScopeErrors.Count -eq 0
) "domains=$($chinaDomainKeys.Count); invalid=$($domesticScopeErrors.Count); first=$($domesticScopeErrors | Select-Object -First 1)"

# Check both exact and child hosts. An earlier inline proxy rule can otherwise
# conceal an unsafe entry in a remotely updated domestic list.
$proxyEditionSuffixes = @('bilibili.tv', 'biliintl.co', 'biliintl.com', 'kwai.com', 'kwai.net',
    'itigerup.com', 'tigerbrokers.net', 'alipay.hk', 'alipaymo.com', 'wechatpay.com.hk',
    'wechatpay.com.my', 'aliexpress.com', 'temu.com', 'shein.com',
    'genshinimpact.com', 'honkaiimpact3.com', 'honkaistarrail.com', 'hoyo.link',
    'hoyolab.com', 'hoyoverse.com', 'n0vadesktop.com', 'starrails.com',
    'zenlesszonezero.com', 'lazada.com', 'icbcmanila.com.cn',
    'icbcbr.com.br', 'icbcmoscow.ru', 'icbcparis.fr', 'icbcthai.com',
    'icbcstandardbank.com', 'cmbwinglungbank.com', 'pingan.com.hk')
$internationalSuffixes = @($proxyEditionSuffixes) + @('apiintl.biliapi.net')
$internationalHosts = @()
foreach ($line in Get-Content -LiteralPath (Join-Path $rulesDir 'TikTok.list') -Encoding UTF8) {
    if ($line -match '^DOMAIN-SUFFIX,(.+)$') { $internationalSuffixes += $Matches[1] }
    if ($line -match '^DOMAIN,(.+)$') { $internationalHosts += $Matches[1] }
}
$suffixPattern = '(^|\.)(' + (($internationalSuffixes | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')$'
$foreignDirectHits = @(foreach ($key in $chinaDomainKeys.Keys) {
    $domain = $key.Split('|')[1]
    if ($domain -match $suffixPattern -or $domain -in $internationalHosts -or $domain -match 'tiktok') { $domain }
})
$checks += Add-Check 'international-hosts-outside-china-list' (
    $foreignDirectHits.Count -eq 0
) "errors=$($foreignDirectHits.Count); first=$($foreignDirectHits | Select-Object -First 1)"

# Detect overlaps even if an upstream change splits or merges a reviewed prefix.
function Get-IPv4Range {
    param([string]$Cidr)
    $address, $prefix = $Cidr.Split('/')
    [long]$value = 0
    foreach ($octet in $address.Split('.')) { $value = 256 * $value + [int]$octet }
    $size = 1L -shl (32 - [int]$prefix)
    $start = $value - ($value % $size)
    return @($start, ($start + $size - 1))
}
$excludedRanges = @('64.96.5.0/24', '87.82.58.0/24', '102.220.89.0/24', '103.98.75.0/24', '107.148.6.0/24',
    '108.165.28.0/22', '202.92.4.0/22', '203.162.166.0/23', '222.167.160.0/23', '223.26.1.0/24')
$excludedBounds = @{}
foreach ($cidr in $excludedRanges) { $excludedBounds[$cidr] = Get-IPv4Range $cidr }
$ipConflicts = @()
$chinaPrefixes = @{}
foreach ($line in Get-Content -LiteralPath (Join-Path $rulesDir 'ChinaIP.list') -Encoding UTF8) {
    if ($line -notmatch '^IP-CIDR,([^,]+),no-resolve$') { continue }
    $cidr = $Matches[1]
    $chinaPrefixes[$cidr] = $true
    $lo, $hi = Get-IPv4Range $cidr
    foreach ($other in $excludedRanges) {
        $bounds = $excludedBounds[$other]
        if ($lo -le $bounds[1] -and $hi -ge $bounds[0]) { $ipConflicts += "$cidr overlaps $other" }
    }
}
foreach ($cidr in @('123.66.0.0/16', '221.174.0.0/17', '223.26.0.0/24')) {
    if (-not $chinaPrefixes.ContainsKey($cidr)) { $ipConflicts += "missing $cidr" }
}
$checks += Add-Check 'china-ip-prefix-review' (
    $ipConflicts.Count -eq 0
) "errors=$($ipConflicts.Count); first=$($ipConflicts | Select-Object -First 1)"

# Never widen a retained WeChat host into a shared cloud network. Confirm critical
# rules survive in the lists themselves even when the active .conf also has them.
$listPins = @{
    'ChinaDomain.list' = @('DOMAIN-SUFFIX,shanghaidisneyresort.com')
    'WeChat.list' = @(
        'DOMAIN-SUFFIX,serviceweixin.com', 'DOMAIN-SUFFIX,wechatapp.com',
        'DOMAIN-SUFFIX,wxpayui.com', 'DOMAIN-SUFFIX,wechatpay.cn',
        'DOMAIN-SUFFIX,wechatpay.com', 'DOMAIN-SUFFIX,tenpay.com'
    )
    'PayPal.list' = @('DOMAIN-SUFFIX,paypal-mktg.com', 'DOMAIN-SUFFIX,xn--bnq297cix3a.cn')
    'TikTok.list' = @(
        'DOMAIN,p16-tiktokcdn-com.akamaized.net', 'DOMAIN-SUFFIX,tiktokapis.com',
        'DOMAIN-SUFFIX,byteintlapi.com', 'DOMAIN-SUFFIX,capcut.com', 'DOMAIN-SUFFIX,capcutapi.com',
        'DOMAIN-SUFFIX,capcutapi.us', 'DOMAIN-SUFFIX,capcutcdn-us.com', 'DOMAIN-SUFFIX,capcutstatic.com',
        'DOMAIN-SUFFIX,tiktok-minis.com', 'DOMAIN-SUFFIX,tiktok-row.net',
        'DOMAIN-SUFFIX,tiktokeu-cdn.com', 'DOMAIN-SUFFIX,tiktokminis.us',
        'DOMAIN-SUFFIX,tiktokrow-cdn.com', 'DOMAIN-SUFFIX,tiktokvapp.com',
        'DOMAIN-SUFFIX,tiktokw.eu', 'DOMAIN-SUFFIX,ttcdn-us.com'
    )
    'Bilibili.list' = @('DOMAIN,api.biliapi.net')
    'Proxy.list' = @('DOMAIN-SUFFIX,apiintl.biliapi.net') + @($proxyEditionSuffixes | ForEach-Object { "DOMAIN-SUFFIX,$_" })
}
$listPinErrors = @()
$wechatAddresses = @('101.32.104.4', '101.32.104.41', '101.32.104.56', '101.32.118.25',
    '101.32.133.16', '101.32.133.209', '101.32.133.53', '129.226.107.244', '129.226.3.47')
$listPins['WeChat.list'] += @($wechatAddresses | ForEach-Object { "IP-CIDR,$_/32,no-resolve" })
# Without a downloaded list, each reviewed address must still match exactly
# one direct /32. A shared prefix or an earlier conflicting route is unsafe.
$wechatIpErrors = @()
$inlineIPv4 = @($rules | Where-Object { $_.Type -eq 'IP-CIDR' })
foreach ($address in $wechatAddresses) {
    $value = (Get-IPv4Range "$address/32")[0]
    $hits = @(foreach ($route in $inlineIPv4) {
        $lo, $hi = Get-IPv4Range $route.Value
        if ($lo -le $value -and $value -le $hi) { $route }
    })
    if ($hits.Count -ne 1 -or $hits[0].Raw -ne "IP-CIDR,$address/32,DIRECT,no-resolve" -or
        $hits[0].Line -ge $wechatSets[0].Line) { $wechatIpErrors += $address }
}
$checks += Add-Check 'wechat-inline-ip' (!$wechatIpErrors) "tests=$($wechatAddresses.Count); errors=$($wechatIpErrors -join ', ')"

# A newly added adjacent range can bypass an overlap check against the pinned hosts.
# Require review for every new IPv4 prefix, even if it covers none of those hosts.
$reviewedWechatIPv4 = @(
    'IP-CIDR,111.30.160.0/20,no-resolve', 'IP-CIDR,112.53.11.0/24,no-resolve',
    'IP-CIDR,112.53.20.0/24,no-resolve'
) + @($listPins['WeChat.list'] | Where-Object { $_ -match '^IP-CIDR,' })
foreach ($file in $listPins.Keys) {
    $contents = Get-Content -LiteralPath (Join-Path $rulesDir $file) -Encoding UTF8
    foreach ($pin in $listPins[$file]) {
        if ($pin -notin $contents) { $listPinErrors += "$file missing $pin" }
    }
    if ($file -eq 'WeChat.list') {
        foreach ($line in $contents) {
            $ruleText = $line.Trim()
            if ($ruleText -match '^IP-CIDR,' -and $ruleText -notin $reviewedWechatIPv4) {
                $listPinErrors += "$file unreviewed IPv4 rule $ruleText"
            }
        }
    }
}
$checks += Add-Check 'remote-service-coverage' (
    $listPinErrors.Count -eq 0
) "errors=$($listPinErrors.Count); first=$($listPinErrors | Select-Object -First 1)"

$proxyDomainKeys = @{}
foreach ($line in Get-Content -LiteralPath (Join-Path $rulesDir 'Proxy.list') -Encoding UTF8) {
    $parts = @($line.Trim().Split(',') | ForEach-Object { $_.Trim().ToLowerInvariant() })
    if ($parts.Count -ge 2 -and $parts[0] -in @('domain', 'domain-suffix', 'domain-keyword')) {
        $proxyDomainKeys["$($parts[0])|$($parts[1])"] = $true
    }
}

$actualBroadOverlaps = @($chinaDomainKeys.Keys | Where-Object { $proxyDomainKeys.ContainsKey($_) } | Sort-Object)
$expectedBroadOverlaps = @(
    'domain-suffix|apache.org',
    'domain-suffix|bet365.com',
    'domain-suffix|cnki.net',
    'domain-suffix|cqvip.com',
    'domain-suffix|dcocsp.cn',
    'domain-suffix|infoq.com',
    'domain-suffix|kuke.com',
    'domain-suffix|nssurge.com',
    'domain-suffix|weather.com',
    'domain-suffix|wikidot.com'
) | Sort-Object
$broadOverlapDiff = @(Compare-Object $expectedBroadOverlaps $actualBroadOverlaps)
$checks += Add-Check 'broad-rule-overlap-audit' (
    $broadOverlapDiff.Count -eq 0
) "expected=$($expectedBroadOverlaps.Count); actual=$($actualBroadOverlaps.Count); diff=$($broadOverlapDiff.Count)"

$ruleSetCache = @{}
function Get-RuleSetRules {
    param([string]$Url)

    if ($script:ruleSetCache.ContainsKey($Url)) {
        return $script:ruleSetCache[$Url]
    }

    $parsed = @()
    foreach ($line in Get-Content -LiteralPath $script:localRuleSets[$Url] -Encoding UTF8) {
        $trimmed = $line.Trim()
        if (-not $trimmed -or $trimmed.StartsWith('#')) {
            continue
        }
        $parts = @($trimmed.Split(',') | ForEach-Object { $_.Trim() })
        $parsed += [pscustomobject]@{
            Type = $parts[0].ToUpperInvariant()
            Value = if ($parts.Count -gt 1) { $parts[1] } else { '' }
        }
    }
    $script:ruleSetCache[$Url] = $parsed
    return $parsed
}

function Test-DomainMatch {
    param(
        [string]$Domain,
        [string]$Type,
        [string]$Value
    )

    $domainLower = $Domain.ToLowerInvariant()
    $valueLower = $Value.ToLowerInvariant()
    if ($Type -eq 'DOMAIN') {
        return $domainLower -eq $valueLower
    }
    if ($Type -eq 'DOMAIN-SUFFIX') {
        return $domainLower -eq $valueLower -or $domainLower.EndsWith(".$valueLower")
    }
    if ($Type -eq 'DOMAIN-KEYWORD') {
        return $domainLower.Contains($valueLower)
    }
    if ($Type -eq 'DOMAIN-WILDCARD') {
        return $domainLower -like $valueLower
    }
    return $false
}

function Find-DomainPolicy {
    param([string]$Domain, [switch]$InlineOnly, [switch]$IncludeFallbacks)

    foreach ($rule in $script:rules) {
        if ($rule.Type -in @('DOMAIN', 'DOMAIN-SUFFIX', 'DOMAIN-KEYWORD', 'DOMAIN-WILDCARD')) {
            if (Test-DomainMatch $Domain $rule.Type $rule.Value) {
                return $rule.Policy
            }
        }
        elseif ($rule.Type -eq 'RULE-SET' -and -not $InlineOnly) {
            foreach ($nestedRule in Get-RuleSetRules $rule.Value) {
                if ($nestedRule.Type -in @('DOMAIN', 'DOMAIN-SUFFIX', 'DOMAIN-KEYWORD', 'DOMAIN-WILDCARD')) {
                    if (Test-DomainMatch $Domain $nestedRule.Type $nestedRule.Value) {
                        if (-not $IncludeFallbacks) { return $rule.Policy }
                        # Every matching list before the first built-in match can win
                        # if the preceding list(s) fail to load. Emit one per list.
                        $rule.Policy
                        break
                    }
                }
            }
        }
        elseif ($rule.Type -eq 'FINAL') {
            return $rule.Policy
        }
    }
    return ''
}

# These flows must also match when the remote lists are unavailable.
$phoneRoutes = [ordered]@{
    'xn--bnq297cix3a.cn' = 'DIRECT'
    'long.weixin.qq.com' = 'DIRECT'
    'mmsns.qpic.cn' = 'DIRECT'
    'res.servicewechat.com' = 'DIRECT'
    'api.mch.weixin.qq.com' = 'DIRECT'
    'mobilegw.alipay.com' = 'Domestic'
    'www.bankofchina.com' = 'Domestic'
    'www.pingan.com' = 'Domestic'
    'mobile.icbc.com.cn' = 'Domestic'
    'www.boc.cn' = 'Domestic'
    'www.douyin.com' = 'Domestic'
    'p3-sign.douyinpic.com' = 'Domestic'
    'sso.douyin.com' = 'Domestic'
    'www.alipay.hk' = 'Global'
    'www.bank-of-china.com' = 'Domestic'
    'www.4008-517-517.cn' = 'Domestic'
    'www.mcd.cn' = 'Domestic'
    'www.mcdonalds.com.cn' = 'Domestic'
    'www.samsung.com.cn' = 'Domestic'
    'www.visa.cn' = 'Domestic'
    'www.shanghaidisneyresort.com' = 'Domestic'
    'shop.mcd.cn' = 'Domestic'
    'shop.samsung.com.cn' = 'Domestic'
    'www.icbcmanila.com.cn' = 'Global'
    'www.icbcbr.com.br' = 'Global'
    'www.icbcmoscow.ru' = 'Global'
    'www.icbcparis.fr' = 'Global'
    'www.icbcthai.com' = 'Global'
    'www.icbcstandardbank.com' = 'Global'
    'www.cmbwinglungbank.com' = 'Global'
    'www.pingan.com.hk' = 'Global'
    'paris.icbc.com.cn' = 'Global'
    'moscow.icbc.com.cn' = 'Global'
    'v.ttcdn-us.com' = 'TikTok'
    'musemuse.cn' = 'TikTok'
    'www.gstatic.cn' = 'Google'
    'gsa.apple.com' = 'Apple'
    'idmsa.apple.com' = 'Apple'
    'account.apple.com' = 'Apple'
    'appleid.cdn-apple.com' = 'Apple'
    'www.icloud.com' = 'Apple'
    'mail.icloud.com' = 'Apple'
    'www.icloud.com.cn' = 'DIRECT'
    'setup.icloud.com' = 'DIRECT'
    'gateway.icloud.com' = 'DIRECT'
    'sharedstreams.icloud.com' = 'DIRECT'
    'photos.icloud.com' = 'DIRECT'
    'p37-sharedstreams.icloud.com' = 'DIRECT'
    'p102-sharedstreams.icloud.com' = 'DIRECT'
    'p09-photos.icloud.com' = 'DIRECT'
    'p03-photos.icloud.com.cn' = 'DIRECT'
    'p42-content.icloud.com' = 'DIRECT'
    'gateway.icloud-content.com' = 'DIRECT'
    'cvws.example.icloud-content.com.cn' = 'DIRECT'
    'example.apzones.com' = 'DIRECT'
    'example.apzones.com.example.invalid' = 'Final'
    'www-cdn.icloud.com.akadns.net' = 'Apple'
    'api.apple-cloudkit.com' = 'DIRECT'
    'cdn.apple-livephotoskit.com' = 'DIRECT'
    'mask.icloud.com' = 'Apple'
    'mask-h2.icloud.com' = 'Apple'
    'mask-api.icloud.com' = 'Apple'
    'icloud.com.example.invalid' = 'Final'
    'p37-sharedstreams.icloud.com.example.invalid' = 'Final'
    'noticloud-content.com' = 'Final'
    'graph.instagram.com' = 'Social'
    'i.instagram.com' = 'Social'
    'upload.instagram.com' = 'Social'
    'scontent.cdninstagram.com' = 'Social'
    'video.igcdn.com' = 'Social'
    'ig.me' = 'Social'
    'graph.facebook.com' = 'Social'
    'graph-video.facebook.com' = 'Social'
    'rupload.facebook.com' = 'Social'
    'connect.facebook.net' = 'Social'
    'scontent.xx.fbcdn.net' = 'Social'
    'video.fbcdn.com' = 'Social'
    'fbcdn-a.akamaihd.net' = 'Social'
    'lookaside.fbsbx.com' = 'Social'
    'fbsbx.net' = 'Social'
    'fb.watch' = 'Social'
    'tfbnw.net' = 'Social'
    'www.meta.com' = 'Social'
    'www.meta.ai' = 'AI'
    'www.threads.com' = 'Social'
    'www.messenger.com' = 'Social'
    'studio.youtube.com' = 'YouTube'
    'upload.youtube.com' = 'YouTube'
    'rr1.example.googlevideo.com' = 'YouTube'
    'i.ytimg.com' = 'YouTube'
    'youtubei.googleapis.com' = 'Google'
    'youtube.googleapis.com' = 'Google'
    'yt3.ggpht.com' = 'Google'
    'live.douyin.com' = 'Domestic'
    'v3.douyinvod.com' = 'Domestic'
    'idouyinliving.com' = 'Domestic'
    'douyinfe.com' = 'Domestic'
    'douyincloud.net' = 'Domestic'
    'douyincloud.run' = 'Domestic'
    'douyinpay.com' = 'Domestic'
    'v1.bytevcloudvod.com' = 'Domestic'
    'v2.bytedancevod.com' = 'Domestic'
    'lf-c-flwb.bytetos.com' = 'Domestic'
    'lf-cdn-tos.bytescm.com' = 'Domestic'
    'lf-security.bytegoofy.com' = 'Domestic'
    'lf-static.applogcdn.com' = 'Domestic'
    'lf-webcast-gr-sourcecdn.bytegecko.com' = 'Domestic'
    'lf-webcast-platform.bytetos.com' = 'Domestic'
    'lf3-static.bytednsdoc.com' = 'Domestic'
    'mon.zijieapi.com' = 'Domestic'
    'aweme.snssdk.com' = 'Domestic'
    'p3-juejin.byteimg.com' = 'Domestic'
    'p1-tt.byteimg.com' = 'TikTok'
    'p9-tt.byteimg.com' = 'TikTok'
    'p26-tt.byteimg.com' = 'TikTok'
    'p1-tt-ipv6.byteimg.com' = 'TikTok'
    'p3-tt-ipv6.byteimg.com' = 'TikTok'
    'p16-ttcdn-tos.byteimg.com' = 'TikTok'
    'v16.tiktokcdn.com' = 'TikTok'
    'webcast.tiktok.com' = 'TikTok'
    'sm2.doh.pub' = 'DNS'
    'doh.dns.pub' = 'DNS'
    'example.dot.pub' = 'DNS'
    'example.dns.alidns.com' = 'DNS'
    'security.cloudflare-dns.com' = 'DNS'
    'example.dns.nextdns.io' = 'DNS'
}
$inlineFailures = foreach ($entry in $phoneRoutes.GetEnumerator()) {
    $actual = Find-DomainPolicy $entry.Key -InlineOnly
    if ($actual -ne $entry.Value) { "$($entry.Key): expected $($entry.Value), got $actual" }
}
$checks += Add-Check 'phone-routes-without-lists' (-not $inlineFailures) "tests=$($phoneRoutes.Count); $($inlineFailures -join ' | ')"

$routeTests = $phoneRoutes + [ordered]@{
    'todesk.com' = 'DIRECT'
    'api.todesk.com' = 'DIRECT'
    'resource.todesk.com' = 'DIRECT'
    'www.paypal.work' = 'DIRECT'
    'www.paypalcorp.com' = 'DIRECT'
    'www.paypal.com.cn' = 'DIRECT'
    'notpaypal.com' = 'Final'
    'paypal.com.example.invalid' = 'Final'
    'todesk.com.example.invalid' = 'Final'
    'www.wegame.com' = 'DIRECT'
    'auth.riotgames.com' = 'DIRECT'
    'www.apple.com.cn' = 'DIRECT'
    'my.mdkj.lol' = 'Global'
    'vip.mdkj.lol' = 'Global'
    'weixin.qq.com' = 'DIRECT'
    'short.weixin.qq.com' = 'DIRECT'
    'mmbiz.qpic.cn' = 'DIRECT'
    'filehelper.weixin.qq.com' = 'DIRECT'
    'wxapp.tc.qq.com' = 'DIRECT'
    'weixin110.qq.com' = 'DIRECT'
    'wx.tenpay.com' = 'DIRECT'
    'serviceweixin.com' = 'DIRECT'
    'wechatapp.com' = 'DIRECT'
    'pay.wechatpay.cn' = 'DIRECT'
    'www.wechatpay.com' = 'DIRECT'
    'wxpayui.com' = 'DIRECT'
    'wechatpay.com.example.invalid' = 'Final'
    'file.wechatos.net' = 'DIRECT'
    'wechat.com.example.invalid' = 'Final'
    '101.226.129.example.invalid' = 'Final'
    'vweixinf.tc.qq.com' = 'DIRECT'
    'apd-pcdnwxlogin.teg.tencent-cloud.net' = 'DIRECT'
    'www.alipay.com' = 'Domestic'
    'alipaydns.com' = 'Domestic'
    'alipaylog.com' = 'Domestic'
    'www.alipay.net' = 'Domestic'
    'www.alipay.com.cn' = 'Domestic'
    'render.alipay.com' = 'Domestic'
    'gw.alipayobjects.com' = 'Domestic'
    'www.antgroup.com' = 'Domestic'
    'wallet.95516.net' = 'Domestic'
    'www.95516.com' = 'Domestic'
    'www.unionpay.com' = 'Domestic'
    'www.unionpay.net' = 'Domestic'
    'www.unionpaysecure.com' = 'Domestic'
    'www.chinaunionpay.com' = 'Domestic'
    'www.chinaunionpay.net' = 'Domestic'
    'www.chinapay.com' = 'Domestic'
    'www.cmbchina.com' = 'Domestic'
    'www.citicbank.com' = 'Domestic'
    'www.cebbank.com' = 'Domestic'
    'www.cib.com.cn' = 'Domestic'
    'www.hxb.com.cn' = 'Domestic'
    'www.spdb.com.cn' = 'Domestic'
    'www.cmbc.com.cn' = 'Domestic'
    'mobile.abchina.com' = 'Domestic'
    'mobile.ccb.com' = 'Domestic'
    'www.bankcomm.com' = 'Domestic'
    'www.alipayhk.com' = 'Global'
    'www.alipaymo.com' = 'Global'
    'www.bochk.com' = 'Global'
    'www.bochkonline.com' = 'Global'
    'www.icbc.co.jp' = 'Global'
    'www.icbc.com.au' = 'Global'
    'www.icbc.com.vn' = 'Global'
    'www.bankcomm.com.mo' = 'Global'
    'wechatpay.com.hk' = 'Global'
    'wechatpay.com.my' = 'Global'
    'www.icbc.com.sg' = 'Global'
    'singapore.icbc.com.cn' = 'Global'
    'hk.icbc.com.cn' = 'Global'
    'japan.icbc.com.cn' = 'Global'
    'malaysia.icbc.com.cn' = 'Global'
    'canada.icbc.com.cn' = 'Global'
    'www.icbcasia.com' = 'Global'
    'www.icbc-us.com' = 'Global'
    'www.bankcomm.com.hk' = 'Global'
    'www.hk.bankcomm.com' = 'Global'
    'www.au.bankcomm.com' = 'Global'
    'www.de.bankcomm.com' = 'Global'
    'www.jp.bankcomm.com' = 'Global'
    'www.kr.bankcomm.com' = 'Global'
    'www.uk.bankcomm.com' = 'Global'
    'www.psbc.com' = 'Domestic'
    'www.cgbchina.com.cn' = 'Domestic'
    'www.cbhb.com.cn' = 'Domestic'
    'www.czbank.com' = 'Domestic'
    'www.hfbank.com.cn' = 'Domestic'
    'www.njcb.com.cn' = 'Domestic'
    'www.hzbank.com.cn' = 'Domestic'
    'www.cqcbank.com' = 'Domestic'
    'www.suzhoubank.com' = 'Domestic'
    'www.webank.com' = 'Domestic'
    'www.mybank.cn' = 'Domestic'
    'otherwise-unlisted.example-bank.cn' = 'Domestic'
    'www.starbucks.com.cn' = 'Domestic'
    'www.blued.cn' = 'Domestic'
    'probe-aka.example.cn' = 'Domestic'
    'www.starbucks.com' = 'Global'
    'www.blued.com' = 'Global'
    'aka.ms' = 'Microsoft'
    'alipay.com.example.invalid' = 'Final'
    'www.paypal.com' = 'DIRECT'
    'www.paypal-mktg.com' = 'DIRECT'
    'api.braintreegateway.com' = 'DIRECT'
    'www.douyinec.com' = 'Domestic'
    'douyinact.com' = 'Domestic'
    'douyinact.net' = 'Domestic'
    'v.douyin.com' = 'Domestic'
    'www.jianying.com' = 'Domestic'
    'www.jianyingmicro.com' = 'Domestic'
    'www.editorjianying.com' = 'Domestic'
    'www.editorjianyingk.com' = 'Domestic'
    'douyinliving.com' = 'Domestic'
    'douyinvideo.net' = 'Domestic'
    'idouyinvod.com' = 'Domestic'
    'www.bytedance.com' = 'Domestic'
    'www.taobao.com' = 'Domestic'
    'www.jd.com' = 'Domestic'
    'www.xiaohongshu.com' = 'Domestic'
    'www.bilibili.com' = 'Domestic'
    'www.bilibili.tv' = 'Global'
    'apiintl.biliapi.net' = 'Global'
    'cdn.apiintl.biliapi.net' = 'Global'
    'www.biliintl.co' = 'Global'
    'www.biliintl.com' = 'Global'
    'i0.biliimg.com' = 'Domestic'
    'api.biliapi.net' = 'Domestic'
    'upos-hz-mirrorakam.akamaized.net' = 'Domestic'
    'other.upos-hz-mirrorakam.akamaized.net' = 'Global'
    'console.huaweicloud.com' = 'Domestic'
    'obs.cn-north-4.myhuaweicloud.com' = 'Domestic'
    'ecs.cn-north-4.huaweicloudapis.com' = 'Domestic'
    'www.alicloud.com' = 'Domestic'
    'alicloudapi.com' = 'Domestic'
    'cloud-storage-icloud.example.invalid' = 'Final'
    'baidubcr.com' = 'Domestic'
    'douban.fm' = 'Domestic'
    'www.qingting.fm' = 'Domestic'
    'www.lizhi.fm' = 'Domestic'
    'www.ximalaya.fm' = 'Domestic'
    'a-map.co' = 'Domestic'
    'hupu.gg' = 'Domestic'
    'www.pinduoduo.com' = 'Domestic'
    'img.pddpic.com' = 'Domestic'
    'www.meituan.com' = 'Domestic'
    'www.dianping.com' = 'Domestic'
    'www.ele.me' = 'Domestic'
    'www.12306.cn' = 'Domestic'
    'www.didiglobal.com' = 'Domestic'
    'www.didichuxing.com' = 'Domestic'
    'www.kuaishou.com' = 'Domestic'
    'api.kuaishouapp.com' = 'Domestic'
    'www.cnki.net' = 'Domestic'
    'www.cqvip.com' = 'Domestic'
    'www.kuke.com' = 'Domestic'
    'c.mi.com' = 'Domestic'
    'chat.deepseek.com' = 'Domestic'
    'www.doubao.com' = 'Domestic'
    'ark.cn-beijing.volces.com' = 'Domestic'
    'www.volcengine.com' = 'Domestic'
    'www.coze.cn' = 'Domestic'
    'kimi.moonshot.cn' = 'Domestic'
    'www.kimi.com' = 'Domestic'
    'www.tongyi.com' = 'Domestic'
    'www.qianwen.com' = 'Domestic'
    'chat.qwen.ai' = 'Domestic'
    'open.bigmodel.cn' = 'Domestic'
    'www.apple.com' = 'Apple'
    'www.outlook.com' = 'Microsoft'
    'mail.google.com' = 'Google'
    'www.google.cn' = 'Google'
    'www.youtube.com' = 'YouTube'
    'www.tiktok.com' = 'TikTok'
    'open.tiktokapis.com' = 'TikTok'
    'cdn.tiktok-minis.com' = 'TikTok'
    'cdn.tiktok-row.net' = 'TikTok'
    'cdn.tiktokeu-cdn.com' = 'TikTok'
    'cdn.tiktokminis.us' = 'TikTok'
    'cdn.tiktokrow-cdn.com' = 'TikTok'
    'cdn.tiktokvapp.com' = 'TikTok'
    'cdn.tiktokw.eu' = 'TikTok'
    'accounts.tiktok.com' = 'TikTok'
    'tlivecdn.com' = 'TikTok'
    'p16-tiktokcdn-com.akamaized.net' = 'TikTok'
    'unlisted-customer.akamaized.net' = 'Global'
    'www.capcut.com' = 'TikTok'
    'www.capcutapi.com' = 'TikTok'
    'api.capcutapi.us' = 'TikTok'
    'lf16.capcutcdn-us.com' = 'TikTok'
    'lf16.capcutstatic.com' = 'TikTok'
    'api.byteintlapi.com' = 'TikTok'
    'capcutcdn-us.com.example.invalid' = 'Final'
    'www.tiktok.com.example.invalid' = 'Final'
    'www.tiktokshop.com' = 'TikTok'
    'www.instagram.com' = 'Social'
    'www.facebook.com' = 'Social'
    'static.xx.fbcdn.net' = 'Social'
    'www.threads.net' = 'Social'
    'www.reddit.com' = 'Social'
    'web.whatsapp.com' = 'Social'
    'media.fna.whatsapp.net' = 'Social'
    'x.com' = 'Social'
    'www.linkedin.cn' = 'Social'
    'api.telegram.org' = 'Telegram'
    'cdn1.telesco.pe' = 'Telegram'
    'chatgpt.com' = 'AI'
    'api.openai.com' = 'AI'
    'claude.ai' = 'AI'
    'claude.com' = 'AI'
    'api.anthropic.com' = 'AI'
    'openrouter.ai' = 'AI'
    'www.grok.com' = 'AI'
    'api.cohere.com' = 'AI'
    'character.ai' = 'AI'
    'aida.googleapis.com' = 'AI'
    'aisandbox-pa.googleapis.com' = 'AI'
    'alkalicore-pa.clients6.google.com' = 'AI'
    'daily-cloudcode-pa.googleapis.com' = 'AI'
    'jules.google.com' = 'AI'
    'robinfrontend-pa.googleapis.com' = 'AI'
    'aistudio.google.com' = 'AI'
    'bard.google.com' = 'AI'
    'cloudcode-pa.googleapis.com' = 'AI'
    'geller-pa.googleapis.com' = 'AI'
    'gemini.google.com' = 'AI'
    'generativelanguage.googleapis.com' = 'AI'
    'makersuite.google.com' = 'AI'
    'notebooklm.google.com' = 'AI'
    'proactivebackend-pa.googleapis.com' = 'AI'
    'cdn.claudeusercontent.com' = 'AI'
    'bridge.claudemcpclient.com' = 'AI'
    'api.githubcopilot.com' = 'AI'
    'copilot-proxy.githubusercontent.com' = 'AI'
    'copilotprodattachments.blob.core.windows.net' = 'AI'
    'copilot.cloud.microsoft' = 'AI'
    'sydney.bing.com' = 'AI'
    'edgeservices.bing.com' = 'AI'
    'www.perplexity.com' = 'AI'
    'cdn.pplx.ai' = 'AI'
    'grok.x.com' = 'AI'
    'api.mistral.ai' = 'AI'
    'huggingface.co' = 'AI'
    'www.midjourney.com' = 'AI'
    'api.elevenlabs.io' = 'AI'
    'www.cursor.com' = 'AI'
    'www.suno.com' = 'AI'
    'www.manus.im' = 'AI'
    'openaicom-api-bdcpf8c6d2e9atf6.z01.azurefd.net' = 'AI'
    'openaicomproductionae4b.blob.core.windows.net' = 'AI'
    'production-openaicom-storage.azureedge.net' = 'AI'
    'openaiapi-site.azureedge.net' = 'AI'
    'copilot.microsoft.com' = 'AI'
    'www.netflix.com' = 'Streaming'
    'www.disneyplus.com' = 'Streaming'
    'open.spotify.com' = 'Streaming'
    'www.soundcloud.com' = 'Streaming'
    'auth0.com' = 'AI'
    'challenges.cloudflare.com' = 'AI'
    'dns.google' = 'DNS'
    'dns.cloudflare.com' = 'DNS'
    'doh.pub' = 'DNS'
    'dns.alidns.com' = 'DNS'
    'www.dnsleaktest.com' = 'Global'
    'www.booking.com' = 'Global'
    'www.accuweather.com' = 'Global'
    'www.gandi.net' = 'Global'
    'www.udacity.com' = 'Global'
    'www.whatismyip.com' = 'Global'
    'www.ipv6-test.com' = 'Global'
    'www.weather.com' = 'Global'
    'www.kwai.com' = 'Global'
    'www.kwai.net' = 'Global'
    'oversea-ks-cdn.com' = 'Global'
    'www.itigerup.com' = 'Global'
    'www.tigerbrokers.net' = 'Global'
    'www.aliexpress.com' = 'Global'
    'www.lazada.com' = 'Global'
    'www.temu.com' = 'Global'
    'www.shein.com' = 'Global'
    'log-upload-os.hoyoverse.com' = 'Global'
    'www.starrails.com' = 'Global'
    'www.zenlesszonezero.com' = 'Global'
    'www.mihoyo.com' = 'Domestic'
    'www.yuanshen.com' = 'Domestic'
    'www.github.com' = 'Global'
    'api.github.com' = 'Global'
    'www.microsoft.com' = 'Microsoft'
    'www.discord.com' = 'Global'
    'www.amazon.com' = 'Global'
    'www.wikipedia.org' = 'Global'
    'www.nature.com' = 'Global'
    'store.steampowered.com' = 'Global'
    'www.apache.org' = 'Global'
    'community.oneplus.com' = 'Global'
    'api.snapkit.com' = 'Final'
    'cocacola.co.jp' = 'Global'
    'engagements.appsflyer.com' = 'Final'
    'paypal-security-example.invalid' = 'Final'
    'leakproof.example.invalid' = 'Final'
}

$routeFailures = @()
$partialFailures = @()
foreach ($entry in $routeTests.GetEnumerator()) {
    $policies = @(Find-DomainPolicy $entry.Key -IncludeFallbacks:($phoneRoutes.Contains($entry.Key)))
    $actual = $policies[0]
    foreach ($policy in $policies | Select-Object -Skip 1) {
        if ($policy -ne $entry.Value) { $partialFailures += "$($entry.Key): expected $($entry.Value), got $policy" }
    }
    if ($actual -ne $entry.Value) {
        $routeFailures += "$($entry.Key): expected $($entry.Value), got $actual"
    }
}
$checks += Add-Check 'phone-routes-partial-lists' (!$partialFailures) "tests=$($phoneRoutes.Count); $($partialFailures -join ' | ')"
$routeDetail = if ($routeFailures.Count -gt 0) { $routeFailures -join ' | ' } else { 'none' }
$checks += Add-Check 'representative-routing' ($routeFailures.Count -eq 0) "tests=$($routeTests.Count); errors=$($routeFailures.Count); $routeDetail"

$aiManagedRouteFailures = @()
$aiManagedDomainRules = if ($aiSetRules.Count -eq 1) {
    @(
        Get-RuleSetRules $aiSetRules[0].Value |
            Where-Object { $_.Type -in @('DOMAIN', 'DOMAIN-SUFFIX', 'DOMAIN-KEYWORD') }
    )
}
else {
    @()
    $aiManagedRouteFailures += "AI rule-set count is $($aiSetRules.Count)"
}
foreach ($rule in $aiManagedDomainRules) {
    $probeDomain = if ($rule.Type -eq 'DOMAIN-KEYWORD' -and -not $rule.Value.Contains('.')) {
        "probe-$($rule.Value).example"
    }
    else {
        $rule.Value
    }
    $actual = Find-DomainPolicy $probeDomain
    if ($actual -ne 'AI') {
        $aiManagedRouteFailures += "$probeDomain via $($rule.Type): got $actual"
    }
}
$checks += Add-Check 'managed-ai-first-match' (
    $aiManagedRouteFailures.Count -eq 0
) "tests=$($aiManagedDomainRules.Count); errors=$($aiManagedRouteFailures.Count); first=$($aiManagedRouteFailures | Select-Object -First 1)"

$dnsAddresses = @(
    '8.8.8.8/32', '8.8.4.4/32', '1.1.1.1/32', '1.0.0.1/32',
    '9.9.9.9/32', '149.112.112.112/32',
    '208.67.222.222/32', '208.67.220.220/32',
    '94.140.14.14/32', '94.140.15.15/32',
    '1.12.12.12/32', '120.53.53.53/32',
    '223.5.5.5/32', '223.6.6.6/32', '119.29.29.29/32', '180.76.76.76/32'
)
$dnsRuleErrors = @()
foreach ($address in $dnsAddresses) {
    if (@($rules | Where-Object {
        $_.Type -eq 'IP-CIDR' -and $_.Value -eq $address -and $_.Policy -eq 'DNS' -and $_.Line -lt $firstRemoteSet
    }).Count -ne 1) {
        $dnsRuleErrors += $address
    }
}
$checks += Add-Check 'dns-ip-routing' ($dnsRuleErrors.Count -eq 0) "errors=$($dnsRuleErrors.Count)"

$dnsPortRules = @($rules | Select-Object -First 2 -ExpandProperty Raw | Sort-Object)
$checks += Add-Check 'dns-port-routing' (
    ($dnsPortRules -join '|') -eq 'DST-PORT,53,DNS|DST-PORT,853,DNS'
) "first rules=$($dnsPortRules -join ' | ')"

$lanAddresses = @('192.168.0.0/16', '10.0.0.0/8', '172.16.0.0/12', '127.0.0.0/8')
$lanRuleErrors = @()
foreach ($address in $lanAddresses) {
    $matchingRules = @($rules | Where-Object {
        $_.Type -eq 'IP-CIDR' -and
        $_.Value -eq $address -and
        $_.Policy -eq 'DIRECT' -and
        $_.Raw -match ',no-resolve$'
    })
    if ($matchingRules.Count -ne 1) {
        $lanRuleErrors += $address
    }
}
$checks += Add-Check 'lan-no-resolve' ($lanRuleErrors.Count -eq 0) "errors=$($lanRuleErrors.Count)"

$secretPattern = '(^|,)(password|passwd|username|uuid|token|private-key|public-key|psk)\s*=|ss://|ssr://|vmess://|vless://|trojan://|hy2://|hysteria2://|tuic://|wireguard'
$secretHits = @($lines | Where-Object { $_ -match $secretPattern })
$checks += Add-Check 'no-node-secrets' ($secretHits.Count -eq 0) "hits=$($secretHits.Count)"

$checks | Format-Table -AutoSize
Write-Host "Checks: $($checks.Count); failures: $($failures.Count); inline rules: $($rules.Count); managed sets: $($localRuleSets.Count)"

if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Error $_ }
    exit 1
}
