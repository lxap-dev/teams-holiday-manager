# Teams Holiday Manager 2.0.1 - https://github.com/lxap-dev/teams-holiday-manager
# Creates public holiday schedules in Microsoft Teams. Nothing is written before you confirm.

$ApiUrl = 'https://nagerholidays.com/api/v3'

# The API only knows codes. Everywhere else the code is shown as it is.
$RegionNames = @{
    'DE-BB' = 'Brandenburg'; 'DE-BE' = 'Berlin'; 'DE-BW' = 'Baden-Württemberg'; 'DE-BY' = 'Bayern'
    'DE-HB' = 'Bremen'; 'DE-HE' = 'Hessen'; 'DE-HH' = 'Hamburg'; 'DE-MV' = 'Mecklenburg-Vorpommern'
    'DE-NI' = 'Niedersachsen'; 'DE-NW' = 'Nordrhein-Westfalen'; 'DE-RP' = 'Rheinland-Pfalz'; 'DE-SH' = 'Schleswig-Holstein'
    'DE-SL' = 'Saarland'; 'DE-SN' = 'Sachsen'; 'DE-ST' = 'Sachsen-Anhalt'; 'DE-TH' = 'Thüringen'
    'AT-1' = 'Burgenland'; 'AT-2' = 'Kärnten'; 'AT-3' = 'Niederösterreich'; 'AT-4' = 'Oberösterreich'; 'AT-5' = 'Salzburg'
    'AT-6' = 'Steiermark'; 'AT-7' = 'Tirol'; 'AT-8' = 'Vorarlberg'; 'AT-9' = 'Wien'
}

function Get-HolidayData([string]$Path) {
    # The parentheses matter: Windows PowerShell 5.1 passes a JSON array on as one single object.
    (Invoke-RestMethod -Uri "$ApiUrl/$Path" -TimeoutSec 20 -ErrorAction Stop) | Where-Object { $_ }
}

function ConvertTo-Holiday($Entries, [string]$CountryCode) {
    # Some countries list the same day twice, for example once as public and once as an observance.
    $holidays = @(foreach ($group in ($Entries | Group-Object { "$($_.date)|$($_.localName)" })) {
        $public = @($group.Group | Where-Object { $_.types -contains 'Public' })
        $used = $(if ($public) { $public } else { $group.Group })
        [pscustomobject]@{
            Date = [datetime]::ParseExact($group.Group[0].date, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
            Name = $group.Group[0].localName
            Nationwide = [bool]($used | Where-Object global)
            Regions = @($used | ForEach-Object { $_.counties } | Where-Object { $_ } | Sort-Object -Unique)
            Public = [bool]$public
            ScheduleName = ''
        }
    })
    foreach ($group in ($holidays | Group-Object { "$($_.Date.Year)|$($_.Name)" })) {
        foreach ($holiday in $group.Group) {
            # Same name on different days (Summer Bank Holiday in the UK) needs the full date to stay unique.
            $when = $(if ($group.Count -gt 1) { $holiday.Date.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) } else { $holiday.Date.Year })
            $holiday.ScheduleName = "$CountryCode - Holiday - $($holiday.Name) ($when)"
        }
    }
    $holidays | Sort-Object Date, Name
}

function Test-HolidayApplies($Holiday, [string]$Region) {
    $Holiday.Public -and ($Holiday.Nationwide -or ($Region -and $Holiday.Regions -contains $Region))
}

function Format-Holiday($Holiday) {
    $note = $(if (-not $Holiday.Public) { '  (not a public holiday)' } elseif (-not $Holiday.Nationwide) { "  ($(($Holiday.Regions -replace '^[A-Z]+-', '') -join ', '))" })
    "$($Holiday.Date.ToString('yyyy-MM-dd ddd', [Globalization.CultureInfo]::InvariantCulture))  $($Holiday.Name)$note"
}

