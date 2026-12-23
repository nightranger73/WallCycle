unit uEffectPreview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Forms, Controls, Graphics, ExtCtrls, LCLType,
  uConfig, uImageOverlay, uWallpaperBackend, uShaderEngine, uLiveWallpaper,
  uSlideshowEngine;

type
  TEffectPreviewController = class
  private
    FOwnerForm: TForm;
    FOnLog: TLogCallback;
    FTimer: TTimer;
    FActive: Boolean;
    FUsesLive: Boolean;
    FWasVisible: Boolean;
    FOrigWindowState: TWindowState;
    FOrigIsSynthetic: Boolean;
    FLiveDeadlineTick: QWord;
    FOrigTexs: TShaderTextureArray;
    FSoftForm: TForm;
    FSoftPaintBox: TPaintBox;
    FSoftPrevBmp: TBitmap;
    FSoftNextBmp: TBitmap;
    FSoftFrameBmp: TBitmap;
    FSoftTrans: TWallpaperTransition;
    FSoftLabel: string;
    FSoftStartTick: QWord;
    FSoftDurMs: Integer;
    procedure DoLog(const S: string);
    procedure TimerTick(Sender: TObject);
    procedure SoftPaint(Sender: TObject);
    procedure SoftDismiss(Sender: TObject);
    procedure SoftKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    constructor Create(AOwnerForm: TForm; AOnLog: TLogCallback);
    destructor Destroy; override;
    procedure StartPreview(Config: TWallCycleConfig; SelTrans: TWallpaperTransition;
      DurMs: Integer; UseLiveEngine: Boolean; const CurrentSource: string;
      Playlist, MonitorImages: TStrings; CurrentIndex: Integer);
    procedure Stop(RestoreWindow: Boolean);
    property Active: Boolean read FActive;
  end;

function CreateSyntheticPreviewBitmap(W, H: Integer; IsSecond: Boolean): TBitmap;
procedure PickPreviewImagePair(const CurrentSource: string; Playlist: TStrings;
  CurrentIndex: Integer; out PrevPath, NextPath: string);

implementation

function CreateSyntheticPreviewBitmap(W, H: Integer; IsSecond: Boolean): TBitmap;
var
  Y, R, G, B, BandY, CX, CY, Rad: Integer;
  T: Double;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf24bit;
  Result.SetSize(Max(320, W), Max(180, H));
  with Result.Canvas do
  begin
    for Y := 0 to Result.Height - 1 do
    begin
      T := Y / Max(1, Result.Height - 1);
      if not IsSecond then
      begin
        R := Round(16 + 34 * T);
        G := Round(28 + 76 * T);
        B := Round(58 + 115 * (1.0 - T * 0.4));
      end
      else
      begin
        R := Round(88 + 125 * (1.0 - T * 0.5));
        G := Round(36 + 72 * T);
        B := Round(24 + 54 * T);
      end;
      Pen.Color := RGBToColor(Byte(EnsureRange(R, 0, 255)),
        Byte(EnsureRange(G, 0, 255)), Byte(EnsureRange(B, 0, 255)));
      MoveTo(0, Y);
      LineTo(Result.Width, Y);
    end;

    // Subtle geometric horizon accents so directional & shatter transitions read clearly
    CX := Result.Width div 2;
    CY := Result.Height div 2;
    Rad := Min(Result.Width, Result.Height) div 4;
    Pen.Width := 3;
    if not IsSecond then
    begin
      Pen.Color := RGBToColor(110, 200, 255);
      Brush.Style := bsClear;
      Ellipse(CX - Rad, CY - Rad, CX + Rad, CY + Rad);
    end
    else
    begin
      Pen.Color := RGBToColor(255, 205, 115);
      Brush.Style := bsClear;
      Rectangle(CX - Rad, CY - Rad, CX + Rad, CY + Rad);
    end;

    BandY := Result.Height - 60;
    Font.Name := 'default';
    Font.Size := 16;
    Font.Style := [fsBold];
    Font.Color := clWhite;
    Brush.Style := bsClear;
    if not IsSecond then
      TextOut(36, BandY, 'WallCycle Preview — Frame A')
    else
      TextOut(36, BandY, 'WallCycle Preview — Frame B');
  end;
end;

procedure PickPreviewImagePair(const CurrentSource: string; Playlist: TStrings;
  CurrentIndex: Integer; out PrevPath, NextPath: string);
var
  I, StartIdx, Idx: Integer;
  Cand: string;
