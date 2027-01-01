unit uLiveWallpaper;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, SyncObjs, Math, Graphics, IntfGraphics, FPImage,
  uConfig, uShaderEngine, uImageOverlay
  {$IFDEF WINDOWS}, uWinWallpaper{$ENDIF}
  {$IFDEF LINUX}, uWaylandLayer{$ENDIF}
  {$IFDEF DARWIN}, uMacWallpaper{$ENDIF};

type
  TLiveEngineStatus = (lesStopped, lesStarting, lesReady, lesFailed);

function BitmapToShaderTexture(Bmp: TBitmap): TShaderTextureData;
function TransitionToShaderName(T: TWallpaperTransition): string;

procedure StartLiveWallpaperEngine;
procedure StopLiveWallpaperEngine;
function GetLiveEngineStatus(out StatusMsg: string): TLiveEngineStatus;
function WaitForLiveEngineReady(TimeoutMs: Integer): Boolean;
function IsLiveEngineReady: Boolean;
function IsLiveEngineTransitioning: Boolean;
function HasLiveEnginePreviousFrame: Boolean;
function GetLiveEngineOutputCount: Integer;
function GetLiveEngineOutputRects: TRectArray;

procedure LivePresentImmediateMulti(const ATextures: TShaderTextureArray);
procedure LiveTransitionToMulti(const ANextTexs, APrevTexs: TShaderTextureArray;
  const AShaderName: string; ADurationMs: Integer);
procedure LivePresentImmediate(const ATex: TShaderTextureData);
procedure LiveTransitionTo(const ANextTex: TShaderTextureData;
  const APrevTex: TShaderTextureData; const AShaderName: string;
  ADurationMs: Integer);
procedure LiveSetForegroundPreview(AForeground: Boolean);

implementation

type
  TPendingMode = (pmNone, pmImmediate, pmTransition);

  TLiveWallpaperThread = class(TThread)
  protected
    procedure Execute; override;
  end;

var
  GLock: TCriticalSection = nil;
  GInitEvent: TEvent = nil;
  GCmdEvent: TEvent = nil;
  GExitEvent: TEvent = nil;
  GThread: TLiveWallpaperThread = nil;

  GStatus: TLiveEngineStatus = lesStopped;
  GStatusMsg: string = '';

  GPendingMode: TPendingMode = pmNone;
  GPendingTexsA: TShaderTextureArray;
  GPendingTexsB: TShaderTextureArray;
  GPendingShader: string = 'fade';
  GPendingDurationMs: Integer = 1000;
  GRequestSeq: QWord = 0;
  GTransitioning: Boolean = False;
  GHasFrameA: Boolean = False;
  GPendingFgDirty: Boolean = False;
  GPendingFgValue: Boolean = False;
  GLiveOutputRects: TRectArray;
  {$IFDEF DARWIN}
  GMacInitOk: Boolean = False;
  GMacInitW: Integer = 1920;
  GMacInitH: Integer = 1080;
  {$ENDIF}

function BitmapToShaderTexture(Bmp: TBitmap): TShaderTextureData;
var
  IntfImg: TLazIntfImage;
  X, Y, W, H, Idx: Integer;
  Px: TFPColor;
begin
  Result.Width := 0;
  Result.Height := 0;
  SetLength(Result.RGB, 0);
  if (Bmp = nil) or (Bmp.Width <= 0) or (Bmp.Height <= 0) then Exit;

  W := Bmp.Width;
  H := Bmp.Height;
  IntfImg := Bmp.CreateIntfImage;
  if IntfImg = nil then Exit;
  try
    if (IntfImg.Width <> W) or (IntfImg.Height <> H) then Exit;
    SetLength(Result.RGB, W * H * 3);
    Idx := 0;
    for Y := 0 to H - 1 do
      for X := 0 to W - 1 do
      begin
        Px := IntfImg.Colors[X, Y];
        Result.RGB[Idx] := Px.Red shr 8;
        Result.RGB[Idx + 1] := Px.Green shr 8;
        Result.RGB[Idx + 2] := Px.Blue shr 8;
        Inc(Idx, 3);
      end;
    Result.Width := W;
    Result.Height := H;
  finally
    IntfImg.Free;
  end;
end;

function TransitionToShaderName(T: TWallpaperTransition): string;
begin
  case T of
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

function GetDefaultOverrideShaderDir: string;
var
  ExeDir: string;
