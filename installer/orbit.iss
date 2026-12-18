; Inno Setup script for the Orbit installer.
; Build:  iscc /DAppVersion=1.0.0 installer\orbit.iss   (after `cargo build --release` in orbit-rust)

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{6F1B2C7A-4D83-4E59-9A0B-5C2E8D13F7A4}
AppName=Orbit
AppVersion={#AppVersion}
AppVerName=Orbit {#AppVersion}
AppPublisher=Orbit
VersionInfoVersion={#AppVersion}
VersionInfoProductName=Orbit
VersionInfoDescription=Orbit Browser setup
DefaultDirName={autopf}\Orbit
DefaultGroupName=Orbit
DisableProgramGroupPage=yes
DisableDirPage=auto
OutputDir=..\dist
OutputBaseFilename=Orbit-Setup-{#AppVersion}
SetupIconFile=..\orbit-rust\assets\orbit.ico
UninstallDisplayIcon={app}\orbit.exe
UninstallDisplayName=Orbit
WizardStyle=modern
WizardImageFile=wizard.bmp
WizardSmallImageFile=wizard-small.bmp
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; installs for the current user by default (no admin prompt), or for everyone if you choose
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Shortcuts:"; Flags: unchecked

[Files]
Source: "..\orbit-rust\target\release\orbit.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\Orbit"; Filename: "{app}\orbit.exe"
Name: "{autodesktop}\Orbit"; Filename: "{app}\orbit.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\orbit.exe"; Description: "Launch Orbit"; Flags: nowait postinstall skipifsilent

[Code]
const
  WebView2Key = 'SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}';
  WebView2KeyUser = 'Software\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}';

function WebView2Installed: Boolean;
var
  v: String;
begin
  Result := RegQueryStringValue(HKLM, WebView2Key, 'pv', v) or RegQueryStringValue(HKCU, WebView2KeyUser, 'pv', v);
  if Result then
    Result := (v <> '') and (v <> '0.0.0.0');
end;

function InitializeSetup: Boolean;
var
  code: Integer;
begin
  Result := True;
  if not WebView2Installed then
    if MsgBox('Orbit needs the Microsoft Edge WebView2 Runtime. It comes with Windows 11 and up-to-date Windows 10, but it was not found on this PC.' + #13#10#13#10 + 'Open the download page now? You can install Orbit first and add the runtime afterwards.', mbConfirmation, MB_YESNO) = IDYES then
      ShellExec('open', 'https://go.microsoft.com/fwlink/p/?LinkId=2124703', '', '', SW_SHOWNORMAL, ewNoWait, code);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usPostUninstall then
    if MsgBox('Also delete your Orbit settings, saved pages and sync details from this PC?', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
      DelTree(ExpandConstant('{userappdata}\Orbit'), True, True, True);
end;
