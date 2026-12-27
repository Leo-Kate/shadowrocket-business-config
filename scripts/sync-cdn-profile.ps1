[CmdletBinding()]
param([switch]$Check)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$profileName = 'Leo-CDN.conf'
$output = Join-Path $root $profileName
$source = [IO.File]::ReadAllText((Join-Path $root 'Shadowrocket_Business_Stable.conf'))
$raw = 'https://raw.githubusercontent.com/Leo-Kate/shadowrocket-business-config/main'
$cdn = 'https://cdn.jsdelivr.net/gh/Leo-Kate/shadowrocket-business-config@main'

# Change only the active update URL and rule downloads. Keep the routing policy byte-identical.
$update = "update-url = $raw/Shadowrocket_Business_Stable.conf"
$prefix = "RULE-SET,$raw/rules/"
if (@($source.Split("`n") -clike 'update-url*').Count -ne 1 -or
    -not $source.Contains("`n$update`n") -or
    @($source.Split("`n") -clike "$prefix*").Count -ne 22) {
    throw 'Unexpected source profile. Verify the update URL and 22 rule sets before generating.'
}
$expected = $source.Replace($update, "update-url = $cdn/$profileName").Replace($prefix, "RULE-SET,$cdn/rules/")
if ($expected.Contains($raw)) { throw 'An original download URL remains in the CDN profile.' }

if ($Check) {
    if (-not (Test-Path -LiteralPath $output -PathType Leaf) -or
        -not [Linq.Enumerable]::SequenceEqual([IO.File]::ReadAllBytes($output), [Text.Encoding]::UTF8.GetBytes($expected))) {
        throw 'Leo-CDN.conf is missing or stale. Run scripts/sync-cdn-profile.ps1 after editing the main profile.'
    }
    Write-Host 'CDN profile matches the source except for the update URL and 22 rule URLs.'
} else {
    [IO.File]::WriteAllText($output, $expected, [Text.UTF8Encoding]::new($false))
}
