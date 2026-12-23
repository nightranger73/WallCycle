unit uWallHavenClient;

{$mode objfpc}{$H+}

interface

uses
  {$IFDEF WINDOWS}
  Windows,
  {$ENDIF}
  {$IFDEF UNIX}
  BaseUnix,
  {$ENDIF}
  Classes, SysUtils, StrUtils, Math, SyncObjs, Process, FileUtil, fpjson, jsonparser,
  uConfig, uLuminanceFilter;

type
  TWallHavenFetchStats = record
    QueryUrl: string;
    PagesScanned: Integer;
    CandidatesExamined: Integer;
    RejectedByPalette: Integer;
    RejectedByPixels: Integer;
    DownloadedCount: Integer;
    PrunedCount: Integer;
    LastError: string;
  end;

  TWallHavenSourceSnapshot = record
    Kind: TSourceKind;
    Target: string;
    Sorting: string;
    Categories: string;
    Purity: string;
    SubDir: string;
  end;

  TWallHavenFetchState = record
    Running: Boolean;
    Finished: Boolean;
    Cancelled: Boolean;
    Stats: TWallHavenFetchStats;
  end;

  TWallHavenTagCache = class
  private
    FLock: TCriticalSection;
    FFilePath: string;
    FEntries: TStringList; // Key = lowercase WallHaven ID, Object = TStringList of tag names
    FDirty: Boolean;
    procedure ClearEntries;
  public
    constructor Create(const AFilePath: string);
    destructor Destroy; override;
    procedure Load;
    procedure SaveIfDirty;
    function HasId(const WhId: string): Boolean;
    function TryGetTags(const WhId: string; Target: TStrings): Boolean;
    procedure PutTags(const WhId: string; Tags: TStrings);
  end;

  TWallpaperMetaEntry = record
    SourceLabel: string;
    DateStr: string;
    Title: string;
    Description: string;
    Credit: string;
  end;

  TWallpaperMetaObject = class
  public
    Entry: TWallpaperMetaEntry;
  end;

  TWallpaperMetadataCache = class
  private
    FLock: TCriticalSection;
    FFilePath: string;
    FEntries: TStringList; // Key = lowercase online token ('bing:...', 'bimg:...', 'apod:...', 'natgeo:...')
    FDirty: Boolean;
    procedure ClearEntries;
  public
    constructor Create(const AFilePath: string);
    destructor Destroy; override;
    procedure Load;
    procedure SaveIfDirty;
    function TryGetMeta(const Token: string; out Entry: TWallpaperMetaEntry): Boolean;
    procedure PutMeta(const Token: string; const Entry: TWallpaperMetaEntry);
  end;

  TWallHavenTagFetchThread = class(TThread)
  private
    FLock: TCriticalSection;
    FTargetIds: array of string;
    FApiKey: string;
    FCache: TWallHavenTagCache;
    FRunning: Boolean;
    FFetchedIds: TStringList;
    FFailedIds: TStringList;
    FFetchedTagTotal: Integer;
    FLastError: string;
  protected
    procedure Execute; override;
  public
    constructor Create(const AWhIds: array of string; const AApiKey: string;
      ACache: TWallHavenTagCache);
    destructor Destroy; override;
    function IsRunning: Boolean;
    function IsTrackingId(const WhId: string): Boolean;
    function ConsumeResult(FetchedIds, FailedIds: TStrings;
      out TotalTagsFetched: Integer; out LastErr: string): Boolean;
  end;

  TWallHavenFetchThread = class(TThread)
  private
    FLock: TCriticalSection;
    FSources: array of TWallHavenSourceSnapshot;
    FMaxPerSource: Integer;
    FDarkFilterEnabled: Boolean;
    FMaxLuminance: Double;
    FIconZoneMaxLuminance: Double;
    FCheckIconZone: Boolean;
    FWallHavenApiKey: string;
    FWallHavenAtLeast: string;
    FWallHavenRatio: string;
    FWallHavenMaxPages: Integer;
    FWallHavenCacheDir: string;
    FWallHavenMaxCached: Integer;
    FProtectedFile: string;
    FCache: TLuminanceCache;
    FBlacklist: TStringList;

    FState: TWallHavenFetchState;
    FDownloadedFiles: TStringList;
    FLogQueue: TStringList;
    FSelectFirstOnReady: Boolean;
    FIsDailyAuto: Boolean;

    procedure PushLog(const Msg: string);
  protected
    procedure Execute; override;
  public
    constructor Create(Config: TWallCycleConfig; MaxPerSource: Integer;
      Cache: TLuminanceCache; ASelectFirstOnReady, AIsDailyAuto: Boolean;
      const AProtectedFile: string = ''; const AResolvedAtLeast: string = '');
    destructor Destroy; override;
    function GetState: TWallHavenFetchState;
    procedure ConsumeLogs(Target: TStrings);
    function ConsumeResult(out Stats: TWallHavenFetchStats;
      TargetFiles: TStrings; out SelectFirst, IsDailyAuto: Boolean): Boolean;
  end;

function GetWallHavenTagCache: TWallHavenTagCache;
function GetWallpaperMetaCache: TWallpaperMetadataCache;

function FetchWallHavenTagsSync(const WhId, ApiKey: string;
  TargetTags: TStrings; out ErrMsg: string; AbortThread: TThread = nil): Boolean;

function FetchWallHavenSource(Config: TWallCycleConfig; Source: TWallpaperSource;
  MaxToDownload: Integer; out DownloadedFiles: TStringList): TWallHavenFetchStats;

function FetchAllEnabledWallHavenSources(Config: TWallCycleConfig;
  MaxPerSource: Integer; out DownloadedFiles: TStringList): TWallHavenFetchStats;

implementation

type
  TThreadAccess = class(TThread);

var
  GTagCacheLock: TCriticalSection = nil;
  GTagCache: TWallHavenTagCache = nil;
  GMetaCache: TWallpaperMetadataCache = nil;

function IsThreadAborted(T: TThread): Boolean; inline;
begin
  Result := (T <> nil) and TThreadAccess(T).Terminated;
end;

