unit uGalleryThumbEngine;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, SyncObjs, Graphics,
  IntfGraphics, FPImage, FPReadJPEG, FPReadPNG, FPReadBMP,
  uConfig, uLuminanceFilter, uImageOverlay, uWallHavenClient;

const
  GALLERY_THUMB_W = 168;
  GALLERY_THUMB_H = 94;
  GALLERY_THUMB_CACHE_MAX = 120;

type
  TGalleryThumbResult = record
    FilePath: string;
    RGB: TBytes;
    ThumbW: Integer;
    ThumbH: Integer;
    OrigW: Integer;
    OrigH: Integer;
    Failed: Boolean;
  end;

  TGalleryThumbResultArray = array of TGalleryThumbResult;

  TGalleryThumbThread = class(TThread)
  private
    FLock: SyncObjs.TCriticalSection;
    FWakeEvent: SyncObjs.TEvent;
    FQueue: TStringList;
    FResults: TGalleryThumbResultArray;
    FGeneration: QWord;
  protected
    procedure Execute; override;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Enqueue(const APath: string);
    procedure ClearQueue;
    function HasPendingWork: Boolean;
    function DrainResults(MaxCount: Integer; out OutRes: TGalleryThumbResultArray): Integer;
  end;

  TGalleryThumbCache = class
  private
    FKeys: TStringList; // Objects[I] = TBitmap (nil sentinel = failed)
    FDimCache: TStringList; // Name=Value ('WxH')
  public
    constructor Create;
    destructor Destroy; override;
    procedure ClearBitmaps;
    procedure ClearAll;
    function HasEntry(const FilePath: string; out Bmp: TBitmap): Boolean;
    procedure PutBitmap(const FilePath: string; Bmp: TBitmap);
    procedure SetDimStr(const FilePath: string; W, H: Integer);
    function GetDimStr(const FilePath: string): string;
    function DecodeResultToBitmap(const Res: TGalleryThumbResult): TBitmap;
  end;

function IsGalleryImageExt(const FilePath: string): Boolean;
procedure CollectGalleryImagesFromDir(const DirPath: string; Target: TStrings;
  MaxItems: Integer; IncludeSubfolders: Boolean = True; Depth: Integer = 0);
procedure CollectGalleryFilesForSource(Src: TWallpaperSource; Config: TWallCycleConfig;
  Target: TStrings; MaxItems: Integer);
function DecodeRgbThumbnail(const FilePath: string; TargetW, TargetH: Integer;
  out OutRGB: TBytes; out OrigW, OrigH: Integer): Boolean;
function RgbBytesToBitmap(const RGB: TBytes; W, H: Integer): TBitmap;
procedure DetectGallerySourceInfo(const FilePath: string; Config: TWallCycleConfig;
  out SourceName, WebUrl, WebBtnLabel: string; out IsWebUrl: Boolean);
function ShortGallerySourceLabel(const SourceName: string): string;
procedure BuildGalleryFilteredList(Config: TWallCycleConfig; Playlist, History: TStrings;
  FilterIdx: Integer; SourceIdx: Integer; const SearchQuery: string; OutItems: TStrings);

implementation

function IsGalleryImageExt(const FilePath: string): Boolean;
var
  Ext: string;
begin
  Ext := LowerCase(ExtractFileExt(FilePath));
  Result := (Ext = '.jpg') or (Ext = '.jpeg') or (Ext = '.png') or
            (Ext = '.bmp') or (Ext = '.webp');
end;

procedure CollectGalleryImagesFromDir(const DirPath: string; Target: TStrings;
  MaxItems: Integer; IncludeSubfolders: Boolean; Depth: Integer);
var
  SR: TSearchRec;
  BaseDir, FullPath: string;
begin
  if (Trim(DirPath) = '') or (Depth > 16) or (not DirectoryExists(DirPath)) or (Target.Count >= MaxItems) then
    Exit;
  BaseDir := IncludeTrailingPathDelimiter(DirPath);
  if FindFirst(BaseDir + '*', faAnyFile, SR) = 0 then
  begin
    try
      repeat
        if (SR.Name = '.') or (SR.Name = '..') then Continue;
        FullPath := BaseDir + SR.Name;
        if (SR.Attr and faDirectory) <> 0 then
        begin
          if IncludeSubfolders and ((SR.Attr and faSymLink) = 0) then
            CollectGalleryImagesFromDir(FullPath, Target, MaxItems, True, Depth + 1);
        end
        else if IsGalleryImageExt(FullPath) then
        begin
          Target.Add(FullPath);
          if Target.Count >= MaxItems then Break;
        end;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  end;
