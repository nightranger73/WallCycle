unit uSlideshowEngine;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Graphics, ExtCtrls, Forms,
  uConfig, uLuminanceFilter, uImageOverlay, uWallpaperBackend,
  uShaderEngine, uLiveWallpaper;

type
  TLogCallback = procedure(const S: string) of object;
  TSimpleNotifyCallback = procedure of object;

  TWallpaperHistory = class
  private
    FItems: TStringList;
    FPos: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure RecordPath(const FilePath: string);
    procedure RemoveMatching(const FilePath: string; Config: TWallCycleConfig);
    procedure Clear;
    property Items: TStringList read FItems;
    property Position: Integer read FPos write FPos;
  end;

  TSoftTransitionRunner = class
  private
    FConfig: TWallCycleConfig;
    FOnLog: TLogCallback;
    FOnCompleted: TSimpleNotifyCallback;
    FTimer: TTimer;
    FPrevBmp: TBitmap;
    FNextBmp: TBitmap;
    FStyle: TWallpaperTransition;
    FRenderDir: string;
    FStep: Integer;
    FTotalSteps: Integer;
    FToggleSlot: Integer;
    FUseFastBMP: Boolean;
    FBusy: Boolean;
    procedure TimerTick(Sender: TObject);
    procedure DoLog(const S: string);
  public
    constructor Create(AOwner: TComponent; AConfig: TWallCycleConfig;
      AOnLog: TLogCallback; AOnCompleted: TSimpleNotifyCallback);
    destructor Destroy; override;
    procedure Start(var APrevBmp, ANextBmp: TBitmap; AStyle: TWallpaperTransition;
      const ARenderDir: string; ASteps, AStepDelayMs: Integer; AUseFastBMP: Boolean);
    procedure Cancel;
    function IsRunning: Boolean;
  end;

function GetCandidateDimensions(const FilePath: string; LumCache: TLuminanceCache;
  out ImgW, ImgH: Integer): Boolean;
procedure GetDesiredOrientationForRect(Config: TWallCycleConfig; MonW, MonH: Integer;
  out RequireMatch, WantPortrait: Boolean);
function CandidateMatchesOrientation(const FilePath: string; LumCache: TLuminanceCache;
  RequireMatch, WantPortrait: Boolean): Boolean;
function IsCandidateEligible(const Candidate: string; Config: TWallCycleConfig;
  LumCache: TLuminanceCache; out Stats: TLuminanceStats;
  OnLog: TLogCallback = nil): Boolean;
procedure PickDistinctMonitorImages(const PrimaryPath: string; Config: TWallCycleConfig;
  Playlist: TStrings; LumCache: TLuminanceCache; TargetList: TStrings;
  OnLog: TLogCallback = nil);
function BuildLiveOutputTextures(const SourcePaths: array of string;
  Config: TWallCycleConfig; const OutputRects: TRectArray;
  out OutTexs: TShaderTextureArray): Boolean;

implementation

{ TWallpaperHistory }

constructor TWallpaperHistory.Create;
begin
  inherited Create;
  FItems := TStringList.Create;
  FPos := -1;
end;

destructor TWallpaperHistory.Destroy;
begin
  FreeAndNil(FItems);
  inherited Destroy;
end;

procedure TWallpaperHistory.RecordPath(const FilePath: string);
begin
  if FilePath = '' then Exit;
  while (FItems.Count - 1) > FPos do
    FItems.Delete(FItems.Count - 1);

  if (FItems.Count = 0) or (not SameFileName(FItems[FItems.Count - 1], FilePath)) then
    FItems.Add(FilePath);

  while FItems.Count > 200 do
    FItems.Delete(0);

  FPos := FItems.Count - 1;
end;

procedure TWallpaperHistory.RemoveMatching(const FilePath: string; Config: TWallCycleConfig);
var
  I: Integer;
begin
  if FItems = nil then Exit;
  for I := FItems.Count - 1 downto 0 do
  begin
    if SameFileName(FItems[I], FilePath) or
       ((Config <> nil) and Config.IsBlacklisted(FItems[I])) then
    begin
      FItems.Delete(I);
      if I <= FPos then
        Dec(FPos);
    end;
  end;
  if FPos >= FItems.Count then
    FPos := FItems.Count - 1;
