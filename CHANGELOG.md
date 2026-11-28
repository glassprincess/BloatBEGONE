# Changelog

## 1.0.2 — 2026-11-28

- Replaced the menu heading with the supplied ASCII art. Narrow terminals show a compact heading.

## 1.0.1 — 2026-11-28

- Read package dependencies once per inventory query instead of repeating the full scan for each package.
- Added a regression check for single-pass indexing and retention of all dependent apps.

## 1.0.0 — 2026-11-28

- Normal: 10 optional Windows apps and 4 advertising preferences.
- Advanced: individual selection of 22 additional apps.
- Exact current-account Appx removal, framework/dependency checks and post-operation verification.
- Settings/app-inventory snapshots, conflict-aware settings restore and manual Store reinstall guidance.
- Console menu, eye animation, standard UAC with account guard and SHA-256-pinned loader.
- Isolated tests for Windows PowerShell 5.1 and PowerShell 7.
