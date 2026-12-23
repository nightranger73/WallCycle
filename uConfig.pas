unit uConfig;

{$mode objfpc}{$H+}

interface

uses
  {$IFDEF WINDOWS}
  Windows,
  {$ENDIF}
  Classes, SysUtils, Contnrs, fpjson, jsonparser;

type
  TOverlayCorner = (ocTopLeft, ocTopRight, ocBottomLeft, ocBottomRight);

  TWallpaperTransition = (
    wtNone,
    wtFade,
    wtWipe,
    wtLeft,
    wtRight,
    wtCenter,
    wtFilmBurn,
    wtNaturalWave,
    wtRainMelt,
    wtInkDissolve,
    wtPrismWipe,
    wtEarthquakeCollapse,
    wtPuzzleBuild,
    wtKaleidoPrism,
    wtBioluminescentSpores,
    wtShatteredGlass,
    wtSpatialVortex,
    wtDuneDrift,
    wtAtelierLouvers,
    wtFlipTiles,
    wtMosaicOverlay,
    wtFluidMorph,
    wtMonoMorph,
    wtSketchMorph,
    wtDepthLayers
  );

  TMultiMonitorMode = (
    mmPrimary,
    mmIndependent,
    mmSpan
  );

  TWallpaperFitMode = (
    wfSmartAuto,
    wfCover,
    wfFitBlur,
    wfFitBars,
    wfStretch
  );

  TOrientationPreference = (
    opAny,
    opMatchMonitor,
    opLandscape,
    opPortrait
  );

  TLinuxBackendMode = (
    lbAuto,
    lbGnome,
    lbCinnamon,
    lbMate,
    lbKDE,
    lbXFCE,
    lbHyprland,
    lbSway,
    lbNiri,
    lbUmbriel,
    lbAwww,
    lbSwww,
    lbFeh,
    lbNitrogen,
    lbOpenGLLayer
  );

  TSourceKind = (
    skFavorites,
    skLocalFolder,
    skWallHaven,
    skBing,
    skBimg,
    skNasaApod,
    skNatGeo,
    skTenWallpaper
  );

  TWallpaperSource = class
  public
    Enabled: Boolean;
    Kind: TSourceKind;
    Target: string;     // Folder path (local), query (WallHaven), market (Bing/Bimg), or feed tag
    Sorting: string;    // Sort/mode ('toplist'|'random'|'uhd'|'1080p'|'latest'|'<year>')
    Categories: string; // WallHaven categories ('100'..'111'), Bimg quality, or item count
    Purity: string;     // WallHaven purity ('100'..'111') or Bimg fetch limit
    constructor Create(AEnabled: Boolean; AKind: TSourceKind; const ATarget: string;
      const ASorting: string = 'toplist'; const ACategories: string = '100';
      const APurity: string = '100');
    function DisplayLabel: string;
    function GetCacheSubDir(const BaseCacheDir: string): string;
    function GetWallHavenSubDir(const BaseCacheDir: string): string;
  end;

  TWallCycleConfig = class
  public
    IntervalMinutes: Integer;
    ScreensaverIntervalSeconds: Integer;
    ScreensaverIdleMinutes: Integer;
    IncludeSubfolders: Boolean;
    ShuffleOrder: Boolean;
    TransitionStyle: TWallpaperTransition;
    EnabledTransitions: TStringList;
    RandomTransition: Boolean;
    TransitionDurationMs: Integer;
    MultiMonitorMode: TMultiMonitorMode;
    WallpaperFitMode: TWallpaperFitMode;
    OrientationPreference: TOrientationPreference;
    Sources: TObjectList; // Owns TWallpaperSource items

    // Date & Time overlay preferences
    OverlayEnabled: Boolean;
    OverlayCorner: TOverlayCorner;
    OverlayDateFormat: string;
    OverlayTimeFormat: string;
    OverlayShowSeconds: Boolean;
    OverlayTimeFontName: string;
    OverlayTimeFontSize: Integer;
    OverlayDateFontName: string;
    OverlayDateFontSize: Integer;
    OverlayBackdropOpacity: Byte; // 0..255
    OverlayTransparentBg: Boolean;
    OverlayMarginX: Integer;
    OverlayMarginY: Integer;

    // WallHaven Tags & Online Info overlay preferences
    TagOverlayEnabled: Boolean;
    TagOverlayCorner: TOverlayCorner;
    TagOverlayWidthPx: Integer;
    TagOverlayFontSize: Integer;
    TagOverlayMaxTags: Integer;
    TagOverlayMarginX: Integer;
    TagOverlayMarginY: Integer;

    // Global Luminance / darkness filter (applies to BOTH local PC folders & WallHaven)
    DarkFilterEnabled: Boolean;
    MaxLuminance: Double;         // 0.0..1.0 (ITU-R BT.709)
    CheckIconZone: Boolean;
    IconZoneMaxLuminance: Double; // Stricter threshold for left 24% icon column

    // WallHaven.cc API global credentials, filters & cache
    WallHavenApiKey: string;
    WallHavenAtLeast: string;        // 'auto', '', or '1920x1080', etc.
    WallHavenRatio: string;          // '', '16x9', '16x10', '21x9', '9x16', 'landscape', 'portrait'
    WallHavenCategories: string;     // '100'..'111' (General, Anime, People)
    WallHavenPurity: string;         // '100'..'111' (SFW, Sketchy, NSFW)
    WallHavenMaxPages: Integer;      // Depth in pages (default 10)
    WallHavenCacheDir: string;
    WallHavenMaxCached: Integer;
    DailySourceRecheck: Boolean;
    LastDailyRecheckUtc: Int64;

    // Favorites & permanent Blacklist
    FavoritesDir: string;
    BlacklistedItems: TStringList;   // Contains full paths and/or 'wh:<id>' tokens

    // Smart Pause & OS / OpenGL Backend preferences
    SmartPauseFullscreen: Boolean;
    SmartPauseOnBattery: Boolean;
    LinuxBackend: TLinuxBackendMode;
    UseOpenGLEngine: Boolean;
    StartMinimized: Boolean;
    AutoStart: Boolean;

    // GitHub Releases update notification & Windows auto-update
    AutoCheckUpdates: Boolean;
    SkippedUpdateVersion: string;
    LastUpdateCheckUtc: Int64;

    constructor Create;
    destructor Destroy; override;
    function GetConfigFilePath: string;
    function GetDefaultCacheDir: string;
    function GetDefaultFavoritesDir: string;
    function GetSource(Index: Integer): TWallpaperSource;
    procedure EnsureFavoritesSourceFirst;
    procedure AddLocalFolder(const DirPath: string; AEnabled: Boolean = True);
    procedure AddOnlineSource(AKind: TSourceKind; const ATarget, ASorting, ACategories,
      APurity: string; AEnabled: Boolean = True);
    procedure AddWallHavenSource(const Query, Sorting, Categories, Purity: string;
      AEnabled: Boolean = True);
    function IsBlacklisted(const FilePath: string; const WhId: string = ''): Boolean;
    function AddToBlacklist(const FilePath: string; out DeletedFromCache: Boolean): Boolean;
    procedure ClearBlacklist;
    function SaveFavorite(const SourcePath: string; out DestPath, ErrMsg: string): Boolean;
    function ResolveNextTransition(var SeqIdx: Integer): TWallpaperTransition;
    procedure Load;
    procedure Save;
    procedure SaveScreensaverIntervalOnly(ASeconds: Integer);
    procedure SaveScreensaverSettingsOnly(ASeconds, AIdleMinutes: Integer);
  end;

function ExtractWallHavenIdFromPath(const FilePath: string; out WhId: string): Boolean;
function ExtractOnlineTokenFromPath(const FilePath: string; out Token: string): Boolean;
function CornerToStr(C: TOverlayCorner): string;
function StrToCorner(const S: string): TOverlayCorner;
function TransitionToStr(T: TWallpaperTransition): string;
function StrToTransition(const S: string): TWallpaperTransition;
function TransitionLabel(T: TWallpaperTransition): string;
function MultiMonitorToStr(M: TMultiMonitorMode): string;
function StrToMultiMonitor(const S: string): TMultiMonitorMode;
function FitModeToStr(F: TWallpaperFitMode): string;
function StrToFitMode(const S: string): TWallpaperFitMode;
function OrientationPrefToStr(O: TOrientationPreference): string;
function StrToOrientationPref(const S: string): TOrientationPreference;
function BackendToStr(B: TLinuxBackendMode): string;
function StrToBackend(const S: string): TLinuxBackendMode;
function IsOnlineSourceKind(K: TSourceKind): Boolean;
function SourceKindLabel(K: TSourceKind): string;
function SourceKindToStr(K: TSourceKind): string;
function StrToSourceKind(const S: string): TSourceKind;

procedure PrepareSingleInstanceGuard(const Identifier: string);
function AtomicMoveFile(const SrcPath, DestPath: string): Boolean;
function AtomicWriteTextFile(const FilePath, Content: string;
  RestrictMode0600: Boolean = False): Boolean;
function AtomicWriteJsonFile(const FilePath, JsonContent: string;
  KeepBackup: Boolean = True; RestrictMode0600: Boolean = True): Boolean;
function LoadJsonObjectWithBackup(const FilePath: string;
  out LoadedFromBackup: Boolean): TJSONObject;

implementation

{$IFDEF UNIX}
uses
  BaseUnix, Unix;
{$ENDIF}

{$IFDEF UNIX}
const
  WALLCYCLE_FD_CLOEXEC = 1; // POSIX FD_CLOEXEC bit (identical on Linux/macOS/BSD)
  {$IFDEF DARWIN}
  WALLCYCLE_O_NOFOLLOW = $0100; // macOS/XNU <sys/fcntl.h> O_NOFOLLOW (not exported by FPC Darwin BaseUnix)
  {$ELSE}
  {$IF Declared(O_NOFOLLOW)}
  WALLCYCLE_O_NOFOLLOW = O_NOFOLLOW;
  {$ELSE}
  WALLCYCLE_O_NOFOLLOW = 0;
  {$ENDIF}
  {$ENDIF}

