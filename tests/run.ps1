# Plain asserts, so the tests run the same in Windows PowerShell 5.1 and PowerShell 7 without modules.
# Teams and the holiday API are replaced by fakes: the tests never sign in and need no network.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\Teams-HolidayGUI.ps1"
$script:count = 0
function Assert-Equal($Actual, $Expected, $Name) {
    if ("$Actual" -cne "$Expected") { throw "$Name`: expected '$Expected', got '$Actual'" }
    $script:count++
}
function New-Entry($Date, $Name, $Counties, $Types = @('Public')) {
    [pscustomobject]@{ date = $Date; localName = $Name; global = -not $Counties; counties = $Counties; types = $Types }
}

# Converting API data
$h = @(ConvertTo-Holiday @((New-Entry '2026-12-25' 'Weihnachten'), (New-Entry '2026-11-18' 'Buß- und Bettag' @('DE-SN'))) 'DE')
Assert-Equal ($h.ScheduleName -join '|') 'DE - Holiday - Buß- und Bettag (2026)|DE - Holiday - Weihnachten (2026)' 'names stay compatible with 1.0, sorted by date'
Assert-Equal (@($h | Where-Object { Test-HolidayApplies $_ '' }).Name) 'Weihnachten' 'nationwide only'
Assert-Equal (@($h | Where-Object { Test-HolidayApplies $_ 'DE-SN' }).Count) 2 'Sachsen'
Assert-Equal (@($h | Where-Object { Test-HolidayApplies $_ 'DE-BY' }).Count) 1 'Bayern'
Assert-Equal (Format-Holiday $h[0]) '2026-11-18 Wed  Buß- und Bettag  (SN)' 'list text'
$h = @(ConvertTo-Holiday @((New-Entry '2026-08-03' 'Bank' @('GB-SCT')), (New-Entry '2026-08-31' 'Bank' @('GB-ENG'))) 'GB')
Assert-Equal ($h.ScheduleName -join '|') 'GB - Holiday - Bank (2026-08-03)|GB - Holiday - Bank (2026-08-31)' 'same name on two days'
$h = @(ConvertTo-Holiday @((New-Entry '2026-04-06' 'Ostermontag' @('CH-ZH')), (New-Entry '2026-04-06' 'Ostermontag' @('CH-VS') @('Observance'))) 'CH')
Assert-Equal "$($h.Count) $($h[0].Regions) $($h[0].Public)" '1 CH-ZH True' 'same day listed twice'
$h = @(ConvertTo-Holiday @(New-Entry '2026-02-14' 'Valentine' $null @('Observance')) 'US')
Assert-Equal (Test-HolidayApplies $h[0] '') 'False' 'observances are not preselected'
Assert-Equal (@(ConvertTo-Holiday @() 'XX').Count) 0 'no data'

# Creating schedules
$script:ranges = @(); $script:made = @(); $script:existing = @(); $script:broken = ''
function Get-CsOnlineSchedule { [CmdletBinding()] param() $script:existing | ForEach-Object { [pscustomobject]@{ Name = $_ } } }
function New-CsOnlineDateTimeRange { [CmdletBinding()] param([string]$Start, [string]$End) $script:ranges += "$Start-$End"; 'range' }
function New-CsOnlineSchedule { [CmdletBinding()] param([string]$Name, [switch]$FixedSchedule, $DateTimeRanges)
    if ($script:broken -and $Name -like "*$script:broken*") { Write-Error 'Access denied' }
    $script:made += $Name
}
$culture = [Threading.Thread]::CurrentThread.CurrentCulture
try {
    foreach ($name in 'de-DE', 'en-US', 'sv-SE', 'ar-SA') {
        [Threading.Thread]::CurrentThread.CurrentCulture = $name
        $script:ranges = @()
        $h = @(ConvertTo-Holiday @(New-Entry '2026-12-31' 'Silvester') 'DE')
        $null = New-TeamsHoliday $h { }
        Assert-Equal $script:ranges '31/12/2026-1/1/2027' "date format on $name"
    }
} finally { [Threading.Thread]::CurrentThread.CurrentCulture = $culture }
$script:existing = @('DE - Holiday - A (2026)'); $script:broken = 'B'; $script:made = @(); $script:log = @()
$r = New-TeamsHoliday @(ConvertTo-Holiday @((New-Entry '2026-01-01' 'A'), (New-Entry '2026-01-02' 'B'), (New-Entry '2026-01-03' 'C')) 'DE') { param($Text) $script:log += $Text }
Assert-Equal "$($r.Created) $($r.Skipped) $($r.Failed)" '1 1 1' 'one failure does not stop the rest and is counted'
Assert-Equal $script:made 'DE - Holiday - C (2026)' 'only the new one is created'
Assert-Equal $script:log[1] 'FAILED: DE - Holiday - B (2026): Access denied' 'the real reason is logged'

