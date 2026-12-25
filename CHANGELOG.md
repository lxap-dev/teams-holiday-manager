# Changelog

## 2.0.1 (2026-12-25)

- Fixed: in PowerShell 7 the window sometimes failed to open

## 2.0.0 (2026-12-25)

Fixed

- Dates are sent in the format Teams documents, whatever the Windows language. A German Windows sent `25.12.2026` instead of `25/12/2026`
- Failures are counted and shown with their real reason. Before, they were logged as "No data" and the tool still reported success
- Holidays with the same name on different days no longer get the same schedule name
- Days that the holiday service lists twice are created once
- Observances and school or bank days are no longer created as public holidays
- Holidays in the past are no longer created
- Start and end year can no longer be reversed

Added

- Region selection
- List of all holidays with check boxes before anything is created
- Confirmation with the signed-in account and the number of schedules
- Question before the MicrosoftTeams module is installed
- Sign-out when the window closes
- Tests, including the window itself

Changed

- The country list comes from the holiday service, so it no longer offers countries without data
- The tool starts with the country of your Windows settings

Removed

- The option "Create holidays as optimized calendar blocks", which had no effect

## 1.0.0

- First version