var
  GSingleInstanceLockFd: cint = -1;

procedure CleanupStaleSimpleIpcPipesInDir(const DirPath, LowerId: string;
  CurrentUid: TUid);
var
  DirHandle: PDir;
  Entry: PDirent;
  EntryName, FullPath: string;
  St: Stat;
begin
  if (DirPath = '') or (LowerId = '') or (not DirectoryExists(DirPath)) then Exit;
  DirHandle := FpOpendir(PChar(DirPath));
  if DirHandle = nil then Exit;
  try
    Entry := FpReaddir(DirHandle^);
    while Entry <> nil do
    begin
      EntryName := StrPas(@Entry^.d_name[0]);
      if (EntryName <> '.') and (EntryName <> '..') and
         (Pos(LowerId, LowerCase(EntryName)) > 0) then
      begin
        FullPath := IncludeTrailingPathDelimiter(DirPath) + EntryName;
        if (FpLstat(PChar(FullPath), St) = 0) and
           (St.st_uid = CurrentUid) and
           (fpS_ISFIFO(St.st_mode) or fpS_ISSOCK(St.st_mode)) then
        begin
          FpUnlink(PChar(FullPath));
        end;
      end;
      Entry := FpReaddir(DirHandle^);
    end;
  finally
    FpClosedir(DirHandle^);
  end;
end;
{$ENDIF}

procedure PrepareSingleInstanceGuard(const Identifier: string);
{$IFDEF UNIX}
var
  LockDir, LockPath, LowerId, TmpDir1, TmpDir2, PrivateTmpDir: string;
  Fd, Flags: cint;
  CurrentUid: TUid;
  DirSt, FileSt: Stat;
begin
  if GSingleInstanceLockFd >= 0 then Exit;
  LowerId := LowerCase(Trim(Identifier));
  if LowerId = '' then Exit;

  CurrentUid := FpGetUID;
  LockDir := Trim(GetEnvironmentVariable('XDG_RUNTIME_DIR'));
  if (LockDir = '') or (FpLstat(PChar(LockDir), DirSt) <> 0) or
     (not fpS_ISDIR(DirSt.st_mode)) or (DirSt.st_uid <> CurrentUid) then
  begin
    LockDir := IncludeTrailingPathDelimiter(GetAppConfigDir(False));
    ForceDirectories(LockDir);
    if (FpLstat(PChar(ExcludeTrailingPathDelimiter(LockDir)), DirSt) <> 0) or
       (not fpS_ISDIR(DirSt.st_mode)) or (DirSt.st_uid <> CurrentUid) then
    begin
      PrivateTmpDir := '/tmp/wallcycle-run-' + IntToStr(QWord(CurrentUid));
      FpMkdir(PChar(PrivateTmpDir), $1C0); // 0700
      if (FpLstat(PChar(PrivateTmpDir), DirSt) = 0) and
         fpS_ISDIR(DirSt.st_mode) and (DirSt.st_uid = CurrentUid) then
      begin
        FpChmod(PChar(PrivateTmpDir), $1C0);
        LockDir := PrivateTmpDir;
      end
      else
        Exit;
    end;
  end;

  LockPath := IncludeTrailingPathDelimiter(LockDir) +
    'wallcycle-' + IntToStr(QWord(CurrentUid)) + '.lock';

  Fd := FpOpen(PChar(LockPath), O_RDWR or O_CREAT or WALLCYCLE_O_NOFOLLOW, $180); // 0600
  if Fd < 0 then Exit;

  if (FpFStat(Fd, FileSt) <> 0) or (not fpS_ISREG(FileSt.st_mode)) or
     (FileSt.st_uid <> CurrentUid) then
  begin
    FpClose(Fd);
    Exit;
  end;

  // Prevent spawned helper processes (swww-daemon, awww-daemon, curl, etc.)
  // from inheriting the lock FD and keeping the lock alive after exit.
  Flags := FpFcntl(Fd, F_GETFD);
  if Flags >= 0 then
    FpFcntl(Fd, F_SETFD, Flags or WALLCYCLE_FD_CLOEXEC);

  if fpFlock(Fd, LOCK_EX or LOCK_NB) = 0 then
  begin
    // Exclusive kernel lock acquired: no other live WallCycle instance exists
    // for this user. Keep Fd open for our lifetime and purge any stale
    // SimpleIPC FIFOs/sockets left behind by a crash or SIGKILL.
    GSingleInstanceLockFd := Fd;

    TmpDir1 := ExcludeTrailingPathDelimiter(GetTempDir(True));
    CleanupStaleSimpleIpcPipesInDir(TmpDir1, LowerId, CurrentUid);

    TmpDir2 := ExcludeTrailingPathDelimiter(GetTempDir(False));
    if (TmpDir2 <> '') and (TmpDir2 <> TmpDir1) then
      CleanupStaleSimpleIpcPipesInDir(TmpDir2, LowerId, CurrentUid);

    if (TmpDir1 <> '/tmp') and (TmpDir2 <> '/tmp') then
      CleanupStaleSimpleIpcPipesInDir('/tmp', LowerId, CurrentUid);
  end
  else
  begin
    // Another live WallCycle process owns the lock: close Fd and preserve
    // its SimpleIPC pipe so TUniqueInstance can forward CLI flags normally.
    FpClose(Fd);
  end;
end;
{$ELSE}
begin
  if Identifier = '' then Exit;
end;
{$ENDIF}

function AtomicMoveFile(const SrcPath, DestPath: string): Boolean;
{$IFDEF WINDOWS}
const
  WALLCYCLE_MOVEFILE_REPLACE_EXISTING = $00000001;
  WALLCYCLE_MOVEFILE_WRITE_THROUGH    = $00000008;
var
  Attempt: Integer;
  WSrc, WDest: UnicodeString;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  Result := False;
  WSrc := UTF8Decode(SrcPath);
  WDest := UTF8Decode(DestPath);
  for Attempt := 1 to 4 do
  begin
    if MoveFileExW(PWideChar(WSrc), PWideChar(WDest),
       WALLCYCLE_MOVEFILE_REPLACE_EXISTING or WALLCYCLE_MOVEFILE_WRITE_THROUGH) then
    begin
      Result := True;
      Exit;
    end;
    Sleep(25);
  end;
  {$ELSE}
  {$IFDEF UNIX}
  Result := (FpRename(PChar(SrcPath), PChar(DestPath)) = 0);
  {$ELSE}
  if FileExists(DestPath) then
    SysUtils.DeleteFile(DestPath);
  Result := RenameFile(SrcPath, DestPath);
  {$ENDIF}
  {$ENDIF}
end;

function AtomicWriteTextFile(const FilePath, Content: string;
  RestrictMode0600: Boolean = False): Boolean;
var
  Dir, TmpPath: string;
  FS: TFileStream;
  {$IFDEF UNIX}
  DirFd: cint;
  {$ENDIF}
begin
  Result := False;
  if Trim(FilePath) = '' then Exit;

  Dir := ExtractFileDir(FilePath);
  if (Dir <> '') and (not DirectoryExists(Dir)) then
  begin
    if not ForceDirectories(Dir) then Exit;
  end;

  TmpPath := FilePath + '.tmp.' + IntToStr(QWord(GetProcessID)) + '.' +
    IntToStr(QWord(PtrUInt(GetCurrentThreadId)));
  try
    FS := TFileStream.Create(TmpPath, fmCreate);
    try
      {$IFDEF UNIX}
      if RestrictMode0600 then
        FpChmod(PChar(TmpPath), $180);
      {$ENDIF}
      if Length(Content) > 0 then
        FS.WriteBuffer(Content[1], Length(Content));
      {$IFDEF UNIX}
      FpFsync(FS.Handle);
      {$ENDIF}
      {$IFDEF WINDOWS}
      FlushFileBuffers(FS.Handle);
      {$ENDIF}
    finally
      FS.Free;
    end;

    Result := AtomicMoveFile(TmpPath, FilePath);
    if Result then
    begin
      {$IFDEF UNIX}
      if Dir <> '' then
      begin
        DirFd := FpOpen(PChar(Dir), O_RDONLY);
        if DirFd >= 0 then
        begin
          FpFsync(DirFd);
          FpClose(DirFd);
        end;
      end;
      {$ENDIF}
    end
    else if FileExists(TmpPath) then
      SysUtils.DeleteFile(TmpPath);
  except
    if FileExists(TmpPath) then
      SysUtils.DeleteFile(TmpPath);
    Result := False;
  end;
end;

function TryParseJsonObjectFile(const APath: string): TJSONObject;
var
  FS: TFileStream;
  Data: TJSONData;
begin
  Result := nil;
  if (APath = '') or (not FileExists(APath)) then Exit;
  Data := nil;
  FS := nil;
  try
    try
      FS := TFileStream.Create(APath, fmOpenRead or fmShareDenyNone);
      if FS.Size <= 0 then Exit;
      Data := GetJSON(FS);
      if Data is TJSONObject then
      begin
        Result := TJSONObject(Data);
        Data := nil;
      end;
    except
      // Corrupt, truncated, or unreadable JSON file
    end;
  finally
    Data.Free;
    FS.Free;
  end;
end;

function AtomicWriteJsonFile(const FilePath, JsonContent: string;
  KeepBackup: Boolean = True; RestrictMode0600: Boolean = True): Boolean;
var
  ExistingObj: TJSONObject;
  BakPath, ExistingContent: string;
  FS: TFileStream;