begin
  ExeDir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + 'shaders';
  if DirectoryExists(ExeDir) then
    Result := ExeDir
  else if DirectoryExists('shaders') then
    Result := 'shaders'
  else
    Result := '';
end;

function PollSurfaceEvents: Boolean;
begin
  {$IFDEF WINDOWS}
  Result := PlatformPollEvents;
  {$ELSE}
  {$IFDEF LINUX}
  Result := PlatformPollEvents;
  {$ELSE}
  {$IFDEF DARWIN}
  Result := PollMacEvents;
  {$ELSE}
  Result := False;
  {$ENDIF}
  {$ENDIF}
  {$ENDIF}
end;

function GetActiveOutputCount: Integer;
begin
  {$IFDEF LINUX}
  Result := Max(1, GetWaylandOutputCount);
  {$ELSE}
  {$IFDEF DARWIN}
  Result := Max(1, GetMacOutputCount);
  {$ELSE}
  Result := 1;
  {$ENDIF}
  {$ENDIF}
end;

procedure SyncPublishedOutputRects(SurfW, SurfH: Integer);
var
  Rects: TRectArray;
  {$IFDEF LINUX}
  Cnt, I, OX, OY, OW, OH: Integer;
  {$ENDIF}
  {$IFDEF DARWIN}
  Cnt, I, OX, OY, OW, OH: Integer;
  {$ENDIF}
begin
  {$IFDEF LINUX}
  Cnt := Max(1, GetWaylandOutputCount);
  SetLength(Rects, Cnt);
  for I := 0 to Cnt - 1 do
  begin
    if GetWaylandOutputRect(I, OX, OY, OW, OH) then
      Rects[I] := Rect(OX, OY, OX + OW, OY + OH)
    else
      Rects[I] := Rect(0, 0, Max(1, SurfW), Max(1, SurfH));
  end;
  {$ELSE}
  {$IFDEF DARWIN}
  Cnt := Max(1, GetMacOutputCount);
  SetLength(Rects, Cnt);
  for I := 0 to Cnt - 1 do
  begin
    if GetMacOutputRect(I, OX, OY, OW, OH) then
      Rects[I] := Rect(OX, OY, OX + OW, OY + OH)
    else
      Rects[I] := Rect(0, 0, Max(1, SurfW), Max(1, SurfH));
  end;
  {$ELSE}
  SetLength(Rects, 1);
  Rects[0] := Rect(0, 0, Max(1, SurfW), Max(1, SurfH));
  {$ENDIF}
  {$ENDIF}

  if GLock = nil then Exit;
  GLock.Enter;
  try
    GLiveOutputRects := Rects;
  finally
    GLock.Leave;
  end;
end;

function CheckSurfaceResize(var SurfW, SurfH: Integer): Boolean;
var
  NewW, NewH: Integer;
  {$IFDEF LINUX}
  I, Cnt, OW, OH: Integer;
  {$ENDIF}
  {$IFDEF DARWIN}
  I, Cnt, OW, OH: Integer;
  {$ENDIF}
begin
  Result := False;
  NewW := SurfW;
  NewH := SurfH;
  {$IFDEF WINDOWS}
  if not GetWindowsSurfaceSize(NewW, NewH) then Exit;
  if ConsumeWindowsRedrawFlag then
    Result := True;
  if (NewW <> SurfW) or (NewH <> SurfH) then
  begin
    SurfW := NewW;
    SurfH := NewH;
    UpdateShaderViewport(SurfW, SurfH);
    SyncPublishedOutputRects(SurfW, SurfH);
    Result := True;
  end;
  {$ENDIF}
  {$IFDEF LINUX}
  Cnt := GetWaylandOutputCount;
  for I := 0 to Cnt - 1 do
    if ConsumeWaylandOutputResized(I, OW, OH) then
      Result := True;
  if GetWaylandSurfaceSize(NewW, NewH) and ((NewW <> SurfW) or (NewH <> SurfH)) then
  begin
    SurfW := NewW;
    SurfH := NewH;
    Result := True;
  end;
  if Result then
    SyncPublishedOutputRects(SurfW, SurfH);
  {$ENDIF}
  {$IFDEF DARWIN}
  Cnt := GetMacOutputCount;
  for I := 0 to Cnt - 1 do
    if ConsumeMacOutputResized(I, OW, OH) then
      Result := True;
  if GetMacSurfaceSize(NewW, NewH) and ((NewW <> SurfW) or (NewH <> SurfH)) then
  begin
    SurfW := NewW;
    SurfH := NewH;
    Result := True;
  end;
  if Result then
    SyncPublishedOutputRects(SurfW, SurfH);
  {$ENDIF}