end;

procedure CollectGalleryFilesForSource(Src: TWallpaperSource; Config: TWallCycleConfig;
  Target: TStrings; MaxItems: Integer);
var
  DirPath, CacheBase: string;
begin
  if (Src = nil) or (Config = nil) or (Target = nil) then Exit;
  case Src.Kind of
    skFavorites:
      begin
        DirPath := Config.FavoritesDir;
        if Trim(DirPath) = '' then
          DirPath := Config.GetDefaultFavoritesDir;
        CollectGalleryImagesFromDir(DirPath, Target, MaxItems, True);
      end;
    skLocalFolder:
      CollectGalleryImagesFromDir(Src.Target, Target, MaxItems, Config.IncludeSubfolders);
  else
    begin
      CacheBase := Config.WallHavenCacheDir;
      if Trim(CacheBase) = '' then
        CacheBase := Config.GetDefaultCacheDir;
      DirPath := Src.GetWallHavenSubDir(CacheBase);
      CollectGalleryImagesFromDir(DirPath, Target, MaxItems, True);
    end;
  end;
end;

function DecodeRgbThumbnail(const FilePath: string; TargetW, TargetH: Integer;
  out OutRGB: TBytes; out OrigW, OrigH: Integer): Boolean;
var
  Fmt: TDetectedImageFormat;
  Img: TFPMemoryImage;
  Reader: TFPCustomImageReader;
  JpgReader: TFPReaderJPEG;
  SrcW, SrcH, CropW, CropH, CropX, CropY, DX, DY, SX, SY, OutIdx: Integer;
  SrcAspect, DstAspect: Double;
  Px: TFPColor;
  Decoded: Boolean;
begin
  Result := False;
  SetLength(OutRGB, 0);
  OrigW := 0;
  OrigH := 0;
  if (Trim(FilePath) = '') or (not FileExists(FilePath)) then Exit;

  TryReadImageDimensionsFast(FilePath, OrigW, OrigH);
  Fmt := DetectImageFormat(FilePath);
  Reader := nil;
  case Fmt of
    ifJPEG:
      begin
        JpgReader := TFPReaderJPEG.Create;
        JpgReader.Scale := jsQuarter;
        JpgReader.Performance := jpBestSpeed;
        Reader := JpgReader;
      end;
    ifPNG:
      Reader := TFPReaderPNG.Create;
    ifBMP:
      Reader := TFPReaderBMP.Create;
  else
    Exit;
  end;

  Img := TFPMemoryImage.Create(0, 0);
  try
    try
      Decoded := False;
      try
        Img.LoadFromFile(FilePath, Reader);
        Decoded := (Img.Width > 0) and (Img.Height > 0);
      except
        Decoded := False;
      end;
      if (not Decoded) and (Fmt = ifJPEG) then
      begin
        FreeAndNil(Reader);
        JpgReader := TFPReaderJPEG.Create;
        JpgReader.Scale := jsFullSize;
        JpgReader.Performance := jpBestSpeed;
        Reader := JpgReader;
        Img.SetSize(0, 0);
        Img.LoadFromFile(FilePath, Reader);
      end;
      SrcW := Img.Width;
      SrcH := Img.Height;
      if (SrcW <= 0) or (SrcH <= 0) then Exit;
      if (OrigW <= 0) or (OrigH <= 0) then
      begin
        OrigW := SrcW;
        OrigH := SrcH;
      end;

      SrcAspect := SrcW / SrcH;
      DstAspect := TargetW / TargetH;
      if SrcAspect > DstAspect then
      begin
        CropH := SrcH;
        CropW := Max(1, Min(SrcW, Round(SrcH * DstAspect)));
        CropX := (SrcW - CropW) div 2;
        CropY := 0;
      end
      else
      begin
        CropW := SrcW;
        CropH := Max(1, Min(SrcH, Round(SrcW / DstAspect)));
        CropX := 0;
        CropY := (SrcH - CropH) div 2;
      end;

      SetLength(OutRGB, TargetW * TargetH * 3);
      OutIdx := 0;
      for DY := 0 to TargetH - 1 do
      begin
        SY := CropY + (DY * CropH) div TargetH;
        if SY >= SrcH then SY := SrcH - 1;
        for DX := 0 to TargetW - 1 do
        begin
          SX := CropX + (DX * CropW) div TargetW;
          if SX >= SrcW then SX := SrcW - 1;
          Px := Img.Colors[SX, SY];
          OutRGB[OutIdx] := Px.Red shr 8;
          OutRGB[OutIdx + 1] := Px.Green shr 8;
          OutRGB[OutIdx + 2] := Px.Blue shr 8;
          Inc(OutIdx, 3);
        end;
      end;
      Result := True;
    except
      SetLength(OutRGB, 0);
      Result := False;
    end;
  finally
    Img.Free;
    Reader.Free;
  end;
