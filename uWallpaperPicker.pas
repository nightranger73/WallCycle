unit uWallpaperPicker;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, SyncObjs, Forms, Controls, Graphics, IntfGraphics, ExtCtrls,
  LCLType, LCLIntf,
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  uConfig, uLuminanceFilter, uImageOverlay, uGalleryThumbEngine, uSlideshowEngine;

const
  PICKER_THUMB_W = 384;
  PICKER_THUMB_H = 216;
  PICKER_CACHE_MAX = 64;

type
  TWallpaperPickerSelectEvent = procedure(const SelectedPath: string) of object;

  TPickerThumbResult = record
    FilePath: string;
    RGB: TBytes;
    ThumbW: Integer;
    ThumbH: Integer;
    OrigW: Integer;
    OrigH: Integer;
    Failed: Boolean;
  end;
  TPickerThumbResultArray = array of TPickerThumbResult;

  TPickerThumbThread = class(TThread)
  private
    FLock: SyncObjs.TCriticalSection;
    FWakeEvent: SyncObjs.TEvent;
    FQueue: TStringList;
    FResults: TPickerThumbResultArray;
    FGeneration: QWord;
  protected
    procedure Execute; override;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Enqueue(const APath: string);
    procedure ClearQueue;
    function DrainResults(MaxCount: Integer; out OutRes: TPickerThumbResultArray): Integer;
  end;

  TPickerCardHit = record
    PlaylistIdx: Integer;
    RelSlot: Integer;
    Bounds: TRect;
  end;

  TWallpaperPickerController = class
  private
    FOwnerForm: TForm;
    FConfig: TWallCycleConfig;
    FLumCache: TLuminanceCache;
    FOnSelect: TWallpaperPickerSelectEvent;
    FOnLog: TLogCallback;

    FActive: Boolean;
    FOverlayForm: TForm;
    FPaintBox: TPaintBox;
    FBackBmp: TBitmap;
    FAnimTimer: TTimer;

    FItems: TStringList;
    FSelectedIdx: Integer;
    FScrollOffset: Double; // Smooth ring offset in slots (eases toward 0.0)
    FHoveredHitIdx: Integer; // Index into FCardHits, or -1
    FHoveredArrow: Integer;  // -1 = left arrow, 1 = right arrow, 0 = none
    FCardHits: array of TPickerCardHit;
    FLeftArrowRect: TRect;
    FRightArrowRect: TRect;
    FStripBandRect: TRect;

    FThumbThread: TPickerThumbThread;
    FThumbKeys: TStringList; // Objects[I] = TBitmap (nil sentinel = failed)
    FDimCache: TStringList;  // Name=Value ('WxH')

    procedure DoLog(const S: string);
    function WrapIndex(Idx: Integer): Integer;
    procedure ClearThumbCache;
    function GetCachedThumb(const FilePath: string; out Found: Boolean): TBitmap;
    procedure PutCachedThumb(const FilePath: string; Bmp: TBitmap);
    procedure RequestVisibleThumbnails;
    procedure DrainThumbnails;
    procedure StepRing(Delta: Integer);
    procedure CommitSelection(Idx: Integer);
    procedure AnimTimerTick(Sender: TObject);
    procedure RenderScene;
    procedure OverlayPaint(Sender: TObject);
    procedure OverlayResize(Sender: TObject);
    procedure OverlayKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure OverlayMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure OverlayMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure OverlayMouseWheel(Sender: TObject; Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint; var Handled: Boolean);
    procedure OverlayClose(Sender: TObject; var CloseAction: TCloseAction);
  public
    constructor Create(AOwnerForm: TForm; AConfig: TWallCycleConfig;
      ALumCache: TLuminanceCache; AOnSelect: TWallpaperPickerSelectEvent;
      AOnLog: TLogCallback);
    destructor Destroy; override;
    procedure OpenPicker(Playlist: TStrings; const CurrentSource: string);
    procedure TogglePicker(Playlist: TStrings; const CurrentSource: string);
    procedure ClosePicker;
    property Active: Boolean read FActive;
  end;

implementation

function BlendColor(C1, C2: TColor; T: Double): TColor;
var
  R1, G1, B1, R2, G2, B2: Byte;
  R, G, B: Integer;
begin
  T := EnsureRange(T, 0.0, 1.0);
  RedGreenBlue(ColorToRGB(C1), R1, G1, B1);
  RedGreenBlue(ColorToRGB(C2), R2, G2, B2);
  R := Round(R1 + (R2 - R1) * T);
  G := Round(G1 + (G2 - G1) * T);
  B := Round(B1 + (B2 - B1) * T);
  Result := RGBToColor(Byte(EnsureRange(R, 0, 255)),
    Byte(EnsureRange(G, 0, 255)), Byte(EnsureRange(B, 0, 255)));
end;

function ScaleBitmapBrightness(Src: TBitmap; Factor: Double; TargetW, TargetH: Integer): TBitmap;
var
  W, H, X, Y, RowBytes, Mul: Integer;
  Scaled: TBitmap;
  IntfImg: TLazIntfImage;
  P: PByte;