function New-TeamsHoliday($Holidays, [scriptblock]$Log) {
    $result = @{ Created = 0; Skipped = 0; Failed = 0 }
    $existing = @(Get-CsOnlineSchedule -ErrorAction Stop | ForEach-Object { $_.Name })
    # Teams accepts only d/m/yyyy. Without the invariant culture, a German Windows sends 25.12.2026.
    $invariant = [Globalization.CultureInfo]::InvariantCulture
    foreach ($holiday in $Holidays) {
        if ($existing -contains $holiday.ScheduleName) {
            $result.Skipped++
            & $Log "Already there: $($holiday.ScheduleName)"
            continue
        }
        try {
            $range = New-CsOnlineDateTimeRange -Start $holiday.Date.ToString('d/M/yyyy', $invariant) -End $holiday.Date.AddDays(1).ToString('d/M/yyyy', $invariant) -ErrorAction Stop
            New-CsOnlineSchedule -Name $holiday.ScheduleName -FixedSchedule -DateTimeRanges @($range) -ErrorAction Stop | Out-Null
            $result.Created++
            & $Log "Created: $($holiday.ScheduleName)"
        } catch {
            $result.Failed++
            & $Log "FAILED: $($holiday.ScheduleName): $($_.Exception.Message)"
        }
    }
    $result
}

function Show-Message([string]$Text, [string]$Buttons = 'OK', [string]$Icon = 'Information') {
    "$([System.Windows.Forms.MessageBox]::Show($form, $Text, 'Teams Holiday Manager', $Buttons, $Icon))"
}

