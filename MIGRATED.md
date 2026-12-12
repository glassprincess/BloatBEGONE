# Настройки, перенесённые из STOPtelemetry

Все пункты этого файла находятся в Advanced и не входят в Normal. Телеметрические отчёты и метрики остаются в STOPtelemetry. SysMain, MDM, смарт-карты, Xbox, облачные функции и AI не считаются телеметрией только из-за работы в фоне.

Параметр `-AdvancedOptions` принимает ID группы из таблицы. В меню группа задаёт один вопрос; Enter выбирает её, Backspace пропускает, Esc отменяет весь выбор. Пример:

```powershell
.\BloatBEGONE.ps1 -Mode Apply -AdvancedOptions 'service.SysMain,tweak.EdgeBackground' -WhatIf
```

Службы и машинные политики затрагивают весь компьютер. Удаление Appx по-прежнему относится к текущему аккаунту. Перед записью сохраняются настройки, состояние службы и отложенный запуск; после изменения выполняется повторное чтение. Восстановление не затирает наблюдаемые сторонние изменения. Бэкап не хранит данные Recall, файлы и данные приложений.

## Группы и последствия

| ID выбора | Назначение | Последствия |
| --- | --- | --- |
| `service.SysMain` | Disable SysMain preloading | Changes app preloading/cache behavior; no guaranteed speedup. |
| `service.dmwappushservice` | Disable MDM push routing | May break device management and management messages. |
| `service.WdiServiceHost` | Disable Diagnostic Service Host | Disables supported local troubleshooting tasks. |
| `service.WdiSystemHost` | Disable Diagnostic System Host | Disables supported local system diagnostics. |
| `service.DPS` | Disable Diagnostic Policy Service | Disables Windows problem detection and troubleshooting. |
| `service.RemoteRegistry` | Disable Remote Registry | Remote administration tools may stop working. |
| `service.Fax` | Disable Fax | Fax sending and receiving becomes unavailable. |
| `service.SCPolicySvc` | Disable Smart Card Removal Policy | Changes security behavior when a smart card is removed. |
| `service.ScDeviceEnum` | Disable Smart Card Device Enumeration | Smart-card device discovery may stop working. |
| `service.SCardSvr` | Disable Smart Card | Smart-card login, certificates and signing may stop working. |
| `service.TabletInputService` | Disable Legacy touch keyboard and handwriting | Touch keyboard and handwriting may stop working. |
| `service.MapsBroker` | Disable Downloaded Maps Manager | Offline map management may stop working. |
| `service.lfsvc` | Disable Geolocation | Location-dependent apps may stop working correctly. |
| `service.RetailDemo` | Disable Retail Demo | Disables retail demonstration mode. |
| `service.wisvc` | Disable Windows Insider | Insider enrollment and preview management may stop working. |
| `service.XblAuthManager` | Disable Xbox Live authentication | Xbox sign-in and dependent games may fail. |
| `service.XblGameSave` | Disable Xbox Live cloud saves | Game-save synchronization may fail. |
| `service.XboxNetApiSvc` | Disable Xbox Live networking | Xbox multiplayer and network features may fail. |
| `service.DmEnrollmentSvc` | Disable MDM enrollment | May prevent work/school device enrollment. |
| `tweak.StartupApps` | Disable startup-app compatibility task | Disables StartupAppTask compatibility/startup processing. |
| `tweak.ActivityHistory` | Disable activity history publishing and sync | Activity history and cross-device continuation may stop working. |
| `tweak.BraveAI` | Disable Brave AI chat | Disables optional features, including local AI where supported. Confirm policy acceptance in the app. |
| `tweak.ChromeAI` | Disable Chrome AI features | Disables optional features, including local AI where supported. Confirm policy acceptance in the app. |
| `tweak.FirefoxAI` | Disable Firefox AI features | Disables optional features, including local AI where supported. Confirm policy acceptance in the app. |
| `tweak.EdgeAI` | Disable Edge AI and Copilot | Disables optional features, including local AI where supported. Confirm policy acceptance in the app. |
| `tweak.WindowsAI` | Disable Windows Copilot and Click to Do | Disables optional AI interfaces where supported. |
| `tweak.Recall` | Disable Recall snapshots and enablement | May delete Recall history; snapshots cannot be restored by a settings backup. Restart may be required. |
| `tweak.PaintAI` | Disable Paint AI tools | Disables optional features, including local AI where supported. Confirm policy acceptance in the app. |
| `tweak.NotepadAI` | Disable Notepad AI tools | Disables optional features, including local AI where supported. Confirm policy acceptance in the app. |
| `tweak.CloudClipboard` | Disable cross-device clipboard | Clipboard sync between devices stops; local copy/paste remains. |
| `tweak.ChromeSpellcheck` | Disable Chrome online spellcheck | Cloud spellchecking stops; local spellchecking remains. |
| `tweak.EdgeProofing` | Disable Microsoft Editor online proofing | Online spelling/grammar assistance stops in supported profiles. |
| `tweak.WindowsSearch` | Disable Windows web and cloud search | Local search remains. Web/cloud results are disabled; edition restrictions apply. |
| `tweak.SearchSuggestions` | Disable browser online suggestions | Typed text is not sent for suggestions. Firefox version/region restrictions apply. |
| `tweak.EdgeBackground` | Disable Edge background mode and Startup Boost | Background web apps stop with Edge; launch may be slower. |
| `tweak.OfficeCloud` | Disable connected Office experiences | Cloud analysis, translation, downloaded content and some add-ins may stop working. |