end;

function RgbBytesToBitmap(const RGB: TBytes; W, H: Integer): TBitmap;
var
  IntfImg: TLazIntfImage;
  X, Y, Idx: Integer;
  C: TFPColor;
begin
  Result := nil;
  if (W <= 0) or (H <= 0) or (Length(RGB) < W * H * 3) then Exit;
  Result := TBitmap.Create;
  Result.PixelFormat := pf24bit;
  Result.SetSize(W, H);
  IntfImg := Result.CreateIntfImage;
  try
    Idx := 0;
    C.Alpha := $FFFF;
    for Y := 0 to H - 1 do
      for X := 0 to W - 1 do
      begin
        C.Red := Word(RGB[Idx]) shl 8;
        C.Green := Word(RGB[Idx + 1]) shl 8;
        C.Blue := Word(RGB[Idx + 2]) shl 8;
        IntfImg.Colors[X, Y] := C;
        Inc(Idx, 3);
      end;
    Result.LoadFromIntfImage(IntfImg);
  finally
    IntfImg.Free;
  end;
end;

procedure DetectGallerySourceInfo(const FilePath: string; Config: TWallCycleConfig;
  out SourceName, WebUrl, WebBtnLabel: string; out IsWebUrl: Boolean);
var
  Token, WhId, FavDir: string;
begin
  SourceName := 'Local Folder';
  WebUrl := ExtractFilePath(FilePath);
  WebBtnLabel := 'Open Local Folder';
  IsWebUrl := False;

  if ExtractWallHavenIdFromPath(FilePath, WhId) then
  begin
    SourceName := 'WallHaven.cc';
    WebUrl := 'https://wallhaven.cc/w/' + WhId;
    WebBtnLabel := 'Open WallHaven.cc Page';
    IsWebUrl := True;
    Exit;
  end;

  if ExtractOnlineTokenFromPath(FilePath, Token) then
  begin
    if Pos('bing:', Token) = 1 then
    begin
      SourceName := 'Bing Photo of the Day';
      WebUrl := 'https://www.bing.com';
      WebBtnLabel := 'Open Bing Website';
      IsWebUrl := True;
      Exit;
    end
    else if Pos('bimg:', Token) = 1 then
    begin
      SourceName := 'Bing Archive (bimg.cc)';
      WebUrl := 'https://bimg.cc';
      WebBtnLabel := 'Open bimg.cc Archive';
      IsWebUrl := True;
      Exit;
    end
    else if Pos('apod:', Token) = 1 then
    begin
      SourceName := 'NASA APOD';
      WebUrl := 'https://apod.nasa.gov/apod/astropix.html';
      WebBtnLabel := 'Open NASA APOD Page';
      IsWebUrl := True;
      Exit;
    end
    else if Pos('natgeo:', Token) = 1 then
    begin
      SourceName := 'National Geographic';
      WebUrl := 'https://www.nationalgeographic.com/photo-of-the-day';
      WebBtnLabel := 'Open Nat Geo Page';
      IsWebUrl := True;
      Exit;
    end
    else if Pos('10wp:', Token) = 1 then
    begin
      SourceName := '10Wallpaper.com';
      WebUrl := 'https://10wallpaper.com';
      WebBtnLabel := 'Open 10Wallpaper.com';
      IsWebUrl := True;
      Exit;
    end;
  end;

  if (Config <> nil) and (Trim(Config.FavoritesDir) <> '') then
  begin
    FavDir := IncludeTrailingPathDelimiter(ExpandFileName(Config.FavoritesDir));
    if Pos(LowerCase(FavDir), LowerCase(ExpandFileName(FilePath))) = 1 then
    begin
      SourceName := 'Favorite';
      WebBtnLabel := 'Open Favorites Folder';
    end;
  end;
