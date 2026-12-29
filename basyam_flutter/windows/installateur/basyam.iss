; Installateur Windows de Basyam (Inno Setup 6)
#ifndef Version
  #define Version "2.2.0"
#endif
#define Source "..\..\build\windows\x64\runner\Release"

[Setup]
AppId={{6E0B0B5E-6B2C-4E0B-9C0E-BA57A3B0F226}
AppName=Basyam
AppVersion={#Version}
AppPublisher=ELITE IT
DefaultDirName={autopf}\Basyam
DefaultGroupName=Basyam
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir=..\..\build\installateur
OutputBaseFilename=Basyam-v{#Version}-windows-x64-installateur
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\basyam.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
AppMutex=Local\bf.eliteit.basyam
ChangesAssociations=yes

[Languages]
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "bureau"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
Source: "..\..\build\MicrosoftEdgeWebview2Setup.exe"; DestDir: "{tmp}"; Flags: deleteafterinstall; Check: WebView2Absent

[Icons]
Name: "{group}\Basyam"; Filename: "{app}\basyam.exe"
Name: "{group}\Basyam (onglet privé)"; Filename: "{app}\basyam.exe"; Parameters: "--private-window"
Name: "{autodesktop}\Basyam"; Filename: "{app}\basyam.exe"; Tasks: bureau

[Registry]
; Permet de choisir Basyam dans Paramètres > Applications par défaut
Root: HKA; Subkey: "Software\RegisteredApplications"; ValueType: string; ValueName: "Basyam"; ValueData: "Software\Clients\StartMenuInternet\Basyam\Capabilities"; Flags: uninsdeletevalue
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\Basyam"; ValueType: string; ValueData: "Basyam"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\Basyam\DefaultIcon"; ValueType: string; ValueData: "{app}\basyam.exe,0"
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\Basyam\shell\open\command"; ValueType: string; ValueData: """{app}\basyam.exe"""
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\Basyam\Capabilities"; ValueType: string; ValueName: "ApplicationName"; ValueData: "Basyam"
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\Basyam\Capabilities"; ValueType: string; ValueName: "ApplicationDescription"; ValueData: "Navigateur souverain du Burkina Faso"
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\Basyam\Capabilities"; ValueType: string; ValueName: "ApplicationIcon"; ValueData: "{app}\basyam.exe,0"
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\Basyam\Capabilities\URLAssociations"; ValueType: string; ValueName: "http"; ValueData: "BasyamURL"
Root: HKA; Subkey: "Software\Clients\StartMenuInternet\Basyam\Capabilities\URLAssociations"; ValueType: string; ValueName: "https"; ValueData: "BasyamURL"
Root: HKA; Subkey: "Software\Classes\BasyamURL"; ValueType: string; ValueData: "Page web"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\BasyamURL"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\BasyamURL\DefaultIcon"; ValueType: string; ValueData: "{app}\basyam.exe,0"
Root: HKA; Subkey: "Software\Classes\BasyamURL\shell\open\command"; ValueType: string; ValueData: """{app}\basyam.exe"" ""%1"""

[Run]
Filename: "{tmp}\MicrosoftEdgeWebview2Setup.exe"; Parameters: "/silent /install"; StatusMsg: "Installation du moteur web Microsoft WebView2..."; Check: WebView2Absent
Filename: "{app}\basyam.exe"; Description: "{cm:LaunchProgram,Basyam}"; Flags: nowait postinstall skipifsilent

[Code]
const
  Cle = 'Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}';

function WebView2Absent: Boolean;
var V: String;
begin
  Result := not ((RegQueryStringValue(HKLM, 'SOFTWARE\WOW6432Node\' + Cle, 'pv', V) and (V <> '') and (V <> '0.0.0.0'))
    or (RegQueryStringValue(HKCU, 'Software\' + Cle, 'pv', V) and (V <> '') and (V <> '0.0.0.0')));
end;
