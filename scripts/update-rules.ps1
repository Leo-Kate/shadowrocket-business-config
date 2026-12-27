[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$rulesDir = Join-Path $repoRoot 'rules'
$tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$tempDir = [IO.Path]::GetFullPath((Join-Path $tempRoot "shadowrocket-rules-$PID"))

if (-not $tempDir.StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Unexpected temporary path: $tempDir"
}

$ruleNames = @(
    'AI.list',
    'Apple.list',
    'Bilibili.list',
    'ChinaIP.list',
    'Disney.list',
    'Facebook.list',
    'Google.list',
    'Instagram.list',
    'Microsoft.list',
    'Netflix.list',
    'PayPal.list',
    'Prevent_DNS_Leaks.list',
    'Proxy.list',
    'Reddit.list',
    'Spotify.list',
    'Telegram.list',
    'TikTok.list',
    'Twitter.list',
    'WeChat.list',
    'YouTube.list',
    # Filter domestic overlaps against this run's curated TikTok snapshot.
    'ChinaDomain.list'
)

# These international editions also appear in the upstream domestic snapshot.
# Keep them on the proxy even when updating only the remote lists on older profiles.
$internationalDomains = @(
    'bilibili.tv', 'biliintl.co', 'biliintl.com', 'apiintl.biliapi.net',
    'alipay.hk', 'alipayhk.com', 'alipaymo.com', 'wechatpay.com.hk', 'wechatpay.com.my',
    'bochk.com', 'bochkonline.com', 'icbcasia.com', 'icbc-us.com', 'icbc-uk.com',
    'icbc.com.sg', 'icbc.co.jp', 'icbc.co.kr', 'icbc.com.au', 'icbc.com.mo',
    'icbc-at.com', 'icbc-cz.com', 'icbc.ae', 'icbc.be', 'icbc.co.id', 'icbc.co.nl',
    'icbc.com.es', 'icbc.com.kh', 'icbc.com.kw', 'icbc.com.la', 'icbc.com.mm',
    'icbc.com.mx', 'icbc.com.pe', 'icbc.com.pk', 'icbc.com.qa', 'icbc.com.vn',
    'icbc.de', 'icbc.eu', 'icbc.lu', 'icbci.com.hk', 'ccbintl.com.hk',
    'icbcmanila.com.cn', 'icbclondon.com',
    'icbcbr.com.br', 'icbcmoscow.ru', 'icbcparis.fr', 'icbcthai.com',
    'icbcstandardbank.com', 'cmbwinglungbank.com', 'pingan.com.hk',
    'bankcomm.com.hk', 'bankcomm.com.mo',
    'bankcomm.com.tw', 'bankcomm.com.au', 'itigerup.com', 'tigerbrokers.net',
    'kwai.com', 'kwai.net', 'oversea-ks-cdn.com', 'aliexpress.com', 'aliexpress.ru',
    'lazada.com', 'temu.com', 'shein.com',
    'genshinimpact.com', 'honkaiimpact3.com', 'honkaistarrail.com', 'hoyo.link',
    'hoyolab.com', 'hoyoverse.com', 'n0vadesktop.com', 'starrails.com',
    'zenlesszonezero.com'
)
$internationalRules = @($internationalDomains | ForEach-Object { "DOMAIN-SUFFIX,$_" })

# These upstream rules are intentionally excluded because they are either too
# broad for a business profile or overlap a domestic product from the same
# vendor. Product-specific domains remain in each managed list.
$excludedRules = @{
    'AI.list' = @('DOMAIN,api.github.com')
    'Apple.list' = @('DOMAIN-KEYWORD,icloud')
    # The equivalent IDN already has an ASCII entry in the PayPal list.
    'PayPal.list' = @('DOMAIN-KEYWORD,paypal', 'DOMAIN-SUFFIX,易付通.cn')
    # The parent suffix would capture apiintl before the proxy list on older
    # profiles. Keep mainland fallback in ChinaDomain, after Proxy.
    'Bilibili.list' = @(
        'DOMAIN,apiintl.biliapi.net', 'DOMAIN-SUFFIX,apiintl.biliapi.net',
        'DOMAIN-SUFFIX,biliapi.net', 'DOMAIN-SUFFIX,bilibili.tv',
        'DOMAIN-SUFFIX,biliintl.co', 'DOMAIN-SUFFIX,biliintl.com'
    )
    'Prevent_DNS_Leaks.list' = @('DOMAIN-KEYWORD,leak')
    # Keep older profiles on the mainland path when only their lists refresh.
    'Disney.list' = @('DOMAIN-SUFFIX,shanghaidisneyresort.com')
    'Proxy.list' = @(
        'DOMAIN-KEYWORD,leak', 'DOMAIN-SUFFIX,xn--bnq297cix3a.cn',
        'DOMAIN-SUFFIX,4008-517-517.cn', 'DOMAIN-SUFFIX,mcd.cn',
        'DOMAIN-SUFFIX,mcdonalds.com.cn', 'DOMAIN-SUFFIX,samsung.com.cn',
        'DOMAIN-SUFFIX,visa.cn', 'DOMAIN-SUFFIX,shanghaidisneyresort.com'
    )
    'TikTok.list' = @(
        'DOMAIN,api.snapkit.com',
        'DOMAIN,cocacola.co.jp',
        'DOMAIN,engagements.appsflyer.com',
        'DOMAIN-SUFFIX,bytedance.com',
        'DOMAIN-SUFFIX,bytedance.net',
        'DOMAIN-SUFFIX,pstatp.com'
    )
}

# Product-specific additions that are intentionally retained even when the
# upstream snapshot changes.
$requiredRules = @{
    # Preserve the reviewed mainland routes while the upstream prefixes fluctuate.
    'ChinaIP.list' = @(
        'IP-CIDR,123.66.0.0/16,no-resolve', 'IP-CIDR,221.174.0.0/17,no-resolve',
        'IP-CIDR,223.26.0.0/24,no-resolve'
    )
    'ChinaDomain.list' = @('DOMAIN-SUFFIX,shanghaidisneyresort.com')
    'Proxy.list' = $internationalRules
    'Bilibili.list' = @('DOMAIN,api.biliapi.net')
    'PayPal.list' = @('DOMAIN-SUFFIX,paypal-mktg.com', 'DOMAIN-SUFFIX,xn--bnq297cix3a.cn')
    'TikTok.list' = @(
        'DOMAIN,p16-tiktokcdn-com.akamaized.net', 'DOMAIN-SUFFIX,tiktokapis.com',
        'DOMAIN-SUFFIX,byteintlapi.com', 'DOMAIN-SUFFIX,capcut.com',
        'DOMAIN-SUFFIX,capcutapi.com', 'DOMAIN-SUFFIX,capcutapi.us',
        'DOMAIN-SUFFIX,capcutcdn-us.com', 'DOMAIN-SUFFIX,capcutstatic.com',
        'DOMAIN-SUFFIX,tiktok-minis.com', 'DOMAIN-SUFFIX,tiktok-row.net',
        'DOMAIN-SUFFIX,tiktokeu-cdn.com', 'DOMAIN-SUFFIX,tiktokminis.us',
        'DOMAIN-SUFFIX,tiktokrow-cdn.com', 'DOMAIN-SUFFIX,tiktokvapp.com',
        'DOMAIN-SUFFIX,tiktokw.eu', 'DOMAIN-SUFFIX,ttcdn-us.com'
    )
    'WeChat.list' = @(
        'DOMAIN-SUFFIX,serviceweixin.com', 'DOMAIN-SUFFIX,wechatapp.com',
        'DOMAIN-SUFFIX,wxpayui.com', 'DOMAIN-SUFFIX,wechatpay.cn',
        'DOMAIN-SUFFIX,wechatpay.com', 'DOMAIN-SUFFIX,tenpay.com',
        # Preserve the individual addresses common to the prior WeChat
        # prefixes and ChinaDomain host routes. Never expand them to /24.
        'IP-CIDR,101.32.104.4/32,no-resolve', 'IP-CIDR,101.32.104.41/32,no-resolve',
        'IP-CIDR,101.32.104.56/32,no-resolve', 'IP-CIDR,101.32.118.25/32,no-resolve',
        'IP-CIDR,101.32.133.16/32,no-resolve', 'IP-CIDR,101.32.133.209/32,no-resolve',
        'IP-CIDR,101.32.133.53/32,no-resolve', 'IP-CIDR,129.226.107.244/32,no-resolve',
        'IP-CIDR,129.226.3.47/32,no-resolve'
    )
    'Apple.list' = @(
        'DOMAIN-SUFFIX,icloud.com',
        'DOMAIN-SUFFIX,icloud.com.cn',
        'DOMAIN-SUFFIX,icloud-content.com',
        'DOMAIN,www-cdn.icloud.com.akadns.net'
    )
    'AI.list' = @(
        'DOMAIN-SUFFIX,oaistatsig.com',
        'DOMAIN-SUFFIX,chatgpt.site',
        'DOMAIN-SUFFIX,crixet.com',
        'DOMAIN-SUFFIX,claudeusercontent.com',
        'DOMAIN-SUFFIX,clau.de',
        'DOMAIN-SUFFIX,claudemcpclient.com',
        'DOMAIN-SUFFIX,claudemcpcontent.com',
        'DOMAIN-SUFFIX,gemini.gstatic.com',
        'DOMAIN,notebooklm-pa.googleapis.com',
        'DOMAIN,notebooklm.googleapis.com',
        'DOMAIN-SUFFIX,notebook.google.com',
        'DOMAIN,aicode.googleapis.com',
        'DOMAIN,cloudaicompanion.googleapis.com',
        'DOMAIN-SUFFIX,ai.studio',
        'DOMAIN-SUFFIX,githubcopilot.com',
        'DOMAIN,copilot-proxy.githubusercontent.com',
        'DOMAIN,copilot-telemetry.githubusercontent.com',
        'DOMAIN,origin-tracker.githubusercontent.com',
        'DOMAIN,copilot-workspace.githubnext.com',
        'DOMAIN,copilotprodattachments.blob.core.windows.net',
        'DOMAIN-SUFFIX,copilot.cloud.microsoft',
        'DOMAIN-SUFFIX,copilot.com',
        'DOMAIN,sydney.bing.com',
        'DOMAIN-SUFFIX,edgeservices.bing.com',
        'DOMAIN,services.bingapis.com',
        'DOMAIN,gateway.bingviz.microsoft.net',
        'DOMAIN,gateway.bingviz.microsoftapp.net',
        'DOMAIN-SUFFIX,api.microsoftapp.net',
        'DOMAIN-SUFFIX,perplexity.com',
        'DOMAIN,ppl-ai-file-upload.s3.amazonaws.com',
        'DOMAIN,pplx-res.cloudinary.com',
        'DOMAIN-SUFFIX,grok.x.com',
        'DOMAIN-SUFFIX,mistral.ai',
        'DOMAIN-SUFFIX,codestral.com',
        'DOMAIN-SUFFIX,pplx.ai',
        'DOMAIN-SUFFIX,huggingface.co',
        'DOMAIN-SUFFIX,hf.co',
        'DOMAIN-SUFFIX,cohere.com',
        'DOMAIN-SUFFIX,character.ai',
        'DOMAIN-SUFFIX,midjourney.com',
        'DOMAIN-SUFFIX,mj.run',
        'DOMAIN-SUFFIX,runwayml.com',
        'DOMAIN-SUFFIX,stability.ai',
        'DOMAIN-SUFFIX,elevenlabs.io',
        'DOMAIN-SUFFIX,replicate.com',
        'DOMAIN-SUFFIX,together.ai',
        'DOMAIN-SUFFIX,cursor.com',
        'DOMAIN-SUFFIX,cursor.sh',
        'DOMAIN-SUFFIX,codeium.com',
        'DOMAIN-SUFFIX,windsurf.com',
        'DOMAIN-SUFFIX,suno.com',
        'DOMAIN-SUFFIX,suno.ai',
        'DOMAIN-SUFFIX,udio.com',
        'DOMAIN-SUFFIX,ideogram.ai',
        'DOMAIN-SUFFIX,leonardo.ai',
        'DOMAIN-SUFFIX,heygen.com',
        'DOMAIN-SUFFIX,manus.im',
        'DOMAIN-SUFFIX,phind.com',
        'DOMAIN-SUFFIX,you.com',
        'DOMAIN-SUFFIX,blackbox.ai',
        'DOMAIN-SUFFIX,civitai.com',
        'DOMAIN-SUFFIX,fal.ai',
        'DOMAIN-SUFFIX,fireworks.ai',
        'DOMAIN-SUFFIX,cerebras.ai',
        'DOMAIN-SUFFIX,luma.ai',
        'DOMAIN-SUFFIX,krea.ai',
        'DOMAIN-SUFFIX,recraft.ai',
        'DOMAIN-SUFFIX,v0.dev',
        'DOMAIN-SUFFIX,bolt.new',
        'DOMAIN-SUFFIX,lovable.dev',
        'DOMAIN-SUFFIX,devin.ai'
    )
}

$allowedTypes = @(
    'DOMAIN',
    'DOMAIN-SUFFIX',
    'DOMAIN-KEYWORD',
    'DOMAIN-WILDCARD',
    'DOMAIN-REGEX',
    'IP-CIDR',
    'IP-CIDR6',
    'IP-ASN',
    'USER-AGENT',
    'PROCESS-NAME',
    'URL-REGEX',
    'DEST-PORT',
    'DST-PORT',
    'PROTOCOL',
    'AND',
    'OR',
    'NOT'
)

New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

try {
    foreach ($name in $ruleNames) {
        $url = "https://raw.githubusercontent.com/Repcz/Tool/X/Shadowrocket/Rules/$name"
        $destination = Join-Path $tempDir $name

        try {
            Invoke-WebRequest -Uri $url -UseBasicParsing -OutFile $destination -MaximumRetryCount 2 -RetryIntervalSec 3
        }
        catch {
            if ([int]$_.Exception.Response.StatusCode -notin 500, 502, 503, 504) { throw }
            # Keep the same public source and branch if the raw CDN is unavailable.
            Write-Warning "Raw download failed for $name. Retrying via GitHub Contents."
            $apiUrl = "https://api.github.com/repos/Repcz/Tool/contents/Shadowrocket/Rules/${name}?ref=X"
            Invoke-WebRequest -Uri $apiUrl -OutFile $destination -Headers @{ Accept = 'application/vnd.github.raw+json' } -MaximumRetryCount 2 -RetryIntervalSec 3
        }
        $lines = Get-Content -LiteralPath $destination -Encoding UTF8
        $modified = $false

        if ($name -eq 'ChinaDomain.list') {
            # IP networks are maintained by ChinaIP and the per-service lists.
            # Do not let shared cloud blocks, UA strings or CDN keywords force DIRECT.
            $excludedHosts = @{}
            $excludedSuffixes = @{}
            foreach ($rule in ($internationalRules + @(Get-Content -LiteralPath (Join-Path $tempDir 'TikTok.list') -Encoding UTF8))) {
                if ($rule -match '^DOMAIN-SUFFIX,(.+)$') { $excludedSuffixes[$Matches[1].Trim()] = $true }
                if ($rule -match '^DOMAIN,(.+)$') { $excludedHosts[$Matches[1].Trim()] = $true }
            }
            $lines = @(foreach ($line in $lines) {
                $rule = $line.Trim()
                if (-not $rule -or $rule.StartsWith('#')) { $line; continue }
                if ($rule -notmatch '^DOMAIN(-SUFFIX)?,([^,]+)$') { continue }
                $domain = $Matches[2].Trim()
                if ($excludedHosts.ContainsKey($domain)) { continue }
                while (-not $excludedSuffixes.ContainsKey($domain) -and $domain.Contains('.')) {
                    $domain = $domain.Substring($domain.IndexOf('.') + 1)
                }
                if (-not $excludedSuffixes.ContainsKey($domain)) { $rule }
            })
            $modified = $true
        }

        if ($name -eq 'WeChat.list') {
            # App user agents also appear on unrelated sites inside the WeChat browser.
            # Match the service's domains and explicit CIDRs without hostname substrings.
            $lines = @($lines | Where-Object {
                $rule = $_.Trim()
                -not $rule -or $rule.StartsWith('#') -or
                    $rule -match '^(DOMAIN(-SUFFIX)?|IP-CIDR6?),'
            })
            $modified = $true
        }

        if ($excludedRules.ContainsKey($name)) {
            $excluded = @($excludedRules[$name])
            $lines = @($lines | Where-Object { $_.Trim() -notin $excluded })
            $modified = $true
        }

        if ($name -eq 'ChinaIP.list') {
            # Includes 102.220.89.0/24 (AFRINIC, ZA) reviewed on 2026-12-28.
            # Omit new foreign/unconfirmed ranges and replace the three fragmented
            # or mixed prefixes with their reviewed counterparts in requiredRules.
            $skipPrefixes = @(
                '64.96.5.0/24', '87.82.58.0/24', '102.220.89.0/24', '103.98.75.0/24', '107.148.6.0/24',
                '108.165.28.0/22', '202.92.4.0/22', '203.162.166.0/23', '222.167.160.0/23',
                '223.26.1.0/24', '223.26.0.0/23', '123.66.128.0/17', '221.174.16.0/21', '221.174.24.0/23'
            )
            $lines = @($lines | Where-Object { $_.Trim().Split(',')[1] -notin $skipPrefixes })
            $modified = $true
            for ($index = 0; $index -lt $lines.Count; $index++) {
                $trimmedRule = $lines[$index].Trim()
                if ($trimmedRule -match '^IP-(CIDR6?|ASN),' -and $trimmedRule -notmatch ',no-resolve$') {
                    $lines[$index] = "$trimmedRule,no-resolve"
                    $modified = $true
                }
            }
        }

        if ($requiredRules.ContainsKey($name)) {
            $existingRules = @($lines | ForEach-Object { $_.Trim() })
            $missingRules = @($requiredRules[$name] | Where-Object { $_ -notin $existingRules })
            if ($missingRules.Count -gt 0) {
                $lines += ''
                $lines += if ($name -eq 'Apple.list') {
                    '# Locally maintained iCloud domains'
                }
                elseif ($name -eq 'AI.list') {
                    '# Locally maintained high-confidence overseas AI services'
                }
                else {
                    '# Locally maintained service rules'
                }
                $lines += $missingRules
                $modified = $true
            }
        }

        $activeLines = @($lines | Where-Object {
            $_.Trim() -and -not $_.Trim().StartsWith('#')
        })

        if ($modified) {
            $summaryLabel = if ($name -eq 'ChinaIP.list') {
                'prefix review and no-resolve hardening'
            }
            elseif ($name -eq 'WeChat.list' -or $requiredRules.ContainsKey($name)) {
                'curation'
            }
            else {
                'safety filters'
            }
            for ($index = 0; $index -lt $lines.Count; $index++) {
                if ($lines[$index] -match '^# .*: \d+\s*$') {
                    $lines[$index] = "# Active rules after local $summaryLabel`: $($activeLines.Count)"
                    break
                }
            }

            $utf8NoBom = New-Object Text.UTF8Encoding($false)
            [IO.File]::WriteAllText($destination, (($lines -join "`n") + "`n"), $utf8NoBom)
        }

        if ($activeLines.Count -eq 0) {
            throw "$name contains no active rules"
        }

        foreach ($line in $activeLines) {
            $type = ($line.Split(',')[0]).Trim().ToUpperInvariant()
            if ($type -notin $allowedTypes) {
                throw "$name contains unsupported rule type: $type"
            }
            if ($line -match ',(DIRECT|PROXY|REJECT)(,|$)') {
                throw "$name contains an embedded policy: $line"
            }
        }

        Write-Host "Validated $name ($($activeLines.Count) rules)"
    }

    New-Item -ItemType Directory -Path $rulesDir -Force | Out-Null
    foreach ($name in $ruleNames) {
        Copy-Item -LiteralPath (Join-Path $tempDir $name) -Destination (Join-Path $rulesDir $name) -Force
    }
}
finally {
    if (Test-Path -LiteralPath $tempDir) {
        Remove-Item -LiteralPath $tempDir -Recurse -Force
    }
}

Write-Host 'Managed Shadowrocket rule snapshots updated successfully.'