begin
  PrevPath := '';
  NextPath := '';
  if (CurrentSource <> '') and FileExists(CurrentSource) then
    PrevPath := CurrentSource;

  if (Playlist <> nil) and (Playlist.Count > 0) then
  begin
    if PrevPath = '' then
    begin
      for I := 0 to Playlist.Count - 1 do
        if FileExists(Playlist[I]) then
        begin
          PrevPath := Playlist[I];
          Break;
        end;
    end;

    StartIdx := Max(0, CurrentIndex);
    for I := 1 to Playlist.Count do
    begin
      Idx := (StartIdx + I) mod Playlist.Count;
      Cand := Playlist[Idx];
      if FileExists(Cand) and ((PrevPath = '') or (not SameFileName(Cand, PrevPath))) then
      begin
        NextPath := Cand;
        Break;
      end;
    end;
  end;
end;

{ TEffectPreviewController }

constructor TEffectPreviewController.Create(AOwnerForm: TForm; AOnLog: TLogCallback);
begin
  inherited Create;
  FOwnerForm := AOwnerForm;
  FOnLog := AOnLog;
  FActive := False;
  FUsesLive := False;
  FWasVisible := True;
  FOrigWindowState := wsNormal;
  FOrigIsSynthetic := False;
  FLiveDeadlineTick := 0;
  SetLength(FOrigTexs, 0);
  FSoftForm := nil;
  FSoftPaintBox := nil;
  FSoftPrevBmp := nil;
  FSoftNextBmp := nil;
  FSoftFrameBmp := nil;
  FSoftTrans := wtFade;
  FSoftLabel := '';
  FSoftStartTick := 0;
  FSoftDurMs := 1200;
  FTimer := TTimer.Create(AOwnerForm);
  FTimer.Enabled := False;
  FTimer.Interval := 1200;
  FTimer.OnTimer := @TimerTick;
end;

destructor TEffectPreviewController.Destroy;
begin
  Stop(False);
  FreeAndNil(FTimer);
  inherited Destroy;
end;

procedure TEffectPreviewController.DoLog(const S: string);
begin
  if Assigned(FOnLog) then
    FOnLog(S);
end;

procedure TEffectPreviewController.Stop(RestoreWindow: Boolean);
var
  TmpForm: TForm;
begin
  if Assigned(FTimer) then
    FTimer.Enabled := False;

  if FUsesLive then
  begin
    FUsesLive := False;
    if Length(FOrigTexs) > 0 then
    begin
      if (not FOrigIsSynthetic) and IsLiveEngineReady then
        LivePresentImmediateMulti(FOrigTexs);
      SetLength(FOrigTexs, 0);
    end;
    FOrigIsSynthetic := False;
    LiveSetForegroundPreview(False);
  end;

  if FSoftForm <> nil then
  begin
    TmpForm := FSoftForm;
    FSoftForm := nil;
    if FSoftPaintBox <> nil then
    begin
      FSoftPaintBox.OnPaint := nil;
      FSoftPaintBox.OnClick := nil;
      FSoftPaintBox := nil;
    end;
    TmpForm.OnKeyDown := nil;
    TmpForm.OnClick := nil;
    TmpForm.Hide;
    if (Application <> nil) and (not Application.Terminated) then
      Application.ReleaseComponent(TmpForm)
    else
      TmpForm.Free;
  end;
  FreeAndNil(FSoftPrevBmp);
  FreeAndNil(FSoftNextBmp);
  FreeAndNil(FSoftFrameBmp);

  if FActive then
  begin
    FActive := False;
    if RestoreWindow and FWasVisible and (FOwnerForm <> nil) and (not Application.Terminated) then
    begin
      FOwnerForm.Show;
      if FOrigWindowState <> wsMinimized then
        FOwnerForm.WindowState := FOrigWindowState
      else
        FOwnerForm.WindowState := wsNormal;
      FOwnerForm.BringToFront;
    end;
  end;
end;

procedure TEffectPreviewController.SoftPaint(Sender: TObject);
var
  Lbl: string;
  BoxR: TRect;
begin
  if (FSoftPaintBox = nil) or (FSoftFrameBmp = nil) then Exit;
  with FSoftPaintBox.Canvas do
  begin
    Draw(0, 0, FSoftFrameBmp);
    if FSoftLabel <> '' then
    begin
      Lbl := FSoftLabel;
      Font.Name := 'default';
      Font.Size := 11;
      Font.Style := [fsBold];
      BoxR := Rect(18, 18, 18 + TextWidth(Lbl) + 24, 18 + TextHeight(Lbl) + 14);
      Brush.Style := bsSolid;
      Brush.Color := RGBToColor(16, 20, 28);
      Pen.Color := RGBToColor(90, 120, 160);
      Rectangle(BoxR);
      Font.Color := clWhite;
      Brush.Style := bsClear;
      TextOut(BoxR.Left + 12, BoxR.Top + 7, Lbl);
    end;
  end;