function Show-HolidayForm([scriptblock]$OnShown) {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()
    # Older Windows Server versions do not offer TLS 1.2 by themselves.
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $blue = [System.Drawing.Color]::FromArgb(0, 95, 184)
    $bold = [System.Drawing.FontStyle]::Bold
    $state = @{ Cache = @{}; Holidays = @(); Filling = $false; Connected = $false }

    $form = New-Object System.Windows.Forms.Form -Property @{
        Text = 'Teams Holiday Manager'; ClientSize = New-Object System.Drawing.Size(560, 690); StartPosition = 'CenterScreen'
        FormBorderStyle = 'FixedDialog'; MaximizeBox = $false; BackColor = [System.Drawing.Color]::FromArgb(243, 243, 243)
        Font = New-Object System.Drawing.Font('Segoe UI', 9)
    }
    function Add-Control([string]$Type, [int]$X, [int]$Y, [int]$Width, [int]$Height, $Property = @{}) {
        $control = New-Object "System.Windows.Forms.$Type" -Property $Property
        $control.SetBounds($X, $Y, $Width, $Height)
        $form.Controls.Add($control)
        $control
    }
    $null = Add-Control Label 20 14 520 32 @{ Text = 'Teams Holiday Manager'; ForeColor = $blue; Font = New-Object System.Drawing.Font('Segoe UI', 16, $bold) }
    $null = Add-Control Label 20 56 250 18 @{ Text = '&Country' }
    $cmbCountry = Add-Control ComboBox 20 76 250 26 @{ DropDownStyle = 'DropDownList' }
    $null = Add-Control Label 290 56 250 18 @{ Text = '&Region' }
    $cmbRegion = Add-Control ComboBox 290 76 250 26 @{ DropDownStyle = 'DropDownList' }
    $year = (Get-Date).Year
    $null = Add-Control Label 20 118 70 20 @{ Text = '&From year' }
    # Ordered, because PowerShell 7 shuffles a plain hashtable and the year is invalid before the maximum is set.
    $numFrom = Add-Control NumericUpDown 92 115 70 24 ([ordered]@{ Minimum = $year; Maximum = $year + 10; Value = $year })
    $null = Add-Control Label 182 118 55 20 @{ Text = '&To year' }
    $numTo = Add-Control NumericUpDown 240 115 70 24 ([ordered]@{ Minimum = $year; Maximum = $year + 10; Value = $year + 1 })
    $btnReload = Add-Control Button 440 113 100 28 @{ Text = 'Re&load' }
    $lblStatus = Add-Control Label 20 154 520 18 @{ Font = New-Object System.Drawing.Font('Segoe UI', 9, $bold) }
    $list = Add-Control CheckedListBox 20 176 520 290 @{ CheckOnClick = $true; IntegralHeight = $false; HorizontalScrollbar = $true; AccessibleName = 'Holidays to create' }
    $txtLog = Add-Control TextBox 20 478 520 140 @{ Multiline = $true; ReadOnly = $true; ScrollBars = 'Vertical'; BackColor = [System.Drawing.Color]::White; Font = New-Object System.Drawing.Font('Consolas', 9); AccessibleName = 'Log' }
    $btnCreate = Add-Control Button 20 630 520 44 @{ Text = 'Create in Teams'; Enabled = $false; BackColor = $blue; ForeColor = [System.Drawing.Color]::White; FlatStyle = 'Flat'; Font = New-Object System.Drawing.Font('Segoe UI', 10, $bold) }

    function Write-Log([string]$Text) { $txtLog.AppendText("$Text`r`n"); $form.Refresh() }
    function Update-Count([int]$Count = $list.CheckedItems.Count) {
        $lblStatus.Text = "$Count of $($list.Items.Count) upcoming holidays selected"
        $btnCreate.Enabled = $Count -gt 0
    }
    function Update-List {
        $state.Filling = $true
        $list.Items.Clear()
        $region = $(if ($cmbRegion.SelectedItem) { $cmbRegion.SelectedItem.Code })
        foreach ($holiday in $state.Holidays) { [void]$list.Items.Add((Format-Holiday $holiday), [bool](Test-HolidayApplies $holiday $region)) }
        $state.Filling = $false
        Update-Count
    }
    function Update-Holidays {
        if (-not $cmbCountry.SelectedItem) { return }
        $form.UseWaitCursor = $true
        $state.Holidays = @()
        $list.Items.Clear()
        $btnCreate.Enabled = $false
        $lblStatus.Text = 'Loading holidays...'
        $form.Refresh()
        $code = $cmbCountry.SelectedItem.countryCode
        try {
            $entries = foreach ($y in ([int]$numFrom.Value)..([int]$numTo.Value)) {
                $key = "PublicHolidays/$y/$code"
                if (-not $state.Cache.ContainsKey($key)) { $state.Cache[$key] = @(Get-HolidayData $key) }
                $state.Cache[$key]
            }
            $all = @(ConvertTo-Holiday $entries $code)
            $state.Holidays = @($all | Where-Object { $_.Date -ge (Get-Date).Date })
            $previous = $(if ($cmbRegion.SelectedItem) { $cmbRegion.SelectedItem.Code })
            $regions = @([pscustomobject]@{ Code = ''; Label = 'Nationwide holidays only' }) + @($all | ForEach-Object { $_.Regions } | Sort-Object -Unique | ForEach-Object {
                [pscustomobject]@{ Code = $_; Label = $(if ($RegionNames[$_]) { $RegionNames[$_] } else { $_ }) }
            } | Sort-Object Label)
            $state.Filling = $true
            $cmbRegion.DisplayMember = 'Label'
            $cmbRegion.Items.Clear()
            $cmbRegion.Items.AddRange($regions)
            $cmbRegion.SelectedIndex = [Math]::Max(0, [array]::IndexOf(@($regions.Code), $previous))
            Update-List
        } catch {
            $lblStatus.Text = 'Could not load the holidays. Check your connection and press Reload.'
            Write-Log "ERROR: $($_.Exception.Message)"
        } finally {
            $state.Filling = $false
            $form.UseWaitCursor = $false
        }
    }
    function Update-Countries {
        try {
            $lblStatus.Text = 'Loading countries...'
            $form.Refresh()
            $countries = @(Get-HolidayData 'AvailableCountries' | Sort-Object name)
            $state.Filling = $true
            $cmbCountry.DisplayMember = 'name'
            $cmbCountry.Items.Clear()
            $cmbCountry.Items.AddRange($countries)
            $cmbCountry.SelectedIndex = [Math]::Max(0, [array]::IndexOf(@($countries.countryCode), [Globalization.RegionInfo]::CurrentRegion.TwoLetterISORegionName))
        } catch {
            $lblStatus.Text = 'Could not load the countries. Check your connection and press Reload.'
            Write-Log "ERROR: $($_.Exception.Message)"
        } finally { $state.Filling = $false }
        Update-Holidays
    }

    $cmbCountry.Add_SelectedIndexChanged({ if (-not $state.Filling) { Update-Holidays } })
    $cmbRegion.Add_SelectedIndexChanged({ if (-not $state.Filling) { Update-List } })
    $numFrom.Add_ValueChanged({ if ($numTo.Value -lt $numFrom.Value) { $numTo.Value = $numFrom.Value } else { Update-Holidays } })
    $numTo.Add_ValueChanged({ if ($numFrom.Value -gt $numTo.Value) { $numFrom.Value = $numTo.Value } else { Update-Holidays } })
    $btnReload.Add_Click({ $state.Cache.Clear(); if ($cmbCountry.Items.Count) { Update-Holidays } else { Update-Countries } })
    # ItemCheck fires before the box changes, so the new state has to be added by hand.
    $list.Add_ItemCheck({ if (-not $state.Filling) { Update-Count ($list.CheckedItems.Count + $(if ($_.NewValue -eq 'Checked') { 1 } else { -1 })) } })

    $btnCreate.Add_Click({
        $selected = @($list.CheckedIndices | ForEach-Object { $state.Holidays[$_] })
        $inputs = $cmbCountry, $cmbRegion, $numFrom, $numTo, $btnReload, $list, $btnCreate
        $inputs | ForEach-Object { $_.Enabled = $false }
        try {
            if (-not (Get-Command Connect-MicrosoftTeams -ErrorAction SilentlyContinue)) {
                if ((Show-Message "This needs Microsoft's PowerShell module 'MicrosoftTeams'. Install it now for your user from the PowerShell Gallery?" 'YesNo' 'Question') -ne 'Yes') { Write-Log 'Cancelled, nothing was changed.'; return }
                Write-Log 'Installing the MicrosoftTeams module, this can take a few minutes...'
                if ($PSVersionTable.PSVersion.Major -lt 6) { Install-PackageProvider NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force -ErrorAction Stop | Out-Null }
                Install-Module MicrosoftTeams -Scope CurrentUser -Force -AllowClobber -ErrorAction Stop
            }
            Write-Log 'Waiting for the Microsoft sign-in...'
            $connection = Connect-MicrosoftTeams -ErrorAction Stop
            $state.Connected = $true
            if ((Show-Message "Create $($selected.Count) holiday schedules in Teams, signed in as $($connection.Account)?" 'YesNo' 'Question') -ne 'Yes') { Write-Log 'Cancelled, nothing was changed.'; return }
            $result = New-TeamsHoliday $selected { param($Text) Write-Log $Text }
            $summary = "$($result.Created) created, $($result.Skipped) already there, $($result.Failed) failed."
            Write-Log $summary
            $null = Show-Message $summary 'OK' $(if ($result.Failed) { 'Warning' } else { 'Information' })
        } catch {
            Write-Log "ERROR: $($_.Exception.Message)"
            $null = Show-Message $_.Exception.Message 'OK' 'Error'
        } finally {
            $inputs | ForEach-Object { $_.Enabled = $true }
        }
    })
    $form.Add_Shown({ Write-Log 'Ready. Nothing is written to Teams before you confirm.'; Update-Countries; if ($OnShown) { & $OnShown } })
    try { [void]$form.ShowDialog() } finally {
        if ($state.Connected) { Disconnect-MicrosoftTeams -ErrorAction SilentlyContinue | Out-Null }
        $form.Dispose()
    }
}

if ($MyInvocation.InvocationName -ne '.') { Show-HolidayForm }