begin
  Result := False;
  if Trim(FilePath) = '' then Exit;

  if KeepBackup and FileExists(FilePath) then
  begin
    // Only promote the previous primary file to .bak when it is valid JSON,
    // so a corrupted primary file can never overwrite a healthy backup.
    ExistingObj := TryParseJsonObjectFile(FilePath);
    if ExistingObj <> nil then
    begin
      ExistingObj.Free;
      try
        ExistingContent := '';
        FS := TFileStream.Create(FilePath, fmOpenRead or fmShareDenyNone);
        try
          if FS.Size > 0 then
          begin
            SetLength(ExistingContent, FS.Size);
            FS.ReadBuffer(ExistingContent[1], FS.Size);
          end;
        finally
          FS.Free;
        end;
        if Length(ExistingContent) > 0 then
        begin
          BakPath := FilePath + '.bak';
          AtomicWriteTextFile(BakPath, ExistingContent, RestrictMode0600);
        end;
      except
        // Backup refresh failure must never prevent saving the primary file
      end;
    end;
  end;

  Result := AtomicWriteTextFile(FilePath, JsonContent, RestrictMode0600);
end;

function LoadJsonObjectWithBackup(const FilePath: string;
  out LoadedFromBackup: Boolean): TJSONObject;
var
  BakPath: string;
begin
  LoadedFromBackup := False;
  Result := TryParseJsonObjectFile(FilePath);
  if Result <> nil then Exit;

  BakPath := FilePath + '.bak';
  Result := TryParseJsonObjectFile(BakPath);
  if Result <> nil then
    LoadedFromBackup := True;
end;

function ExtractWallHavenIdFromPath(const FilePath: string; out WhId: string): Boolean;
var
  BaseName, Tail, Cand: string;
  P, PrefixLen, I: Integer;
  Ch: Char;
  AllDigits: Boolean;
begin
  Result := False;
  WhId := '';
  if Trim(FilePath) = '' then Exit;

  BaseName := LowerCase(ChangeFileExt(ExtractFileName(FilePath), ''));
  PrefixLen := 10;
  P := Pos('wallhaven-', BaseName);
  if P = 0 then
    P := Pos('wallhaven_', BaseName);
  if P = 0 then
    P := Pos('wallhaven ', BaseName);
  if P = 0 then
  begin
    if (Copy(BaseName, 1, 3) = 'wh-') or (Copy(BaseName, 1, 3) = 'wh_') then
    begin
      P := 1;
      PrefixLen := 3;
    end;
  end;
  if P = 0 then Exit;

  Tail := Copy(BaseName, P + PrefixLen, Length(BaseName));
  Cand := '';
  AllDigits := True;
  for I := 1 to Length(Tail) do
  begin
    Ch := Tail[I];
    if Ch in ['a'..'z', '0'..'9'] then
    begin
      if not (Ch in ['0'..'9']) then
        AllDigits := False;
      Cand := Cand + Ch;
    end
    else
      Break;
  end;

  if Cand = '' then Exit;
  if AllDigits then
  begin
    if Length(Cand) <= 8 then
    begin
      WhId := Cand;
      Result := True;
    end;
  end
  else if (Length(Cand) >= 5) and (Length(Cand) <= 8) then
  begin
    WhId := Cand;
    Result := True;
  end;
end;

function CornerToStr(C: TOverlayCorner): string;
begin
  case C of
    ocTopLeft: Result := 'top-left';
    ocTopRight: Result := 'top-right';
    ocBottomLeft: Result := 'bottom-left';
    ocBottomRight: Result := 'bottom-right';
  else
    Result := 'top-right';
  end;
end;

function StrToCorner(const S: string): TOverlayCorner;
begin
  if S = 'top-left' then Exit(ocTopLeft);
  if S = 'bottom-left' then Exit(ocBottomLeft);
  if S = 'bottom-right' then Exit(ocBottomRight);
  Result := ocTopRight;
end;

function TransitionToStr(T: TWallpaperTransition): string;
begin
  case T of
    wtNone: Result := 'none';
    wtFade: Result := 'fade';
    wtWipe: Result := 'wipe';
    wtLeft: Result := 'left';
    wtRight: Result := 'right';
    wtCenter: Result := 'center';
    wtFilmBurn: Result := 'film_burn';
    wtNaturalWave: Result := 'natural_wave';
    wtRainMelt: Result := 'rain_melt';
    wtInkDissolve: Result := 'ink_dissolve';
    wtPrismWipe: Result := 'prism_wipe';
    wtEarthquakeCollapse: Result := 'earthquake_collapse';
    wtPuzzleBuild: Result := 'puzzle_build';
    wtKaleidoPrism: Result := 'kaleido_prism';
    wtBioluminescentSpores: Result := 'bioluminescent_spores';
    wtShatteredGlass: Result := 'shattered_glass';
    wtSpatialVortex: Result := 'temporal_vortex';
    wtDuneDrift: Result := 'dune_drift';
    wtAtelierLouvers: Result := 'atelier_louvers';
    wtFlipTiles: Result := 'flip_tiles';
    wtMosaicOverlay: Result := 'mosaic_overlay';
    wtFluidMorph: Result := 'fluid_morph';
    wtMonoMorph: Result := 'mono_morph';
    wtSketchMorph: Result := 'sketch_morph';
    wtDepthLayers: Result := 'depth_layers';
  else
    Result := 'fade';
  end;
end;

function StrToTransition(const S: string): TWallpaperTransition;
var
  LowS: string;
begin
  LowS := LowerCase(Trim(S));
  if LowS = 'none' then Exit(wtNone);
  if LowS = 'wipe' then Exit(wtWipe);
  if LowS = 'left' then Exit(wtLeft);
  if LowS = 'right' then Exit(wtRight);
  if LowS = 'center' then Exit(wtCenter);
  if LowS = 'film_burn' then Exit(wtFilmBurn);
  if LowS = 'natural_wave' then Exit(wtNaturalWave);
  if LowS = 'rain_melt' then Exit(wtRainMelt);
  if LowS = 'ink_dissolve' then Exit(wtInkDissolve);
  if LowS = 'prism_wipe' then Exit(wtPrismWipe);
  if LowS = 'earthquake_collapse' then Exit(wtEarthquakeCollapse);
  if LowS = 'puzzle_build' then Exit(wtPuzzleBuild);
  if LowS = 'kaleido_prism' then Exit(wtKaleidoPrism);
  if LowS = 'bioluminescent_spores' then Exit(wtBioluminescentSpores);
  if LowS = 'shattered_glass' then Exit(wtShatteredGlass);
  if LowS = 'temporal_vortex' then Exit(wtSpatialVortex);
  if LowS = 'dune_drift' then Exit(wtDuneDrift);
  if LowS = 'atelier_louvers' then Exit(wtAtelierLouvers);
  if LowS = 'flip_tiles' then Exit(wtFlipTiles);
  if LowS = 'mosaic_overlay' then Exit(wtMosaicOverlay);
  if LowS = 'fluid_morph' then Exit(wtFluidMorph);
  if LowS = 'mono_morph' then Exit(wtMonoMorph);
  if LowS = 'sketch_morph' then Exit(wtSketchMorph);
  if LowS = 'depth_layers' then Exit(wtDepthLayers);
  Result := wtFade;
end;

function TransitionLabel(T: TWallpaperTransition): string;
begin
  case T of
    wtNone: Result := 'None (instant)';
    wtFade: Result := 'Crossfade (Fade)';
    wtWipe: Result := 'Wipe';
    wtLeft: Result := 'Slide Left';
    wtRight: Result := 'Slide Right';
    wtCenter: Result := 'Expand from Center';
    wtFilmBurn: Result := 'Film Burn (GLSL)';
    wtNaturalWave: Result := 'Natural Wave (GLSL)';
    wtRainMelt: Result := 'Rain Melt (GLSL)';
    wtInkDissolve: Result := 'Ink Dissolve (GLSL)';
    wtPrismWipe: Result := 'Prism Wipe (GLSL)';
    wtEarthquakeCollapse: Result := 'Earthquake Collapse (GLSL)';
    wtPuzzleBuild: Result := 'Puzzle Build (GLSL)';
    wtKaleidoPrism: Result := 'Kaleido Prism (GLSL)';
    wtBioluminescentSpores: Result := 'Bioluminescent Spores (GLSL)';
    wtShatteredGlass: Result := 'Shattered Glass (GLSL)';
    wtSpatialVortex: Result := 'Spatial Vortex (GLSL)';
    wtDuneDrift: Result := 'Dune Drift (GLSL)';
    wtAtelierLouvers: Result := 'Atelier Louvers (GLSL)';
    wtFlipTiles: Result := 'Flip Tiles 16x10 (GLSL)';
    wtMosaicOverlay: Result := 'Mosaic Overlay (GLSL)';
    wtFluidMorph: Result := 'Fluid Morph (GLSL)';
    wtMonoMorph: Result := 'Monochrome Morph (GLSL)';
    wtSketchMorph: Result := 'Ink Contour Morph (GLSL)';
    wtDepthLayers: Result := 'Depth Layers Diorama (GLSL)';
  else
    Result := 'Crossfade (Fade)';
  end;
end;

function MultiMonitorToStr(M: TMultiMonitorMode): string;
begin
  case M of
    mmPrimary: Result := 'primary';
    mmIndependent: Result := 'independent';
    mmSpan: Result := 'span';
  else
    Result := 'primary';
  end;
end;

function StrToMultiMonitor(const S: string): TMultiMonitorMode;
var
  LowS: string;
begin
  LowS := LowerCase(Trim(S));
  if LowS = 'independent' then Exit(mmIndependent);
  if LowS = 'span' then Exit(mmSpan);
  Result := mmPrimary;
end;

function FitModeToStr(F: TWallpaperFitMode): string;
begin
  case F of
    wfSmartAuto: Result := 'smart_auto';
    wfCover: Result := 'cover';
    wfFitBlur: Result := 'fit_blur';
    wfFitBars: Result := 'fit_bars';
    wfStretch: Result := 'stretch';
  else
    Result := 'smart_auto';
  end;
end;

function StrToFitMode(const S: string): TWallpaperFitMode;
var
  LowS: string;