end;

procedure TEffectPreviewController.SoftDismiss(Sender: TObject);
begin
  Stop(True);
end;

procedure TEffectPreviewController.SoftKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) or (Key = VK_SPACE) or (Key = VK_RETURN) then
    Stop(True);
end;

procedure TEffectPreviewController.TimerTick(Sender: TObject);
var
  ElapsedMs: QWord;
  Prog, Eased: Double;
begin
  if (not FActive) or Application.Terminated then
  begin
    Stop(False);
    Exit;
  end;

  if FUsesLive then
  begin
    if IsLiveEngineTransitioning and (GetTickCount64 < FLiveDeadlineTick) then
    begin
      FTimer.Interval := 100;
      Exit;
    end;
    Stop(True);
    Exit;
  end;

  if (FSoftForm = nil) or (FSoftPrevBmp = nil) or
     (FSoftNextBmp = nil) or (FSoftFrameBmp = nil) then
  begin
    Stop(True);
    Exit;
  end;

  ElapsedMs := GetTickCount64 - FSoftStartTick;
  if ElapsedMs >= QWord(FSoftDurMs + 450) then
  begin
    Stop(True);
    Exit;
  end;

  if ElapsedMs >= QWord(FSoftDurMs) then
    Prog := 1.0
  else
    Prog := ElapsedMs / Max(200, FSoftDurMs);
  Eased := Prog * Prog * (3.0 - 2.0 * Prog);

  RenderTransitionToBitmap(FSoftPrevBmp, FSoftNextBmp,
    FSoftFrameBmp, FSoftTrans, Eased);
  if FSoftPaintBox <> nil then
    FSoftPaintBox.Invalidate;
end;

procedure TEffectPreviewController.StartPreview(Config: TWallCycleConfig;
  SelTrans: TWallpaperTransition; DurMs: Integer; UseLiveEngine: Boolean;
  const CurrentSource: string; Playlist, MonitorImages: TStrings;
  CurrentIndex: Integer);
var
  I, MonL, MonT, MonW, MonH: Integer;
  PrevPath, NextPath: string;
  LiveRects: TRectArray;
  OrigArr, NextArr: array of string;
  NextTexs: TShaderTextureArray;
  SynthA, SynthB: TBitmap;
  Mons: TDisplayMonitorArray;
  PrevWasVisible: Boolean;
  PrevWinState: TWindowState;