end;

procedure TWallpaperHistory.Clear;
begin
  if FItems <> nil then
    FItems.Clear;
  FPos := -1;
end;

{ TSoftTransitionRunner }

constructor TSoftTransitionRunner.Create(AOwner: TComponent; AConfig: TWallCycleConfig;
  AOnLog: TLogCallback; AOnCompleted: TSimpleNotifyCallback);
begin
  inherited Create;
  FConfig := AConfig;
  FOnLog := AOnLog;
  FOnCompleted := AOnCompleted;
  FPrevBmp := nil;
  FNextBmp := nil;
  FStyle := wtNone;
  FRenderDir := '';
  FStep := 0;
  FTotalSteps := 0;
  FToggleSlot := 0;
  FUseFastBMP := False;
  FBusy := False;
  FTimer := TTimer.Create(AOwner);
  FTimer.Enabled := False;
  FTimer.Interval := 40;
  FTimer.OnTimer := @TimerTick;
end;

destructor TSoftTransitionRunner.Destroy;
begin
  Cancel;
  FreeAndNil(FTimer);
  inherited Destroy;
end;

procedure TSoftTransitionRunner.DoLog(const S: string);
begin
  if Assigned(FOnLog) then
    FOnLog(S);
end;

procedure TSoftTransitionRunner.Cancel;
begin
  if Assigned(FTimer) then
    FTimer.Enabled := False;
  FreeAndNil(FPrevBmp);
  FreeAndNil(FNextBmp);
  FStep := 0;
  FTotalSteps := 0;
  FBusy := False;
end;

function TSoftTransitionRunner.IsRunning: Boolean;
begin
  Result := Assigned(FTimer) and FTimer.Enabled and (FNextBmp <> nil);
end;

procedure TSoftTransitionRunner.Start(var APrevBmp, ANextBmp: TBitmap;
  AStyle: TWallpaperTransition; const ARenderDir: string;
  ASteps, AStepDelayMs: Integer; AUseFastBMP: Boolean);
begin
  Cancel;
  if (APrevBmp <> nil) and (APrevBmp = ANextBmp) then
    APrevBmp := nil;
  FPrevBmp := APrevBmp;
  APrevBmp := nil;
  FNextBmp := ANextBmp;
  ANextBmp := nil;
  FStyle := AStyle;
  FRenderDir := ARenderDir;
  FTotalSteps := Max(1, ASteps);
  FStep := 1;
  FUseFastBMP := AUseFastBMP;
  FBusy := False;
  FTimer.Interval := Max(25, AStepDelayMs);

  TimerTick(FTimer);
  if (FNextBmp <> nil) and (not Application.Terminated) then
    FTimer.Enabled := True;
end;

procedure TSoftTransitionRunner.TimerTick(Sender: TObject);
var
  Progress, Eased: Double;
  RenderedPath: string;
  Res: TBackendResult;
  Cb: TSimpleNotifyCallback;
  FireCompleted: Boolean;
begin
  if FBusy then Exit;
  if Application.Terminated or (FConfig = nil) or (FNextBmp = nil) then
  begin
    Cancel;
    Exit;
  end;

  FBusy := True;
  FireCompleted := False;
  Cb := nil;
  try
    if (FPrevBmp <> nil) and (FStep < FTotalSteps) then
    begin
      Progress := FStep / FTotalSteps;
      Eased := Progress * Progress * (3.0 - 2.0 * Progress);
      if RenderTransitionStep(FPrevBmp, FNextBmp,
           FStyle, Eased, FRenderDir,
           FUseFastBMP, FToggleSlot, RenderedPath) then
        ApplySystemWallpaper(RenderedPath, FConfig.LinuxBackend,
          wtNone, 0, FConfig.MultiMonitorMode);
      Inc(FStep);
      Exit;
    end;

    if Assigned(FTimer) then
      FTimer.Enabled := False;

    if RenderWallpaperFromBitmap(FNextBmp, FRenderDir, False, FToggleSlot, RenderedPath) then
    begin
      Res := ApplySystemWallpaper(RenderedPath, FConfig.LinuxBackend,
        wtNone, 0, FConfig.MultiMonitorMode);
      if Res.Success then
      begin
        Cb := FOnCompleted;
        FireCompleted := Assigned(Cb);
      end
      else
        DoLog('Backend error [' + Res.BackendName + ']: ' + Res.Message);
    end;

    Cancel;
  finally
    FBusy := False;
  end;

  if FireCompleted and Assigned(Cb) then
    Cb;
