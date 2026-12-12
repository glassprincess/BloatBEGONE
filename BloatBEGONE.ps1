#Requires -Version 5.1
<#
.SYNOPSIS
Removes optional Windows apps and configures selected optional system features.
.DESCRIPTION
Settings and app inventory are saved before changes. Snapshots do not contain
app packages or user data. Restore reports apps that need reinstalling.
#>
[CmdletBinding(SupportsShouldProcess=$true,ConfirmImpact='Medium')]
param(
    [ValidateSet('Menu','Apply','Audit','Backup','Restore')][string]$Mode='Menu',
    [string]$AdvancedOptions='',
    [switch]$NoAnimation,
    [string]$StatePath=(Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'BloatBEGONE\state.json'),
    [Parameter(DontShow=$true)][switch]$Elevated,
    [Parameter(DontShow=$true)][string]$ExpectedSid=''
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'

function Get-BBBaseCatalog {
    $rows=@'
Normal|Microsoft.BingNews|News
Normal|Microsoft.BingFinance|Finance (legacy)
Normal|Microsoft.BingSports|Sports (legacy)
Normal|Microsoft.BingTravel|Travel (legacy)
Normal|Microsoft.BingFoodAndDrink|Food and Drink (legacy)
Normal|Microsoft.BingHealthAndFitness|Health and Fitness (legacy)
Normal|Microsoft.Getstarted|Windows Tips
Normal|Microsoft.WindowsFeedbackHub|Feedback Hub
Normal|Microsoft.MicrosoftOfficeHub|Microsoft 365 app hub (not desktop Office)
Normal|Microsoft.MicrosoftSolitaireCollection|Solitaire Collection
Advanced|Clipchamp.Clipchamp|Clipchamp video editor
Advanced|Microsoft.BingWeather|Weather
Advanced|Microsoft.OutlookForWindows|New Outlook (local mail/cache may be lost)
Advanced|MicrosoftTeams|Teams personal (legacy)
Advanced|MSTeams|Teams (including work/school)
Advanced|Microsoft.Todos|Microsoft To Do
Advanced|Microsoft.People|People and contacts
Advanced|Microsoft.SkypeApp|Skype (legacy)
Advanced|Microsoft.3DBuilder|3D Builder
Advanced|Microsoft.Microsoft3DViewer|3D Viewer
Advanced|Microsoft.Print3D|Print 3D
Advanced|Microsoft.MixedReality.Portal|Mixed Reality Portal (VR support UI)
Advanced|Microsoft.PowerAutomateDesktop|Power Automate Desktop (automation flows)
Advanced|Microsoft.Windows.DevHome|Dev Home
Advanced|Microsoft.WindowsMaps|Maps (offline maps UI)
Advanced|Microsoft.YourPhone|Phone Link (phone integration)
Advanced|Microsoft.XboxApp|Xbox Console Companion (legacy)
Advanced|Microsoft.GamingApp|Xbox app (Game Pass library UI)
Advanced|Microsoft.XboxGamingOverlay|Xbox Game Bar (Win+G and capture)
Advanced|Microsoft.ZuneVideo|Movies and TV
Advanced|Microsoft.Copilot|Copilot standalone app
Advanced|Microsoft.549981C3F5F10|Cortana (legacy)
'@
    foreach($line in $rows.Split("`n")){
        $parts=$line.Trim().Split('|')
        [pscustomobject]@{Id=$parts[1];Kind='Appx';Name=$parts[1];Label=$parts[2];Group=$parts[0];Path=''}
    }
    $cdm='HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    foreach($name in @('SilentInstalledAppsEnabled','SystemPaneSuggestionsEnabled','SubscribedContent-338388Enabled')){
        [pscustomobject]@{Id='preference.'+$name;Kind='Registry';Name=$name;Label=$name;Group='Normal';Path=$cdm}
    }
    [pscustomobject]@{Id='preference.ShowSyncProviderNotifications';Kind='Registry';Name='ShowSyncProviderNotifications';Label='Explorer provider suggestions';Group='Normal';Path='HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'}
}