end;

procedure UploadTexturesForOutputs(const Texs: TShaderTextureArray;
  IsTargetB, OnlyIfMissingA: Boolean);
var
  Cnt, I, SrcIdx: Integer;
begin
  if Length(Texs) = 0 then Exit;
  Cnt := GetActiveOutputCount;
  {$IFDEF WINDOWS}
  if not EnsureWindowsGLCurrent then Exit;
  {$ENDIF}
  {$IFDEF LINUX}
  MakeWaylandOutputCurrent(0);
  {$ENDIF}
  {$IFDEF DARWIN}
  MakeMacOutputCurrent(0);
  {$ENDIF}
  for I := 0 to Cnt - 1 do
  begin
    if I < Length(Texs) then SrcIdx := I else SrcIdx := 0;
    if Length(Texs[SrcIdx].RGB) = 0 then Continue;
    if IsTargetB then
      UploadTextureDataBForOutput(I, Texs[SrcIdx])
    else if (not OnlyIfMissingA) or (not HasTextureAForOutput(I)) then
      UploadTextureDataAForOutput(I, Texs[SrcIdx]);
  end;
end;

procedure RenderAndSwapAllOutputs(IsStatic: Boolean; AProgress, ATimeSec: Single;
  SurfW, SurfH: Integer);
{$IFDEF LINUX}
var
  Cnt, I, OX, OY, OW, OH: Integer;
{$ENDIF}
{$IFDEF DARWIN}
var
  Cnt, I, OX, OY, OW, OH: Integer;
{$ENDIF}
begin
  {$IFDEF LINUX}
  Cnt := GetWaylandOutputCount;
  for I := 0 to Cnt - 1 do
  begin
    if not MakeWaylandOutputCurrent(I) then Continue;
    if GetWaylandOutputRect(I, OX, OY, OW, OH) then
      UpdateShaderViewport(OW, OH)
    else
      UpdateShaderViewport(SurfW, SurfH);
    if IsStatic then
      RenderStaticWallpaperForOutput(I)
    else
      RenderWallpaperFrameForOutput(I, AProgress, ATimeSec);
    SwapWaylandOutputBuffers(I);
  end;
  FlushWaylandDisplay;
  {$ENDIF}
  {$IFDEF DARWIN}
  Cnt := GetMacOutputCount;
  for I := 0 to Cnt - 1 do
  begin
    if not MakeMacOutputCurrent(I) then Continue;
    if GetMacOutputRect(I, OX, OY, OW, OH) then
      UpdateShaderViewport(OW, OH)
    else
      UpdateShaderViewport(SurfW, SurfH);
    if IsStatic then
      RenderStaticWallpaperForOutput(I)
    else
      RenderWallpaperFrameForOutput(I, AProgress, ATimeSec);
    SwapMacOutputBuffers(I);
  end;
  {$ENDIF}
  {$IFDEF WINDOWS}
  if not EnsureWindowsGLCurrent then Exit;
  UpdateShaderViewport(SurfW, SurfH);
  if IsStatic then
    RenderStaticWallpaperForOutput(0)
  else
    RenderWallpaperFrameForOutput(0, AProgress, ATimeSec);
  SwapWindowsGLBuffers;
  {$ENDIF}
end;

procedure SetEngineState(AStatus: TLiveEngineStatus; const AMsg: string);
begin
  if GLock = nil then Exit;
  GLock.Enter;
  try
    GStatus := AStatus;
    GStatusMsg := AMsg;
  finally
    GLock.Leave;
  end;
end;

procedure TLiveWallpaperThread.Execute;
var
  SurfW, SurfH, DurMs: Integer;
  PlatformReady, ShaderReady, DoFgChange, TargetFg, DidResize, SurfaceAlive: Boolean;
  Mode: TPendingMode;
  TexsA, TexsB: TShaderTextureArray;
  ShaderName, ErrMsg: string;
  MySeq, CurrentSeq, TransStart, NowTick, FrameStart, FrameCost: QWord;
  Progress, ElapsedSec: Single;