begin
  LowS := LowerCase(Trim(S));
  if (LowS = 'cover') or (LowS = 'fill') or (LowS = 'crop') then Exit(wfCover);
  if (LowS = 'fit_blur') or (LowS = 'blur') or (LowS = 'contain_blur') then Exit(wfFitBlur);
  if (LowS = 'fit_bars') or (LowS = 'fit') or (LowS = 'contain') or (LowS = 'letterbox') then Exit(wfFitBars);
  if (LowS = 'stretch') or (LowS = 'scale') then Exit(wfStretch);
  Result := wfSmartAuto;
end;

function OrientationPrefToStr(O: TOrientationPreference): string;
begin
  case O of
    opMatchMonitor: Result := 'monitor';
    opLandscape:    Result := 'landscape';
    opPortrait:     Result := 'portrait';
  else
    Result := 'any';
  end;
end;

function StrToOrientationPref(const S: string): TOrientationPreference;
var
  LowS: string;
begin
  LowS := LowerCase(Trim(S));
  if (LowS = 'monitor') or (LowS = 'match_monitor') or (LowS = 'auto') then Exit(opMatchMonitor);
  if (LowS = 'landscape') or (LowS = 'horizontal') then Exit(opLandscape);
  if (LowS = 'portrait') or (LowS = 'vertical') then Exit(opPortrait);
  Result := opAny;
end;

function BackendToStr(B: TLinuxBackendMode): string;
begin
  case B of
    lbAuto: Result := 'auto';
    lbGnome: Result := 'gnome';
    lbCinnamon: Result := 'cinnamon';
    lbMate: Result := 'mate';
    lbKDE: Result := 'kde';
    lbXFCE: Result := 'xfce';
    lbHyprland: Result := 'hyprland';
    lbSway: Result := 'sway';
    lbNiri: Result := 'niri';
    lbUmbriel: Result := 'umbriel';
    lbAwww: Result := 'awww';
    lbSwww: Result := 'swww';
    lbFeh: Result := 'feh';
    lbNitrogen: Result := 'nitrogen';
    lbOpenGLLayer: Result := 'opengl_layer';
  else
    Result := 'auto';
  end;
end;

function StrToBackend(const S: string): TLinuxBackendMode;
begin
  if S = 'gnome' then Exit(lbGnome);
  if S = 'cinnamon' then Exit(lbCinnamon);
  if S = 'mate' then Exit(lbMate);
  if S = 'kde' then Exit(lbKDE);
  if S = 'xfce' then Exit(lbXFCE);
  if S = 'hyprland' then Exit(lbHyprland);
  if S = 'sway' then Exit(lbSway);
  if S = 'niri' then Exit(lbNiri);
  if S = 'umbriel' then Exit(lbUmbriel);
  if S = 'awww' then Exit(lbAwww);
  if S = 'swww' then Exit(lbSwww);
  if S = 'feh' then Exit(lbFeh);
  if S = 'nitrogen' then Exit(lbNitrogen);
  if S = 'opengl_layer' then Exit(lbOpenGLLayer);
  Result := lbAuto;
end;

function ExtractOnlineTokenFromPath(const FilePath: string; out Token: string): Boolean;
var
  WhId, BaseName, Tail: string;
begin
  Result := False;
  Token := '';
  if ExtractWallHavenIdFromPath(FilePath, WhId) then
  begin
    Token := 'wh:' + LowerCase(WhId);
    Exit(True);
  end;

  BaseName := LowerCase(ChangeFileExt(ExtractFileName(FilePath), ''));
  if Pos('bing-', BaseName) = 1 then
  begin
    Tail := Trim(Copy(BaseName, 6, Length(BaseName)));
    if Tail <> '' then begin Token := 'bing:' + Tail; Exit(True); end;
  end
  else if Pos('bimg-', BaseName) = 1 then
  begin
    Tail := Trim(Copy(BaseName, 6, Length(BaseName)));
    if Tail <> '' then begin Token := 'bimg:' + Tail; Exit(True); end;
  end
  else if Pos('apod-', BaseName) = 1 then
  begin
    Tail := Trim(Copy(BaseName, 6, Length(BaseName)));
    if Tail <> '' then begin Token := 'apod:' + Tail; Exit(True); end;
  end
  else if Pos('natgeo-', BaseName) = 1 then
  begin
    Tail := Trim(Copy(BaseName, 8, Length(BaseName)));
    if Tail <> '' then begin Token := 'natgeo:' + Tail; Exit(True); end;
  end
  else if Pos('10wp-', BaseName) = 1 then
  begin
    Tail := Trim(Copy(BaseName, 6, Length(BaseName)));
    if Tail <> '' then begin Token := '10wp:' + Tail; Exit(True); end;
  end;
end;

function IsOnlineSourceKind(K: TSourceKind): Boolean;
begin
  Result := not (K in [skFavorites, skLocalFolder]);
end;

function SourceKindLabel(K: TSourceKind): string;
begin
  case K of
    skFavorites:    Result := 'Favorites';
    skWallHaven:    Result := 'WallHaven.cc';
    skBing:         Result := 'Bing POTD';
    skBimg:         Result := 'Bimg.cc';
    skNasaApod:     Result := 'NASA APOD';
    skNatGeo:       Result := 'Nat Geo POTD';
    skTenWallpaper: Result := '10wallpaper.com';
  else
    Result := 'PC Folder';
  end;
end;

function SourceKindToStr(K: TSourceKind): string;
begin
  case K of
    skFavorites:    Result := 'favorites';
    skWallHaven:    Result := 'wallhaven';
    skBing:         Result := 'bing';
    skBimg:         Result := 'bimg';
    skNasaApod:     Result := 'nasa_apod';
    skNatGeo:       Result := 'natgeo';
    skTenWallpaper: Result := '10wallpaper';
  else
    Result := 'local';
  end;
end;

function StrToSourceKind(const S: string): TSourceKind;
var
  L: string;
begin
  L := LowerCase(Trim(S));
  if L = 'favorites' then Result := skFavorites
  else if L = 'wallhaven' then Result := skWallHaven
  else if L = 'bing' then Result := skBing
  else if L = 'bimg' then Result := skBimg
  else if (L = 'nasa_apod') or (L = 'apod') then Result := skNasaApod
  else if (L = 'natgeo') or (L = 'nat_geo') then Result := skNatGeo
  else if (L = '10wallpaper') or (L = '10wp') then Result := skTenWallpaper
  else Result := skLocalFolder;
end;

{ TWallpaperSource }

constructor TWallpaperSource.Create(AEnabled: Boolean; AKind: TSourceKind;
  const ATarget: string; const ASorting: string; const ACategories: string;
  const APurity: string);
begin
  inherited Create;
  Enabled := AEnabled;
  Kind := AKind;
  Target := ATarget;
  Sorting := ASorting;
  Categories := ACategories;
  Purity := APurity;
end;

function TWallpaperSource.DisplayLabel: string;
var
  QualStr, ModeStr: string;
  Cnt: Integer;
begin
  case Kind of
    skFavorites:
      Result := '[Favorites] ' + Target;
    skWallHaven:
      Result := Format('[WallHaven.cc] "%s" (%s · Cat:%s · Pur:%s)',
        [Target, Sorting, Categories, Purity]);
    skBing:
      begin
        if SameText(Sorting, '1080p') then QualStr := '1080p' else QualStr := '4K UHD';
        Cnt := StrToIntDef(Trim(Categories), 8);
        if Cnt < 1 then Cnt := 8;
        if Cnt > 16 then Cnt := 16;
        Result := Format('[Bing POTD] %s (%s · %d days)', [Target, QualStr, Cnt]);
      end;
    skBimg:
      begin
        if SameText(Categories, '1080p') then QualStr := '1080p' else QualStr := '4K UHD';
        Cnt := StrToIntDef(Trim(Purity), 20);
        if Cnt < 1 then Cnt := 20;
        if Cnt > 50 then Cnt := 50;
        Result := Format('[Bimg.cc] %s (%s · %s · %d imgs)', [Target, Sorting, QualStr, Cnt]);
      end;
    skNasaApod:
      begin
        if SameText(Sorting, 'random') then ModeStr := 'Random Archive' else ModeStr := 'Latest Archive';
        Cnt := StrToIntDef(Trim(Categories), 20);
        if Cnt < 1 then Cnt := 20;
        if Cnt > 50 then Cnt := 50;
        Result := Format('[NASA APOD] %s (%d imgs)', [ModeStr, Cnt]);
      end;
    skNatGeo:
      begin
        Cnt := StrToIntDef(Trim(Categories), 12);
        if Cnt < 1 then Cnt := 12;
        if Cnt > 30 then Cnt := 30;
        Result := Format('[Nat Geo POTD] Photo of the Day (%d imgs)', [Cnt]);
      end;
    skTenWallpaper:
      begin
        if SameText(Sorting, 'random') then ModeStr := 'Random' else ModeStr := 'Latest';
        QualStr := Trim(Categories);
        if QualStr = '' then QualStr := '3840x2160';
        Cnt := StrToIntDef(Trim(Purity), 20);
        if Cnt < 1 then Cnt := 20;
        if Cnt > 50 then Cnt := 50;
        Result := Format('[10wallpaper] %s (%s · %s · %d imgs)', [Target, ModeStr, QualStr, Cnt]);
      end;
  else
    Result := '[PC Folder] ' + Target;
  end;
end;

function EncodePathSlug(const Raw: string): string;
var
  I: Integer;
  Ch: Char;
  HashVal: Cardinal;
begin
  Result := '';
  HashVal := 2166136261;
  {$PUSH}{$Q-}{$R-}
  for I := 1 to Length(Raw) do
  begin
    Ch := Raw[I];
    HashVal := (HashVal xor Ord(Ch)) * 16777619;
    if Ch in ['A'..'Z'] then
      Result := Result + Chr(Ord(Ch) + 32)
    else if Ch in ['a'..'z', '0'..'9', '-'] then
      Result := Result + Ch
    else if Ch = ' ' then
      Result := Result + '_'
    else
      Result := Result + '_' + LowerCase(IntToHex(Ord(Ch), 2));
  end;
  {$POP}

  while (Length(Result) > 0) and (Result[1] = '_') do
    Delete(Result, 1, 1);
  while (Length(Result) > 0) and (Result[Length(Result)] = '_') do
    Delete(Result, Length(Result), 1);

  if Result = '' then
    Result := 'default';

  if Length(Result) > 64 then
    Result := Copy(Result, 1, 55) + '_' + LowerCase(IntToHex(HashVal, 8));
