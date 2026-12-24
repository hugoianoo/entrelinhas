; Instalador do Entrelinhas para Windows (Inno Setup).
; O GitHub gera este instalador sozinho a cada versão nova. O diário fica em outra pasta e não é tocado.
#ifndef Versao
  #define Versao "0"
#endif

[Setup]
AppId={{B5A1D0C4-52E7-4C0B-8F39-6E2A7D9C1F48}
AppName=Entrelinhas
AppVersion=1.0.{#Versao}
AppPublisher=Hugo
DefaultDirName={localappdata}\Programs\Entrelinhas
DefaultGroupName=Entrelinhas
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\saida
OutputBaseFilename=Entrelinhas-Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
CloseApplications=force
RestartApplications=no
UninstallDisplayIcon={app}\Entrelinhas.exe
WizardStyle=modern

[Languages]
Name: "pt"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Tasks]
Name: "atalho"; Description: "Criar atalho na Área de Trabalho"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Entrelinhas"; Filename: "{app}\Entrelinhas.exe"
Name: "{userdesktop}\Entrelinhas"; Filename: "{app}\Entrelinhas.exe"; Tasks: atalho

[Run]
Filename: "{app}\Entrelinhas.exe"; Description: "Abrir o Entrelinhas"; Flags: nowait postinstall skipifsilent
Filename: "{app}\Entrelinhas.exe"; Flags: nowait; Check: WizardSilent