begin
  SurfW := 1920;
  SurfH := 1080;
  PlatformReady := False;
  ShaderReady := False;
  ErrMsg := 'OpenGL desktop layer unsupported on this platform';

  try
    {$IFDEF WINDOWS}
    PlatformReady := InitWindowsWorkerWSurface(SurfW, SurfH);
    if not PlatformReady then
      ErrMsg := GetWinWallpaperLastError;
    {$ENDIF}
    {$IFDEF LINUX}
    PlatformReady := InitWaylandBackgroundSurface(SurfW, SurfH);
    if not PlatformReady then
      ErrMsg := GetWaylandLastError;
    {$ENDIF}
    {$IFDEF DARWIN}
    if GMacInitOk then
    begin
      SurfW := GMacInitW;
      SurfH := GMacInitH;
      if MakeMacOutputCurrent(0) and LoadMacOpenGLFunctions(ErrMsg) then
        PlatformReady := True
      else if ErrMsg = '' then
        ErrMsg := GetMacWallpaperLastError;
    end
    else
      ErrMsg := GetMacWallpaperLastError;
    {$ENDIF}

    if not PlatformReady then
    begin
      if ErrMsg = '' then ErrMsg := 'Unable to create desktop OpenGL surface';
      SetEngineState(lesFailed, ErrMsg);
      GInitEvent.SetEvent;
      Exit;
    end;
    ErrMsg := '';

    InitShaderEngine(SurfW, SurfH, GetDefaultOverrideShaderDir);
    ShaderReady := True;
    SyncPublishedOutputRects(SurfW, SurfH);

    {$IFDEF WINDOWS}
    SetEngineState(lesReady, Format('Windows OpenGL 3.3 [%s] (%dx%d)', [GetWinWallpaperModeInfo, SurfW, SurfH]));
    {$ELSE}
    {$IFDEF LINUX}
    SetEngineState(lesReady, Format('%s OpenGL 3.3 (%dx%d)', [GetWaylandLayerModeName, SurfW, SurfH]));
    {$ELSE}
    {$IFDEF DARWIN}
    SetEngineState(lesReady, Format('macOS %s (%dx%d)', [GetMacWallpaperModeInfo, SurfW, SurfH]));
    {$ELSE}
    SetEngineState(lesReady, Format('Desktop OpenGL 3.3 (%dx%d)', [SurfW, SurfH]));
    {$ENDIF}
    {$ENDIF}
    {$ENDIF}
    GInitEvent.SetEvent;

    while (not Terminated) and PollSurfaceEvents do
    begin
      Mode := pmNone;
      SetLength(TexsA, 0);
      SetLength(TexsB, 0);
      ShaderName := 'fade';
      DurMs := 1000;
      MySeq := 0;

      GLock.Enter;
      try
        if GPendingFgDirty then
        begin
          DoFgChange := True;
          TargetFg := GPendingFgValue;
          GPendingFgDirty := False;
        end
        else
          DoFgChange := False;
        if GPendingMode <> pmNone then
        begin
          Mode := GPendingMode;
          GPendingMode := pmNone;
          TexsA := GPendingTexsA;
          TexsB := GPendingTexsB;
          SetLength(GPendingTexsA, 0);
          SetLength(GPendingTexsB, 0);
          ShaderName := GPendingShader;
          DurMs := GPendingDurationMs;
          MySeq := GRequestSeq;
        end;
      finally
        GLock.Leave;
      end;

      if DoFgChange then
      begin
        {$IFDEF WINDOWS}
        SetWindowsWallpaperPreviewForeground(TargetFg);
        {$ENDIF}
        {$IFDEF LINUX}
        SetWaylandLayerForeground(TargetFg);
        {$ENDIF}
      end;

      DidResize := CheckSurfaceResize(SurfW, SurfH);

      if Mode = pmImmediate then
      begin
        UploadTexturesForOutputs(TexsB, False, False);
        RenderAndSwapAllOutputs(True, 0.0, 0.0, SurfW, SurfH);
        {$IFDEF WINDOWS}
        if EnsureWindowsGLCurrent then
          ReleaseUnusedTransitionTextures;
        {$ELSE}
        {$IFDEF LINUX}
        MakeWaylandOutputCurrent(0);
        {$ENDIF}
        {$IFDEF DARWIN}
        MakeMacOutputCurrent(0);
        {$ENDIF}
        ReleaseUnusedTransitionTextures;
        {$ENDIF}
        GLock.Enter;
        try
          GHasFrameA := HasTextureA;
          GTransitioning := False;
        finally
          GLock.Leave;
        end;
      end
      else if Mode = pmTransition then
      begin
        if Length(TexsA) > 0 then
          UploadTexturesForOutputs(TexsA, False, False);
        UploadTexturesForOutputs(TexsB, True, False);
        SelectActiveShader(ShaderName);

        GLock.Enter;
        try
          GTransitioning := True;
        finally
          GLock.Leave;
        end;

        // Draw frame 0 first so GPU texture DMA / buffer allocation completes
        // before starting the stopwatch for the configured DurMs duration.
        RenderAndSwapAllOutputs(False, 0.0, 0.0, SurfW, SurfH);

        TransStart := GetTickCount64;
        SurfaceAlive := True;
        while not Terminated do
        begin
          SurfaceAlive := PollSurfaceEvents;
          if not SurfaceAlive then Break;

          FrameStart := GetTickCount64;
          GLock.Enter;
          try
            CurrentSeq := GRequestSeq;
          finally
            GLock.Leave;
          end;
          if CurrentSeq <> MySeq then Break;

          CheckSurfaceResize(SurfW, SurfH);
          NowTick := GetTickCount64;
          ElapsedSec := (NowTick - TransStart) / 1000.0;
          Progress := (NowTick - TransStart) / Max(200, DurMs);
          if Progress >= 1.0 then Break;

          RenderAndSwapAllOutputs(False, Progress, ElapsedSec, SurfW, SurfH);

          FrameCost := GetTickCount64 - FrameStart;
          if FrameCost < 15 then
            Sleep(Integer(15 - FrameCost));
        end;

        GLock.Enter;
        try
          CurrentSeq := GRequestSeq;
        finally
          GLock.Leave;
        end;

        if (not Terminated) and SurfaceAlive and (CurrentSeq = MySeq) then
        begin
          RenderAndSwapAllOutputs(False, 1.0, Max(200, DurMs) / 1000.0, SurfW, SurfH);
          {$IFDEF WINDOWS}
          if EnsureWindowsGLCurrent then
          begin
            PromoteAllTexturesBToA;
            ReleaseUnusedTransitionTextures;
          end;
          {$ELSE}
          {$IFDEF LINUX}
          MakeWaylandOutputCurrent(0);
          {$ENDIF}
          {$IFDEF DARWIN}
          MakeMacOutputCurrent(0);
          {$ENDIF}
          PromoteAllTexturesBToA;
          ReleaseUnusedTransitionTextures;
          {$ENDIF}
        end;

        GLock.Enter;
        try
          GHasFrameA := HasTextureA;
          GTransitioning := False;
        finally
          GLock.Leave;
        end;
      end
      else
      begin
        if (DidResize or CheckSurfaceResize(SurfW, SurfH)) and HasTextureA then
          RenderAndSwapAllOutputs(True, 0.0, 0.0, SurfW, SurfH);
        GCmdEvent.WaitFor(35);
      end;
    end;
  finally
    {$IFDEF LINUX}
    if ErrMsg = '' then
      ErrMsg := GetWaylandLastError;
    {$ENDIF}
    {$IFDEF DARWIN}
    if ErrMsg = '' then
      ErrMsg := GetMacWallpaperLastError;
    {$ENDIF}
    GLock.Enter;
    try
      GPendingMode := pmNone;
      SetLength(GPendingTexsA, 0);
      SetLength(GPendingTexsB, 0);
      GTransitioning := False;
      GHasFrameA := False;
      GPendingFgDirty := False;
      GPendingFgValue := False;
      SetLength(GLiveOutputRects, 0);
      if not Terminated then
      begin
        GStatus := lesFailed;
        if ErrMsg <> '' then
          GStatusMsg := ErrMsg
        else
          GStatusMsg := 'Desktop OpenGL surface closed or disconnected';
      end;
    finally
      GLock.Leave;
    end;
    GInitEvent.SetEvent;

    if ShaderReady then
    begin
      {$IFDEF LINUX}
      MakeWaylandOutputCurrent(0);
      {$ENDIF}
      {$IFDEF DARWIN}
      MakeMacOutputCurrent(0);
      {$ENDIF}
      ShutdownShaderEngine;
    end;
    {$IFDEF WINDOWS}
    if PlatformReady then ShutdownWindowsWorkerW;
    {$ENDIF}
    {$IFDEF LINUX}
    if PlatformReady then ShutdownWaylandLayer;
    {$ENDIF}
    {$IFDEF DARWIN}
    ClearMacCurrentContext;
    {$ENDIF}
    if GExitEvent <> nil then
      GExitEvent.SetEvent;
  end;
