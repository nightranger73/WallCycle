unit uUpdater;

{$mode objfpc}{$H+}

interface

uses
  {$IFDEF WINDOWS}
  Windows, ShellAPI,
  {$ENDIF}
  Classes, SysUtils, StrUtils, Math, DateUtils, SyncObjs, Process, FileUtil,
  fpjson, jsonparser,
  Forms, Controls, StdCtrls, ComCtrls, ExtCtrls, Dialogs, Graphics, LCLIntf,
  uConfig;

const
  {$I version.inc}
  GITHUB_REPO_OWNER = 'nightranger73';
  GITHUB_REPO_NAME  = 'WallCycle';
  GITHUB_LATEST_RELEASE_API = 'https://api.github.com/repos/nightranger73/WallCycle/releases/latest';
  GITHUB_RELEASES_PAGE_URL  = 'https://github.com/nightranger73/WallCycle/releases/latest';

type
  TGitHubReleaseInfo = record
    Valid: Boolean;
    TagName: string;
    Version: string;
    ReleaseName: string;
    ReleaseNotes: string;
    HtmlUrl: string;
    PublishedAt: string;
    WinInstallerName: string;
    WinInstallerUrl: string;
    WinInstallerSize: Int64;
    Sha256SumsUrl: string;
  end;

  TUpdateCheckResult = record
    Success: Boolean;
    UpdateAvailable: Boolean;
    LocalVersion: string;
    BuildChannel: string;
    ErrorMessage: string;
    Release: TGitHubReleaseInfo;
  end;

  TUpdateDialogOutcome = (
    udoLater,
    udoSkipVersion,
    udoOpenRelease,
    udoInstallStarted
  );

  TUpdateCheckThread = class(TThread)
  private
    FLock: TCriticalSection;
    FManualCheck: Boolean;
    FRunning: Boolean;
    FFinished: Boolean;
    FResult: TUpdateCheckResult;
  protected
    procedure Execute; override;
  public
    constructor Create(AManualCheck: Boolean);
    destructor Destroy; override;
    function IsRunning: Boolean;
    function ConsumeResult(out Res: TUpdateCheckResult; out IsManual: Boolean): Boolean;
  end;

function GetAppVersionString: string;
function GetAppBuildChannel: string;
function GetAppVersionDisplay: string;
function NormalizeVersionTag(const RawVer: string): string;
function CompareSemVer(const LocalVer, RemoteVer: string): Integer;
function IsAllowedGitHubDownloadUrl(const Url: string): Boolean;
function ComputeFileSHA256(const FilePath: string; out HexHash: string): Boolean;
function CheckForGitHubUpdateSync(AbortThread: TThread = nil): TUpdateCheckResult;
function ShowUpdateAvailableDialog(OwnerForm: TForm;
  const CheckRes: TUpdateCheckResult): TUpdateDialogOutcome;

implementation

type
  TThreadAccess = class(TThread);

function IsThreadAborted(T: TThread): Boolean; inline;
begin
  Result := (T <> nil) and TThreadAccess(T).Terminated;
end;

var
  GVersionResolved: Boolean = False;
  GCachedAppVersion: string = '';
  GCachedBuildChannel: string = '';

{$IFDEF LINUX}
function RunQuickVersionCmd(const ExeName: string; const Params: array of string;
  out OutStr: string): Boolean;
var
  ExePath: string;
  P: TProcess;
  MS: TMemoryStream;
  Buf: array[0..511] of Byte;
  BytesRead, I: Integer;
  StartTick: QWord;
begin
  Result := False;
  OutStr := '';
  ExePath := FindDefaultExecutablePath(ExeName);
  if ExePath = '' then Exit;

  P := TProcess.Create(nil);
  MS := TMemoryStream.Create;
  try
    P.Executable := ExePath;
    for I := Low(Params) to High(Params) do
      P.Parameters.Add(Params[I]);
    P.Options := [poUsePipes, poNoConsole];
    try
      P.Execute;
    except
      Exit;
    end;

    StartTick := GetTickCount64;
    while P.Running or (P.Output.NumBytesAvailable > 0) do
    begin
      if P.Output.NumBytesAvailable > 0 then
      begin
        BytesRead := P.Output.Read(Buf[0], SizeOf(Buf));
        if BytesRead > 0 then
          MS.WriteBuffer(Buf[0], BytesRead);
      end
      else
      begin
        if (GetTickCount64 - StartTick) > 2000 then
        begin
          try
            P.Terminate(1);
          except
          end;
          Exit;
        end;
        Sleep(10);
      end;
    end;

    if (P.ExitStatus = 0) and (MS.Size > 0) then
    begin
      SetLength(OutStr, MS.Size);
      MS.Position := 0;
      MS.ReadBuffer(OutStr[1], MS.Size);
      OutStr := Trim(OutStr);
      Result := (OutStr <> '');
    end;
  finally
    MS.Free;
    P.Free;
  end;
end;

function CleanLinuxPkgVersion(const RawPkgVer: string): string;
var
  ColonPos, DashPos: Integer;
begin
  Result := Trim(RawPkgVer);
  // Strip Debian/RPM epoch prefix (e.g. "1:0.3.0-1" -> "0.3.0-1")
  ColonPos := Pos(':', Result);
  if ColonPos > 0 then
    Delete(Result, 1, ColonPos);
  // Strip distro packaging revision suffix (e.g. "0.3.0-1" -> "0.3.0")
  DashPos := Pos('-', Result);
  if DashPos > 0 then
    Result := Copy(Result, 1, DashPos - 1);
  Result := NormalizeVersionTag(Result);
end;

function TryReadVersionFile(const FilePath: string; out Ver, Chan: string): Boolean;
var
  SL: TStringList;
begin
  Result := False;
  Ver := '';
  Chan := '';
  if (FilePath = '') or (not FileExists(FilePath)) then Exit;
  SL := TStringList.Create;
  try
    try
      SL.LoadFromFile(FilePath);
      if SL.Count >= 1 then
        Ver := NormalizeVersionTag(Trim(SL[0]));
      if SL.Count >= 2 then
        Chan := Trim(SL[1]);
      Result := (Ver <> '') and (not SameText(Ver, '0.0.0-dev')) and (Ver[1] in ['0'..'9']);
    except
      Result := False;
    end;
  finally
    SL.Free;
  end;
end;
{$ENDIF}