## Точные операции

### service.SysMain

- Service `SysMain`: остановить и отключить автозапуск.

### service.dmwappushservice

- Service `dmwappushservice`: остановить и отключить автозапуск.

### service.WdiServiceHost

- Service `WdiServiceHost`: остановить и отключить автозапуск.

### service.WdiSystemHost

- Service `WdiSystemHost`: остановить и отключить автозапуск.

### service.DPS

- Service `DPS`: остановить и отключить автозапуск.

### service.RemoteRegistry

- Service `RemoteRegistry`: остановить и отключить автозапуск.

### service.Fax

- Service `Fax`: остановить и отключить автозапуск.

### service.SCPolicySvc

- Service `SCPolicySvc`: остановить и отключить автозапуск.

### service.ScDeviceEnum

- Service `ScDeviceEnum`: остановить и отключить автозапуск.

### service.SCardSvr

- Service `SCardSvr`: остановить и отключить автозапуск.

### service.TabletInputService

- Service `TabletInputService`: остановить и отключить автозапуск.

### service.MapsBroker

- Service `MapsBroker`: остановить и отключить автозапуск.

### service.lfsvc

- Service `lfsvc`: остановить и отключить автозапуск.

### service.RetailDemo

- Service `RetailDemo`: остановить и отключить автозапуск.

### service.wisvc

- Service `wisvc`: остановить и отключить автозапуск.

### service.XblAuthManager

- Service `XblAuthManager`: остановить и отключить автозапуск.

### service.XblGameSave

- Service `XblGameSave`: остановить и отключить автозапуск.

### service.XboxNetApiSvc

- Service `XboxNetApiSvc`: остановить и отключить автозапуск.

### service.DmEnrollmentSvc

- Service `DmEnrollmentSvc`: остановить и отключить автозапуск.

### tweak.StartupApps

- Task `\Microsoft\Windows\Application Experience\StartupAppTask`: отключить.

### tweak.ActivityHistory

- `HKLM\SOFTWARE\Policies\Microsoft\Windows\System\PublishUserActivities` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Windows\System\UploadUserActivities` = `0` (DWord).

### tweak.BraveAI

- `HKLM\SOFTWARE\Policies\BraveSoftware\Brave\BraveAIChatEnabled` = `0` (DWord).

### tweak.ChromeAI

- `HKLM\SOFTWARE\Policies\Google\Chrome\GenAILocalFoundationalModelSettings` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\GeminiSettings` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\GeminiActOnWebSettings` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\AIModeSettings` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\ThirdPartyAiChatSettings` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\ChromeSuggestionsSettings` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\HelpMeWriteSettings` = `2` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\CreateThemesSettings` = `2` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\TabOrganizerSettings` = `2` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\HistorySearchSettings` = `2` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\DevToolsGenAiSettings` = `2` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\TabCompareSettings` = `2` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\AutofillPredictionSettings` = `2` (DWord).
- `HKLM\SOFTWARE\Policies\Google\Chrome\TryOnYouSettings` = `2` (DWord).

### tweak.FirefoxAI

- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\GenerativeAI\Enabled` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\GenerativeAI\Chatbot` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\GenerativeAI\SmartWindow` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\GenerativeAI\LinkPreviews` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\GenerativeAI\TabGroups` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\GenerativeAI\Locked` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\Default\Value` = `blocked` (String).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\Default\Locked` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\Translations\Value` = `blocked` (String).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\Translations\Locked` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\PDFAltText\Value` = `blocked` (String).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\PDFAltText\Locked` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\SmartTabGroups\Value` = `blocked` (String).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\SmartTabGroups\Locked` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\LinkPreviewKeyPoints\Value` = `blocked` (String).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\LinkPreviewKeyPoints\Locked` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\SidebarChatbot\Value` = `blocked` (String).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\SidebarChatbot\Locked` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\SmartWindow\Value` = `blocked` (String).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\SmartWindow\Locked` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\SpeechRecognition\Value` = `blocked` (String).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\AIControls\SpeechRecognition\Locked` = `1` (DWord).

### tweak.EdgeAI

- `HKLM\SOFTWARE\Policies\Microsoft\Edge\HubsSidebarEnabled` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Edge\Microsoft365CopilotChatIconEnabled` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Edge\CopilotPageContext` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Edge\EdgeEntraCopilotPageContext` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Edge\CopilotNewTabPageEnabled` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Edge\AllowBrowsingWithCopilot` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Edge\AIGenThemesEnabled` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Edge\GenAILocalFoundationalModelSettings` = `1` (DWord).