end;

function ShortGallerySourceLabel(const SourceName: string): string;
begin
  Result := SourceName;
  if Pos('WallHaven', Result) = 1 then Result := 'WallHaven'
  else if Pos('Bing Archive', Result) = 1 then Result := 'Bimg'
  else if Pos('Bing Photo', Result) = 1 then Result := 'Bing'
  else if Pos('National Geo', Result) = 1 then Result := 'Nat Geo'
  else if Pos('10Wallpaper', Result) = 1 then Result := '10Wp'
  else if Pos('Local', Result) = 1 then Result := 'Local';
end;

procedure BuildGalleryFilteredList(Config: TWallCycleConfig; Playlist, History: TStrings;
  FilterIdx: Integer; SourceIdx: Integer; const SearchQuery: string; OutItems: TStrings);
var
  RawList, TagList: TStringList;
  I: Integer;
  QueryLower, P, SrcName, WebUrl, WebLbl, WhId, Token, SearchHaystack, FavDir: string;
  IsWeb: Boolean;
  TagCache: TWallHavenTagCache;
  MetaCache: TWallpaperMetadataCache;
  MetaEntry: TWallpaperMetaEntry;
begin
  if (OutItems = nil) or (Config = nil) then Exit;
  OutItems.Clear;

  RawList := TStringList.Create;
  TagList := TStringList.Create;
  try
    RawList.CaseSensitive := False;
    RawList.Duplicates := dupIgnore;

    case FilterIdx of
      1: // History (most recent first)
        if History <> nil then
          for I := History.Count - 1 downto 0 do
            if FileExists(History[I]) and (RawList.IndexOf(History[I]) < 0) then
              RawList.Add(History[I]);
      2: // Favorites folder
        begin
          FavDir := Config.FavoritesDir;
          if Trim(FavDir) = '' then FavDir := Config.GetDefaultFavoritesDir;
          CollectGalleryImagesFromDir(FavDir, RawList, 1000, True);
        end;
    else
      if (FilterIdx >= 3) and (SourceIdx >= 0) and (SourceIdx < Config.Sources.Count) then
        CollectGalleryFilesForSource(Config.GetSource(SourceIdx), Config, RawList, 1000)
      else if Playlist <> nil then
      begin
        // 0: All Wallpapers (Playlist)
        for I := 0 to Min(Playlist.Count - 1, 1499) do
          if FileExists(Playlist[I]) then
            RawList.Add(Playlist[I]);
      end;
    end;

    QueryLower := LowerCase(Trim(SearchQuery));
    TagCache := GetWallHavenTagCache;
    MetaCache := GetWallpaperMetaCache;

    for I := 0 to RawList.Count - 1 do
    begin
      P := RawList[I];
      if Config.IsBlacklisted(P) then Continue;
      if QueryLower <> '' then
      begin
        DetectGallerySourceInfo(P, Config, SrcName, WebUrl, WebLbl, IsWeb);
        SearchHaystack := LowerCase(ExtractFileName(P) + ' ' + SrcName);
        if (TagCache <> nil) and ExtractWallHavenIdFromPath(P, WhId) then
        begin
          TagList.Clear;
          if TagCache.TryGetTags(WhId, TagList) then
            SearchHaystack := SearchHaystack + ' ' + LowerCase(TagList.CommaText);
        end
        else if (MetaCache <> nil) and ExtractOnlineTokenFromPath(P, Token) then
        begin
          if MetaCache.TryGetMeta(Token, MetaEntry) then
            SearchHaystack := SearchHaystack + ' ' + LowerCase(MetaEntry.Title + ' ' + MetaEntry.Description);
        end;
        if Pos(QueryLower, SearchHaystack) = 0 then
          Continue;
      end;
      OutItems.Add(P);
    end;
  finally
    TagList.Free;
    RawList.Free;
  end;