end;

function TWallpaperSource.GetCacheSubDir(const BaseCacheDir: string): string;
var
  Slug, SortSlug: string;
begin
  case Kind of
    skWallHaven:
      begin
        Slug := EncodePathSlug(Target);
        SortSlug := EncodePathSlug(Sorting);
        Result := IncludeTrailingPathDelimiter(BaseCacheDir) + Slug + '_' + SortSlug;
      end;
    skBing:
      Result := IncludeTrailingPathDelimiter(BaseCacheDir) + 'bing_' + EncodePathSlug(Target);
    skBimg:
      Result := IncludeTrailingPathDelimiter(BaseCacheDir) + 'bimg_' +
        EncodePathSlug(Target) + '_' + EncodePathSlug(Sorting);
    skNasaApod:
      Result := IncludeTrailingPathDelimiter(BaseCacheDir) + 'nasa_apod_' + EncodePathSlug(Sorting);
    skNatGeo:
      Result := IncludeTrailingPathDelimiter(BaseCacheDir) + 'natgeo_potd';
    skTenWallpaper:
      Result := IncludeTrailingPathDelimiter(BaseCacheDir) + '10wallpaper_' +
        EncodePathSlug(Target) + '_' + EncodePathSlug(Sorting);
  else
    Result := IncludeTrailingPathDelimiter(BaseCacheDir) +
      SourceKindToStr(Kind) + '_' + EncodePathSlug(Target);
  end;
end;

function TWallpaperSource.GetWallHavenSubDir(const BaseCacheDir: string): string;
begin
  Result := GetCacheSubDir(BaseCacheDir);
end;

{ TWallCycleConfig }

constructor TWallCycleConfig.Create;
var
  T: TWallpaperTransition;
begin
  inherited Create;
  Sources := TObjectList.Create(True);
  EnabledTransitions := TStringList.Create;
  EnabledTransitions.Duplicates := dupIgnore;
  EnabledTransitions.CaseSensitive := False;
  BlacklistedItems := TStringList.Create;
  BlacklistedItems.Duplicates := dupIgnore;
  BlacklistedItems.CaseSensitive := False;

  IntervalMinutes := 15;
  ScreensaverIntervalSeconds := 15;
  ScreensaverIdleMinutes := 5;
  IncludeSubfolders := True;
  ShuffleOrder := True;
  TransitionStyle := wtFade;
  for T := wtFade to High(TWallpaperTransition) do
    EnabledTransitions.Add(TransitionToStr(T));
  RandomTransition := False;
  TransitionDurationMs := 1800;
  MultiMonitorMode := mmPrimary;
  WallpaperFitMode := wfSmartAuto;
  OrientationPreference := opAny;

  OverlayEnabled := True;
  OverlayCorner := ocTopRight;
  OverlayDateFormat := 'ddd dd mmm yyyy';
  OverlayTimeFormat := 'hh:nn';
  OverlayShowSeconds := False;
  OverlayTimeFontName := 'Sans';
  OverlayTimeFontSize := 32;
  OverlayDateFontName := 'Sans';
  OverlayDateFontSize := 14;
  OverlayBackdropOpacity := 175;
  OverlayTransparentBg := False;
  OverlayMarginX := 40;
  OverlayMarginY := 40;

  TagOverlayEnabled := False;
  TagOverlayCorner := ocBottomLeft;
  TagOverlayWidthPx := 480;
  TagOverlayFontSize := 11;
  TagOverlayMaxTags := 24;
  TagOverlayMarginX := 40;
  TagOverlayMarginY := 40;

  DarkFilterEnabled := True;
  MaxLuminance := 0.38;
  CheckIconZone := True;
  IconZoneMaxLuminance := 0.32;

  WallHavenApiKey := '';
  WallHavenAtLeast := 'auto';
  WallHavenRatio := '';
  WallHavenCategories := '100';
  WallHavenPurity := '100';
  WallHavenMaxPages := 10;
  WallHavenCacheDir := GetDefaultCacheDir;
  WallHavenMaxCached := 100;
  DailySourceRecheck := True;
  LastDailyRecheckUtc := 0;

  FavoritesDir := GetDefaultFavoritesDir;

  SmartPauseFullscreen := True;
  SmartPauseOnBattery := True;
  LinuxBackend := lbAuto;
  UseOpenGLEngine := True;
  StartMinimized := False;
  AutoStart := False;

  AutoCheckUpdates := True;
  SkippedUpdateVersion := '';
  LastUpdateCheckUtc := 0;

  // Built-in Favorites source always pinned as item #0, followed by default WallHaven source
  EnsureFavoritesSourceFirst;
  AddWallHavenSource('dark landscape', 'toplist', '100', '100', False);
end;

destructor TWallCycleConfig.Destroy;
begin
  BlacklistedItems.Free;
  EnabledTransitions.Free;
  Sources.Free;
  inherited Destroy;
end;

function TWallCycleConfig.GetConfigFilePath: string;
var
  Dir: string;
begin
  Dir := IncludeTrailingPathDelimiter(GetAppConfigDir(False));
  ForceDirectories(Dir);
  Result := Dir + 'wallcycle.json';
end;

function TWallCycleConfig.GetDefaultCacheDir: string;
begin
  Result := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'wallhaven_cache';
end;

function TWallCycleConfig.GetDefaultFavoritesDir: string;
begin
  Result := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'favorites';
end;

function TWallCycleConfig.GetSource(Index: Integer): TWallpaperSource;
begin
  Result := TWallpaperSource(Sources[Index]);
end;

procedure TWallCycleConfig.EnsureFavoritesSourceFirst;
var
  I, FavIdx: Integer;
  Src: TWallpaperSource;
  FavDirNorm: string;
  WasEnabled: Boolean;
begin
  if Trim(FavoritesDir) = '' then
    FavoritesDir := GetDefaultFavoritesDir;
  FavDirNorm := ExcludeTrailingPathDelimiter(ExpandFileName(FavoritesDir));

  FavIdx := -1;
  WasEnabled := True;

  for I := 0 to Sources.Count - 1 do
  begin
    Src := GetSource(I);
    if (Src.Kind = skFavorites) or
       ((Src.Kind = skLocalFolder) and (Trim(Src.Target) <> '') and
        SameFileName(ExcludeTrailingPathDelimiter(ExpandFileName(Src.Target)), FavDirNorm)) then
    begin
      if FavIdx < 0 then
      begin
        FavIdx := I;
        WasEnabled := Src.Enabled;
      end;
    end;
  end;

  for I := Sources.Count - 1 downto 0 do
  begin
    if I = FavIdx then Continue;
    Src := GetSource(I);
    if (Src.Kind = skFavorites) or
       ((Src.Kind = skLocalFolder) and (Trim(Src.Target) <> '') and
        SameFileName(ExcludeTrailingPathDelimiter(ExpandFileName(Src.Target)), FavDirNorm)) then
    begin
      Sources.Delete(I);
      if I < FavIdx then
        Dec(FavIdx);
    end;
  end;

  if FavIdx < 0 then
    Sources.Insert(0, TWallpaperSource.Create(True, skFavorites, FavoritesDir))
  else
  begin
    Src := GetSource(FavIdx);
    Src.Kind := skFavorites;
    Src.Target := FavoritesDir;
    Src.Enabled := WasEnabled;
    if FavIdx > 0 then
      Sources.Move(FavIdx, 0);
  end;
end;

procedure TWallCycleConfig.AddLocalFolder(const DirPath: string; AEnabled: Boolean);
var
  I: Integer;
  Src: TWallpaperSource;
  FavNorm, DirNorm: string;
begin
  EnsureFavoritesSourceFirst;
  FavNorm := ExcludeTrailingPathDelimiter(ExpandFileName(FavoritesDir));
  DirNorm := ExcludeTrailingPathDelimiter(ExpandFileName(DirPath));
  if (Trim(DirPath) <> '') and SameFileName(DirNorm, FavNorm) then
  begin
    if AEnabled and (Sources.Count > 0) then
      GetSource(0).Enabled := True;
    Exit;
  end;

  for I := 0 to Sources.Count - 1 do
  begin
    Src := GetSource(I);
    if (Src.Kind = skLocalFolder) and (Src.Target = DirPath) then
    begin
      if AEnabled then Src.Enabled := True;
      Exit;
    end;
  end;
  Sources.Add(TWallpaperSource.Create(AEnabled, skLocalFolder, DirPath));
end;

procedure TWallCycleConfig.AddOnlineSource(AKind: TSourceKind; const ATarget,
  ASorting, ACategories, APurity: string; AEnabled: Boolean);
var
  I: Integer;
  Src: TWallpaperSource;
  TVal, SVal: string;
  Match: Boolean;
begin
  if not IsOnlineSourceKind(AKind) then Exit;
  TVal := Trim(ATarget);
  SVal := Trim(ASorting);
  if (AKind = skWallHaven) and (TVal = '') then Exit;
  if TVal = '' then TVal := SourceKindToStr(AKind);

  for I := 0 to Sources.Count - 1 do
  begin
    Src := GetSource(I);
    if Src.Kind <> AKind then Continue;

    case AKind of
      skBing:     Match := SameText(Src.Target, TVal);
      skNasaApod: Match := SameText(Src.Sorting, SVal);
      skNatGeo:   Match := True;
    else
      Match := SameText(Src.Target, TVal) and SameText(Src.Sorting, SVal);
    end;

    if Match then
    begin
      Src.Target := TVal;
      Src.Sorting := SVal;
      Src.Categories := ACategories;
      Src.Purity := APurity;
      if AEnabled then Src.Enabled := True;
      Exit;
    end;
  end;
  Sources.Add(TWallpaperSource.Create(AEnabled, AKind, TVal, SVal, ACategories, APurity));