# The window, clicked through with fakes
$next = (Get-Date).Year + 1
$script:offline = $false; $script:answers = @(); $script:messages = @(); $script:disconnected = 0
function Get-HolidayData([string]$Path) {
    if ($script:offline) { throw 'offline' }
    if ($Path -eq 'AvailableCountries') { return [pscustomobject]@{ countryCode = 'AT'; name = 'Austria' }, [pscustomobject]@{ countryCode = 'DE'; name = 'Germany' } }
    $null, $y, $code = $Path -split '/'
    New-Entry "$y-01-01" 'Neujahr'
    New-Entry "$y-01-06" 'Heilige Drei Könige' @("$code-BY", "$code-BW")
    New-Entry "$y-12-31" "Ende $code"
}
function Show-Message($Text, $Buttons, $Icon) { $script:messages += $Text; if ($Buttons -eq 'YesNo') { $first, $script:answers = $script:answers; $first } }
function Connect-MicrosoftTeams { [CmdletBinding()] param() [pscustomobject]@{ Account = 'admin@contoso.com' } }
function Disconnect-MicrosoftTeams { [CmdletBinding()] param() $script:disconnected++ }
$script:guiError = $null; $script:existing = @(); $script:broken = ''; $script:made = @()
Show-HolidayForm {
    try {
        $cmbCountry.SelectedIndex = 1
        $numTo.Value = $next; $numFrom.Value = $next
        Assert-Equal "$($list.Items.Count) $($list.CheckedItems.Count) $($btnCreate.Enabled)" '3 2 True' 'nationwide preselected'
        $cmbRegion.SelectedIndex = 2
        Assert-Equal "$($cmbRegion.Text) $($list.CheckedItems.Count)" 'Bayern 3' 'region adds its holidays'
        $list.SetItemChecked(2, $false)
        Assert-Equal $lblStatus.Text '2 of 3 upcoming holidays selected' 'counter follows the boxes'
        $script:answers = @('No'); $btnCreate.PerformClick()
        Assert-Equal "$($script:made.Count) $($btnCreate.Enabled)" '0 True' 'answering No creates nothing'
        $script:answers = @('Yes'); $btnCreate.PerformClick()
        Assert-Equal ($script:made -join '|') "DE - Holiday - Neujahr ($next)|DE - Holiday - Heilige Drei Könige ($next)" 'exactly the ticked holidays are created'
        Assert-Equal $script:messages[-1] '2 created, 0 already there, 0 failed.' 'summary'
        $script:broken = 'Neujahr'; $script:answers = @('Yes'); $btnCreate.PerformClick()
        Assert-Equal $script:messages[-1] '1 created, 0 already there, 1 failed.' 'failures are not reported as success'
        $numTo.Value = $next + 1
        Assert-Equal "$($list.Items.Count) $($cmbRegion.Text)" '6 Bayern' 'region survives a year change'
        $numFrom.Value = $next + 2
        Assert-Equal $numTo.Value ($next + 2) 'years cannot be reversed'
        $script:offline = $true; $btnReload.PerformClick()
        Assert-Equal "$($list.Items.Count) $($btnCreate.Enabled)" '0 False' 'offline: nothing to create'
        $script:offline = $false; $btnReload.PerformClick()
        Assert-Equal $list.Items.Count 3 'reload recovers'
    } catch { $script:guiError = $_ } finally { $form.Close() }
}
if ($script:guiError) { throw $script:guiError }
Assert-Equal $script:disconnected 1 'signs out when the window closes'
"$script:count checks passed"
