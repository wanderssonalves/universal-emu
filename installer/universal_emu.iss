; Inno Setup 6 Script for Universal Emu (Windows x64)
; Build via:
;   1. .\installer\package_release.ps1
;   2. "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" installer\universal_emu.iss
; Or in one step:
;   .\installer\package_release.ps1 -BuildInstaller

#ifndef MyAppName
  #define MyAppName "Universal Emu"
#endif

#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif

#ifndef MyAppPublisher
  #define MyAppPublisher "Universal Emu"
#endif

#ifndef MyAppExeName
  #define MyAppExeName "universal_emu.exe"
#endif

#ifndef SourceDir
  #define SourceDir "dist\UniversalEmu-v" + MyAppVersion + "-win-x64-portable"
#endif

#ifndef MyOutputDir
  #define MyOutputDir "dist"
#endif

#ifndef MyOutputBaseFilename
  #define MyOutputBaseFilename "UniversalEmu-v" + MyAppVersion + "-win-x64-setup"
#endif

[Setup]
AppId={{8F4E2D91-7C3A-4B5E-9A12-3D6F8E1C4B70}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
AllowNoIcons=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir={#MyOutputDir}
OutputBaseFilename={#MyOutputBaseFilename}
SetupIconFile=..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/normal
SolidCompression=yes
WizardStyle=modern
DisableProgramGroupPage=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Excludes: "*.keys,*.key,*.rom,*.bios,*.fw,*.pup,*.srm,*.sav,*.state,*.nsp,*.xci,*.nsz,*.xcz,*.iso,*.chd,*.log,*.pdb,*.obj,*.exp,*.lib,prod.keys,title.keys,ue_switch_config.json"

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
