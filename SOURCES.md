# Источники

Проверено 28 ноября 2026 года. Каталог — собственная ограниченная подборка, а не выполнение всех твиков сторонних проектов.

- [Win11Debloat: каталог приложений](https://github.com/Raphire/Win11Debloat/blob/3d8feefbbc672d55af4b84c8681a1996538e04e2/Config/Apps.json) — точные имена многих необязательных пакетов. В BloatBEGONE нет широкого поиска по частям имени; многие приложения из исходного Normal перенесены в Advanced или сохранены.
- [WinUtil: настройки](https://github.com/ChrisTitusTech/winutil/blob/70c23c80641d7370532af2f619b2842658600842/config/tweaks.json) — сравнение подходов к debloat. Отключение обновлений, очистка системных компонентов и массовое удаление приложений не перенесены.
- [privacy.sexy: Windows-каталог](https://github.com/undergroundwires/privacy.sexy/blob/7b956f3d8c8b80bbb2b5d0f77912431bf98fdafb/src/application/collections/windows.yaml) — дополнительная сверка. Не переносились удаления WinSxS, служб, защитных компонентов и точек восстановления.
- [Sophia Script](https://github.com/farag2/Sophia-Script-for-Windows) — сопоставление пользовательских настроек рекламных предложений: `SilentInstalledAppsEnabled`, `ShowSyncProviderNotifications`. Остальные ContentDeliveryManager-предпочтения также встречаются в [Win11Debloat](https://github.com/Raphire/Win11Debloat).
- [Microsoft: Remove-AppxPackage](https://learn.microsoft.com/en-us/powershell/module/appx/remove-appxpackage) — удаление регистрации приложения из аккаунта, работа с bundle. `PreserveApplicationData` ограничен пакетами разработки; обычное удаление Store-приложений не используется как способ сохранения данных.
- [Microsoft: Get-AppxPackage](https://learn.microsoft.com/en-us/powershell/module/appx/get-appxpackage) — инвентаризация установленных пакетов текущего аккаунта.
- [Microsoft: Remove-AppxProvisionedPackage](https://learn.microsoft.com/en-us/powershell/module/dism/remove-appxprovisionedpackage) — отдельный механизм удаления провижининга для будущих пользователей. В первой версии BloatBEGONE не вызывается.
- [Microsoft: Experience policies](https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-experience#allowwindowsconsumerfeatures) — различия поддержки consumer-политик по редакциям. Не выдаём неподдерживаемую политику за работающую на Home/Pro.
- [Microsoft: OneDrive uninstall](https://support.microsoft.com/en-us/office/turn-off-disable-or-uninstall-onedrive-f32a17ce-3336-40fe-9c38-6efb09f944b0) - удаление клиента отдельно от облачных файлов.
- [Microsoft: пользовательская и системная установка OneDrive](https://learn.microsoft.com/en-us/sharepoint/per-machine-installation) - расположение клиента и область действия `/allusers`.
- [Microsoft: установка Office в образ AVD](https://learn.microsoft.com/en-us/azure/virtual-desktop/install-office-on-wvd-master-image) - штатный вызов `OneDriveSetup.exe /uninstall`.
- [Microsoft: Files On-Demand](https://learn.microsoft.com/en-us/onedrive/files-on-demand-windows) - online-only файл не содержит локально загруженного содержимого. Удаление клиента не является скачиванием или резервным копированием этих файлов.

Бэкап, проверка конфликта и UAC/консольные функции основаны на [STOPtelemetry](https://github.com/glassprincess/STOPtelemetry). Лицензия MIT сохранена. Текущий список не даёт оценки процента удаления bloatware или прироста производительности: такие цифры требуют измерений на конкретной системе.

## Локальное разделение проектов

Отключение функций перенесено из STOPtelemetry в Advanced. Назначение, последствия и источники перечислены в [MIGRATED.md](MIGRATED.md). Сервисы диагностики DPS/WDI и MDM не обозначаются как телеметрия.