end;

procedure StartLiveWallpaperEngine;
begin
  if (GLock = nil) or (GThread <> nil) then Exit;
  GLock.Enter;
  try
    GStatus := lesStarting;
    GStatusMsg := 'Starting OpenGL 3.3 live engine...';
    GPendingMode := pmNone;
    GTransitioning := False;
    GHasFrameA := False;
    SetLength(GLiveOutputRects, 0);
  finally
    GLock.Leave;
  end;
  {$IFDEF DARWIN}
  // AppKit NSWindow/NSOpenGLContext creation must run on the main thread
  GMacInitOk := InitMacDesktopSurface(GMacInitW, GMacInitH);
  {$ENDIF}
  GInitEvent.ResetEvent;
  GCmdEvent.ResetEvent;
  if GExitEvent <> nil then
    GExitEvent.ResetEvent;
  GThread := TLiveWallpaperThread.Create(False);
end;

procedure StopLiveWallpaperEngine;
var
  ExitedCleanly: Boolean;
begin
  if GThread = nil then
  begin
    {$IFDEF DARWIN}
    if GMacInitOk then
    begin
      ShutdownMacDesktopSurface;
      GMacInitOk := False;
    end;
    {$ENDIF}
    SetEngineState(lesStopped, '');
    Exit;
  end;
  GThread.Terminate;
  if GCmdEvent <> nil then
    GCmdEvent.SetEvent;
  ExitedCleanly := (GExitEvent <> nil) and (GExitEvent.WaitFor(1500) = wrSignaled);
  if ExitedCleanly then
  begin
    GThread.WaitFor;
    FreeAndNil(GThread);
  end
  else
  begin
    // Driver/compositor blocked across suspend: detach so app Exit never deadlocks
    GThread.FreeOnTerminate := True;
    GThread := nil;
  end;
  {$IFDEF DARWIN}
  if ExitedCleanly and GMacInitOk then
  begin
    ShutdownMacDesktopSurface;
    GMacInitOk := False;
  end;
  {$ENDIF}
  if GLock = nil then Exit;
  GLock.Enter;
  try
    GStatus := lesStopped;
    GStatusMsg := '';
    GPendingMode := pmNone;
    SetLength(GPendingTexsA, 0);
    SetLength(GPendingTexsB, 0);
    GTransitioning := False;
    GHasFrameA := False;
    SetLength(GLiveOutputRects, 0);
  finally
    GLock.Leave;
  end;
