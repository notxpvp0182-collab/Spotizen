[Setup]
AppId={{8F9C2C15-4D1B-4F3A-9C8B-7E6D5A4B3C21}
AppName=Spotizen
AppVersion=2.0.0
AppPublisher=Ahmed
DefaultDirName={autopf}\Spotizen
DefaultGroupName=Spotizen
UninstallDisplayIcon={app}\spitizen.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
SetupIconFile=windows\runner\resources\app_icon.ico
OutputDir=.
OutputBaseFilename=Spotizen-Setup

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional icons:"; Flags: unchecked

[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Spotizen"; Filename: "{app}\spitizen.exe"
Name: "{autodesktop}\Spotizen"; Filename: "{app}\spitizen.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\spitizen.exe"; Description: "Launch Spotizen"; Flags: nowait postinstall skipifsilent
