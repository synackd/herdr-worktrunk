$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\config.ps1"
. "$PSScriptRoot\..\helpers.ps1"
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('wt-labels-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $tmp | Out-Null
$env:HERDR_PLUGIN_CONFIG_DIR = $tmp
function Assert-Equal($Expected, $Actual) {
  if ([string]$Expected -cne [string]$Actual) { throw "expected [$Expected], got [$Actual]" }
}
try {
  $cases = Get-Content -LiteralPath "$PSScriptRoot\label_cases.json" -Encoding UTF8 -Raw | ConvertFrom-Json
  foreach ($case in $cases) {
    $lines = @($case.config.PSObject.Properties | ForEach-Object { $_.Name + " = '" + $_.Value + "'" })
    if ($case.PSObject.Properties['config_raw']) { $lines = @($case.config_raw) }
    [IO.File]::WriteAllLines((Join-Path $tmp 'config.toml'), [string[]]$lines, (New-Object Text.UTF8Encoding $false))
    # Capture Console.Error, which is how warnings are emitted on both platforms.
    $writer = New-Object IO.StringWriter
    $previous = [Console]::Error
    try {
      [Console]::SetError($writer)
      $actual = Get-WorktrunkSwitchLabel $case.branch $case.selection $case.repo $case.pr
    } finally { [Console]::SetError($previous) }
    Assert-Equal $case.expected $actual
    Assert-Equal $case.warning ([bool]$writer.ToString())
  }
  $repo = Join-Path $tmp 'repo'
  git init -q --initial-branch=main $repo
  git -C $repo -c commit.gpgsign=false -c user.email=t@example.com -c user.name=test commit -q --allow-empty -m init
  $checkout = Join-Path $tmp 'checkout'
  git -C $repo worktree add -q -b feature/login $checkout
  Set-Content -LiteralPath (Join-Path $tmp 'config.toml') -Value 'label_preset = "default"'
  $state = Get-WorktrunkPreparedLabel $checkout feature/login pr:123 repo
  Assert-Equal 'feature/login (pr:123)' $state.Label
  Save-WorktrunkLabel $state feature/login
  $state = Get-WorktrunkPreparedLabel $checkout feature/login feature/login repo
  Assert-Equal 123 $state.Pr
  Assert-Equal 'feature/login (pr:123)' $state.Label
  Set-Content -LiteralPath (Join-Path $tmp 'config.toml') -Value ''
  $state = Get-WorktrunkPreparedLabel $checkout feature/login feature/login repo
  Assert-Equal 'feature/login (pr:123)' $state.Label
  Set-Content -LiteralPath (Join-Path $tmp 'config.toml') -Value 'label_preset = "pr-first"'
  $state = Get-WorktrunkPreparedLabel $checkout feature/login feature/login repo
  Assert-Equal '#123 feature/login' $state.Label
  Save-WorktrunkLabel $state feature/login
  # A write that fails (here on git's lock file) is reported.
  $lock = $state.File + '.lock'
  Set-Content -LiteralPath $lock -Value ''
  $writer = New-Object IO.StringWriter
  $previous = [Console]::Error
  $ErrorActionPreference = 'Continue'   # git reports the lock on stderr
  try {
    [Console]::SetError($writer)
    Save-WorktrunkLabel $state feature/login 2>$null
  } finally { [Console]::SetError($previous); $ErrorActionPreference = 'Stop' }
  Assert-Equal $true $writer.ToString().Contains('could not save')
  Remove-Item -LiteralPath $lock
  Save-WorktrunkLabel $state feature/login
  Assert-Equal $true (Test-Path -LiteralPath $state.File)
  $state = Get-WorktrunkPreparedLabel $checkout different different repo
  Assert-Equal '' $state.Pr
  # With no PR there is nothing to remember.
  Save-WorktrunkLabel $state different
  Assert-Equal $false (Test-Path -LiteralPath $state.File)
  $state = Get-WorktrunkPreparedLabel $repo main main repo
  Assert-Equal '' $state.Pr
  Assert-Equal '' $state.File
  Save-WorktrunkLabel $state main
  if (Test-Path -LiteralPath (Join-Path $repo '.git\herdr-worktrunk-label')) { throw 'unexpected main checkout label state' }
  Write-Output 'label tests passed'
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force }