end;

function GetLiveEngineStatus(out StatusMsg: string): TLiveEngineStatus;
begin
  if GLock = nil then
  begin
    StatusMsg := '';
    Exit(lesStopped);
  end;
  GLock.Enter;
  try
    Result := GStatus;
    StatusMsg := GStatusMsg;
  finally
    GLock.Leave;
  end;
end;

function WaitForLiveEngineReady(TimeoutMs: Integer): Boolean;
var
  Msg: string;
  St: TLiveEngineStatus;
begin
  St := GetLiveEngineStatus(Msg);
  if St = lesReady then Exit(True);
  if St in [lesStopped, lesFailed] then Exit(False);
  if GInitEvent <> nil then
    GInitEvent.WaitFor(Max(10, TimeoutMs));
  Result := GetLiveEngineStatus(Msg) = lesReady;
end;

function IsLiveEngineReady: Boolean;
var
  Msg: string;
begin
  Result := GetLiveEngineStatus(Msg) = lesReady;
end;

function IsLiveEngineTransitioning: Boolean;
begin
  if GLock = nil then Exit(False);
  GLock.Enter;
  try
    Result := GTransitioning or (GPendingMode = pmTransition);
  finally
    GLock.Leave;
  end;
end;

function HasLiveEnginePreviousFrame: Boolean;
begin
  if GLock = nil then Exit(False);
  GLock.Enter;
  try
    Result := GHasFrameA;
  finally
    GLock.Leave;
  end;
end;

function GetLiveEngineOutputCount: Integer;
begin
  if GLock = nil then Exit(0);
  GLock.Enter;
  try
    Result := Length(GLiveOutputRects);
  finally
    GLock.Leave;
  end;
