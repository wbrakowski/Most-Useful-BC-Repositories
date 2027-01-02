#requires -Version 7.0
$ErrorActionPreference = 'Stop'
$path = Join-Path $PSScriptRoot README.md
$original = Get-Content -LiteralPath $path -Raw
$nl = if ($original.Contains("`r`n")) { "`r`n" } else { "`n" }
$body = ($original -replace '(?s)<!-- popularity:start -->.*?<!-- popularity:end -->', '').TrimEnd()
$nav = '**Browse by** · [Category](#categories) · [Popularity ★](#popularity)'
if (!$body.Contains($nav)) {
    $body = $body.Replace('## 📑 Content', "$nav$nl$nl<a name='categories'></a>$nl$nl## 📑 Content")
}
$entries = foreach ($line in ($body -split '\r?\n')) {
    if ($line -match '^###? ([^*].*)$') { $category = $Matches[1] }
    # Related projects appear as bold list links under the primary entry.
    if ($line -match '^(?:(?:> )?###|-) \*\*\[(.+?)\]\((https://[^)]+)\)') {
        $url = $Matches[2]
        $slug = $url -replace '^https://github.com/', ''
        if ($url -eq 'https://eos-solutions.github.io/Gordon') { $slug = 'EOS-Solutions/Gordon' }
        if ($slug -notmatch '^[\w.-]+/[\w.-]+$') { throw "Unknown repository URL $url" }
        [pscustomobject]@{Slug=$slug; Category=$category}
    }
}
if (!$entries) { throw 'No repositories found' }
$rows = $entries | Group-Object Slug | ForEach-Object -ThrottleLimit 6 -Parallel {
    $slug = $_.Name
    $stars = gh api "repos/$slug" --jq .stargazers_count 2>$null
    if ($LASTEXITCODE -ne 0 -or $stars -notmatch '^\d+$') { $stars = -1 }
    [pscustomobject]@{Slug=$slug; Stars=[int]$stars; Category=($_.Group.Category | Sort-Object -Unique) -join ', '}
}
if ($rows.Count -ne ($entries.Slug | Sort-Object -Unique).Count -or @($rows | Where-Object Stars -lt 0).Count -gt 10) { throw 'Incomplete GitHub results' }
$ranking = @(
    '<!-- popularity:start -->'
    '## Popularity'
    ''
    "[Browse by category](#categories) · $($rows.Count) repositories · GitHub stars on $(Get-Date -Format yyyy-MM-dd)"
    ''
    'Ties are sorted by repository name. A dash means the star count was unavailable.'
    ''
    '| Rank | Stars | Repository | Category |'
    '| ---: | ---: | :--- | :--- |'
    $rank = 0
    foreach ($row in ($rows | Sort-Object @{Expression='Stars';Descending=$true}, Slug)) {
        $slug = $row.Slug
        $stars = $row.Stars
        if ($stars -lt 0) { Write-Warning $slug; $stars = '—'; $number = '—' }
        else { $number = ++$rank }
        "| $number | $stars | [$slug](https://github.com/$slug) | $($row.Category) |"
    }
    ''
    '[Back to categories](#categories) · [Refresh this list with PowerShell 7 and GitHub CLI](Update-Popularity.ps1)'
    '<!-- popularity:end -->'
)
if ((Get-Content -LiteralPath $path -Raw) -cne $original) { throw 'README changed during refresh' }
[IO.File]::WriteAllText($path, $body + $nl + $nl + ($ranking -join $nl) + $nl)