begin
  Result := nil;
  if (Src = nil) or (TargetW <= 0) or (TargetH <= 0) then Exit;
  W := TargetW;
  H := TargetH;
  Scaled := TBitmap.Create;
  try
    Scaled.PixelFormat := pf24bit;
    Scaled.SetSize(W, H);
    Scaled.Canvas.StretchDraw(Rect(0, 0, W, H), Src);
    if Factor >= 0.99 then
    begin
      Result := Scaled;
      Scaled := nil;
      Exit;
    end;
    Mul := EnsureRange(Round(Factor * 256.0), 0, 256);
    IntfImg := Scaled.CreateIntfImage;
    try
      if (IntfImg <> nil) and (IntfImg.DataDescription.BitsPerPixel >= 24) then
      begin
        RowBytes := W * (IntfImg.DataDescription.BitsPerPixel div 8);
        for Y := 0 to H - 1 do
        begin
          P := PByte(IntfImg.GetDataLineStart(Y));
          if P = nil then Break;
          for X := 0 to RowBytes - 1 do
          begin
            P^ := Byte((Integer(P^) * Mul) shr 8);
            Inc(P);
          end;
        end;
        Result := TBitmap.Create;
        Result.PixelFormat := pf24bit;
        Result.SetSize(W, H);
        Result.LoadFromIntfImage(IntfImg);
      end
      else
      begin
        Result := Scaled;
        Scaled := nil;
      end;
    finally
      IntfImg.Free;
    end;
  finally
    Scaled.Free;
  end;
end;

{ TPickerThumbThread }

constructor TPickerThumbThread.Create;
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

destructor TPickerThumbThread.Destroy;
begin
  Terminate;
  if FWakeEvent <> nil then
    FWakeEvent.SetEvent;
  inherited Destroy;
  FreeAndNil(FQueue);
  FreeAndNil(FWakeEvent);
  FreeAndNil(FLock);
end;

procedure TPickerThumbThread.Enqueue(const APath: string);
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
      while FQueue.Count >= 48 do
        FQueue.Delete(0);
      FQueue.Add(APath);
    end;
  finally
    FLock.Leave;
  end;
  FWakeEvent.SetEvent;
end;

procedure TPickerThumbThread.ClearQueue;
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

function TPickerThumbThread.DrainResults(MaxCount: Integer;
  out OutRes: TPickerThumbResultArray): Integer;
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

