; Robyne — Windows installer (Inno Setup 6).
;
; Built by tool/build_windows_installer.ps1, which passes the release folder
; and the version from pubspec.yaml:
;
;   ISCC.exe /DSourceDir=<build\windows\x64\runner\Release>
;            /DOutputDir=<build\windows\installer>
;            /DAppVersion=<1.1.0> /DAppBuild=<3>
;            windows\installer\robyne.iss
;
; The defaults below exist so the script also compiles from the IDE after a
; plain `flutter build windows --release`.

#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\build\windows\installer"
#endif
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef AppBuild
  #define AppBuild "0"
#endif

#define AppName "Robyne"
#define AppExeName "robyne.exe"

[Setup]
; A fixed AppId is what makes the next release an upgrade of this one. Change
; it and Windows installs a second copy beside the first, both with their own
; uninstall entries, both fighting over the same %APPDATA% data.
;
; It must never change again once a build has shipped.
AppId={{D7775A51-3E29-4700-9E20-5660D4B7BC35}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=taxueqinyin
AppPublisherURL=https://github.com/taxueqinyin/robyne
AppSupportURL=https://github.com/taxueqinyin/robyne/issues
AppUpdatesURL=https://github.com/taxueqinyin/robyne/releases
VersionInfoVersion={#AppVersion}.{#AppBuild}
VersionInfoProductName={#AppName}
VersionInfoProductVersion={#AppVersion}
VersionInfoDescription={#AppName} Setup
DefaultDirName={autopf}\{#AppName}

; Per-user install: no UAC prompt, no administrator needed, and the app keeps
; its own state in %APPDATA%\com.robyne\robyne either way. {autopf} resolves to
; %LOCALAPPDATA%\Programs here, the same place VS Code and Discord install to.
; `PrivilegesRequired=admin` would buy nothing except a consent dialog.
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

; Start Menu: one shortcut straight into Programs, no wrapper folder. A single
; app in a folder of its own is an extra click for nothing, and search finds
; it either way. DisableProgramGroupPage hides the page that would ask for a
; folder name.
DisableProgramGroupPage=yes
UninstallDisplayName={#AppName}
UninstallDisplayIcon={app}\{#AppExeName}

OutputDir={#OutputDir}
OutputBaseFilename=Robyne-Setup-{#AppVersion}
SetupIconFile=..\runner\resources\app_icon.ico
; No `LicenseFile`: MIT is a notice, not an agreement, so the notice ships in
; the install folder (see [Files]) instead of adding an "I accept" page.

; LZMA2/max on a Flutter release folder (mostly DLLs and the AOT snapshot)
; roughly halves it. Solid compression means the whole payload is unpacked as
; one stream, which is also why installing is a single "Extracting files..."
; step rather than per-file progress.
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ShowLanguageDialog=auto

; Restart Manager is the fallback for a locked file. It cannot close Robyne
; itself (see [Code]: the tray keeps the process alive through a close
; request), so it is PrepareToInstall that ends the app. Either way Setup does
; not relaunch it behind the user's back.
CloseApplications=yes
RestartApplications=no

; %TEMP%\Setup Log <date> #NNN.txt, so a failed install on a user's machine
; can be diagnosed from a file instead of from memory.
SetupLogging=yes

[Languages]
; English is the fallback for every message the Chinese file does not
; translate; see ChineseSimplified.isl.
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; The Flutter release folder is self-contained: the exe, its DLLs, data\ and
; the AOT snapshot. Anything beside them in that folder (a stale .pdb, a .ilk
; from a local debug build) is not part of what runs.
Source: "{#SourceDir}\*"; DestDir: "{app}"; Excludes: "*.pdb,*.ilk,*.exp,*.lib"; Flags: ignoreversion recursesubdirs createallsubdirs
; MIT asks for the notice to travel with copies of the software, so it is
; installed next to the exe. It is a licence notice, not an agreement to
; click through: no LicenseFile page, one less screen to get past.
Source: "..\..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{autoprograms}\{cm:UninstallProgram,{#AppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

; No [UninstallDelete]. The library, playlists, plugins, themes, downloads and
; cached audio all live in %APPDATA%\com.robyne\robyne, which the installer
; never touches. An uninstall that deleted them would be silently destroying
; the user's library; one that leaves them costs a few MB and means a
; reinstall picks up exactly where the uninstall left off.

[CustomMessages]
; Fallbacks for anything the language files do not translate.
RobyneIsRunning=Robyne is currently running. Setup has to close it before it can replace its files.%n%nClose Robyne and continue?
RobyneStillRunning=Robyne could not be closed. Close it yourself, then run Setup again.

[Code]
const
  AppExeName = 'robyne.exe';

function IsAppRunning: Boolean;
var
  ExitCode: Integer;
begin
  // tasklist piped through find: find exits 0 when the image is listed and 1
  // when it is not, which is the cheapest process check Pascal Script can do.
  Exec(
    ExpandConstant('{cmd}'),
    '/C tasklist /FI "IMAGENAME eq ' + AppExeName + '" /NH | find /I "' + AppExeName + '" > NUL',
    '', SW_HIDE, ewWaitUntilTerminated, ExitCode);
  Result := ExitCode = 0;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Attempt: Integer;
  ExitCode: Integer;
begin
  Result := '';
  if not IsAppRunning then
    Exit;
  // Robyne lives in the tray: its close button only hides the window, so
  // Restart Manager's polite request is ignored and Setup stops at an
  // Abort/Retry/Ignore prompt about files in use - which a silent install
  // answers with Abort. Ask (or, when silent, just do it) and close the app
  // ourselves before Setup replaces the exe.
  if not WizardSilent then
  begin
    if MsgBox(CustomMessage('RobyneIsRunning'), mbConfirmation, MB_OKCANCEL) <> IDOK then
    begin
      Result := CustomMessage('RobyneStillRunning');
      Exit;
    end;
  end;
  Exec(
    ExpandConstant('{sys}\taskkill.exe'),
    '/F /IM ' + AppExeName,
    '', SW_HIDE, ewWaitUntilTerminated, ExitCode);
  // The exe releases its file handles as it dies; give it a moment.
  for Attempt := 1 to 20 do
  begin
    if not IsAppRunning then
      Exit;
    Sleep(150);
  end;
  Result := CustomMessage('RobyneStillRunning');
end;