end;

{ Standalone Slideshow / Multi-Monitor Helpers }

function GetCandidateDimensions(const FilePath: string; LumCache: TLuminanceCache;
  out ImgW, ImgH: Integer): Boolean;
var
  Cached: TLuminanceStats;
begin
  ImgW := 0;
  ImgH := 0;
  if (Trim(FilePath) = '') or (not FileExists(FilePath)) then Exit(False);
  if (LumCache <> nil) and LumCache.TryGet(FilePath, Cached) and
     (Cached.Width > 0) and (Cached.Height > 0) then
  begin
    ImgW := Cached.Width;
    ImgH := Cached.Height;
    Exit(True);
  end;
  Result := TryReadImageDimensionsFast(FilePath, ImgW, ImgH);
end;

procedure GetDesiredOrientationForRect(Config: TWallCycleConfig; MonW, MonH: Integer;
  out RequireMatch, WantPortrait: Boolean);
begin
  RequireMatch := False;
  WantPortrait := False;
  if Config = nil then Exit;
  case Config.OrientationPreference of
    opMatchMonitor:
      begin
        RequireMatch := True;
        WantPortrait := (MonH > MonW);
      end;
    opLandscape:
      begin
        RequireMatch := True;
        WantPortrait := False;
      end;
    opPortrait:
      begin
        RequireMatch := True;
        WantPortrait := True;
      end;
  else
    RequireMatch := False;
  end;
end;

function CandidateMatchesOrientation(const FilePath: string; LumCache: TLuminanceCache;
  RequireMatch, WantPortrait: Boolean): Boolean;
var
  ImgW, ImgH: Integer;
begin
  if not RequireMatch then Exit(True);
  if not GetCandidateDimensions(FilePath, LumCache, ImgW, ImgH) then Exit(False);
  Result := ImageMatchesOrientation(ImgW, ImgH, WantPortrait);
end;

function IsCandidateEligible(const Candidate: string; Config: TWallCycleConfig;
  LumCache: TLuminanceCache; out Stats: TLuminanceStats;
  OnLog: TLogCallback): Boolean;
begin
  Result := False;
  Stats.Valid := False;
  if (Config = nil) or (Trim(Candidate) = '') or (not FileExists(Candidate)) then Exit;
  if Config.IsBlacklisted(Candidate) then Exit;

  if Config.DarkFilterEnabled then
  begin
    if not IsImageDarkEnough(Candidate, Config.MaxLuminance,
      Config.IconZoneMaxLuminance, Config.CheckIconZone, Stats, LumCache) then
    begin
      if Assigned(OnLog) then
      begin
        if not Stats.Valid then
          OnLog(Format('Skipped corrupted image (%s): %s',
            [Stats.ErrorReason, ExtractFileName(Candidate)]))
        else
          OnLog(Format('Skipped image too bright (Avg=%.0f%%, Icon=%.0f%%): %s',
            [Stats.AverageLuminance * 100, Stats.IconZoneLuminance * 100, ExtractFileName(Candidate)]));
      end;
      Exit;
    end;
  end
  else
  begin
    if (LumCache = nil) or (not LumCache.TryGet(Candidate, Stats)) then
    begin
      Stats := AnalyzeImageLuminance(Candidate);
      if Stats.Valid and (LumCache <> nil) then
        LumCache.Put(Candidate, Stats);
    end;
    if not Stats.Valid then
    begin
      if Assigned(OnLog) then
        OnLog(Format('Skipped corrupted image (%s): %s',
          [Stats.ErrorReason, ExtractFileName(Candidate)]));
      Exit;
    end;
  end;
  Result := True;
end;

procedure PickDistinctMonitorImages(const PrimaryPath: string; Config: TWallCycleConfig;
  Playlist: TStrings; LumCache: TLuminanceCache; TargetList: TStrings;
  OnLog: TLogCallback);
