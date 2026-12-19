; Builds the Windows setup from a finished release build (Inno Setup 6.7+):
;   flutter build windows --release
;   iscc /DAppVersion=1.5.0 windows\installer\fir_file_manager.iss
; Output: build\windows\installer\FirFileManager-Setup-<version>-x64.exe

#ifndef AppVersion
  #error Give the version: iscc /DAppVersion=1.5.0 ...
#endif

#define AppName "Fir File Manager"
#define AppExe "fir_file_manager.exe"
#define Release "..\..\build\windows\x64\runner\Release"

[Setup]
; The same id as the 1.4.4 setup, so a new version replaces the old one.
; Never change it.
AppId={{8F3B9E1A-4D2C-4A7E-9B1F-6C5D3E2A1B0F}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=com.firfilemanager
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
UninstallDisplayIcon={app}\{#AppExe}
SetupIconFile=..\runner\resources\app_icon.ico
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; The user chooses: for everyone (asks for an administrator) or only for me.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
CloseApplications=yes
RestartApplications=no
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
OutputDir=..\..\build\windows\installer
OutputBaseFilename=FirFileManager-Setup-{#AppVersion}-x64

[Languages]
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[InstallDelete]
; The model server of 1.4.x. A "models" folder next to it stays: the user put
; those files there.
Type: filesandordirs; Name: "{app}\llama"

[Files]
Source: "{#Release}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