begin
  if Application.Terminated or (Config = nil) then Exit;
  if FActive then
  begin
    PrevWasVisible := FWasVisible;
    PrevWinState := FOrigWindowState;
  end
  else
  begin
    PrevWasVisible := (FOwnerForm <> nil) and FOwnerForm.Visible;
    if FOwnerForm <> nil then
      PrevWinState := FOwnerForm.WindowState
    else
      PrevWinState := wsNormal;
  end;
  Stop(False);

  PickPreviewImagePair(CurrentSource, Playlist, CurrentIndex, PrevPath, NextPath);
  DoLog(Format('Previewing effect "%s" (%d ms) in foreground...',
    [TransitionLabel(SelTrans), DurMs]));

  // Path 1: Hardware-accelerated OpenGL 3.3 Live Engine (elevates wallpaper to foreground)
  if UseLiveEngine and WaitForLiveEngineReady(600) and IsLiveEngineReady then
  begin
    LiveRects := GetLiveEngineOutputRects;
    if Length(LiveRects) > 0 then
    begin
      SetLength(FOrigTexs, 0);
      SetLength(NextTexs, 0);

      if (MonitorImages <> nil) and (MonitorImages.Count > 0) and (PrevPath <> '') then
      begin
        SetLength(OrigArr, MonitorImages.Count);
        for I := 0 to MonitorImages.Count - 1 do
          OrigArr[I] := MonitorImages[I];
        BuildLiveOutputTextures(OrigArr, Config, LiveRects, FOrigTexs);
      end
      else if PrevPath <> '' then
      begin
        SetLength(OrigArr, 1);
        OrigArr[0] := PrevPath;
        BuildLiveOutputTextures(OrigArr, Config, LiveRects, FOrigTexs);
      end;

      if NextPath <> '' then
      begin
        SetLength(NextArr, 1);
        NextArr[0] := NextPath;
        BuildLiveOutputTextures(NextArr, Config, LiveRects, NextTexs);
      end;

      FOrigIsSynthetic := False;
      if Length(FOrigTexs) = 0 then
      begin
        FOrigIsSynthetic := True;
        SynthA := CreateSyntheticPreviewBitmap(
          Max(640, LiveRects[0].Right - LiveRects[0].Left),
          Max(360, LiveRects[0].Bottom - LiveRects[0].Top), False);
        try
          SetLength(FOrigTexs, 1);
          FOrigTexs[0] := BitmapToShaderTexture(SynthA);
        finally
          SynthA.Free;
        end;
      end;

      if Length(NextTexs) = 0 then
      begin
        SynthB := CreateSyntheticPreviewBitmap(
          Max(640, LiveRects[0].Right - LiveRects[0].Left),
          Max(360, LiveRects[0].Bottom - LiveRects[0].Top), True);
        try
          SetLength(NextTexs, 1);
          NextTexs[0] := BitmapToShaderTexture(SynthB);
        finally
          SynthB.Free;
        end;
      end;

      FWasVisible := PrevWasVisible;
      FOrigWindowState := PrevWinState;
      FActive := True;
      FUsesLive := True;
      FLiveDeadlineTick := GetTickCount64 + QWord(Max(200, DurMs)) + 4000;
      if FOwnerForm <> nil then
        FOwnerForm.Hide;
      LiveSetForegroundPreview(True);
      LiveTransitionToMulti(NextTexs, FOrigTexs, TransitionToShaderName(SelTrans), DurMs);
      FTimer.Interval := DurMs + 500;
      FTimer.Enabled := True;
      Exit;
    end;
  end;

  // Path 2: Fullscreen topmost software preview window (classic OS backends / X11 / non-GL)
  MonL := 0; MonT := 0; MonW := Screen.Width; MonH := Screen.Height;
  GetDisplayMonitors(Mons);
  if Length(Mons) > 0 then
  begin
    MonL := Mons[0].Left;
    MonT := Mons[0].Top;
    MonW := Mons[0].Width;
    MonH := Mons[0].Height;
    for I := 0 to High(Mons) do
      if Mons[I].Primary then
      begin
        MonL := Mons[I].Left;
        MonT := Mons[I].Top;
        MonW := Mons[I].Width;
        MonH := Mons[I].Height;
        Break;
      end;
  end;
  if MonW < 320 then MonW := 1280;
  if MonH < 240 then MonH := 720;

  if PrevPath <> '' then
    FSoftPrevBmp := CreateRenderedWallpaperBitmapForSize(PrevPath, MonW, MonH, False, Config)
  else
    FSoftPrevBmp := nil;
  if FSoftPrevBmp = nil then
    FSoftPrevBmp := CreateSyntheticPreviewBitmap(MonW, MonH, False);

  if NextPath <> '' then
    FSoftNextBmp := CreateRenderedWallpaperBitmapForSize(NextPath, MonW, MonH, False, Config)
  else
    FSoftNextBmp := nil;
  if FSoftNextBmp = nil then
    FSoftNextBmp := CreateSyntheticPreviewBitmap(MonW, MonH, True);

  FSoftFrameBmp := TBitmap.Create;
  FSoftFrameBmp.PixelFormat := FSoftNextBmp.PixelFormat;
  FSoftFrameBmp.SetSize(MonW, MonH);
  FSoftFrameBmp.Canvas.Draw(0, 0, FSoftPrevBmp);

  FSoftTrans := SelTrans;
  FSoftLabel := Format('Effect Preview: %s (%d ms) — Click or press Esc to close',
    [TransitionLabel(SelTrans), DurMs]);
  FSoftDurMs := DurMs;
  FSoftStartTick := GetTickCount64;

  FWasVisible := PrevWasVisible;
  FOrigWindowState := PrevWinState;
  FActive := True;
  FUsesLive := False;
  if FOwnerForm <> nil then
    FOwnerForm.Hide;

  FSoftForm := TForm.CreateNew(nil);
  FSoftForm.BorderStyle := bsNone;
  FSoftForm.FormStyle := fsSystemStayOnTop;
  FSoftForm.Color := clBlack;
  FSoftForm.KeyPreview := True;
  FSoftForm.SetBounds(MonL, MonT, MonW, MonH);
  FSoftForm.OnKeyDown := @SoftKeyDown;
  FSoftForm.OnClick := @SoftDismiss;

  FSoftPaintBox := TPaintBox.Create(FSoftForm);
  FSoftPaintBox.Parent := FSoftForm;
  FSoftPaintBox.Align := alClient;
  FSoftPaintBox.OnPaint := @SoftPaint;
  FSoftPaintBox.OnClick := @SoftDismiss;

  FSoftForm.Show;
  FSoftForm.BringToFront;

  FTimer.Interval := 33;
  FTimer.Enabled := True;
end;

end.
