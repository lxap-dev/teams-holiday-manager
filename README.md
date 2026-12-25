# Teams Holiday Manager

**Creates public holiday schedules in Microsoft Teams, so your auto attendants know when you are closed.** Pick a country, a region and the years, check the list, click once.

[![CI](https://github.com/lxap-dev/teams-holiday-manager/actions/workflows/ci.yml/badge.svg)](https://github.com/lxap-dev/teams-holiday-manager/actions/workflows/ci.yml)

<img src="docs/screenshot.png" alt="Window with country, region and year selection, a list of holidays with check boxes, a log and the button Create in Teams" width="460">

## What it does

- Loads the public holidays of more than 200 countries and territories
- Knows regions: choose Sachsen, and Buß- und Bettag is ticked while Fronleichnam is not
- Shows every holiday before anything happens, and you can tick or untick each one
- Creates one Teams schedule per holiday, for example `DE - Holiday - Neujahr (2027)`
- Skips schedules that already exist, so you can run it again next year
- Never changes or deletes existing schedules

## Use it

You need Windows and a Teams account that is allowed to manage auto attendants. Paste this into PowerShell:

```powershell
irm https://github.com/lxap-dev/teams-holiday-manager/releases/latest/download/Teams-HolidayGUI.ps1 -OutFile "$env:TEMP\Teams-HolidayGUI.ps1"
powershell -ExecutionPolicy Bypass -File "$env:TEMP\Teams-HolidayGUI.ps1"
```

1. Choose country, region and years, then check the list.
2. Click **Create in Teams** and sign in to Microsoft.
3. Confirm the account and the number of schedules.

If Microsoft's `MicrosoftTeams` PowerShell module is missing, the tool asks before installing it for your user. Afterwards, assign the schedules to your auto attendant in the Teams admin center.

## Good to know

- **Check the list.** Some holidays apply only to parts of a region, such as Mariä Himmelfahrt in Bavaria. They are listed, but not ticked for you.
- **Names of regions** are shown for Germany and Austria. Other countries show the official code, such as `CH-ZH`.
- **Holiday data comes from [Nager.Date](https://nagerholidays.com).** Its [terms](https://nagerholidays.com/legal/termsofservice) ask for a sponsorship if you use it commercially. The tool sends only country and year there.
- The window does not respond while the Microsoft sign-in is open.
- The automated tests use a stand-in for Teams. Try one holiday first, and please [open an issue](https://github.com/lxap-dev/teams-holiday-manager/issues) if something fails.

## Coming from version 1.0?

On a Windows whose date format does not use slashes, such as German, version 1.0 sent dates as `25.12.2026`. Microsoft documents only `25/12/2026`. If Teams refused them, version 1.0 still reported success. **Check in the Teams admin center whether your holidays are really there.** Running 2.0 adds the missing ones.

[MIT](LICENSE) · [Changelog](CHANGELOG.md) · made by [Lxap](https://github.com/lxap-dev)