### tweak.WindowsAI

- `HKCU\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot\TurnOffWindowsCopilot` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI\DisableClickToDo` = `1` (DWord).

### tweak.Recall

- `HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI\DisableAIDataAnalysis` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI\AllowRecallEnablement` = `0` (DWord).

### tweak.PaintAI

- `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint\DisableCocreator` = `1` (DWord).
- `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint\DisableGenerativeFill` = `1` (DWord).
- `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint\DisableImageCreator` = `1` (DWord).

### tweak.NotepadAI

- `HKLM\SOFTWARE\Policies\WindowsNotepad\DisableAIFeatures` = `1` (DWord).

### tweak.CloudClipboard

- `HKLM\SOFTWARE\Policies\Microsoft\Windows\System\AllowCrossDeviceClipboard` = `0` (DWord).

### tweak.ChromeSpellcheck

- `HKLM\SOFTWARE\Policies\Google\Chrome\SpellCheckServiceEnabled` = `0` (DWord).

### tweak.EdgeProofing

- `HKLM\SOFTWARE\Policies\Microsoft\Edge\MicrosoftEditorProofingEnabled` = `0` (DWord).

### tweak.WindowsSearch

- `HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search\AllowCloudSearch` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search\DisableWebSearch` = `1` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search\ConnectedSearchUseWeb` = `0` (DWord).
- `HKCU\Software\Policies\Microsoft\Windows\Explorer\DisableSearchBoxSuggestions` = `1` (DWord).

### tweak.SearchSuggestions

- `HKLM\SOFTWARE\Policies\Google\Chrome\SearchSuggestEnabled` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Edge\SearchSuggestEnabled` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\BraveSoftware\Brave\SearchSuggestEnabled` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\SearchSuggestEnabled` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\FirefoxSuggest\WebSuggestions` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\FirefoxSuggest\SponsoredSuggestions` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\FirefoxSuggest\OnlineEnabled` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\FirefoxSuggest\ImproveSuggest` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Mozilla\Firefox\FirefoxSuggest\Locked` = `1` (DWord).

### tweak.EdgeBackground

- `HKLM\SOFTWARE\Policies\Microsoft\Edge\BackgroundModeEnabled` = `0` (DWord).
- `HKLM\SOFTWARE\Policies\Microsoft\Edge\StartupBoostEnabled` = `0` (DWord).

### tweak.OfficeCloud

- `HKCU\Software\Policies\Microsoft\office\16.0\common\privacy\UserContentDisabled` = `2` (DWord).
- `HKCU\Software\Policies\Microsoft\office\16.0\common\privacy\DownloadContentDisabled` = `2` (DWord).
- `HKCU\Software\Policies\Microsoft\office\16.0\common\privacy\ControllerConnectedServicesEnabled` = `2` (DWord).
- `HKCU\Software\Policies\Microsoft\office\16.0\common\privacy\DisconnectedState` = `2` (DWord).

## Совместимость и откат

Для политик используются проверки версии/редакции и наличия приложения. `Unsupported` и `NotInstalled` пропускаются. `Unknown` означает, что приём политики не подтверждён: локальное значение не доказывает её применение. Политики браузера проверяются на его странице policies. Пакеты, процессы и модели AI принудительно не удаляются, если операция задаёт только политику.

Recall и некоторые политики могут удалять локальную историю или загруженную модель. Возврат значения реестра не восстанавливает эти данные. У служб нет обещания прироста производительности: например, отключение SysMain может замедлить запуск приложений. DPS/WDI отвечают за устранение неполадок, а MDM за управление устройством. Это опции выбора функций.

Старые бэкапы STOPtelemetry восстанавливаются через STOPtelemetry в группе Legacy. Они не импортируются автоматически в BloatBEGONE. Само перемещение кода ничего не меняет в Windows.

## Источники

- [Microsoft: назначение служб Windows](https://learn.microsoft.com/en-us/windows/iot/iot-enterprise/optimize/services).
- [Microsoft: Recall](https://learn.microsoft.com/en-us/windows/client-management/manage-recall), [WindowsAI policies](https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-windowsai).
- [Chrome policies](https://chromeenterprise.google/policies/), [Edge policies](https://learn.microsoft.com/en-us/deployedge/microsoft-edge-policies), [Firefox policies](https://mozilla.github.io/policy-templates/), [Brave policies](https://support.brave.com/hc/en-us/articles/360039248271-Group-Policy).
- [Исходные ссылки по отдельным AI/Office/Search-политикам](https://github.com/glassprincess/STOPtelemetry/blob/9e49f0db8f15f67b2c3cdb060f90a78bd086f80b/SOURCES.md).