end;

procedure TWallCycleConfig.AddWallHavenSource(const Query, Sorting, Categories,
  Purity: string; AEnabled: Boolean);
begin
  AddOnlineSource(skWallHaven, Query, Sorting, Categories, Purity, AEnabled);
end;

function TWallCycleConfig.IsBlacklisted(const FilePath: string; const WhId: string): Boolean;
var
  I: Integer;
  Token, Entry: string;
begin
  Result := False;
  Token := '';
  if Trim(WhId) <> '' then
  begin
    if Pos(':', WhId) > 0 then
      Token := LowerCase(Trim(WhId))
    else
      Token := 'wh:' + LowerCase(Trim(WhId));
  end
  else
    ExtractOnlineTokenFromPath(FilePath, Token);

  for I := 0 to BlacklistedItems.Count - 1 do
  begin
    Entry := Trim(BlacklistedItems[I]);
    if Entry = '' then Continue;
    if (Token <> '') and SameText(Entry, Token) then
      Exit(True);
    if (FilePath <> '') and SameFileName(Entry, FilePath) then
      Exit(True);
  end;
end;

function TWallCycleConfig.AddToBlacklist(const FilePath: string;
  out DeletedFromCache: Boolean): Boolean;
var
  Token, CachePrefix, NormPath: string;
begin
  Result := False;
  DeletedFromCache := False;
  if Trim(FilePath) = '' then Exit;

  if ExtractOnlineTokenFromPath(FilePath, Token) and (Token <> '') then
  begin
    if BlacklistedItems.IndexOf(Token) < 0 then
      BlacklistedItems.Add(Token);
  end;

  if BlacklistedItems.IndexOf(FilePath) < 0 then
    BlacklistedItems.Add(FilePath);

  CachePrefix := LowerCase(IncludeTrailingPathDelimiter(ExpandFileName(WallHavenCacheDir)));
  NormPath := LowerCase(ExpandFileName(FilePath));
  if (Pos(CachePrefix, NormPath) = 1) and FileExists(FilePath) then
    DeletedFromCache := DeleteFile(FilePath);

  Result := True;
end;

procedure TWallCycleConfig.ClearBlacklist;
begin
  BlacklistedItems.Clear;
end;

function TWallCycleConfig.SaveFavorite(const SourcePath: string;
  out DestPath, ErrMsg: string): Boolean;
var
  BaseName, Ext, NameNoExt: string;
  SrcFS, DstFS: TFileStream;
  Suffix: Integer;
begin
  Result := False;
  DestPath := '';
  ErrMsg := '';
  if (Trim(SourcePath) = '') or (not FileExists(SourcePath)) then
  begin
    ErrMsg := 'Source image file not found.';
    Exit;
  end;

  if Trim(FavoritesDir) = '' then
    FavoritesDir := GetDefaultFavoritesDir;
  if not ForceDirectories(FavoritesDir) then
  begin
    ErrMsg := 'Unable to create favorites folder: ' + FavoritesDir;
    Exit;
  end;

  BaseName := ExtractFileName(SourcePath);
  DestPath := IncludeTrailingPathDelimiter(FavoritesDir) + BaseName;
  if SameFileName(ExpandFileName(SourcePath), ExpandFileName(DestPath)) or FileExists(DestPath) then
  begin
    if FileExists(DestPath) then
    begin
      if SameFileName(ExpandFileName(SourcePath), ExpandFileName(DestPath)) then
      begin
        Result := True;
        Exit;
      end;
      NameNoExt := ChangeFileExt(BaseName, '');
      Ext := ExtractFileExt(BaseName);
      if (Pos('wallhaven-', LowerCase(NameNoExt)) = 1) or
         (Pos('bing-', LowerCase(NameNoExt)) = 1) or
         (Pos('bimg-', LowerCase(NameNoExt)) = 1) or
         (Pos('apod-', LowerCase(NameNoExt)) = 1) or
         (Pos('natgeo-', LowerCase(NameNoExt)) = 1) or
         (Pos('10wp-', LowerCase(NameNoExt)) = 1) then
      begin
        Result := True;
        Exit;
      end;
      Suffix := 2;
      while FileExists(IncludeTrailingPathDelimiter(FavoritesDir) +
        NameNoExt + '_' + IntToStr(Suffix) + Ext) do
        Inc(Suffix);
      DestPath := IncludeTrailingPathDelimiter(FavoritesDir) +
        NameNoExt + '_' + IntToStr(Suffix) + Ext;
    end;
  end;

  try
    SrcFS := TFileStream.Create(SourcePath, fmOpenRead or fmShareDenyNone);
    try
      DstFS := TFileStream.Create(DestPath, fmCreate);
      try
        DstFS.CopyFrom(SrcFS, 0);
      finally
        DstFS.Free;
      end;
    finally
      SrcFS.Free;
    end;
    Result := True;
  except
    on E: Exception do
    begin
      if (DestPath <> '') and FileExists(DestPath) and
         (not SameFileName(ExpandFileName(SourcePath), ExpandFileName(DestPath))) then
        DeleteFile(DestPath);
      ErrMsg := E.Message;
      Result := False;
    end;
  end;
end;

function TWallCycleConfig.ResolveNextTransition(var SeqIdx: Integer): TWallpaperTransition;
var
  T: TWallpaperTransition;
  ActiveList: array of TWallpaperTransition;
  Count: Integer;
begin
  SetLength(ActiveList, 0);
  Count := 0;
  for T := wtFade to High(TWallpaperTransition) do
  begin
    if EnabledTransitions.IndexOf(TransitionToStr(T)) >= 0 then
    begin
      SetLength(ActiveList, Count + 1);
      ActiveList[Count] := T;
      Inc(Count);
    end;
  end;

  if Count = 0 then
    Exit(wtNone);
  if Count = 1 then
    Exit(ActiveList[0]);

  if RandomTransition then
    Result := ActiveList[Random(Count)]
  else
  begin
    Result := ActiveList[SeqIdx mod Count];
    SeqIdx := (SeqIdx + 1) mod Count;
  end;
end;

procedure TWallCycleConfig.Load;
var
  Path, ItemStr, LegacyTrans: string;
  Obj, SrcObj: TJSONObject;
  Arr, KnownArr: TJSONArray;
  KnownSet: TStringList;
  I, LegacySize, LegacyMargin: Integer;
  LegacyFont: string;
  T: TWallpaperTransition;
  NeedsTransitionMigration, LoadedFromBackup: Boolean;