function SanitizeIdToken(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if Ch in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_'] then
      Result := Result + Ch;
  end;
end;

function SanitizeWallHavenId(const S: string): string;
var
  I: Integer;
  Ch: Char;
  AllDigits: Boolean;
begin
  Result := '';
  AllDigits := True;
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if Ch in ['a'..'z', 'A'..'Z', '0'..'9'] then
    begin
      if not (Ch in ['0'..'9']) then
        AllDigits := False;
      Result := Result + LowerCase(Ch);
    end;
  end;
  if Result = '' then Exit;
  if AllDigits then
  begin
    if Length(Result) > 10 then
      Result := '';
  end
  else if (Length(Result) < 5) or (Length(Result) > 12) then
    Result := '';
end;

function ExtractSafeImageExt(const Url: string): string;
var
  CleanUrl: string;
  QPos: Integer;
begin
  CleanUrl := Url;
  QPos := Pos('?', CleanUrl);
  if QPos > 0 then CleanUrl := Copy(CleanUrl, 1, QPos - 1);
  QPos := Pos('#', CleanUrl);
  if QPos > 0 then CleanUrl := Copy(CleanUrl, 1, QPos - 1);

  Result := LowerCase(ExtractFileExt(CleanUrl));
  if (Result <> '.jpg') and (Result <> '.jpeg') and (Result <> '.png') and (Result <> '.bmp') then
    Result := '.jpg';
end;

function UrlEncodeParam(const S: string): string;
const
  SafeChars = ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~'];
var
  I: Integer;
  B: Byte;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    if S[I] in SafeChars then
      Result := Result + S[I]
    else if S[I] = ' ' then
      Result := Result + '+'
    else
    begin
      B := Ord(S[I]);
      Result := Result + '%' + IntToHex(B, 2);
    end;
  end;
end;

type
  TCacheFileEntry = record
    Path: string;
    CreatedAt: Int64;
  end;
  TCacheFileEntryArray = array of TCacheFileEntry;

function GetSearchRecCreationKey(const FullPath: string; const SR: TSearchRec): Int64;
{$IFDEF UNIX}
var
  St: TStat;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  Result := (Int64(SR.FindData.ftCreationTime.dwHighDateTime) shl 32) or
            Int64(SR.FindData.ftCreationTime.dwLowDateTime);
  if Result <= 0 then
    Result := (Int64(SR.FindData.ftLastWriteTime.dwHighDateTime) shl 32) or
              Int64(SR.FindData.ftLastWriteTime.dwLowDateTime);
  if Result <= 0 then
    Result := Int64(SR.Time);
  {$ELSE}
  {$IFDEF UNIX}
  if fpStat(FullPath, St) = 0 then
    Result := Int64(St.st_mtime)
  else
    Result := Int64(SR.Time);
  {$ELSE}
  Result := Int64(SR.Time);
  {$ENDIF}
  {$ENDIF}
end;

function IsManagedOnlineCacheFile(const FileName: string): Boolean;
var
  LowName: string;
begin
  LowName := LowerCase(FileName);
  Result := (Pos('wallhaven-', LowName) = 1) or
            (Pos('bing-', LowName) = 1) or
            (Pos('bimg-', LowName) = 1) or
            (Pos('apod-', LowName) = 1) or
            (Pos('natgeo-', LowName) = 1) or
            (Pos('10wp-', LowName) = 1);
end;

procedure ScanCacheDirEntries(const Dir: string; var Entries: TCacheFileEntryArray;
  Recursive: Boolean = True; Depth: Integer = 0);
var
  SR: TSearchRec;
  Base, FullPath: string;
  Len: Integer;
begin
  if (Depth > 8) or (not DirectoryExists(Dir)) then Exit;
  Base := IncludeTrailingPathDelimiter(Dir);
  if FindFirst(Base + '*', faAnyFile, SR) = 0 then
  begin
    try
      repeat
        if (SR.Name = '.') or (SR.Name = '..') then Continue;
        FullPath := Base + SR.Name;
        if (SR.Attr and faDirectory) <> 0 then
        begin
          if Recursive and ((SR.Attr and faSymLink) = 0) then
            ScanCacheDirEntries(FullPath, Entries, Recursive, Depth + 1);
        end
        else if IsManagedOnlineCacheFile(SR.Name) then
        begin
          Len := Length(Entries);
          SetLength(Entries, Len + 1);
          Entries[Len].Path := FullPath;
          Entries[Len].CreatedAt := GetSearchRecCreationKey(FullPath, SR);
        end;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  end;
end;

function PruneOldCacheFiles(const CacheDir: string; MaxFiles: Integer;
  const ProtectedFile: string = ''; Recursive: Boolean = False): Integer;
var
  Entries: TCacheFileEntryArray;
  Tmp: TCacheFileEntry;
  I, J, Remaining: Integer;
begin
  Result := 0;
  if (CacheDir = '') or (MaxFiles <= 0) then Exit;

  SetLength(Entries, 0);
  ScanCacheDirEntries(CacheDir, Entries, Recursive);

  if Length(Entries) <= MaxFiles then Exit;

  // Sort oldest-first by local creation date (tie-break deterministically by path)
  for I := 0 to Length(Entries) - 2 do
    for J := I + 1 to Length(Entries) - 1 do
      if (Entries[I].CreatedAt > Entries[J].CreatedAt) or
         ((Entries[I].CreatedAt = Entries[J].CreatedAt) and
          (CompareText(Entries[I].Path, Entries[J].Path) > 0)) then
      begin
        Tmp := Entries[I];
        Entries[I] := Entries[J];
        Entries[J] := Tmp;
      end;

  Remaining := Length(Entries);
  for I := 0 to Length(Entries) - 1 do
  begin
    if Remaining <= MaxFiles then Break;
    if (ProtectedFile <> '') and SameFileName(Entries[I].Path, ProtectedFile) then
      Continue;
    if DeleteFile(Entries[I].Path) then
    begin
      Inc(Result);
      Dec(Remaining);
    end;
  end;
end;

function ResolveCurlExecutable: string;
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
    SysRoot := GetEnvironmentVariable('SystemRoot');
    if SysRoot = '' then SysRoot := 'C:\Windows';
    SysCurl := IncludeTrailingPathDelimiter(SysRoot) + 'System32\curl.exe';
  end;
  if FileExists(SysCurl) then
    Exit(SysCurl);
  {$ENDIF}
  Result := FindDefaultExecutablePath('curl');
end;

function SanitizeHttpHeaderValue(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if (Ord(Ch) >= 32) and (Ord(Ch) <> 127) then
      Result := Result + Ch;
  end;
  Result := Trim(Result);
end;

function EscapeCurlConfigString(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if (Ch = '\') or (Ch = '"') then
      Result := Result + '\' + Ch
    else if (Ord(Ch) >= 32) and (Ord(Ch) <> 127) then
      Result := Result + Ch;
  end;
end;

function IsPrivateOrLocalHost(const HostLower: string): Boolean;
var
  Parts: array[0..3] of Integer;
  PCount, StartIdx, I, DotPos, Val: Integer;
  Seg: string;
  AllDigitsOrDots: Boolean;
begin
  Result := False;
  if (HostLower = '') or (HostLower = 'localhost') or
     AnsiEndsText('.localhost', HostLower) or
     AnsiEndsText('.local', HostLower) or
     AnsiEndsText('.internal', HostLower) or
     (Pos(':', HostLower) > 0) or (Pos('[', HostLower) > 0) or (Pos(']', HostLower) > 0) then
    Exit(True);

  // Reject pure numeric/hex IP literals (e.g. 2130706433 or 0x7f000001) and private IPv4 ranges
  AllDigitsOrDots := True;
  for I := 1 to Length(HostLower) do
    if not (HostLower[I] in ['0'..'9', '.']) then
    begin
      AllDigitsOrDots := False;
      Break;
    end;
  if Pos('0x', HostLower) = 1 then Exit(True);

  if AllDigitsOrDots then
  begin
    if Pos('.', HostLower) = 0 then Exit(True); // Single integer IP
    PCount := 0;
    StartIdx := 1;
    while StartIdx <= Length(HostLower) do
    begin
      DotPos := PosEx('.', HostLower, StartIdx);
      if DotPos = 0 then DotPos := Length(HostLower) + 1;
      Seg := Copy(HostLower, StartIdx, DotPos - StartIdx);
      if (PCount >= 4) or (not TryStrToInt(Seg, Val)) or (Val < 0) or (Val > 255) then
        Exit(True);
      Parts[PCount] := Val;
      Inc(PCount);
      StartIdx := DotPos + 1;
    end;
    if PCount <> 4 then Exit(True);
    if (Parts[0] = 0) or (Parts[0] = 10) or (Parts[0] = 127) then Exit(True);
    if (Parts[0] = 169) and (Parts[1] = 254) then Exit(True);
    if (Parts[0] = 192) and (Parts[1] = 168) then Exit(True);
    if (Parts[0] = 172) and (Parts[1] >= 16) and (Parts[1] <= 31) then Exit(True);
    if (Parts[0] = 100) and (Parts[1] >= 64) and (Parts[1] <= 127) then Exit(True);
  end;
end;

function IsSafeRemoteHttpsUrl(const Url: string; out HostLower: string): Boolean;
var
  Clean, Rest: string;
  CutPos, ColonPos, I: Integer;
begin
  Result := False;
  HostLower := '';
  Clean := Trim(Url);
  if Length(Clean) < 12 then Exit;
  if Clean[1] = '-' then Exit;

  for I := 1 to Length(Clean) do
    if (Ord(Clean[I]) <= 32) or (Ord(Clean[I]) = 127) or (Clean[I] = '\') then Exit;

  if not AnsiStartsText('https://', Clean) then Exit;
  Rest := Copy(Clean, 9, Length(Clean));

  CutPos := Length(Rest) + 1;
  for I := 1 to Length(Rest) do
    if Rest[I] in ['/', '?', '#'] then
    begin
      CutPos := I;
      Break;
    end;

  HostLower := LowerCase(Copy(Rest, 1, CutPos - 1));
  if (HostLower = '') or (Pos('@', HostLower) > 0) or (Pos('..', HostLower) > 0) or
     (HostLower[1] = '.') or (HostLower[Length(HostLower)] = '.') then
    Exit;

  ColonPos := Pos(':', HostLower);
  if ColonPos > 0 then
    Exit; // Disallow non-standard ports on public wallpaper endpoints

  for I := 1 to Length(HostLower) do
    if not (HostLower[I] in ['a'..'z', '0'..'9', '.', '-']) then
      Exit;

  if Pos('.', HostLower) = 0 then Exit;
  if IsPrivateOrLocalHost(HostLower) then Exit;

  Result := True;
end;

function IsAllowedWallHavenImageUrl(const Url: string): Boolean;
var
  HostLower: string;
begin
  Result := IsSafeRemoteHttpsUrl(Url, HostLower) and
            ((HostLower = 'wallhaven.cc') or AnsiEndsText('.wallhaven.cc', HostLower));
end;

function RunCliTransfer(const Exe: string; const Params: array of string;
  out StdOutStr, ErrMsg: string; AbortThread: TThread = nil;
  const StdinData: string = ''): Boolean;
var
  P: TProcess;
  MS: TMemoryStream;
  Buf: array[0..4095] of Byte;
  BytesRead, I: Integer;
begin
  Result := False;
  StdOutStr := '';
  ErrMsg := '';
  if Exe = '' then Exit;
  if IsThreadAborted(AbortThread) then
  begin
    ErrMsg := 'Cancelled';
    Exit;
  end;

  P := TProcess.Create(nil);
  MS := TMemoryStream.Create;
  try
    P.Executable := Exe;
    for I := Low(Params) to High(Params) do
      P.Parameters.Add(Params[I]);
    P.Options := [poUsePipes, poNoConsole];
    P.ShowWindow := swoHIDE;
    try
      P.Execute;
      if (StdinData <> '') and (P.Input <> nil) then
      begin
        P.Input.WriteBuffer(StdinData[1], Length(StdinData));
        P.CloseInput;
      end;
      while P.Running or
            ((P.Output <> nil) and (P.Output.NumBytesAvailable > 0)) or
            ((P.Stderr <> nil) and (P.Stderr.NumBytesAvailable > 0)) do
      begin
        if IsThreadAborted(AbortThread) then
        begin
          if P.Running then
          begin
            P.Terminate(1);
            P.WaitOnExit(1000);
          end;
          ErrMsg := 'Cancelled';
          Exit(False);
        end;

        if (P.Stderr <> nil) and (P.Stderr.NumBytesAvailable > 0) then
          P.Stderr.Read(Buf, SizeOf(Buf));

        if (P.Output <> nil) and (P.Output.NumBytesAvailable > 0) then
        begin
          BytesRead := P.Output.Read(Buf, SizeOf(Buf));
          if BytesRead > 0 then
          begin
            if MS.Size + BytesRead > 16 * 1024 * 1024 then
            begin
              if P.Running then
              begin
                P.Terminate(1);
                P.WaitOnExit(1000);
              end;
              ErrMsg := 'Remote response exceeded maximum allowed size';
              Exit(False);
            end;
            MS.WriteBuffer(Buf, BytesRead);
          end;
        end
        else
          Sleep(10);
      end;

      if MS.Size > 0 then
      begin
        SetLength(StdOutStr, MS.Size);
        MS.Position := 0;
        MS.ReadBuffer(StdOutStr[1], MS.Size);
      end;

      Result := (P.ExitStatus = 0);
      if not Result then
      begin
        case P.ExitStatus of
          6: ErrMsg := 'DNS error (unable to resolve remote host)';
          7: ErrMsg := 'Connection refused or network unreachable';
          22: ErrMsg := 'HTTP server error (rate limit 429 or access denied 401/403)';
          28: ErrMsg := 'Connection timed out';
          35, 60: ErrMsg := 'System SSL/TLS handshake error';
        else
          ErrMsg := Format('%s exited with code %d', [ExtractFileName(Exe), P.ExitStatus]);
        end;
      end;
    except
      on E: Exception do
        ErrMsg := E.Message;
    end;
  finally
    MS.Free;
    P.Free;
  end;
end;

function HttpGetText(const Url, ApiKey: string; out Body, ErrMsg: string;
  AbortThread: TThread = nil; const UserAgent: string = ''): Boolean;
var
  Exe, UA, CleanKey, HostLower, CurlCfg: string;
begin
  Body := '';
  ErrMsg := '';
  if not IsSafeRemoteHttpsUrl(Url, HostLower) then
  begin
    ErrMsg := 'Blocked unsafe or non-HTTPS URL';
    Exit(False);
  end;

  UA := SanitizeHttpHeaderValue(UserAgent);
  if UA = '' then UA := 'WallCycle-Lazarus/1.0';
  CleanKey := SanitizeHttpHeaderValue(ApiKey);

  Exe := ResolveCurlExecutable;
  if Exe <> '' then
  begin
    if CleanKey <> '' then
    begin
      // Pass X-API-Key via curl stdin config (-K -) so it never appears in process argv
      CurlCfg := 'header = "X-API-Key: ' + EscapeCurlConfigString(CleanKey) + '"' + LineEnding;
      Result := RunCliTransfer(Exe, [
        '-fsSL', '--proto', '=https', '--proto-redir', '=https',
        '--connect-timeout', '8', '--max-time', '20',
        '-A', UA,
        '-K', '-',
        '--',
        Url
      ], Body, ErrMsg, AbortThread, CurlCfg);
    end
    else
      Result := RunCliTransfer(Exe, [
        '-fsSL', '--proto', '=https', '--proto-redir', '=https',
        '--connect-timeout', '8', '--max-time', '20',
        '-A', UA,
        '--',
        Url
      ], Body, ErrMsg, AbortThread);
    Exit;
  end;

  Exe := FindDefaultExecutablePath('wget');
  if Exe <> '' then
  begin
    if CleanKey <> '' then
      Result := RunCliTransfer(Exe, [
        '-qO-', '--timeout=20', '--max-redirect=5',
        '--user-agent=' + UA,
        '--header=X-API-Key: ' + CleanKey,
        '--',
        Url
      ], Body, ErrMsg, AbortThread)
    else
      Result := RunCliTransfer(Exe, [
        '-qO-', '--timeout=20', '--max-redirect=5',
        '--user-agent=' + UA,
        '--',
        Url
      ], Body, ErrMsg, AbortThread);
    Exit;
  end;

  Result := False;
  ErrMsg := 'Neither curl nor wget found in PATH to access online sources';
end;

function ValidateDownloadedImageFile(const FilePath: string;
  out Fmt: TDetectedImageFormat; out Reason: string;
  MinBytes: Int64 = 4096): Boolean;
var
  FS: TFileStream;
  Buf: array[0..31] of Byte;
  ReadCount, I: Integer;
  LeadStr: string;
begin
  Result := False;
  Fmt := ifUnknown;
  Reason := '';

  if (FilePath = '') or (not FileExists(FilePath)) then
  begin
    Reason := 'Downloaded temporary file missing';
    Exit;
  end;

  try
    FS := TFileStream.Create(FilePath, fmOpenRead or fmShareDenyNone);
    try
      if FS.Size < MinBytes then
      begin
        Reason := Format('Downloaded file too small (%d bytes, minimum %d)', [FS.Size, MinBytes]);
        Exit;
      end;

      FillChar(Buf, SizeOf(Buf), 0);
      ReadCount := FS.Read(Buf, SizeOf(Buf));
      if ReadCount < 12 then
      begin
        Reason := 'Downloaded file header truncated';
        Exit;
      end;

      // JPEG: FF D8 FF
      if (Buf[0] = $FF) and (Buf[1] = $D8) and (Buf[2] = $FF) then
      begin
        Fmt := ifJPEG;
        Exit(True);
      end;

      // PNG: 89 50 4E 47 0D 0A 1A 0A
      if (Buf[0] = $89) and (Buf[1] = $50) and (Buf[2] = $4E) and (Buf[3] = $47) and
         (Buf[4] = $0D) and (Buf[5] = $0A) and (Buf[6] = $1A) and (Buf[7] = $0A) then
      begin
        Fmt := ifPNG;
        Exit(True);
      end;

      // WebP: 'RIFF'....'WEBP'
      if (Buf[0] = $52) and (Buf[1] = $49) and (Buf[2] = $46) and (Buf[3] = $46) and
         (Buf[8] = $57) and (Buf[9] = $45) and (Buf[10] = $42) and (Buf[11] = $50) then
      begin
        Fmt := ifWebP;
        Exit(True);
      end;

      // BMP: 'BM'
      if (Buf[0] = $42) and (Buf[1] = $4D) then
      begin
        Fmt := ifBMP;
        Exit(True);
      end;

      LeadStr := '';
      for I := 0 to ReadCount - 1 do
        if Buf[I] >= 32 then
          LeadStr := LeadStr + Chr(Buf[I]);
      LeadStr := LowerCase(Trim(LeadStr));
      if (Pos('<html', LeadStr) > 0) or (Pos('<!doctype', LeadStr) > 0) or
         (Pos('<?xml', LeadStr) > 0) or ((Length(LeadStr) > 0) and (LeadStr[1] in ['<', '{'])) then
        Reason := 'Server returned HTML/text error or rate-limit page instead of an image'
      else
        Reason := 'Downloaded file failed JPEG/PNG/WebP/BMP magic-byte validation';
    finally
      FS.Free;
    end;
  except
    on E: Exception do
      Reason := 'Failed to validate downloaded file: ' + E.Message;
  end;
end;

function HttpDownloadFile(const Url, DestPath, ApiKey: string; out ErrMsg: string;
  AbortThread: TThread = nil; const UserAgent: string = ''): Boolean;
var
  Exe, DummyOut, UA, PartPath, DestDir, ValErr, HostLower: string;
  DlOk: Boolean;
  Fmt: TDetectedImageFormat;
begin
  Result := False;
  ErrMsg := '';
  if Trim(DestPath) = '' then
  begin
    ErrMsg := 'Empty destination path';
    Exit;
  end;

  if not IsSafeRemoteHttpsUrl(Url, HostLower) then
  begin
    ErrMsg := 'Blocked unsafe or non-HTTPS download URL';
    Exit;
  end;

  DestDir := ExtractFileDir(DestPath);
  if (DestDir <> '') and (not DirectoryExists(DestDir)) then
    ForceDirectories(DestDir);

  PartPath := DestPath + '.part';
  if FileExists(PartPath) then
    SysUtils.DeleteFile(PartPath);

  UA := SanitizeHttpHeaderValue(UserAgent);
  if UA = '' then UA := 'WallCycle-Lazarus/1.0';
  // Never forward X-API-Key on image/CDN file downloads (prevents secret leakage across redirects)
  if ApiKey = #0 then Exit;

  DlOk := False;
  Exe := ResolveCurlExecutable;
  if Exe <> '' then
  begin
    DlOk := RunCliTransfer(Exe, [
      '-fsSL', '--proto', '=https', '--proto-redir', '=https',
      '--connect-timeout', '8', '--max-time', '30',
      '-A', UA,
      '-o', PartPath,
      '--',
      Url
    ], DummyOut, ErrMsg, AbortThread);
  end
  else
  begin
    Exe := FindDefaultExecutablePath('wget');
    if Exe <> '' then
    begin
      DlOk := RunCliTransfer(Exe, [
        '-q', '--timeout=30', '--max-redirect=5',
        '--user-agent=' + UA,
        '-O', PartPath,
        '--',
        Url
      ], DummyOut, ErrMsg, AbortThread);
    end
    else
      ErrMsg := 'Neither curl nor wget found in PATH';
  end;

  if (not DlOk) or IsThreadAborted(AbortThread) then
  begin
    if FileExists(PartPath) then
      SysUtils.DeleteFile(PartPath);
    Exit(False);
  end;

  if not ValidateDownloadedImageFile(PartPath, Fmt, ValErr, 4096) then
  begin
    if FileExists(PartPath) then
      SysUtils.DeleteFile(PartPath);
    ErrMsg := ValErr;
    Exit(False);
  end;

  if not AtomicMoveFile(PartPath, DestPath) then
  begin
    if FileExists(PartPath) then
      SysUtils.DeleteFile(PartPath);
    ErrMsg := 'Failed to move validated image into cache';
    Exit(False);
  end;

  Result := True;
end;

{ TWallHavenTagCache }

constructor TWallHavenTagCache.Create(const AFilePath: string);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FFilePath := AFilePath;
  FEntries := TStringList.Create;
  FEntries.CaseSensitive := False;
  FEntries.Sorted := True;
  FEntries.Duplicates := dupIgnore;
  FDirty := False;
end;

destructor TWallHavenTagCache.Destroy;
begin
  try
    SaveIfDirty;
  except
  end;
  ClearEntries;
  FEntries.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TWallHavenTagCache.ClearEntries;
var
  I: Integer;
begin
  for I := 0 to FEntries.Count - 1 do
    FEntries.Objects[I].Free;
  FEntries.Clear;
end;

procedure TWallHavenTagCache.Load;
var
  Root: TJSONObject;
  Arr: TJSONArray;
  TagList: TStringList;
  I, J, ExistingIdx: Integer;
  Key, TagStr: string;
  DummyBackup: Boolean;
begin
  FLock.Enter;
  try
    ClearEntries;
    FDirty := False;
    if FFilePath = '' then Exit;

    Root := LoadJsonObjectWithBackup(FFilePath, DummyBackup);
    if Root = nil then Exit;
    try
      try
        for I := 0 to Root.Count - 1 do
        begin
          Key := SanitizeWallHavenId(Root.Names[I]);
          if Key = '' then Continue;
          if not (Root.Items[I] is TJSONArray) then Continue;
          Arr := TJSONArray(Root.Items[I]);
          TagList := TStringList.Create;
          try
            TagList.CaseSensitive := False;
            TagList.Duplicates := dupIgnore;
            for J := 0 to Arr.Count - 1 do
            begin
              if (Arr.Items[J] = nil) or (Arr.Items[J].JSONType <> jtString) then Continue;
              TagStr := Trim(Arr.Strings[J]);
              if (TagStr <> '') and (TagList.IndexOf(TagStr) < 0) then
                TagList.Add(TagStr);
            end;
            if TagList.Count > 0 then
            begin
              if FEntries.Find(Key, ExistingIdx) then
              begin
                FEntries.Objects[ExistingIdx].Free;
                FEntries.Objects[ExistingIdx] := TagList;
              end
              else
                FEntries.AddObject(Key, TagList);
              TagList := nil;
            end;
          finally
            TagList.Free;
          end;
        end;
      except
        // Ignore corrupt cache file and start clean
      end;
    finally
      Root.Free;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TWallHavenTagCache.SaveIfDirty;
var
  Root: TJSONObject;
  Arr: TJSONArray;
  TagList: TStringList;
  I, J: Integer;
  JsonStr: string;
begin
  FLock.Enter;
  try
    if (not FDirty) or (FFilePath = '') then Exit;

    Root := TJSONObject.Create;
    try
      for I := 0 to FEntries.Count - 1 do
      begin
        TagList := TStringList(FEntries.Objects[I]);
        if (TagList = nil) or (TagList.Count = 0) then Continue;
        Arr := TJSONArray.Create;
        for J := 0 to TagList.Count - 1 do
          if Trim(TagList[J]) <> '' then
            Arr.Add(TagList[J]);
        Root.Add(FEntries[I], Arr);
      end;

      JsonStr := Root.FormatJSON;
      if AtomicWriteJsonFile(FFilePath, JsonStr, False) then
        FDirty := False;
    finally
      Root.Free;
    end;
  finally
    FLock.Leave;
  end;
end;

function TWallHavenTagCache.HasId(const WhId: string): Boolean;
var
  Key: string;
  Idx: Integer;
begin
  Key := SanitizeWallHavenId(WhId);
  if Key = '' then Exit(False);
  FLock.Enter;
  try
    Result := FEntries.Find(Key, Idx);
  finally
    FLock.Leave;
  end;
end;

function TWallHavenTagCache.TryGetTags(const WhId: string; Target: TStrings): Boolean;
var
  Key: string;
  Idx: Integer;
  TagList: TStringList;
begin
  Result := False;
  if Target <> nil then Target.Clear;
  Key := SanitizeWallHavenId(WhId);
  if Key = '' then Exit;

  FLock.Enter;
  try
    if FEntries.Find(Key, Idx) then
    begin
      TagList := TStringList(FEntries.Objects[Idx]);
      if (Target <> nil) and (TagList <> nil) then
        Target.Assign(TagList);
      Result := True;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TWallHavenTagCache.PutTags(const WhId: string; Tags: TStrings);
var
  Key, TagStr: string;
  Idx, I: Integer;
  TagList: TStringList;
begin
  Key := SanitizeWallHavenId(WhId);
  if Key = '' then Exit;

  FLock.Enter;
  try
    if FEntries.Find(Key, Idx) then
      TagList := TStringList(FEntries.Objects[Idx])
    else
    begin
      TagList := TStringList.Create;
      TagList.CaseSensitive := False;
      TagList.Duplicates := dupIgnore;
      FEntries.AddObject(Key, TagList);
    end;

    TagList.Clear;
    if Tags <> nil then
    begin
      for I := 0 to Tags.Count - 1 do
      begin
        TagStr := Trim(Tags[I]);
        if (TagStr <> '') and (TagList.IndexOf(TagStr) < 0) then
          TagList.Add(TagStr);
      end;
    end;
    FDirty := True;
  finally
    FLock.Leave;
  end;
end;

function GetWallHavenTagCache: TWallHavenTagCache;
var
  CachePath: string;
begin
  if GTagCacheLock = nil then Exit(nil);
  GTagCacheLock.Enter;
  try
    if GTagCache = nil then
    begin
      CachePath := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'wallhaven_tags_cache.json';
      GTagCache := TWallHavenTagCache.Create(CachePath);
      GTagCache.Load;
    end;
    Result := GTagCache;
  finally
    GTagCacheLock.Leave;
  end;
end;

{ TWallpaperMetadataCache }

function SanitizeMetaToken(const Token: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '';
  for I := 1 to Length(Token) do
  begin
    Ch := Token[I];
    if Ch in ['a'..'z', 'A'..'Z', '0'..'9', ':', '-', '_'] then
      Result := Result + LowerCase(Ch);
  end;
end;

function CleanOverlayText(const Raw: string): string;
var
  S, OutS: string;
  I: Integer;
  InTag, LastSpace: Boolean;
  Ch: Char;
begin
  S := Raw;
  if S = '' then Exit('');

  // Strip HTML tags
  OutS := '';
  InTag := False;
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if Ch = '<' then
    begin
      InTag := True;
      OutS := OutS + ' ';
    end
    else if Ch = '>' then
      InTag := False
    else if not InTag then
      OutS := OutS + Ch;
  end;

  // Decode common HTML entities
  OutS := StringReplace(OutS, '&nbsp;', ' ', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&quot;', '"', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&apos;', '''', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&#39;', '''', [rfReplaceAll]);
  OutS := StringReplace(OutS, '&#039;', '''', [rfReplaceAll]);
  OutS := StringReplace(OutS, '&#8217;', '''', [rfReplaceAll]);
  OutS := StringReplace(OutS, '&#8216;', '''', [rfReplaceAll]);
  OutS := StringReplace(OutS, '&rsquo;', '''', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&lsquo;', '''', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&#8220;', '"', [rfReplaceAll]);
  OutS := StringReplace(OutS, '&#8221;', '"', [rfReplaceAll]);
  OutS := StringReplace(OutS, '&ldquo;', '"', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&rdquo;', '"', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&#8211;', '-', [rfReplaceAll]);
  OutS := StringReplace(OutS, '&#8212;', ' - ', [rfReplaceAll]);
  OutS := StringReplace(OutS, '&ndash;', '-', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&mdash;', ' - ', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&#8230;', '...', [rfReplaceAll]);
  OutS := StringReplace(OutS, '&hellip;', '...', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&copy;', '(c)', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&#169;', '(c)', [rfReplaceAll]);
  OutS := StringReplace(OutS, '&lt;', '<', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&gt;', '>', [rfReplaceAll, rfIgnoreCase]);
  OutS := StringReplace(OutS, '&amp;', '&', [rfReplaceAll, rfIgnoreCase]);

  // Collapse whitespace / line breaks
  Result := '';
  LastSpace := False;
  for I := 1 to Length(OutS) do
  begin
    Ch := OutS[I];
    if Ch in [#9, #10, #13, ' '] then
    begin
      if not LastSpace then
      begin
        Result := Result + ' ';
        LastSpace := True;
      end;
    end
    else
    begin
      Result := Result + Ch;
      LastSpace := False;
    end;
  end;
  Result := Trim(Result);
end;

function FormatCompactDate(const RawDate: string): string;
var
  S: string;
  I: Integer;
  AllDigits: Boolean;
begin
  S := Trim(RawDate);
  if S = '' then Exit('');
  if (Length(S) >= 10) and (S[5] = '-') and (S[8] = '-') then
    Exit(Copy(S, 1, 10));
  if Length(S) >= 8 then
  begin
    AllDigits := True;
    for I := 1 to 8 do
      if not (S[I] in ['0'..'9']) then
      begin
        AllDigits := False;
        Break;
      end;
    if AllDigits then
      Exit(Copy(S, 1, 4) + '-' + Copy(S, 5, 2) + '-' + Copy(S, 7, 2));
  end;
  Result := S;
end;

procedure SplitBingCopyright(const RawCopy: string; out DescOut, CreditOut: string);
var
  Clean: string;
  P: Integer;
begin
  Clean := CleanOverlayText(RawCopy);
  DescOut := Clean;
  CreditOut := '';
  if Clean = '' then Exit;

  P := Pos('(©', Clean);
  if P = 0 then P := Pos('((c)', LowerCase(Clean));
  if P = 0 then P := Pos('(c)', LowerCase(Clean));
  if P > 1 then
  begin
    DescOut := Trim(Copy(Clean, 1, P - 1));
    CreditOut := Trim(Copy(Clean, P, Length(Clean)));
    if (Length(CreditOut) >= 2) and (CreditOut[1] = '(') and (CreditOut[Length(CreditOut)] = ')') then
      CreditOut := Trim(Copy(CreditOut, 2, Length(CreditOut) - 2));
  end;
end;

function GetJsonStringOrRendered(Obj: TJSONObject; const FieldName: string): string;
var
  Item: TJSONData;
begin
  Result := '';
  if Obj = nil then Exit;
  Item := Obj.Find(FieldName);
  if Item = nil then Exit;
  if Item.JSONType = jtString then
    Result := Item.AsString
  else if Item is TJSONObject then
    Result := TJSONObject(Item).Get('rendered', '');
end;

function ExtractJsonFieldValueInRange(const S: string; StartPos, EndPos: Integer;
  const FieldName: string): string;
var
  Needle, RawVal: string;
  P, K: Integer;
  Ch: Char;
begin
  Result := '';
  if (StartPos < 1) then StartPos := 1;
  if (EndPos > Length(S)) then EndPos := Length(S);
  if StartPos >= EndPos then Exit;

  Needle := '"' + FieldName + '"';
  P := PosEx(Needle, S, StartPos);
  while (P > 0) and (P < EndPos) do
  begin
    K := P + Length(Needle);
    while (K <= EndPos) and (S[K] in [' ', #9, #10, #13]) do Inc(K);
    if (K <= EndPos) and (S[K] = ':') then
    begin
      Inc(K);
      while (K <= EndPos) and (S[K] in [' ', #9, #10, #13]) do Inc(K);
      if (K <= EndPos) and (S[K] = '"') then
      begin
        Inc(K);
        RawVal := '';
        while K <= EndPos do
        begin
          Ch := S[K];
          if (Ch = '\') and (K < EndPos) then
          begin
            Inc(K);
            case S[K] of
              '"': RawVal := RawVal + '"';
              '\': RawVal := RawVal + '\';
              '/': RawVal := RawVal + '/';
              'n', 'r', 't': RawVal := RawVal + ' ';
            else
              RawVal := RawVal + S[K];
            end;
          end
          else if Ch = '"' then
            Break
          else
            RawVal := RawVal + Ch;
          Inc(K);
        end;
        Result := CleanOverlayText(RawVal);
        if (Result <> '') and (Pos('http://', LowerCase(Result)) <> 1) and
           (Pos('https://', LowerCase(Result)) <> 1) then
          Exit;
      end;
    end;
    P := PosEx(Needle, S, P + Length(Needle));
  end;
  Result := '';
end;

procedure ExtractNatGeoMetadataNear(const CleanText: string; FoundPos: Integer;
  out TitleStr, DescStr, CreditStr: string);
var
  WinStart, WinEnd, OpenBrace, CloseBrace, Depth, K: Integer;
begin
  TitleStr := '';
  DescStr := '';
  CreditStr := '';
  if (FoundPos < 1) or (FoundPos > Length(CleanText)) then Exit;

  // Locate nearest enclosing JSON object around the image URL (bounded to +/-1800 chars)
  WinStart := Max(1, FoundPos - 1800);
  WinEnd := Min(Length(CleanText), FoundPos + 1800);

  OpenBrace := WinStart;
  Depth := 0;
  for K := FoundPos downto WinStart do
  begin
    if CleanText[K] = '}' then
      Inc(Depth)
    else if CleanText[K] = '{' then
    begin
      if Depth = 0 then
      begin
        OpenBrace := K;
        Break;
      end
      else
        Dec(Depth);
    end;
  end;

  CloseBrace := WinEnd;
  Depth := 0;
  for K := FoundPos to WinEnd do
  begin
    if CleanText[K] = '{' then
      Inc(Depth)
    else if CleanText[K] = '}' then
    begin
      if Depth = 0 then
      begin
        CloseBrace := K;
        Break;
      end
      else
        Dec(Depth);
    end;
  end;

  TitleStr := ExtractJsonFieldValueInRange(CleanText, OpenBrace, CloseBrace, 'title');
  if TitleStr = '' then
    TitleStr := ExtractJsonFieldValueInRange(CleanText, OpenBrace, CloseBrace, 'headline');

  DescStr := ExtractJsonFieldValueInRange(CleanText, OpenBrace, CloseBrace, 'caption');
  if DescStr = '' then
    DescStr := ExtractJsonFieldValueInRange(CleanText, OpenBrace, CloseBrace, 'dsc');
  if DescStr = '' then
    DescStr := ExtractJsonFieldValueInRange(CleanText, OpenBrace, CloseBrace, 'description');
  if DescStr = '' then
    DescStr := ExtractJsonFieldValueInRange(CleanText, OpenBrace, CloseBrace, 'altText');
  if DescStr = '' then
    DescStr := ExtractJsonFieldValueInRange(CleanText, OpenBrace, CloseBrace, 'alt');

  CreditStr := ExtractJsonFieldValueInRange(CleanText, OpenBrace, CloseBrace, 'credit');
  if CreditStr = '' then
    CreditStr := ExtractJsonFieldValueInRange(CleanText, OpenBrace, CloseBrace, 'creditName');

  // If object was just the inner image wrapper, look slightly wider for caption/title
  if (TitleStr = '') and (DescStr = '') then
  begin
    TitleStr := ExtractJsonFieldValueInRange(CleanText, WinStart, WinEnd, 'title');
    DescStr := ExtractJsonFieldValueInRange(CleanText, WinStart, WinEnd, 'caption');
    if DescStr = '' then
      DescStr := ExtractJsonFieldValueInRange(CleanText, WinStart, WinEnd, 'altText');
    if DescStr = '' then
      DescStr := ExtractJsonFieldValueInRange(CleanText, WinStart, WinEnd, 'alt');
    if CreditStr = '' then
      CreditStr := ExtractJsonFieldValueInRange(CleanText, WinStart, WinEnd, 'credit');
  end;

  if Length(TitleStr) < 3 then TitleStr := '';
  if Length(DescStr) < 6 then DescStr := '';
  if SameText(TitleStr, DescStr) then DescStr := '';
end;

constructor TWallpaperMetadataCache.Create(const AFilePath: string);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FFilePath := AFilePath;
  FEntries := TStringList.Create;
  FEntries.CaseSensitive := False;
  FEntries.Sorted := True;
  FEntries.Duplicates := dupIgnore;
  FDirty := False;
end;

destructor TWallpaperMetadataCache.Destroy;
begin
  try
    SaveIfDirty;
  except
  end;
  ClearEntries;
  FEntries.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TWallpaperMetadataCache.ClearEntries;
var
  I: Integer;
begin
  for I := 0 to FEntries.Count - 1 do
    FEntries.Objects[I].Free;
  FEntries.Clear;
end;

procedure TWallpaperMetadataCache.Load;
var
  Root, ItemObj: TJSONObject;
  MetaObj: TWallpaperMetaObject;
  I, ExistingIdx: Integer;
  Key: string;
  DummyBackup: Boolean;
begin
  FLock.Enter;
  try
    ClearEntries;
    FDirty := False;
    if FFilePath = '' then Exit;

    Root := LoadJsonObjectWithBackup(FFilePath, DummyBackup);
    if Root = nil then Exit;
    try
      try
        for I := 0 to Root.Count - 1 do
        begin
          Key := SanitizeMetaToken(Root.Names[I]);
          if Key = '' then Continue;
          if not (Root.Items[I] is TJSONObject) then Continue;
          ItemObj := TJSONObject(Root.Items[I]);
          MetaObj := TWallpaperMetaObject.Create;
          MetaObj.Entry.SourceLabel := Trim(ItemObj.Get('source', ''));
          MetaObj.Entry.DateStr := Trim(ItemObj.Get('date', ''));
          MetaObj.Entry.Title := Trim(ItemObj.Get('title', ''));
          MetaObj.Entry.Description := Trim(ItemObj.Get('description', ''));
          MetaObj.Entry.Credit := Trim(ItemObj.Get('credit', ''));
          if (MetaObj.Entry.Title = '') and (MetaObj.Entry.Description = '') then
          begin
            MetaObj.Free;
            Continue;
          end;
          if FEntries.Find(Key, ExistingIdx) then
          begin
            FEntries.Objects[ExistingIdx].Free;
            FEntries.Objects[ExistingIdx] := MetaObj;
          end
          else
            FEntries.AddObject(Key, MetaObj);
        end;
      except
        // Ignore corrupt metadata cache file
      end;
    finally
      Root.Free;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TWallpaperMetadataCache.SaveIfDirty;
var
  Root, ItemObj: TJSONObject;
  MetaObj: TWallpaperMetaObject;
  I: Integer;
  JsonStr: string;
begin
  FLock.Enter;
  try
    if (not FDirty) or (FFilePath = '') then Exit;

    Root := TJSONObject.Create;
    try
      for I := 0 to FEntries.Count - 1 do
      begin
        MetaObj := TWallpaperMetaObject(FEntries.Objects[I]);
        if MetaObj = nil then Continue;
        if (MetaObj.Entry.Title = '') and (MetaObj.Entry.Description = '') then Continue;
        ItemObj := TJSONObject.Create;
        ItemObj.Add('source', MetaObj.Entry.SourceLabel);
        if MetaObj.Entry.DateStr <> '' then
          ItemObj.Add('date', MetaObj.Entry.DateStr);
        if MetaObj.Entry.Title <> '' then
          ItemObj.Add('title', MetaObj.Entry.Title);
        if MetaObj.Entry.Description <> '' then
          ItemObj.Add('description', MetaObj.Entry.Description);
        if MetaObj.Entry.Credit <> '' then
          ItemObj.Add('credit', MetaObj.Entry.Credit);
        Root.Add(FEntries[I], ItemObj);
      end;

      JsonStr := Root.FormatJSON;
      if AtomicWriteJsonFile(FFilePath, JsonStr, False) then
        FDirty := False;
    finally
      Root.Free;
    end;
  finally
    FLock.Leave;
  end;
end;

function TWallpaperMetadataCache.TryGetMeta(const Token: string;
  out Entry: TWallpaperMetaEntry): Boolean;
var
  Key: string;
  Idx: Integer;
  MetaObj: TWallpaperMetaObject;
begin
  Result := False;
  Entry.SourceLabel := '';
  Entry.DateStr := '';
  Entry.Title := '';
  Entry.Description := '';
  Entry.Credit := '';
  Key := SanitizeMetaToken(Token);
  if Key = '' then Exit;

  FLock.Enter;
  try
    if FEntries.Find(Key, Idx) then
    begin
      MetaObj := TWallpaperMetaObject(FEntries.Objects[Idx]);
      if MetaObj <> nil then
      begin
        Entry := MetaObj.Entry;
        Result := (Entry.Title <> '') or (Entry.Description <> '');
      end;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TWallpaperMetadataCache.PutMeta(const Token: string;
  const Entry: TWallpaperMetaEntry);
var
  Key: string;
  Idx: Integer;
  MetaObj: TWallpaperMetaObject;
begin
  Key := SanitizeMetaToken(Token);
  if Key = '' then Exit;
  if (Trim(Entry.Title) = '') and (Trim(Entry.Description) = '') then Exit;

  FLock.Enter;
  try
    if FEntries.Find(Key, Idx) then
      MetaObj := TWallpaperMetaObject(FEntries.Objects[Idx])
    else
    begin
      MetaObj := TWallpaperMetaObject.Create;
      FEntries.AddObject(Key, MetaObj);
    end;
    MetaObj.Entry := Entry;
    FDirty := True;
  finally
    FLock.Leave;
  end;
end;

function GetWallpaperMetaCache: TWallpaperMetadataCache;
var
  CachePath: string;
begin
  if GTagCacheLock = nil then Exit(nil);
  GTagCacheLock.Enter;
  try
    if GMetaCache = nil then
    begin
      CachePath := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'wallpaper_meta_cache.json';
      GMetaCache := TWallpaperMetadataCache.Create(CachePath);
      GMetaCache.Load;
    end;
    Result := GMetaCache;
  finally
    GTagCacheLock.Leave;
  end;
end;

procedure StoreOnlineMeta(const Token, SourceLabel, RawDate, RawTitle,
  RawDesc, RawCredit: string);
var
  MC: TWallpaperMetadataCache;
  E: TWallpaperMetaEntry;
begin
  E.SourceLabel := Trim(SourceLabel);
  E.DateStr := FormatCompactDate(RawDate);
  E.Title := CleanOverlayText(RawTitle);
  E.Description := CleanOverlayText(RawDesc);
  E.Credit := CleanOverlayText(RawCredit);
  if SameText(E.Title, E.Description) then
    E.Description := '';
  if (E.Credit <> '') and (Pos(LowerCase(E.Credit), LowerCase(E.Description)) > 0) then
    E.Credit := '';
  if (E.Title = '') and (E.Description = '') then Exit;
  MC := GetWallpaperMetaCache;
  if MC <> nil then
    MC.PutMeta(Token, E);
end;

function FetchWallHavenTagsSync(const WhId, ApiKey: string;
  TargetTags: TStrings; out ErrMsg: string; AbortThread: TThread): Boolean;
var
  CleanId, Url, JsonText, TagName: string;
  Data: TJSONData;
  Root, DataObj, TagObj: TJSONObject;
  TagsArr: TJSONArray;
  I: Integer;
begin
  Result := False;
  ErrMsg := '';
  if TargetTags <> nil then TargetTags.Clear;

  CleanId := SanitizeWallHavenId(WhId);
  if CleanId = '' then
  begin
    ErrMsg := 'Invalid WallHaven ID';
    Exit;
  end;

  Url := 'https://wallhaven.cc/api/v1/w/' + CleanId;
  if not HttpGetText(Url, ApiKey, JsonText, ErrMsg, AbortThread) then
    Exit;

  Data := nil;
  try
    try
      Data := GetJSON(JsonText);
    except
      on E: Exception do
      begin
        ErrMsg := 'Invalid WallHaven tag JSON: ' + E.Message;
        Exit;
      end;
    end;

    if not (Data is TJSONObject) then
    begin
      ErrMsg := 'Unexpected WallHaven tag payload';
      Exit;
    end;

    Root := TJSONObject(Data);
    DataObj := Root.Get('data', TJSONObject(nil));
    if DataObj = nil then
    begin
      ErrMsg := 'WallHaven wallpaper metadata not found';
      Exit;
    end;

    TagsArr := DataObj.Get('tags', TJSONArray(nil));
    if (TagsArr <> nil) and (TargetTags <> nil) then
    begin
      for I := 0 to TagsArr.Count - 1 do
      begin
        if not (TagsArr.Items[I] is TJSONObject) then Continue;
        TagObj := TJSONObject(TagsArr.Items[I]);
        TagName := Trim(TagObj.Get('name', ''));
        if (TagName <> '') and (TargetTags.IndexOf(TagName) < 0) then
          TargetTags.Add(TagName);
      end;
    end;

    Result := True;
  finally
    Data.Free;
  end;
end;

{ TWallHavenTagFetchThread }

constructor TWallHavenTagFetchThread.Create(const AWhIds: array of string;
  const AApiKey: string; ACache: TWallHavenTagCache);
var
  I, Count: Integer;
  CleanId: string;
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FLock := TCriticalSection.Create;
  FApiKey := AApiKey;
  FCache := ACache;
  FFetchedIds := TStringList.Create;
  FFetchedIds.CaseSensitive := False;
  FFailedIds := TStringList.Create;
  FFailedIds.CaseSensitive := False;
  FFetchedTagTotal := 0;
  FLastError := '';

  Count := 0;
  SetLength(FTargetIds, Length(AWhIds));
  for I := Low(AWhIds) to High(AWhIds) do
  begin
    CleanId := SanitizeWallHavenId(AWhIds[I]);
    if CleanId <> '' then
    begin
      FTargetIds[Count] := CleanId;
      Inc(Count);
    end;
  end;
  SetLength(FTargetIds, Count);

  FRunning := True;
  Start;
end;

destructor TWallHavenTagFetchThread.Destroy;
begin
  inherited Destroy;
  FFailedIds.Free;
  FFetchedIds.Free;
  FLock.Free;
end;

procedure TWallHavenTagFetchThread.Execute;
var
  I: Integer;
  WhId, ErrMsg: string;
  Tags: TStringList;
begin
  Tags := TStringList.Create;
  try
    for I := 0 to High(FTargetIds) do
    begin
      if Terminated then Break;
      if I > 0 then Sleep(150);
      if Terminated then Break;

      WhId := FTargetIds[I];
      if (FCache <> nil) and FCache.HasId(WhId) then
        Continue;

      Tags.Clear;
      if FetchWallHavenTagsSync(WhId, FApiKey, Tags, ErrMsg, Self) then
      begin
        if FCache <> nil then
          FCache.PutTags(WhId, Tags);
        FLock.Enter;
        try
          FFetchedIds.Add(WhId);
          Inc(FFetchedTagTotal, Tags.Count);
        finally
          FLock.Leave;
        end;
      end
      else if not Terminated then
      begin
        FLock.Enter;
        try
          FFailedIds.Add(WhId);
          if ErrMsg <> '' then
            FLastError := Format('WallHaven tags (%s): %s', [WhId, ErrMsg]);
        finally
          FLock.Leave;
        end;
      end;
    end;

    if (not Terminated) and (FCache <> nil) then
      FCache.SaveIfDirty;
  finally
    Tags.Free;
    FLock.Enter;
    try
      FRunning := False;
    finally
      FLock.Leave;
    end;
  end;
end;

function TWallHavenTagFetchThread.IsRunning: Boolean;
begin
  FLock.Enter;
  try
    Result := FRunning;
  finally
    FLock.Leave;
  end;
end;

function TWallHavenTagFetchThread.IsTrackingId(const WhId: string): Boolean;
var
  CleanId: string;
  I: Integer;
begin
  Result := False;
  CleanId := SanitizeWallHavenId(WhId);
  if CleanId = '' then Exit;
  for I := 0 to High(FTargetIds) do
    if SameText(FTargetIds[I], CleanId) then
      Exit(True);
end;

function TWallHavenTagFetchThread.ConsumeResult(FetchedIds, FailedIds: TStrings;
  out TotalTagsFetched: Integer; out LastErr: string): Boolean;
begin
  Result := False;
  TotalTagsFetched := 0;
  LastErr := '';
  if FetchedIds <> nil then FetchedIds.Clear;
  if FailedIds <> nil then FailedIds.Clear;

  FLock.Enter;
  try
    if not FRunning then
    begin
      if FetchedIds <> nil then
        FetchedIds.Assign(FFetchedIds);
      if FailedIds <> nil then
        FailedIds.Assign(FFailedIds);
      TotalTagsFetched := FFetchedTagTotal;
      LastErr := FLastError;
      Result := True;
    end;
  finally
    FLock.Leave;
  end;
end;

function BuildSearchUrl(const ApiAtLeast, ApiRatio: string;
  const Src: TWallHavenSourceSnapshot; const SortOverride: string;
  PageNum: Integer): string;
var
  SortMode: string;
begin
  SortMode := SortOverride;
  if SortMode = '' then SortMode := Src.Sorting;
  if SortMode = '' then SortMode := 'toplist';

  Result := 'https://wallhaven.cc/api/v1/search?q=' + UrlEncodeParam(Src.Target) +
    '&categories=' + UrlEncodeParam(Src.Categories) +
    '&purity=' + UrlEncodeParam(Src.Purity) +
    '&sorting=' + UrlEncodeParam(SortMode) +
    '&page=' + IntToStr(PageNum);

  if SameText(SortMode, 'toplist') then
    Result := Result + '&topRange=1y';

  if (Trim(ApiAtLeast) <> '') and (not SameText(Trim(ApiAtLeast), 'any')) then
    Result := Result + '&atleast=' + UrlEncodeParam(ApiAtLeast);

  if (Trim(ApiRatio) <> '') and (not SameText(Trim(ApiRatio), 'any')) then
    Result := Result + '&ratios=' + UrlEncodeParam(ApiRatio);
end;

procedure ResetFetchStats(out S: TWallHavenFetchStats);
begin
  S.QueryUrl := '';
  S.PagesScanned := 0;
  S.CandidatesExamined := 0;
  S.RejectedByPalette := 0;
  S.RejectedByPixels := 0;
  S.DownloadedCount := 0;
  S.PrunedCount := 0;
  S.LastError := '';
end;

function Fnv1a32Hex(const S: string): string;
var
  I: Integer;
  H: Cardinal;
begin
  H := 2166136261;
  {$PUSH}{$Q-}{$R-}
  for I := 1 to Length(S) do
    H := (H xor Ord(S[I])) * 16777619;
  {$POP}
  Result := LowerCase(IntToHex(H, 8));
end;

function IsEntryBlacklisted(Blacklist: TStrings; const FilePath, ImgIdOrToken: string): Boolean;
var
  I: Integer;
  Token, Entry: string;
begin
  Result := False;
  if Blacklist = nil then Exit;
  Token := '';
  if Trim(ImgIdOrToken) <> '' then
  begin
    if Pos(':', ImgIdOrToken) > 0 then
      Token := LowerCase(Trim(ImgIdOrToken))
    else
      Token := 'wh:' + LowerCase(Trim(ImgIdOrToken));
  end;

  for I := 0 to Blacklist.Count - 1 do
  begin
    Entry := Trim(Blacklist[I]);
    if Entry = '' then Continue;
    if (Token <> '') and SameText(Entry, Token) then Exit(True);
    if (FilePath <> '') and SameFileName(Entry, FilePath) then Exit(True);
  end;
end;

function DownloadAndValidateCandidate(
  const ImgUrl, LocalPath, ApiKey, UserAgent, BlacklistToken: string;
  DarkFilterEnabled: Boolean; MaxLum, IconZoneLum: Double; CheckIconZone: Boolean;
  Cache: TLuminanceCache; Blacklist: TStrings; AbortThread: TThread;
  var FetchStats: TWallHavenFetchStats; var NewDownloads: Integer;
  var LastDlErr: string; DownloadedFiles: TStrings;
  const FallbackUrl: string = ''): Boolean;
var
  IsNewFile, DlOk: Boolean;
  DlErr: string;
  LumStats: TLuminanceStats;
begin
  Result := False;
  if (ImgUrl = '') or (LocalPath = '') then Exit;
  if IsEntryBlacklisted(Blacklist, LocalPath, BlacklistToken) then Exit;

  IsNewFile := not FileExists(LocalPath);
  if IsNewFile then
  begin
    DlOk := HttpDownloadFile(ImgUrl, LocalPath, ApiKey, DlErr, AbortThread, UserAgent);
    if DlOk and (DetectImageFormat(LocalPath) = ifUnknown) then
    begin
      DlOk := False;
      DlErr := 'Downloaded file not recognized as a valid image';
      if FileExists(LocalPath) then DeleteFile(LocalPath);
    end;

    if (not DlOk) and (not IsThreadAborted(AbortThread)) and
       (Trim(FallbackUrl) <> '') and (not SameText(Trim(FallbackUrl), Trim(ImgUrl))) then
    begin
      if FileExists(LocalPath) then DeleteFile(LocalPath);
      DlOk := HttpDownloadFile(FallbackUrl, LocalPath, ApiKey, DlErr, AbortThread, UserAgent);
      if DlOk and (DetectImageFormat(LocalPath) = ifUnknown) then
      begin
        DlOk := False;
        DlErr := 'Fallback file not recognized as a valid image';
        if FileExists(LocalPath) then DeleteFile(LocalPath);
      end;
    end;

    if not DlOk then
    begin
      if DlErr <> '' then LastDlErr := DlErr;
      if FileExists(LocalPath) then DeleteFile(LocalPath);
      Exit;
    end;
  end;

  if DarkFilterEnabled then
  begin
    if not IsImageDarkEnough(LocalPath, MaxLum, IconZoneLum, CheckIconZone, LumStats, Cache) then
    begin
      Inc(FetchStats.RejectedByPixels);
      DeleteFile(LocalPath);
      Exit;
    end;
  end
  else
  begin
    if (Cache = nil) or (not Cache.TryGet(LocalPath, LumStats)) then
    begin
      LumStats := AnalyzeImageLuminance(LocalPath);
      if (Cache <> nil) and LumStats.Valid then
        Cache.Put(LocalPath, LumStats);
    end;
    if not LumStats.Valid then
    begin
      DeleteFile(LocalPath);
      Exit;
    end;
  end;

  DownloadedFiles.Add(LocalPath);
  Inc(FetchStats.DownloadedCount);
  if IsNewFile then
    Inc(NewDownloads);
  Result := True;
end;

function FetchWallHavenSnapshot(const Src: TWallHavenSourceSnapshot;
  const ApiKey, AtLeast, Ratio: string; MaxPages, MaxToDownload: Integer;
  DarkFilterEnabled: Boolean; MaxLum, IconZoneLum: Double; CheckIconZone: Boolean;
  Cache: TLuminanceCache; Blacklist: TStrings; AbortThread: TThread;
  out DownloadedFiles: TStringList): TWallHavenFetchStats;
var
  Url, JsonText, HttpErr, DlErr, LastDlErr, ImgId, ImgUrl, Ext, LocalPath: string;
  Data: TJSONData;
  Root, MetaObj, Item: TJSONObject;
  Items, ColorsArr: TJSONArray;
  I, J, PageNum, LastPage, NewDownloads: Integer;
  Palette: array of string;
  PalLum: Double;
  Stats: TLuminanceStats;
  ActiveSort: string;
  IsNewFile: Boolean;
begin
  DownloadedFiles := TStringList.Create;
  Result.QueryUrl := '';
  Result.PagesScanned := 0;
  Result.CandidatesExamined := 0;
  Result.RejectedByPalette := 0;
  Result.RejectedByPixels := 0;
  Result.DownloadedCount := 0;
  Result.PrunedCount := 0;
  Result.LastError := '';

  if Src.SubDir = '' then Exit;
  ForceDirectories(Src.SubDir);

  ActiveSort := Src.Sorting;
  MaxPages := Max(1, MaxPages);
  LastPage := MaxPages;
  NewDownloads := 0;
  LastDlErr := '';

  for PageNum := 1 to MaxPages do
  begin
    if IsThreadAborted(AbortThread) then Break;
    if (NewDownloads >= MaxToDownload) or (PageNum > LastPage) then Break;
    if PageNum > 1 then Sleep(120);
    if IsThreadAborted(AbortThread) then Break;

    Url := BuildSearchUrl(AtLeast, Ratio, Src, ActiveSort, PageNum);
    Result.QueryUrl := Url;

    Data := nil;
    try
      if not HttpGetText(Url, ApiKey, JsonText, HttpErr, AbortThread) then
      begin
        if (not IsThreadAborted(AbortThread)) and (PageNum = 1) and (Result.DownloadedCount = 0) then
          Result.LastError := 'WallHaven HTTP error: ' + HttpErr;
        Break;
      end;

      try
        Data := GetJSON(JsonText);
      except
        on E: Exception do
        begin
          if (PageNum = 1) and (Result.DownloadedCount = 0) then
            Result.LastError := 'Invalid JSON response: ' + E.Message;
          Break;
        end;
      end;

      if not (Data is TJSONObject) then Break;
      Root := TJSONObject(Data);
      Items := Root.Get('data', TJSONArray(nil));

      // If toplist returned 0 items on page 1, fallback automatically to favorites (all-time)
      if ((Items = nil) or (Items.Count = 0)) and (PageNum = 1) and SameText(ActiveSort, 'toplist') then
      begin
        FreeAndNil(Data);
        ActiveSort := 'favorites';
        Url := BuildSearchUrl(AtLeast, Ratio, Src, ActiveSort, 1);
        Result.QueryUrl := Url;
        if HttpGetText(Url, ApiKey, JsonText, HttpErr, AbortThread) then
        begin
          try
            Data := GetJSON(JsonText);
            if Data is TJSONObject then
            begin
              Root := TJSONObject(Data);
              Items := Root.Get('data', TJSONArray(nil));
            end;
          except
            Items := nil;
          end;
        end;
      end;

      if (Items = nil) or (Items.Count = 0) then Break;
      Inc(Result.PagesScanned);

      MetaObj := Root.Get('meta', TJSONObject(nil));
      if MetaObj <> nil then
        LastPage := Max(1, MetaObj.Get('last_page', MaxPages));

      for I := 0 to Items.Count - 1 do
      begin
        if IsThreadAborted(AbortThread) then Break;
        if NewDownloads >= MaxToDownload then Break;
        if not (Items.Items[I] is TJSONObject) then Continue;
        Item := TJSONObject(Items.Items[I]);
        Inc(Result.CandidatesExamined);

        ImgId := SanitizeIdToken(Item.Get('id', ''));
        ImgUrl := Trim(Item.Get('path', ''));
        if (ImgId = '') or (ImgUrl = '') or (not IsAllowedWallHavenImageUrl(ImgUrl)) then Continue;

        Ext := ExtractSafeImageExt(ImgUrl);
        LocalPath := IncludeTrailingPathDelimiter(Src.SubDir) + 'wallhaven-' + ImgId + Ext;
        if IsEntryBlacklisted(Blacklist, LocalPath, ImgId) then
          Continue;

        // Step 1: Fast pre-filter using WallHaven's 5 dominant palette colors
        ColorsArr := Item.Get('colors', TJSONArray(nil));
        if (ColorsArr <> nil) and (ColorsArr.Count > 0) and DarkFilterEnabled then
        begin
          SetLength(Palette, ColorsArr.Count);
          for J := 0 to ColorsArr.Count - 1 do
            if ColorsArr.Items[J] is TJSONString then
              Palette[J] := ColorsArr.Strings[J]
            else
              Palette[J] := '';
          PalLum := EstimateHexPaletteLuminance(Palette);
          if PalLum > (MaxLum + 0.07) then
          begin
            Inc(Result.RejectedByPalette);
            Continue;
          end;
        end;

        IsNewFile := not FileExists(LocalPath);
        if IsNewFile then
        begin
          if not HttpDownloadFile(ImgUrl, LocalPath, '', DlErr, AbortThread) then
          begin
            if DlErr <> '' then LastDlErr := DlErr;
            if FileExists(LocalPath) then DeleteFile(LocalPath);
            if IsThreadAborted(AbortThread) then Break;
            Continue;
          end;
          if DetectImageFormat(LocalPath) = ifUnknown then
          begin
            LastDlErr := 'Downloaded file not recognized as a valid image';
            if FileExists(LocalPath) then DeleteFile(LocalPath);
            Continue;
          end;
        end;

        // Step 2: Always verify image integrity; also check BT.709 luminance if DarkFilterEnabled
        if DarkFilterEnabled then
        begin
          if not IsImageDarkEnough(LocalPath, MaxLum, IconZoneLum, CheckIconZone, Stats, Cache) then
          begin
            Inc(Result.RejectedByPixels);
            DeleteFile(LocalPath);
            Continue;
          end;
        end
        else
        begin
          if (Cache = nil) or (not Cache.TryGet(LocalPath, Stats)) then
          begin
            Stats := AnalyzeImageLuminance(LocalPath);
            if (Cache <> nil) and Stats.Valid then
              Cache.Put(LocalPath, Stats);
          end;
          if not Stats.Valid then
          begin
            DeleteFile(LocalPath);
            Continue;
          end;
        end;

        DownloadedFiles.Add(LocalPath);
        Inc(Result.DownloadedCount);
        if IsNewFile then
          Inc(NewDownloads);
      end;
    finally
      FreeAndNil(Data);
    end;
  end;

  if (not IsThreadAborted(AbortThread)) and (Result.DownloadedCount = 0) and (Result.LastError = '') then
  begin
    if Result.CandidatesExamined = 0 then
      Result.LastError := Format('WallHaven: 0 results found for "%s" (try a broader query or check Purity/API Key).', [Src.Target])
    else if LastDlErr <> '' then
      Result.LastError := 'WallHaven image download error: ' + LastDlErr;
  end;
end;

function NormalizeBingUrl(const RawUrl: string): string;
var
  S, HostLower: string;
begin
  S := Trim(RawUrl);
  if S = '' then Exit('');
  if AnsiStartsText('http://', S) then
    Result := 'https://' + Copy(S, 8, Length(S))
  else if AnsiStartsText('https://', S) then
    Result := S
  else if Pos('//', S) = 1 then
    Result := 'https:' + S
  else if S[1] = '/' then
    Result := 'https://www.bing.com' + S
  else
    Result := 'https://www.bing.com/' + S;

  if not IsSafeRemoteHttpsUrl(Result, HostLower) then
    Result := '';
end;

function FetchBingSnapshot(const Src: TWallHavenSourceSnapshot;
  MaxToDownload: Integer; DarkFilterEnabled: Boolean;
  MaxLum, IconZoneLum: Double; CheckIconZone: Boolean;
  Cache: TLuminanceCache; Blacklist: TStrings; AbortThread: TThread;
  out DownloadedFiles: TStringList): TWallHavenFetchStats;
var
  Market, Url, JsonText, HttpErr, LastDlErr: string;
  UrlBase, RelUrl, StartDate, Hsh, PrimaryUrl, FallbackUrl, ImgId, LocalPath: string;
  TitleStr, CopyrightStr, DescStr, CreditStr: string;
  WantUHD: Boolean;
  WantedCount, BatchIdx, BatchStart, BatchN, I, NewDownloads: Integer;
  Data: TJSONData;
  Root, Item: TJSONObject;
  Items: TJSONArray;
begin
  DownloadedFiles := TStringList.Create;
  ResetFetchStats(Result);
  if Trim(Src.SubDir) = '' then Exit;
  ForceDirectories(Src.SubDir);

  Market := Trim(Src.Target);
  if Market = '' then Market := 'en-US';
  WantUHD := not SameText(Trim(Src.Sorting), '1080p');
  WantedCount := EnsureRange(StrToIntDef(Trim(Src.Categories), 8), 1, 16);
  if MaxToDownload > 0 then
    WantedCount := Min(WantedCount, MaxToDownload);

  NewDownloads := 0;
  LastDlErr := '';

  for BatchIdx := 0 to 1 do
  begin
    if IsThreadAborted(AbortThread) then Break;
    if Result.DownloadedCount >= WantedCount then Break;
    BatchStart := BatchIdx * 8;
    if BatchStart >= WantedCount then Break;
    BatchN := Min(8, WantedCount - BatchStart);
    if BatchIdx > 0 then Sleep(120);

    Url := Format('https://www.bing.com/HPImageArchive.aspx?format=js&idx=%d&n=%d&mkt=%s',
      [BatchStart, BatchN, UrlEncodeParam(Market)]);
    Result.QueryUrl := Url;

    Data := nil;
    try
      if not HttpGetText(Url, '', JsonText, HttpErr, AbortThread) then
      begin
        if (not IsThreadAborted(AbortThread)) and (Result.DownloadedCount = 0) then
          Result.LastError := 'Bing POTD HTTP error: ' + HttpErr;
        Break;
      end;

      try
        Data := GetJSON(JsonText);
      except
        on E: Exception do
        begin
          if Result.DownloadedCount = 0 then
            Result.LastError := 'Bing POTD invalid JSON: ' + E.Message;
          Break;
        end;
      end;

      if not (Data is TJSONObject) then Break;
      Root := TJSONObject(Data);
      Items := Root.Get('images', TJSONArray(nil));
      if (Items = nil) or (Items.Count = 0) then Break;
      Inc(Result.PagesScanned);

      for I := 0 to Items.Count - 1 do
      begin
        if IsThreadAborted(AbortThread) then Break;
        if Result.DownloadedCount >= WantedCount then Break;
        if not (Items.Items[I] is TJSONObject) then Continue;
        Item := TJSONObject(Items.Items[I]);
        Inc(Result.CandidatesExamined);

        UrlBase := Trim(Item.Get('urlbase', ''));
        RelUrl := Trim(Item.Get('url', ''));
        StartDate := SanitizeIdToken(Item.Get('startdate', ''));
        Hsh := SanitizeIdToken(Item.Get('hsh', ''));
        TitleStr := Trim(Item.Get('title', ''));
        CopyrightStr := Trim(Item.Get('copyright', ''));
        SplitBingCopyright(CopyrightStr, DescStr, CreditStr);

        PrimaryUrl := '';
        FallbackUrl := '';
        if UrlBase <> '' then
        begin
          if WantUHD then
          begin
            PrimaryUrl := NormalizeBingUrl(UrlBase + '_UHD.jpg');
            FallbackUrl := NormalizeBingUrl(UrlBase + '_1920x1080.jpg');
          end
          else
            PrimaryUrl := NormalizeBingUrl(UrlBase + '_1920x1080.jpg');
        end
        else if RelUrl <> '' then
          PrimaryUrl := NormalizeBingUrl(RelUrl);

        if PrimaryUrl = '' then Continue;

        ImgId := StartDate;
        if Hsh <> '' then
        begin
          if ImgId <> '' then ImgId := ImgId + '_' + Copy(Hsh, 1, 8)
          else ImgId := Copy(Hsh, 1, 12);
        end;
        ImgId := SanitizeIdToken(ImgId);
        if ImgId = '' then ImgId := Fnv1a32Hex(PrimaryUrl);

        LocalPath := IncludeTrailingPathDelimiter(Src.SubDir) + 'bing-' + ImgId + '.jpg';
        DownloadAndValidateCandidate(
          PrimaryUrl, LocalPath, '', '', 'bing:' + LowerCase(ImgId),
          DarkFilterEnabled, MaxLum, IconZoneLum, CheckIconZone,
          Cache, Blacklist, AbortThread,
          Result, NewDownloads, LastDlErr, DownloadedFiles, FallbackUrl
        );
        if FileExists(LocalPath) then
          StoreOnlineMeta('bing:' + LowerCase(ImgId), 'Bing POTD', StartDate,
            TitleStr, DescStr, CreditStr);
      end;
    finally
      FreeAndNil(Data);
    end;
  end;

  if (not IsThreadAborted(AbortThread)) and (Result.DownloadedCount = 0) and (Result.LastError = '') then
  begin
    if LastDlErr <> '' then
      Result.LastError := 'Bing POTD download error: ' + LastDlErr
    else if Result.CandidatesExamined = 0 then
      Result.LastError := Format('Bing POTD: 0 images returned for market "%s".', [Market]);
  end;
end;

function FetchBimgSnapshot(const Src: TWallHavenSourceSnapshot;
  MaxToDownload: Integer; DarkFilterEnabled: Boolean;
  MaxLum, IconZoneLum: Double; CheckIconZone: Boolean;
  Cache: TLuminanceCache; Blacklist: TStrings; AbortThread: TThread;
  out DownloadedFiles: TStringList): TWallHavenFetchStats;
var
  Market, Mode, UhdParam, Url, JsonText, HttpErr, LastDlErr: string;
  RawUrl, UrlBase, PrimaryUrl, FallbackUrl, DateStr, IdStr, Hsh, ImgId, LocalPath: string;
  TitleStr, CopyrightStr, DescStr, CreditStr: string;
  WantUHD, IsYearMode, UsedFallback: Boolean;
  WantedCount, PageNum, YearNum, I, Idx, PickCount, NewDownloads: Integer;
  Data: TJSONData;
  Root, Item: TJSONObject;
  Items: TJSONArray;
  OrderIdx: array of Integer;
  J, Tmp: Integer;
begin
  DownloadedFiles := TStringList.Create;
  ResetFetchStats(Result);
  if Trim(Src.SubDir) = '' then Exit;
  ForceDirectories(Src.SubDir);

  Market := Trim(Src.Target);
  if Market = '' then Market := 'en-US';
  Mode := LowerCase(Trim(Src.Sorting));
  if Mode = '' then Mode := 'latest';
  WantUHD := not SameText(Trim(Src.Categories), '1080p');
  if WantUHD then UhdParam := 'true' else UhdParam := 'false';
  WantedCount := EnsureRange(StrToIntDef(Trim(Src.Purity), 20), 1, 50);
  if MaxToDownload > 0 then
    WantedCount := Min(WantedCount, MaxToDownload);

  YearNum := StrToIntDef(Mode, 0);
  IsYearMode := (Length(Mode) = 4) and (YearNum >= 2016) and (YearNum <= 2035);

  NewDownloads := 0;
  LastDlErr := '';
  UsedFallback := False;
  Data := nil;
  Items := nil;

  try
    if Mode = 'random' then
      PageNum := 1 + Random(18)
    else
      PageNum := 1;

    Url := Format('https://api.bimg.cc/all?page=%d&limit=%d&order=desc&mkt=%s&uhd=%s',
      [PageNum, WantedCount, UrlEncodeParam(Market), UhdParam]);
    if IsYearMode then
      Url := Url + '&year=' + Mode;
    Result.QueryUrl := Url;

    if HttpGetText(Url, '', JsonText, HttpErr, AbortThread) then
    begin
      try
        Data := GetJSON(JsonText);
      except
        FreeAndNil(Data);
      end;
      if Data is TJSONObject then
      begin
        Root := TJSONObject(Data);
        Items := Root.Get('data', TJSONArray(nil));
      end
      else if Data is TJSONArray then
        Items := TJSONArray(Data);

      // If random high page had no items, retry page=1
      if ((Items = nil) or (Items.Count = 0)) and (PageNum > 1) and (not IsThreadAborted(AbortThread)) then
      begin
        FreeAndNil(Data);
        Items := nil;
        Url := Format('https://api.bimg.cc/all?page=1&limit=%d&order=desc&mkt=%s&uhd=%s',
          [WantedCount, UrlEncodeParam(Market), UhdParam]);
        Result.QueryUrl := Url;
        if HttpGetText(Url, '', JsonText, HttpErr, AbortThread) then
        begin
          try
            Data := GetJSON(JsonText);
          except
            FreeAndNil(Data);
          end;
          if Data is TJSONObject then
            Items := TJSONObject(Data).Get('data', TJSONArray(nil))
          else if Data is TJSONArray then
            Items := TJSONArray(Data);
        end;
      end;
    end;

    // Resilient open-archive mirror fallback if api.bimg.cc is unreachable or empty
    if ((Items = nil) or (Items.Count = 0)) and (not IsThreadAborted(AbortThread)) then
    begin
      FreeAndNil(Data);
      Items := nil;
      UsedFallback := True;
      Url := Format('https://raw.githubusercontent.com/flow2000/bing-wallpaper/main/data/%s_all.json',
        [UrlEncodeParam(Market)]);
      if not HttpGetText(Url, '', JsonText, HttpErr, AbortThread) then
      begin
        Url := 'https://raw.githubusercontent.com/flow2000/bing-wallpaper/main/data/en-US_all.json';
        HttpGetText(Url, '', JsonText, HttpErr, AbortThread);
      end;
      Result.QueryUrl := Url;
      if JsonText <> '' then
      begin
        try
          Data := GetJSON(JsonText);
        except
          FreeAndNil(Data);
        end;
        if Data is TJSONObject then
          Items := TJSONObject(Data).Get('data', TJSONArray(nil))
        else if Data is TJSONArray then
          Items := TJSONArray(Data);
      end;
    end;

    // Final fallback: official Bing 8-day archive if both api.bimg.cc and GitHub mirror failed
    if ((Items = nil) or (Items.Count = 0)) and (not IsThreadAborted(AbortThread)) then
    begin
      FreeAndNil(Data);
      Items := nil;
      Url := Format('https://www.bing.com/HPImageArchive.aspx?format=js&idx=0&n=8&mkt=%s',
        [UrlEncodeParam(Market)]);
      Result.QueryUrl := Url;
      if HttpGetText(Url, '', JsonText, HttpErr, AbortThread) then
      begin
        try
          Data := GetJSON(JsonText);
        except
          FreeAndNil(Data);
        end;
        if Data is TJSONObject then
          Items := TJSONObject(Data).Get('images', TJSONArray(nil));
      end;
    end;

    if (Items = nil) or (Items.Count = 0) then
    begin
      if (not IsThreadAborted(AbortThread)) and (HttpErr <> '') then
        Result.LastError := 'Bimg.cc HTTP error: ' + HttpErr
      else if not IsThreadAborted(AbortThread) then
        Result.LastError := 'Bimg.cc: 0 archive items available.';
      Exit;
    end;

    Inc(Result.PagesScanned);

    // Build index order (filter by year if fallback mirror; shuffle if random mode)
    SetLength(OrderIdx, 0);
    for I := 0 to Items.Count - 1 do
    begin
      if not (Items.Items[I] is TJSONObject) then Continue;
      Item := TJSONObject(Items.Items[I]);
      if IsYearMode and UsedFallback then
      begin
        DateStr := Trim(Item.Get('enddate', Item.Get('datetime', Item.Get('startdate', ''))));
        if Pos(Mode, DateStr) <> 1 then Continue;
      end;
      PickCount := Length(OrderIdx);
      SetLength(OrderIdx, PickCount + 1);
      OrderIdx[PickCount] := I;
    end;

    if (Mode = 'random') and (Length(OrderIdx) > 1) then
    begin
      for I := High(OrderIdx) downto 1 do
      begin
        J := Random(I + 1);
        Tmp := OrderIdx[I];
        OrderIdx[I] := OrderIdx[J];
        OrderIdx[J] := Tmp;
      end;
    end;

    for I := 0 to High(OrderIdx) do
    begin
      if IsThreadAborted(AbortThread) then Break;
      if Result.DownloadedCount >= WantedCount then Break;
      Idx := OrderIdx[I];
      Item := TJSONObject(Items.Items[Idx]);
      Inc(Result.CandidatesExamined);

      RawUrl := Trim(Item.Get('url', Item.Get('full_url', '')));
      UrlBase := Trim(Item.Get('urlbase', ''));
      DateStr := SanitizeIdToken(Item.Get('datetime', Item.Get('enddate', Item.Get('startdate', ''))));
      Hsh := SanitizeIdToken(Item.Get('hsh', ''));
      IdStr := SanitizeIdToken(Item.Get('id', ''));

      PrimaryUrl := '';
      FallbackUrl := '';
      if UrlBase <> '' then
      begin
        if WantUHD then
        begin
          PrimaryUrl := NormalizeBingUrl(UrlBase + '_UHD.jpg');
          FallbackUrl := NormalizeBingUrl(UrlBase + '_1920x1080.jpg');
        end
        else
          PrimaryUrl := NormalizeBingUrl(UrlBase + '_1920x1080.jpg');
      end
      else if RawUrl <> '' then
      begin
        PrimaryUrl := NormalizeBingUrl(RawUrl);
        if WantUHD and (Pos('_1920x1080', PrimaryUrl) > 0) then
        begin
          FallbackUrl := PrimaryUrl;
          PrimaryUrl := StringReplace(PrimaryUrl, '_1920x1080', '_UHD', [rfIgnoreCase]);
        end;
      end;

      if PrimaryUrl = '' then Continue;

      ImgId := DateStr;
      if Hsh <> '' then
      begin
        if ImgId <> '' then ImgId := ImgId + '_' + Copy(Hsh, 1, 8)
        else ImgId := Copy(Hsh, 1, 12);
      end
      else if IdStr <> '' then
      begin
        if ImgId <> '' then ImgId := ImgId + '_' + IdStr
        else ImgId := IdStr;
      end;
      ImgId := SanitizeIdToken(ImgId);
      if ImgId = '' then ImgId := Fnv1a32Hex(PrimaryUrl);

      TitleStr := Trim(Item.Get('title', ''));
      DescStr := Trim(Item.Get('desc', Item.Get('description', Item.Get('caption', ''))));
      CopyrightStr := Trim(Item.Get('copyright', ''));
      CreditStr := '';
      if DescStr = '' then
        SplitBingCopyright(CopyrightStr, DescStr, CreditStr)
      else
        CreditStr := CopyrightStr;

      LocalPath := IncludeTrailingPathDelimiter(Src.SubDir) + 'bimg-' + ImgId + '.jpg';
      DownloadAndValidateCandidate(
        PrimaryUrl, LocalPath, '', '', 'bimg:' + LowerCase(ImgId),
        DarkFilterEnabled, MaxLum, IconZoneLum, CheckIconZone,
        Cache, Blacklist, AbortThread,
        Result, NewDownloads, LastDlErr, DownloadedFiles, FallbackUrl
      );
      if FileExists(LocalPath) then
        StoreOnlineMeta('bimg:' + LowerCase(ImgId), 'Bimg.cc', DateStr,
          TitleStr, DescStr, CreditStr);
    end;
  finally
    FreeAndNil(Data);
  end;

  if (not IsThreadAborted(AbortThread)) and (Result.DownloadedCount = 0) and (Result.LastError = '') then
  begin
    if LastDlErr <> '' then
      Result.LastError := 'Bimg.cc download error: ' + LastDlErr
    else if Result.CandidatesExamined = 0 then
      Result.LastError := Format('Bimg.cc: 0 matching images for %s (%s).', [Market, Mode]);
  end;
end;

function FetchNasaApodSnapshot(const Src: TWallHavenSourceSnapshot;
  MaxToDownload: Integer; DarkFilterEnabled: Boolean;
  MaxLum, IconZoneLum: Double; CheckIconZone: Boolean;
  Cache: TLuminanceCache; Blacklist: TStrings; AbortThread: TThread;
  out DownloadedFiles: TStringList): TWallHavenFetchStats;
var
  Mode, Url, JsonText, HttpErr, LastDlErr: string;
  MediaType, HdUrl, StdUrl, PrimaryUrl, FallbackUrl, DateStr, PostIdStr, ImgId, Ext, LocalPath: string;
  TitleStr, DescStr, CreditStr: string;
  WantedCount, PageStep, PageNum, MaxSteps, I, NewDownloads: Integer;
  Data: TJSONData;
  Items: TJSONArray;
  Item: TJSONObject;
begin
  DownloadedFiles := TStringList.Create;
  ResetFetchStats(Result);
  if Trim(Src.SubDir) = '' then Exit;
  ForceDirectories(Src.SubDir);

  Mode := LowerCase(Trim(Src.Sorting));
  if Mode = '' then Mode := 'latest';
  WantedCount := EnsureRange(StrToIntDef(Trim(Src.Categories), 20), 1, 50);
  if MaxToDownload > 0 then
    WantedCount := Min(WantedCount, MaxToDownload);

  NewDownloads := 0;
  LastDlErr := '';
  MaxSteps := 5;

  for PageStep := 1 to MaxSteps do
  begin
    if IsThreadAborted(AbortThread) then Break;
    if Result.DownloadedCount >= WantedCount then Break;
    if PageStep > 1 then Sleep(150);

    if Mode = 'random' then
    begin
      if PageStep <= 3 then
        PageNum := 1 + Random(120)
      else if PageStep = 4 then
        PageNum := 1 + Random(25)
      else
        PageNum := 1;
    end
    else
      PageNum := PageStep;

    // Official NASA Science APOD archive endpoint (replaced legacy api.nasa.gov/planetary/apod)
    Url := Format('https://science.nasa.gov/wp-json/wp/v2/apod-basic?per_page=20&page=%d', [PageNum]);
    Result.QueryUrl := Url;

    Data := nil;
    try
      if not HttpGetText(Url, '', JsonText, HttpErr, AbortThread) then
      begin
        if (Mode = 'random') and (PageStep < MaxSteps) then
          Continue;
        if (not IsThreadAborted(AbortThread)) and (Result.DownloadedCount = 0) then
          Result.LastError := 'NASA APOD HTTP error: ' + HttpErr;
        Break;
      end;

      try
        Data := GetJSON(JsonText);
      except
        on E: Exception do
        begin
          if Result.DownloadedCount = 0 then
            Result.LastError := 'NASA APOD invalid JSON: ' + E.Message;
          Break;
        end;
      end;

      if not (Data is TJSONArray) then
      begin
        if Mode = 'random' then Continue else Break;
      end;

      Items := TJSONArray(Data);
      if Items.Count = 0 then
      begin
        if Mode = 'random' then Continue else Break;
      end;
      Inc(Result.PagesScanned);

      for I := 0 to Items.Count - 1 do
      begin
        if IsThreadAborted(AbortThread) then Break;
        if Result.DownloadedCount >= WantedCount then Break;
        if not (Items.Items[I] is TJSONObject) then Continue;
        Item := TJSONObject(Items.Items[I]);

        MediaType := LowerCase(Trim(Item.Get('media_type', '')));
        if (MediaType <> '') and (MediaType <> 'image') then
          Continue; // Skip YouTube/Vimeo/iframe entries

        Inc(Result.CandidatesExamined);

        HdUrl := Trim(Item.Get('hdurl', ''));
        StdUrl := Trim(Item.Get('url', ''));
        if AnsiStartsText('http://', HdUrl) then
          HdUrl := 'https://' + Copy(HdUrl, 8, Length(HdUrl));
        if AnsiStartsText('http://', StdUrl) then
          StdUrl := 'https://' + Copy(StdUrl, 8, Length(StdUrl));
        PrimaryUrl := '';
        FallbackUrl := '';
        if AnsiStartsText('https://', HdUrl) then
        begin
          PrimaryUrl := HdUrl;
          if AnsiStartsText('https://', StdUrl) then
            FallbackUrl := StdUrl;
        end
        else if AnsiStartsText('https://', StdUrl) then
          PrimaryUrl := StdUrl;

        if PrimaryUrl = '' then Continue;

        DateStr := SanitizeIdToken(Item.Get('date', ''));
        PostIdStr := SanitizeIdToken(IntToStr(Item.Get('post_id', 0)));
        ImgId := DateStr;
        if (PostIdStr <> '') and (PostIdStr <> '0') then
        begin
          if ImgId <> '' then ImgId := ImgId + '_' + PostIdStr
          else ImgId := PostIdStr;
        end;
        if ImgId = '' then ImgId := Fnv1a32Hex(PrimaryUrl);

        TitleStr := GetJsonStringOrRendered(Item, 'title');
        DescStr := GetJsonStringOrRendered(Item, 'explanation');
        CreditStr := GetJsonStringOrRendered(Item, 'copyright');

        Ext := ExtractSafeImageExt(PrimaryUrl);
        LocalPath := IncludeTrailingPathDelimiter(Src.SubDir) + 'apod-' + ImgId + Ext;

        DownloadAndValidateCandidate(
          PrimaryUrl, LocalPath, '', '', 'apod:' + LowerCase(ImgId),
          DarkFilterEnabled, MaxLum, IconZoneLum, CheckIconZone,
          Cache, Blacklist, AbortThread,
          Result, NewDownloads, LastDlErr, DownloadedFiles, FallbackUrl
        );
        if FileExists(LocalPath) then
          StoreOnlineMeta('apod:' + LowerCase(ImgId), 'NASA APOD', DateStr,
            TitleStr, DescStr, CreditStr);
      end;
    finally
      FreeAndNil(Data);
    end;
  end;

  if (not IsThreadAborted(AbortThread)) and (Result.DownloadedCount = 0) and (Result.LastError = '') then
  begin
    if LastDlErr <> '' then
      Result.LastError := 'NASA APOD download error: ' + LastDlErr
    else if Result.CandidatesExamined = 0 then
      Result.LastError := 'NASA APOD: 0 image entries found in archive response.';
  end;
end;

function FetchNatGeoSnapshot(const Src: TWallHavenSourceSnapshot;
  MaxToDownload: Integer; DarkFilterEnabled: Boolean;
  MaxLum, IconZoneLum: Double; CheckIconZone: Boolean;
  Cache: TLuminanceCache; Blacklist: TStrings; AbortThread: TThread;
  out DownloadedFiles: TStringList): TWallHavenFetchStats;
const
  BROWSER_UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  CDN_NEEDLE = 'https://i.natgeofe.com/n/';
var
  PageUrl, HtmlText, CleanText, HttpErr, LastDlErr: string;
  RawUrl, CanonUrl, LowCanon, LowRaw, ImgId, Ext, LocalPath: string;
  MetaTitle, MetaDesc, MetaCredit: string;
  WantedCount, SearchPos, FoundPos, EndPos, QPos, I, NewDownloads: Integer;
  Ch: Char;
  SeenKeys, CandUrls, FallbackUrls, CandTitles, CandDescs, CandCredits: TStringList;
begin
  DownloadedFiles := TStringList.Create;
  ResetFetchStats(Result);
  if Trim(Src.SubDir) = '' then Exit;
  ForceDirectories(Src.SubDir);

  WantedCount := EnsureRange(StrToIntDef(Trim(Src.Categories), 12), 1, 30);
  if MaxToDownload > 0 then
    WantedCount := Min(WantedCount, MaxToDownload);

  PageUrl := 'https://www.nationalgeographic.com/photography/photo-of-the-day';
  Result.QueryUrl := PageUrl;
  NewDownloads := 0;
  LastDlErr := '';

  if not HttpGetText(PageUrl, '', HtmlText, HttpErr, AbortThread, BROWSER_UA) then
  begin
    if not IsThreadAborted(AbortThread) then
      Result.LastError := 'Nat Geo POTD HTTP error: ' + HttpErr;
    Exit;
  end;

  Inc(Result.PagesScanned);

  // Normalize JSON/HTML escaped slashes and ampersands so embedded __NEXT_DATA__ & markup URLs parse cleanly
  CleanText := StringReplace(HtmlText, '\/', '/', [rfReplaceAll]);
  CleanText := StringReplace(CleanText, '\u002F', '/', [rfReplaceAll, rfIgnoreCase]);
  CleanText := StringReplace(CleanText, '\u0026', '&', [rfReplaceAll, rfIgnoreCase]);
  CleanText := StringReplace(CleanText, '&amp;', '&', [rfReplaceAll, rfIgnoreCase]);

  SeenKeys := TStringList.Create;
  CandUrls := TStringList.Create;
  FallbackUrls := TStringList.Create;
  CandTitles := TStringList.Create;
  CandDescs := TStringList.Create;
  CandCredits := TStringList.Create;
  try
    SeenKeys.CaseSensitive := False;
    SeenKeys.Sorted := True;
    SeenKeys.Duplicates := dupIgnore;

    SearchPos := 1;
    while SearchPos <= Length(CleanText) do
    begin
      FoundPos := PosEx(CDN_NEEDLE, CleanText, SearchPos);
      if FoundPos <= 0 then Break;

      EndPos := FoundPos + Length(CDN_NEEDLE);
      while EndPos <= Length(CleanText) do
      begin
        Ch := CleanText[EndPos];
        if Ch in ['"', '''', '\', '<', '>', ' ', #9, #10, #13, ')', ']', '}'] then
          Break;
        Inc(EndPos);
      end;

      RawUrl := Trim(Copy(CleanText, FoundPos, EndPos - FoundPos));
      SearchPos := EndPos + 1;

      if Length(RawUrl) < Length(CDN_NEEDLE) + 8 then Continue;

      QPos := Pos('?', RawUrl);
      if QPos > 0 then
        CanonUrl := Copy(RawUrl, 1, QPos - 1)
      else
        CanonUrl := RawUrl;

      LowCanon := LowerCase(CanonUrl);
      LowRaw := LowerCase(RawUrl);

      if (Pos('.jpg', LowCanon) = 0) and (Pos('.jpeg', LowCanon) = 0) and (Pos('.png', LowCanon) = 0) then
        Continue;
      if (Pos('logo', LowCanon) > 0) or (Pos('icon', LowCanon) > 0) or
         (Pos('avatar', LowCanon) > 0) or (Pos('favicon', LowCanon) > 0) or
         (Pos('sprite', LowCanon) > 0) or (Pos('w=100', LowRaw) > 0) or
         (Pos('w=200', LowRaw) > 0) then
        Continue;

      if SeenKeys.IndexOf(CanonUrl) >= 0 then Continue;
      SeenKeys.Add(CanonUrl);

      ExtractNatGeoMetadataNear(CleanText, FoundPos, MetaTitle, MetaDesc, MetaCredit);

      // Prefer clean full-resolution CDN asset without small resize params, with RawUrl as fallback
      CandUrls.Add(CanonUrl);
      FallbackUrls.Add(RawUrl);
      CandTitles.Add(MetaTitle);
      CandDescs.Add(MetaDesc);
      CandCredits.Add(MetaCredit);
      if CandUrls.Count >= WantedCount * 3 then Break;
    end;

    for I := 0 to CandUrls.Count - 1 do
    begin
      if IsThreadAborted(AbortThread) then Break;
      if Result.DownloadedCount >= WantedCount then Break;
      Inc(Result.CandidatesExamined);

      CanonUrl := CandUrls[I];
      ImgId := Fnv1a32Hex(CanonUrl);
      Ext := ExtractSafeImageExt(CanonUrl);
      LocalPath := IncludeTrailingPathDelimiter(Src.SubDir) + 'natgeo-' + ImgId + Ext;

      DownloadAndValidateCandidate(
        CanonUrl, LocalPath, '', BROWSER_UA, 'natgeo:' + LowerCase(ImgId),
        DarkFilterEnabled, MaxLum, IconZoneLum, CheckIconZone,
        Cache, Blacklist, AbortThread,
        Result, NewDownloads, LastDlErr, DownloadedFiles, FallbackUrls[I]
      );
      if FileExists(LocalPath) then
        StoreOnlineMeta('natgeo:' + LowerCase(ImgId), 'Nat Geo POTD', '',
          CandTitles[I], CandDescs[I], CandCredits[I]);
    end;
  finally
    CandCredits.Free;
    CandDescs.Free;
    CandTitles.Free;
    FallbackUrls.Free;
    CandUrls.Free;
    SeenKeys.Free;
  end;

  if (not IsThreadAborted(AbortThread)) and (Result.DownloadedCount = 0) and (Result.LastError = '') then
  begin
    if LastDlErr <> '' then
      Result.LastError := 'Nat Geo POTD download error: ' + LastDlErr
    else
      Result.LastError := 'Nat Geo POTD: no high-resolution photos extracted from gallery page.';
  end;
end;

function TenWallpaperCategoryPath(const CatName: string): string;
var
  L: string;
begin
  L := LowerCase(Trim(CatName));
  if (L = '') or (L = 'all') or (L = 'latest') then Result := '/List_wallpapers'
  else if L = 'landscape' then Result := '/Landscape_wallpaper'
  else if L = 'people' then Result := '/People_wallpaper'
  else if L = 'plants' then Result := '/Plants_wallpaper'
  else if (L = 'animal') or (L = 'animals') then Result := '/Animal_wallpaper'
  else if (L = 'movies') or (L = 'movie') or (L = 'moive') then Result := '/Moive_wallpaper'
  else if (L = 'game') or (L = 'games') then Result := '/Game_wallpaper'
  else if L = 'city' then Result := '/City_wallpaper'
  else if L = 'design' then Result := '/Design_wallpaper'
  else if L = 'photography' then Result := '/Photography_wallpaper'
  else if L = 'space' then Result := '/Space_wallpaper'
  else if L = 'sports' then Result := '/Sports_wallpaper'
  else if L = 'advertising' then Result := '/Advertising_wallpaper'
  else if L = 'auto' then Result := '/Auto_wallpaper'
  else if L = 'military' then Result := '/Military_wallpaper'
  else if L = 'festivals' then Result := '/Festivals_wallpaper'
  else if L = 'other' then Result := '/Other_wallpaper'
  else Result := '/Landscape_wallpaper';
end;

function TenWallpaperFallbackRes(const PrefRes: string): string;
begin
  if SameText(PrefRes, '5120x2880') then Result := '3840x2160'
  else if SameText(PrefRes, '3840x2160') then Result := '2560x1440'
  else Result := '1920x1080';
end;

procedure ParseTenWallpaperListPage(const HtmlText: string;
  OutBases, OutTitles, OutDates, OutViews: TStrings; out MaxPage: Integer);
const
  MED_NEEDLE = '/wallpaper/medium/';
  MED_SUFFIX = '_medium.jpg';
var
  GridStart, GridEnd, PgStart, PgEnd, SearchPos, FoundPos, SuffixPos: Integer;
  TagStart, TagEnd, AttrPos, QEnd, PPos, DPos, PageVal, VPos, SlashPos: Integer;
  GridHtml, PgHtml, RelBase, TagHtml, TitleVal, ViewsVal, DateStr, SlugPart: string;
  YY, MM: Integer;
begin
  OutBases.Clear;
  OutTitles.Clear;
  OutDates.Clear;
  OutViews.Clear;
  MaxPage := 1;
  if HtmlText = '' then Exit;

  // Parse max page from pagination block
  PgStart := Pos('class="pg_pointer"', HtmlText);
  if PgStart > 0 then
  begin
    PgEnd := PosEx('</div>', HtmlText, PgStart);
    if PgEnd <= PgStart then PgEnd := Min(Length(HtmlText), PgStart + 2000);
    PgHtml := Copy(HtmlText, PgStart, PgEnd - PgStart);
    PPos := 1;
    while PPos <= Length(PgHtml) do
    begin
      PPos := PosEx('/page/', PgHtml, PPos);
      if PPos <= 0 then Break;
      DPos := PPos + 6;
      while (DPos <= Length(PgHtml)) and (PgHtml[DPos] in ['0'..'9']) do Inc(DPos);
      if DPos > PPos + 6 then
      begin
        PageVal := StrToIntDef(Copy(PgHtml, PPos + 6, DPos - (PPos + 6)), 1);
        if PageVal > MaxPage then MaxPage := PageVal;
      end;
      PPos := DPos + 1;
    end;
  end;

  // Isolate main wallpaper grid so we skip "Random Wallpapers Album" (/list/...) at page bottom
  GridStart := Pos('id="pics-list"', HtmlText);
  if GridStart <= 0 then GridStart := Pos('class="pics"', HtmlText);
  if GridStart <= 0 then GridStart := 1;
  GridEnd := PgStart;
  if (GridEnd <= GridStart) then
    GridEnd := PosEx('id="related"', HtmlText, GridStart);
  if (GridEnd <= GridStart) then
    GridEnd := Length(HtmlText) + 1;
  GridHtml := Copy(HtmlText, GridStart, GridEnd - GridStart);

  SearchPos := 1;
  while SearchPos <= Length(GridHtml) do
  begin
    FoundPos := PosEx(MED_NEEDLE, GridHtml, SearchPos);
    if FoundPos <= 0 then Break;

    SuffixPos := PosEx(MED_SUFFIX, GridHtml, FoundPos + Length(MED_NEEDLE));
    if (SuffixPos <= FoundPos) or (SuffixPos - FoundPos > 240) then
    begin
      SearchPos := FoundPos + Length(MED_NEEDLE);
      Continue;
    end;

    RelBase := Copy(GridHtml, FoundPos + Length(MED_NEEDLE),
      SuffixPos - (FoundPos + Length(MED_NEEDLE)));
    SearchPos := SuffixPos + Length(MED_SUFFIX);

    if (RelBase = '') or (Pos('..', RelBase) > 0) or
       (RelBase[1] = '/') or (RelBase[Length(RelBase)] = '/') then
      Continue;
    // Allow strictly safe URL path characters in 10wallpaper relative image paths
    for VPos := 1 to Length(RelBase) do
      if not (RelBase[VPos] in ['a'..'z', 'A'..'Z', '0'..'9', '/', '.', '_', '-']) then
      begin
        RelBase := '';
        Break;
      end;
    if RelBase = '' then
      Continue;
    if OutBases.IndexOf(RelBase) >= 0 then
      Continue;

    // Extract title="..." or alt="..." from enclosing <img ...> tag
    TagStart := FoundPos;
    while (TagStart > 1) and (GridHtml[TagStart] <> '<') and (FoundPos - TagStart < 80) do
      Dec(TagStart);
    TagEnd := PosEx('>', GridHtml, SuffixPos);
    if TagEnd <= SuffixPos then TagEnd := Min(Length(GridHtml), SuffixPos + 300);
    TagHtml := Copy(GridHtml, TagStart, TagEnd - TagStart + 1);

    TitleVal := '';
    AttrPos := Pos('title="', LowerCase(TagHtml));
    if AttrPos > 0 then
    begin
      QEnd := PosEx('"', TagHtml, AttrPos + 7);
      if QEnd > AttrPos + 7 then
        TitleVal := Copy(TagHtml, AttrPos + 7, QEnd - (AttrPos + 7));
    end;
    if Trim(TitleVal) = '' then
    begin
      AttrPos := Pos('alt="', LowerCase(TagHtml));
      if AttrPos > 0 then
      begin
        QEnd := PosEx('"', TagHtml, AttrPos + 5);
        if QEnd > AttrPos + 5 then
          TitleVal := Copy(TagHtml, AttrPos + 5, QEnd - (AttrPos + 5));
      end;
    end;

    ViewsVal := '';
    VPos := Pos('Views:', TitleVal);
    if VPos > 0 then
    begin
      ViewsVal := Trim(Copy(TitleVal, VPos + 6, Length(TitleVal)));
      TitleVal := Trim(Copy(TitleVal, 1, VPos - 1));
    end;
    TitleVal := CleanOverlayText(TitleVal);

    DateStr := '';
    SlashPos := Pos('/', RelBase);
    if SlashPos > 1 then
    begin
      SlugPart := Copy(RelBase, 1, SlashPos - 1);
      if (Length(SlugPart) = 4) and
         TryStrToInt(Copy(SlugPart, 1, 2), YY) and
         TryStrToInt(Copy(SlugPart, 3, 2), MM) and
         (MM >= 1) and (MM <= 12) then
        DateStr := Format('20%.2d-%.2d', [YY, MM]);
      SlugPart := Copy(RelBase, SlashPos + 1, Length(RelBase));
    end
    else
      SlugPart := RelBase;

    if TitleVal = '' then
      TitleVal := Trim(StringReplace(SlugPart, '_', ' ', [rfReplaceAll]));

    OutBases.Add(RelBase);
    OutTitles.Add(TitleVal);
    OutDates.Add(DateStr);
    OutViews.Add(ViewsVal);
  end;
end;

function FetchTenWallpaperSnapshot(const Src: TWallHavenSourceSnapshot;
  MaxToDownload: Integer; DarkFilterEnabled: Boolean;
  MaxLum, IconZoneLum: Double; CheckIconZone: Boolean;
  Cache: TLuminanceCache; Blacklist: TStrings; AbortThread: TThread;
  out DownloadedFiles: TStringList): TWallHavenFetchStats;
const
  BROWSER_UA = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36';
var
  CatName, BasePath, PrefRes, FallbackRes, PageUrl, HtmlText, HttpErr, LastDlErr: string;
  RelBase, PrimaryUrl, FallbackUrl, ThirdUrl, ImgId, LocalPath, DescStr: string;
  WantedCount, MaxPage, PageCap, P, PageNum, PagesToTry, I, J, NewDownloads, PrevBrightSkip: Integer;
  IsRandom, AlreadyTried: Boolean;
  PageList: array of Integer;
  Bases, Titles, Dates, Views: TStringList;
  IdxOrder: array of Integer;
  TmpIdx: Integer;
begin
  DownloadedFiles := TStringList.Create;
  ResetFetchStats(Result);
  if Trim(Src.SubDir) = '' then
  begin
    Result.LastError := '10wallpaper.com: cache folder path is empty.';
    Exit;
  end;

  CatName := Trim(Src.Target);
  if CatName = '' then CatName := 'Landscape';
  BasePath := TenWallpaperCategoryPath(CatName);
  IsRandom := SameText(Trim(Src.Sorting), 'random');
  PrefRes := Trim(Src.Categories);
  if (PrefRes <> '5120x2880') and (PrefRes <> '3840x2160') and
     (PrefRes <> '2560x1440') and (PrefRes <> '1920x1080') then
    PrefRes := '3840x2160';
  FallbackRes := TenWallpaperFallbackRes(PrefRes);

  WantedCount := StrToIntDef(Trim(Src.Purity), 20);
  if WantedCount < 1 then WantedCount := 20;
  if WantedCount > 50 then WantedCount := 50;
  if (MaxToDownload > 0) and (MaxToDownload < WantedCount) then
    WantedCount := MaxToDownload;

  ForceDirectories(Src.SubDir);
  Result.QueryUrl := 'https://10wallpaper.com' + BasePath + '.html';
  LastDlErr := '';
  NewDownloads := 0;

  if not HttpGetText(Result.QueryUrl, '', HtmlText, HttpErr, AbortThread, BROWSER_UA) then
  begin
    Result.LastError := '10wallpaper.com HTTP error: ' + HttpErr;
    Exit;
  end;

  Bases := TStringList.Create;
  Titles := TStringList.Create;
  Dates := TStringList.Create;
  Views := TStringList.Create;
  try
    ParseTenWallpaperListPage(HtmlText, Bases, Titles, Dates, Views, MaxPage);
    PageCap := Min(Max(1, MaxPage), 200);
    PagesToTry := Min(PageCap, Max(2, (WantedCount + 11) div 12 + 2));
    if PagesToTry > 6 then PagesToTry := 6;

    SetLength(PageList, 0);
    if not IsRandom then
    begin
      SetLength(PageList, PagesToTry);
      for P := 0 to PagesToTry - 1 do
        PageList[P] := P + 1;
    end
    else
    begin
      for P := 0 to PagesToTry - 1 do
      begin
        if PageCap <= PagesToTry then
          PageNum := P + 1
        else
        begin
          PageNum := 1 + Random(PageCap);
          for J := 1 to 12 do
          begin
            AlreadyTried := False;
            for I := 0 to Length(PageList) - 1 do
              if PageList[I] = PageNum then AlreadyTried := True;
            if not AlreadyTried then Break;
            PageNum := 1 + Random(PageCap);
          end;
        end;
        SetLength(PageList, Length(PageList) + 1);
        PageList[High(PageList)] := PageNum;
      end;
    end;

    for P := 0 to Length(PageList) - 1 do
    begin
      if IsThreadAborted(AbortThread) then Break;
      if Result.DownloadedCount >= WantedCount then Break;

      PageNum := PageList[P];
      if PageNum <= 1 then
      begin
        PageUrl := 'https://10wallpaper.com' + BasePath + '.html';
        if P > 0 then
          if not HttpGetText(PageUrl, '', HtmlText, HttpErr, AbortThread, BROWSER_UA) then
            Continue;
      end
      else
      begin
        PageUrl := 'https://10wallpaper.com' + BasePath + '/page/' + IntToStr(PageNum);
        if not HttpGetText(PageUrl, '', HtmlText, HttpErr, AbortThread, BROWSER_UA) then
        begin
          if Result.LastError = '' then Result.LastError := '10wallpaper.com HTTP error: ' + HttpErr;
          Continue;
        end;
      end;

      Inc(Result.PagesScanned);
      ParseTenWallpaperListPage(HtmlText, Bases, Titles, Dates, Views, MaxPage);
      if Bases.Count = 0 then Continue;

      SetLength(IdxOrder, Bases.Count);
      for I := 0 to Bases.Count - 1 do IdxOrder[I] := I;
      if IsRandom and (Bases.Count > 1) then
      begin
        for I := Bases.Count - 1 downto 1 do
        begin
          J := Random(I + 1);
          TmpIdx := IdxOrder[I];
          IdxOrder[I] := IdxOrder[J];
          IdxOrder[J] := TmpIdx;
        end;
      end;

      for I := 0 to Length(IdxOrder) - 1 do
      begin
        if IsThreadAborted(AbortThread) then Break;
        if Result.DownloadedCount >= WantedCount then Break;
        Inc(Result.CandidatesExamined);

        J := IdxOrder[I];
        RelBase := Bases[J];
        ImgId := Fnv1a32Hex(RelBase);
        LocalPath := IncludeTrailingPathDelimiter(Src.SubDir) + '10wp-' + ImgId + '.jpg';

        PrimaryUrl := 'https://10wallpaper.com/wallpaper/' + PrefRes + '/' + RelBase + '_' + PrefRes + '.jpg';
        FallbackUrl := 'https://10wallpaper.com/wallpaper/' + FallbackRes + '/' + RelBase + '_' + FallbackRes + '.jpg';

        PrevBrightSkip := Result.RejectedByPixels;
        DownloadAndValidateCandidate(
          PrimaryUrl, LocalPath, '', BROWSER_UA, '10wp:' + LowerCase(ImgId),
          DarkFilterEnabled, MaxLum, IconZoneLum, CheckIconZone,
          Cache, Blacklist, AbortThread,
          Result, NewDownloads, LastDlErr, DownloadedFiles, FallbackUrl
        );

        // Extra fallback to 1920x1080 for older archives that lack 4K/QHD renders
        if (not FileExists(LocalPath)) and (Result.RejectedByPixels = PrevBrightSkip) and
           (not IsThreadAborted(AbortThread)) and
           (not SameText(PrefRes, '1920x1080')) and (not SameText(FallbackRes, '1920x1080')) and
           (not IsEntryBlacklisted(Blacklist, LocalPath, '10wp:' + LowerCase(ImgId))) then
        begin
          ThirdUrl := 'https://10wallpaper.com/wallpaper/1920x1080/' + RelBase + '_1920x1080.jpg';
          DownloadAndValidateCandidate(
            ThirdUrl, LocalPath, '', BROWSER_UA, '10wp:' + LowerCase(ImgId),
            DarkFilterEnabled, MaxLum, IconZoneLum, CheckIconZone,
            Cache, Blacklist, AbortThread,
            Result, NewDownloads, LastDlErr, DownloadedFiles, ''
          );
        end;

        if FileExists(LocalPath) then
        begin
          if Views[J] <> '' then
            DescStr := Format('Category: %s · %s · %s views', [CatName, PrefRes, Views[J]])
          else
            DescStr := Format('Category: %s · %s', [CatName, PrefRes]);
          StoreOnlineMeta('10wp:' + LowerCase(ImgId), '10wallpaper · ' + CatName, Dates[J],
            Titles[J], DescStr, '10wallpaper.com');
        end;
      end;
    end;
  finally
    Views.Free;
    Dates.Free;
    Titles.Free;
    Bases.Free;
  end;

  if (not IsThreadAborted(AbortThread)) and (Result.DownloadedCount = 0) and (Result.LastError = '') then
  begin
    if LastDlErr <> '' then
      Result.LastError := '10wallpaper.com download error: ' + LastDlErr
    else
      Result.LastError := Format('10wallpaper.com: 0 matching wallpapers found for "%s".', [CatName]);
  end;
end;

function FetchOnlineSourceSnapshot(const Src: TWallHavenSourceSnapshot;
  const ApiKey, AtLeast, Ratio: string; MaxPages, MaxToDownload: Integer;
  DarkFilterEnabled: Boolean; MaxLum, IconZoneLum: Double; CheckIconZone: Boolean;
  Cache: TLuminanceCache; Blacklist: TStrings; AbortThread: TThread;
  out DownloadedFiles: TStringList): TWallHavenFetchStats;
begin
  case Src.Kind of
    skWallHaven:
      Result := FetchWallHavenSnapshot(
        Src, ApiKey, AtLeast, Ratio, MaxPages, MaxToDownload,
        DarkFilterEnabled, MaxLum, IconZoneLum, CheckIconZone,
        Cache, Blacklist, AbortThread, DownloadedFiles
      );
    skBing:
      Result := FetchBingSnapshot(
        Src, MaxToDownload, DarkFilterEnabled, MaxLum, IconZoneLum,
        CheckIconZone, Cache, Blacklist, AbortThread, DownloadedFiles
      );
    skBimg:
      Result := FetchBimgSnapshot(
        Src, MaxToDownload, DarkFilterEnabled, MaxLum, IconZoneLum,
        CheckIconZone, Cache, Blacklist, AbortThread, DownloadedFiles
      );
    skNasaApod:
      Result := FetchNasaApodSnapshot(
        Src, MaxToDownload, DarkFilterEnabled, MaxLum, IconZoneLum,
        CheckIconZone, Cache, Blacklist, AbortThread, DownloadedFiles
      );
    skNatGeo:
      Result := FetchNatGeoSnapshot(
        Src, MaxToDownload, DarkFilterEnabled, MaxLum, IconZoneLum,
        CheckIconZone, Cache, Blacklist, AbortThread, DownloadedFiles
      );
    skTenWallpaper:
      Result := FetchTenWallpaperSnapshot(
        Src, MaxToDownload, DarkFilterEnabled, MaxLum, IconZoneLum,
        CheckIconZone, Cache, Blacklist, AbortThread, DownloadedFiles
      );
  else
    begin
      DownloadedFiles := TStringList.Create;
      ResetFetchStats(Result);
    end;
  end;
  if GetWallpaperMetaCache <> nil then
    GetWallpaperMetaCache.SaveIfDirty;
end;

function FetchWallHavenSource(Config: TWallCycleConfig; Source: TWallpaperSource;
  MaxToDownload: Integer; out DownloadedFiles: TStringList): TWallHavenFetchStats;
var
  Snap: TWallHavenSourceSnapshot;
begin
  if (Source = nil) or (not IsOnlineSourceKind(Source.Kind)) then
  begin
    DownloadedFiles := TStringList.Create;
    ResetFetchStats(Result);
    Exit;
  end;

  Snap.Kind := Source.Kind;
  Snap.Target := Source.Target;
  Snap.Sorting := Source.Sorting;
  Snap.Categories := Source.Categories;
  Snap.Purity := Source.Purity;
  if Trim(Config.WallHavenCacheDir) <> '' then
    Snap.SubDir := Source.GetCacheSubDir(Config.WallHavenCacheDir)
  else
    Snap.SubDir := Source.GetCacheSubDir(Config.GetDefaultCacheDir);

  Result := FetchOnlineSourceSnapshot(
    Snap,
    Config.WallHavenApiKey,
    Config.WallHavenAtLeast,
    Config.WallHavenRatio,
    Config.WallHavenMaxPages,
    MaxToDownload,
    Config.DarkFilterEnabled,
    Config.MaxLuminance,
    Config.IconZoneMaxLuminance,
    Config.CheckIconZone,
    nil,
    Config.BlacklistedItems,
    nil,
    DownloadedFiles
  );
  Result.PrunedCount := PruneOldCacheFiles(Snap.SubDir, Config.WallHavenMaxCached, '', False);
end;

function FetchAllEnabledWallHavenSources(Config: TWallCycleConfig;
  MaxPerSource: Integer; out DownloadedFiles: TStringList): TWallHavenFetchStats;
var
  I: Integer;
  Src: TWallpaperSource;
  PartFiles: TStringList;
  PartStats: TWallHavenFetchStats;
begin
  DownloadedFiles := TStringList.Create;
  Result.QueryUrl := '';
  Result.PagesScanned := 0;
  Result.CandidatesExamined := 0;
  Result.RejectedByPalette := 0;
  Result.RejectedByPixels := 0;
  Result.DownloadedCount := 0;
  Result.PrunedCount := 0;
  Result.LastError := '';

  for I := 0 to Config.Sources.Count - 1 do
  begin
    Src := Config.GetSource(I);
    if not Src.Enabled then Continue;
    if not IsOnlineSourceKind(Src.Kind) then Continue;

    PartStats := FetchWallHavenSource(Config, Src, MaxPerSource, PartFiles);
    try
      Inc(Result.PagesScanned, PartStats.PagesScanned);
      Inc(Result.CandidatesExamined, PartStats.CandidatesExamined);
      Inc(Result.RejectedByPalette, PartStats.RejectedByPalette);
      Inc(Result.RejectedByPixels, PartStats.RejectedByPixels);
      Inc(Result.DownloadedCount, PartStats.DownloadedCount);
      Inc(Result.PrunedCount, PartStats.PrunedCount);
      if PartStats.LastError <> '' then
        Result.LastError := PartStats.LastError;
      DownloadedFiles.AddStrings(PartFiles);
    finally
      PartFiles.Free;
    end;
  end;
end;

{ TWallHavenFetchThread }

constructor TWallHavenFetchThread.Create(Config: TWallCycleConfig; MaxPerSource: Integer;
  Cache: TLuminanceCache; ASelectFirstOnReady, AIsDailyAuto: Boolean;
  const AProtectedFile: string; const AResolvedAtLeast: string);
var
  I, Count: Integer;
  Src: TWallpaperSource;
begin
  inherited Create(True); // Create suspended until snapshot is ready
  FreeOnTerminate := False;
  FLock := TCriticalSection.Create;
  FDownloadedFiles := TStringList.Create;
  FLogQueue := TStringList.Create;
  FBlacklist := TStringList.Create;
  FBlacklist.CaseSensitive := False;
  FBlacklist.Assign(Config.BlacklistedItems);
  FCache := Cache;
  FMaxPerSource := MaxPerSource;
  FSelectFirstOnReady := ASelectFirstOnReady;
  FIsDailyAuto := AIsDailyAuto;
  FProtectedFile := AProtectedFile;

  FDarkFilterEnabled := Config.DarkFilterEnabled;
  FMaxLuminance := Config.MaxLuminance;
  FIconZoneMaxLuminance := Config.IconZoneMaxLuminance;
  FCheckIconZone := Config.CheckIconZone;
  FWallHavenApiKey := Config.WallHavenApiKey;
  if AResolvedAtLeast <> '' then
    FWallHavenAtLeast := AResolvedAtLeast
  else
    FWallHavenAtLeast := Config.WallHavenAtLeast;
  FWallHavenRatio := Config.WallHavenRatio;
  FWallHavenMaxPages := Config.WallHavenMaxPages;
  FWallHavenCacheDir := Trim(Config.WallHavenCacheDir);
  if FWallHavenCacheDir = '' then
    FWallHavenCacheDir := Config.GetDefaultCacheDir;
  FWallHavenMaxCached := Config.WallHavenMaxCached;

  Count := 0;
  SetLength(FSources, Config.Sources.Count);
  for I := 0 to Config.Sources.Count - 1 do
  begin
    Src := Config.GetSource(I);
    if (not Src.Enabled) or (not IsOnlineSourceKind(Src.Kind)) then Continue;
    FSources[Count].Kind := Src.Kind;
    FSources[Count].Target := Src.Target;
    FSources[Count].Sorting := Src.Sorting;
    FSources[Count].Categories := Src.Categories;
    FSources[Count].Purity := Src.Purity;
    FSources[Count].SubDir := Src.GetCacheSubDir(Config.WallHavenCacheDir);
    Inc(Count);
  end;
  SetLength(FSources, Count);

  FillChar(FState, SizeOf(FState), 0);
  FState.Running := True;
  Start;
end;

destructor TWallHavenFetchThread.Destroy;
begin
  inherited Destroy;
  FBlacklist.Free;
  FLogQueue.Free;
  FDownloadedFiles.Free;
  FLock.Free;
end;

procedure TWallHavenFetchThread.PushLog(const Msg: string);
begin
  if Msg = '' then Exit;
  FLock.Enter;
  try
    FLogQueue.Add(Msg);
  finally
    FLock.Leave;
  end;
end;

procedure TWallHavenFetchThread.Execute;
var
  I: Integer;
  PartFiles: TStringList;
  PartStats: TWallHavenFetchStats;
  TotalStats: TWallHavenFetchStats;
begin
  TotalStats.QueryUrl := '';
  TotalStats.PagesScanned := 0;
  TotalStats.CandidatesExamined := 0;
  TotalStats.RejectedByPalette := 0;
  TotalStats.RejectedByPixels := 0;
  TotalStats.DownloadedCount := 0;
  TotalStats.PrunedCount := 0;
  TotalStats.LastError := '';

  try
    for I := 0 to High(FSources) do
    begin
      if Terminated then Break;
      PushLog(Format('Fetching [%s] (%s)...',
        [SourceKindLabel(FSources[I].Kind), FSources[I].Target]));

      PartStats := FetchOnlineSourceSnapshot(
        FSources[I],
        FWallHavenApiKey,
        FWallHavenAtLeast,
        FWallHavenRatio,
        FWallHavenMaxPages,
        FMaxPerSource,
        FDarkFilterEnabled,
        FMaxLuminance,
        FIconZoneMaxLuminance,
        FCheckIconZone,
        FCache,
        FBlacklist,
        Self,
        PartFiles
      );
      try
        Inc(TotalStats.PagesScanned, PartStats.PagesScanned);
        Inc(TotalStats.CandidatesExamined, PartStats.CandidatesExamined);
        Inc(TotalStats.RejectedByPalette, PartStats.RejectedByPalette);
        Inc(TotalStats.RejectedByPixels, PartStats.RejectedByPixels);
        Inc(TotalStats.DownloadedCount, PartStats.DownloadedCount);
        if PartStats.LastError <> '' then
        begin
          TotalStats.LastError := PartStats.LastError;
          PushLog(PartStats.LastError);
        end
        else
          PushLog(Format('[%s] %d examined, %d ready.',
            [SourceKindLabel(FSources[I].Kind), PartStats.CandidatesExamined, PartStats.DownloadedCount]));

        FLock.Enter;
        try
          FDownloadedFiles.AddStrings(PartFiles);
        finally
          FLock.Leave;
        end;
      finally
        PartFiles.Free;
      end;
      if not Terminated then
        Inc(TotalStats.PrunedCount, PruneOldCacheFiles(FSources[I].SubDir, FWallHavenMaxCached, FProtectedFile, False));
    end;

    if (not Terminated) and (FCache <> nil) then
      FCache.SaveIfDirty;
    if GetWallpaperMetaCache <> nil then
      GetWallpaperMetaCache.SaveIfDirty;
  finally
    FLock.Enter;
    try
      FState.Stats := TotalStats;
      FState.Running := False;
      FState.Cancelled := Terminated;
      FState.Finished := not Terminated;
    finally
      FLock.Leave;
    end;
  end;
end;

function TWallHavenFetchThread.GetState: TWallHavenFetchState;
begin
  FLock.Enter;
  try
    Result := FState;
  finally
    FLock.Leave;
  end;
end;

procedure TWallHavenFetchThread.ConsumeLogs(Target: TStrings);
begin
  FLock.Enter;
  try
    if FLogQueue.Count > 0 then
    begin
      Target.AddStrings(FLogQueue);
      FLogQueue.Clear;
    end;
  finally
    FLock.Leave;
  end;
end;

function TWallHavenFetchThread.ConsumeResult(out Stats: TWallHavenFetchStats;
  TargetFiles: TStrings; out SelectFirst, IsDailyAuto: Boolean): Boolean;
begin
  Result := False;
  FLock.Enter;
  try
    if not FState.Running then
    begin
      Stats := FState.Stats;
      TargetFiles.Assign(FDownloadedFiles);
      SelectFirst := FSelectFirstOnReady;
      IsDailyAuto := FIsDailyAuto;
      Result := True;
    end;
  finally
    FLock.Leave;
  end;
end;

initialization
  GTagCacheLock := TCriticalSection.Create;

finalization
  FreeAndNil(GMetaCache);
  FreeAndNil(GTagCache);
  FreeAndNil(GTagCacheLock);

end.
