#Requires -Version 7.0
param(
    [ValidateSet('Status', 'Fetch', 'Update')]
    [string]$Action = 'Status',
    [switch]$AsJson
)
$ErrorActionPreference = 'Stop'
$projectRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$registry = Get-Content -LiteralPath (Join-Path $projectRoot 'resources/knowledge-bases/resources.json') -Raw | ConvertFrom-Json
$resource = @($registry.resources | Where-Object id -eq 'tw-architect-kb-fork')
if ($registry.schemaVersion -ne 1 -or $resource.Count -ne 1) { throw 'Invalid knowledge resource registry.' }
$resource = $resource[0]
$repoRoot = [IO.Path]::GetFullPath((Join-Path $projectRoot $resource.checkoutPath))
if (-not $repoRoot.StartsWith($projectRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Resource checkout must stay inside the development workspace.'
}
if (-not (Test-Path -LiteralPath (Join-Path $repoRoot '.git'))) {
    throw 'Knowledge resource is not cloned. Follow resources/knowledge-bases/README.md.'
}
function Invoke-ResourceGit {
    param([string[]]$GitArguments)
    $result = @(& git -C $repoRoot @GitArguments)
    if ($LASTEXITCODE -ne 0) { throw "Knowledge resource Git failed: $($GitArguments -join ' ')" }
    return $result
}
function Invoke-ResourceGitWithProgress {
    param([string[]]$GitArguments)
    $progress = @(Invoke-ResourceGit -GitArguments $GitArguments)
    if (-not $AsJson) { $progress | Out-Host }
}
$actualRoot = (Invoke-ResourceGit -GitArguments @('rev-parse', '--show-toplevel')) -join ''
if ([IO.Path]::GetFullPath($actualRoot) -ine $repoRoot) { throw 'Checkout resolves to a different repository.' }
if (((Invoke-ResourceGit -GitArguments @('remote', 'get-url', 'origin')) -join '') -cne $resource.origin) { throw 'origin differs from the resource registry.' }
if (((Invoke-ResourceGit -GitArguments @('remote', 'get-url', 'upstream')) -join '') -cne $resource.upstream) { throw 'upstream differs from the resource registry.' }
$branch = (Invoke-ResourceGit -GitArguments @('branch', '--show-current')) -join ''
$dirty = @(Invoke-ResourceGit -GitArguments @('status', '--porcelain=v1'))
if ($Action -eq 'Fetch') {
    Invoke-ResourceGitWithProgress -GitArguments @('fetch', 'origin')
    Invoke-ResourceGitWithProgress -GitArguments @('fetch', 'upstream')
}
if ($Action -eq 'Update') {
    if ($dirty.Count -ne 0) { throw 'Knowledge checkout has local changes. Update refused; preserve and review them first.' }
    if ($branch -cne $resource.defaultBranch) { throw 'Update requires the default branch; topic branches are preserved.' }
    $tracking = (Invoke-ResourceGit -GitArguments @('rev-parse', '--abbrev-ref', '@{upstream}')) -join ''
    $forkRef = "origin/$($resource.defaultBranch)"
    if ($tracking -cne $forkRef) { throw 'Default branch must track the fork on origin.' }
    Invoke-ResourceGitWithProgress -GitArguments @('fetch', 'origin')
    & git -C $repoRoot merge-base --is-ancestor HEAD $forkRef
    if ($LASTEXITCODE -ne 0) { throw 'Local history cannot fast-forward to the fork. Update refused without rewriting history.' }
    Invoke-ResourceGitWithProgress -GitArguments @('merge', '--ff-only', $forkRef)
}
function Get-Comparison {
    param([string]$RemoteRef)
    & git -C $repoRoot rev-parse --verify --quiet $RemoteRef 1>$null
    if ($LASTEXITCODE -ne 0) { return @{ status = 'NOT_FETCHED'; reference = $RemoteRef } }
    $counts = ((Invoke-ResourceGit -GitArguments @('rev-list', '--left-right', '--count', "HEAD...$RemoteRef")) -join '').Trim() -split '\s+'
    return @{ status = 'AVAILABLE'; reference = $RemoteRef; localOnlyCommits = [int]$counts[0]; remoteOnlyCommits = [int]$counts[1] }
}
$report = [ordered]@{
    resourceId = $resource.id
    observedAt = [DateTimeOffset]::UtcNow.ToString('o')
    action = $Action
    checkoutPath = $resource.checkoutPath
    branch = (Invoke-ResourceGit -GitArguments @('branch', '--show-current')) -join ''
    head = (Invoke-ResourceGit -GitArguments @('rev-parse', 'HEAD')) -join ''
    dirty = @(Invoke-ResourceGit -GitArguments @('status', '--porcelain=v1'))
    origin = $resource.origin
    upstream = $resource.upstream
    originComparison = Get-Comparison "origin/$($resource.defaultBranch)"
    upstreamComparison = Get-Comparison "upstream/$($resource.defaultBranch)"
    referencesMayBeStale = ($Action -ne 'Fetch')
    indexExists = Test-Path -LiteralPath (Join-Path $repoRoot $resource.indexPath)
}
if ($AsJson) { $report | ConvertTo-Json -Depth 6 } else { [pscustomobject]$report }