procedure EnsureVersionResolved;
{$IFDEF LINUX}
var
  ExeDir, RelVerFile, DetVer, DetChan, RawOut: string;
  SpPos: Integer;
{$ENDIF}
begin
  if GVersionResolved then Exit;
  GVersionResolved := True;

  GCachedAppVersion := Trim(APP_VERSION);
  if GCachedAppVersion = '' then
    GCachedAppVersion := '0.0.0-dev';

  GCachedBuildChannel := Trim(APP_BUILD_CHANNEL);
  if GCachedBuildChannel = '' then
    GCachedBuildChannel := 'dev';

  {$IFDEF LINUX}
  if SameText(GCachedAppVersion, '0.0.0-dev') then
  begin
    ExeDir := ExcludeTrailingPathDelimiter(ExtractFileDir(ParamStr(0)));
    RelVerFile := ExpandFileName(ExeDir + '/../share/wallcycle/VERSION');
    if TryReadVersionFile(RelVerFile, DetVer, DetChan) or
       TryReadVersionFile('/usr/share/wallcycle/VERSION', DetVer, DetChan) then
    begin
      GCachedAppVersion := DetVer;
      if DetChan <> '' then
        GCachedBuildChannel := DetChan
      else
        GCachedBuildChannel := 'linux-pkg';
      Exit;
    end;

    // Fallback for system-installed packages (/usr/bin/wallcycle) compiled without version.inc
    if SameText(ExeDir, '/usr/bin') or SameText(ExeDir, '/usr/local/bin') or SameText(ExeDir, '/bin') then
    begin
      if RunQuickVersionCmd('dpkg-query', ['-W', '-f=${Version}', 'wallcycle'], RawOut) then
      begin
        DetVer := CleanLinuxPkgVersion(RawOut);
        if (DetVer <> '') and (DetVer[1] in ['0'..'9']) then
        begin
          GCachedAppVersion := DetVer;
          GCachedBuildChannel := 'deb';
          Exit;
        end;
      end;

      if RunQuickVersionCmd('rpm', ['-q', '--qf', '%{VERSION}', 'wallcycle'], RawOut) then
      begin
        DetVer := CleanLinuxPkgVersion(RawOut);
        if (DetVer <> '') and (DetVer[1] in ['0'..'9']) then
        begin
          GCachedAppVersion := DetVer;
          GCachedBuildChannel := 'rpm';
          Exit;
        end;
      end;

      if RunQuickVersionCmd('pacman', ['-Q', 'wallcycle-git'], RawOut) then
      begin
        SpPos := Pos(' ', RawOut);
        if SpPos > 0 then
        begin
          DetVer := CleanLinuxPkgVersion(Copy(RawOut, SpPos + 1, Length(RawOut)));
          if DetVer <> '' then
          begin
            GCachedAppVersion := DetVer;
            GCachedBuildChannel := 'aur-git';
            Exit;
          end;
        end;
      end
      else if RunQuickVersionCmd('pacman', ['-Q', 'wallcycle'], RawOut) then
      begin
        SpPos := Pos(' ', RawOut);
        if SpPos > 0 then
        begin
          DetVer := CleanLinuxPkgVersion(Copy(RawOut, SpPos + 1, Length(RawOut)));
          if DetVer <> '' then
          begin
            GCachedAppVersion := DetVer;
            GCachedBuildChannel := 'arch';
            Exit;
          end;
        end;
      end;
    end;
  end;
  {$ENDIF}
end;

function GetAppVersionString: string;
begin
  EnsureVersionResolved;
  Result := GCachedAppVersion;
end;

function GetAppBuildChannel: string;
begin
  EnsureVersionResolved;
  Result := GCachedBuildChannel;
end;

function GetAppVersionDisplay: string;
var
  Ver, Chan: string;
begin
  Ver := GetAppVersionString;
  Chan := GetAppBuildChannel;
  if (Chan <> '') and (not SameText(Chan, 'release')) then
    Result := Ver + ' (' + Chan + ')'
  else
    Result := Ver;
end;

function NormalizeVersionTag(const RawVer: string): string;
begin
  Result := Trim(RawVer);
  if (Length(Result) > 1) and ((Result[1] = 'v') or (Result[1] = 'V')) and
     (Result[2] in ['0'..'9']) then
    Delete(Result, 1, 1);
end;

procedure ParseSemVerParts(const RawVer: string; out Maj, Min, Pat: Integer;
  out HasPrereleaseDash: Boolean);
var
  S, Core, Token: string;
  DashPos, PlusPos, DotPos, PartIdx, Val, Code: Integer;
begin
  Maj := 0;
  Min := 0;
  Pat := 0;
  HasPrereleaseDash := False;

  S := NormalizeVersionTag(RawVer);
  if S = '' then Exit;

  PlusPos := Pos('+', S);
  if PlusPos > 0 then
    S := Copy(S, 1, PlusPos - 1);

  DashPos := Pos('-', S);
  if DashPos > 0 then
  begin
    HasPrereleaseDash := True;
    Core := Copy(S, 1, DashPos - 1);
  end
  else
    Core := S;

  PartIdx := 0;
  while (Core <> '') and (PartIdx < 3) do
  begin
    DotPos := Pos('.', Core);
    if DotPos > 0 then
    begin
      Token := Copy(Core, 1, DotPos - 1);
      Delete(Core, 1, DotPos);
    end
    else
    begin
      Token := Core;
      Core := '';
    end;

    // Stop cleanly at VCS suffix segments like ".r142.ga1b2c3d"
    if (Token = '') or not (Token[1] in ['0'..'9']) then
      Break;

    System.Val(Token, Val, Code);
    if Code <> 0 then
      Break;

    case PartIdx of
      0: Maj := Val;
      1: Min := Val;
      2: Pat := Val;
    end;
    Inc(PartIdx);
  end;
end;

function CompareSemVer(const LocalVer, RemoteVer: string): Integer;
var
  LMaj, LMin, LPat, RMaj, RMin, RPat: Integer;
  LPre, RPre: Boolean;
begin
  ParseSemVerParts(LocalVer, LMaj, LMin, LPat, LPre);
  ParseSemVerParts(RemoteVer, RMaj, RMin, RPat, RPre);

  if RMaj <> LMaj then
  begin
    if RMaj > LMaj then Exit(1) else Exit(-1);
  end;
  if RMin <> LMin then
  begin
    if RMin > LMin then Exit(1) else Exit(-1);
  end;
  if RPat <> LPat then
  begin
    if RPat > LPat then Exit(1) else Exit(-1);
  end;

  // Same Major.Minor.Patch: stable remote release is newer than a local pre-release (e.g. 0.3.0-rc1 -> 0.3.0)
  if LPre and (not RPre) then
    Exit(1);
  if (not LPre) and RPre then
    Exit(-1);

  Result := 0;
end;

function IsAllowedGitHubReleasePageUrl(const Url: string): Boolean;
var
  Clean, Rest, HostPart, PathPart: string;
  CutPos, I: Integer;