end;

{ TGalleryThumbThread }

constructor TGalleryThumbThread.Create;
begin
  FLock := SyncObjs.TCriticalSection.Create;
  FWakeEvent := SyncObjs.TEvent.Create(nil, False, False, '');
  FQueue := TStringList.Create;
  FQueue.CaseSensitive := False;
  SetLength(FResults, 0);
  FGeneration := 1;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TGalleryThumbThread.Destroy;
begin
  Terminate;
  if FWakeEvent <> nil then
    FWakeEvent.SetEvent;
  inherited Destroy;
  FreeAndNil(FQueue);
  FreeAndNil(FWakeEvent);
  FreeAndNil(FLock);
end;

procedure TGalleryThumbThread.Enqueue(const APath: string);
var
  Idx: Integer;
begin
  if Trim(APath) = '' then Exit;
  FLock.Enter;
  try
    Idx := FQueue.IndexOf(APath);
    if Idx >= 0 then
      FQueue.Move(Idx, FQueue.Count - 1)
    else
    begin
      while FQueue.Count >= 96 do
        FQueue.Delete(0);
      FQueue.Add(APath);
    end;
  finally
    FLock.Leave;
  end;
  FWakeEvent.SetEvent;
end;

procedure TGalleryThumbThread.ClearQueue;
begin
  FLock.Enter;
  try
    Inc(FGeneration);
    FQueue.Clear;
    SetLength(FResults, 0);
  finally
    FLock.Leave;
  end;
end;

function TGalleryThumbThread.HasPendingWork: Boolean;
begin
  FLock.Enter;
  try
    Result := (FQueue.Count > 0) or (Length(FResults) > 0);
  finally
    FLock.Leave;
  end;
end;

function TGalleryThumbThread.DrainResults(MaxCount: Integer;
  out OutRes: TGalleryThumbResultArray): Integer;
var
  Avail, Take, Rem, I: Integer;
begin
  Result := 0;
  SetLength(OutRes, 0);
  FLock.Enter;
  try
    Avail := Length(FResults);
    if Avail = 0 then Exit;
    Take := Min(Max(1, MaxCount), Avail);
    SetLength(OutRes, Take);
    for I := 0 to Take - 1 do
      OutRes[I] := FResults[I];
    Rem := Avail - Take;
    for I := 0 to Rem - 1 do
      FResults[I] := FResults[I + Take];
    SetLength(FResults, Rem);
    Result := Take;
  finally
    FLock.Leave;
  end;
end;

procedure TGalleryThumbThread.Execute;
var
  NextPath: string;
  Res: TGalleryThumbResult;
  N: Integer;
  JobGen: QWord;
begin
  while not Terminated do
  begin
    NextPath := '';
    JobGen := 0;
    FLock.Enter;
    try
      if FQueue.Count > 0 then
      begin
        // Pop from end (LIFO) so currently visible scrolled cells load first
        NextPath := FQueue[FQueue.Count - 1];
        FQueue.Delete(FQueue.Count - 1);
        JobGen := FGeneration;
      end;
    finally
      FLock.Leave;
    end;

    if NextPath = '' then
    begin
      FWakeEvent.WaitFor(250);
      Continue;
    end;

    Res.FilePath := NextPath;
    Res.ThumbW := GALLERY_THUMB_W;
    Res.ThumbH := GALLERY_THUMB_H;
    Res.OrigW := 0;
    Res.OrigH := 0;
    SetLength(Res.RGB, 0);
    Res.Failed := not DecodeRgbThumbnail(NextPath, GALLERY_THUMB_W, GALLERY_THUMB_H,
      Res.RGB, Res.OrigW, Res.OrigH);

    if Terminated then Break;

    FLock.Enter;
    try
      if JobGen = FGeneration then
      begin
        N := Length(FResults);
        SetLength(FResults, N + 1);
        FResults[N] := Res;
      end;
    finally
      FLock.Leave;
    end;
  end;
