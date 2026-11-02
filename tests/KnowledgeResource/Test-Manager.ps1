#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$projectRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$fixtureRoot = Join-Path $projectRoot ('test-artifacts/architect-kb-resource/fixture-' + [Guid]::NewGuid().ToString('N'))
$originRoot = Join-Path $fixtureRoot 'local-origin'
$wrapperRoot = Join-Path $fixtureRoot 'development-workspace'
$checkoutRelative = 'resources/knowledge-bases/HJPLUS_Taiwan_Architect_KB'
$checkoutRoot = Join-Path $wrapperRoot $checkoutRelative
$wrapperScript = Join-Path $wrapperRoot 'scripts/manage-architect-kb.ps1'
$powershellCommand = Join-Path $PSHOME 'pwsh.exe'
New-Item -ItemType Directory -Path $originRoot, (Split-Path $wrapperScript), (Split-Path $checkoutRoot) -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $projectRoot 'scripts/manage-architect-kb.ps1') -Destination $wrapperScript
$registryPath = Join-Path $wrapperRoot 'resources/knowledge-bases/resources.json'
$registry = @{ schemaVersion = 1; resources = @(@{ id = 'tw-architect-kb-fork'; checkoutPath = $checkoutRelative; origin = $originRoot; upstream = $originRoot; defaultBranch = 'main'; indexPath = 'docs/kb.json' }) }
$registry | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $registryPath -Encoding utf8
function Invoke-FixtureGit {
    param([string]$Repo, [string[]]$Arguments)
    $output = @(& git -C $Repo @Arguments)
    if ($LASTEXITCODE -ne 0) { throw "Fixture Git failed: $($Arguments -join ' ')" }
    return $output
}
function Assert {
    param([bool]$Condition, [string]$Name)
    if (-not $Condition) { throw "FAIL $Name" }
    $script:checks.Add($Name)
    Write-Output "PASS $Name"
}
function Manager {
    param([string]$Action, [bool]$ShouldPass)
    $output = @(& $powershellCommand -NoProfile -File $wrapperScript -Action $Action -AsJson 2>&1)
    $code = $LASTEXITCODE
    if (($code -eq 0) -ne $ShouldPass) { throw "Unexpected manager exit $code : $($output -join "`n")" }
    if ($ShouldPass) { return (($output | Where-Object { $_ -is [string] }) -join "`n" | ConvertFrom-Json) }
    return $output -join "`n"
}
$checks = [Collections.Generic.List[string]]::new()
$null = Invoke-FixtureGit -Repo $originRoot -Arguments @('init', '-b', 'main')
$null = Invoke-FixtureGit -Repo $originRoot -Arguments @('config', 'user.name', 'Knowledge Resource Fixture')
$null = Invoke-FixtureGit -Repo $originRoot -Arguments @('config', 'user.email', 'fixture@example.invalid')
Set-Content -LiteralPath (Join-Path $originRoot 'knowledge.txt') -Value 'initial' -Encoding utf8
$null = Invoke-FixtureGit -Repo $originRoot -Arguments @('add', 'knowledge.txt')
$null = Invoke-FixtureGit -Repo $originRoot -Arguments @('commit', '-m', 'fixture initial knowledge')
& git clone --quiet --no-hardlinks $originRoot $checkoutRoot
if ($LASTEXITCODE -ne 0) { throw 'Fixture clone failed.' }
$null = Invoke-FixtureGit -Repo $checkoutRoot -Arguments @('remote', 'add', 'upstream', $originRoot)
$null = Invoke-FixtureGit -Repo $checkoutRoot -Arguments @('config', 'user.name', 'Knowledge Resource Fixture')
$null = Invoke-FixtureGit -Repo $checkoutRoot -Arguments @('config', 'user.email', 'fixture@example.invalid')
$initial = Manager -Action Status -ShouldPass $true
Assert -Condition ($initial.branch -eq 'main' -and $initial.dirty.Count -eq 0) -Name 'Status reads only the independent checkout'
Set-Content -LiteralPath (Join-Path $originRoot 'knowledge.txt') -Value 'updated in fork fixture' -Encoding utf8
$null = Invoke-FixtureGit -Repo $originRoot -Arguments @('add', 'knowledge.txt')
$null = Invoke-FixtureGit -Repo $originRoot -Arguments @('commit', '-m', 'fixture fork update')
$updated = Manager -Action Update -ShouldPass $true
$originHead = (Invoke-FixtureGit -Repo $originRoot -Arguments @('rev-parse', 'HEAD')) -join ''
Assert -Condition ($updated.head -eq $originHead -and (Get-Content -LiteralPath (Join-Path $checkoutRoot 'knowledge.txt') -Raw).Contains('updated in fork fixture')) -Name 'Update performs a real fast-forward from the fork'
$headBeforeDirty = $updated.head
$dirtyFile = Join-Path $checkoutRoot 'uncommitted.txt'
Set-Content -LiteralPath $dirtyFile -Value 'preserve this user work' -Encoding utf8
$failure = Manager -Action Update -ShouldPass $false
$afterDirty = Manager -Action Status -ShouldPass $true
Assert -Condition ($failure.Contains('local changes') -and $afterDirty.head -eq $headBeforeDirty -and (Get-Content -LiteralPath $dirtyFile -Raw).Contains('preserve this user work')) -Name 'Dirty checkout is refused and local work survives'
if (-not ([IO.Path]::GetFullPath($dirtyFile)).StartsWith([IO.Path]::GetFullPath($fixtureRoot) + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'Fixture cleanup scope mismatch.' }
Remove-Item -LiteralPath $dirtyFile
$null = Invoke-FixtureGit -Repo $checkoutRoot -Arguments @('switch', '-c', 'codex/fixture-topic')
$failure = Manager -Action Update -ShouldPass $false
$afterTopic = Manager -Action Status -ShouldPass $true
Assert -Condition ($failure.Contains('default branch') -and $afterTopic.branch -eq 'codex/fixture-topic' -and $afterTopic.head -eq $headBeforeDirty) -Name 'Topic branch is refused without switching it'
$null = Invoke-FixtureGit -Repo $checkoutRoot -Arguments @('switch', 'main')
Set-Content -LiteralPath (Join-Path $checkoutRoot 'local-knowledge.txt') -Value 'local-only commit' -Encoding utf8
$null = Invoke-FixtureGit -Repo $checkoutRoot -Arguments @('add', 'local-knowledge.txt')
$null = Invoke-FixtureGit -Repo $checkoutRoot -Arguments @('commit', '-m', 'fixture local-only change')
$localHead = (Invoke-FixtureGit -Repo $checkoutRoot -Arguments @('rev-parse', 'HEAD')) -join ''
$failure = Manager -Action Update -ShouldPass $false
$afterDivergence = Manager -Action Status -ShouldPass $true
Assert -Condition ($failure.Contains('cannot fast-forward') -and $afterDivergence.head -eq $localHead) -Name 'Local history is preserved when fast-forward is impossible'
$registry.resources[0].checkoutPath = '../local-origin'
$registry | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $registryPath -Encoding utf8
$failure = Manager -Action Status -ShouldPass $false
Assert -Condition ($failure.Contains('inside the development workspace')) -Name 'Resource paths outside the workspace are refused'
$report = @{ status = 'PASS'; checks = @($checks); fixtureRoot = $fixtureRoot; scope = 'Disposable local Git repositories only; no remote pushes or Revit calls' }
$report | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $projectRoot 'test-artifacts/architect-kb-resource/manager-tests.json') -Encoding utf8