begin
  Path := GetConfigFilePath;
  LoadedFromBackup := False;
  Obj := LoadJsonObjectWithBackup(Path, LoadedFromBackup);
  if Obj = nil then Exit;

  NeedsTransitionMigration := False;
  try
    try
      IntervalMinutes := Obj.Get('intervalMinutes', IntervalMinutes);
      if IntervalMinutes < 1 then IntervalMinutes := 1;
      if IntervalMinutes > 1440 then IntervalMinutes := 1440;
    ScreensaverIntervalSeconds := Obj.Get('screensaverIntervalSeconds', ScreensaverIntervalSeconds);
    if ScreensaverIntervalSeconds < 3 then ScreensaverIntervalSeconds := 3;
    if ScreensaverIntervalSeconds > 3600 then ScreensaverIntervalSeconds := 3600;
    ScreensaverIdleMinutes := Obj.Get('screensaverIdleMinutes', ScreensaverIdleMinutes);
    if ScreensaverIdleMinutes < 1 then ScreensaverIdleMinutes := 1;
    if ScreensaverIdleMinutes > 240 then ScreensaverIdleMinutes := 240;
    IncludeSubfolders := Obj.Get('includeSubfolders', IncludeSubfolders);
    ShuffleOrder := Obj.Get('shuffleOrder', ShuffleOrder);
    RandomTransition := Obj.Get('randomTransition', RandomTransition);

    Arr := Obj.Get('enabledTransitions', TJSONArray(nil));
    if Arr <> nil then
    begin
      EnabledTransitions.Clear;
      for I := 0 to Arr.Count - 1 do
      begin
        ItemStr := LowerCase(Trim(Arr.Strings[I]));
        if (ItemStr = '') or (ItemStr = 'none') or (ItemStr = 'random') or (ItemStr = 'sequential') then
          Continue;
        T := StrToTransition(ItemStr);
        if TransitionToStr(T) = ItemStr then
          EnabledTransitions.Add(ItemStr);
      end;
    end
    else
    begin
      LegacyTrans := LowerCase(Trim(Obj.Get('transitionStyle', '')));
      if LegacyTrans <> '' then
      begin
        EnabledTransitions.Clear;
        if LegacyTrans = 'none' then
          RandomTransition := False
        else if (LegacyTrans = 'random') or (LegacyTrans = 'sequential') then
        begin
          for T := wtFade to High(TWallpaperTransition) do
            EnabledTransitions.Add(TransitionToStr(T));
          RandomTransition := (LegacyTrans = 'random');
        end
        else
        begin
          T := StrToTransition(LegacyTrans);
          if T <> wtNone then
            EnabledTransitions.Add(TransitionToStr(T));
          RandomTransition := False;
        end;
      end;
    end;

    // Auto-enable newly introduced transitions that did not exist in the
    // previous saved configuration (unless transitions are explicitly off).
    KnownSet := TStringList.Create;
    try
      KnownSet.Duplicates := dupIgnore;
      KnownSet.CaseSensitive := False;
      KnownArr := Obj.Get('knownTransitions', TJSONArray(nil));
      if KnownArr <> nil then
      begin
        for I := 0 to KnownArr.Count - 1 do
        begin
          ItemStr := LowerCase(Trim(KnownArr.Strings[I]));
          if ItemStr <> '' then
            KnownSet.Add(ItemStr);
        end;
      end
      else
      begin
        // Earlier config without knownTransitions: mark pre-existing effects
        // (fade..shattered_glass) as already known so newly added transitions
        // are automatically enabled once on upgrade.
        for T := wtFade to wtShatteredGlass do
          KnownSet.Add(TransitionToStr(T));
      end;

      if EnabledTransitions.Count > 0 then
      begin
        for T := wtFade to High(TWallpaperTransition) do
        begin
          ItemStr := TransitionToStr(T);
          if KnownSet.IndexOf(ItemStr) < 0 then
          begin
            EnabledTransitions.Add(ItemStr);
            NeedsTransitionMigration := True;
          end;
        end;
      end
      else if KnownArr = nil then
        NeedsTransitionMigration := True;
    finally
      KnownSet.Free;
    end;

    if EnabledTransitions.Count = 0 then
      TransitionStyle := wtNone
    else
      TransitionStyle := StrToTransition(EnabledTransitions[0]);

    TransitionDurationMs := Obj.Get('transitionDurationMs', TransitionDurationMs);
    if TransitionDurationMs < 200 then TransitionDurationMs := 200;
    if TransitionDurationMs > 10000 then TransitionDurationMs := 10000;
    MultiMonitorMode := StrToMultiMonitor(Obj.Get('multiMonitorMode', MultiMonitorToStr(MultiMonitorMode)));
    WallpaperFitMode := StrToFitMode(Obj.Get('wallpaperFitMode', FitModeToStr(WallpaperFitMode)));
    OrientationPreference := StrToOrientationPref(Obj.Get('orientationPreference', OrientationPrefToStr(OrientationPreference)));

    Arr := Obj.Get('sources', TJSONArray(nil));
    if Arr <> nil then
    begin
      Sources.Clear;
      for I := 0 to Arr.Count - 1 do
      begin
        if not (Arr.Items[I] is TJSONObject) then Continue;
        SrcObj := TJSONObject(Arr.Items[I]);
        Sources.Add(TWallpaperSource.Create(
          SrcObj.Get('enabled', True),
          StrToSourceKind(SrcObj.Get('kind', 'local')),
          SrcObj.Get('target', ''),
          SrcObj.Get('sorting', 'toplist'),
          SrcObj.Get('categories', '100'),
          SrcObj.Get('purity', '100')
        ));
      end;
    end
    else
    begin
      Arr := Obj.Get('folders', TJSONArray(nil));
      if Arr <> nil then
      begin
        Sources.Clear;
        for I := 0 to Arr.Count - 1 do
          if DirectoryExists(Arr.Strings[I]) then
            AddLocalFolder(Arr.Strings[I], True);
      end;
    end;

    OverlayEnabled := Obj.Get('overlayEnabled', OverlayEnabled);
    OverlayCorner := StrToCorner(Obj.Get('overlayCorner', CornerToStr(OverlayCorner)));
    OverlayDateFormat := Obj.Get('overlayDateFormat', OverlayDateFormat);
    OverlayTimeFormat := Obj.Get('overlayTimeFormat', OverlayTimeFormat);
    OverlayShowSeconds := Obj.Get('overlayShowSeconds', OverlayShowSeconds);
    LegacyFont := Obj.Get('overlayFontName', 'Sans');
    LegacySize := Obj.Get('overlayFontSize', 32);
    OverlayTimeFontName := Obj.Get('overlayTimeFontName', LegacyFont);
    OverlayTimeFontSize := Obj.Get('overlayTimeFontSize', LegacySize);
    if OverlayTimeFontSize < 10 then OverlayTimeFontSize := 10;
    if OverlayTimeFontSize > 144 then OverlayTimeFontSize := 144;
    OverlayDateFontName := Obj.Get('overlayDateFontName', LegacyFont);
    OverlayDateFontSize := Obj.Get('overlayDateFontSize', Round(LegacySize * 0.44));
    if OverlayDateFontSize < 8 then OverlayDateFontSize := 8;
    if OverlayDateFontSize > 96 then OverlayDateFontSize := 96;
    I := Obj.Get('overlayBackdropOpacity', Integer(OverlayBackdropOpacity));
    if I < 0 then I := 0;
    if I > 255 then I := 255;
    OverlayBackdropOpacity := Byte(I);
    OverlayTransparentBg := Obj.Get('overlayTransparentBg', OverlayTransparentBg);
    LegacyMargin := Obj.Get('overlayMarginPx', 40);
    OverlayMarginX := Obj.Get('overlayMarginX', LegacyMargin);
    OverlayMarginY := Obj.Get('overlayMarginY', LegacyMargin);
    if OverlayMarginX < 0 then OverlayMarginX := 0;
    if OverlayMarginX > 400 then OverlayMarginX := 400;
    if OverlayMarginY < 0 then OverlayMarginY := 0;
    if OverlayMarginY > 400 then OverlayMarginY := 400;

    TagOverlayEnabled := Obj.Get('tagOverlayEnabled', TagOverlayEnabled);
    TagOverlayCorner := StrToCorner(Obj.Get('tagOverlayCorner', CornerToStr(TagOverlayCorner)));
    TagOverlayWidthPx := Obj.Get('tagOverlayWidthPx', TagOverlayWidthPx);
    if TagOverlayWidthPx < 160 then TagOverlayWidthPx := 160;
    if TagOverlayWidthPx > 1600 then TagOverlayWidthPx := 1600;
    TagOverlayFontSize := Obj.Get('tagOverlayFontSize', TagOverlayFontSize);
    if TagOverlayFontSize < 8 then TagOverlayFontSize := 8;
    if TagOverlayFontSize > 36 then TagOverlayFontSize := 36;
    TagOverlayMaxTags := Obj.Get('tagOverlayMaxTags', TagOverlayMaxTags);
    if TagOverlayMaxTags < 0 then TagOverlayMaxTags := 0;
    if TagOverlayMaxTags > 100 then TagOverlayMaxTags := 100;
    TagOverlayMarginX := Obj.Get('tagOverlayMarginX', OverlayMarginX);
    TagOverlayMarginY := Obj.Get('tagOverlayMarginY', OverlayMarginY);
    if TagOverlayMarginX < 0 then TagOverlayMarginX := 0;
    if TagOverlayMarginX > 400 then TagOverlayMarginX := 400;
    if TagOverlayMarginY < 0 then TagOverlayMarginY := 0;
    if TagOverlayMarginY > 400 then TagOverlayMarginY := 400;

    DarkFilterEnabled := Obj.Get('darkFilterEnabled', DarkFilterEnabled);
    MaxLuminance := Obj.Get('maxLuminance', MaxLuminance);
    if MaxLuminance < 0.05 then MaxLuminance := 0.05;
    if MaxLuminance > 1.0 then MaxLuminance := 1.0;
    CheckIconZone := Obj.Get('checkIconZone', CheckIconZone);
    IconZoneMaxLuminance := Obj.Get('iconZoneMaxLuminance', IconZoneMaxLuminance);
    if IconZoneMaxLuminance < 0.05 then IconZoneMaxLuminance := 0.05;
    if IconZoneMaxLuminance > 1.0 then IconZoneMaxLuminance := 1.0;

    WallHavenApiKey := Obj.Get('wallHavenApiKey', WallHavenApiKey);
    WallHavenAtLeast := Obj.Get('wallHavenAtLeast', WallHavenAtLeast);
    WallHavenRatio := Obj.Get('wallHavenRatio', WallHavenRatio);
    WallHavenCategories := Obj.Get('wallHavenCategories', WallHavenCategories);
    WallHavenPurity := Obj.Get('wallHavenPurity', WallHavenPurity);
    WallHavenMaxPages := Obj.Get('wallHavenMaxPages', WallHavenMaxPages);
    if WallHavenMaxPages < 1 then WallHavenMaxPages := 1;
    if WallHavenMaxPages > 25 then WallHavenMaxPages := 25;
    WallHavenCacheDir := Trim(Obj.Get('wallHavenCacheDir', GetDefaultCacheDir));
    if WallHavenCacheDir = '' then
      WallHavenCacheDir := GetDefaultCacheDir;
    WallHavenMaxCached := Obj.Get('wallHavenMaxCached', WallHavenMaxCached);
    if WallHavenMaxCached < 5 then WallHavenMaxCached := 5;
    if WallHavenMaxCached > 2000 then WallHavenMaxCached := 2000;
    DailySourceRecheck := Obj.Get('dailySourceRecheck', DailySourceRecheck);
    LastDailyRecheckUtc := Obj.Get('lastDailyRecheckUtc', LastDailyRecheckUtc);

    FavoritesDir := Trim(Obj.Get('favoritesDir', GetDefaultFavoritesDir));
    if FavoritesDir = '' then
      FavoritesDir := GetDefaultFavoritesDir;
    BlacklistedItems.Clear;
    Arr := Obj.Get('blacklist', TJSONArray(nil));
    if Arr <> nil then
    begin
      for I := 0 to Arr.Count - 1 do
      begin
        ItemStr := Trim(Arr.Strings[I]);
        if ItemStr <> '' then
          BlacklistedItems.Add(ItemStr);
      end;
    end;

    SmartPauseFullscreen := Obj.Get('smartPauseFullscreen', SmartPauseFullscreen);
    SmartPauseOnBattery := Obj.Get('smartPauseOnBattery', SmartPauseOnBattery);
    LinuxBackend := StrToBackend(Obj.Get('linuxBackend', BackendToStr(LinuxBackend)));
    UseOpenGLEngine := Obj.Get('useOpenGLEngine', UseOpenGLEngine);
    StartMinimized := Obj.Get('startMinimized', StartMinimized);
    AutoStart := Obj.Get('autoStart', AutoStart);

    AutoCheckUpdates := Obj.Get('autoCheckUpdates', AutoCheckUpdates);
    SkippedUpdateVersion := Obj.Get('skippedUpdateVersion', SkippedUpdateVersion);
    LastUpdateCheckUtc := Obj.Get('lastUpdateCheckUtc', LastUpdateCheckUtc);
    except
      // Malformed JSON field types fall back to defaults for remaining fields
    end;
  finally
    Obj.Free;
  end;

  EnsureFavoritesSourceFirst;

  if NeedsTransitionMigration or LoadedFromBackup then
  begin
    try
      Save;
    except
      // Ignore write failure in read-only environments
    end;
  end;
