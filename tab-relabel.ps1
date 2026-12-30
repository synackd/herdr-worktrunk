# Relabel a tab-mode worktree tab after the branch `wt switch` landed on.
#
#   tab-relabel.ps1 <herdr-bin> <tab-id> [-NoSave]
#
# The picked name comes from $env:WT_PICKER_NAME, which picker.ps1 sets on the
# tab: with -File, a name starting with - would be taken for a parameter. -NoSave
# means the shell could not be moved into the worktree, so nothing is remembered.
#
# picker.ps1 types this into the new tab's shell once `wt switch` has finished
# and the shell has moved into the worktree, running it as its own Windows
# PowerShell process with -ExecutionPolicy Bypass. Windows twin of
# tab-relabel.sh, without the shell-integration check: picker.ps1 cds into the
# path worktrunk reports itself. On a detached HEAD there is no branch to show,
# so the placeholder label the picker set stays.
param([string]$Herdr, [string]$TabId, [switch]$NoSave)
$Name = $env:WT_PICKER_NAME
. "$PSScriptRoot\config.ps1"
. "$PSScriptRoot\helpers.ps1"

if (-not $Herdr -or -not $TabId -or -not $Name) {
  [Console]::Error.WriteLine('usage: tab-relabel.ps1 <herdr-bin> <tab-id> [-NoSave], with WT_PICKER_NAME set')
  exit 2
}

$branch = [string](git branch --show-current 2>$null)
if (-not $branch) { exit 0 }
$state = Get-WorktrunkPreparedLabel (Get-WtCurrentPath) $branch $Name '' '' $Herdr
& $Herdr tab rename $TabId (ConvertTo-WorktrunkNativeText $state.Label) | Out-Null
if ($LASTEXITCODE -eq 0 -and -not $NoSave) {
  # Every tab is new; keep the workspace's last generated label intact.
  $state.Managed = $false
  Save-WorktrunkLabel $state $branch
}
exit 0
