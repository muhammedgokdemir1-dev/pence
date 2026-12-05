; Pençe kurulum sihirbazı (Inno Setup 6). Derlemek için depo kökündeki derle.ps1 dosyasını çalıştır.
#define Ad "Pençe"
#define Surum "1.0.1"
#define Adres "https://github.com/muhammedgokdemir1-dev/pence"

[Setup]
AppId={{6C1F4B2E-93A7-4D55-8E0B-7A2D5C9F41E8}
AppName={#Ad}
AppVersion={#Surum}
AppPublisher=muhammedgokdemir1-dev
AppPublisherURL={#Adres}
AppSupportURL={#Adres}/issues
VersionInfoVersion={#Surum}
; Yönetici izni istemez; yalnız kurulumu yapan kullanıcıya kurulur (winget programları da öyle).
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\Pence
DisableProgramGroupPage=yes
DisableDirPage=auto
OutputDir=..\cikti
OutputBaseFilename=Pence-Kurulum-{#Surum}
SetupIconFile=..\uygulama\pence.ico
UninstallDisplayIcon={app}\Pence.exe
UninstallDisplayName={#Ad}
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
AppMutex=PenceTekOrnek
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "tr"; MessagesFile: "compiler:Languages\Turkish.isl"

[Tasks]
Name: "masaustu"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\cikti\Pence.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\uygulama\*"; DestDir: "{app}\uygulama"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#Ad}"; Filename: "{app}\Pence.exe"; AppUserModelID: "Pence.Uygulama"
Name: "{autodesktop}\{#Ad}"; Filename: "{app}\Pence.exe"; AppUserModelID: "Pence.Uygulama"; Tasks: masaustu

[Run]
Filename: "{app}\Pence.exe"; Description: "{cm:LaunchProgram,{#Ad}}"; Flags: nowait postinstall skipifsilent

[Code]
const
  Adet = 3;

var
  Sayfa: TWizardPage;
  Durumlar: array[0..2] of TNewStaticText;
  KurDugmesi, DenetleDugmesi: TNewButton;
  Not_: TNewStaticText;

function OrtamAc(Kaynak: String; Hedef: String; Boy: Cardinal): Cardinal;
  external 'ExpandEnvironmentStringsW@kernel32.dll stdcall';

function Genislet(const S: String): String;
var
  Tampon: String;
  N: Cardinal;
begin
  SetLength(Tampon, 32767);
  N := OrtamAc(S, Tampon, 32767);
  if (N > 0) and (N <= 32767) then
    Result := Copy(Tampon, 1, N - 1)
  else
    Result := S;
end;

function YoldaVar(Yol: String; const Dosya: String): Boolean;
var
  P: Integer;
  Parca: String;
begin
  Result := False;
  Yol := Yol + ';';
  repeat
    P := Pos(';', Yol);
    Parca := Trim(Copy(Yol, 1, P - 1));
    Delete(Yol, 1, P);
    StringChangeEx(Parca, '"', '', True);
    if Parca <> '' then
      if FileExists(AddBackslash(Genislet(Parca)) + Dosya) then
      begin
        Result := True;
        Exit;
      end;
  until Yol = '';
end;

// Kurulum açıkken yapılan winget kurulumları da görülsün diye PATH kayıt defterinden okunur.
function ProgramVar(const Dosya: String): Boolean;
var
  Yol: String;
begin
  Result := FileExists(ExpandConstant('{localappdata}\Microsoft\WinGet\Links\') + Dosya)
         or FileExists(ExpandConstant('{commonpf}\WinGet\Links\') + Dosya);
  if (not Result) and RegQueryStringValue(HKCU, 'Environment', 'Path', Yol) then
    Result := YoldaVar(Yol, Dosya);
  if (not Result) and RegQueryStringValue(HKLM, 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment', 'Path', Yol) then
    Result := YoldaVar(Yol, Dosya);
end;

function GerekliVar(I: Integer): Boolean;
begin
  case I of
    0: Result := ProgramVar('yt-dlp.exe');
    1: Result := ProgramVar('ffmpeg.exe') and ProgramVar('ffprobe.exe');
  else
    Result := ProgramVar('deno.exe');
  end;
end;

function GerekliAdi(I: Integer): String;
begin
  case I of
    0: Result := 'yt-dlp  (videoyu indirir)';
    1: Result := 'FFmpeg  (görüntü ve sesi işler)';
  else
    Result := 'Deno  (yt-dlp YouTube için kullanır)';
  end;
end;

function PaketKimligi(I: Integer): String;
begin
  case I of
    0: Result := 'yt-dlp.yt-dlp';
    1: Result := 'Gyan.FFmpeg';
  else
    Result := 'DenoLand.Deno';
  end;
end;

function HepsiVar: Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to Adet - 1 do
    if not GerekliVar(I) then Result := False;
end;

procedure Denetle;
var
  I: Integer;
  Tamam: Boolean;
begin
  for I := 0 to Adet - 1 do
  begin
    if GerekliVar(I) then
    begin
      Durumlar[I].Caption := '✓  ' + GerekliAdi(I) + ':  kurulu';
      Durumlar[I].Font.Color := $00307A1E;
    end else
    begin
      Durumlar[I].Caption := '✗  ' + GerekliAdi(I) + ':  EKSİK';
      Durumlar[I].Font.Color := $002020B0;
    end;
  end;
  Tamam := HepsiVar;
  KurDugmesi.Enabled := not Tamam;
  if Tamam then
    Not_.Caption := 'Her şey hazır. "Sonraki" ile devam edebilirsin.'
  else
    Not_.Caption := 'Eksikler kurulmadan devam edilemez. "Eksikleri indir ve kur" düğmesine bas. ' +
      'Siyah bir pencere açılır; soru sorarsa Y yazıp Enter''a bas. İnternet bağlantısı gerekir.';
  if WizardForm.CurPageID = Sayfa.ID then
    WizardForm.NextButton.Enabled := Tamam;
end;

function WingetVar: Boolean;
var
  Kod: Integer;
begin
  Result := Exec(ExpandConstant('{cmd}'), '/C winget --version', '', SW_HIDE, ewWaitUntilTerminated, Kod) and (Kod = 0);
end;

procedure KurTiklandi(Sender: TObject);
var
  I, Kod: Integer;
begin
  if not WingetVar then
  begin
    if MsgBox('Bu bilgisayarda Windows''un program yükleyicisi (winget) bulunamadı.' + #13#10#13#10 +
      'Microsoft Store''dan "Uygulama Yükleyicisi" kurulduktan sonra tekrar dene. Mağaza sayfası açılsın mı?',
      mbConfirmation, MB_YESNO) = IDYES then
      ShellExec('open', 'ms-windows-store://pdp/?productid=9NBLGGH4NNS1', '', '', SW_SHOWNORMAL, ewNoWait, Kod);
    Exit;
  end;
  KurDugmesi.Enabled := False;
  DenetleDugmesi.Enabled := False;
  WizardForm.NextButton.Enabled := False;
  WizardForm.BackButton.Enabled := False;
  try
    // Sırayla kurulur ve her adımdan önce yeniden bakılır (biri diğerini de getirebilir).
    for I := 0 to Adet - 1 do
      if not GerekliVar(I) then
      begin
        Not_.Caption := GerekliAdi(I) + ' indiriliyor ve kuruluyor, açılan pencereyi bekle...';
        Not_.Update;
        Exec(ExpandConstant('{cmd}'), '/C winget install --id ' + PaketKimligi(I) + ' --exact --source winget || pause',
          '', SW_SHOWNORMAL, ewWaitUntilTerminated, Kod);
      end;
  finally
    DenetleDugmesi.Enabled := True;
    WizardForm.BackButton.Enabled := True;
    Denetle;
  end;
  if not HepsiVar then
    MsgBox('Bazı programlar hâlâ eksik. İnternet bağlantını kontrol edip tekrar dene.', mbError, MB_OK);
end;

procedure DenetleTiklandi(Sender: TObject);
begin
  Denetle;
end;

procedure InitializeWizard;
var
  I: Integer;
  Aciklama: TNewStaticText;
begin
  Sayfa := CreateCustomPage(wpSelectTasks, 'Gerekli programlar',
    'Pençe bu üç ücretsiz program olmadan çalışmaz.');

  Aciklama := TNewStaticText.Create(Sayfa);
  Aciklama.Parent := Sayfa.Surface;
  Aciklama.AutoSize := False;
  Aciklama.WordWrap := True;
  Aciklama.SetBounds(0, 0, Sayfa.SurfaceWidth, ScaleY(34));
  Aciklama.Caption := 'Eksik olanlar Windows''un kendi program yükleyicisi (winget) ile resmî kaynaklarından indirilir.';

  for I := 0 to Adet - 1 do
  begin
    Durumlar[I] := TNewStaticText.Create(Sayfa);
    Durumlar[I].Parent := Sayfa.Surface;
    Durumlar[I].Left := ScaleX(4);
    Durumlar[I].Top := ScaleY(46 + I * 26);
  end;

  KurDugmesi := TNewButton.Create(Sayfa);
  KurDugmesi.Parent := Sayfa.Surface;
  KurDugmesi.SetBounds(0, ScaleY(132), ScaleX(180), ScaleY(28));
  KurDugmesi.Caption := 'Eksikleri indir ve kur';
  KurDugmesi.OnClick := @KurTiklandi;

  DenetleDugmesi := TNewButton.Create(Sayfa);
  DenetleDugmesi.Parent := Sayfa.Surface;
  DenetleDugmesi.SetBounds(ScaleX(190), ScaleY(132), ScaleX(120), ScaleY(28));
  DenetleDugmesi.Caption := 'Yeniden denetle';
  DenetleDugmesi.OnClick := @DenetleTiklandi;

  Not_ := TNewStaticText.Create(Sayfa);
  Not_.Parent := Sayfa.Surface;
  Not_.AutoSize := False;
  Not_.WordWrap := True;
  Not_.SetBounds(0, ScaleY(172), Sayfa.SurfaceWidth, ScaleY(60));
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if CurPageID = Sayfa.ID then Denetle;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if CurPageID = Sayfa.ID then
  begin
    Result := HepsiVar;
    if not Result then Denetle;
  end;
end;

// Sessiz kurulumda sihirbaz sayfaları atlanır; şart burada da aranır.
function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if not HepsiVar then
    Result := 'Gerekli programlar (yt-dlp, FFmpeg, Deno) kurulu değil. Kurulum devam edemez.';
end;

procedure CurUninstallStepChanged(Adim: TUninstallStep);
var
  Veri: String;
begin
  if Adim = usPostUninstall then
  begin
    Veri := ExpandConstant('{localappdata}\Pence');
    if DirExists(Veri) and (not UninstallSilent) then
      if MsgBox('Pençe''nin geçmişi, favorileri ve küçük resimleri de silinsin mi?' + #13#10 +
        '(İndirdiğin videolara dokunulmaz.)', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
        DelTree(Veri, True, True, True);
  end;
end;
