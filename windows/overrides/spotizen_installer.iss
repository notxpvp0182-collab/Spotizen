[Setup]
AppId={{8F6C2B91-4E53-4B21-9A67-7C391D2045E8}
AppName=Spotizen
AppVersion=2.0.0
AppPublisher=Ahmed
DefaultDirName={autopf}\Spotizen
DefaultGroupName=Spotizen
AllowNoIcons=yes
OutputDir=..\..
OutputBaseFilename=Spotizen-Setup
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\build\windows\x64\runner\Release\spitizen.exe"; DestDir: "{app}"; DestName: "Spotizen.exe"; Flags: ignoreversion
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Excludes: "spitizen.exe"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Spotizen"; Filename: "{app}\Spotizen.exe"
Name: "{autodesktop}\Spotizen"; Filename: "{app}\Spotizen.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Spotizen.exe"; Description: "Launch Spotizen"; Flags: nowait postinstall skipifsilent
