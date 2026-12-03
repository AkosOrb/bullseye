; Windows telepítő (Inno Setup). A GitHub Actions építi:
;   ISCC.exe /DAppVersion=1.0.0 /DSourceDir=...\Release /DOutDir=... lolap.iss
; Rendszergazdai jog nélkül, a felhasználó saját mappájába telepít.

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutDir
  #define OutDir "..\..\build\installer"
#endif

[Setup]
AppId={{F28DD975-8C5C-4D61-BD07-25420D091303}
AppName=Lőlap kiértékelő
AppVersion={#AppVersion}
AppVerName=Lőlap kiértékelő {#AppVersion}
AppPublisher=Lőlap kiértékelő
DefaultDirName={autopf}\Lolap kiertekelo
DefaultGroupName=Lőlap kiértékelő
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir={#OutDir}
OutputBaseFilename=Lolap-kiertekelo-Windows-telepito
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\bullseye.exe
UninstallDisplayName=Lőlap kiértékelő
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes

[Languages]
Name: "hungarian"; MessagesFile: "compiler:Languages\Hungarian.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Lőlap kiértékelő"; Filename: "{app}\bullseye.exe"
Name: "{autodesktop}\Lőlap kiértékelő"; Filename: "{app}\bullseye.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\bullseye.exe"; Description: "{cm:LaunchProgram,Lőlap kiértékelő}"; Flags: nowait postinstall skipifsilent