var
  Mons: TDisplayMonitorArray;
  MonCount, MonIdx, StartIdx, I, TryIdx, Pass: Integer;
  Cand, Picked: string;
  Stats: TLuminanceStats;
  RequireOrient, WantPortrait, PassRequire: Boolean;
begin
  if TargetList = nil then Exit;
  TargetList.Clear;
  if PrimaryPath = '' then Exit;
  TargetList.Add(PrimaryPath);

  if (Config = nil) or (Playlist = nil) then Exit;

  GetDisplayMonitors(Mons);
  MonCount := Max(1, Length(Mons));

  if (Config.MultiMonitorMode <> mmIndependent) or (MonCount <= 1) then
    Exit;

  StartIdx := Playlist.IndexOf(PrimaryPath);
  if StartIdx < 0 then StartIdx := 0;

  for MonIdx := 1 to MonCount - 1 do
  begin
    if Playlist.Count = 0 then
    begin
      TargetList.Add(PrimaryPath);
      Continue;
    end;

    GetDesiredOrientationForRect(Config, Mons[MonIdx].Width, Mons[MonIdx].Height,
      RequireOrient, WantPortrait);
    Picked := '';

    // Pass 0: prefer unused eligible image matching this monitor's orientation;
    // Pass 1: fallback to any unused eligible image (rendered with Blur Fill on orientation mismatch).
    for Pass := 0 to 1 do
    begin
      if (Pass = 0) and (not RequireOrient) then Continue;
      PassRequire := (Pass = 0);

      if Config.ShuffleOrder then
        StartIdx := Random(Playlist.Count)
      else
        StartIdx := (StartIdx + 1) mod Playlist.Count;

      for I := 0 to Playlist.Count - 1 do
      begin
        TryIdx := (StartIdx + I) mod Playlist.Count;
        Cand := Playlist[TryIdx];
        if TargetList.IndexOf(Cand) >= 0 then Continue;
        if PassRequire and (not CandidateMatchesOrientation(Cand, LumCache, True, WantPortrait)) then Continue;
        if IsCandidateEligible(Cand, Config, LumCache, Stats, OnLog) then
        begin
          Picked := Cand;
          Break;
        end;
      end;
      if Picked <> '' then Break;
    end;

    if Picked <> '' then
      TargetList.Add(Picked)
    else
      TargetList.Add(PrimaryPath);
  end;
end;

function BuildLiveOutputTextures(const SourcePaths: array of string;
  Config: TWallCycleConfig; const OutputRects: TRectArray;
  out OutTexs: TShaderTextureArray): Boolean;
var
  Bmps: TList;
  Bmp: TBitmap;
  I: Integer;
begin
  Result := False;
  SetLength(OutTexs, 0);
  if (Config = nil) or (Length(OutputRects) = 0) then Exit;

  {$IFDEF WINDOWS}
  if Length(OutputRects) = 1 then
  begin
    Bmp := CreateMultiMonitorCompositeBitmap(SourcePaths, Config.MultiMonitorMode, Config);
    if Bmp = nil then Exit;
    try
      SetLength(OutTexs, 1);
      OutTexs[0] := BitmapToShaderTexture(Bmp);
      Result := Length(OutTexs[0].RGB) > 0;
    finally
      Bmp.Free;
    end;
    Exit;
  end;
  {$ENDIF}

  Bmps := nil;
  try
    if not CreatePerOutputWallpaperBitmaps(SourcePaths, Config.MultiMonitorMode, Config, OutputRects, Bmps) then
      Exit;
    if (Bmps = nil) or (Bmps.Count = 0) then Exit;
    SetLength(OutTexs, Bmps.Count);
    for I := 0 to Bmps.Count - 1 do
    begin
      Bmp := TBitmap(Bmps[I]);
      if Bmp <> nil then
      begin
        OutTexs[I] := BitmapToShaderTexture(Bmp);
        if Length(OutTexs[I].RGB) > 0 then
          Result := True;
      end;
    end;
  finally
    if Bmps <> nil then
    begin
      for I := 0 to Bmps.Count - 1 do
        if Bmps[I] <> nil then
          TBitmap(Bmps[I]).Free;
      Bmps.Free;
    end;
  end;
end;

end.