end;

{ TGalleryThumbCache }

constructor TGalleryThumbCache.Create;
begin
  inherited Create;
  FKeys := TStringList.Create;
  FKeys.CaseSensitive := False;
  FDimCache := TStringList.Create;
  FDimCache.CaseSensitive := False;
end;

destructor TGalleryThumbCache.Destroy;
begin
  ClearAll;
  FreeAndNil(FDimCache);
  FreeAndNil(FKeys);
  inherited Destroy;
end;

procedure TGalleryThumbCache.ClearBitmaps;
var
  I: Integer;
begin
  if FKeys = nil then Exit;
  for I := 0 to FKeys.Count - 1 do
    if FKeys.Objects[I] <> nil then
      TBitmap(FKeys.Objects[I]).Free;
  FKeys.Clear;
end;

procedure TGalleryThumbCache.ClearAll;
begin
  ClearBitmaps;
  if FDimCache <> nil then
    FDimCache.Clear;
end;

function TGalleryThumbCache.HasEntry(const FilePath: string; out Bmp: TBitmap): Boolean;
var
  Idx: Integer;
begin
  Bmp := nil;
  Idx := FKeys.IndexOf(FilePath);
  Result := (Idx >= 0);
  if Result then
    Bmp := TBitmap(FKeys.Objects[Idx]);
end;

procedure TGalleryThumbCache.PutBitmap(const FilePath: string; Bmp: TBitmap);
var
  ExistingIdx: Integer;
begin
  ExistingIdx := FKeys.IndexOf(FilePath);
  if ExistingIdx >= 0 then
  begin
    if (FKeys.Objects[ExistingIdx] <> nil) and (FKeys.Objects[ExistingIdx] <> Bmp) then
      TBitmap(FKeys.Objects[ExistingIdx]).Free;
    FKeys.Objects[ExistingIdx] := Bmp;
  end
  else
  begin
    while FKeys.Count >= GALLERY_THUMB_CACHE_MAX do
    begin
      if FKeys.Objects[0] <> nil then
        TBitmap(FKeys.Objects[0]).Free;
      FKeys.Delete(0);
    end;
    FKeys.AddObject(FilePath, Bmp);
  end;
end;

procedure TGalleryThumbCache.SetDimStr(const FilePath: string; W, H: Integer);
begin
  if (W > 0) and (H > 0) and (FDimCache <> nil) then
    FDimCache.Values[FilePath] := Format('%dx%d', [W, H]);
end;

function TGalleryThumbCache.GetDimStr(const FilePath: string): string;
begin
  if FDimCache <> nil then
    Result := FDimCache.Values[FilePath]
  else
    Result := '';
end;

function TGalleryThumbCache.DecodeResultToBitmap(const Res: TGalleryThumbResult): TBitmap;
var
  Pic: TPicture;
begin
  Result := nil;
  if (Res.OrigW > 0) and (Res.OrigH > 0) then
    SetDimStr(Res.FilePath, Res.OrigW, Res.OrigH);

  if (not Res.Failed) and (Length(Res.RGB) > 0) then
    Result := RgbBytesToBitmap(Res.RGB, Res.ThumbW, Res.ThumbH)
  else if SameText(ExtractFileExt(Res.FilePath), '.webp') and FileExists(Res.FilePath) then
  begin
    // Fallback for WebP on platforms where LCL TPicture supports it
    Pic := TPicture.Create;
    try
      try
        Pic.LoadFromFile(Res.FilePath);
        if (Pic.Width > 0) and (Pic.Height > 0) then
        begin
          SetDimStr(Res.FilePath, Pic.Width, Pic.Height);
          Result := TBitmap.Create;
          Result.PixelFormat := pf24bit;
          Result.SetSize(GALLERY_THUMB_W, GALLERY_THUMB_H);
          Result.Canvas.StretchDraw(Rect(0, 0, GALLERY_THUMB_W, GALLERY_THUMB_H), Pic.Graphic);
        end;
      except
        FreeAndNil(Result);
      end;
    finally
      Pic.Free;
    end;
  end;
end;

end.