begin
  Result := False;
  Clean := Trim(Url);
  if Length(Clean) < 20 then Exit;

  for I := 1 to Length(Clean) do
    if (Ord(Clean[I]) <= 32) or (Clean[I] = '\') then Exit;

  if not SameText(Copy(Clean, 1, 8), 'https://') then Exit;
  Rest := Copy(Clean, 9, Length(Clean));

  CutPos := Length(Rest) + 1;
  for I := 1 to Length(Rest) do
    if Rest[I] in ['/', '?', '#'] then
    begin
      CutPos := I;
      Break;
    end;

  HostPart := LowerCase(Copy(Rest, 1, CutPos - 1));
  if HostPart <> 'github.com' then Exit;

  if CutPos > Length(Rest) then Exit;
  PathPart := Copy(Rest, CutPos, Length(Rest));
  Result :=
    SameText(PathPart, '/nightranger73/WallCycle') or
    AnsiStartsText('/nightranger73/WallCycle/', PathPart);
end;

function IsAllowedGitHubDownloadUrl(const Url: string): Boolean;
var
  Clean, Rest, HostPart, PathPart: string;
  CutPos, I: Integer;
begin
  Result := False;
  Clean := Trim(Url);
  if Length(Clean) < 12 then Exit;

  for I := 1 to Length(Clean) do
    if (Ord(Clean[I]) <= 32) or (Clean[I] = '\') then Exit;

  if not SameText(Copy(Clean, 1, 8), 'https://') then Exit;
  Rest := Copy(Clean, 9, Length(Clean));

  CutPos := Length(Rest) + 1;
  for I := 1 to Length(Rest) do
    if Rest[I] in ['/', '?', '#'] then
    begin
      CutPos := I;
      Break;
    end;

  HostPart := LowerCase(Copy(Rest, 1, CutPos - 1));
  if (HostPart = '') or (Pos('@', HostPart) > 0) or (Pos(':', HostPart) > 0) or
     (Pos('..', HostPart) > 0) or (HostPart[1] = '.') or (HostPart[Length(HostPart)] = '.') then
    Exit;

  for I := 1 to Length(HostPart) do
    if not (HostPart[I] in ['a'..'z', '0'..'9', '.', '-']) then
      Exit;

  if CutPos <= Length(Rest) then
    PathPart := Copy(Rest, CutPos, Length(Rest))
  else
    PathPart := '';

  if HostPart = 'github.com' then
    Exit(AnsiStartsText('/nightranger73/WallCycle/', PathPart));

  if HostPart = 'api.github.com' then
    Exit(AnsiStartsText('/repos/nightranger73/WallCycle/', PathPart));

  Result :=
    (HostPart = 'objects.githubusercontent.com') or
    (HostPart = 'release-assets.githubusercontent.com') or
    (HostPart = 'github-releases.githubusercontent.com') or
    AnsiEndsText('.githubusercontent.com', HostPart);
end;

function SanitizeAssetFileName(const RawName: string): string;
var
  Base: string;
  I: Integer;
  Ch: Char;
begin
  Base := ExtractFileName(RawName);
  Result := '';
  for I := 1 to Length(Base) do
  begin
    Ch := Base[I];
    if Ch in ['a'..'z', 'A'..'Z', '0'..'9', '.', '-', '_'] then
      Result := Result + Ch;
  end;
  while (Length(Result) > 0) and (Result[1] = '.') do
    Delete(Result, 1, 1);
  if (Result = '') or (Result = '.') or (Result = '..') then
    Result := 'WallCycle-Setup-x64.exe';
end;

function ResolveUpdaterCurlExecutable: string;
{$IFDEF WINDOWS}
var
  SysDirBuf: array[0..MAX_PATH] of WideChar;
  SysDirLen: UINT;
  SysRoot, SysCurl: string;
{$ENDIF}
begin
  Result := '';
  {$IFDEF WINDOWS}
  FillChar(SysDirBuf, SizeOf(SysDirBuf), 0);
  SysDirLen := GetSystemDirectoryW(@SysDirBuf[0], MAX_PATH);
  if (SysDirLen > 0) and (SysDirLen < MAX_PATH) then
    SysCurl := IncludeTrailingPathDelimiter(UTF8Encode(UnicodeString(PWideChar(@SysDirBuf[0])))) + 'curl.exe'
  else
  begin
    SysRoot := SysUtils.GetEnvironmentVariable('SystemRoot');
    if SysRoot = '' then SysRoot := 'C:\Windows';
    SysCurl := IncludeTrailingPathDelimiter(SysRoot) + 'System32\curl.exe';
  end;
  if FileExists(SysCurl) then
    Exit(SysCurl);
  {$ENDIF}
  Result := FindDefaultExecutablePath('curl');
end;

function RunCurlCaptureText(const Url: string; const ExtraHeaders: array of string;
  TimeoutSec: Integer; out BodyText, ErrMsg: string; AbortThread: TThread = nil): Boolean;
var
  CurlExe: string;
  P: TProcess;
  MS: TMemoryStream;
  Buf: array[0..4095] of Byte;
  BytesRead, I: Integer;
begin
  Result := False;
  BodyText := '';
  ErrMsg := '';

  if not IsAllowedGitHubDownloadUrl(Url) then
  begin
    ErrMsg := 'Blocked unexpected update URL: ' + Url;
    Exit;
  end;

  CurlExe := ResolveUpdaterCurlExecutable;
  if CurlExe = '' then
  begin
    ErrMsg := 'curl executable was not found on this system.';
    Exit;
  end;

  P := TProcess.Create(nil);
  MS := TMemoryStream.Create;
  try
    P.Executable := CurlExe;
    P.Parameters.Add('-fsSL');
    P.Parameters.Add('--proto');
    P.Parameters.Add('=https');
    P.Parameters.Add('--proto-redir');
    P.Parameters.Add('=https');
    P.Parameters.Add('--connect-timeout');
    P.Parameters.Add('10');
    P.Parameters.Add('--max-time');
    P.Parameters.Add(IntToStr(Max(10, TimeoutSec)));
    P.Parameters.Add('-A');
    P.Parameters.Add('WallCycle/' + GetAppVersionString);
    for I := Low(ExtraHeaders) to High(ExtraHeaders) do
    begin
      if Trim(ExtraHeaders[I]) <> '' then
      begin
        P.Parameters.Add('-H');
        P.Parameters.Add(ExtraHeaders[I]);
      end;
    end;
    P.Parameters.Add('--');
    P.Parameters.Add(Url);
    P.Options := [poUsePipes, poNoConsole];
    try
      P.Execute;
    except
      on E: Exception do
      begin
        ErrMsg := 'Failed to run curl: ' + E.Message;
        Exit;
      end;
    end;

    while P.Running or (P.Output.NumBytesAvailable > 0) or
          ((P.Stderr <> nil) and (P.Stderr.NumBytesAvailable > 0)) do
    begin
      if IsThreadAborted(AbortThread) then
      begin
        try
          P.Terminate(1);
        except
        end;
        ErrMsg := 'Cancelled';
        Exit;
      end;
      if (P.Stderr <> nil) and (P.Stderr.NumBytesAvailable > 0) then
        P.Stderr.Read(Buf[0], SizeOf(Buf));
      if P.Output.NumBytesAvailable > 0 then
      begin
        BytesRead := P.Output.Read(Buf[0], SizeOf(Buf));
        if BytesRead > 0 then
        begin
          if MS.Size + BytesRead > 2 * 1024 * 1024 then
          begin
            try
              P.Terminate(1);
            except
            end;
            ErrMsg := 'GitHub response exceeded maximum allowed size.';
            Exit;
          end;
          MS.WriteBuffer(Buf[0], BytesRead);
        end;
      end
      else
        Sleep(15);
    end;

    while P.Output.NumBytesAvailable > 0 do
    begin
      BytesRead := P.Output.Read(Buf[0], SizeOf(Buf));
      if BytesRead > 0 then
        MS.WriteBuffer(Buf[0], BytesRead);
    end;

    if P.ExitStatus <> 0 then
    begin
      ErrMsg := Format('GitHub request failed (curl exit code %d).', [P.ExitStatus]);
      Exit;
    end;

    if MS.Size > 0 then
    begin
      SetLength(BodyText, MS.Size);
      MS.Position := 0;
      MS.ReadBuffer(BodyText[1], MS.Size);
    end;
    Result := True;
  finally
    MS.Free;
    P.Free;
  end;
end;

function RunCurlDownloadToFile(const Url, DestPath: string; TimeoutSec: Integer;
  out ErrMsg: string; AbortThread: TThread = nil): Boolean;
var
  CurlExe, Dir: string;
  P: TProcess;
begin
  Result := False;
  ErrMsg := '';

  if not IsAllowedGitHubDownloadUrl(Url) then
  begin
    ErrMsg := 'Blocked unexpected download URL.';
    Exit;
  end;

  CurlExe := ResolveUpdaterCurlExecutable;
  if CurlExe = '' then
  begin
    ErrMsg := 'curl executable was not found on this system.';
    Exit;
  end;

  Dir := ExtractFileDir(DestPath);
  if (Dir <> '') and (not DirectoryExists(Dir)) then
    ForceDirectories(Dir);

  if FileExists(DestPath) then
    SysUtils.DeleteFile(DestPath);

  P := TProcess.Create(nil);
  try
    P.Executable := CurlExe;
    P.Parameters.Add('-fsSL');
    P.Parameters.Add('--proto');
    P.Parameters.Add('=https');
    P.Parameters.Add('--proto-redir');
    P.Parameters.Add('=https');
    P.Parameters.Add('--connect-timeout');
    P.Parameters.Add('15');
    P.Parameters.Add('--max-time');
    P.Parameters.Add(IntToStr(Max(30, TimeoutSec)));
    P.Parameters.Add('-A');
    P.Parameters.Add('WallCycle/' + GetAppVersionString);
    P.Parameters.Add('-o');
    P.Parameters.Add(DestPath);
    P.Parameters.Add('--');
    P.Parameters.Add(Url);
    P.Options := [poNoConsole];
    try
      P.Execute;
    except
      on E: Exception do
      begin
        ErrMsg := 'Failed to launch curl: ' + E.Message;
        Exit;
      end;
    end;

    while P.Running do
    begin
      if IsThreadAborted(AbortThread) then
      begin
        try
          P.Terminate(1);
          P.WaitOnExit(1000);
        except
        end;
        if FileExists(DestPath) then
          SysUtils.DeleteFile(DestPath);
        ErrMsg := 'Download cancelled.';
        Exit;
      end;
      Sleep(40);
    end;

    if (P.ExitStatus <> 0) or (not FileExists(DestPath)) then
    begin
      if FileExists(DestPath) then
        SysUtils.DeleteFile(DestPath);
      ErrMsg := Format('Download failed (curl exit code %d).', [P.ExitStatus]);
      Exit;
    end;

    Result := True;
  finally
    P.Free;
  end;
end;

{ Self-contained FIPS 180-4 SHA-256 (zero external dependencies) }

{$PUSH}
{$Q-}
{$R-}
const
  SHA256_K: array[0..63] of LongWord = (
    $428a2f98, $71374491, $b5c0fbcf, $e9b5dba5, $3956c25b, $59f111f1, $923f82a4, $ab1c5ed5,
    $d807aa98, $12835b01, $243185be, $550c7dc3, $72be5d74, $80deb1fe, $9bdc06a7, $c19bf174,
    $e49b69c1, $efbe4786, $0fc19dc6, $240ca1cc, $2de92c6f, $4a7484aa, $5cb0a9dc, $76f988da,
    $983e5152, $a831c66d, $b00327c8, $bf597fc7, $c6e00bf3, $d5a79147, $06ca6351, $14292967,
    $27b70a85, $2e1b2138, $4d2c6dfc, $53380d13, $650a7354, $766a0abb, $81c2c92e, $92722c85,
    $a2bfe8a1, $a81a664b, $c24b8b70, $c76c51a3, $d192e819, $d6990624, $f40e3585, $106aa070,
    $19a4c116, $1e376c08, $2748774c, $34b0bcb5, $391c0cb3, $4ed8aa4a, $5b9cca4f, $682e6ff3,
    $748f82ee, $78a5636f, $84c87814, $8cc70208, $90befffa, $a4506ceb, $bef9a3f7, $c67178f2
  );

type
  TSHA256State = record
    H: array[0..7] of LongWord;
    Buf: array[0..63] of Byte;
    BufLen: Integer;
    TotalBits: QWord;
  end;

function RotR32(X: LongWord; N: Byte): LongWord; inline;
begin
  Result := (X shr N) or (X shl (32 - N));
end;

procedure SHA256Init(out S: TSHA256State);
begin
  S.H[0] := $6a09e667;
  S.H[1] := $bb67ae85;
  S.H[2] := $3c6ef372;
  S.H[3] := $a54ff53a;
  S.H[4] := $510e527f;
  S.H[5] := $9b05688c;
  S.H[6] := $1f83d9ab;
  S.H[7] := $5be0cd19;
  S.BufLen := 0;
  S.TotalBits := 0;
  FillChar(S.Buf[0], SizeOf(S.Buf), 0);
end;

procedure SHA256Transform(var S: TSHA256State; const Block: PByte);
var
  W: array[0..63] of LongWord;
  A, B, C, D, E, F, G, H, T1, T2, S0, S1, Ch, Maj: LongWord;
  I: Integer;
begin
  for I := 0 to 15 do
    W[I] := (LongWord(Block[I * 4]) shl 24) or
            (LongWord(Block[I * 4 + 1]) shl 16) or
            (LongWord(Block[I * 4 + 2]) shl 8) or
            LongWord(Block[I * 4 + 3]);

  for I := 16 to 63 do
  begin
    S0 := RotR32(W[I - 15], 7) xor RotR32(W[I - 15], 18) xor (W[I - 15] shr 3);
    S1 := RotR32(W[I - 2], 17) xor RotR32(W[I - 2], 19) xor (W[I - 2] shr 10);
    W[I] := W[I - 16] + S0 + W[I - 7] + S1;
  end;

  A := S.H[0]; B := S.H[1]; C := S.H[2]; D := S.H[3];
  E := S.H[4]; F := S.H[5]; G := S.H[6]; H := S.H[7];

  for I := 0 to 63 do
  begin
    S1 := RotR32(E, 6) xor RotR32(E, 11) xor RotR32(E, 25);
    Ch := (E and F) xor ((not E) and G);
    T1 := H + S1 + Ch + SHA256_K[I] + W[I];
    S0 := RotR32(A, 2) xor RotR32(A, 13) xor RotR32(A, 22);
    Maj := (A and B) xor (A and C) xor (B and C);
    T2 := S0 + Maj;

    H := G; G := F; F := E; E := D + T1;
    D := C; C := B; B := A; A := T1 + T2;
  end;

  S.H[0] := S.H[0] + A;
  S.H[1] := S.H[1] + B;
  S.H[2] := S.H[2] + C;
  S.H[3] := S.H[3] + D;
  S.H[4] := S.H[4] + E;
  S.H[5] := S.H[5] + F;
  S.H[6] := S.H[6] + G;
  S.H[7] := S.H[7] + H;
end;

procedure SHA256Update(var S: TSHA256State; Data: PByte; Len: Integer);
var
  Offset, Space: Integer;
begin
  if Len <= 0 then Exit;
  S.TotalBits := S.TotalBits + (QWord(Len) * 8);
  Offset := 0;

  if S.BufLen > 0 then
  begin
    Space := 64 - S.BufLen;
    if Len < Space then
    begin
      Move(Data[0], S.Buf[S.BufLen], Len);
      Inc(S.BufLen, Len);
      Exit;
    end;
    Move(Data[0], S.Buf[S.BufLen], Space);
    SHA256Transform(S, @S.Buf[0]);
    S.BufLen := 0;
    Inc(Offset, Space);
    Dec(Len, Space);
  end;

  while Len >= 64 do
  begin
    SHA256Transform(S, @Data[Offset]);
    Inc(Offset, 64);
    Dec(Len, 64);
  end;

  if Len > 0 then
  begin
    Move(Data[Offset], S.Buf[0], Len);
    S.BufLen := Len;
  end;
end;

function SHA256FinalHex(var S: TSHA256State): string;
var
  I: Integer;
  Bits: QWord;
begin
  Bits := S.TotalBits;
  S.Buf[S.BufLen] := $80;
  Inc(S.BufLen);

  if S.BufLen > 56 then
  begin
    while S.BufLen < 64 do
    begin
      S.Buf[S.BufLen] := 0;
      Inc(S.BufLen);
    end;
    SHA256Transform(S, @S.Buf[0]);
    S.BufLen := 0;
  end;

  while S.BufLen < 56 do
  begin
    S.Buf[S.BufLen] := 0;
    Inc(S.BufLen);
  end;

  for I := 0 to 7 do
    S.Buf[56 + I] := Byte((Bits shr ((7 - I) * 8)) and $FF);

  SHA256Transform(S, @S.Buf[0]);

  Result := '';
  for I := 0 to 7 do
    Result := Result + LowerCase(IntToHex(S.H[I], 8));
end;
{$POP}

function ComputeFileSHA256(const FilePath: string; out HexHash: string): Boolean;
var
  FS: TFileStream;
  State: TSHA256State;
  Buf: array[0..32767] of Byte;
  ReadCount: Integer;
begin
  Result := False;
  HexHash := '';
  if not FileExists(FilePath) then Exit;
  try
    FS := TFileStream.Create(FilePath, fmOpenRead or fmShareDenyWrite);
    try
      SHA256Init(State);
      repeat
        ReadCount := FS.Read(Buf[0], SizeOf(Buf));
        if ReadCount > 0 then
          SHA256Update(State, @Buf[0], ReadCount);
      until ReadCount = 0;
      HexHash := SHA256FinalHex(State);
      Result := (Length(HexHash) = 64);
    finally
      FS.Free;
    end;
  except
    Result := False;
  end;
end;

function FindExpectedSha256InManifest(const ManifestText, TargetFileName: string;
  out ExpectedHash: string): Boolean;
var
  Lines: TStringList;
  I, J, SpPos, TabPos: Integer;
  Line, HashTok, NameTok: string;
  ValidHex: Boolean;
begin
  Result := False;
  ExpectedHash := '';
  if (Trim(ManifestText) = '') or (Trim(TargetFileName) = '') then Exit;

  Lines := TStringList.Create;
  try
    Lines.Text := ManifestText;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if (Line = '') or (Line[1] = '#') then Continue;
      SpPos := Pos(' ', Line);
      TabPos := Pos(#9, Line);
      if (TabPos > 0) and ((SpPos <= 0) or (TabPos < SpPos)) then
        SpPos := TabPos;
      if SpPos <> 65 then Continue;

      HashTok := LowerCase(Copy(Line, 1, 64));
      ValidHex := True;
      for J := 1 to 64 do
        if not (HashTok[J] in ['0'..'9', 'a'..'f']) then
        begin
          ValidHex := False;
          Break;
        end;
      if not ValidHex then Continue;

      NameTok := Trim(Copy(Line, SpPos + 1, Length(Line)));
      if (Length(NameTok) > 0) and (NameTok[1] = '*') then
        Delete(NameTok, 1, 1);
      NameTok := ExtractFileName(StringReplace(NameTok, '/', PathDelim, [rfReplaceAll]));

      if SameText(NameTok, TargetFileName) then
      begin
        ExpectedHash := HashTok;
        Exit(True);
      end;
    end;
  finally
    Lines.Free;
  end;
end;

function CheckForGitHubUpdateSync(AbortThread: TThread = nil): TUpdateCheckResult;
var
  JsonText, ErrMsg, AssetName, AssetUrl, LowAssetName: string;
  Data: TJSONData;
  Obj, AssetObj: TJSONObject;
  Assets: TJSONArray;
  I: Integer;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.LocalVersion := GetAppVersionString;
  Result.BuildChannel := GetAppBuildChannel;

  if not RunCurlCaptureText(
    GITHUB_LATEST_RELEASE_API,
    ['Accept: application/vnd.github+json', 'X-GitHub-Api-Version: 2022-11-28'],
    15, JsonText, ErrMsg, AbortThread) then
  begin
    Result.ErrorMessage := ErrMsg;
    Exit;
  end;

  Data := nil;
  try
    try
      Data := GetJSON(JsonText);
    except
      on E: Exception do
      begin
        Result.ErrorMessage := 'Invalid JSON returned by GitHub Releases API: ' + E.Message;
        Exit;
      end;
    end;

    if not (Data is TJSONObject) then
    begin
      Result.ErrorMessage := 'Unexpected response format from GitHub Releases API.';
      Exit;
    end;

    Obj := TJSONObject(Data);
    Result.Release.TagName := Trim(Obj.Get('tag_name', ''));
    Result.Release.Version := NormalizeVersionTag(Result.Release.TagName);
    Result.Release.ReleaseName := Trim(Obj.Get('name', ''));
    if Result.Release.ReleaseName = '' then
      Result.Release.ReleaseName := Result.Release.TagName;
    Result.Release.ReleaseNotes := Trim(Obj.Get('body', ''));
    Result.Release.HtmlUrl := Trim(Obj.Get('html_url', GITHUB_RELEASES_PAGE_URL));
    if not IsAllowedGitHubReleasePageUrl(Result.Release.HtmlUrl) then
      Result.Release.HtmlUrl := GITHUB_RELEASES_PAGE_URL;
    Result.Release.PublishedAt := Trim(Obj.Get('published_at', ''));

    if Result.Release.Version = '' then
    begin
      Result.ErrorMessage := 'No published release tag found on GitHub.';
      Exit;
    end;

    Assets := Obj.Get('assets', TJSONArray(nil));
    if Assets <> nil then
    begin
      for I := 0 to Assets.Count - 1 do
      begin
        if not (Assets.Items[I] is TJSONObject) then Continue;
        AssetObj := TJSONObject(Assets.Items[I]);
        AssetName := Trim(AssetObj.Get('name', ''));
        AssetUrl := Trim(AssetObj.Get('browser_download_url', ''));
        LowAssetName := LowerCase(AssetName);
        if not IsAllowedGitHubDownloadUrl(AssetUrl) then Continue;

        if SameText(AssetName, 'SHA256SUMS.txt') or SameText(AssetName, 'SHA256SUMS') then
          Result.Release.Sha256SumsUrl := AssetUrl
        else if (Pos('wallcycle-setup-', LowAssetName) = 1) and AnsiEndsText('.exe', LowAssetName) then
        begin
          Result.Release.WinInstallerName := AssetName;
          Result.Release.WinInstallerUrl := AssetUrl;
          Result.Release.WinInstallerSize := AssetObj.Get('size', Int64(0));
        end
        else if (Result.Release.WinInstallerUrl = '') and AnsiEndsText('-x64.exe', LowAssetName) then
        begin
          Result.Release.WinInstallerName := AssetName;
          Result.Release.WinInstallerUrl := AssetUrl;
          Result.Release.WinInstallerSize := AssetObj.Get('size', Int64(0));
        end;
      end;
    end;

    Result.Release.Valid := True;
    Result.Success := True;
    Result.UpdateAvailable := CompareSemVer(Result.LocalVersion, Result.Release.Version) > 0;
  finally
    Data.Free;
  end;
end;

{ TUpdateCheckThread }

constructor TUpdateCheckThread.Create(AManualCheck: Boolean);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FLock := TCriticalSection.Create;
  FManualCheck := AManualCheck;
  FRunning := True;
  FFinished := False;
  FillChar(FResult, SizeOf(FResult), 0);
  Start;
end;

destructor TUpdateCheckThread.Destroy;
begin
  inherited Destroy;
  FLock.Free;
end;

procedure TUpdateCheckThread.Execute;
var
  LocalRes: TUpdateCheckResult;
begin
  try
    LocalRes := CheckForGitHubUpdateSync(Self);
  except
    on E: Exception do
    begin
      FillChar(LocalRes, SizeOf(LocalRes), 0);
      LocalRes.LocalVersion := GetAppVersionString;
      LocalRes.BuildChannel := GetAppBuildChannel;
      LocalRes.ErrorMessage := E.Message;
    end;
  end;

  FLock.Enter;
  try
    FResult := LocalRes;
    FRunning := False;
    FFinished := True;
  finally
    FLock.Leave;
  end;
end;

function TUpdateCheckThread.IsRunning: Boolean;
begin
  FLock.Enter;
  try
    Result := FRunning;
  finally
    FLock.Leave;
  end;
end;

function TUpdateCheckThread.ConsumeResult(out Res: TUpdateCheckResult;
  out IsManual: Boolean): Boolean;
begin
  FLock.Enter;
  try
    Result := FFinished;
    if FFinished then
    begin
      Res := FResult;
      IsManual := FManualCheck;
    end;
  finally
    FLock.Leave;
  end;
end;

{$IFDEF WINDOWS}
type
  TWindowsInstallerDownloadThread = class(TThread)
  private
    FLock: TCriticalSection;
    FInstallerUrl: string;
    FInstallerName: string;
    FSha256Url: string;
    FDestPath: string;
    FFinished: Boolean;
    FSuccess: Boolean;
    FStageText: string;
    FErrorText: string;
    procedure SetStage(const S: string);
  protected
    procedure Execute; override;
  public
    constructor Create(const AInstallerUrl, AInstallerName, ASha256Url, ADestPath: string);
    destructor Destroy; override;
    procedure GetStatus(out Done, Ok: Boolean; out Stage, Err: string);
  end;

constructor TWindowsInstallerDownloadThread.Create(const AInstallerUrl, AInstallerName,
  ASha256Url, ADestPath: string);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FLock := TCriticalSection.Create;
  FInstallerUrl := AInstallerUrl;
  FInstallerName := AInstallerName;
  FSha256Url := ASha256Url;
  FDestPath := ADestPath;
  FFinished := False;
  FSuccess := False;
  FStageText := 'Downloading Windows installer...';
  FErrorText := '';
  Start;
end;

destructor TWindowsInstallerDownloadThread.Destroy;
begin
  inherited Destroy;
  FLock.Free;
end;

procedure TWindowsInstallerDownloadThread.SetStage(const S: string);
begin
  FLock.Enter;
  try
    FStageText := S;
  finally
    FLock.Leave;
  end;
end;

procedure TWindowsInstallerDownloadThread.GetStatus(out Done, Ok: Boolean;
  out Stage, Err: string);
begin
  FLock.Enter;
  try
    Done := FFinished;
    Ok := FSuccess;
    Stage := FStageText;
    Err := FErrorText;
  finally
    FLock.Leave;
  end;
end;

function VerifyPeHeaderAndSize(const FilePath: string; out ErrMsg: string): Boolean;
var
  FS: TFileStream;
  Sig: array[0..1] of Byte;
begin
  Result := False;
  ErrMsg := '';
  if not FileExists(FilePath) then
  begin
    ErrMsg := 'Downloaded installer file not found.';
    Exit;
  end;
  try
    FS := TFileStream.Create(FilePath, fmOpenRead or fmShareDenyNone);
    try
      if FS.Size < 65536 then
      begin
        ErrMsg := 'Downloaded file is too small to be a valid Windows installer.';
        Exit;
      end;
      if (FS.Read(Sig[0], 2) <> 2) or (Sig[0] <> $4D) or (Sig[1] <> $5A) then
      begin
        ErrMsg := 'Downloaded file is not a valid Windows executable (MZ header missing).';
        Exit;
      end;
      Result := True;
    finally
      FS.Free;
    end;
  except
    on E: Exception do
      ErrMsg := 'Unable to inspect downloaded installer: ' + E.Message;
  end;
end;

procedure TWindowsInstallerDownloadThread.Execute;
var
  ErrMsg, ManifestText, ExpectedHash, ActualHash: string;
begin
  ErrMsg := '';
  try
    SetStage('Downloading ' + FInstallerName + '...');
    if not RunCurlDownloadToFile(FInstallerUrl, FDestPath, 600, ErrMsg, Self) then
    begin
      FLock.Enter;
      try
        FErrorText := ErrMsg;
        FSuccess := False;
        FFinished := True;
      finally
        FLock.Leave;
      end;
      Exit;
    end;

    if Terminated then Exit;

    SetStage('Validating installer package...');
    if not VerifyPeHeaderAndSize(FDestPath, ErrMsg) then
    begin
      SysUtils.DeleteFile(FDestPath);
      FLock.Enter;
      try
        FErrorText := ErrMsg;
        FSuccess := False;
        FFinished := True;
      finally
        FLock.Leave;
      end;
      Exit;
    end;

    if FSha256Url = '' then
    begin
      SysUtils.DeleteFile(FDestPath);
      FLock.Enter;
      try
        FErrorText := 'SHA-256 checksum manifest (SHA256SUMS.txt) is missing from this release. Refusing to run an unverified installer.';
        FSuccess := False;
        FFinished := True;
      finally
        FLock.Leave;
      end;
      Exit;
    end;

    SetStage('Verifying SHA-256 checksum...');
    if not RunCurlCaptureText(FSha256Url, [], 20, ManifestText, ErrMsg, Self) then
    begin
      SysUtils.DeleteFile(FDestPath);
      if Terminated then Exit;
      FLock.Enter;
      try
        FErrorText := 'Failed to download SHA256SUMS.txt for verification: ' + ErrMsg;
        FSuccess := False;
        FFinished := True;
      finally
        FLock.Leave;
      end;
      Exit;
    end;

    if Terminated then
    begin
      SysUtils.DeleteFile(FDestPath);
      Exit;
    end;

    if not FindExpectedSha256InManifest(ManifestText, FInstallerName, ExpectedHash) then
    begin
      SysUtils.DeleteFile(FDestPath);
      FLock.Enter;
      try
        FErrorText := 'Installer checksum entry was not found in SHA256SUMS.txt. Refusing to run an unverified installer.';
        FSuccess := False;
        FFinished := True;
      finally
        FLock.Leave;
      end;
      Exit;
    end;

    if (not ComputeFileSHA256(FDestPath, ActualHash)) or
       (not SameText(ExpectedHash, ActualHash)) then
    begin
      SysUtils.DeleteFile(FDestPath);
      FLock.Enter;
      try
        FErrorText := 'SHA-256 verification failed! The downloaded installer does not match SHA256SUMS.txt and has been deleted.';
        FSuccess := False;
        FFinished := True;
      finally
        FLock.Leave;
      end;
      Exit;
    end;

    if Terminated then
    begin
      SysUtils.DeleteFile(FDestPath);
      Exit;
    end;

    FLock.Enter;
    try
      FStageText := 'Installer verified. Launching update...';
      FSuccess := True;
      FFinished := True;
    finally
      FLock.Leave;
    end;
  except
    on E: Exception do
    begin
      FLock.Enter;
      try
        FErrorText := E.Message;
        FSuccess := False;
        FFinished := True;
      finally
        FLock.Leave;
      end;
    end;
  end;
end;

function LaunchWindowsInnoInstaller(const InstallerPath: string; out ErrMsg: string): Boolean;
var
  WVerb, WExe, WParams, WDir: UnicodeString;
  ResCode: HINST;
begin
  Result := False;
  ErrMsg := '';
  if not FileExists(InstallerPath) then
  begin
    ErrMsg := 'Installer file missing: ' + InstallerPath;
    Exit;
  end;
  WVerb := 'open';
  WExe := UTF8Decode(InstallerPath);
  // /SILENT shows a compact progress dialog, /CLOSEAPPLICATIONS safely closes any running instance,
  // /NORESTART prevents reboot prompts, and wallcycle.iss [Run] skipifnotsilent relaunches WallCycle.
  WParams := UTF8Decode('/SILENT /CLOSEAPPLICATIONS /NORESTART');
  WDir := UTF8Decode(ExtractFileDir(InstallerPath));
  ResCode := ShellExecuteW(0, PWideChar(WVerb), PWideChar(WExe), PWideChar(WParams), PWideChar(WDir), SW_SHOWNORMAL);
  if ResCode <= 32 then
  begin
    ErrMsg := Format('Unable to start installer (ShellExecute error %d).', [PtrInt(ResCode)]);
    Exit;
  end;
  Result := True;
end;
{$ENDIF}

type
  TUpdateDialogForm = class(TForm)
  private
    FCheckRes: TUpdateCheckResult;
    FOutcome: TUpdateDialogOutcome;
    LblStatus: TLabel;
    ProgressBar: TProgressBar;
    BtnPrimary: TButton;
    BtnSecondary: TButton;
    BtnSkip: TButton;
    BtnClose: TButton;
    {$IFDEF WINDOWS}
    FDownloadThread: TWindowsInstallerDownloadThread;
    FPollTimer: TTimer;
    FDestPath: string;
    procedure StartWindowsAutoUpdate;
    procedure StopDownloadThread;
    procedure OnPollTimer(Sender: TObject);
    {$ENDIF}
    procedure OnPrimaryClick(Sender: TObject);
    procedure OnSecondaryClick(Sender: TObject);
    procedure OnSkipClick(Sender: TObject);
    procedure OnCloseBtnClick(Sender: TObject);
    procedure OnFormCloseQuery(Sender: TObject; var CanClose: Boolean);
  public
    constructor CreateDialog(AOwner: TComponent; const ACheckRes: TUpdateCheckResult);
    destructor Destroy; override;
    property Outcome: TUpdateDialogOutcome read FOutcome;
  end;

function BuildPlatformUpdateHint(const Res: TUpdateCheckResult): string;
var
  Chan: string;
begin
  Chan := LowerCase(Res.BuildChannel);
  {$IFDEF WINDOWS}
  if Res.Release.WinInstallerUrl <> '' then
    Result := 'Click "Download & Install Now" to download the verified Windows installer and update WallCycle automatically.'
  else
    Result := 'No Windows installer asset was attached to this GitHub Release. Click "Open GitHub Release" to download manually.';
  {$ELSE}
  if Chan = 'aur-git' then
    Result := 'Installed via Arch AUR (wallcycle-git). Update with your AUR helper (e.g. yay -Syu / paru -Syu) or open GitHub Releases.'
  else if Chan = 'appimage' then
    Result := 'Running as Linux AppImage. Download the new AppImage from GitHub Releases or update via AppImageUpdate (zsync).'
  else if (Chan = 'deb') or (Chan = 'rpm') then
    Result := 'Download the updated Linux package from GitHub Releases and install it with your package manager.'
  else if Chan = 'macos-dmg' then
    Result := 'Download the updated macOS .dmg from GitHub Releases and replace WallCycle.app in Applications.'
  else
    Result := 'A newer WallCycle release is published on GitHub. Open the release page to review changes and download packages.';
  {$ENDIF}
end;

constructor TUpdateDialogForm.CreateDialog(AOwner: TComponent;
  const ACheckRes: TUpdateCheckResult);
var
  LblTitle, LblVersions, LblHint: TLabel;
  MemoNotes: TMemo;
  NotesText: string;
  HasWinAuto: Boolean;
begin
  inherited CreateNew(AOwner);
  FCheckRes := ACheckRes;
  FOutcome := udoLater;
  {$IFDEF WINDOWS}
  FDownloadThread := nil;
  FPollTimer := nil;
  FDestPath := '';
  {$ENDIF}

  Caption := 'WallCycle Update Available';
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  ClientWidth := 560;
  ClientHeight := 420;
  OnCloseQuery := @OnFormCloseQuery;

  LblTitle := TLabel.Create(Self);
  LblTitle.Parent := Self;
  LblTitle.Left := 18;
  LblTitle.Top := 14;
  LblTitle.Width := 524;
  LblTitle.Font.Style := [fsBold];
  LblTitle.Font.Size := 12;
  LblTitle.Caption := Format('WallCycle %s is available!', [FCheckRes.Release.TagName]);

  LblVersions := TLabel.Create(Self);
  LblVersions.Parent := Self;
  LblVersions.Left := 18;
  LblVersions.Top := 42;
  LblVersions.Width := 524;
  LblVersions.Caption := Format('Installed: %s    ->    Latest GitHub Release: %s',
    [GetAppVersionDisplay, FCheckRes.Release.TagName]);

  LblHint := TLabel.Create(Self);
  LblHint.Parent := Self;
  LblHint.Left := 18;
  LblHint.Top := 66;
  LblHint.Width := 524;
  LblHint.Height := 36;
  LblHint.AutoSize := False;
  LblHint.WordWrap := True;
  LblHint.Caption := BuildPlatformUpdateHint(FCheckRes);

  MemoNotes := TMemo.Create(Self);
  MemoNotes.Parent := Self;
  MemoNotes.Left := 18;
  MemoNotes.Top := 108;
  MemoNotes.Width := 524;
  MemoNotes.Height := 214;
  MemoNotes.ReadOnly := True;
  MemoNotes.ScrollBars := ssVertical;
  MemoNotes.WordWrap := True;
  NotesText := Trim(FCheckRes.Release.ReleaseNotes);
  if NotesText = '' then
    NotesText := 'No release notes provided for ' + FCheckRes.Release.TagName + '.';
  MemoNotes.Lines.Text := NotesText;

  LblStatus := TLabel.Create(Self);
  LblStatus.Parent := Self;
  LblStatus.Left := 18;
  LblStatus.Top := 330;
  LblStatus.Width := 524;
  LblStatus.Caption := '';

  ProgressBar := TProgressBar.Create(Self);
  ProgressBar.Parent := Self;
  ProgressBar.Left := 18;
  ProgressBar.Top := 350;
  ProgressBar.Width := 524;
  ProgressBar.Height := 16;
  ProgressBar.Min := 0;
  ProgressBar.Max := 100;
  ProgressBar.Position := 0;
  ProgressBar.Visible := False;

  HasWinAuto := False;
  {$IFDEF WINDOWS}
  HasWinAuto := (FCheckRes.Release.WinInstallerUrl <> '');
  {$ENDIF}

  BtnPrimary := TButton.Create(Self);
  BtnPrimary.Parent := Self;
  BtnPrimary.Top := 376;
  BtnPrimary.Height := 30;
  BtnPrimary.Default := True;
  BtnPrimary.OnClick := @OnPrimaryClick;

  BtnSecondary := TButton.Create(Self);
  BtnSecondary.Parent := Self;
  BtnSecondary.Top := 376;
  BtnSecondary.Height := 30;
  BtnSecondary.OnClick := @OnSecondaryClick;

  BtnSkip := TButton.Create(Self);
  BtnSkip.Parent := Self;
  BtnSkip.Top := 376;
  BtnSkip.Height := 30;
  BtnSkip.Caption := 'Skip Version';
  BtnSkip.OnClick := @OnSkipClick;

  BtnClose := TButton.Create(Self);
  BtnClose.Parent := Self;
  BtnClose.Top := 376;
  BtnClose.Height := 30;
  BtnClose.Cancel := True;
  BtnClose.Caption := 'Later';
  BtnClose.OnClick := @OnCloseBtnClick;

  if HasWinAuto then
  begin
    BtnPrimary.Left := 18;
    BtnPrimary.Width := 168;
    BtnPrimary.Caption := 'Download && Install Now';

    BtnSecondary.Left := 194;
    BtnSecondary.Width := 132;
    BtnSecondary.Caption := 'Release Page';
    BtnSecondary.Visible := True;

    BtnSkip.Left := 334;
    BtnSkip.Width := 108;

    BtnClose.Left := 450;
    BtnClose.Width := 92;
  end
  else
  begin
    BtnPrimary.Left := 18;
    BtnPrimary.Width := 178;
    BtnPrimary.Caption := 'Open GitHub Release';

    BtnSecondary.Visible := False;

    BtnSkip.Left := 312;
    BtnSkip.Width := 120;

    BtnClose.Left := 440;
    BtnClose.Width := 102;
  end;
end;

destructor TUpdateDialogForm.Destroy;
begin
  {$IFDEF WINDOWS}
  StopDownloadThread;
  {$ENDIF}
  inherited Destroy;
end;

{$IFDEF WINDOWS}
procedure TUpdateDialogForm.StopDownloadThread;
begin
  if FPollTimer <> nil then
    FPollTimer.Enabled := False;
  if FDownloadThread <> nil then
  begin
    FDownloadThread.Terminate;
    FDownloadThread.WaitFor;
    FreeAndNil(FDownloadThread);
  end;
end;

procedure TUpdateDialogForm.StartWindowsAutoUpdate;
var
  SafeName, UpdateDir: string;
begin
  if FDownloadThread <> nil then Exit;

  SafeName := SanitizeAssetFileName(FCheckRes.Release.WinInstallerName);
  UpdateDir := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'WallCycle-Update';
  ForceDirectories(UpdateDir);
  FDestPath := IncludeTrailingPathDelimiter(UpdateDir) + SafeName;

  BtnPrimary.Enabled := False;
  BtnSecondary.Enabled := False;
  BtnSkip.Enabled := False;
  BtnClose.Caption := 'Cancel';
  ProgressBar.Position := 2;
  ProgressBar.Visible := True;
  LblStatus.Caption := 'Starting download of ' + SafeName + '...';

  FDownloadThread := TWindowsInstallerDownloadThread.Create(
    FCheckRes.Release.WinInstallerUrl,
    FCheckRes.Release.WinInstallerName,
    FCheckRes.Release.Sha256SumsUrl,
    FDestPath);

  if FPollTimer = nil then
  begin
    FPollTimer := TTimer.Create(Self);
    FPollTimer.Interval := 120;
    FPollTimer.OnTimer := @OnPollTimer;
  end;
  FPollTimer.Enabled := True;
end;

procedure TUpdateDialogForm.OnPollTimer(Sender: TObject);
var
  Done, Ok: Boolean;
  Stage, Err, LaunchErr: string;
  CurSize: Int64;
  Pct: Integer;
begin
  if FDownloadThread = nil then Exit;
  FDownloadThread.GetStatus(Done, Ok, Stage, Err);
  LblStatus.Caption := Stage;

  if not Done then
  begin
    if (FCheckRes.Release.WinInstallerSize > 0) and FileExists(FDestPath) then
    begin
      CurSize := FileUtil.FileSize(FDestPath);
      Pct := EnsureRange(Round((CurSize * 94.0) / FCheckRes.Release.WinInstallerSize), 2, 95);
      ProgressBar.Position := Pct;
      LblStatus.Caption := Format('%s (%.1f / %.1f MB)',
        [Stage, CurSize / (1024.0 * 1024.0),
         FCheckRes.Release.WinInstallerSize / (1024.0 * 1024.0)]);
    end;
    Exit;
  end;

  FPollTimer.Enabled := False;
  FDownloadThread.WaitFor;
  FreeAndNil(FDownloadThread);

  if not Ok then
  begin
    ProgressBar.Visible := False;
    BtnPrimary.Enabled := True;
    BtnSecondary.Enabled := True;
    BtnSkip.Enabled := True;
    BtnClose.Caption := 'Later';
    LblStatus.Caption := 'Update failed.';
    MessageDlg('WallCycle Auto-Update',
      'Unable to complete automatic update:' + LineEnding + LineEnding + Err +
      LineEnding + LineEnding + 'You can also download the installer manually from GitHub Releases.',
      mtError, [mbOK], 0);
    Exit;
  end;

  ProgressBar.Position := 100;
  LblStatus.Caption := 'Launching installer... WallCycle will close and restart automatically.';
  Application.ProcessMessages;

  if not LaunchWindowsInnoInstaller(FDestPath, LaunchErr) then
  begin
    ProgressBar.Visible := False;
    BtnPrimary.Enabled := True;
    BtnSecondary.Enabled := True;
    BtnSkip.Enabled := True;
    BtnClose.Caption := 'Later';
    MessageDlg('WallCycle Auto-Update',
      'Installer downloaded, but could not be launched:' + LineEnding + LaunchErr,
      mtError, [mbOK], 0);
    Exit;
  end;

  FOutcome := udoInstallStarted;
  ModalResult := mrOk;
end;
{$ENDIF}

procedure TUpdateDialogForm.OnPrimaryClick(Sender: TObject);
var
  TargetUrl: string;
begin
  {$IFDEF WINDOWS}
  if FCheckRes.Release.WinInstallerUrl <> '' then
  begin
    StartWindowsAutoUpdate;
    Exit;
  end;
  {$ENDIF}
  TargetUrl := FCheckRes.Release.HtmlUrl;
  if not IsAllowedGitHubReleasePageUrl(TargetUrl) then
    TargetUrl := GITHUB_RELEASES_PAGE_URL;
  OpenURL(TargetUrl);
  FOutcome := udoOpenRelease;
  ModalResult := mrOk;
end;

procedure TUpdateDialogForm.OnSecondaryClick(Sender: TObject);
var
  TargetUrl: string;
begin
  TargetUrl := FCheckRes.Release.HtmlUrl;
  if not IsAllowedGitHubReleasePageUrl(TargetUrl) then
    TargetUrl := GITHUB_RELEASES_PAGE_URL;
  OpenURL(TargetUrl);
end;

procedure TUpdateDialogForm.OnSkipClick(Sender: TObject);
begin
  FOutcome := udoSkipVersion;
  ModalResult := mrIgnore;
end;

procedure TUpdateDialogForm.OnCloseBtnClick(Sender: TObject);
begin
  {$IFDEF WINDOWS}
  if FDownloadThread <> nil then
  begin
    StopDownloadThread;
    ProgressBar.Visible := False;
    BtnPrimary.Enabled := True;
    BtnSecondary.Enabled := True;
    BtnSkip.Enabled := True;
    BtnClose.Caption := 'Later';
    LblStatus.Caption := 'Download cancelled.';
    Exit;
  end;
  {$ENDIF}
  FOutcome := udoLater;
  ModalResult := mrCancel;
end;

procedure TUpdateDialogForm.OnFormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := True;
  {$IFDEF WINDOWS}
  if FDownloadThread <> nil then
    StopDownloadThread;
  {$ENDIF}
end;

function ShowUpdateAvailableDialog(OwnerForm: TForm;
  const CheckRes: TUpdateCheckResult): TUpdateDialogOutcome;
var
  Dlg: TUpdateDialogForm;
begin
  Result := udoLater;
  if not CheckRes.Release.Valid then Exit;
  Dlg := TUpdateDialogForm.CreateDialog(OwnerForm, CheckRes);
  try
    Dlg.ShowModal;
    Result := Dlg.Outcome;
  finally
    Dlg.Free;
  end;
end;

end.
