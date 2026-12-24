; Per-user setup. No administrator rights, services or drivers.
#ifndef Source
  #define Source "out\app"
#endif
#ifndef Version
  #define Version "1.4.0"
#endif
[Setup]
AppId={{5E0C1D0B-6C0E-4C64-9E55-0D5B2A7B8F41}
AppName=DeskKitty
AppVersion={#Version}
AppPublisher=zohijin-k
AppPublisherURL=https://github.com/zohijin-k/DeskKitty
AppSupportURL=https://github.com/zohijin-k/DeskKitty/issues
DefaultDirName={localappdata}\Programs\DeskKitty
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
OutputDir=out
OutputBaseFilename=DeskKitty-Windows-Setup
SetupIconFile=App\DeskKitty.ico
UninstallDisplayIcon={app}\DeskKitty.exe
UninstallDisplayName=DeskKitty
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=no
[Languages]
Name: "ko"; MessagesFile: "compiler:Languages\Korean.isl"
[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs
[Icons]
Name: "{userprograms}\DeskKitty"; Filename: "{app}\DeskKitty.exe"
[Registry]
; Only removes the entry that the app's own menu option creates.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueName: "DeskKitty"; ValueType: none; Flags: dontcreatekey uninsdeletevalue
[Run]
Filename: "{app}\DeskKitty.exe"; Description: "DeskKitty 실행"; Flags: nowait postinstall skipifsilent
[Code]
// Ask the running copy to quit so that hidden desktop folders are shown again first.
procedure QuitApp(Exe: String);
var
  Code: Integer;
begin
  if FileExists(Exe) then
    Exec(Exe, '--quit', '', SW_HIDE, ewWaitUntilTerminated, Code);
end;
function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  QuitApp(ExpandConstant('{app}\DeskKitty.exe'));
  Result := '';
end;
procedure CurUninstallStepChanged(Step: TUninstallStep);
begin
  if Step = usUninstall then
    QuitApp(ExpandConstant('{app}\DeskKitty.exe'));
end;
