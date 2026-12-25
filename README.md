# Teams Holiday Manager

**Creates public holiday schedules in Microsoft Teams, so your auto attendants know when you are closed.** Pick a country and the years, click once.

<img src="docs/screenshot.png" alt="Window with country selection, planning period, log and the button Create Holidays in Teams" width="420">

## What it does

- Gets the official public holidays of the selected country from [Nager.Date](https://date.nager.at)
- Creates one Teams schedule per holiday, for example `DE - Holiday - Neujahr (2026)`
- Skips schedules that already exist, so you can run it again next year
- Shows every created schedule in the log

## Use it

You need Windows and a Teams account that is allowed to manage auto attendants.

1. Download [`Teams-HolidayGUI.ps1`](Teams-HolidayGUI.ps1).
2. Right-click the file and choose **Run with PowerShell**.
3. Choose the country, start year and end year.
4. Click **Create Holidays in Teams** and sign in to Microsoft.

On the first run the script installs Microsoft's `MicrosoftTeams` PowerShell module for your user. When it is done, assign the schedules to your auto attendant in the Teams admin center.

## Good to know

- **Regional holidays are included for the whole country.** For Germany that means holidays such as Epiphany, which only some states have. Remove the ones that do not apply to you.
- Not every country in the list has holiday data. The log tells you if there is none.
- The option "Create holidays as optimized calendar blocks" has no effect yet.

[MIT](LICENSE) · made by [Lxap](https://github.com/lxap-dev)