procedure TPickerThumbThread.Execute;
var
  NextPath: string;
  Res: TPickerThumbResult;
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
        NextPath := FQueue[FQueue.Count - 1];
        FQueue.Delete(FQueue.Count - 1);
        JobGen := FGeneration;
      end;
    finally
      FLock.Leave;
    end;

    if NextPath = '' then
    begin
      FWakeEvent.WaitFor(200);
      Continue;
    end;

    Res.FilePath := NextPath;
    Res.ThumbW := PICKER_THUMB_W;
    Res.ThumbH := PICKER_THUMB_H;
    Res.OrigW := 0;
    Res.OrigH := 0;
    SetLength(Res.RGB, 0);
    Res.Failed := not DecodeRgbThumbnail(NextPath, PICKER_THUMB_W, PICKER_THUMB_H,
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

{ TWallpaperPickerController }

constructor TWallpaperPickerController.Create(AOwnerForm: TForm;
  AConfig: TWallCycleConfig; ALumCache: TLuminanceCache;
  AOnSelect: TWallpaperPickerSelectEvent; AOnLog: TLogCallback);
begin
  inherited Create;
  FOwnerForm := AOwnerForm;
  FConfig := AConfig;
  FLumCache := ALumCache;
  FOnSelect := AOnSelect;
  FOnLog := AOnLog;

  FActive := False;
  FOverlayForm := nil;
  FPaintBox := nil;
  FBackBmp := nil;
  FItems := TStringList.Create;
  FItems.CaseSensitive := False;
  FSelectedIdx := 0;
  FScrollOffset := 0.0;
  FHoveredHitIdx := -1;
  FHoveredArrow := 0;
  SetLength(FCardHits, 0);

  FThumbThread := nil;
  FThumbKeys := TStringList.Create;
  FThumbKeys.CaseSensitive := False;
  FDimCache := TStringList.Create;
  FDimCache.CaseSensitive := False;

  FAnimTimer := TTimer.Create(AOwnerForm);
  FAnimTimer.Enabled := False;
  FAnimTimer.Interval := 16; // ~60 FPS smooth ring glide
  FAnimTimer.OnTimer := @AnimTimerTick;
end;

destructor TWallpaperPickerController.Destroy;
begin
  ClosePicker;
  FreeAndNil(FAnimTimer);
  ClearThumbCache;
  FreeAndNil(FDimCache);
  FreeAndNil(FThumbKeys);
  FreeAndNil(FItems);
  inherited Destroy;
end;

procedure TWallpaperPickerController.DoLog(const S: string);
begin
  if Assigned(FOnLog) then
    FOnLog(S);
end;

function TWallpaperPickerController.WrapIndex(Idx: Integer): Integer;
var
  N: Integer;
begin
  N := FItems.Count;
  if N <= 0 then Exit(-1);
  Result := ((Idx mod N) + N) mod N;
end;

procedure TWallpaperPickerController.ClearThumbCache;
var
  I: Integer;
begin
  if FThumbKeys <> nil then
  begin
    for I := 0 to FThumbKeys.Count - 1 do
      if FThumbKeys.Objects[I] <> nil then
        TBitmap(FThumbKeys.Objects[I]).Free;
    FThumbKeys.Clear;
  end;
  if FDimCache <> nil then
    FDimCache.Clear;
end;

function TWallpaperPickerController.GetCachedThumb(const FilePath: string;
  out Found: Boolean): TBitmap;
var
  Idx: Integer;
begin
  Result := nil;
  Idx := FThumbKeys.IndexOf(FilePath);
  Found := (Idx >= 0);
  if Found then
    Result := TBitmap(FThumbKeys.Objects[Idx]);
end;

procedure TWallpaperPickerController.PutCachedThumb(const FilePath: string; Bmp: TBitmap);
var
  Idx: Integer;
begin
  Idx := FThumbKeys.IndexOf(FilePath);
  if Idx >= 0 then
  begin
    if (FThumbKeys.Objects[Idx] <> nil) and (FThumbKeys.Objects[Idx] <> Bmp) then
      TBitmap(FThumbKeys.Objects[Idx]).Free;
    FThumbKeys.Objects[Idx] := Bmp;
  end
  else
  begin
    while FThumbKeys.Count >= PICKER_CACHE_MAX do
    begin
      if FThumbKeys.Objects[0] <> nil then
        TBitmap(FThumbKeys.Objects[0]).Free;
      FThumbKeys.Delete(0);
    end;
    FThumbKeys.AddObject(FilePath, Bmp);
  end;
end;

procedure TWallpaperPickerController.RequestVisibleThumbnails;
const
  // Enqueue furthest first so LIFO worker decodes center (0) first, then +/-1, +/-2, +/-3, +/-4
  ORDER_OFFSETS: array[0..8] of Integer = (-4, 4, -3, 3, -2, 2, -1, 1, 0);
var
  I, Idx: Integer;
  P: string;
  Found: Boolean;
begin
  if (FThumbThread = nil) or (FItems.Count = 0) then Exit;
  for I := Low(ORDER_OFFSETS) to High(ORDER_OFFSETS) do
  begin
    Idx := WrapIndex(FSelectedIdx + ORDER_OFFSETS[I]);
    if (Idx < 0) or (Idx >= FItems.Count) then Continue;
    P := FItems[Idx];
    GetCachedThumb(P, Found);
    if not Found then
      FThumbThread.Enqueue(P);
  end;
end;

procedure TWallpaperPickerController.DrainThumbnails;
var
  Batch: TPickerThumbResultArray;
  I, Got: Integer;
  Bmp: TBitmap;
  Pic: TPicture;
begin
  if FThumbThread = nil then Exit;
  Got := FThumbThread.DrainResults(6, Batch);
  if Got <= 0 then Exit;

  for I := 0 to Got - 1 do
  begin
    if (Batch[I].OrigW > 0) and (Batch[I].OrigH > 0) then
      FDimCache.Values[Batch[I].FilePath] := Format('%dx%d', [Batch[I].OrigW, Batch[I].OrigH]);

    Bmp := nil;
    if (not Batch[I].Failed) and (Length(Batch[I].RGB) > 0) then
      Bmp := RgbBytesToBitmap(Batch[I].RGB, Batch[I].ThumbW, Batch[I].ThumbH)
    else if SameText(ExtractFileExt(Batch[I].FilePath), '.webp') and FileExists(Batch[I].FilePath) then
    begin
      Pic := TPicture.Create;
      try
        try
          Pic.LoadFromFile(Batch[I].FilePath);
          if (Pic.Width > 0) and (Pic.Height > 0) then
          begin
            FDimCache.Values[Batch[I].FilePath] := Format('%dx%d', [Pic.Width, Pic.Height]);
            Bmp := TBitmap.Create;
            Bmp.PixelFormat := pf24bit;
            Bmp.SetSize(PICKER_THUMB_W, PICKER_THUMB_H);
            Bmp.Canvas.StretchDraw(Rect(0, 0, PICKER_THUMB_W, PICKER_THUMB_H), Pic.Graphic);
          end;
        except
          FreeAndNil(Bmp);
        end;
      finally
        Pic.Free;
      end;
    end;
    PutCachedThumb(Batch[I].FilePath, Bmp);
  end;

  RenderScene;
  if FPaintBox <> nil then
    FPaintBox.Invalidate;
end;

procedure TWallpaperPickerController.StepRing(Delta: Integer);
begin
  if (not FActive) or (FItems.Count <= 1) or (Delta = 0) then Exit;
  FSelectedIdx := WrapIndex(FSelectedIdx + Delta);
  FScrollOffset := FScrollOffset + Delta;
  if FScrollOffset > 3.5 then FScrollOffset := 3.5;
  if FScrollOffset < -3.5 then FScrollOffset := -3.5;
  RequestVisibleThumbnails;
  RenderScene;
  if FPaintBox <> nil then
    FPaintBox.Invalidate;
end;

procedure TWallpaperPickerController.CommitSelection(Idx: Integer);
var
  Chosen: string;
  Cb: TWallpaperPickerSelectEvent;
begin
  if (not FActive) or (FItems.Count = 0) then
  begin
    ClosePicker;
    Exit;
  end;
  Idx := WrapIndex(Idx);
  if (Idx < 0) or (Idx >= FItems.Count) then
  begin
    ClosePicker;
    Exit;
  end;
  Chosen := FItems[Idx];
  Cb := FOnSelect;
  ClosePicker;
  if (Chosen <> '') and Assigned(Cb) then
    Cb(Chosen);
end;

procedure TWallpaperPickerController.AnimTimerTick(Sender: TObject);
var
  NeedRedraw: Boolean;
begin
  if (not FActive) or Application.Terminated then
  begin
    ClosePicker;
    Exit;
  end;

  DrainThumbnails;

  NeedRedraw := False;
  if Abs(FScrollOffset) > 0.004 then
  begin
    FScrollOffset := FScrollOffset * 0.72;
    if Abs(FScrollOffset) <= 0.004 then
      FScrollOffset := 0.0;
    NeedRedraw := True;
  end;

  if NeedRedraw then
  begin
    RenderScene;
    if FPaintBox <> nil then
      FPaintBox.Invalidate;
  end;
end;

procedure TWallpaperPickerController.RenderScene;
const
  // Paint outer slots first, center slot (0) last so center card always sits on top
  DRAW_ORDER: array[0..6] of Integer = (-3, 3, -2, 2, -1, 1, 0);
var
  W, H, MidX, MidY, I, SlotIdx, PlIdx, CardW, CardH, CardX, CardY: Integer;
  RailH, StripTop, StripBot, SprocketStep, SprocketW, SprocketH, SprocketX, SprocketShift: Integer;
  BaseW, BaseH, PosX, ScaleF, BrightF, DistAbs, EffSlot, GapBase: Double;
  CardR, InnerR, PillR: TRect;
  C: TCanvas;
  Thumb, Shaded: TBitmap;
  Found, IsHovered, IsCenter: Boolean;
  ActiveIdx: Integer;
  ActivePath, TitleStr, MetaStr, HintStr, SrcName, WebUrl, WebLbl, DimStr, CounterStr: string;
  IsWeb: Boolean;
  TitleW, MetaW, HintW, BadgeW, PillW: Integer;
  ArrowW, ArrowH: Integer;
  TriPts: array[0..2] of TPoint;
begin
  if (FOverlayForm = nil) or (FBackBmp = nil) then Exit;
  if (FPaintBox <> nil) and (FPaintBox.ClientWidth >= 320) and (FPaintBox.ClientHeight >= 240) and
     ((FBackBmp.Width <> FPaintBox.ClientWidth) or (FBackBmp.Height <> FPaintBox.ClientHeight)) then
    FBackBmp.SetSize(FPaintBox.ClientWidth, FPaintBox.ClientHeight);
  W := FBackBmp.Width;
  H := FBackBmp.Height;
  if (W <= 0) or (H <= 0) then Exit;

  C := FBackBmp.Canvas;
  MidX := W div 2;
  MidY := H div 2 - Round(H * 0.02);

  // 1) Deep cinematic dark backdrop with subtle vertical gradient
  C.Brush.Style := bsSolid;
  C.Brush.Color := RGBToColor(9, 12, 20);
  C.FillRect(0, 0, W, H);

  // Subtle ambient glow band behind the center of the filmstrip
  BaseW := EnsureRange(W * 0.255, 290.0, 500.0);
  BaseH := BaseW * 9.0 / 16.0;

  RailH := Max(26, Round(BaseH * 0.14));
  StripTop := MidY - Round(BaseH * 0.58) - RailH;
  StripBot := MidY + Round(BaseH * 0.58) + RailH;
  FStripBandRect := Rect(0, StripTop, W, StripBot);

  // Filmstrip outer dark celluloid band
  C.Brush.Color := RGBToColor(15, 19, 30);
  C.FillRect(0, StripTop, W, StripBot);

  // Top & bottom 35mm sprocket rails
  C.Brush.Color := RGBToColor(11, 14, 22);
  C.FillRect(0, StripTop, W, StripTop + RailH);
  C.FillRect(0, StripBot - RailH, W, StripBot);

  // Subtle cyan/slate hairlines framing the filmstrip ribbon
  C.Pen.Style := psSolid;
  C.Pen.Width := 1;
  C.Pen.Color := RGBToColor(46, 62, 92);
  C.MoveTo(0, StripTop); C.LineTo(W, StripTop);
  C.MoveTo(0, StripTop + RailH); C.LineTo(W, StripTop + RailH);
  C.MoveTo(0, StripBot - RailH); C.LineTo(W, StripBot - RailH);
  C.MoveTo(0, StripBot); C.LineTo(W, StripBot);

  // Animated 35mm filmstrip sprocket holes synchronized with FScrollOffset
  SprocketStep := Max(42, Round(BaseW * 0.12));
  SprocketW := Max(18, Round(SprocketStep * 0.46));
  SprocketH := Max(10, RailH - 12);
  SprocketShift := Round(FScrollOffset * BaseW * 0.72) mod SprocketStep;
  if SprocketShift < 0 then
    Inc(SprocketShift, SprocketStep);

  C.Brush.Color := RGBToColor(28, 36, 54);
  C.Pen.Color := RGBToColor(44, 56, 82);
  SprocketX := -SprocketStep + SprocketShift;
  while SprocketX < W + SprocketStep do
  begin
    C.RoundRect(SprocketX, StripTop + (RailH - SprocketH) div 2,
      SprocketX + SprocketW, StripTop + (RailH + SprocketH) div 2, 5, 5);
    C.RoundRect(SprocketX, StripBot - RailH + (RailH - SprocketH) div 2,
      SprocketX + SprocketW, StripBot - RailH + (RailH + SprocketH) div 2, 5, 5);
    Inc(SprocketX, SprocketStep);
  end;

  // 2) Top header bar (WallCycle Wallpaper Picker + Ring Counter)
  C.Brush.Style := bsClear;
  C.Font.Name := 'default';
  C.Font.Size := 15;
  C.Font.Style := [fsBold];
  C.Font.Color := RGBToColor(232, 240, 252);
  TitleStr := 'WallCycle — Wallpaper Picker';
  TitleW := C.TextWidth(TitleStr);
  C.TextOut(MidX - TitleW div 2, Max(22, StripTop - 86), TitleStr);

  if FItems.Count > 0 then
  begin
    CounterStr := Format('Ring %d / %d', [FSelectedIdx + 1, FItems.Count]);
    C.Font.Size := 10;
    C.Font.Style := [fsBold];
    BadgeW := C.TextWidth(CounterStr) + 24;
    PillR := Rect(MidX - BadgeW div 2, Max(52, StripTop - 52),
      MidX + BadgeW div 2, Max(52, StripTop - 52) + 26);
    C.Brush.Style := bsSolid;
    C.Brush.Color := RGBToColor(22, 34, 54);
    C.Pen.Color := RGBToColor(68, 162, 238);
    C.RoundRect(PillR.Left, PillR.Top, PillR.Right, PillR.Bottom, 13, 13);
    C.Brush.Style := bsClear;
    C.Font.Color := RGBToColor(168, 222, 255);
    C.TextOut(PillR.Left + 12, PillR.Top + 4, CounterStr);
  end;

  // 3) Draw Circular Filmstrip Cards
  SetLength(FCardHits, 0);
  if FItems.Count = 0 then
  begin
    C.Brush.Style := bsClear;
    C.Font.Size := 14;
    C.Font.Style := [];
    C.Font.Color := RGBToColor(170, 182, 204);
    MetaStr := 'No wallpapers in playlist yet. Add a folder or online feed in Preferences.';
    MetaW := C.TextWidth(MetaStr);
    C.TextOut(MidX - MetaW div 2, MidY - 12, MetaStr);
  end
  else
  begin
    GapBase := BaseW * 0.84;
    for I := Low(DRAW_ORDER) to High(DRAW_ORDER) do
    begin
      SlotIdx := DRAW_ORDER[I];
      // Avoid showing duplicate items if playlist is tiny (< 7 items)
      if (FItems.Count = 1) and (SlotIdx <> 0) then Continue;
      if (FItems.Count <= 3) and (Abs(SlotIdx) > 1) then Continue;
      if (FItems.Count <= 5) and (Abs(SlotIdx) > 2) then Continue;

      PlIdx := WrapIndex(FSelectedIdx + SlotIdx);
      if PlIdx < 0 then Continue;

      EffSlot := SlotIdx + FScrollOffset;
      DistAbs := Abs(EffSlot);

      // Smooth perspective scale & brightness falloff along the ring arc
      ScaleF := 1.0 / (1.0 + 0.24 * DistAbs);
      if DistAbs < 0.05 then ScaleF := 1.04;
      BrightF := EnsureRange(1.0 - 0.24 * DistAbs, 0.28, 1.0);

      CardW := Max(120, Round(BaseW * ScaleF));
      CardH := Max(68, Round(BaseH * ScaleF));

      // Non-linear curved horizontal spacing (closer together at the ring edges)
      if EffSlot >= 0 then
        PosX := MidX + GapBase * Power(EffSlot, 0.88)
      else
        PosX := MidX - GapBase * Power(-EffSlot, 0.88);

      CardX := Round(PosX) - CardW div 2;
      CardY := MidY - CardH div 2 + Round(DistAbs * DistAbs * 5.0);
      CardR := Rect(CardX, CardY, CardX + CardW, CardY + CardH);

      if (CardR.Right < -40) or (CardR.Left > W + 40) then Continue;

      // Record hit rect in draw order (later entries = closer to front = higher hit priority)
      SetLength(FCardHits, Length(FCardHits) + 1);
      FCardHits[High(FCardHits)].PlaylistIdx := PlIdx;
      FCardHits[High(FCardHits)].RelSlot := SlotIdx;
      FCardHits[High(FCardHits)].Bounds := CardR;

      IsCenter := (SlotIdx = 0);
      IsHovered := (FHoveredHitIdx >= 0) and (FHoveredHitIdx = High(FCardHits));

      // Soft dark drop-shadow behind card
      C.Brush.Style := bsSolid;
      C.Brush.Color := RGBToColor(4, 6, 11);
      C.Pen.Style := psClear;
      C.RoundRect(CardR.Left + 6, CardR.Top + 10, CardR.Right + 6, CardR.Bottom + 10, 14, 14);

      // Card outer frame
      C.Pen.Style := psSolid;
      if IsHovered then
      begin
        C.Pen.Width := 3;
        C.Pen.Color := RGBToColor(110, 232, 255);
        C.Brush.Color := RGBToColor(22, 34, 52);
      end
      else if IsCenter then
      begin
        C.Pen.Width := 3;
        C.Pen.Color := RGBToColor(64, 186, 255);
        C.Brush.Color := RGBToColor(18, 26, 40);
      end
      else
      begin
        C.Pen.Width := 1;
        C.Pen.Color := BlendColor(RGBToColor(64, 82, 112), RGBToColor(26, 32, 46), EnsureRange(DistAbs / 3.0, 0.0, 1.0));
        C.Brush.Color := RGBToColor(16, 20, 30);
      end;
      C.RoundRect(CardR.Left, CardR.Top, CardR.Right, CardR.Bottom, 12, 12);

      // Thumbnail image inside card
      InnerR := Rect(CardR.Left + 4, CardR.Top + 4, CardR.Right - 4, CardR.Bottom - 4);
      Thumb := GetCachedThumb(FItems[PlIdx], Found);
      if Thumb <> nil then
      begin
        if IsHovered then
          BrightF := Min(1.0, BrightF + 0.18);
        Shaded := ScaleBitmapBrightness(Thumb, BrightF,
          InnerR.Right - InnerR.Left, InnerR.Bottom - InnerR.Top);
        try
          if Shaded <> nil then
            C.Draw(InnerR.Left, InnerR.Top, Shaded)
          else
            C.StretchDraw(InnerR, Thumb);
        finally
          Shaded.Free;
        end;
      end
      else
      begin
        C.Brush.Style := bsSolid;
        C.Brush.Color := RGBToColor(22, 28, 42);
        C.FillRect(InnerR);
        C.Brush.Style := bsClear;
        C.Font.Size := 10;
        C.Font.Style := [];
        C.Font.Color := RGBToColor(126, 144, 174);
        if Found then
          MetaStr := 'Preview unavailable'
        else
          MetaStr := 'Loading...';
        MetaW := C.TextWidth(MetaStr);
        C.TextOut(InnerR.Left + ((InnerR.Right - InnerR.Left) - MetaW) div 2,
          InnerR.Top + ((InnerR.Bottom - InnerR.Top) - 16) div 2, MetaStr);
      end;
    end;
  end;

  // 4) Left & Right clickable navigation chevron pills
  ArrowW := 48;
  ArrowH := 92;
  FLeftArrowRect := Rect(24, MidY - ArrowH div 2, 24 + ArrowW, MidY + ArrowH div 2);
  FRightArrowRect := Rect(W - 24 - ArrowW, MidY - ArrowH div 2, W - 24, MidY + ArrowH div 2);

  if FItems.Count > 1 then
  begin
    // Left arrow
    C.Brush.Style := bsSolid;
    if FHoveredArrow = -1 then
    begin
      C.Brush.Color := RGBToColor(34, 62, 98);
      C.Pen.Color := RGBToColor(96, 212, 255);
    end
    else
    begin
      C.Brush.Color := RGBToColor(20, 26, 40);
      C.Pen.Color := RGBToColor(68, 86, 118);
    end;
    C.Pen.Width := 2;
    C.RoundRect(FLeftArrowRect.Left, FLeftArrowRect.Top, FLeftArrowRect.Right, FLeftArrowRect.Bottom, 14, 14);
    C.Brush.Color := RGBToColor(235, 244, 255);
    C.Pen.Color := C.Brush.Color;
    TriPts[0] := Point(FLeftArrowRect.Left + 15, MidY);
    TriPts[1] := Point(FLeftArrowRect.Right - 15, MidY - 14);
    TriPts[2] := Point(FLeftArrowRect.Right - 15, MidY + 14);
    C.Polygon(TriPts);

    // Right arrow
    if FHoveredArrow = 1 then
    begin
      C.Brush.Color := RGBToColor(34, 62, 98);
      C.Pen.Color := RGBToColor(96, 212, 255);
    end
    else
    begin
      C.Brush.Color := RGBToColor(20, 26, 40);
      C.Pen.Color := RGBToColor(68, 86, 118);
    end;
    C.RoundRect(FRightArrowRect.Left, FRightArrowRect.Top, FRightArrowRect.Right, FRightArrowRect.Bottom, 14, 14);
    C.Brush.Color := RGBToColor(235, 244, 255);
    C.Pen.Color := C.Brush.Color;
    TriPts[0] := Point(FRightArrowRect.Right - 15, MidY);
    TriPts[1] := Point(FRightArrowRect.Left + 15, MidY - 14);
    TriPts[2] := Point(FRightArrowRect.Left + 15, MidY + 14);
    C.Polygon(TriPts);
  end;

  // 5) Bottom metadata readout for centered (or hovered) wallpaper + keyboard/mouse legend
  ActiveIdx := FSelectedIdx;
  if (FHoveredHitIdx >= 0) and (FHoveredHitIdx < Length(FCardHits)) then
    ActiveIdx := FCardHits[FHoveredHitIdx].PlaylistIdx;

  if (ActiveIdx >= 0) and (ActiveIdx < FItems.Count) then
  begin
    ActivePath := FItems[ActiveIdx];
    DetectGallerySourceInfo(ActivePath, FConfig, SrcName, WebUrl, WebLbl, IsWeb);
    DimStr := FDimCache.Values[ActivePath];
    if DimStr = '' then DimStr := 'Loading size...';

    C.Brush.Style := bsClear;
    C.Font.Name := 'default';
    C.Font.Size := 13;
    C.Font.Style := [fsBold];
    C.Font.Color := RGBToColor(244, 248, 255);
    TitleStr := ExtractFileName(ActivePath);
    if Length(TitleStr) > 78 then
      TitleStr := Copy(TitleStr, 1, 75) + '...';
    TitleW := C.TextWidth(TitleStr);
    C.TextOut(MidX - TitleW div 2, StripBot + 24, TitleStr);

    C.Font.Size := 10;
    C.Font.Style := [];
    C.Font.Color := RGBToColor(152, 186, 224);
    MetaStr := Format('#%d  •  %s  •  %s', [ActiveIdx + 1, DimStr, SrcName]);
    MetaW := C.TextWidth(MetaStr);
    C.TextOut(MidX - MetaW div 2, StripBot + 54, MetaStr);
  end;

  // Subtle controls legend pill at bottom
  HintStr := '← / →  or  Mouse Wheel: Rotate ring     •     Click  or  Enter: Apply wallpaper     •     Esc: Close';
  C.Font.Size := 10;
  C.Font.Style := [];
  HintW := C.TextWidth(HintStr);
  PillW := HintW + 36;
  PillR := Rect(MidX - PillW div 2, Min(H - 52, StripBot + 92),
    MidX + PillW div 2, Min(H - 52, StripBot + 92) + 32);
  C.Brush.Style := bsSolid;
  C.Brush.Color := RGBToColor(16, 22, 34);
  C.Pen.Width := 1;
  C.Pen.Color := RGBToColor(46, 62, 90);
  C.RoundRect(PillR.Left, PillR.Top, PillR.Right, PillR.Bottom, 16, 16);
  C.Brush.Style := bsClear;
  C.Font.Color := RGBToColor(186, 204, 228);
  C.TextOut(PillR.Left + 18, PillR.Top + 7, HintStr);
end;

procedure TWallpaperPickerController.OverlayPaint(Sender: TObject);
begin
  if (FPaintBox = nil) or (FBackBmp = nil) then Exit;
  FPaintBox.Canvas.Draw(0, 0, FBackBmp);
end;

procedure TWallpaperPickerController.OverlayResize(Sender: TObject);
begin
  if (not FActive) or (FBackBmp = nil) or (FPaintBox = nil) then Exit;
  if (FPaintBox.ClientWidth >= 320) and (FPaintBox.ClientHeight >= 240) then
  begin
    FBackBmp.SetSize(FPaintBox.ClientWidth, FPaintBox.ClientHeight);
    RenderScene;
    FPaintBox.Invalidate;
  end;
end;

procedure TWallpaperPickerController.OverlayKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if not FActive then Exit;
  case Key of
    VK_ESCAPE:
      begin
        Key := 0;
        ClosePicker;
      end;
    VK_LEFT, VK_A, VK_H:
      begin
        Key := 0;
        StepRing(-1);
      end;
    VK_RIGHT, VK_D, VK_L:
      begin
        Key := 0;
        StepRing(1);
      end;
    VK_PRIOR: // PageUp
      begin
        Key := 0;
        StepRing(-5);
      end;
    VK_NEXT: // PageDown
      begin
        Key := 0;
        StepRing(5);
      end;
    VK_HOME:
      begin
        Key := 0;
        if FItems.Count > 0 then
        begin
          FSelectedIdx := 0;
          FScrollOffset := 0.0;
          RequestVisibleThumbnails;
          RenderScene;
          if FPaintBox <> nil then FPaintBox.Invalidate;
        end;
      end;
    VK_END:
      begin
        Key := 0;
        if FItems.Count > 0 then
        begin
          FSelectedIdx := FItems.Count - 1;
          FScrollOffset := 0.0;
          RequestVisibleThumbnails;
          RenderScene;
          if FPaintBox <> nil then FPaintBox.Invalidate;
        end;
      end;
    VK_RETURN, VK_SPACE:
      begin
        Key := 0;
        CommitSelection(FSelectedIdx);
      end;
  end;
end;

procedure TWallpaperPickerController.OverlayMouseMove(Sender: TObject;
  Shift: TShiftState; X, Y: Integer);
var
  Pt: TPoint;
  NewHit, NewArrow, I: Integer;
begin
  if not FActive then Exit;
  Pt := Point(X, Y);
  NewHit := -1;
  NewArrow := 0;

  if (FItems.Count > 1) and PtInRect(FLeftArrowRect, Pt) then
    NewArrow := -1
  else if (FItems.Count > 1) and PtInRect(FRightArrowRect, Pt) then
    NewArrow := 1
  else
  begin
    // Check front-most cards first (reverse of draw order)
    for I := High(FCardHits) downto 0 do
      if PtInRect(FCardHits[I].Bounds, Pt) then
      begin
        NewHit := I;
        Break;
      end;
  end;

  if (NewHit <> FHoveredHitIdx) or (NewArrow <> FHoveredArrow) then
  begin
    FHoveredHitIdx := NewHit;
    FHoveredArrow := NewArrow;
    if FPaintBox <> nil then
    begin
      if (NewHit >= 0) or (NewArrow <> 0) then
        FPaintBox.Cursor := crHandPoint
      else
        FPaintBox.Cursor := crDefault;
    end;
    RenderScene;
    if FPaintBox <> nil then
      FPaintBox.Invalidate;
  end;
end;

procedure TWallpaperPickerController.OverlayMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Pt: TPoint;
  I: Integer;
begin
  if not FActive then Exit;
  if Button = mbRight then
  begin
    ClosePicker;
    Exit;
  end;
  if Button <> mbLeft then Exit;

  Pt := Point(X, Y);
  if (FItems.Count > 1) and PtInRect(FLeftArrowRect, Pt) then
  begin
    StepRing(-1);
    Exit;
  end;
  if (FItems.Count > 1) and PtInRect(FRightArrowRect, Pt) then
  begin
    StepRing(1);
    Exit;
  end;

  // Clicking any visible wallpaper card selects & applies it immediately
  for I := High(FCardHits) downto 0 do
    if PtInRect(FCardHits[I].Bounds, Pt) then
    begin
      CommitSelection(FCardHits[I].PlaylistIdx);
      Exit;
    end;

  // Clicking outside the filmstrip band dismisses the picker
  if not PtInRect(FStripBandRect, Pt) then
    ClosePicker;
end;

procedure TWallpaperPickerController.OverlayMouseWheel(Sender: TObject;
  Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint;
  var Handled: Boolean);
begin
  if not FActive then Exit;
  Handled := True;
  if WheelDelta > 0 then
    StepRing(-1)
  else if WheelDelta < 0 then
    StepRing(1);
end;

procedure TWallpaperPickerController.OverlayClose(Sender: TObject;
  var CloseAction: TCloseAction);
begin
  CloseAction := caHide;
  ClosePicker;
end;

procedure TWallpaperPickerController.OpenPicker(Playlist: TStrings;
  const CurrentSource: string);
var
  I, MonL, MonT, MonW, MonH: Integer;
  Mon: TMonitor;
begin
  if Application.Terminated then Exit;
  ClosePicker;

  FItems.Clear;
  if Playlist <> nil then
    for I := 0 to Playlist.Count - 1 do
      if (Playlist[I] <> '') and FileExists(Playlist[I]) then
        FItems.Add(Playlist[I]);

  FSelectedIdx := 0;
  if (CurrentSource <> '') and (FItems.Count > 0) then
  begin
    I := FItems.IndexOf(CurrentSource);
    if I >= 0 then
      FSelectedIdx := I;
  end;
  FScrollOffset := 0.0;
  FHoveredHitIdx := -1;
  FHoveredArrow := 0;
  SetLength(FCardHits, 0);

  // Open on whichever monitor currently holds the mouse cursor
  Mon := Screen.MonitorFromPoint(Mouse.CursorPos);
  if Mon <> nil then
  begin
    MonL := Mon.Left;
    MonT := Mon.Top;
    MonW := Max(640, Mon.Width);
    MonH := Max(480, Mon.Height);
  end
  else
  begin
    MonL := 0;
    MonT := 0;
    MonW := Max(640, Screen.Width);
    MonH := Max(480, Screen.Height);
  end;

  FBackBmp := TBitmap.Create;
  FBackBmp.PixelFormat := pf24bit;
  FBackBmp.SetSize(MonW, MonH);

  FThumbThread := TPickerThumbThread.Create;

  FOverlayForm := TForm.CreateNew(nil);
  FOverlayForm.Caption := 'WallCycle Wallpaper Picker';
  FOverlayForm.BorderStyle := bsNone;
  FOverlayForm.FormStyle := fsSystemStayOnTop;
  FOverlayForm.ShowInTaskBar := stNever;
  FOverlayForm.Color := RGBToColor(9, 12, 20);
  FOverlayForm.KeyPreview := True;
  FOverlayForm.DoubleBuffered := True;
  FOverlayForm.AlphaBlend := True;
  FOverlayForm.AlphaBlendValue := 240;
  FOverlayForm.SetBounds(MonL, MonT, MonW, MonH);
  FOverlayForm.WindowState := wsFullScreen;
  FOverlayForm.OnKeyDown := @OverlayKeyDown;
  FOverlayForm.OnMouseWheel := @OverlayMouseWheel;
  FOverlayForm.OnClose := @OverlayClose;
  FOverlayForm.OnResize := @OverlayResize;

  FPaintBox := TPaintBox.Create(FOverlayForm);
  FPaintBox.Parent := FOverlayForm;
  FPaintBox.Align := alClient;
  FPaintBox.OnPaint := @OverlayPaint;
  FPaintBox.OnMouseMove := @OverlayMouseMove;
  FPaintBox.OnMouseDown := @OverlayMouseDown;

  FActive := True;
  RequestVisibleThumbnails;
  RenderScene;

  FOverlayForm.Show;
  FOverlayForm.BringToFront;
  {$IFDEF WINDOWS}
  if FOverlayForm.HandleAllocated then
  begin
    SetWindowPos(FOverlayForm.Handle, HWND_TOPMOST, MonL, MonT, MonW, MonH,
      SWP_SHOWWINDOW);
    SetForegroundWindow(FOverlayForm.Handle);
  end;
  {$ENDIF}
  if FOverlayForm.CanFocus then
    FOverlayForm.SetFocus;

  FAnimTimer.Enabled := True;
  DoLog(Format('Wallpaper Picker opened (%d wallpaper(s) in ring).', [FItems.Count]));
end;

procedure TWallpaperPickerController.TogglePicker(Playlist: TStrings;
  const CurrentSource: string);
begin
  if FActive then
    ClosePicker
  else
    OpenPicker(Playlist, CurrentSource);
end;

procedure TWallpaperPickerController.ClosePicker;
var
  TmpForm: TForm;
  TmpThread: TPickerThumbThread;
begin
  FActive := False;
  if Assigned(FAnimTimer) then
    FAnimTimer.Enabled := False;

  if FThumbThread <> nil then
  begin
    TmpThread := FThumbThread;
    FThumbThread := nil;
    TmpThread.ClearQueue;
    TmpThread.Terminate;
    TmpThread.WaitFor;
    TmpThread.Free;
  end;

  if FOverlayForm <> nil then
  begin
    TmpForm := FOverlayForm;
    FOverlayForm := nil;
    if FPaintBox <> nil then
    begin
      FPaintBox.OnPaint := nil;
      FPaintBox.OnMouseMove := nil;
      FPaintBox.OnMouseDown := nil;
      FPaintBox := nil;
    end;
    TmpForm.OnKeyDown := nil;
    TmpForm.OnMouseWheel := nil;
    TmpForm.OnClose := nil;
    TmpForm.OnResize := nil;
    TmpForm.Hide;
    if (Application <> nil) and (not Application.Terminated) then
      Application.ReleaseComponent(TmpForm)
    else
      TmpForm.Free;
  end;

  FreeAndNil(FBackBmp);
  ClearThumbCache;
  SetLength(FCardHits, 0);
  FHoveredHitIdx := -1;
  FHoveredArrow := 0;
end;

end.