function Get-BBMigratedCatalog {
    $json=@'
[
  {"Id": "service.SysMain", "Kind": "Service", "Name": "SysMain", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.SysMain", "FeatureTitle": "Disable SysMain preloading", "Consequence": "Changes app preloading/cache behavior; no guaranteed speedup.", "Label": "SysMain"},
  {"Id": "service.dmwappushservice", "Kind": "Service", "Name": "dmwappushservice", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.dmwappushservice", "FeatureTitle": "Disable MDM push routing", "Consequence": "May break device management and management messages.", "Label": "dmwappushservice"},
  {"Id": "service.WdiServiceHost", "Kind": "Service", "Name": "WdiServiceHost", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.WdiServiceHost", "FeatureTitle": "Disable Diagnostic Service Host", "Consequence": "Disables supported local troubleshooting tasks.", "Label": "WdiServiceHost"},
  {"Id": "service.WdiSystemHost", "Kind": "Service", "Name": "WdiSystemHost", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.WdiSystemHost", "FeatureTitle": "Disable Diagnostic System Host", "Consequence": "Disables supported local system diagnostics.", "Label": "WdiSystemHost"},
  {"Id": "service.DPS", "Kind": "Service", "Name": "DPS", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.DPS", "FeatureTitle": "Disable Diagnostic Policy Service", "Consequence": "Disables Windows problem detection and troubleshooting.", "Label": "DPS"},
  {"Id": "service.RemoteRegistry", "Kind": "Service", "Name": "RemoteRegistry", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.RemoteRegistry", "FeatureTitle": "Disable Remote Registry", "Consequence": "Remote administration tools may stop working.", "Label": "RemoteRegistry"},
  {"Id": "service.Fax", "Kind": "Service", "Name": "Fax", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.Fax", "FeatureTitle": "Disable Fax", "Consequence": "Fax sending and receiving becomes unavailable.", "Label": "Fax"},
  {"Id": "service.SCPolicySvc", "Kind": "Service", "Name": "SCPolicySvc", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.SCPolicySvc", "FeatureTitle": "Disable Smart Card Removal Policy", "Consequence": "Changes security behavior when a smart card is removed.", "Label": "SCPolicySvc"},
  {"Id": "service.ScDeviceEnum", "Kind": "Service", "Name": "ScDeviceEnum", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.ScDeviceEnum", "FeatureTitle": "Disable Smart Card Device Enumeration", "Consequence": "Smart-card device discovery may stop working.", "Label": "ScDeviceEnum"},
  {"Id": "service.SCardSvr", "Kind": "Service", "Name": "SCardSvr", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.SCardSvr", "FeatureTitle": "Disable Smart Card", "Consequence": "Smart-card login, certificates and signing may stop working.", "Label": "SCardSvr"},
  {"Id": "service.TabletInputService", "Kind": "Service", "Name": "TabletInputService", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.TabletInputService", "FeatureTitle": "Disable Legacy touch keyboard and handwriting", "Consequence": "Touch keyboard and handwriting may stop working.", "Label": "TabletInputService"},
  {"Id": "service.MapsBroker", "Kind": "Service", "Name": "MapsBroker", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.MapsBroker", "FeatureTitle": "Disable Downloaded Maps Manager", "Consequence": "Offline map management may stop working.", "Label": "MapsBroker"},
  {"Id": "service.lfsvc", "Kind": "Service", "Name": "lfsvc", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.lfsvc", "FeatureTitle": "Disable Geolocation", "Consequence": "Location-dependent apps may stop working correctly.", "Label": "lfsvc"},
  {"Id": "service.RetailDemo", "Kind": "Service", "Name": "RetailDemo", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.RetailDemo", "FeatureTitle": "Disable Retail Demo", "Consequence": "Disables retail demonstration mode.", "Label": "RetailDemo"},
  {"Id": "service.wisvc", "Kind": "Service", "Name": "wisvc", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.wisvc", "FeatureTitle": "Disable Windows Insider", "Consequence": "Insider enrollment and preview management may stop working.", "Label": "wisvc"},
  {"Id": "service.XblAuthManager", "Kind": "Service", "Name": "XblAuthManager", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.XblAuthManager", "FeatureTitle": "Disable Xbox Live authentication", "Consequence": "Xbox sign-in and dependent games may fail.", "Label": "XblAuthManager"},
  {"Id": "service.XblGameSave", "Kind": "Service", "Name": "XblGameSave", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.XblGameSave", "FeatureTitle": "Disable Xbox Live cloud saves", "Consequence": "Game-save synchronization may fail.", "Label": "XblGameSave"},
  {"Id": "service.XboxNetApiSvc", "Kind": "Service", "Name": "XboxNetApiSvc", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.XboxNetApiSvc", "FeatureTitle": "Disable Xbox Live networking", "Consequence": "Xbox multiplayer and network features may fail.", "Label": "XboxNetApiSvc"},
  {"Id": "service.DmEnrollmentSvc", "Kind": "Service", "Name": "DmEnrollmentSvc", "Path": "", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "service.DmEnrollmentSvc", "FeatureTitle": "Disable MDM enrollment", "Consequence": "May prevent work/school device enrollment.", "Label": "DmEnrollmentSvc"},
  {"Id": "task.Application Experience\\StartupAppTask", "Kind": "Task", "Name": "StartupAppTask", "Path": "\\Microsoft\\Windows\\Application Experience\\StartupAppTask", "Value": null, "Remove": false, "Group": "Advanced", "Feature": "tweak.StartupApps", "FeatureTitle": "Disable startup-app compatibility task", "Consequence": "Disables StartupAppTask compatibility/startup processing.", "Label": "StartupAppTask"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\System\\PublishUserActivities", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\System", "Name": "PublishUserActivities", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.ActivityHistory", "FeatureTitle": "Disable activity history publishing and sync", "Consequence": "Activity history and cross-device continuation may stop working.", "Label": "PublishUserActivities"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\System\\UploadUserActivities", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\System", "Name": "UploadUserActivities", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.ActivityHistory", "FeatureTitle": "Disable activity history publishing and sync", "Consequence": "Activity history and cross-device continuation may stop working.", "Label": "UploadUserActivities"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\BraveSoftware\\Brave\\BraveAIChatEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\BraveSoftware\\Brave", "Name": "BraveAIChatEnabled", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.BraveAI", "FeatureTitle": "Disable Brave AI chat", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "BraveAIChatEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\GenAILocalFoundationalModelSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "GenAILocalFoundationalModelSettings", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "GenAILocalFoundationalModelSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\GeminiSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "GeminiSettings", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "GeminiSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\GeminiActOnWebSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "GeminiActOnWebSettings", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "GeminiActOnWebSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\AIModeSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "AIModeSettings", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "AIModeSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\ThirdPartyAiChatSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "ThirdPartyAiChatSettings", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "ThirdPartyAiChatSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\ChromeSuggestionsSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "ChromeSuggestionsSettings", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "ChromeSuggestionsSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\HelpMeWriteSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "HelpMeWriteSettings", "Value": 2, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "HelpMeWriteSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\CreateThemesSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "CreateThemesSettings", "Value": 2, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "CreateThemesSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\TabOrganizerSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "TabOrganizerSettings", "Value": 2, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "TabOrganizerSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\HistorySearchSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "HistorySearchSettings", "Value": 2, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "HistorySearchSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\DevToolsGenAiSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "DevToolsGenAiSettings", "Value": 2, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "DevToolsGenAiSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\TabCompareSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "TabCompareSettings", "Value": 2, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "TabCompareSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\AutofillPredictionSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "AutofillPredictionSettings", "Value": 2, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "AutofillPredictionSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\TryOnYouSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "TryOnYouSettings", "Value": 2, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeAI", "FeatureTitle": "Disable Chrome AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "TryOnYouSettings"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\GenerativeAI\\Enabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\GenerativeAI", "Name": "Enabled", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Enabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\GenerativeAI\\Chatbot", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\GenerativeAI", "Name": "Chatbot", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Chatbot"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\GenerativeAI\\SmartWindow", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\GenerativeAI", "Name": "SmartWindow", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "SmartWindow"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\GenerativeAI\\LinkPreviews", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\GenerativeAI", "Name": "LinkPreviews", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "LinkPreviews"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\GenerativeAI\\TabGroups", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\GenerativeAI", "Name": "TabGroups", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "TabGroups"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\GenerativeAI\\Locked", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\GenerativeAI", "Name": "Locked", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Locked"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge\\HubsSidebarEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge", "Name": "HubsSidebarEnabled", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.EdgeAI", "FeatureTitle": "Disable Edge AI and Copilot", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "HubsSidebarEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge\\Microsoft365CopilotChatIconEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge", "Name": "Microsoft365CopilotChatIconEnabled", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.EdgeAI", "FeatureTitle": "Disable Edge AI and Copilot", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Microsoft365CopilotChatIconEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge\\CopilotPageContext", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge", "Name": "CopilotPageContext", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.EdgeAI", "FeatureTitle": "Disable Edge AI and Copilot", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "CopilotPageContext"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge\\EdgeEntraCopilotPageContext", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge", "Name": "EdgeEntraCopilotPageContext", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.EdgeAI", "FeatureTitle": "Disable Edge AI and Copilot", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "EdgeEntraCopilotPageContext"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge\\CopilotNewTabPageEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge", "Name": "CopilotNewTabPageEnabled", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.EdgeAI", "FeatureTitle": "Disable Edge AI and Copilot", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "CopilotNewTabPageEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge\\AllowBrowsingWithCopilot", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge", "Name": "AllowBrowsingWithCopilot", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.EdgeAI", "FeatureTitle": "Disable Edge AI and Copilot", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "AllowBrowsingWithCopilot"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge\\AIGenThemesEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge", "Name": "AIGenThemesEnabled", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.EdgeAI", "FeatureTitle": "Disable Edge AI and Copilot", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "AIGenThemesEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge\\GenAILocalFoundationalModelSettings", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge", "Name": "GenAILocalFoundationalModelSettings", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.EdgeAI", "FeatureTitle": "Disable Edge AI and Copilot", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "GenAILocalFoundationalModelSettings"},
  {"Id": "registry.HKCU\\SOFTWARE\\Policies\\Microsoft\\Windows\\WindowsCopilot\\TurnOffWindowsCopilot", "Kind": "Registry", "Path": "HKCU\\SOFTWARE\\Policies\\Microsoft\\Windows\\WindowsCopilot", "Name": "TurnOffWindowsCopilot", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.WindowsAI", "FeatureTitle": "Disable Windows Copilot and Click to Do", "Consequence": "Disables optional AI interfaces where supported.", "Label": "TurnOffWindowsCopilot"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\WindowsAI\\DisableAIDataAnalysis", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\WindowsAI", "Name": "DisableAIDataAnalysis", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.Recall", "FeatureTitle": "Disable Recall snapshots and enablement", "Consequence": "May delete Recall history; snapshots cannot be restored by a settings backup. Restart may be required.", "Label": "DisableAIDataAnalysis"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\WindowsAI\\DisableClickToDo", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\WindowsAI", "Name": "DisableClickToDo", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.WindowsAI", "FeatureTitle": "Disable Windows Copilot and Click to Do", "Consequence": "Disables optional AI interfaces where supported.", "Label": "DisableClickToDo"},
  {"Id": "registry.HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Policies\\Paint\\DisableCocreator", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Policies\\Paint", "Name": "DisableCocreator", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.PaintAI", "FeatureTitle": "Disable Paint AI tools", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "DisableCocreator"},
  {"Id": "registry.HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Policies\\Paint\\DisableGenerativeFill", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Policies\\Paint", "Name": "DisableGenerativeFill", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.PaintAI", "FeatureTitle": "Disable Paint AI tools", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "DisableGenerativeFill"},
  {"Id": "registry.HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Policies\\Paint\\DisableImageCreator", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Policies\\Paint", "Name": "DisableImageCreator", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.PaintAI", "FeatureTitle": "Disable Paint AI tools", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "DisableImageCreator"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\WindowsNotepad\\DisableAIFeatures", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\WindowsNotepad", "Name": "DisableAIFeatures", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.NotepadAI", "FeatureTitle": "Disable Notepad AI tools", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "DisableAIFeatures"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\System\\AllowCrossDeviceClipboard", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\System", "Name": "AllowCrossDeviceClipboard", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.CloudClipboard", "FeatureTitle": "Disable cross-device clipboard", "Consequence": "Clipboard sync between devices stops; local copy/paste remains.", "Label": "AllowCrossDeviceClipboard"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\SpellCheckServiceEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "SpellCheckServiceEnabled", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.ChromeSpellcheck", "FeatureTitle": "Disable Chrome online spellcheck", "Consequence": "Cloud spellchecking stops; local spellchecking remains.", "Label": "SpellCheckServiceEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge\\MicrosoftEditorProofingEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge", "Name": "MicrosoftEditorProofingEnabled", "Value": 0, "Remove": false, "Group": "Advanced", "Feature": "tweak.EdgeProofing", "FeatureTitle": "Disable Microsoft Editor online proofing", "Consequence": "Online spelling/grammar assistance stops in supported profiles.", "Label": "MicrosoftEditorProofingEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\Default\\Value", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\Default", "Name": "Value", "Type": "String", "Value": "blocked", "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Value"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\Default\\Locked", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\Default", "Name": "Locked", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Locked"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\Translations\\Value", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\Translations", "Name": "Value", "Type": "String", "Value": "blocked", "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Value"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\Translations\\Locked", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\Translations", "Name": "Locked", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Locked"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\PDFAltText\\Value", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\PDFAltText", "Name": "Value", "Type": "String", "Value": "blocked", "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Value"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\PDFAltText\\Locked", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\PDFAltText", "Name": "Locked", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Locked"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SmartTabGroups\\Value", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SmartTabGroups", "Name": "Value", "Type": "String", "Value": "blocked", "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Value"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SmartTabGroups\\Locked", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SmartTabGroups", "Name": "Locked", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Locked"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\LinkPreviewKeyPoints\\Value", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\LinkPreviewKeyPoints", "Name": "Value", "Type": "String", "Value": "blocked", "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Value"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\LinkPreviewKeyPoints\\Locked", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\LinkPreviewKeyPoints", "Name": "Locked", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Locked"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SidebarChatbot\\Value", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SidebarChatbot", "Name": "Value", "Type": "String", "Value": "blocked", "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Value"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SidebarChatbot\\Locked", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SidebarChatbot", "Name": "Locked", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Locked"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SmartWindow\\Value", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SmartWindow", "Name": "Value", "Type": "String", "Value": "blocked", "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Value"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SmartWindow\\Locked", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SmartWindow", "Name": "Locked", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Locked"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SpeechRecognition\\Value", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SpeechRecognition", "Name": "Value", "Type": "String", "Value": "blocked", "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Value"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SpeechRecognition\\Locked", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\AIControls\\SpeechRecognition", "Name": "Locked", "Value": 1, "Remove": false, "Group": "Advanced", "Feature": "tweak.FirefoxAI", "FeatureTitle": "Disable Firefox AI features", "Consequence": "Disables optional features, including local AI where supported. Confirm policy acceptance in the app.", "Label": "Locked"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\Windows Search\\AllowCloudSearch", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\Windows Search", "Name": "AllowCloudSearch", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.WindowsSearch", "FeatureTitle": "Disable Windows web and cloud search", "Consequence": "Local search remains. Web/cloud results are disabled; edition restrictions apply.", "Label": "AllowCloudSearch"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\Windows Search\\DisableWebSearch", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\Windows Search", "Name": "DisableWebSearch", "Value": 1, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.WindowsSearch", "FeatureTitle": "Disable Windows web and cloud search", "Consequence": "Local search remains. Web/cloud results are disabled; edition restrictions apply.", "Label": "DisableWebSearch"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\Windows Search\\ConnectedSearchUseWeb", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\Windows Search", "Name": "ConnectedSearchUseWeb", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.WindowsSearch", "FeatureTitle": "Disable Windows web and cloud search", "Consequence": "Local search remains. Web/cloud results are disabled; edition restrictions apply.", "Label": "ConnectedSearchUseWeb"},
  {"Id": "registry.HKCU\\Software\\Policies\\Microsoft\\Windows\\Explorer\\DisableSearchBoxSuggestions", "Kind": "Registry", "Path": "HKCU\\Software\\Policies\\Microsoft\\Windows\\Explorer", "Name": "DisableSearchBoxSuggestions", "Value": 1, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.WindowsSearch", "FeatureTitle": "Disable Windows web and cloud search", "Consequence": "Local search remains. Web/cloud results are disabled; edition restrictions apply.", "Label": "DisableSearchBoxSuggestions"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Google\\Chrome\\SearchSuggestEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Google\\Chrome", "Name": "SearchSuggestEnabled", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.SearchSuggestions", "FeatureTitle": "Disable browser online suggestions", "Consequence": "Typed text is not sent for suggestions. Firefox version/region restrictions apply.", "Label": "SearchSuggestEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge\\SearchSuggestEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge", "Name": "SearchSuggestEnabled", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.SearchSuggestions", "FeatureTitle": "Disable browser online suggestions", "Consequence": "Typed text is not sent for suggestions. Firefox version/region restrictions apply.", "Label": "SearchSuggestEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\BraveSoftware\\Brave\\SearchSuggestEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\BraveSoftware\\Brave", "Name": "SearchSuggestEnabled", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.SearchSuggestions", "FeatureTitle": "Disable browser online suggestions", "Consequence": "Typed text is not sent for suggestions. Firefox version/region restrictions apply.", "Label": "SearchSuggestEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\SearchSuggestEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox", "Name": "SearchSuggestEnabled", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.SearchSuggestions", "FeatureTitle": "Disable browser online suggestions", "Consequence": "Typed text is not sent for suggestions. Firefox version/region restrictions apply.", "Label": "SearchSuggestEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\FirefoxSuggest\\WebSuggestions", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\FirefoxSuggest", "Name": "WebSuggestions", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.SearchSuggestions", "FeatureTitle": "Disable browser online suggestions", "Consequence": "Typed text is not sent for suggestions. Firefox version/region restrictions apply.", "Label": "WebSuggestions"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\FirefoxSuggest\\SponsoredSuggestions", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\FirefoxSuggest", "Name": "SponsoredSuggestions", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.SearchSuggestions", "FeatureTitle": "Disable browser online suggestions", "Consequence": "Typed text is not sent for suggestions. Firefox version/region restrictions apply.", "Label": "SponsoredSuggestions"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\FirefoxSuggest\\OnlineEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\FirefoxSuggest", "Name": "OnlineEnabled", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.SearchSuggestions", "FeatureTitle": "Disable browser online suggestions", "Consequence": "Typed text is not sent for suggestions. Firefox version/region restrictions apply.", "Label": "OnlineEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\FirefoxSuggest\\ImproveSuggest", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\FirefoxSuggest", "Name": "ImproveSuggest", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.SearchSuggestions", "FeatureTitle": "Disable browser online suggestions", "Consequence": "Typed text is not sent for suggestions. Firefox version/region restrictions apply.", "Label": "ImproveSuggest"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\FirefoxSuggest\\Locked", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Mozilla\\Firefox\\FirefoxSuggest", "Name": "Locked", "Value": 1, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.SearchSuggestions", "FeatureTitle": "Disable browser online suggestions", "Consequence": "Typed text is not sent for suggestions. Firefox version/region restrictions apply.", "Label": "Locked"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge\\BackgroundModeEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge", "Name": "BackgroundModeEnabled", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.EdgeBackground", "FeatureTitle": "Disable Edge background mode and Startup Boost", "Consequence": "Background web apps stop with Edge; launch may be slower.", "Label": "BackgroundModeEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge\\StartupBoostEnabled", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Edge", "Name": "StartupBoostEnabled", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.EdgeBackground", "FeatureTitle": "Disable Edge background mode and Startup Boost", "Consequence": "Background web apps stop with Edge; launch may be slower.", "Label": "StartupBoostEnabled"},
  {"Id": "registry.HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\WindowsAI\\AllowRecallEnablement", "Kind": "Registry", "Path": "HKLM\\SOFTWARE\\Policies\\Microsoft\\Windows\\WindowsAI", "Name": "AllowRecallEnablement", "Value": 0, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.Recall", "FeatureTitle": "Disable Recall snapshots and enablement", "Consequence": "May delete Recall history; snapshots cannot be restored by a settings backup. Restart may be required.", "Label": "AllowRecallEnablement"},
  {"Id": "registry.HKCU\\Software\\Policies\\Microsoft\\office\\16.0\\common\\privacy\\UserContentDisabled", "Kind": "Registry", "Path": "HKCU\\Software\\Policies\\Microsoft\\office\\16.0\\common\\privacy", "Name": "UserContentDisabled", "Value": 2, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.OfficeCloud", "FeatureTitle": "Disable connected Office experiences", "Consequence": "Cloud analysis, translation, downloaded content and some add-ins may stop working.", "Label": "UserContentDisabled"},
  {"Id": "registry.HKCU\\Software\\Policies\\Microsoft\\office\\16.0\\common\\privacy\\DownloadContentDisabled", "Kind": "Registry", "Path": "HKCU\\Software\\Policies\\Microsoft\\office\\16.0\\common\\privacy", "Name": "DownloadContentDisabled", "Value": 2, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.OfficeCloud", "FeatureTitle": "Disable connected Office experiences", "Consequence": "Cloud analysis, translation, downloaded content and some add-ins may stop working.", "Label": "DownloadContentDisabled"},
  {"Id": "registry.HKCU\\Software\\Policies\\Microsoft\\office\\16.0\\common\\privacy\\ControllerConnectedServicesEnabled", "Kind": "Registry", "Path": "HKCU\\Software\\Policies\\Microsoft\\office\\16.0\\common\\privacy", "Name": "ControllerConnectedServicesEnabled", "Value": 2, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.OfficeCloud", "FeatureTitle": "Disable connected Office experiences", "Consequence": "Cloud analysis, translation, downloaded content and some add-ins may stop working.", "Label": "ControllerConnectedServicesEnabled"},
  {"Id": "registry.HKCU\\Software\\Policies\\Microsoft\\office\\16.0\\common\\privacy\\DisconnectedState", "Kind": "Registry", "Path": "HKCU\\Software\\Policies\\Microsoft\\office\\16.0\\common\\privacy", "Name": "DisconnectedState", "Value": 2, "Type": "DWord", "Remove": false, "Group": "Advanced", "Feature": "tweak.OfficeCloud", "FeatureTitle": "Disable connected Office experiences", "Consequence": "Cloud analysis, translation, downloaded content and some add-ins may stop working.", "Label": "DisconnectedState"}
]
'@
    $operations=ConvertFrom-Json -InputObject $json
    foreach($operation in $operations){$operation}
}

function Get-BBCatalog {
    foreach($op in @(Get-BBBaseCatalog)){
        $op|Add-Member NoteProperty Feature $op.Id
        $op|Add-Member NoteProperty FeatureTitle $op.Label
        $op|Add-Member NoteProperty Consequence 'App removal can delete local app data; snapshots do not contain app files.'
        $op
    }
    [pscustomobject]@{Id='app.OneDrive';Kind='OneDrive';Name='Microsoft.OneDrive';Label='Microsoft OneDrive sync client';Group='Advanced';Path='';Feature='app.OneDrive';FeatureTitle='Uninstall Microsoft OneDrive';Consequence='Stops OneDrive/SharePoint sync. Machine installations affect all accounts. Download needed online-only files first; snapshots contain no cloud files. Existing file folders are preserved.'}
    Get-BBMigratedCatalog
}
function Get-BBAdvancedFeatures {
    Get-BBCatalog|Where-Object Group -eq Advanced|Group-Object Feature|ForEach-Object {
        $first=$_.Group[0]
        [pscustomobject]@{Id=$_.Name;Title=$first.FeatureTitle;Consequence=$first.Consequence;Kind=$first.Kind;Name=$first.Name}
    }
}

function Get-BBSelection {
    param([string]$AdvancedOptions='')
    $catalog=@(Get-BBCatalog)
    $ids=@($AdvancedOptions.Split(',')|ForEach-Object {$_.Trim()}|Where-Object {$_}|Select-Object -Unique)
    foreach($id in $ids){if($id -notin @($catalog|Where-Object Group -eq Advanced|ForEach-Object Feature)){throw "Unknown Advanced feature ID: $id"}}
    $catalog|Where-Object {$_.Group -eq 'Normal' -or $_.Feature -in $ids}
}

function Get-BBDependencyIndex {
    param([object[]]$Packages)
    $index=@{}
    foreach($pkg in $Packages){
        foreach($dependency in @($pkg.Dependencies)){
            if($null -eq $dependency){continue}
            $full=[string]$dependency.PackageFullName
            if(-not $index.ContainsKey($full)){$index[$full]=New-Object 'Collections.Generic.List[string]'}
            if(-not $index[$full].Contains([string]$pkg.Name)){$index[$full].Add([string]$pkg.Name)}
        }
    }
    return $index
}
function Invoke-BBAppx {
    param([ValidateSet('Query','Remove')][string]$Action='Query',[string]$Name='')
    if($Action -eq 'Remove' -and $Name -notin @(Get-BBCatalog|Where-Object Kind -eq Appx|ForEach-Object Name)){throw 'App is not in the removal catalog.'}
    $payload=@{Action=$Action;Name=$Name;Sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value}|ConvertTo-Json -Compress
    $data=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($payload))
    # Appx is native to Windows PowerShell; PS7 uses the same fixed child adapter.
    $code=@'
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
try {
    function Get-BBDependencyIndex { __INDEX_BODY__ }
    $p=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__DATA__'))|ConvertFrom-Json
    if([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -cne $p.Sid){throw 'Appx account changed.'}
    Import-Module Appx -ErrorAction Stop
    $all=@(Get-AppxPackage -PackageTypeFilter Main,Bundle -ErrorAction Stop)
    $dependents=Get-BBDependencyIndex $all
    if($p.Action -eq 'Remove'){
        $targets=@($all|Where-Object Name -eq $p.Name)
        $bundles=@($targets|Where-Object IsBundle)
        if($bundles.Count){$targets=$bundles}
        foreach($pkg in $targets){
            $required=@(if($dependents.ContainsKey($pkg.PackageFullName)){$dependents[$pkg.PackageFullName]|Where-Object {$_ -ne $pkg.Name}})
            if($pkg.IsFramework -or $pkg.NonRemovable -or $pkg.IsResourcePackage -or $required.Count -gt 0 -or [string]$pkg.SignatureKind -notin @('Store','System')){throw 'Protected app or dependency; removal refused.'}
            Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop
        }
        $result=@()
    } else {
        $result=@(foreach($pkg in $all){
            $required=@(if($dependents.ContainsKey($pkg.PackageFullName)){$dependents[$pkg.PackageFullName]|Where-Object {$_ -ne $pkg.Name}})
            [pscustomobject]@{Name=$pkg.Name;PackageFullName=$pkg.PackageFullName;Version=[string]$pkg.Version;IsFramework=[bool]$pkg.IsFramework;NonRemovable=[bool]$pkg.NonRemovable;IsResourcePackage=[bool]$pkg.IsResourcePackage;SignatureKind=[string]$pkg.SignatureKind;RequiredBy=$required}
        })
    }
    $json=ConvertTo-Json -InputObject $result -Depth 5 -Compress
    [Console]::Out.WriteLine('BBJSON:'+ [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json)))
    exit 0
} catch { [Console]::Error.WriteLine($_.Exception.Message); exit 1 }
'@
    $code=$code.Replace('__INDEX_BODY__',${function:Get-BBDependencyIndex}.ToString())
    $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code.Replace('__DATA__',$data)))
    $exe=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $lines=@(& $exe -NoProfile -ExecutionPolicy Bypass -EncodedCommand $encoded)
    if($LASTEXITCODE -ne 0){throw "Appx $Action failed (exit $LASTEXITCODE). No absent-app assumption was made."}
    $output=@($lines|Where-Object {$_ -is [string] -and $_.StartsWith('BBJSON:')})
    if($output.Count -ne 1){throw 'Invalid Appx adapter response.'}
    $json=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($output[0].Substring(7)))
    @($json|ConvertFrom-Json)
}
function Get-BBPackages { @(Invoke-BBAppx -Action Query) }
function Remove-BBPackage {param([string]$Name);Invoke-BBAppx -Action Remove -Name $Name|Out-Null}

function Test-BBPackageProtected {
    param($Package)
    return $Package.IsFramework -or $Package.NonRemovable -or $Package.IsResourcePackage -or @($Package.RequiredBy).Count -gt 0 -or $Package.SignatureKind -notin @('Store','System') -or $Package.Name -notin @(Get-BBCatalog|Where-Object Kind -eq Appx|ForEach-Object Name)
}
function Get-BBTask {
    param([string]$Path)
    $scheduler = New-Object -ComObject 'Schedule.Service'
    $scheduler.Connect()
    $cut = $Path.LastIndexOf('\')
    try {
        $folder = $scheduler.GetFolder($Path.Substring(0, $cut))
        $folder.GetTask($Path.Substring($cut + 1))
    } catch {
        # COM wrappers preserve the underlying HRESULT in the inner exception.
        $cause = $_.Exception
        while ($null -ne $cause.InnerException) { $cause = $cause.InnerException }
        if ($cause.HResult -in @(-2147024894, -2147024893, -2147216625)) { return $null }
        throw
    }
}

function Read-BBTweakState {
    param($Operation)
    switch ($Operation.Kind) {
        'Registry' { Read-BBRegistry $Operation.Path $Operation.Name }
        'Task' {
            $task = Get-BBTask $Operation.Path
            if ($null -eq $task) { return [pscustomobject]@{ Exists=$false } }
            [pscustomobject]@{ Exists=$true; Enabled=[bool]$task.Enabled }
        }
        'Service' {
            $service = Get-CimInstance -ClassName Win32_Service -Filter "Name='$($Operation.Name)'" -ErrorAction Stop
            if ($null -eq $service) { return [pscustomobject]@{ Exists=$false } }
            if ($service.State -notin @('Running','Stopped')) { throw "Service is in transient/unsupported state: $($service.State). Retry later." }
            $path = 'HKLM\SYSTEM\CurrentControlSet\Services\' + $Operation.Name
            $start = Read-BBRegistry $path 'Start'
            $delayed = Read-BBRegistry $path 'DelayedAutoStart'
            if (-not $start.Exists -or $start.Value -notin @(2,3,4)) { throw 'Unsupported service startup configuration.' }
            [pscustomobject]@{
                Exists=$true; Start=[int]$start.Value; Running=($service.State -eq 'Running')
                DelayedExists=[bool]$delayed.Exists; Delayed=$(if ($delayed.Exists) { [int]$delayed.Value } else { 0 })
            }
        }
        default { throw 'Unknown operation kind.' }
    }
}

function Write-BBTweakState {
    param($Operation, $State)
    switch ($Operation.Kind) {
        'Registry' { Write-BBRegistry $Operation.Path $Operation.Name $State }
        'Task' {
            $task = Get-BBTask $Operation.Path
            if ($null -eq $task) { throw 'Task disappeared before the change.' }
            $task.Enabled = [bool]$State.Enabled
        }
        'Service' {
            $startup = switch ([int]$State.Start) { 2 { 'Automatic' }; 3 { 'Manual' }; 4 { 'Disabled' }; default { throw 'Unsupported startup type.' } }
            Set-Service -Name $Operation.Name -StartupType $startup -ErrorAction Stop
            $delayed = if ($State.DelayedExists) {
                [pscustomobject]@{ Exists=$true; Type='DWord'; Value=[int]$State.Delayed }
            } else { [pscustomobject]@{ Exists=$false } }
            $servicePath='HKLM\SYSTEM\CurrentControlSet\Services\' + $Operation.Name
            $currentDelayed=Read-BBRegistry $servicePath 'DelayedAutoStart'
            if(-not (Test-BBStateEqual ([pscustomobject]@{Kind='Registry'}) $currentDelayed $delayed)){
                Write-BBRegistry $servicePath 'DelayedAutoStart' $delayed
            }
            $svc = Get-Service -Name $Operation.Name -ErrorAction Stop
            if ($State.Running) {
                if ($svc.Status -ne 'Running') { $svc.Start() }
                $wanted = [System.ServiceProcess.ServiceControllerStatus]::Running
            } else {
                if ($svc.Status -ne 'Stopped') { Stop-Service -Name $Operation.Name -NoWait -ErrorAction Stop }
                $wanted = [System.ServiceProcess.ServiceControllerStatus]::Stopped
            }
            $svc.WaitForStatus($wanted, [timespan]::FromSeconds(20))
        }
    }
}

function Get-BBApplicationVersion {
    param([string[]]$Paths)
    foreach($path in $Paths){
        if($path -and [IO.File]::Exists($path)){
            $version=[Diagnostics.FileVersionInfo]::GetVersionInfo($path).ProductVersion
            if($version -match '(\d+\.\d+(?:\.\d+){0,2})'){return $Matches[1]}
            return ''
        }
    }
    return $null
}

function Get-BBHostContext {
    $windows='HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $edition=Read-BBRegistry $windows 'EditionID'
    $build=Read-BBRegistry $windows 'CurrentBuildNumber'
    $ubr=Read-BBRegistry $windows 'UBR'
    $pf=[Environment]::GetFolderPath('ProgramFiles')
    $pf86=[Environment]::GetFolderPath('ProgramFilesX86')
    $local=[Environment]::GetFolderPath('LocalApplicationData')
    $apps=@{}
    foreach($app in @(
        @('Chrome','Google\Chrome\Application\chrome.exe'),
        @('Edge','Microsoft\Edge\Application\msedge.exe'),
        @('Brave','BraveSoftware\Brave-Browser\Application\brave.exe'),
        @('Firefox','Mozilla Firefox\firefox.exe'),
        @('VSCode','Microsoft VS Code\Code.exe')
    )){
        $paths=@((Join-Path $pf $app[1]),(Join-Path $pf86 $app[1]),(Join-Path $local $app[1]),(Join-Path $local ('Programs\'+$app[1])))
        $exe=[IO.Path]::GetFileName($app[1])
        foreach($hive in @('HKCU','HKLM')){
            $registered=Read-BBRegistry "$hive\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$exe" ''
            if($registered.Exists){$paths+=([string]$registered.Value).Trim('"')}
        }
        $apps[$app[0]]=Get-BBApplicationVersion $paths
    }
    $office=Read-BBRegistry 'HKLM\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' 'VersionToReport'
    $officeRoot=Read-BBRegistry 'HKLM\SOFTWARE\Microsoft\Office\16.0\Common\InstallRoot' 'Path'
    $office32=Read-BBRegistry 'HKLM\SOFTWARE\Wow6432Node\Microsoft\Office\16.0\Common\InstallRoot' 'Path'
    $apps.Office=if($office.Exists){[string]$office.Value}elseif($officeRoot.Exists -or $office32.Exists){'16.0'}else{$null}
    $exceptions=Read-BBRegistry 'HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' 'LetAppsGetDiagnosticInfo_ForceAllowTheseApps'
    $userControl=Read-BBRegistry 'HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' 'LetAppsGetDiagnosticInfo_UserInControlOfTheseApps'
    [pscustomobject]@{Edition=[string]$edition.Value;Build=[int]$build.Value;UBR=$(if($ubr.Exists){[int]$ubr.Value}else{0});Apps=$apps;DiagnosticExceptions=($exceptions.Exists -or $userControl.Exists)}
}

function Get-BBSupport {
    param($Operation,$Context)
    $state='Unknown';$note='Support has not been validated for this policy/version.'
    if($null -eq $Context){return [pscustomobject]@{State=$state;Note=$note}}
    $name=$Operation.Name;$path=$Operation.Path
    if($Operation.Kind -in @('Service','Task','CopilotApp')){
        return [pscustomobject]@{State='Supported';Note='Availability is checked on this machine.'}
    }
    if($path -like '*\Session Manager\Environment' -or $path -eq 'HKCU\Environment'){
        return [pscustomobject]@{State='Supported';Note='Environment opt-out; applies to new processes after sign-out/sign-in.'}
    }
    $product=switch -Wildcard ($path){
        '*\Google\Chrome*' {'Chrome';break}
        '*\Microsoft\Edge*' {'Edge';break}
        '*\BraveSoftware\Brave*' {'Brave';break}
        '*\Mozilla\Firefox*' {'Firefox';break}
        '*\Microsoft\VSCode*' {'VSCode';break}
        '*\Microsoft\office\*' {'Office';break}
        default {''}
    }
    if($product){
        if(-not $Context.Apps.ContainsKey($product)){$state='Unknown';$note="$product installation/version was not detected reliably."}
        elseif($null -eq $Context.Apps[$product]){$state='NotInstalled';$note="$product was not found in standard or registered installation paths."}
        else{
            $version=[string]$Context.Apps[$product]
            $minimum=switch($name){
                'DisableDefaultBrowserAgent' {'75.0'}
                'UrlKeyedAnonymizedDataCollectionEnabled' {'69.0'}
                'SpellCheckServiceEnabled' {'22.0'}
                'MicrosoftEditorProofingEnabled' {'105.0'}
                'BackgroundModeEnabled' {'77.0'}
                'StartupBoostEnabled' {'88.0'}
                'TelemetryLevel' {'1.99'}
                'SearchSuggestEnabled' {if($product -eq 'Edge'){'77.0'}elseif($product -eq 'Firefox'){'68.0'}else{''}}
                default {if($path -like '*\AIControls\*'){'149.0.2'}elseif($path -like '*\FirefoxSuggest'){'118.0'}else{''}}
            }
            if($path -like '*\FirefoxSuggest' -and $name -eq 'OnlineEnabled'){$minimum='146.0'}
            if($minimum -and $version){
                if([version]$version -lt [version]$minimum){$state='Unsupported';$note="$product $version is older than $minimum."}
                else{$state='Supported';$note="$product $version meets the documented minimum; local value only."}
            }elseif($product -eq 'Office'){$state='Unknown';$note='Office 16 detected; product/license and Cloud Policy precedence must be checked in Office.'}
            else{$state='Unknown';$note="$product $version detected; confirm acceptance in its policy page."}
            if($product -eq 'Edge' -and $name -in @('SearchSuggestEnabled','MicrosoftEditorProofingEnabled')){
                $note+=' Not applied to profiles signed in with a personal Microsoft account.'
                if($state -eq 'Supported'){$state='Conditional'}
            }
            if($product -eq 'Firefox' -and $path -like '*\FirefoxSuggest' -and $version){
                if($name -ne 'OnlineEnabled' -and ([version]$version).Major -eq 115 -and [version]$version -ge [version]'115.3'){
                    $state='Unknown';$note='FirefoxSuggest supports ESR 115.3+ or release 118+. Confirm the channel, region and policy page.'
                }elseif($name -eq 'ImproveSuggest' -and [version]$version -ge [version]'146.0'){
                    $state='Unsupported';$note='Legacy ImproveSuggest was replaced by OnlineEnabled in Firefox 146.'
                }elseif($state -eq 'Supported'){$state='Conditional';$note+=' Firefox Suggest also depends on region/locale.'}
            }
        }
        return [pscustomobject]@{State=$state;Note=$note}
    }
    $minimumBuild=10240;$requiredEdition='';$known=$true
    switch($name){
        'AllowTelemetry' {$requiredEdition='Enterprise'}
        'AllowLinguisticDataCollection' {$minimumBuild=14393;$requiredEdition='Pro'}
        'AllowCrossDeviceClipboard' {$minimumBuild=17763;$requiredEdition='Pro'}
        'LetAppsGetDiagnosticInfo' {$minimumBuild=15063;$requiredEdition='Pro'}
        'AllowCloudSearch' {$minimumBuild=16299;$requiredEdition='Pro'}
        'DisableWebSearch' {$requiredEdition='Enterprise'}
        'ConnectedSearchUseWeb' {$minimumBuild=17134;$requiredEdition='Enterprise'}
        'AllowRecallEnablement' {$minimumBuild=26100;$requiredEdition='Pro'}
        'DontReportInfectionInformation' {}
        'DisableSearchBoxSuggestions' {$minimumBuild=19041;$requiredEdition='Pro'}
        default {$known=$false}
    }
    if($known){
        $enterprise=$Context.Edition -match '^(Enterprise|Education|Server|IoTEnterprise)'
        $pro=$enterprise -or $Context.Edition -match '^Professional'
        if($Context.Build -lt $minimumBuild -or ($name -eq 'AllowRecallEnablement' -and $Context.Build -eq 26100 -and $Context.UBR -lt 3915)){
            $state='Unsupported';$note='Windows build is older than the documented minimum.'
        }elseif(($requiredEdition -eq 'Enterprise' -and -not $enterprise) -or ($requiredEdition -eq 'Pro' -and -not $pro)){
            $state='Unsupported';$note="Not documented for Windows $($Context.Edition). Registry value does not prove enforcement."
        }else{$state='Supported';$note='Windows edition/build meets the documented requirements; local value only.'}
        if($name -eq 'DisableSearchBoxSuggestions' -and $state -eq 'Supported'){$note='Disables File Explorer query history. Does not prove Bing web search is blocked.'}
        if($name -eq 'LetAppsGetDiagnosticInfo' -and $state -eq 'Supported' -and $null -ne $Context.PSObject.Properties['DiagnosticExceptions'] -and $Context.DiagnosticExceptions){
            $state='Conditional';$note='Per-app diagnostic-access exceptions exist and are preserved. Default deny does not override them.'
        }
    }
    [pscustomobject]@{State=$state;Note=$note}
}

function Get-BBOneDriveRoots {
    $seen=@{}
    foreach($item in @(
        @('User',(Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Microsoft\OneDrive')),
        @('Machine',(Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'Microsoft OneDrive')),
        @('Machine',(Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft OneDrive'))
    )){
        $root=[IO.Path]::GetFullPath($item[1]).TrimEnd('\')
        if(-not $seen.ContainsKey($root)){$seen[$root]=$true;[pscustomobject]@{Scope=$item[0];Root=$root}}
    }
}
function Get-BBOneDriveInstallations {
    $roots=@(Get-BBOneDriveRoots)
    $found=@(foreach($item in $roots){
        if([IO.File]::Exists((Join-Path $item.Root 'OneDrive.exe'))){$item}
    })
    foreach($scope in @('User','Machine')){
        if($scope -in @($found|ForEach-Object Scope)){continue}
        $hive=if($scope -eq 'User'){'HKCU'}else{'HKLM'}
        $registered=$false
        foreach($branch in @('SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall','SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')){
            foreach($key in @('OneDriveSetup.exe','OneDrive','MicrosoftOneDrive')){
                $name=Read-BBRegistry "$hive\$branch\$key" 'DisplayName'
                if($name.Exists -and [string]$name.Value -eq 'Microsoft OneDrive'){$registered=$true}
            }
        }
        if($registered){
            $matching=@($roots|Where-Object Scope -eq $scope)
            $item=$matching|Where-Object {@(Get-BBOneDriveSetupCandidates $_.Root).Count -gt 0}|Select-Object -First 1
            if($null -eq $item){$item=$matching|Select-Object -First 1}
            if($null -eq $item){throw 'OneDrive registration has no supported installation scope.'}
            $found+=@($item)
        }
    }
    foreach($item in $found){$item}
}
function Get-BBOneDriveBinaryIdentity {
    param([string]$Path)
    $signature=Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
    $subject=if($null -ne $signature.SignerCertificate){$signature.SignerCertificate.Subject}else{''}
    [pscustomobject]@{Status=[string]$signature.Status;Subject=$subject;OriginalFilename=[Diagnostics.FileVersionInfo]::GetVersionInfo($Path).OriginalFilename}
}
function Assert-BBOneDriveSetup {
    param([string]$Path,[string]$Root)
    $rootFull=[IO.Path]::GetFullPath($Root).TrimEnd('\')
    $full=[IO.Path]::GetFullPath($Path)
    $allowed=@(Get-BBOneDriveRoots|ForEach-Object {[IO.Path]::GetFullPath($_.Root).TrimEnd('\')})
    if($rootFull -notin $allowed -or -not $full.StartsWith($rootFull+'\',[StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetFileName($full) -ine 'OneDriveSetup.exe' -or -not [IO.File]::Exists($full)){
        throw 'OneDrive uninstaller is outside a supported installation directory or missing.'
    }
    $current=$full
    while($current.Length -ge $rootFull.Length){
        if(([IO.File]::GetAttributes($current) -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'OneDrive uninstaller path contains a reparse point; automatic removal refused.'}
        if($current -ieq $rootFull){break}
        $current=[IO.Path]::GetDirectoryName($current)
    }
    $identity=Get-BBOneDriveBinaryIdentity $full
    if($identity.Status -ne 'Valid' -or $identity.Subject -notmatch '(?:^|,\s*)O=Microsoft Corporation(?:,|$)' -or $identity.OriginalFilename -ine 'OneDriveSetup.exe'){
        throw 'OneDriveSetup must have a valid Microsoft signature and matching executable identity.'
    }
}
function Get-BBOneDriveSetupCandidates {
    param([string]$Root)
    $root=[IO.Path]::GetFullPath($Root).TrimEnd('\')
    $candidates=@()
    if([IO.Directory]::Exists($root)){
        $versions=@(Get-ChildItem -LiteralPath $root -Directory -ErrorAction Stop|Where-Object {$_.Name -match '^\d+\.\d+\.\d+\.\d+$'}|Sort-Object {[version]$_.Name} -Descending)
        foreach($version in $versions){$candidates+=@(Join-Path $version.FullName 'OneDriveSetup.exe')}
    }
    $candidates+=@((Join-Path $root 'Update\OneDriveSetup.exe'),(Join-Path $root 'OneDriveSetup.exe'))
    foreach($path in $candidates){if([IO.File]::Exists($path)){$path}}
}
function Get-BBOneDriveSetup {
    param($Installation)
    foreach($path in @(Get-BBOneDriveSetupCandidates $Installation.Root)){
        Assert-BBOneDriveSetup $path $Installation.Root
        return $path
    }
    throw 'OneDrive is detected but no supported signed uninstaller was found. Use Windows Installed apps; files were not deleted.'
}
function Remove-BBOneDrive {
    $plans=@(foreach($install in @(Get-BBOneDriveInstallations)){
        $setup=Get-BBOneDriveSetup $install
        $arguments=@('/uninstall')
        if($install.Scope -eq 'Machine'){$arguments+=@('/allusers')}
        [pscustomobject]@{Root=$install.Root;Setup=$setup;Arguments=$arguments}
    })
    foreach($plan in $plans){
        # Keep the verified executable locked against replacement while launching the installer.
        $stream=[IO.File]::Open($plan.Setup,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
        try{
            Assert-BBOneDriveSetup $plan.Setup $plan.Root
            $process=Start-Process -FilePath $plan.Setup -ArgumentList $plan.Arguments -WindowStyle Hidden -Wait -PassThru
            if($process.ExitCode -notin @(0,3010)){throw "OneDrive uninstall returned exit code $($process.ExitCode)."}
            if($process.ExitCode -eq 3010){Write-Warning 'OneDrive requested a restart; no restart is performed.'}
        }finally{$stream.Dispose()}
    }
}
function Read-BBState {
    param($Operation,[object[]]$Packages)
    if($Operation.Kind -eq 'OneDrive'){
        $installs=@(Get-BBOneDriveInstallations)
        return [pscustomobject]@{Installed=($installs.Count -gt 0);Scopes=@($installs|ForEach-Object Scope|Sort-Object -Unique)}
    }
    if($Operation.Kind -ne 'Appx'){return Read-BBTweakState $Operation}
    $found=@($Packages|Where-Object Name -eq $Operation.Name)
    [pscustomobject]@{Installed=($found.Count -gt 0);Versions=@($found|ForEach-Object Version|Select-Object -Unique)}
}
function Get-BBDesiredState {
    param($Operation,$Current=$null)
    if($Operation.Kind -eq 'OneDrive'){return [pscustomobject]@{Installed=$false;Scopes=@()}}
    if($Operation.Kind -eq 'Registry'){
        if($null -ne $Operation.PSObject.Properties['Remove'] -and $Operation.Remove){return [pscustomobject]@{Exists=$false}}
        $type=if($null -ne $Operation.PSObject.Properties['Type']){$Operation.Type}else{'DWord'}
        $value=if($null -ne $Operation.PSObject.Properties['Value']){$Operation.Value}else{0}
        return [pscustomobject]@{Exists=$true;Type=$type;Value=$value}
    }
    if($Operation.Kind -in @('Service','Task')){
        if(-not $Current.Exists){return [pscustomobject]@{Exists=$false}}
        if($Operation.Kind -eq 'Task'){return [pscustomobject]@{Exists=$true;Enabled=$false}}
        return [pscustomobject]@{Exists=$true;Start=4;Running=$false;DelayedExists=$Current.DelayedExists;Delayed=$Current.Delayed}
    }
    [pscustomobject]@{Installed=$false;Versions=@()}
}
function Test-BBStateEqual {
    param($Operation,$Left,$Right)
    if($Operation.Kind -eq 'OneDrive'){
        if($Left.Installed -ne $Right.Installed){return $false}
        if(-not $Left.Installed){return $true}
        return (@($Left.Scopes|Sort-Object) -join ',') -ceq (@($Right.Scopes|Sort-Object) -join ',')
    }
    if($Operation.Kind -eq 'Appx'){return $Left.Installed -eq $Right.Installed}
    if($Left.Exists -ne $Right.Exists){return $false}
    if(-not $Left.Exists){return $true}
    if($Operation.Kind -eq 'Task'){return $Left.Enabled -eq $Right.Enabled}
    if($Operation.Kind -eq 'Service'){return $Left.Start -eq $Right.Start -and $Left.Running -eq $Right.Running -and $Left.DelayedExists -eq $Right.DelayedExists -and (-not $Left.DelayedExists -or $Left.Delayed -eq $Right.Delayed)}
    return $Left.Type -eq $Right.Type -and (ConvertTo-Json -InputObject $Left.Value -Compress) -ceq (ConvertTo-Json -InputObject $Right.Value -Compress)
}
function Test-BBSavedState {
    param($Operation,$State)
    if($null -eq $State){throw 'Missing saved state.'}
    if($Operation.Kind -eq 'OneDrive'){
        if($State.Installed -isnot [bool] -or $null -eq $State.PSObject.Properties['Scopes']){throw 'Invalid saved OneDrive state.'}
        $scopes=@($State.Scopes)
        if(@($scopes|Where-Object {$_ -notin @('User','Machine')}).Count -or @($scopes|Select-Object -Unique).Count -ne $scopes.Count -or ($State.Installed -and $scopes.Count -eq 0) -or (-not $State.Installed -and $scopes.Count -ne 0)){throw 'Invalid saved OneDrive installation scopes.'}
        return
    }
    if($Operation.Kind -eq 'Appx'){
        if($State.Installed -isnot [bool]){throw 'Invalid saved app state.'}
        return
    }
    if($State.Exists -isnot [bool]){throw 'Invalid saved preference.'}
    if(-not $State.Exists){return}
    if($Operation.Kind -eq 'Task'){if($State.Enabled -isnot [bool]){throw 'Invalid saved task state.'};return}
    if($Operation.Kind -eq 'Service'){
        if($State.Start -notin @(2,3,4) -or $State.Running -isnot [bool] -or $State.DelayedExists -isnot [bool] -or $State.Delayed -notin @(0,1)){throw 'Invalid saved service state.'}
        return
    }
    if($State.Type -notin @('DWord','QWord','String','ExpandString','MultiString','Binary','None') -or $null -eq $State.PSObject.Properties['Value']){throw 'Invalid saved registry type/value.'}
    switch($State.Type){
        'DWord' {$null=[int]$State.Value}
        'QWord' {$null=[long]$State.Value}
        'Binary' {$null=[byte[]]$State.Value}
        'None' {$null=[byte[]]$State.Value}
    }
}
function Read-BBBackup {
    param([string]$Path,[string]$UserSid,[string]$MachineId)
    if(-not [IO.File]::Exists([IO.Path]::GetFullPath($Path))){return $null}
    if((Get-Item -LiteralPath $Path).Length -gt 2097152){throw 'Backup exceeds 2 MiB.'}
    $backup=[IO.File]::ReadAllText([IO.Path]::GetFullPath($Path))|ConvertFrom-Json
    if($backup.Schema -ne 1 -or $backup.Project -cne 'BloatBEGONE' -or $backup.UserSid -cne $UserSid -or $backup.MachineId -cne $MachineId){throw 'Backup belongs to another project, account, machine or schema.'}
    $allowed=@{};foreach($op in @(Get-BBCatalog)){$allowed[$op.Id]=$op}
    $seen=@{}
    foreach($entry in @($backup.Entries)){
        if(-not $allowed.ContainsKey($entry.Id) -or $seen.ContainsKey($entry.Id)){throw 'Unknown or duplicate backup operation.'}
        $seen[$entry.Id]=$true
        Test-BBSavedState $allowed[$entry.Id] $entry.Before
        if($null -ne $entry.After){Test-BBSavedState $allowed[$entry.Id] $entry.After}
    }
    return $backup
}
function New-BBBackup {
    param([string]$UserSid,[string]$MachineId)
    [pscustomobject]@{Schema=1;Project='BloatBEGONE';Version='1.1.1';CreatedUtc=[DateTime]::UtcNow.ToString('o');UserSid=$UserSid;MachineId=$MachineId;Entries=@()}
}
function Write-BBState {
    param($Operation,$State)
    if($Operation.Kind -eq 'OneDrive'){
        if($State.Installed){throw 'Reinstall OneDrive manually from Microsoft.'}
        Remove-BBOneDrive
        return
    }
    if($Operation.Kind -eq 'Appx'){
        if($State.Installed){throw 'Manual Store reinstall is required.'}
        Remove-BBPackage $Operation.Name
    }else{Write-BBTweakState $Operation $State}
}
function Invoke-BBEngine {
    param([object[]]$Operations,[ValidateSet('Apply','Audit','Restore')][string]$Mode,[string]$StatePath,[string]$UserSid,[string]$MachineId,[switch]$Preview,$Context=$null)
    $backup=$null
    if($Mode -ne 'Audit'){
        $backup=Read-BBBackup $StatePath $UserSid $MachineId
        if($Mode -eq 'Restore' -and $null -eq $backup){throw 'Backup does not exist.'}
        if($null -eq $backup){$backup=New-BBBackup $UserSid $MachineId}
    }
    if($Mode -eq 'Restore'){$Operations=@(Get-BBCatalog|Where-Object Id -in @($backup.Entries|ForEach-Object Id))}
    $packages=@(Get-BBPackages)
    foreach($op in $Operations){
        $status='Error';$detail='';$current=$null
        try{
            $current=Read-BBState $op $packages
            $desired=Get-BBDesiredState $op $current
            $entry=if($null -ne $backup){@($backup.Entries|Where-Object Id -eq $op.Id)|Select-Object -First 1}else{$null}
            if($Mode -eq 'Restore'){
                $desired=$entry.Before
                if(Test-BBStateEqual $op $current $desired){$status='AlreadyRestored'}
                elseif($op.Kind -in @('Appx','OneDrive')){
                    if($desired.Installed){
                        $status='ReinstallRequired'
                        $detail=if($op.Kind -eq 'OneDrive'){'Reinstall the sync client from https://www.microsoft.com/microsoft-365/onedrive/download in the original User/Machine scope. Snapshot contains no files or sync data.'}else{'Reinstall from Microsoft Store: https://apps.microsoft.com/search?query='+[Uri]::EscapeDataString($op.Name)+'. Snapshot contains no app data.'}
                    }
                    else{$status='Conflict';$detail='App was installed after backup; it is preserved.'}
                }
                elseif($null -ne $entry.After -and -not (Test-BBStateEqual $op $current $entry.After)){$status='Conflict';$detail='Preference changed after this snapshot; preserved.'}
                elseif($null -eq $entry.After){$status='Conflict';$detail='No recorded result of Apply for this preference; current value is preserved.'}
                elseif($Preview){$status='WouldRestore'}
                else{Write-BBState $op $desired;$actual=Read-BBState $op $packages;if(-not (Test-BBStateEqual $op $actual $desired)){throw 'Verification after restore failed.'};$status='Restored'}
            } elseif($op.Kind -in @('Service','Task') -and -not $current.Exists){$status='AlreadyAbsent'}
            elseif($null -ne $Context -and $op.Kind -eq 'Registry' -and (Get-BBSupport $op $Context).State -in @('Unsupported','NotInstalled')){$status=(Get-BBSupport $op $Context).State;$detail=(Get-BBSupport $op $Context).Note}
            elseif(Test-BBStateEqual $op $current $desired){$status=if($op.Kind -in @('Appx','OneDrive')){'AlreadyAbsent'}else{'AlreadySet'}}
            elseif($op.Kind -eq 'Appx' -and @($packages|Where-Object {$_.Name -eq $op.Name -and (Test-BBPackageProtected $_)}).Count -gt 0){$status='Protected';$detail='Non-removable, framework, unsigned package or dependency; skipped.'}
            elseif($Mode -eq 'Audit'){$status=if($op.Kind -in @('Appx','OneDrive')){'Installed'}else{'NotSet'};if($op.Kind -eq 'OneDrive'){$detail='Installation scope: '+($current.Scopes -join ', ')+'. Machine removal affects all accounts.'}}
            elseif($Preview){$status='WouldChange'}
            else{
                if($null -eq $entry){
                    Test-BBSavedState $op $current
                    $entry=[pscustomobject]@{Id=$op.Id;Before=$current;After=$null}
                    $backup.Entries=@($backup.Entries)+@($entry)
                }
                Save-BBBackup $backup $StatePath
                try{
                    if($op.Kind -eq 'Appx'){Remove-BBPackage $op.Name;$packages=@(Get-BBPackages)}else{Write-BBState $op $desired}
                    $actual=Read-BBState $op $packages
                    if(-not (Test-BBStateEqual $op $actual $desired)){throw 'Verification after change failed.'}
                    $status=if($op.Kind -in @('Appx','OneDrive')){'Removed'}else{'Changed'}
                }finally{
                    try{if($op.Kind -eq 'Appx'){$packages=@(Get-BBPackages)};$entry.After=Read-BBState $op $packages}catch{$entry.After=$null}
                    Save-BBBackup $backup $StatePath
                }
            }
        }catch{$status='Error';$detail=$_.Exception.Message}
        [pscustomobject]@{Id=$op.Id;Group=$op.Group;App=$op.Label;Status=$status;Detail=$detail}
    }
}

function Get-BBIdentity {
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
    try{$sid=$identity.User.Value}finally{$identity.Dispose()}
    $machine=Read-BBRegistry 'HKLM\SOFTWARE\Microsoft\Cryptography' 'MachineGuid'
    if(-not $machine.Exists){throw 'Cannot identify this Windows installation.'}
    [pscustomobject]@{UserSid=$sid;MachineId=[string]$machine.Value}
}
function Assert-BBAccount {
    param([string]$ExpectedSid)
    if($ExpectedSid -and [Security.Principal.WindowsIdentity]::GetCurrent().User.Value -cne $ExpectedSid){throw 'UAC switched accounts. Run from the intended user account; no changes were made.'}
}
function Invoke-BloatBEGONE {
    [CmdletBinding(SupportsShouldProcess=$true)]
    param([string]$Mode,[string]$AdvancedOptions='',[string]$StatePath,[switch]$NoAnimation,[string]$ExpectedSid='')
    if($env:OS -ne 'Windows_NT' -or -not [Environment]::Is64BitProcess){throw 'Use 64-bit PowerShell on Windows 10/11.'}
    Assert-BBAccount $ExpectedSid
    $identity=Get-BBIdentity
    $ops=@(Get-BBSelection $AdvancedOptions)
    $preview=[bool]$WhatIfPreference
    if($Mode -ne 'Audit' -and -not $preview -and -not (Test-BBAdministrator)){throw 'Administrator rights are required.'}
    $mutex=New-Object Threading.Mutex($false,('Local\BloatBEGONE.'+$identity.UserSid))
    $locked=$false
    try{
        try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true}
        if(-not $locked){throw 'Another BloatBEGONE operation is running.'}
        if($Mode -eq 'Backup'){
            if($PSCmdlet.ShouldProcess($StatePath,'Save settings and app inventory (no app data)')){
                $b=New-BBBackup $identity.UserSid $identity.MachineId
                $packages=@(Get-BBPackages)
                $b.Entries=@(foreach($op in @(Get-BBCatalog)){
                    $state=Read-BBState $op $packages;Test-BBSavedState $op $state
                    [pscustomobject]@{Id=$op.Id;Before=$state;After=$null}
                })
                Save-BBBackup $b $StatePath -CreateOnly
                Write-Host "Snapshot: $StatePath"
                Write-Host 'Contains settings and app inventory. App packages and user data are not included.'
            }
            return 0
        }
        if($Mode -eq 'Audit'){$ops=@(Get-BBCatalog)}
        if($Mode -ne 'Audit' -and -not $preview -and -not $PSCmdlet.ShouldProcess($Mode,'Process selected Windows apps/preferences')){return 0}
        $results=@(Invoke-BBEngine -Operations $ops -Mode $Mode -StatePath $StatePath -UserSid $identity.UserSid -MachineId $identity.MachineId -Preview:$preview -Context (Get-BBHostContext))
        foreach($group in @('Normal','Advanced')){
            Write-Host "`n[$($group.ToUpperInvariant())]" -ForegroundColor White
            $results|Where-Object Group -eq $group|Format-Table App,Status -AutoSize -Wrap|Out-Host
        }
        foreach($r in @($results|Where-Object {$_.Detail})){Write-Host "$($r.Id): $($r.Detail)" -ForegroundColor DarkGray}
        Write-Host 'Advanced Installed/NotSet entries are optional. Preference status is a local value check.'
        if($Mode -ne 'Audit' -and -not $preview){
            $dir=[IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($StatePath))
            [IO.Directory]::CreateDirectory($dir)|Out-Null
            $report=Join-Path $dir ('results-'+[DateTime]::Now.ToString('yyyyMMdd-HHmmss-fffffff')+'.json')
            [IO.File]::WriteAllText($report,(ConvertTo-Json -InputObject $results -Depth 7),(New-Object Text.UTF8Encoding($false)))
            Write-Host "Results: $report"
            if([IO.File]::Exists([IO.Path]::GetFullPath($StatePath))){Write-Host "Snapshot: $StatePath"}
        }
        if(@($results|Where-Object Status -eq Error).Count){return 1}
        if(@($results|Where-Object Status -in @('Conflict','ReinstallRequired')).Count){return 2}
        return 0
    }finally{if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}
}

function Read-BBChoice {
    if(Test-BBInteractive){return [Console]::ReadKey($true).Key.ToString()}
    $answer=Read-Host '[y/n]';if($answer -eq 'y'){return 'Enter'};return 'Backspace'
}
function Select-BBAdvanced {
    $installedNames=@(Get-BBPackages|ForEach-Object Name)
    $selected=@()
    foreach($feature in @(Get-BBAdvancedFeatures)){
        if($feature.Kind -eq 'Appx' -and $feature.Name -notin $installedNames){continue}
        if($feature.Kind -eq 'OneDrive' -and @(Get-BBOneDriveInstallations).Count -eq 0){continue}
        Write-Host "`n$($feature.Title)? [ENTER yes / BACKSPACE no / ESC cancel]"
        Write-Host $feature.Consequence -ForegroundColor DarkGray
        do{$key=Read-BBChoice}while($key -notin @('Enter','Backspace','Escape'))
        if($key -eq 'Escape'){return $null}
        if($key -eq 'Enter'){$selected+=@($feature.Id)}
    }
    return [pscustomobject]@{AdvancedOptions=($selected -join ',')}
}
function Get-BBBanner {
    param([int]$Columns=120)
    $banner=@'
 ▄▀▀█▄▄   ▄▀▀▀▀▄    ▄▀▀▀▀▄   ▄▀▀█▄   ▄▀▀▀█▀▀▄  ▄▀▀█▄▄   ▄▀▀█▄▄▄▄  ▄▀▀▀▀▄    ▄▀▀▀▀▄   ▄▀▀▄ ▀▄  ▄▀▀█▄▄▄▄
▐ ▄▀   █ █    █    █      █ ▐ ▄▀ ▀▄ █    █  ▐ ▐ ▄▀   █ ▐  ▄▀   ▐ █         █      █ █  █ █ █ ▐  ▄▀   ▐
  █▄▄▄▀  ▐    █    █      █   █▄▄▄█ ▐   █       █▄▄▄▀    █▄▄▄▄▄  █    ▀▄▄  █      █ ▐  █  ▀█   █▄▄▄▄▄
  █   █      █     ▀▄    ▄▀  ▄▀   █    █        █   █    █    ▌  █     █ █ ▀▄    ▄▀   █   █    █    ▌
 ▄▀▄▄▄▀    ▄▀▄▄▄▄▄▄▀ ▀▀▀▀   █   ▄▀   ▄▀        ▄▀▄▄▄▀   ▄▀▄▄▄▄   ▐▀▄▄▄▄▀ ▐   ▀▀▀▀   ▄▀   █    ▄▀▄▄▄▄
█    ▐     █                ▐   ▐   █         █    ▐    █    ▐   ▐                  █    ▐    █    ▐
▐          ▐                        ▐         ▐         ▐                           ▐         ▐
'@
    $width=($banner.Split("`n")|ForEach-Object Length|Measure-Object -Maximum).Maximum
    if($Columns -lt $width){return 'BloatBEGONE'}
    return $banner
}

function Start-BBMenu {
    param([string]$StatePath,[switch]$NoAnimation,[string]$ExpectedSid='')
    Assert-BBAccount $ExpectedSid
    if(-not (Test-BBInteractive)){throw 'Menu requires an interactive terminal. Use -Mode Audit, Apply, Backup or Restore.'}
    Show-BBIntro -NoAnimation:$NoAnimation
    while($true){
        Clear-Host
        $columns=80
        try{$columns=[Console]::WindowWidth}catch{}
        Write-Host (Get-BBBanner -Columns $columns) -ForegroundColor White
        Write-Host "`n  1  Start BloatBEGONE script`n  2  Check status`n  3  Create backup`n  4  Restore backup`n  0  Exit`n"
        $choice=Read-Host 'Select'
        if($choice -eq '0'){return 0}
        try{
            switch($choice){
                '1' {
                    $profile=Read-Host '1 Normal / 2 [ADVANCED] / 0 Cancel'
                    if($profile -notin @('1','2')){continue}
                    $advanced=''
                    if($profile -eq '2'){$selection=Select-BBAdvanced;if($null -eq $selection){continue};$advanced=$selection.AdvancedOptions}
                    $present=@(Get-BBPackages)
                    $presentNames=@($present|ForEach-Object Name)
                    $selected=@(Get-BBSelection $advanced|Where-Object {($_.Kind -eq 'Appx' -and $_.Name -in $presentNames) -or ($_.Group -eq 'Advanced' -and $_.Kind -ne 'Appx')})
                    Write-Host "`nSelected apps and optional system changes:"
                    $selected|Format-Table Label,Group -AutoSize|Out-Host
                    Write-Host 'Also applies 4 advertising preferences. App data is NOT backed up.'
                    if((Read-Host 'Type REMOVE to start') -cne 'REMOVE'){continue}
                    $null=Invoke-BloatBEGONE -Mode Apply -AdvancedOptions $advanced -StatePath $StatePath -ExpectedSid $ExpectedSid
                }
                '2' {$null=Invoke-BloatBEGONE -Mode Audit -StatePath $StatePath -ExpectedSid $ExpectedSid}
                '3' {$dir=[IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($StatePath));$snapshot=Join-Path $dir ('backup-'+[DateTime]::Now.ToString('yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,6)+'.json');$null=Invoke-BloatBEGONE -Mode Backup -StatePath $snapshot -ExpectedSid $ExpectedSid;$StatePath=$snapshot;Write-Host 'This snapshot will be used for the next run in this menu.'}
                '4' {
                    $dir=[IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($StatePath))
                    if(Test-Path -LiteralPath $dir){Get-ChildItem -LiteralPath $dir -Filter '*.json'|Where-Object Name -NotLike 'results-*'|Select-Object Name,LastWriteTime|Format-Table|Out-Host}
                    $restore=Read-Host "Snapshot path [ENTER: $StatePath]"
                    if(-not $restore){$restore=$StatePath}
                    $null=Invoke-BloatBEGONE -Mode Restore -StatePath $restore -ExpectedSid $ExpectedSid
                }
                default {continue}
            }
        }catch{Write-Host $_.Exception.Message -ForegroundColor Red}
        $null=Read-Host 'ENTER to return'
    }
}

# Shared console, registry, atomic snapshot and UAC helpers are included below.

function Open-BBRegistryRoot {
    param([string]$Path)
    $hive = switch ($Path.Split('\')[0]) {
        'HKLM' { [Microsoft.Win32.RegistryHive]::LocalMachine }
        'HKCU' { [Microsoft.Win32.RegistryHive]::CurrentUser }
        default { throw 'Unsupported registry hive.' }
    }
    [Microsoft.Win32.RegistryKey]::OpenBaseKey($hive, [Microsoft.Win32.RegistryView]::Registry64)
}


function Read-BBRegistry {
    param([string]$Path, [string]$Name)
    $root = Open-BBRegistryRoot $Path
    $key = $null
    try {
        $key = $root.OpenSubKey($Path.Substring(5), $false)
        if ($null -eq $key -or $Name -notin $key.GetValueNames()) {
            return [pscustomobject]@{ Exists=$false }
        }
        [pscustomobject]@{
            Exists=$true
            Type=$key.GetValueKind($Name).ToString()
            Value=$key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        }
    } finally {
        if ($null -ne $key) { $key.Dispose() }
        $root.Dispose()
    }
}


function Write-BBRegistry {
    param([string]$Path, [string]$Name, $State)
    $root = Open-BBRegistryRoot $Path
    $key = $null
    try {
        if (-not $State.Exists) {
            $key = $root.OpenSubKey($Path.Substring(5), $true)
            if ($null -ne $key) { $key.DeleteValue($Name, $false) }
            return
        }
        $key = $root.CreateSubKey($Path.Substring(5))
        $type = [Microsoft.Win32.RegistryValueKind]([Enum]::Parse([Microsoft.Win32.RegistryValueKind], $State.Type))
        $value = switch ($State.Type) {
            'DWord' { [int]$State.Value }
            'QWord' { [long]$State.Value }
            'Binary' { ,([byte[]]$State.Value) }
            'None' { ,([byte[]]$State.Value) }
            'MultiString' { ,([string[]]$State.Value) }
            default { [string]$State.Value }
        }
        $key.SetValue($Name, $value, $type)
    } finally {
        if ($null -ne $key) { $key.Dispose() }
        $root.Dispose()
    }
}


function Save-BBBackup {
    param($Backup, [string]$Path, [switch]$CreateOnly)
    $full = [IO.Path]::GetFullPath($Path)
    $dir = [IO.Path]::GetDirectoryName($full)
    [IO.Directory]::CreateDirectory($dir) | Out-Null
    $temp = Join-Path $dir ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllText($temp, ($Backup | ConvertTo-Json -Depth 15), (New-Object Text.UTF8Encoding($false)))
        if ($CreateOnly) { [IO.File]::Move($temp, $full) }
        elseif ([IO.File]::Exists($full)) { [IO.File]::Replace($temp, $full, [NullString]::Value) }
        else { [IO.File]::Move($temp, $full) }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}


function Test-BBInteractive {
    return -not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected -and [Environment]::GetEnvironmentVariable('TERM') -ne 'dumb'
}


function Test-BBAdministrator {
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
    try{return ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)}
    finally{$identity.Dispose()}
}


function Test-BBNeedsElevation {
    param([string]$Mode,[switch]$Preview)
    if($Mode -eq 'Audit' -or $Preview){return $false}
    return -not (Test-BBAdministrator)
}


function New-BBElevationCommand {
    param([string]$Path,[hashtable]$Options)
    $forward=@{}
    foreach($key in $Options.Keys){
        $forward[$key]=if($Options[$key] -is [Management.Automation.SwitchParameter]){[bool]$Options[$key]}else{$Options[$key]}
    }
    $payload=@{Path=[IO.Path]::GetFullPath($Path);Options=$forward} | ConvertTo-Json -Depth 5 -Compress
    $data=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($payload))
    $command=@'
$ErrorActionPreference='Stop'
try {
    $savedProgress=$ProgressPreference
    $ProgressPreference='SilentlyContinue'
    $payload=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__PAYLOAD__')) | ConvertFrom-Json
    $ProgressPreference=$savedProgress
    $options=@{}
    foreach($property in $payload.Options.PSObject.Properties){$options[$property.Name]=$property.Value}
    & $payload.Path @options
    exit $LASTEXITCODE
} catch { Write-Error $_ -ErrorAction Continue; exit 1 }
'@
    [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command.Replace('__PAYLOAD__',$data)))
}


function Start-BBElevated {
    [CmdletBinding()]
    param([string]$Path,[hashtable]$Options)
    if(-not [IO.File]::Exists([IO.Path]::GetFullPath($Path))){throw 'Cannot elevate: script file is missing.'}
    $exe=if($PSVersionTable.PSEdition -eq 'Desktop'){Join-Path $PSHOME 'powershell.exe'}else{Join-Path $PSHOME 'pwsh.exe'}
    $forward=$Options.Clone()
    $forward.Elevated=$true
    if($forward.ContainsKey('StatePath') -and $forward.StatePath){
        $forward.StatePath=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($forward.StatePath)
    }
    $command=New-BBElevationCommand -Path $Path -Options $forward
    $workingDirectory=if((Get-Location).Provider.Name -eq 'FileSystem'){(Get-Location).ProviderPath}else{[Environment]::CurrentDirectory}
    try{
        $process=Start-Process -FilePath $exe -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-OutputFormat','Text','-EncodedCommand',$command) -Verb RunAs -WorkingDirectory $workingDirectory -Wait -PassThru
        return $process.ExitCode
    }catch{
        $cause=$_.Exception
        while($null -ne $cause.InnerException){$cause=$cause.InnerException}
        if($cause -is [ComponentModel.Win32Exception] -and $cause.NativeErrorCode -eq 1223){
            Write-Warning 'Administrator request canceled. No settings were changed.'
            return 1223
        }
        throw
    }
}


function Test-BBCanAnimate {
    param([switch]$NoAnimation)
    if($NoAnimation -or -not (Test-BBInteractive)){return $false}
    try{return [Console]::WindowWidth -ge 77 -and [Console]::WindowHeight -ge 25}catch{return $false}
}


function Get-BBEyeEase {
    param([double]$Value)
    $t=[math]::Max(0.0,[math]::Min(1.0,$Value))
    $t*$t*$t*($t*(6*$t-15)+10)
}

function Get-BBEyeFrame {
    param([double]$Open=1,[double]$PupilX=0,[double]$PupilY=0,[double]$Focus=0,[ValidateSet(73,121)][int]$Columns=121)
    $height=if($Columns -eq 121){37}else{23}
    $stepX=120.0/($Columns-1)
    $stepY=36.0/($height-1)
    $texture=' .,:;iloxdkO0KXNWMB@'
    $lines=for($y=0;$y -lt $height;$y++){
        $gy=$y*$stepY
        $row=New-Object char[] $Columns
        for($x=0;$x -lt $Columns;$x++){
            $row[$x]=' '
            $gx=$x*$stepX
            $nx=($gx-60)/56.0
            if([math]::Abs($nx) -ge 1){continue}
            $shape=[math]::Pow(1-$nx*$nx,0.83)
            $center=18-3.1*$nx
            if($Open -lt 0.012){
                if([math]::Abs($gy-($center+1.4*$nx*$nx)) -lt (0.42*$stepY)){$row[$x]=if([math]::Abs($nx) -lt 0.83){':'}else{'.'}}
                continue
            }
            $upper=$center-(8.4+0.07*$PupilX)*$shape*$Open
            $lower=$center+7.0*$shape*$Open
            $ue=[math]::Abs($gy-$upper);$le=[math]::Abs($gy-$lower)
            if($ue -lt (0.62*$stepY)){$row[$x]=if($ue -lt (0.22*$stepY)){'x'}else{'c'};continue}
            if($le -lt (0.44*$stepY)){$row[$x]=if($le -lt (0.17*$stepY)){';'}else{'.'};continue}
            if($gy -lt $upper){
                $fold=$upper-(1.4+1.45*$shape)*$Open
                $brow=$upper-(3.5+0.7*$shape)*$Open
                if($Open -gt 0.2 -and [math]::Abs($gy-$fold) -lt 0.26 -and [math]::Abs($nx) -lt 0.93){$row[$x]=':'}
                elseif($Open -gt 0.5 -and [math]::Abs($gy-$brow) -lt 0.2 -and [math]::Abs($nx) -lt 0.78){$row[$x]='.'}
                elseif($Open -gt 0.4 -and ($x+3*$y)%19 -eq 0 -and $upper-$gy -lt 1.6 -and [math]::Abs($nx) -gt 0.6){$row[$x]=';'}
                continue
            }
            if($gy -gt $lower){
                if($Open -gt 0.35 -and [math]::Abs($gy-($lower+1.9*$shape)) -lt (0.24*$stepY)){$row[$x]='.'}
                continue
            }
            $ix=($gx-60-$PupilX)/22.5
            $iy=($gy-18-$PupilY)/10.7
            $radius=[math]::Sqrt($ix*$ix+$iy*$iy)
            if($radius -lt 1.025){
                $angle=[math]::Atan2($iy,$ix)
                $slit=0.15-0.037*$Focus
                $insidePupil=($ix*$ix/($slit*$slit)+$iy*$iy/0.61 -lt 1)
                if(-not $insidePupil){
                    # Lower-frequency fibers stay coherent as the iris moves across the character grid.
                    $fiber=0.5+0.5*[math]::Sin(31*$angle+7.5*$radius+1.8*[math]::Sin(11*$angle))
                    $fine=0.5+0.5*[math]::Sin(53*$angle+4*$radius)
                    $ring=0.5+0.5*[math]::Sin(24*$radius+0.9*[math]::Sin(7*$angle))
                    $shade=6+[int](7*$fiber)+[int](2*$fine)+[int](2*$ring)
                    if($radius -gt 0.92){$shade=3+[int](6*$fiber)}
                    $slitEdge=[math]::Abs($ix)-$slit*[math]::Sqrt([math]::Max(0.0,1-$iy*$iy/0.61))
                    if($slitEdge -gt 0 -and $slitEdge -lt 0.06 -and [math]::Abs($iy) -lt 0.76){$shade+=2}
                    if($gy-$upper -lt 1.9){$shade=[math]::Max(3,$shade-3)}
                    $row[$x]=$texture[[math]::Min($texture.Length-1,$shade)]
                }
                $highlight=(($ix+0.29)*($ix+0.29)/0.014+($iy+0.34)*($iy+0.34)/0.009 -lt 1)
                $glint=(($ix-0.34)*($ix-0.34)/0.004+($iy-0.18)*($iy-0.18)/0.002 -lt 1)
                if($highlight){$row[$x]='W'}
                elseif($glint){$row[$x]='o'}
                elseif($radius -gt 0.66 -and $radius -lt 0.73 -and $iy -lt -0.36 -and $ix -lt -0.08 -and $ix -gt -0.52){$row[$x]='x'}
            }else{
                $edge=[math]::Min($gy-$upper,$lower-$gy)
                if($edge -lt 0.95){$row[$x]=':'}
                elseif([math]::Abs([math]::Sin(0.13*$gx+0.7*$gy)) -lt 0.04 -and [math]::Abs($nx) -gt 0.5){$row[$x]='.'}
                elseif(($x+5*$y)%19 -eq 0){$row[$x]='.'}
                if([math]::Abs($nx) -gt 0.9 -and $edge -lt 1.8){$row[$x]=';'}
            }
        }
        -join $row
    }
    $lines -join "`n"
}


function Get-BBIntroLayout {
    param([int]$Columns,[int]$Rows)
    if($Columns -ge 125 -and $Rows -ge 40){return [pscustomobject]@{Width=121;Height=37}}
    if($Columns -ge 77 -and $Rows -ge 25){return [pscustomobject]@{Width=73;Height=23}}
    return $null
}

function Get-BBIntroFrames {
    param([ValidateSet(73,121)][int]$Columns=121)
    $points=@(
        @(0.0,0.0,0.0),@(0.08,0.0,0.0),@(0.28,10.5,-1.0),@(0.36,10.5,-1.0),
        @(0.52,0.0,-2.7),@(0.68,-10.0,-0.5),@(0.75,-10.0,-0.5),@(0.94,0.0,0.0),@(1.0,0.0,0.0)
    )
    for($i=0;$i -lt 160;$i++){
        if($i -lt 32){$open=Get-BBEyeEase ($i/31.0);$phase=0}
        elseif($i -lt 128){$open=1;$phase=($i-32)/95.0}
        else{$open=1-(Get-BBEyeEase (($i-128)/31.0));$phase=1}
        $px=0.0;$py=0.0
        for($j=1;$j -lt $points.Count;$j++){
            if($phase -le $points[$j][0]){
                $a=$points[$j-1];$b=$points[$j]
                $t=Get-BBEyeEase (($phase-$a[0])/($b[0]-$a[0]))
                $px=$a[1]+($b[1]-$a[1])*$t
                $py=$a[2]+($b[2]-$a[2])*$t
                break
            }
        }
        $focus=Get-BBEyeEase (($phase-0.78)/0.18)
        $open*=1-0.13*$focus
        [pscustomobject]@{Text=(Get-BBEyeFrame -Open $open -PupilX $px -PupilY $py -Focus $focus -Columns $Columns);DurationMs=20}
    }
}


function Show-BBIntro {
    param([switch]$NoAnimation)
    if(-not (Test-BBCanAnimate -NoAnimation:$NoAnimation)){return}
    $visible=$null;$color=$null
    try{
        $layout=Get-BBIntroLayout -Columns ([Console]::WindowWidth) -Rows ([Console]::WindowHeight)
        if($null -eq $layout){return}
        $frames=@(Get-BBIntroFrames -Columns $layout.Width)
        $visible=[Console]::CursorVisible;$color=[Console]::ForegroundColor
        [Console]::Clear();[Console]::CursorVisible=$false;[Console]::ForegroundColor=[ConsoleColor]::Gray
        $left=[math]::Max(0,[int](([Console]::WindowWidth-$layout.Width)/2))
        $top=[math]::Max(0,[int](([Console]::WindowHeight-$layout.Height)/2))
        $clock=[Diagnostics.Stopwatch]::StartNew();$deadline=0
        foreach($frame in $frames){
            if([Console]::KeyAvailable){$null=[Console]::ReadKey($true);break}
            $lines=$frame.Text.Split("`n")
            for($y=0;$y -lt $lines.Count;$y++){[Console]::SetCursorPosition($left,$top+$y);[Console]::Write($lines[$y])}
            $deadline+=$frame.DurationMs;$remaining=$deadline-$clock.ElapsedMilliseconds
            if($remaining -gt 0){[Threading.Thread]::Sleep([int]$remaining)}
        }
    }catch{
        # A terminal resize or closed output handle must not block the menu.
    }finally{
        if($null -ne $color){try{[Console]::ForegroundColor=$color}catch{}}
        if($null -ne $visible){try{[Console]::CursorVisible=$visible}catch{}}
    }
}


function Start-BBEntry {
    param([string]$Path,[hashtable]$Options,[switch]$Elevated)
    Assert-BBAccount $Options.ExpectedSid
    if(Test-BBNeedsElevation -Mode $Options.Mode -Preview:$Options.WhatIf){
        if($Elevated){throw 'Elevation did not grant administrator rights.'}
        return Start-BBElevated -Path $Path -Options $Options
    }
    if($Options.Mode -eq 'Menu'){return Start-BBMenu -StatePath $Options.StatePath -NoAnimation:$Options.NoAnimation -ExpectedSid $Options.ExpectedSid}
    return Invoke-BloatBEGONE @Options
}
if($MyInvocation.InvocationName -ne '.'){
    try{
        if(-not $ExpectedSid){$ExpectedSid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value}
        if($Mode -eq 'Menu' -and $WhatIfPreference){$Mode='Apply'}
        if($Mode -eq 'Backup' -and -not $PSBoundParameters.ContainsKey('StatePath')){
            $StatePath=Join-Path ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($StatePath))) ('backup-'+[DateTime]::Now.ToString('yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,6)+'.json')
        }
        $options=@{Mode=$Mode;AdvancedOptions=$AdvancedOptions;NoAnimation=$NoAnimation;StatePath=$StatePath;WhatIf=[bool]$WhatIfPreference;ExpectedSid=$ExpectedSid}
        if($PSBoundParameters.ContainsKey('Confirm')){$options.Confirm=$PSBoundParameters.Confirm}
        exit (Start-BBEntry -Path $PSCommandPath -Options $options -Elevated:$Elevated)
    }catch{Write-Error $_ -ErrorAction Continue;exit 1}
}