end;

function GetLiveEngineOutputRects: TRectArray;
var
  I: Integer;
begin
  SetLength(Result, 0);
  if GLock = nil then Exit;
  GLock.Enter;
  try
    SetLength(Result, Length(GLiveOutputRects));
    for I := 0 to High(GLiveOutputRects) do
      Result[I] := GLiveOutputRects[I];
  finally
    GLock.Leave;
  end;
end;

procedure LivePresentImmediateMulti(const ATextures: TShaderTextureArray);
var
  I: Integer;
  HasAny: Boolean;
begin
  if (GLock = nil) or (Length(ATextures) = 0) then Exit;
  HasAny := False;
  for I := 0 to High(ATextures) do
    if Length(ATextures[I].RGB) > 0 then HasAny := True;
  if not HasAny then Exit;

  GLock.Enter;
  try
    Inc(GRequestSeq);
    GPendingMode := pmImmediate;
    GPendingTexsB := Copy(ATextures, 0, Length(ATextures));
    SetLength(GPendingTexsA, 0);
  finally
    GLock.Leave;
  end;
  if GCmdEvent <> nil then
    GCmdEvent.SetEvent;
end;

procedure LiveTransitionToMulti(const ANextTexs, APrevTexs: TShaderTextureArray;
  const AShaderName: string; ADurationMs: Integer);
var
  I: Integer;
  HasAny: Boolean;
begin
  if (GLock = nil) or (Length(ANextTexs) = 0) then Exit;
  HasAny := False;
  for I := 0 to High(ANextTexs) do
    if Length(ANextTexs[I].RGB) > 0 then HasAny := True;
  if not HasAny then Exit;

  GLock.Enter;
  try
    Inc(GRequestSeq);
    GPendingMode := pmTransition;
    GPendingTexsA := Copy(APrevTexs, 0, Length(APrevTexs));
    GPendingTexsB := Copy(ANextTexs, 0, Length(ANextTexs));
    GPendingShader := AShaderName;
    GPendingDurationMs := Max(200, ADurationMs);
  finally
    GLock.Leave;
  end;
  if GCmdEvent <> nil then
    GCmdEvent.SetEvent;
end;

procedure LivePresentImmediate(const ATex: TShaderTextureData);
var
  Arr: TShaderTextureArray;
begin
  if Length(ATex.RGB) = 0 then Exit;
  SetLength(Arr, 1);
  Arr[0] := ATex;
  LivePresentImmediateMulti(Arr);
end;

procedure LiveTransitionTo(const ANextTex: TShaderTextureData;
  const APrevTex: TShaderTextureData; const AShaderName: string;
  ADurationMs: Integer);
var
  NextArr, PrevArr: TShaderTextureArray;
begin
  if Length(ANextTex.RGB) = 0 then Exit;
  SetLength(NextArr, 1);
  NextArr[0] := ANextTex;
  if Length(APrevTex.RGB) > 0 then
  begin
    SetLength(PrevArr, 1);
    PrevArr[0] := APrevTex;
  end
  else
    SetLength(PrevArr, 0);
  LiveTransitionToMulti(NextArr, PrevArr, AShaderName, ADurationMs);
end;

procedure LiveSetForegroundPreview(AForeground: Boolean);
begin
  {$IFDEF DARWIN}
  // AppKit NSWindow level changes must execute on the main thread
  SetMacDesktopPreviewForeground(AForeground);
  {$ELSE}
  if GLock = nil then Exit;
  GLock.Enter;
  try
    GPendingFgValue := AForeground;
    GPendingFgDirty := True;
  finally
    GLock.Leave;
  end;
  if GCmdEvent <> nil then
    GCmdEvent.SetEvent;
  {$ENDIF}
end;

initialization
  GLock := TCriticalSection.Create;
  GInitEvent := TEvent.Create(nil, True, False, '');
  GCmdEvent := TEvent.Create(nil, False, False, '');
  GExitEvent := TEvent.Create(nil, True, True, '');

finalization
  StopLiveWallpaperEngine;
  if (GExitEvent = nil) or (GExitEvent.WaitFor(0) = wrSignaled) then
  begin
    FreeAndNil(GExitEvent);
    FreeAndNil(GCmdEvent);
    FreeAndNil(GInitEvent);
    FreeAndNil(GLock);
  end;

end.