end;

procedure TWallCycleConfig.Save;
var
  Obj, SrcObj, ExistingObj: TJSONObject;
  Arr: TJSONArray;
  I, DiskScrSec, DiskScrIdle: Integer;
  Src: TWallpaperSource;
  S, CfgPath: string;
  T: TWallpaperTransition;
  DummyBackup: Boolean;
begin
  // Preserve latest screensaver settings saved independently via /c or --screensaver-config
  // so saving desktop wallpaper settings never clobbers the screensaver timers.
  CfgPath := GetConfigFilePath;
  ExistingObj := LoadJsonObjectWithBackup(CfgPath, DummyBackup);
  if ExistingObj <> nil then
  begin
    try
      if ExistingObj.IndexOfName('screensaverIntervalSeconds') >= 0 then
      begin
        DiskScrSec := ExistingObj.Get('screensaverIntervalSeconds', ScreensaverIntervalSeconds);
        if (DiskScrSec >= 3) and (DiskScrSec <= 3600) then
          ScreensaverIntervalSeconds := DiskScrSec;
      end;
      if ExistingObj.IndexOfName('screensaverIdleMinutes') >= 0 then
      begin
        DiskScrIdle := ExistingObj.Get('screensaverIdleMinutes', ScreensaverIdleMinutes);
        if (DiskScrIdle >= 1) and (DiskScrIdle <= 240) then
          ScreensaverIdleMinutes := DiskScrIdle;
      end;
    finally
      ExistingObj.Free;
    end;
  end;

  Obj := TJSONObject.Create;
  try
    Obj.Add('intervalMinutes', IntervalMinutes);
    Obj.Add('screensaverIntervalSeconds', ScreensaverIntervalSeconds);
    Obj.Add('screensaverIdleMinutes', ScreensaverIdleMinutes);
    Obj.Add('includeSubfolders', IncludeSubfolders);
    Obj.Add('shuffleOrder', ShuffleOrder);
    if EnabledTransitions.Count = 0 then
      Obj.Add('transitionStyle', 'none')
    else if EnabledTransitions.Count = 1 then
      Obj.Add('transitionStyle', EnabledTransitions[0])
    else if RandomTransition then
      Obj.Add('transitionStyle', 'random')
    else
      Obj.Add('transitionStyle', 'sequential');

    Arr := TJSONArray.Create;
    for I := 0 to EnabledTransitions.Count - 1 do
      if Trim(EnabledTransitions[I]) <> '' then
        Arr.Add(EnabledTransitions[I]);
    Obj.Add('enabledTransitions', Arr);

    Arr := TJSONArray.Create;
    for T := wtFade to High(TWallpaperTransition) do
      Arr.Add(TransitionToStr(T));
    Obj.Add('knownTransitions', Arr);

    Obj.Add('randomTransition', RandomTransition);
    Obj.Add('transitionDurationMs', TransitionDurationMs);
    Obj.Add('multiMonitorMode', MultiMonitorToStr(MultiMonitorMode));
    Obj.Add('wallpaperFitMode', FitModeToStr(WallpaperFitMode));
    Obj.Add('orientationPreference', OrientationPrefToStr(OrientationPreference));

    EnsureFavoritesSourceFirst;
    Arr := TJSONArray.Create;
    for I := 0 to Sources.Count - 1 do
    begin
      Src := GetSource(I);
      SrcObj := TJSONObject.Create;
      SrcObj.Add('enabled', Src.Enabled);
      SrcObj.Add('kind', SourceKindToStr(Src.Kind));
      SrcObj.Add('target', Src.Target);
      SrcObj.Add('sorting', Src.Sorting);
      SrcObj.Add('categories', Src.Categories);
      SrcObj.Add('purity', Src.Purity);
      Arr.Add(SrcObj);
    end;
    Obj.Add('sources', Arr);

    Obj.Add('overlayEnabled', OverlayEnabled);
    Obj.Add('overlayCorner', CornerToStr(OverlayCorner));
    Obj.Add('overlayDateFormat', OverlayDateFormat);
    Obj.Add('overlayTimeFormat', OverlayTimeFormat);
    Obj.Add('overlayShowSeconds', OverlayShowSeconds);
    Obj.Add('overlayTimeFontName', OverlayTimeFontName);
    Obj.Add('overlayTimeFontSize', OverlayTimeFontSize);
    Obj.Add('overlayDateFontName', OverlayDateFontName);
    Obj.Add('overlayDateFontSize', OverlayDateFontSize);
    Obj.Add('overlayBackdropOpacity', Integer(OverlayBackdropOpacity));
    Obj.Add('overlayTransparentBg', OverlayTransparentBg);
    Obj.Add('overlayMarginX', OverlayMarginX);
    Obj.Add('overlayMarginY', OverlayMarginY);
    Obj.Add('overlayMarginPx', OverlayMarginX);

    Obj.Add('tagOverlayEnabled', TagOverlayEnabled);
    Obj.Add('tagOverlayCorner', CornerToStr(TagOverlayCorner));
    Obj.Add('tagOverlayWidthPx', TagOverlayWidthPx);
    Obj.Add('tagOverlayFontSize', TagOverlayFontSize);
    Obj.Add('tagOverlayMaxTags', TagOverlayMaxTags);
    Obj.Add('tagOverlayMarginX', TagOverlayMarginX);
    Obj.Add('tagOverlayMarginY', TagOverlayMarginY);

    Obj.Add('darkFilterEnabled', DarkFilterEnabled);
    Obj.Add('maxLuminance', MaxLuminance);
    Obj.Add('checkIconZone', CheckIconZone);
    Obj.Add('iconZoneMaxLuminance', IconZoneMaxLuminance);

    Obj.Add('wallHavenApiKey', WallHavenApiKey);
    Obj.Add('wallHavenAtLeast', WallHavenAtLeast);
    Obj.Add('wallHavenRatio', WallHavenRatio);
    Obj.Add('wallHavenCategories', WallHavenCategories);
    Obj.Add('wallHavenPurity', WallHavenPurity);
    Obj.Add('wallHavenMaxPages', WallHavenMaxPages);
    Obj.Add('wallHavenCacheDir', WallHavenCacheDir);
    Obj.Add('wallHavenMaxCached', WallHavenMaxCached);
    Obj.Add('dailySourceRecheck', DailySourceRecheck);
    Obj.Add('lastDailyRecheckUtc', LastDailyRecheckUtc);

    Obj.Add('favoritesDir', FavoritesDir);
    Arr := TJSONArray.Create;
    for I := 0 to BlacklistedItems.Count - 1 do
      if Trim(BlacklistedItems[I]) <> '' then
        Arr.Add(BlacklistedItems[I]);
    Obj.Add('blacklist', Arr);

    Obj.Add('smartPauseFullscreen', SmartPauseFullscreen);
    Obj.Add('smartPauseOnBattery', SmartPauseOnBattery);
    Obj.Add('linuxBackend', BackendToStr(LinuxBackend));
    Obj.Add('useOpenGLEngine', UseOpenGLEngine);
    Obj.Add('startMinimized', StartMinimized);
    Obj.Add('autoStart', AutoStart);

    Obj.Add('autoCheckUpdates', AutoCheckUpdates);
    Obj.Add('skippedUpdateVersion', SkippedUpdateVersion);
    Obj.Add('lastUpdateCheckUtc', LastUpdateCheckUtc);

    S := Obj.FormatJSON;
    AtomicWriteJsonFile(CfgPath, S, True);
  finally
    Obj.Free;
  end;
end;

procedure TWallCycleConfig.SaveScreensaverIntervalOnly(ASeconds: Integer);
begin
  SaveScreensaverSettingsOnly(ASeconds, ScreensaverIdleMinutes);
end;

procedure TWallCycleConfig.SaveScreensaverSettingsOnly(ASeconds, AIdleMinutes: Integer);
var
  Path, S: string;
  Obj: TJSONObject;
  Idx: Integer;
  DummyBackup: Boolean;
begin
  if ASeconds < 3 then ASeconds := 3;
  if ASeconds > 3600 then ASeconds := 3600;
  if AIdleMinutes < 1 then AIdleMinutes := 1;
  if AIdleMinutes > 240 then AIdleMinutes := 240;
  ScreensaverIntervalSeconds := ASeconds;
  ScreensaverIdleMinutes := AIdleMinutes;

  Path := GetConfigFilePath;
  Obj := LoadJsonObjectWithBackup(Path, DummyBackup);
  if Obj = nil then
  begin
    Save;
    Exit;
  end;

  try
    Idx := Obj.IndexOfName('screensaverIntervalSeconds');
    if Idx >= 0 then
      Obj.Delete(Idx);
    Obj.Add('screensaverIntervalSeconds', ScreensaverIntervalSeconds);

    Idx := Obj.IndexOfName('screensaverIdleMinutes');
    if Idx >= 0 then
      Obj.Delete(Idx);
    Obj.Add('screensaverIdleMinutes', ScreensaverIdleMinutes);

    S := Obj.FormatJSON;
    AtomicWriteJsonFile(Path, S, True);
  finally
    Obj.Free;
  end;
end;

{$IFDEF WINDOWS}
function GetWallCycleWinAppName: string;
begin
  // Ensures WallCycle.exe, WallCycle.scr, and Windows 8.3 short paths
  // (e.g. WALLCY~1.SCR) always share %LOCALAPPDATA%\WallCycle\wallcycle.json.
  Result := 'WallCycle';
end;

initialization
  OnGetApplicationName := @GetWallCycleWinAppName;
{$ENDIF}

{$IFDEF UNIX}
finalization
  if GSingleInstanceLockFd >= 0 then
  begin
    FpClose(GSingleInstanceLockFd);
    GSingleInstanceLockFd := -1;
  end;
{$ENDIF}

end.
