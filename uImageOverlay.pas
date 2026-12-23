unit uImageOverlay;

{$mode objfpc}{$H+}

interface

uses
  {$IFDEF WINDOWS}
  Windows,
  {$ENDIF}
  {$IFDEF LINUX}
  Process, FileUtil,
  {$ENDIF}
  Classes, SysUtils, Math, Graphics, Forms, IntfGraphics, FPImage, FPWritePNG, Types, zstream,
  uConfig, uLuminanceFilter;

type
  TDisplayMonitorInfo = record
    Name: string;
    Left: Integer;
    Top: Integer;
    Width: Integer;
    Height: Integer;
    Primary: Boolean;
  end;

  TDisplayMonitorArray = array of TDisplayMonitorInfo;
  TRectArray = array of TRect;

procedure GetDisplayMonitors(out Mons: TDisplayMonitorArray; ForceRefresh: Boolean = False);
function GetDisplayMonitorCount: Integer;
function MonitorsHaveDifferentGeometry(const Mons: TDisplayMonitorArray): Boolean;
function NeedsCompositeForSingleFileBackend(Mode: TMultiMonitorMode): Boolean;
procedure GetTargetScreenSize(out TargetW, TargetH: Integer);

function TryReadImageDimensionsFast(const FilePath: string; out ImgW, ImgH: Integer): Boolean;
function ImageMatchesOrientation(ImgW, ImgH: Integer; WantPortrait: Boolean): Boolean;

function CreateScreenFittedBitmapForSize(Pic: TPicture; TargetPF: TPixelFormat;
  TargetW, TargetH: Integer; FitMode: TWallpaperFitMode = wfSmartAuto;
  AutoBlurOnOrientationMismatch: Boolean = False): TBitmap;

function CreateRenderedWallpaperBitmap(const SourcePath: string;
  Config: TWallCycleConfig): TBitmap;

function CreateRenderedWallpaperBitmapForSize(const SourcePath: string;
  TargetW, TargetH: Integer; DrawClock: Boolean;
  Config: TWallCycleConfig): TBitmap;

function CreateMultiMonitorCompositeBitmap(const SourcePaths: array of string;
  Mode: TMultiMonitorMode; Config: TWallCycleConfig;
  ForcePerMonitorCanvas: Boolean = False): TBitmap;

function CreatePerOutputWallpaperBitmaps(const SourcePaths: array of string;
  Mode: TMultiMonitorMode; Config: TWallCycleConfig;
  const OutputRects: TRectArray; out OutBitmaps: TList): Boolean;

function RenderWallpaperFromBitmap(Bmp: TBitmap; const OutputDir: string;
  UseBMP: Boolean; var ToggleSlot: Integer; out OutputPath: string): Boolean;

procedure RenderTransitionToBitmap(PrevBmp, NextBmp, OutBmp: TBitmap;
  Transition: TWallpaperTransition; Progress: Double);

function RenderTransitionStep(PrevBmp, NextBmp: TBitmap;
  Transition: TWallpaperTransition; Progress: Double; const OutputDir: string;
  UseBMP: Boolean; var ToggleSlot: Integer; out OutputPath: string): Boolean;

function RenderWallpaperWithClock(const SourcePath, OutputDir: string;
  Config: TWallCycleConfig; var ToggleSlot: Integer; out OutputPath: string): Boolean;

function RenderMultiMonitorWallpapers(const SourcePaths: array of string;
  const OutputDir: string; Config: TWallCycleConfig; UsePerMonitorFiles: Boolean;
  var ToggleSlot: Integer; out OutputPaths: TStringList): Boolean;

procedure EnsureLocalizedDateNames;

procedure DrawOutlinedText(Canvas: TCanvas; X, Y: Integer; const Text: string;
  OutlineWidth: Integer; TextColor, OutlineColor: TColor);

implementation

uses
  LazUTF8, uWallHavenClient;

var
  GCachedMons: TDisplayMonitorArray;
  GCachedMonsTick: QWord = 0;

{$IFDEF LINUX}
function RunQuickMonitorQuery(const ExePath: string; const Params: array of string;
  out OutputStr: string; TimeoutMs: Integer = 1200): Boolean;
var
  P: TProcess;
  MS: TMemoryStream;
  Buf: array[0..2047] of Byte;
  I, BytesRead: Integer;
  StartTick: QWord;
begin
  Result := False;
  OutputStr := '';
  if (ExePath = '') or (not FileExists(ExePath)) then Exit;

  P := TProcess.Create(nil);
  MS := TMemoryStream.Create;
  try
    P.Executable := ExePath;
    for I := Low(Params) to High(Params) do
      P.Parameters.Add(Params[I]);
    P.Options := [poUsePipes, poStderrToOutPut, poNoConsole];
    try
      P.Execute;
      StartTick := GetTickCount64;
      while P.Running or (P.Output.NumBytesAvailable > 0) do
      begin
        if P.Output.NumBytesAvailable > 0 then
        begin
          BytesRead := P.Output.Read(Buf, SizeOf(Buf));
          if BytesRead > 0 then
            MS.WriteBuffer(Buf, BytesRead);
        end
        else
        begin
          if (TimeoutMs > 0) and ((GetTickCount64 - StartTick) >= QWord(TimeoutMs)) then
          begin
            if P.Running then P.Terminate(1);
            Exit(False);
          end;
          Sleep(8);
        end;
      end;
      if MS.Size > 0 then
      begin
        SetLength(OutputStr, MS.Size);
        MS.Position := 0;
        MS.ReadBuffer(OutputStr[1], MS.Size);
      end;
      Result := (P.ExitStatus = 0) and (Trim(OutputStr) <> '');
    except
      Result := False;
    end;
  finally
    MS.Free;
    P.Free;
  end;
end;

function ParseGeomToken(const Tok: string; out W, H, X, Y: Integer): Boolean;
var
  Px, Pp1, Pp2, Idx: Integer;
  WStr, HStr, XStr, YStr, Rest: string;
begin
  Result := False;
  W := 0; H := 0; X := 0; Y := 0;
  Px := Pos('x', Tok);
  if Px <= 1 then Exit;
  Rest := Copy(Tok, Px + 1, Length(Tok));
  Pp1 := 0;
  for Idx := 1 to Length(Rest) do
    if (Rest[Idx] = '+') or (Rest[Idx] = '-') then
    begin
      Pp1 := Idx;
      Break;
    end;
  if Pp1 <= 1 then Exit;
  WStr := Copy(Tok, 1, Px - 1);
  HStr := Copy(Rest, 1, Pp1 - 1);
  Rest := Copy(Rest, Pp1, Length(Rest));
  Pp2 := 0;
  for Idx := 2 to Length(Rest) do
    if (Rest[Idx] = '+') or (Rest[Idx] = '-') then
    begin
      Pp2 := Idx;
      Break;
    end;
  if Pp2 <= 1 then Exit;
  XStr := Copy(Rest, 1, Pp2 - 1);
  YStr := Copy(Rest, Pp2, Length(Rest));
  if (Length(XStr) > 0) and (XStr[1] = '+') then Delete(XStr, 1, 1);
  if (Length(YStr) > 0) and (YStr[1] = '+') then Delete(YStr, 1, 1);

  Result := TryStrToInt(WStr, W) and TryStrToInt(HStr, H) and
            TryStrToInt(XStr, X) and TryStrToInt(YStr, Y) and
            (W >= 320) and (H >= 240);
end;

function QueryMonitorsFromXrandr(out Mons: TDisplayMonitorArray): Boolean;
var
  Exe, OutStr, Line, MonName, Tok: string;
  Lines, Tokens: TStringList;
  I, J, W, H, X, Y, Count: Integer;
  IsPrim: Boolean;
begin
  Result := False;
  SetLength(Mons, 0);
  if Trim(GetEnvironmentVariable('DISPLAY')) = '' then Exit;
  Exe := FindDefaultExecutablePath('xrandr');
  if Exe = '' then Exit;
  if not RunQuickMonitorQuery(Exe, ['--query'], OutStr, 1200) then Exit;

  Lines := TStringList.Create;
  Tokens := TStringList.Create;
  try
    Lines.Text := OutStr;
    Count := 0;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if Pos(' connected ', Line) = 0 then Continue;

      Tokens.Clear;
      Tokens.Delimiter := ' ';
      Tokens.StrictDelimiter := False;
      Tokens.DelimitedText := Line;
      if Tokens.Count < 3 then Continue;

      MonName := Trim(Tokens[0]);
      IsPrim := False;
      W := 0; H := 0; X := 0; Y := 0;
      for J := 2 to Tokens.Count - 1 do
      begin
        Tok := Trim(Tokens[J]);
        if SameText(Tok, 'primary') then
          IsPrim := True
        else if (W = 0) and ParseGeomToken(Tok, W, H, X, Y) then
          Break;
      end;

      if (W >= 320) and (H >= 240) then
      begin
        SetLength(Mons, Count + 1);
        Mons[Count].Name := MonName;
        Mons[Count].Left := X;
        Mons[Count].Top := Y;
        Mons[Count].Width := W;
        Mons[Count].Height := H;
        Mons[Count].Primary := IsPrim;
        Inc(Count);
      end;
    end;
    Result := Count > 0;
  finally
    Tokens.Free;
    Lines.Free;
  end;
end;

function QueryMonitorsFromHyprctl(out Mons: TDisplayMonitorArray): Boolean;
var
  Exe, OutStr, Line, CurName, ResPart, PosPart, Rest: string;
  Lines: TStringList;
  I, Sp, AtPos, XPos, W, H, X, Y, TransformVal, Count: Integer;
  CurPrim, HaveGeom: Boolean;

  procedure FlushMon;
  var
    Tmp: Integer;
  begin
    if (CurName <> '') and HaveGeom and (W >= 320) and (H >= 240) then
    begin
      if (TransformVal in [1, 3, 5, 7]) then
      begin
        Tmp := W;
        W := H;
        H := Tmp;
      end;
      SetLength(Mons, Count + 1);
      Mons[Count].Name := CurName;
      Mons[Count].Left := X;
      Mons[Count].Top := Y;
      Mons[Count].Width := W;
      Mons[Count].Height := H;
      Mons[Count].Primary := CurPrim;
      Inc(Count);
    end;
    CurName := '';
    CurPrim := False;
    HaveGeom := False;
    W := 0; H := 0; X := 0; Y := 0; TransformVal := 0;
  end;

begin
  Result := False;
  SetLength(Mons, 0);
  if Trim(GetEnvironmentVariable('HYPRLAND_INSTANCE_SIGNATURE')) = '' then Exit;
  Exe := FindDefaultExecutablePath('hyprctl');
  if Exe = '' then Exit;
  if not RunQuickMonitorQuery(Exe, ['monitors'], OutStr, 1200) then Exit;

  Lines := TStringList.Create;
  try
    Lines.Text := OutStr;
    Count := 0;
    CurName := ''; CurPrim := False; HaveGeom := False;
    W := 0; H := 0; X := 0; Y := 0; TransformVal := 0;

    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if Pos('Monitor ', Line) = 1 then
      begin
        FlushMon;
        Rest := Trim(Copy(Line, 9, Length(Line)));
        Sp := Pos(' ', Rest);
        if Sp > 1 then CurName := Copy(Rest, 1, Sp - 1) else CurName := Rest;
      end
      else if (CurName <> '') and (not HaveGeom) and (Pos('@', Line) > 0) and (Pos(' at ', Line) > 0) then
      begin
        AtPos := Pos('@', Line);
        ResPart := Trim(Copy(Line, 1, AtPos - 1));
        PosPart := Trim(Copy(Line, Pos(' at ', Line) + 4, Length(Line)));
        XPos := Pos('x', ResPart);
        if (XPos > 1) and TryStrToInt(Copy(ResPart, 1, XPos - 1), W) and
           TryStrToInt(Copy(ResPart, XPos + 1, Length(ResPart)), H) then
        begin
          XPos := Pos('x', PosPart);
          if (XPos > 1) and TryStrToInt(Copy(PosPart, 1, XPos - 1), X) and
             TryStrToInt(Copy(PosPart, XPos + 1, Length(PosPart)), Y) then
            HaveGeom := True;
        end;
      end
      else if (CurName <> '') and (Pos('transform:', LowerCase(Line)) = 1) then
        TryStrToInt(Trim(Copy(Line, 11, Length(Line))), TransformVal)
      else if (CurName <> '') and (Pos('focused:', LowerCase(Line)) = 1) then
        CurPrim := Pos('yes', LowerCase(Line)) > 0;
    end;
    FlushMon;
    Result := Count > 0;
  finally
    Lines.Free;
  end;
end;

function QueryMonitorsFromWlrRandr(out Mons: TDisplayMonitorArray): Boolean;
var
  Exe, OutStr, Line, CurName, DimStr, PosStr, TransStr: string;
  Lines: TStringList;
  I, Sp, XPos, CommaPos, W, H, X, Y, TmpDim, Count: Integer;
  EnabledFlag, HaveMode, Rotated90: Boolean;

  procedure FlushWlr;
  begin
    if (CurName <> '') and EnabledFlag and HaveMode and (W >= 320) and (H >= 240) then
    begin
      if Rotated90 then
      begin
        TmpDim := W;
        W := H;
        H := TmpDim;
      end;
      SetLength(Mons, Count + 1);
      Mons[Count].Name := CurName;
      Mons[Count].Left := X;
      Mons[Count].Top := Y;
      Mons[Count].Width := W;
      Mons[Count].Height := H;
      Mons[Count].Primary := (Count = 0);
      Inc(Count);
    end;
    CurName := '';
    EnabledFlag := True;
    HaveMode := False;
    Rotated90 := False;
    W := 0; H := 0; X := 0; Y := 0;
  end;

begin
  Result := False;
  SetLength(Mons, 0);
  if Trim(GetEnvironmentVariable('WAYLAND_DISPLAY')) = '' then Exit;
  Exe := FindDefaultExecutablePath('wlr-randr');
  if Exe = '' then Exit;
  if not RunQuickMonitorQuery(Exe, [], OutStr, 1200) then Exit;

  Lines := TStringList.Create;
  try
    Lines.Text := OutStr;
    Count := 0;
    CurName := ''; EnabledFlag := True; HaveMode := False; Rotated90 := False;
    W := 0; H := 0; X := 0; Y := 0;

    for I := 0 to Lines.Count - 1 do
    begin
      if (Length(Lines[I]) > 0) and (Lines[I][1] <> ' ') and (Lines[I][1] <> #9) then
      begin
        FlushWlr;
        Line := Trim(Lines[I]);
        Sp := Pos(' ', Line);
        if Sp > 1 then CurName := Copy(Line, 1, Sp - 1) else CurName := Line;
      end
      else if CurName <> '' then
      begin
        Line := Trim(Lines[I]);
        if Pos('Enabled:', Line) = 1 then
          EnabledFlag := Pos('yes', LowerCase(Line)) > 0
        else if (Pos('(current', LowerCase(Line)) > 0) and (Pos(' px', LowerCase(Line)) > 0) then
        begin
          DimStr := Trim(Copy(Line, 1, Pos(' px', LowerCase(Line)) - 1));
          XPos := Pos('x', DimStr);
          if (XPos > 1) and TryStrToInt(Copy(DimStr, 1, XPos - 1), W) and
             TryStrToInt(Copy(DimStr, XPos + 1, Length(DimStr)), H) then
            HaveMode := True;
        end
        else if Pos('Position:', Line) = 1 then
        begin
          PosStr := Trim(Copy(Line, 10, Length(Line)));
          CommaPos := Pos(',', PosStr);
          if CommaPos > 1 then
          begin
            TryStrToInt(Trim(Copy(PosStr, 1, CommaPos - 1)), X);
            TryStrToInt(Trim(Copy(PosStr, CommaPos + 1, Length(PosStr))), Y);
          end;
        end
        else if Pos('Transform:', Line) = 1 then
        begin
          TransStr := LowerCase(Trim(Copy(Line, 11, Length(Line))));
          Rotated90 := (TransStr = '90') or (TransStr = '270') or
                       (TransStr = 'flipped-90') or (TransStr = 'flipped-270');
        end;
      end;
    end;
    FlushWlr;
    Result := Count > 0;
  finally
    Lines.Free;
  end;
end;
{$ENDIF}

procedure GetDisplayMonitors(out Mons: TDisplayMonitorArray; ForceRefresh: Boolean);
var
  I, Count, PrimIdx: Integer;
  M: TMonitor;
  NowTick: QWord;
  GotNative: Boolean;
begin
  NowTick := GetTickCount64;
  if (not ForceRefresh) and (Length(GCachedMons) > 0) and ((NowTick - GCachedMonsTick) < 3000) then
  begin
    Mons := Copy(GCachedMons);
    Exit;
  end;

  SetLength(Mons, 0);
  GotNative := False;

  {$IFDEF LINUX}
  if not GotNative then
    GotNative := QueryMonitorsFromHyprctl(Mons);
  if not GotNative then
    GotNative := QueryMonitorsFromWlrRandr(Mons);
  if not GotNative then
    GotNative := QueryMonitorsFromXrandr(Mons);
  {$ENDIF}

  if (not GotNative) and Assigned(Screen) and (Screen.MonitorCount > 0) then
  begin
    Count := 0;
    for I := 0 to Screen.MonitorCount - 1 do
    begin
      M := Screen.Monitors[I];
      if (M = nil) or (M.Width <= 0) or (M.Height <= 0) then Continue;
      SetLength(Mons, Count + 1);
      Mons[Count].Name := Format('Monitor-%d', [I]);
      Mons[Count].Left := M.Left;
      Mons[Count].Top := M.Top;
      Mons[Count].Width := M.Width;
      Mons[Count].Height := M.Height;
      Mons[Count].Primary := M.Primary;
      Inc(Count);
    end;
  end;

  if Length(Mons) = 0 then
  begin
    SetLength(Mons, 1);
    Mons[0].Name := 'Primary';
    Mons[0].Left := 0;
    Mons[0].Top := 0;
    if Assigned(Screen) and (Screen.Width >= 320) and (Screen.Height >= 240) then
    begin
      Mons[0].Width := Screen.Width;
      Mons[0].Height := Screen.Height;
    end
    else
    begin
      Mons[0].Width := 1920;
      Mons[0].Height := 1080;
    end;
    Mons[0].Primary := True;
  end;

  // Ensure exactly one monitor is flagged Primary
  PrimIdx := -1;
  for I := 0 to High(Mons) do
    if Mons[I].Primary then
    begin
      PrimIdx := I;
      Break;
    end;
  if PrimIdx < 0 then
    Mons[0].Primary := True;

  GCachedMons := Copy(Mons);
  GCachedMonsTick := NowTick;
end;

function GetDisplayMonitorCount: Integer;
var
  Mons: TDisplayMonitorArray;
begin
  GetDisplayMonitors(Mons);
  Result := Max(1, Length(Mons));
end;

function MonitorsHaveDifferentGeometry(const Mons: TDisplayMonitorArray): Boolean;
var
  I, W0, H0: Integer;
begin
  Result := False;
  if Length(Mons) <= 1 then Exit;
  W0 := Mons[0].Width;
  H0 := Mons[0].Height;
  for I := 1 to High(Mons) do
    if (Abs(Mons[I].Width - W0) > 4) or (Abs(Mons[I].Height - H0) > 4) then
      Exit(True);
end;

function NeedsCompositeForSingleFileBackend(Mode: TMultiMonitorMode): Boolean;
var
  Mons: TDisplayMonitorArray;
begin
  GetDisplayMonitors(Mons);
  if Length(Mons) <= 1 then Exit(False);
  if Mode in [mmIndependent, mmSpan] then Exit(True);
  Result := MonitorsHaveDifferentGeometry(Mons);
end;

procedure BlendRoundedScrim(Bmp: TBitmap; const Box: TRect; Radius: Integer;
  Alpha: Byte);
var
  SrcPatch, OutPatch: TBitmap;
  IntfImg: TLazIntfImage;
  ClipBox: TRect;
  PatchW, PatchH, PX, PY, X, Y, DX, DY: Integer;
  InCorner, Inside: Boolean;
  A, InvA: Double;
  C: TFPColor;
  BgR, BgG, BgB: Word;
  BorderFactor: Double;
begin
  if (Bmp = nil) or (Bmp.Width <= 0) or (Bmp.Height <= 0) or (Alpha = 0) then Exit;
  if (Box.Right <= Box.Left) or (Box.Bottom <= Box.Top) then Exit;

  ClipBox.Left := Max(0, Box.Left);
  ClipBox.Top := Max(0, Box.Top);
  ClipBox.Right := Min(Bmp.Width, Box.Right);
  ClipBox.Bottom := Min(Bmp.Height, Box.Bottom);
  PatchW := ClipBox.Right - ClipBox.Left;
  PatchH := ClipBox.Bottom - ClipBox.Top;
  if (PatchW <= 0) or (PatchH <= 0) then Exit;

  Radius := Max(0, Min(Radius, Min((Box.Right - Box.Left) div 2, (Box.Bottom - Box.Top) div 2)));

  SrcPatch := TBitmap.Create;
  OutPatch := TBitmap.Create;
  IntfImg := nil;
  try
    SrcPatch.PixelFormat := pf24bit;
    SrcPatch.SetSize(PatchW, PatchH);
    SrcPatch.Canvas.CopyRect(Rect(0, 0, PatchW, PatchH), Bmp.Canvas, ClipBox);

    IntfImg := SrcPatch.CreateIntfImage;
    if (IntfImg = nil) or (IntfImg.Width <= 0) or (IntfImg.Height <= 0) then Exit;

    A := Alpha / 255.0;
    InvA := 1.0 - A;
    BgR := Round(10 * 257);
    BgG := Round(14 * 257);
    BgB := Round(22 * 257);

    for PY := 0 to Min(PatchH, IntfImg.Height) - 1 do
    begin
      Y := ClipBox.Top + PY;
      for PX := 0 to Min(PatchW, IntfImg.Width) - 1 do
      begin
        X := ClipBox.Left + PX;
        Inside := True;
        InCorner := False;
        DX := 0;
        DY := 0;

        if (X < Box.Left + Radius) and (Y < Box.Top + Radius) then
        begin
          InCorner := True;
          DX := (Box.Left + Radius) - X;
          DY := (Box.Top + Radius) - Y;
        end
        else if (X >= Box.Right - Radius) and (Y < Box.Top + Radius) then
        begin
          InCorner := True;
          DX := X - (Box.Right - Radius - 1);
          DY := (Box.Top + Radius) - Y;
        end
        else if (X < Box.Left + Radius) and (Y >= Box.Bottom - Radius) then
        begin
          InCorner := True;
          DX := (Box.Left + Radius) - X;
          DY := Y - (Box.Bottom - Radius - 1);
        end
        else if (X >= Box.Right - Radius) and (Y >= Box.Bottom - Radius) then
        begin
          InCorner := True;
          DX := X - (Box.Right - Radius - 1);
          DY := Y - (Box.Bottom - Radius - 1);
        end;

        if InCorner and (Sqr(DX) + Sqr(DY) > Sqr(Radius)) then
          Inside := False;

        if Inside then
        begin
          C := IntfImg.Colors[PX, PY];
          C.Red := EnsureRange(Round(C.Red * InvA + BgR * A), 0, 65535);
          C.Green := EnsureRange(Round(C.Green * InvA + BgG * A), 0, 65535);
          C.Blue := EnsureRange(Round(C.Blue * InvA + BgB * A), 0, 65535);

          // Subtle 1px light edge highlight for glass contrast
          if (X = Box.Left) or (X = Box.Right - 1) or (Y = Box.Top) or (Y = Box.Bottom - 1) then
          begin
            BorderFactor := 0.14;
            C.Red := EnsureRange(Round(C.Red * (1 - BorderFactor) + 65535 * BorderFactor), 0, 65535);
            C.Green := EnsureRange(Round(C.Green * (1 - BorderFactor) + 65535 * BorderFactor), 0, 65535);
            C.Blue := EnsureRange(Round(C.Blue * (1 - BorderFactor) + 65535 * BorderFactor), 0, 65535);
          end;

          IntfImg.Colors[PX, PY] := C;
        end;
      end;
    end;

    // Load into OutPatch (whose Canvas was never opened, avoiding Qt5/Qt6 active QPainter crash)
    OutPatch.PixelFormat := pf24bit;
    OutPatch.SetSize(PatchW, PatchH);
    OutPatch.LoadFromIntfImage(IntfImg);
    Bmp.Canvas.Draw(ClipBox.Left, ClipBox.Top, OutPatch);
  finally
    IntfImg.Free;
    OutPatch.Free;
    SrcPatch.Free;
  end;
end;

function LoadPictureSafe(Pic: TPicture; const FileName: string): Boolean;
var
  Fmt: TDetectedImageFormat;
  Ext: string;
  FS: TFileStream;
begin
  Result := False;
  Fmt := DetectImageFormat(FileName);
  Ext := ImageFormatToExt(Fmt);
  if Ext = '' then Exit;

  FS := nil;
  try
    FS := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    Pic.LoadFromStreamWithFileExt(FS, Ext);
    Result := (Pic.Width > 0) and (Pic.Height > 0);
  except
    Result := False;
  end;
  FS.Free;
end;

var
  GLocalizedDateInitialized: Boolean = False;

procedure EnsureLocalizedDateNames;
var
  Loc: string;
begin
  if GLocalizedDateInitialized then Exit;
  GLocalizedDateInitialized := True;

  Loc := LowerCase(Trim(GetEnvironmentVariable('LC_ALL')));
  if Loc = '' then Loc := LowerCase(Trim(GetEnvironmentVariable('LC_TIME')));
  if Loc = '' then Loc := LowerCase(Trim(GetEnvironmentVariable('LANG')));

  if (Copy(Loc, 1, 2) = 'it') and (DefaultFormatSettings.LongDayNames[2] = 'Monday') then
  begin
    DefaultFormatSettings.ShortDayNames[1] := 'dom';
    DefaultFormatSettings.ShortDayNames[2] := 'lun';
    DefaultFormatSettings.ShortDayNames[3] := 'mar';
    DefaultFormatSettings.ShortDayNames[4] := 'mer';
    DefaultFormatSettings.ShortDayNames[5] := 'gio';
    DefaultFormatSettings.ShortDayNames[6] := 'ven';
    DefaultFormatSettings.ShortDayNames[7] := 'sab';

    DefaultFormatSettings.LongDayNames[1] := 'domenica';
    DefaultFormatSettings.LongDayNames[2] := 'lunedì';
    DefaultFormatSettings.LongDayNames[3] := 'martedì';
    DefaultFormatSettings.LongDayNames[4] := 'mercoledì';
    DefaultFormatSettings.LongDayNames[5] := 'giovedì';
    DefaultFormatSettings.LongDayNames[6] := 'venerdì';
    DefaultFormatSettings.LongDayNames[7] := 'sabato';

    DefaultFormatSettings.ShortMonthNames[1] := 'gen';
    DefaultFormatSettings.ShortMonthNames[2] := 'feb';
    DefaultFormatSettings.ShortMonthNames[3] := 'mar';
    DefaultFormatSettings.ShortMonthNames[4] := 'apr';
    DefaultFormatSettings.ShortMonthNames[5] := 'mag';
    DefaultFormatSettings.ShortMonthNames[6] := 'giu';
    DefaultFormatSettings.ShortMonthNames[7] := 'lug';
    DefaultFormatSettings.ShortMonthNames[8] := 'ago';
    DefaultFormatSettings.ShortMonthNames[9] := 'set';
    DefaultFormatSettings.ShortMonthNames[10] := 'ott';
    DefaultFormatSettings.ShortMonthNames[11] := 'nov';
    DefaultFormatSettings.ShortMonthNames[12] := 'dic';

    DefaultFormatSettings.LongMonthNames[1] := 'gennaio';
    DefaultFormatSettings.LongMonthNames[2] := 'febbraio';
    DefaultFormatSettings.LongMonthNames[3] := 'marzo';
    DefaultFormatSettings.LongMonthNames[4] := 'aprile';
    DefaultFormatSettings.LongMonthNames[5] := 'maggio';
    DefaultFormatSettings.LongMonthNames[6] := 'giugno';
    DefaultFormatSettings.LongMonthNames[7] := 'luglio';
    DefaultFormatSettings.LongMonthNames[8] := 'agosto';
    DefaultFormatSettings.LongMonthNames[9] := 'settembre';
    DefaultFormatSettings.LongMonthNames[10] := 'ottobre';
    DefaultFormatSettings.LongMonthNames[11] := 'novembre';
    DefaultFormatSettings.LongMonthNames[12] := 'dicembre';
  end;
end;

procedure DrawOutlinedText(Canvas: TCanvas; X, Y: Integer; const Text: string;
  OutlineWidth: Integer; TextColor, OutlineColor: TColor);
var
  DX, DY, R2: Integer;
  PrevBrushStyle: TBrushStyle;
begin
  if (Canvas = nil) or (Text = '') then Exit;
  PrevBrushStyle := Canvas.Brush.Style;
  Canvas.Brush.Style := bsClear;
  try
    if OutlineWidth > 0 then
    begin
      Canvas.Font.Color := OutlineColor;
      if OutlineWidth = 1 then
        R2 := 2
      else
        R2 := Sqr(OutlineWidth);
      for DY := -OutlineWidth to OutlineWidth do
        for DX := -OutlineWidth to OutlineWidth do
        begin
          if (DX = 0) and (DY = 0) then Continue;
          if Sqr(DX) + Sqr(DY) <= R2 then
            Canvas.TextOut(X + DX, Y + DY, Text);
        end;
    end;
    Canvas.Font.Color := TextColor;
    Canvas.TextOut(X, Y, Text);
  finally
    Canvas.Brush.Style := PrevBrushStyle;
  end;
end;

function TruncateTextToWidth(Canvas: TCanvas; const Text: string;
  MaxW: Integer): string;
var
  Len: Integer;
  Candidate: string;
begin
  if (Canvas = nil) or (MaxW <= 12) or (Canvas.TextWidth(Text) <= MaxW) then
    Exit(Text);

  Len := UTF8Length(Text);
  while Len > 1 do
  begin
    Dec(Len);
    Candidate := UTF8Copy(Text, 1, Len) + '...';
    if Canvas.TextWidth(Candidate) <= MaxW then
      Exit(Candidate);
  end;
  Result := '...';
end;

function SaveBitmapFastPNG(Bmp: TBitmap; const DestPath: string): Boolean;
var
  IntfImg: TLazIntfImage;
  Writer: TFPWriterPNG;
begin
  Result := False;
  IntfImg := Bmp.CreateIntfImage;
  Writer := TFPWriterPNG.Create;
  try
    Writer.CompressionLevel := clfastest;
    Writer.UseAlpha := False;
    try
      IntfImg.SaveToFile(DestPath, Writer);
      Result := True;
    except
      Result := False;
    end;
  finally
    Writer.Free;
    IntfImg.Free;
  end;
end;

procedure GetTargetScreenSize(out TargetW, TargetH: Integer);
var
  Mons: TDisplayMonitorArray;
  I: Integer;
begin
  TargetW := 0;
  TargetH := 0;
  GetDisplayMonitors(Mons);
  for I := 0 to High(Mons) do
    if Mons[I].Primary then
    begin
      TargetW := Mons[I].Width;
      TargetH := Mons[I].Height;
      Break;
    end;
  if ((TargetW <= 0) or (TargetH <= 0)) and (Length(Mons) > 0) then
  begin
    TargetW := Mons[0].Width;
    TargetH := Mons[0].Height;
  end;
  if (TargetW <= 0) or (TargetH <= 0) then
  begin
    TargetW := 1920;
    TargetH := 1080;
  end;
  TargetW := Max(640, TargetW);
  TargetH := Max(480, TargetH);
end;

function ResampleIntfRect(IntfSrc: TLazIntfImage; const SrcRect: TRect;
  IntfDst: TLazIntfImage; const DestRect: TRect): Boolean;
var
  BPP, BytesPP, DstW, DstH, CropW, CropH, SrcX0, SrcY0, DstX0, DstY0: Integer;
  X, Y, SX, SY, SX0, SX1, SY0, SY1, Fx, Fy, InvFx, InvFy: Integer;
  ScaleX, ScaleY, PosX, PosY: Int64;
  Row0, Row1, DstRow, SrcRow, P00, P10, P01, P11, PD, PS: PByte;
  SrcXMap, SrcFxMap, XStartMap, XEndMap: array of Integer;
  W00, W10, W01, W11, C, Samples: Integer;
  SumC: array[0..3] of Int64;
  UseAreaBox: Boolean;
begin
  Result := False;
  if (IntfSrc = nil) or (IntfDst = nil) then Exit;
  if (IntfSrc.Width <= 0) or (IntfSrc.Height <= 0) or
     (IntfDst.Width <= 0) or (IntfDst.Height <= 0) then Exit;

  BPP := IntfSrc.DataDescription.BitsPerPixel;
  if (BPP <> IntfDst.DataDescription.BitsPerPixel) or ((BPP <> 24) and (BPP <> 32)) then
    Exit;
  if (IntfSrc.GetDataLineStart(0) = nil) or (IntfDst.GetDataLineStart(0) = nil) then
    Exit;

  DstX0 := EnsureRange(DestRect.Left, 0, IntfDst.Width - 1);
  DstY0 := EnsureRange(DestRect.Top, 0, IntfDst.Height - 1);
  DstW := Min(DestRect.Right, IntfDst.Width) - DstX0;
  DstH := Min(DestRect.Bottom, IntfDst.Height) - DstY0;

  SrcX0 := EnsureRange(SrcRect.Left, 0, IntfSrc.Width - 1);
  SrcY0 := EnsureRange(SrcRect.Top, 0, IntfSrc.Height - 1);
  CropW := Min(SrcRect.Right, IntfSrc.Width) - SrcX0;
  CropH := Min(SrcRect.Bottom, IntfSrc.Height) - SrcY0;

  if (DstW <= 0) or (DstH <= 0) or (CropW <= 0) or (CropH <= 0) then Exit;

  BytesPP := BPP div 8;
  // Area/box-filter downsampling eliminates aliasing/shimmering on large 4K/DSLR photos
  UseAreaBox := (CropW * 2 > DstW * 3) or (CropH * 2 > DstH * 3);

  if UseAreaBox then
  begin
    SetLength(XStartMap, DstW);
    SetLength(XEndMap, DstW);
    for X := 0 to DstW - 1 do
    begin
      SX0 := SrcX0 + Integer((Int64(X) * CropW) div DstW);
      SX1 := SrcX0 + Integer((Int64(X + 1) * CropW) div DstW) - 1;
      if SX1 < SX0 then SX1 := SX0;
      if SX0 >= IntfSrc.Width then SX0 := IntfSrc.Width - 1;
      if SX1 >= IntfSrc.Width then SX1 := IntfSrc.Width - 1;
      XStartMap[X] := SX0;
      XEndMap[X] := SX1;
    end;

    for Y := 0 to DstH - 1 do
    begin
      SY0 := SrcY0 + Integer((Int64(Y) * CropH) div DstH);
      SY1 := SrcY0 + Integer((Int64(Y + 1) * CropH) div DstH) - 1;
      if SY1 < SY0 then SY1 := SY0;
      if SY0 >= IntfSrc.Height then SY0 := IntfSrc.Height - 1;
      if SY1 >= IntfSrc.Height then SY1 := IntfSrc.Height - 1;

      DstRow := PByte(IntfDst.GetDataLineStart(DstY0 + Y));
      if DstRow = nil then Exit;

      for X := 0 to DstW - 1 do
      begin
        SX0 := XStartMap[X];
        SX1 := XEndMap[X];
        for C := 0 to BytesPP - 1 do SumC[C] := 0;
        Samples := 0;

        for SY := SY0 to SY1 do
        begin
          SrcRow := PByte(IntfSrc.GetDataLineStart(SY));
          if SrcRow = nil then Continue;
          PS := SrcRow + SX0 * BytesPP;
          for SX := SX0 to SX1 do
          begin
            for C := 0 to BytesPP - 1 do
              Inc(SumC[C], PS[C]);
            Inc(PS, BytesPP);
            Inc(Samples);
          end;
        end;

        PD := DstRow + (DstX0 + X) * BytesPP;
        if Samples > 0 then
          for C := 0 to BytesPP - 1 do
            PD[C] := Byte((SumC[C] + (Samples shr 1)) div Samples);
      end;
    end;

    Result := True;
    Exit;
  end;

  // High-precision bilinear interpolation for upscaling or near-1:1 sizing
  if DstW > 1 then
    ScaleX := (Int64(CropW - 1) shl 16) div (DstW - 1)
  else
    ScaleX := 0;
  if DstH > 1 then
    ScaleY := (Int64(CropH - 1) shl 16) div (DstH - 1)
  else
    ScaleY := 0;

  SetLength(SrcXMap, DstW);
  SetLength(SrcFxMap, DstW);
  PosX := 0;
  for X := 0 to DstW - 1 do
  begin
    SX0 := SrcX0 + Integer(PosX shr 16);
    if SX0 >= IntfSrc.Width - 1 then
    begin
      SX0 := IntfSrc.Width - 1;
      SrcFxMap[X] := 0;
    end
    else
      SrcFxMap[X] := Integer(PosX and $FFFF) shr 8;
    SrcXMap[X] := SX0 * BytesPP;
    Inc(PosX, ScaleX);
  end;

  PosY := 0;
  for Y := 0 to DstH - 1 do
  begin
    SY0 := SrcY0 + Integer(PosY shr 16);
    if SY0 >= IntfSrc.Height - 1 then
    begin
      SY0 := IntfSrc.Height - 1;
      SY1 := SY0;
      Fy := 0;
    end
    else
    begin
      SY1 := SY0 + 1;
      Fy := Integer(PosY and $FFFF) shr 8;
    end;
    InvFy := 256 - Fy;

    Row0 := PByte(IntfSrc.GetDataLineStart(SY0));
    Row1 := PByte(IntfSrc.GetDataLineStart(SY1));
    DstRow := PByte(IntfDst.GetDataLineStart(DstY0 + Y));
    if (Row0 = nil) or (Row1 = nil) or (DstRow = nil) then Exit;

    for X := 0 to DstW - 1 do
    begin
      Fx := SrcFxMap[X];
      InvFx := 256 - Fx;
      W00 := InvFx * InvFy;
      W10 := Fx * InvFy;
      W01 := InvFx * Fy;
      W11 := Fx * Fy;

      SX0 := SrcXMap[X];
      if Fx = 0 then
        SX1 := SX0
      else
        SX1 := SX0 + BytesPP;

      P00 := Row0 + SX0;
      P10 := Row0 + SX1;
      P01 := Row1 + SX0;
      P11 := Row1 + SX1;
      PD := DstRow + (DstX0 + X) * BytesPP;

      for C := 0 to BytesPP - 1 do
        PD[C] := Byte((Integer(P00[C]) * W00 + Integer(P10[C]) * W10 +
                       Integer(P01[C]) * W01 + Integer(P11[C]) * W11 + 32768) shr 16);
    end;

    Inc(PosY, ScaleY);
  end;

  Result := True;
end;

procedure ApplyFastBoxBlurAndDim(IntfImg: TLazIntfImage; Radius, Passes: Integer;
  DimScale256: Integer);
var
  W, H, BPP, BytesPP, Pass, X, Y, K, C, WinSize, Idx: Integer;
  TmpBuf: array of Byte;
  RowPtr, POut: PByte;
  SumC: array[0..3] of Integer;
  AddX, RemX, AddY, RemY: Integer;
begin
  if (IntfImg = nil) or (IntfImg.Width <= 1) or (IntfImg.Height <= 1) then Exit;
  BPP := IntfImg.DataDescription.BitsPerPixel;
  if (BPP <> 24) and (BPP <> 32) then Exit;
  if IntfImg.GetDataLineStart(0) = nil then Exit;

  W := IntfImg.Width;
  H := IntfImg.Height;
  BytesPP := BPP div 8;
  Radius := EnsureRange(Radius, 1, Min(24, Min(W, H) div 2));
  WinSize := Radius * 2 + 1;
  SetLength(TmpBuf, W * H * BytesPP);

  for Pass := 1 to Passes do
  begin
    // Horizontal pass -> TmpBuf
    for Y := 0 to H - 1 do
    begin
      RowPtr := PByte(IntfImg.GetDataLineStart(Y));
      if RowPtr = nil then Exit;
      for C := 0 to BytesPP - 1 do SumC[C] := 0;
      for K := -Radius to Radius do
      begin
        Idx := EnsureRange(K, 0, W - 1) * BytesPP;
        for C := 0 to BytesPP - 1 do Inc(SumC[C], RowPtr[Idx + C]);
      end;

      for X := 0 to W - 1 do
      begin
        POut := @TmpBuf[(Y * W + X) * BytesPP];
        for C := 0 to BytesPP - 1 do
          POut[C] := Byte(SumC[C] div WinSize);
        RemX := EnsureRange(X - Radius, 0, W - 1) * BytesPP;
        AddX := EnsureRange(X + Radius + 1, 0, W - 1) * BytesPP;
        for C := 0 to BytesPP - 1 do
          SumC[C] := SumC[C] - RowPtr[RemX + C] + RowPtr[AddX + C];
      end;
    end;

    // Vertical pass -> IntfImg
    for X := 0 to W - 1 do
    begin
      for C := 0 to BytesPP - 1 do SumC[C] := 0;
      for K := -Radius to Radius do
      begin
        Idx := (EnsureRange(K, 0, H - 1) * W + X) * BytesPP;
        for C := 0 to BytesPP - 1 do Inc(SumC[C], TmpBuf[Idx + C]);
      end;

      for Y := 0 to H - 1 do
      begin
        RowPtr := PByte(IntfImg.GetDataLineStart(Y));
        if RowPtr = nil then Exit;
        POut := RowPtr + X * BytesPP;
        for C := 0 to BytesPP - 1 do
          POut[C] := Byte(SumC[C] div WinSize);
        RemY := (EnsureRange(Y - Radius, 0, H - 1) * W + X) * BytesPP;
        AddY := (EnsureRange(Y + Radius + 1, 0, H - 1) * W + X) * BytesPP;
        for C := 0 to BytesPP - 1 do
          SumC[C] := SumC[C] - TmpBuf[RemY + C] + TmpBuf[AddY + C];
      end;
    end;
  end;

  // Dim blurred backdrop for clean foreground contrast
  if (DimScale256 > 0) and (DimScale256 < 256) then
  begin
    for Y := 0 to H - 1 do
    begin
      RowPtr := PByte(IntfImg.GetDataLineStart(Y));
      if RowPtr = nil then Continue;
      for X := 0 to W - 1 do
      begin
        POut := RowPtr + X * BytesPP;
        for C := 0 to Min(2, BytesPP - 1) do
          POut[C] := Byte((Integer(POut[C]) * DimScale256) shr 8);
      end;
    end;
  end;
end;

procedure ClearIntfToBlack(IntfDst: TLazIntfImage);
var
  BPP, BytesPP, Y, X: Integer;
  RowPtr, P: PByte;
begin
  if (IntfDst = nil) or (IntfDst.Width <= 0) or (IntfDst.Height <= 0) then Exit;
  BPP := IntfDst.DataDescription.BitsPerPixel;
  if (BPP <> 24) and (BPP <> 32) then Exit;
  BytesPP := BPP div 8;
  for Y := 0 to IntfDst.Height - 1 do
  begin
    RowPtr := PByte(IntfDst.GetDataLineStart(Y));
    if RowPtr = nil then Continue;
    FillChar(RowPtr^, IntfDst.Width * BytesPP, 0);
    if BytesPP = 4 then
    begin
      P := RowPtr + 3;
      for X := 0 to IntfDst.Width - 1 do
      begin
        P^ := 255;
        Inc(P, 4);
      end;
    end;
  end;
end;

function ImageMatchesOrientation(ImgW, ImgH: Integer; WantPortrait: Boolean): Boolean;
begin
  if (ImgW <= 0) or (ImgH <= 0) then Exit(False);
  if WantPortrait then
    Result := ImgH > ImgW
  else
    Result := ImgW >= ImgH;
end;

function TryReadImageDimensionsFast(const FilePath: string; out ImgW, ImgH: Integer): Boolean;
var
  FS: TFileStream;
  Buf: array[0..31] of Byte;
  B: array[0..1] of Byte;
  SegBuf: array[0..6] of Byte;
  ReadN, Marker, SegLen, PosOff: Integer;
  RawH: LongInt;
  ChunkId: string;
  Bits: LongWord;
begin
  Result := False;
  ImgW := 0;
  ImgH := 0;
  if (Trim(FilePath) = '') or (not FileExists(FilePath)) then Exit;

  try
    FS := TFileStream.Create(FilePath, fmOpenRead or fmShareDenyNone);
    try
      if FS.Size < 24 then Exit;
      FillChar(Buf, SizeOf(Buf), 0);
      ReadN := FS.Read(Buf, SizeOf(Buf));
      if ReadN < 24 then Exit;

      // PNG: 89 50 4E 47 0D 0A 1A 0A, IHDR width@16..19, height@20..23 (big-endian)
      if (Buf[0] = $89) and (Buf[1] = $50) and (Buf[2] = $4E) and (Buf[3] = $47) and
         (Buf[4] = $0D) and (Buf[5] = $0A) and (Buf[6] = $1A) and (Buf[7] = $0A) then
      begin
        ImgW := (Integer(Buf[16]) shl 24) or (Integer(Buf[17]) shl 16) or
                (Integer(Buf[18]) shl 8) or Integer(Buf[19]);
        ImgH := (Integer(Buf[20]) shl 24) or (Integer(Buf[21]) shl 16) or
                (Integer(Buf[22]) shl 8) or Integer(Buf[23]);
        Result := (ImgW > 0) and (ImgH > 0);
        Exit;
      end;

      // BMP: 'BM', width@18..21, height@22..25 (little-endian, height can be negative)
      if (Buf[0] = $42) and (Buf[1] = $4D) and (ReadN >= 26) then
      begin
        ImgW := Integer(Buf[18]) or (Integer(Buf[19]) shl 8) or
                (Integer(Buf[20]) shl 16) or (Integer(Buf[21]) shl 24);
        RawH := LongInt(Buf[22]) or (LongInt(Buf[23]) shl 8) or
                (LongInt(Buf[24]) shl 16) or (LongInt(Buf[25]) shl 24);
        ImgH := Abs(RawH);
        Result := (ImgW > 0) and (ImgH > 0);
        Exit;
      end;

      // WebP: 'RIFF'....'WEBP' + 'VP8X' / 'VP8L' / 'VP8 '
      if (ReadN >= 30) and
         (Buf[0] = Ord('R')) and (Buf[1] = Ord('I')) and (Buf[2] = Ord('F')) and (Buf[3] = Ord('F')) and
         (Buf[8] = Ord('W')) and (Buf[9] = Ord('E')) and (Buf[10] = Ord('B')) and (Buf[11] = Ord('P')) then
      begin
        ChunkId := Chr(Buf[12]) + Chr(Buf[13]) + Chr(Buf[14]) + Chr(Buf[15]);
        if ChunkId = 'VP8X' then
        begin
          ImgW := 1 + (Integer(Buf[24]) or (Integer(Buf[25]) shl 8) or (Integer(Buf[26]) shl 16));
          ImgH := 1 + (Integer(Buf[27]) or (Integer(Buf[28]) shl 8) or (Integer(Buf[29]) shl 16));
          Result := (ImgW > 0) and (ImgH > 0);
          Exit;
        end
        else if (ChunkId = 'VP8L') and (Buf[20] = $2F) then
        begin
          Bits := LongWord(Buf[21]) or (LongWord(Buf[22]) shl 8) or
                  (LongWord(Buf[23]) shl 16) or (LongWord(Buf[24]) shl 24);
          ImgW := 1 + Integer(Bits and $3FFF);
          ImgH := 1 + Integer((Bits shr 14) and $3FFF);
          Result := (ImgW > 0) and (ImgH > 0);
          Exit;
        end
        else if (ChunkId = 'VP8 ') and (Buf[23] = $9D) and (Buf[24] = $01) and (Buf[25] = $2A) then
        begin
          ImgW := (Integer(Buf[26]) or (Integer(Buf[27]) shl 8)) and $3FFF;
          ImgH := (Integer(Buf[28]) or (Integer(Buf[29]) shl 8)) and $3FFF;
          Result := (ImgW > 0) and (ImgH > 0);
          Exit;
        end;
      end;

      // JPEG: FF D8 -> scan markers until SOF0..SOF15 (except DHT C4, JPG C8, DAC CC)
      if (Buf[0] = $FF) and (Buf[1] = $D8) then
      begin
        FS.Position := 2;
        while FS.Position < FS.Size - 2 do
        begin
          if FS.Read(B[0], 1) <> 1 then Break;
          if B[0] <> $FF then Continue;
          repeat
            if FS.Read(B[0], 1) <> 1 then Exit;
          until B[0] <> $FF;
          Marker := B[0];

          // Standalone markers without length field
          if (Marker = $00) or (Marker = $01) or ((Marker >= $D0) and (Marker <= $D8)) then
            Continue;
          if (Marker = $D9) or (Marker = $DA) then
            Break; // EOI or SOS (past headers)

          if FS.Read(B, 2) <> 2 then Break;
          SegLen := (Integer(B[0]) shl 8) or Integer(B[1]);
          if SegLen < 2 then Break;

          if ((Marker >= $C0) and (Marker <= $CF)) and
             (Marker <> $C4) and (Marker <> $C8) and (Marker <> $CC) then
          begin
            if (SegLen >= 7) and (FS.Read(SegBuf, 5) = 5) then
            begin
              ImgH := (Integer(SegBuf[1]) shl 8) or Integer(SegBuf[2]);
              ImgW := (Integer(SegBuf[3]) shl 8) or Integer(SegBuf[4]);
              Result := (ImgW > 0) and (ImgH > 0);
            end;
            Exit;
          end;

          PosOff := SegLen - 2;
          if FS.Position + PosOff >= FS.Size then Break;
          FS.Seek(PosOff, soCurrent);
        end;
      end;
    finally
      FS.Free;
    end;
  except
    Result := False;
  end;
end;

function CreateScreenFittedBitmapForSize(Pic: TPicture; TargetPF: TPixelFormat;
  TargetW, TargetH: Integer; FitMode: TWallpaperFitMode;
  AutoBlurOnOrientationMismatch: Boolean): TBitmap;
var
  SrcW, SrcH, CropX, CropY, CropW, CropH: Integer;
  FitW, FitH, FitX, FitY, BlurW, BlurH: Integer;
  SrcAspect, TargetAspect, AspectRatioDiff: Double;
  SrcRect, DestRect, CoverSrcRect: TRect;
  SrcBmp, BlurBmp: TBitmap;
  IntfSrc, IntfDst, IntfBlur: TLazIntfImage;
  EffMode: TWallpaperFitMode;
  RenderedDirect: Boolean;
begin
  TargetW := Max(1, TargetW);
  TargetH := Max(1, TargetH);
  SrcW := Max(1, Pic.Width);
  SrcH := Max(1, Pic.Height);

  Result := TBitmap.Create;
  Result.PixelFormat := TargetPF;
  Result.SetSize(TargetW, TargetH);

  if (SrcW = TargetW) and (SrcH = TargetH) then
  begin
    Result.Canvas.Draw(0, 0, Pic.Graphic);
    Exit;
  end;

  SrcAspect := SrcW / SrcH;
  TargetAspect := TargetW / TargetH;
  if SrcAspect > TargetAspect then
    AspectRatioDiff := SrcAspect / TargetAspect
  else
    AspectRatioDiff := TargetAspect / SrcAspect;

  EffMode := FitMode;
  if AutoBlurOnOrientationMismatch and (EffMode in [wfSmartAuto, wfCover]) and
     ((SrcW >= SrcH) <> (TargetW >= TargetH)) then
  begin
    // Orientation fallback (e.g. only landscape images available for a portrait screen):
    // always render with uncropped Blur Fill instead of harsh cropping.
    EffMode := wfFitBlur;
  end
  else if EffMode = wfSmartAuto then
  begin
    // Fill cleanly when aspect ratio is close (<= 28% difference, e.g. 16:10 / 3:2 on 16:9);
    // switch automatically to uncropped blurred-backdrop fit for portrait/ultrawide mismatches.
    if AspectRatioDiff <= 1.28 then
      EffMode := wfCover
    else
      EffMode := wfFitBlur;
  end;

  // Compute cover source crop rect (used for wfCover and for wfFitBlur backdrop)
  if SrcAspect > TargetAspect then
  begin
    CropH := SrcH;
    CropW := EnsureRange(Round(SrcH * TargetAspect), 1, SrcW);
    CropX := (SrcW - CropW) div 2;
    CropY := 0;
  end
  else
  begin
    CropW := SrcW;
    CropH := EnsureRange(Round(SrcW / TargetAspect), 1, SrcH);
    CropX := 0;
    CropY := (SrcH - CropH) div 2;
  end;
  CoverSrcRect := Rect(CropX, CropY, CropX + CropW, CropY + CropH);

  // Compute contain destination rect (used for wfFitBlur / wfFitBars)
  if SrcAspect > TargetAspect then
  begin
    FitW := TargetW;
    FitH := EnsureRange(Round(TargetW / SrcAspect), 1, TargetH);
    FitX := 0;
    FitY := (TargetH - FitH) div 2;
  end
  else
  begin
    FitH := TargetH;
    FitW := EnsureRange(Round(TargetH * SrcAspect), 1, TargetW);
    FitX := (TargetW - FitW) div 2;
    FitY := 0;
  end;

  SrcBmp := TBitmap.Create;
  try
    SrcBmp.PixelFormat := TargetPF;
    SrcBmp.SetSize(SrcW, SrcH);
    SrcBmp.Canvas.Brush.Color := clBlack;
    SrcBmp.Canvas.FillRect(0, 0, SrcW, SrcH);
    SrcBmp.Canvas.Draw(0, 0, Pic.Graphic);

    // Render directly into IntfDst WITHOUT opening Result.Canvas first (Qt5/Qt6 safe!)
    RenderedDirect := False;
    IntfSrc := SrcBmp.CreateIntfImage;
    IntfDst := Result.CreateIntfImage;
    try
      if (IntfSrc <> nil) and (IntfDst <> nil) then
      begin
        case EffMode of
          wfStretch:
            begin
              SrcRect := Rect(0, 0, SrcW, SrcH);
              DestRect := Rect(0, 0, TargetW, TargetH);
              RenderedDirect := ResampleIntfRect(IntfSrc, SrcRect, IntfDst, DestRect);
            end;
          wfFitBars:
            begin
              ClearIntfToBlack(IntfDst);
              SrcRect := Rect(0, 0, SrcW, SrcH);
              DestRect := Rect(FitX, FitY, FitX + FitW, FitY + FitH);
              RenderedDirect := ResampleIntfRect(IntfSrc, SrcRect, IntfDst, DestRect);
            end;
          wfFitBlur:
            begin
              BlurW := EnsureRange(TargetW div 8, 96, 240);
              BlurH := EnsureRange(Round(BlurW / TargetAspect), 54, 180);
              BlurBmp := TBitmap.Create;
              IntfBlur := nil;
              try
                BlurBmp.PixelFormat := TargetPF;
                BlurBmp.SetSize(BlurW, BlurH);
                IntfBlur := BlurBmp.CreateIntfImage;
                if (IntfBlur <> nil) and
                   ResampleIntfRect(IntfSrc, CoverSrcRect, IntfBlur, Rect(0, 0, BlurW, BlurH)) then
                begin
                  ApplyFastBoxBlurAndDim(IntfBlur, Max(4, Min(BlurW, BlurH) div 16), 3, 145);
                  ResampleIntfRect(IntfBlur, Rect(0, 0, BlurW, BlurH), IntfDst, Rect(0, 0, TargetW, TargetH));
                end
                else
                  ClearIntfToBlack(IntfDst);
              finally
                IntfBlur.Free;
                BlurBmp.Free;
              end;
              SrcRect := Rect(0, 0, SrcW, SrcH);
              DestRect := Rect(FitX, FitY, FitX + FitW, FitY + FitH);
              RenderedDirect := ResampleIntfRect(IntfSrc, SrcRect, IntfDst, DestRect);
            end;
        else
          begin
            // wfCover
            DestRect := Rect(0, 0, TargetW, TargetH);
            RenderedDirect := ResampleIntfRect(IntfSrc, CoverSrcRect, IntfDst, DestRect);
          end;
        end;

        if RenderedDirect then
          Result.LoadFromIntfImage(IntfDst);
      end;
    finally
      IntfDst.Free;
      IntfSrc.Free;
    end;

    if not RenderedDirect then
    begin
      Result.Canvas.Brush.Color := clBlack;
      Result.Canvas.FillRect(0, 0, TargetW, TargetH);
      {$IFDEF WINDOWS}
      SetStretchBltMode(Result.Canvas.Handle, HALFTONE);
      SetBrushOrgEx(Result.Canvas.Handle, 0, 0, nil);
      {$ENDIF}
      if EffMode in [wfFitBars, wfFitBlur] then
        Result.Canvas.CopyRect(Rect(FitX, FitY, FitX + FitW, FitY + FitH),
          SrcBmp.Canvas, Rect(0, 0, SrcW, SrcH))
      else if EffMode = wfStretch then
        Result.Canvas.CopyRect(Rect(0, 0, TargetW, TargetH),
          SrcBmp.Canvas, Rect(0, 0, SrcW, SrcH))
      else
        Result.Canvas.CopyRect(Rect(0, 0, TargetW, TargetH),
          SrcBmp.Canvas, CoverSrcRect);
    end;
  finally
    SrcBmp.Free;
  end;
end;

procedure RenderClockOverlayOnBitmap(Bmp: TBitmap; Config: TWallCycleConfig;
  const MonRect: TRect; out ClockBox: TRect);
var
  TimeStr, DateStr, TimeFmt, TimeFontName, DateFontName: string;
  NowDT: TDateTime;
  TimeSize, DateSize: TSize;
  PadX, PadY, GapY, BoxW, BoxH, BoxX, BoxY, MarginX, MarginY, RefSize: Integer;
  TimeOutlineW, DateOutlineW, TimeX, DateX: Integer;
  AlignRight, TransparentBg: Boolean;
  BoxRect: TRect;
begin
  ClockBox := Rect(0, 0, 0, 0);
  if (Bmp = nil) or (Config = nil) or (not Config.OverlayEnabled) then Exit;
  if (MonRect.Right <= MonRect.Left) or (MonRect.Bottom <= MonRect.Top) then Exit;

  EnsureLocalizedDateNames;
  NowDT := Now;
  TimeFmt := Trim(Config.OverlayTimeFormat);
  if TimeFmt = '' then TimeFmt := 'hh:nn';
  if Config.OverlayShowSeconds and (Pos('ss', LowerCase(TimeFmt)) = 0) then
    TimeFmt := TimeFmt + ':ss';

  try
    TimeStr := FormatDateTime(TimeFmt, NowDT);
  except
    TimeStr := FormatDateTime('hh:nn', NowDT);
  end;
  try
    if Trim(Config.OverlayDateFormat) <> '' then
      DateStr := FormatDateTime(Config.OverlayDateFormat, NowDT)
    else
      DateStr := FormatDateTime('ddd dd mmm yyyy', NowDT);
  except
    DateStr := FormatDateTime('ddd dd mmm yyyy', NowDT);
  end;

  TimeOutlineW := Max(1, Round(Config.OverlayTimeFontSize * 0.04));
  DateOutlineW := Max(1, Round(Config.OverlayDateFontSize * 0.045));

  TimeFontName := Trim(Config.OverlayTimeFontName);
  if TimeFontName = '' then TimeFontName := 'Sans';
  DateFontName := Trim(Config.OverlayDateFontName);
  if DateFontName = '' then DateFontName := 'Sans';

  Bmp.Canvas.Font.Name := TimeFontName;
  {$IFDEF WINDOWS}
  Bmp.Canvas.Font.Quality := fqAntialiased;
  {$ENDIF}
  Bmp.Canvas.Font.Size := Max(10, Config.OverlayTimeFontSize);
  Bmp.Canvas.Font.Style := [fsBold];
  TimeSize := Bmp.Canvas.TextExtent(TimeStr);

  Bmp.Canvas.Font.Name := DateFontName;
  Bmp.Canvas.Font.Size := Max(8, Config.OverlayDateFontSize);
  Bmp.Canvas.Font.Style := [];
  DateSize := Bmp.Canvas.TextExtent(DateStr);

  RefSize := Max(Config.OverlayTimeFontSize, Config.OverlayDateFontSize);
  TransparentBg := Config.OverlayTransparentBg or (Config.OverlayBackdropOpacity = 0);
  if TransparentBg then
  begin
    PadX := Max(TimeOutlineW, DateOutlineW) + 2;
    PadY := Max(TimeOutlineW, DateOutlineW) + 2;
  end
  else
  begin
    PadX := Max(18, Round(RefSize * 0.65));
    PadY := Max(14, Round(RefSize * 0.45));
  end;

  GapY := Max(4, Round(RefSize * 0.14));
  MarginX := Max(0, Config.OverlayMarginX);
  MarginY := Max(0, Config.OverlayMarginY);

  BoxW := Max(TimeSize.cx, DateSize.cx) + PadX * 2;
  BoxH := TimeSize.cy + DateSize.cy + GapY + PadY * 2;

  case Config.OverlayCorner of
    ocTopLeft:
      begin
        BoxX := MonRect.Left + MarginX;
        BoxY := MonRect.Top + MarginY;
      end;
    ocTopRight:
      begin
        BoxX := MonRect.Right - BoxW - MarginX;
        BoxY := MonRect.Top + MarginY;
      end;
    ocBottomLeft:
      begin
        BoxX := MonRect.Left + MarginX;
        BoxY := MonRect.Bottom - BoxH - MarginY;
      end;
    ocBottomRight:
      begin
        BoxX := MonRect.Right - BoxW - MarginX;
        BoxY := MonRect.Bottom - BoxH - MarginY;
      end;
  end;

  BoxX := EnsureRange(BoxX, MonRect.Left, Max(MonRect.Left, MonRect.Right - BoxW));
  BoxY := EnsureRange(BoxY, MonRect.Top, Max(MonRect.Top, MonRect.Bottom - BoxH));
  BoxRect := Rect(BoxX, BoxY, BoxX + BoxW, BoxY + BoxH);
  ClockBox := BoxRect;

  if not TransparentBg then
    BlendRoundedScrim(Bmp, BoxRect, 14, Config.OverlayBackdropOpacity);

  AlignRight := Config.OverlayCorner in [ocTopRight, ocBottomRight];
  if AlignRight then
  begin
    TimeX := BoxX + BoxW - PadX - TimeSize.cx;
    DateX := BoxX + BoxW - PadX - DateSize.cx;
  end
  else
  begin
    TimeX := BoxX + PadX;
    DateX := BoxX + PadX;
  end;

  Bmp.Canvas.Font.Name := TimeFontName;
  Bmp.Canvas.Font.Size := Max(10, Config.OverlayTimeFontSize);
  Bmp.Canvas.Font.Style := [fsBold];
  DrawOutlinedText(
    Bmp.Canvas,
    TimeX,
    BoxY + PadY,
    TimeStr,
    TimeOutlineW,
    RGBToColor(255, 255, 255),
    RGBToColor(0, 0, 0)
  );

  Bmp.Canvas.Font.Name := DateFontName;
  Bmp.Canvas.Font.Size := Max(8, Config.OverlayDateFontSize);
  Bmp.Canvas.Font.Style := [];
  DrawOutlinedText(
    Bmp.Canvas,
    DateX,
    BoxY + PadY + TimeSize.cy + GapY,
    DateStr,
    DateOutlineW,
    RGBToColor(255, 255, 255),
    RGBToColor(0, 0, 0)
  );
end;

procedure WrapTextToWidth(Canvas: TCanvas; const Text: string;
  MaxWidthPx, MaxLines: Integer; OutLines: TStrings);
var
  Clean, WordStr, CurLine, Cand: string;
  I, Len, StartIdx: Integer;
  Truncated: Boolean;
begin
  OutLines.Clear;
  Clean := Trim(Text);
  if (Clean = '') or (MaxLines <= 0) or (MaxWidthPx <= 20) then Exit;

  CurLine := '';
  Truncated := False;
  Len := Length(Clean);
  I := 1;
  while I <= Len do
  begin
    while (I <= Len) and (Clean[I] in [' ', #9, #10, #13]) do Inc(I);
    if I > Len then Break;
    StartIdx := I;
    while (I <= Len) and (not (Clean[I] in [' ', #9, #10, #13])) do Inc(I);
    WordStr := Copy(Clean, StartIdx, I - StartIdx);

    if CurLine = '' then
      Cand := WordStr
    else
      Cand := CurLine + ' ' + WordStr;

    if Canvas.TextWidth(Cand) <= MaxWidthPx then
      CurLine := Cand
    else
    begin
      if CurLine <> '' then
      begin
        OutLines.Add(CurLine);
        if OutLines.Count >= MaxLines then
        begin
          Truncated := True;
          CurLine := '';
          Break;
        end;
        if Canvas.TextWidth(WordStr) <= MaxWidthPx then
          CurLine := WordStr
        else
          CurLine := TruncateTextToWidth(Canvas, WordStr, MaxWidthPx);
      end
      else
      begin
        OutLines.Add(TruncateTextToWidth(Canvas, WordStr, MaxWidthPx));
        if OutLines.Count >= MaxLines then
        begin
          Truncated := (I <= Len);
          CurLine := '';
          Break;
        end;
      end;
    end;
  end;

  if (CurLine <> '') and (OutLines.Count < MaxLines) then
    OutLines.Add(CurLine)
  else if CurLine <> '' then
    Truncated := True;

  if Truncated and (OutLines.Count > 0) then
  begin
    CurLine := TrimRight(OutLines[OutLines.Count - 1]);
    if (Length(CurLine) < 3) or (Copy(CurLine, Length(CurLine) - 2, 3) <> '...') then
    begin
      while (UTF8Length(CurLine) > 1) and (Canvas.TextWidth(CurLine + '...') > MaxWidthPx) do
        CurLine := TrimRight(UTF8Copy(CurLine, 1, UTF8Length(CurLine) - 1));
      CurLine := CurLine + '...';
      OutLines[OutLines.Count - 1] := CurLine;
    end;
  end;
end;

procedure RenderMetaOverlayOnBitmap(Bmp: TBitmap; const SourcePath: string;
  Config: TWallCycleConfig; const MonRect, ClockBox: TRect);
var
  Token, HeaderStr, FontName, DrawStr: string;
  Meta: TWallpaperMetaEntry;
  MetaCache: TWallpaperMetadataCache;
  TitleLines, DescLines, CreditLines: TStringList;
  MonW, MonH, MarginX, MarginY, FontSize, HeaderFontSize, TitleFontSize, CreditFontSize: Integer;
  OutlineW, PadX, PadY, RowGap, SectionGap, MaxAllowedW, InnerMaxW: Integer;
  HeaderSize: TSize;
  TitleLineH, DescLineH, CreditLineH, AvailH, MaxBoxH, UsedH, RemH, MaxDescLines: Integer;
  ContentW, LineW, BoxW, BoxH, BoxX, BoxY, CurY, I: Integer;
  TransparentBg: Boolean;
  BoxRect: TRect;
begin
  if (Bmp = nil) or (Config = nil) or (not Config.TagOverlayEnabled) then Exit;

  MonW := MonRect.Right - MonRect.Left;
  MonH := MonRect.Bottom - MonRect.Top;
  if (MonW < 360) or (MonH < 220) then Exit;

  if not ExtractOnlineTokenFromPath(SourcePath, Token) then Exit;
  if Pos('wh:', LowerCase(Token)) = 1 then Exit;

  MetaCache := GetWallpaperMetaCache;
  if MetaCache = nil then Exit;
  if not MetaCache.TryGetMeta(Token, Meta) then Exit;
  if (Trim(Meta.Title) = '') and (Trim(Meta.Description) = '') then Exit;

  TitleLines := TStringList.Create;
  DescLines := TStringList.Create;
  CreditLines := TStringList.Create;
  try
    FontName := Trim(Config.OverlayDateFontName);
    if FontName = '' then FontName := 'Sans';
    FontSize := EnsureRange(Config.TagOverlayFontSize, 8, 36);
    HeaderFontSize := Max(8, Round(FontSize * 0.86));
    TitleFontSize := Max(FontSize, Round(FontSize * 1.10));
    CreditFontSize := Max(8, Round(FontSize * 0.84));
    OutlineW := EnsureRange(Round(FontSize * 0.08), 1, 2);

    TransparentBg := Config.OverlayTransparentBg or (Config.OverlayBackdropOpacity = 0);
    if TransparentBg then
    begin
      PadX := OutlineW + 4;
      PadY := OutlineW + 4;
    end
    else
    begin
      PadX := Max(14, Round(FontSize * 1.1));
      PadY := Max(10, Round(FontSize * 0.85));
    end;

    RowGap := Max(3, Round(FontSize * 0.25));
    SectionGap := Max(6, Round(FontSize * 0.50));
    MarginX := Max(0, Config.TagOverlayMarginX);
    MarginY := Max(0, Config.TagOverlayMarginY);

    MaxAllowedW := EnsureRange(Config.TagOverlayWidthPx, 160,
      Min(1600, Max(160, MonW - MarginX * 2)));
    InnerMaxW := Max(100, MaxAllowedW - PadX * 2);

    HeaderStr := Trim(Meta.SourceLabel);
    if HeaderStr = '' then
    begin
      if Pos('bing:', Token) = 1 then HeaderStr := 'Bing POTD'
      else if Pos('bimg:', Token) = 1 then HeaderStr := 'Bimg.cc'
      else if Pos('apod:', Token) = 1 then HeaderStr := 'NASA APOD'
      else if Pos('natgeo:', Token) = 1 then HeaderStr := 'Nat Geo POTD'
      else if Pos('10wp:', Token) = 1 then HeaderStr := '10wallpaper.com'
      else HeaderStr := 'Wallpaper Info';
    end;
    if Trim(Meta.DateStr) <> '' then
      HeaderStr := HeaderStr + ' · ' + Trim(Meta.DateStr);

    Bmp.Canvas.Font.Name := FontName;
    {$IFDEF WINDOWS}
    Bmp.Canvas.Font.Quality := fqAntialiased;
    {$ENDIF}
    Bmp.Canvas.Font.Size := HeaderFontSize;
    Bmp.Canvas.Font.Style := [fsBold];
    HeaderSize := Bmp.Canvas.TextExtent(HeaderStr);
    ContentW := Min(InnerMaxW, HeaderSize.cx);

    // Measure & wrap Title
    Bmp.Canvas.Font.Size := TitleFontSize;
    Bmp.Canvas.Font.Style := [fsBold];
    TitleLineH := Max(14, Bmp.Canvas.TextHeight('Ag'));
    if Trim(Meta.Title) <> '' then
    begin
      WrapTextToWidth(Bmp.Canvas, Meta.Title, InnerMaxW, 3, TitleLines);
      for I := 0 to TitleLines.Count - 1 do
      begin
        LineW := Bmp.Canvas.TextWidth(TitleLines[I]);
        if LineW > ContentW then ContentW := Min(InnerMaxW, LineW);
      end;
    end;

    // Measure & wrap Credit
    Bmp.Canvas.Font.Size := CreditFontSize;
    Bmp.Canvas.Font.Style := [fsItalic];
    CreditLineH := Max(12, Bmp.Canvas.TextHeight('Ag'));
    if Trim(Meta.Credit) <> '' then
    begin
      WrapTextToWidth(Bmp.Canvas, Meta.Credit, InnerMaxW, 2, CreditLines);
      for I := 0 to CreditLines.Count - 1 do
      begin
        LineW := Bmp.Canvas.TextWidth(CreditLines[I]);
        if LineW > ContentW then ContentW := Min(InnerMaxW, LineW);
      end;
    end;

    // Compute remaining height budget for description body (cap at ~42% of monitor height)
    Bmp.Canvas.Font.Size := FontSize;
    Bmp.Canvas.Font.Style := [];
    DescLineH := Max(12, Bmp.Canvas.TextHeight('Ag'));

    AvailH := Max(120, MonH - MarginY * 2);
    MaxBoxH := Min(AvailH, Max(160, Round(MonH * 0.42)));
    UsedH := PadY * 2 + HeaderSize.cy;
    if TitleLines.Count > 0 then
      Inc(UsedH, SectionGap + TitleLines.Count * TitleLineH + Max(0, TitleLines.Count - 1) * RowGap);
    if CreditLines.Count > 0 then
      Inc(UsedH, SectionGap + CreditLines.Count * CreditLineH + Max(0, CreditLines.Count - 1) * RowGap);

    if Trim(Meta.Description) <> '' then
    begin
      RemH := Max(DescLineH * 2, MaxBoxH - UsedH - SectionGap);
      MaxDescLines := EnsureRange((RemH + RowGap) div Max(1, DescLineH + RowGap), 2, 14);
      WrapTextToWidth(Bmp.Canvas, Meta.Description, InnerMaxW, MaxDescLines, DescLines);
      for I := 0 to DescLines.Count - 1 do
      begin
        LineW := Bmp.Canvas.TextWidth(DescLines[I]);
        if LineW > ContentW then ContentW := Min(InnerMaxW, LineW);
      end;
    end;

    if (TitleLines.Count = 0) and (DescLines.Count = 0) then Exit;

    BoxW := Min(MaxAllowedW, ContentW + PadX * 2);
    BoxH := PadY * 2 + HeaderSize.cy;
    if TitleLines.Count > 0 then
      Inc(BoxH, SectionGap + TitleLines.Count * TitleLineH + Max(0, TitleLines.Count - 1) * RowGap);
    if DescLines.Count > 0 then
      Inc(BoxH, SectionGap + DescLines.Count * DescLineH + Max(0, DescLines.Count - 1) * RowGap);
    if CreditLines.Count > 0 then
      Inc(BoxH, SectionGap + CreditLines.Count * CreditLineH + Max(0, CreditLines.Count - 1) * RowGap);

    case Config.TagOverlayCorner of
      ocTopLeft:
        begin
          BoxX := MonRect.Left + MarginX;
          BoxY := MonRect.Top + MarginY;
        end;
      ocTopRight:
        begin
          BoxX := MonRect.Right - BoxW - MarginX;
          BoxY := MonRect.Top + MarginY;
        end;
      ocBottomLeft:
        begin
          BoxX := MonRect.Left + MarginX;
          BoxY := MonRect.Bottom - BoxH - MarginY;
        end;
      ocBottomRight:
        begin
          BoxX := MonRect.Right - BoxW - MarginX;
          BoxY := MonRect.Bottom - BoxH - MarginY;
        end;
    end;

    BoxX := EnsureRange(BoxX, MonRect.Left, Max(MonRect.Left, MonRect.Right - BoxW));
    BoxY := EnsureRange(BoxY, MonRect.Top, Max(MonRect.Top, MonRect.Bottom - BoxH));

    // Auto-stack only if the tag/info card would actually collide with the clock box
    if Config.OverlayEnabled and
       (ClockBox.Right > ClockBox.Left) and (ClockBox.Bottom > ClockBox.Top) and
       (BoxX < ClockBox.Right + 12) and (BoxX + BoxW > ClockBox.Left - 12) and
       (BoxY < ClockBox.Bottom + 12) and (BoxY + BoxH > ClockBox.Top - 12) then
    begin
      if Config.TagOverlayCorner in [ocTopLeft, ocTopRight] then
        BoxY := ClockBox.Bottom + 12
      else
        BoxY := ClockBox.Top - 12 - BoxH;
      BoxY := EnsureRange(BoxY, MonRect.Top, Max(MonRect.Top, MonRect.Bottom - BoxH));
    end;
    BoxRect := Rect(BoxX, BoxY, BoxX + BoxW, BoxY + BoxH);

    if not TransparentBg then
      BlendRoundedScrim(Bmp, BoxRect, 14, Config.OverlayBackdropOpacity);

    CurY := BoxY + PadY;

    // Header
    Bmp.Canvas.Font.Name := FontName;
    {$IFDEF WINDOWS}
    Bmp.Canvas.Font.Quality := fqAntialiased;
    {$ENDIF}
    Bmp.Canvas.Font.Size := HeaderFontSize;
    Bmp.Canvas.Font.Style := [fsBold];
    DrawStr := TruncateTextToWidth(Bmp.Canvas, HeaderStr, InnerMaxW);
    DrawOutlinedText(
      Bmp.Canvas, BoxX + PadX, CurY, DrawStr, OutlineW,
      RGBToColor(156, 214, 255), RGBToColor(0, 0, 0)
    );
    Inc(CurY, HeaderSize.cy);

    // Title
    if TitleLines.Count > 0 then
    begin
      Inc(CurY, SectionGap);
      Bmp.Canvas.Font.Size := TitleFontSize;
      Bmp.Canvas.Font.Style := [fsBold];
      for I := 0 to TitleLines.Count - 1 do
      begin
        DrawOutlinedText(
          Bmp.Canvas, BoxX + PadX, CurY, TitleLines[I], OutlineW,
          RGBToColor(255, 255, 255), RGBToColor(0, 0, 0)
        );
        Inc(CurY, TitleLineH);
        if I < TitleLines.Count - 1 then Inc(CurY, RowGap);
      end;
    end;

    // Description
    if DescLines.Count > 0 then
    begin
      Inc(CurY, SectionGap);
      Bmp.Canvas.Font.Size := FontSize;
      Bmp.Canvas.Font.Style := [];
      for I := 0 to DescLines.Count - 1 do
      begin
        DrawOutlinedText(
          Bmp.Canvas, BoxX + PadX, CurY, DescLines[I], OutlineW,
          RGBToColor(238, 244, 252), RGBToColor(0, 0, 0)
        );
        Inc(CurY, DescLineH);
        if I < DescLines.Count - 1 then Inc(CurY, RowGap);
      end;
    end;

    // Credit
    if CreditLines.Count > 0 then
    begin
      Inc(CurY, SectionGap);
      Bmp.Canvas.Font.Size := CreditFontSize;
      Bmp.Canvas.Font.Style := [fsItalic];
      for I := 0 to CreditLines.Count - 1 do
      begin
        DrawOutlinedText(
          Bmp.Canvas, BoxX + PadX, CurY, CreditLines[I], OutlineW,
          RGBToColor(180, 198, 224), RGBToColor(0, 0, 0)
        );
        Inc(CurY, CreditLineH);
        if I < CreditLines.Count - 1 then Inc(CurY, RowGap);
      end;
    end;
  finally
    CreditLines.Free;
    DescLines.Free;
    TitleLines.Free;
  end;
end;

procedure RenderTagOverlayOnBitmap(Bmp: TBitmap; const SourcePath: string;
  Config: TWallCycleConfig; const MonRect, ClockBox: TRect);
var
  WhId, HeaderStr, FontName, DrawStr: string;
  RawTags, DisplayTags: TStringList;
  MonW, MonH, MarginX, MarginY, FontSize, HeaderFontSize, OutlineW: Integer;
  PadX, PadY, ColGap, RowGap, HeaderGap, MaxAllowedW, InnerMaxW: Integer;
  HeaderSize, Sz: TSize;
  TagW: array of Integer;
  TryColW, BestColW, ColX: array of Integer;
  I, C, Col, Row, NumCols, Rows, MaxRows, AvailH, LimitCount, HiddenCount: Integer;
  LineH, SumW, TotalColsW, ContentW, BoxW, BoxH, BoxX, BoxY, CurX, TagsTopY: Integer;
  TransparentBg, HasOverflowItem, FoundCols: Boolean;
  BoxRect: TRect;
  TagColor: TColor;
  TagCache: TWallHavenTagCache;
begin
  if (Bmp = nil) or (Config = nil) or (not Config.TagOverlayEnabled) then Exit;

  MonW := MonRect.Right - MonRect.Left;
  MonH := MonRect.Bottom - MonRect.Top;
  if (MonW < 360) or (MonH < 220) then Exit;

  if not ExtractWallHavenIdFromPath(SourcePath, WhId) then
  begin
    RenderMetaOverlayOnBitmap(Bmp, SourcePath, Config, MonRect, ClockBox);
    Exit;
  end;
  TagCache := GetWallHavenTagCache;
  if TagCache = nil then Exit;

  RawTags := TStringList.Create;
  DisplayTags := TStringList.Create;
  try
    if not TagCache.TryGetTags(WhId, RawTags) then Exit;
    if RawTags.Count = 0 then Exit;

    HiddenCount := 0;
    LimitCount := RawTags.Count;
    if (Config.TagOverlayMaxTags > 0) and (RawTags.Count > Config.TagOverlayMaxTags) then
    begin
      LimitCount := Config.TagOverlayMaxTags;
      HiddenCount := RawTags.Count - LimitCount;
    end;

    for I := 0 to LimitCount - 1 do
      if Trim(RawTags[I]) <> '' then
        DisplayTags.Add('#' + Trim(RawTags[I]));

    HasOverflowItem := HiddenCount > 0;
    if HasOverflowItem then
      DisplayTags.Add(Format('+%d more', [HiddenCount]));

    if DisplayTags.Count = 0 then Exit;

    FontName := Trim(Config.OverlayDateFontName);
    if FontName = '' then FontName := 'Sans';
    FontSize := EnsureRange(Config.TagOverlayFontSize, 8, 36);
    HeaderFontSize := Max(8, Round(FontSize * 0.88));
    OutlineW := EnsureRange(Round(FontSize * 0.08), 1, 2);

    TransparentBg := Config.OverlayTransparentBg or (Config.OverlayBackdropOpacity = 0);
    if TransparentBg then
    begin
      PadX := OutlineW + 4;
      PadY := OutlineW + 4;
    end
    else
    begin
      PadX := Max(14, Round(FontSize * 1.1));
      PadY := Max(10, Round(FontSize * 0.85));
    end;

    ColGap := Max(14, Round(FontSize * 1.25));
    RowGap := Max(3, Round(FontSize * 0.28));
    HeaderGap := Max(6, Round(FontSize * 0.55));
    MarginX := Max(0, Config.TagOverlayMarginX);
    MarginY := Max(0, Config.TagOverlayMarginY);

    MaxAllowedW := EnsureRange(Config.TagOverlayWidthPx, 160,
      Min(1600, Max(160, MonW - MarginX * 2)));
    InnerMaxW := Max(100, MaxAllowedW - PadX * 2);

    HeaderStr := 'WallHaven · ' + WhId;
    Bmp.Canvas.Font.Name := FontName;
    {$IFDEF WINDOWS}
    Bmp.Canvas.Font.Quality := fqAntialiased;
    {$ENDIF}
    Bmp.Canvas.Font.Size := HeaderFontSize;
    Bmp.Canvas.Font.Style := [fsBold];
    HeaderSize := Bmp.Canvas.TextExtent(HeaderStr);

    Bmp.Canvas.Font.Size := FontSize;
    Bmp.Canvas.Font.Style := [];
    SetLength(TagW, DisplayTags.Count);
    LineH := Max(12, Bmp.Canvas.TextHeight('Ag'));
    for I := 0 to DisplayTags.Count - 1 do
    begin
      Sz := Bmp.Canvas.TextExtent(DisplayTags[I]);
      TagW[I] := Sz.cx;
      if Sz.cy > LineH then LineH := Sz.cy;
    end;

    NumCols := 1;
    FoundCols := False;
    TotalColsW := InnerMaxW;
    SetLength(BestColW, 1);
    BestColW[0] := Min(InnerMaxW, Max(1, TagW[0]));

    for C := Min(DisplayTags.Count, 8) downto 1 do
    begin
      SetLength(TryColW, C);
      for Col := 0 to C - 1 do
        TryColW[Col] := 0;

      for I := 0 to DisplayTags.Count - 1 do
      begin
        Col := I mod C;
        if TagW[I] > TryColW[Col] then
          TryColW[Col] := TagW[I];
      end;

      SumW := (C - 1) * ColGap;
      for Col := 0 to C - 1 do
        Inc(SumW, TryColW[Col]);

      if SumW <= InnerMaxW then
      begin
        NumCols := C;
        TotalColsW := SumW;
        SetLength(BestColW, C);
        for Col := 0 to C - 1 do
          BestColW[Col] := TryColW[Col];
        FoundCols := True;
        Break;
      end;
    end;

    if not FoundCols then
    begin
      NumCols := 1;
      SetLength(BestColW, 1);
      BestColW[0] := InnerMaxW;
      TotalColsW := InnerMaxW;
    end;

    Rows := (DisplayTags.Count + NumCols - 1) div NumCols;
    AvailH := Max(LineH, MonH - MarginY * 2 - PadY * 2 - HeaderSize.cy - HeaderGap);
    MaxRows := Max(1, (AvailH + RowGap) div Max(1, LineH + RowGap));
    if Rows > MaxRows then
      Rows := MaxRows;

    ContentW := Min(InnerMaxW, Max(HeaderSize.cx, TotalColsW));
    BoxW := Min(MaxAllowedW, ContentW + PadX * 2);
    BoxH := PadY * 2 + HeaderSize.cy + HeaderGap + Rows * LineH + Max(0, Rows - 1) * RowGap;

    case Config.TagOverlayCorner of
      ocTopLeft:
        begin
          BoxX := MonRect.Left + MarginX;
          BoxY := MonRect.Top + MarginY;
        end;
      ocTopRight:
        begin
          BoxX := MonRect.Right - BoxW - MarginX;
          BoxY := MonRect.Top + MarginY;
        end;
      ocBottomLeft:
        begin
          BoxX := MonRect.Left + MarginX;
          BoxY := MonRect.Bottom - BoxH - MarginY;
        end;
      ocBottomRight:
        begin
          BoxX := MonRect.Right - BoxW - MarginX;
          BoxY := MonRect.Bottom - BoxH - MarginY;
        end;
    end;

    BoxX := EnsureRange(BoxX, MonRect.Left, Max(MonRect.Left, MonRect.Right - BoxW));
    BoxY := EnsureRange(BoxY, MonRect.Top, Max(MonRect.Top, MonRect.Bottom - BoxH));

    // Auto-stack only if the tag box would actually collide with the clock box
    if Config.OverlayEnabled and
       (ClockBox.Right > ClockBox.Left) and (ClockBox.Bottom > ClockBox.Top) and
       (BoxX < ClockBox.Right + 12) and (BoxX + BoxW > ClockBox.Left - 12) and
       (BoxY < ClockBox.Bottom + 12) and (BoxY + BoxH > ClockBox.Top - 12) then
    begin
      if Config.TagOverlayCorner in [ocTopLeft, ocTopRight] then
        BoxY := ClockBox.Bottom + 12
      else
        BoxY := ClockBox.Top - 12 - BoxH;
      BoxY := EnsureRange(BoxY, MonRect.Top, Max(MonRect.Top, MonRect.Bottom - BoxH));
    end;
    BoxRect := Rect(BoxX, BoxY, BoxX + BoxW, BoxY + BoxH);

    if not TransparentBg then
      BlendRoundedScrim(Bmp, BoxRect, 14, Config.OverlayBackdropOpacity);

    Bmp.Canvas.Font.Name := FontName;
    {$IFDEF WINDOWS}
    Bmp.Canvas.Font.Quality := fqAntialiased;
    {$ENDIF}
    Bmp.Canvas.Font.Size := HeaderFontSize;
    Bmp.Canvas.Font.Style := [fsBold];
    DrawStr := TruncateTextToWidth(Bmp.Canvas, HeaderStr, InnerMaxW);
    DrawOutlinedText(
      Bmp.Canvas,
      BoxX + PadX,
      BoxY + PadY,
      DrawStr,
      OutlineW,
      RGBToColor(156, 214, 255),
      RGBToColor(0, 0, 0)
    );

    SetLength(ColX, NumCols);
    CurX := BoxX + PadX;
    for Col := 0 to NumCols - 1 do
    begin
      ColX[Col] := CurX;
      Inc(CurX, BestColW[Col] + ColGap);
    end;

    Bmp.Canvas.Font.Name := FontName;
    Bmp.Canvas.Font.Size := FontSize;
    Bmp.Canvas.Font.Style := [];
    TagsTopY := BoxY + PadY + HeaderSize.cy + HeaderGap;

    for I := 0 to DisplayTags.Count - 1 do
    begin
      Row := I div NumCols;
      if Row >= Rows then Break;
      Col := I mod NumCols;
      if (Col < 0) or (Col >= Length(BestColW)) or (Col >= Length(ColX)) then Continue;

      DrawStr := TruncateTextToWidth(Bmp.Canvas, DisplayTags[I], BestColW[Col]);
      if HasOverflowItem and (I = DisplayTags.Count - 1) then
        TagColor := RGBToColor(180, 198, 224)
      else
        TagColor := RGBToColor(246, 249, 255);

      DrawOutlinedText(
        Bmp.Canvas,
        ColX[Col],
        TagsTopY + Row * (LineH + RowGap),
        DrawStr,
        OutlineW,
        TagColor,
        RGBToColor(0, 0, 0)
      );
    end;
  finally
    DisplayTags.Free;
    RawTags.Free;
  end;
end;

function CreateRenderedWallpaperBitmapForSize(const SourcePath: string;
  TargetW, TargetH: Integer; DrawClock: Boolean;
  Config: TWallCycleConfig): TBitmap;
var
  Pic: TPicture;
  FullRect, ClockBox: TRect;
  FitMode: TWallpaperFitMode;
begin
  Result := nil;
  if not FileExists(SourcePath) then Exit;

  if Config <> nil then
    FitMode := Config.WallpaperFitMode
  else
    FitMode := wfSmartAuto;

  Pic := TPicture.Create;
  try
    if not LoadPictureSafe(Pic, SourcePath) then Exit;
    Result := CreateScreenFittedBitmapForSize(Pic, pf24bit, TargetW, TargetH, FitMode,
      (Config <> nil) and (Config.OrientationPreference <> opAny));
    FullRect := Rect(0, 0, Result.Width, Result.Height);
    ClockBox := Rect(0, 0, 0, 0);
    if (Config <> nil) and DrawClock and Config.OverlayEnabled then
      RenderClockOverlayOnBitmap(Result, Config, FullRect, ClockBox);
    if (Config <> nil) and Config.TagOverlayEnabled then
      RenderTagOverlayOnBitmap(Result, SourcePath, Config, FullRect, ClockBox);
  finally
    Pic.Free;
  end;
end;

function CreateRenderedWallpaperBitmap(const SourcePath: string;
  Config: TWallCycleConfig): TBitmap;
var
  TargetW, TargetH: Integer;
begin
  GetTargetScreenSize(TargetW, TargetH);
  Result := CreateRenderedWallpaperBitmapForSize(SourcePath, TargetW, TargetH,
    (Config <> nil) and Config.OverlayEnabled, Config);
end;

function CreateMultiMonitorCompositeBitmap(const SourcePaths: array of string;
  Mode: TMultiMonitorMode; Config: TWallCycleConfig;
  ForcePerMonitorCanvas: Boolean): TBitmap;
var
  Mons: TDisplayMonitorArray;
  I, MonCount, PrimIdx, MinL, MinT, MaxR, MaxB, VirtW, VirtH: Integer;
  PrimRect, MonRect, ClockBox, EmptyRect: TRect;
  HasPrim, LoadedAny: Boolean;
  Pic: TPicture;
  MonBmp: TBitmap;
  ImgPath: string;
  FitMode: TWallpaperFitMode;
begin
  Result := nil;
  if Length(SourcePaths) = 0 then Exit;

  if Config <> nil then
    FitMode := Config.WallpaperFitMode
  else
    FitMode := wfSmartAuto;

  GetDisplayMonitors(Mons);
  MonCount := Length(Mons);

  if (MonCount <= 1) or
     ((Mode = mmPrimary) and (not ForcePerMonitorCanvas) and (not MonitorsHaveDifferentGeometry(Mons))) then
  begin
    Result := CreateRenderedWallpaperBitmap(SourcePaths[0], Config);
    Exit;
  end;

  MinL := MaxInt;
  MinT := MaxInt;
  MaxR := -MaxInt;
  MaxB := -MaxInt;
  HasPrim := False;
  PrimIdx := 0;

  for I := 0 to MonCount - 1 do
  begin
    if Mons[I].Left < MinL then MinL := Mons[I].Left;
    if Mons[I].Top < MinT then MinT := Mons[I].Top;
    if Mons[I].Left + Mons[I].Width > MaxR then MaxR := Mons[I].Left + Mons[I].Width;
    if Mons[I].Top + Mons[I].Height > MaxB then MaxB := Mons[I].Top + Mons[I].Height;
  end;

  if (MinL >= MaxR) or (MinT >= MaxB) then
  begin
    Result := CreateRenderedWallpaperBitmap(SourcePaths[0], Config);
    Exit;
  end;

  VirtW := Max(640, MaxR - MinL);
  VirtH := Max(480, MaxB - MinT);

  for I := 0 to MonCount - 1 do
  begin
    if Mons[I].Primary then
    begin
      PrimIdx := I;
      PrimRect := Rect(Mons[I].Left - MinL, Mons[I].Top - MinT,
                       Mons[I].Left - MinL + Mons[I].Width, Mons[I].Top - MinT + Mons[I].Height);
      HasPrim := True;
      Break;
    end;
  end;
  if not HasPrim then
  begin
    PrimIdx := 0;
    PrimRect := Rect(Mons[0].Left - MinL, Mons[0].Top - MinT,
                     Mons[0].Left - MinL + Mons[0].Width, Mons[0].Top - MinT + Mons[0].Height);
  end;

  ClockBox := Rect(0, 0, 0, 0);
  EmptyRect := Rect(0, 0, 0, 0);

  if Mode = mmSpan then
  begin
    if not FileExists(SourcePaths[0]) then Exit;
    Pic := TPicture.Create;
    try
      if not LoadPictureSafe(Pic, SourcePaths[0]) then Exit;
      Result := CreateScreenFittedBitmapForSize(Pic, pf24bit, VirtW, VirtH, FitMode,
        (Config <> nil) and (Config.OrientationPreference <> opAny));
      if (Config <> nil) and Config.OverlayEnabled then
        RenderClockOverlayOnBitmap(Result, Config, PrimRect, ClockBox);
      if (Config <> nil) and Config.TagOverlayEnabled then
        RenderTagOverlayOnBitmap(Result, SourcePaths[0], Config, PrimRect, ClockBox);
    finally
      Pic.Free;
    end;
    Exit;
  end;

  // Per-monitor composite canvas (mmIndependent or heterogeneous-monitor mmPrimary)
  LoadedAny := False;
  Result := TBitmap.Create;
  try
    Result.PixelFormat := pf24bit;
    Result.SetSize(VirtW, VirtH);
    Result.Canvas.Brush.Color := clBlack;
    Result.Canvas.FillRect(0, 0, VirtW, VirtH);

    for I := 0 to MonCount - 1 do
    begin
      if Mode = mmIndependent then
        ImgPath := SourcePaths[I mod Length(SourcePaths)]
      else
        ImgPath := SourcePaths[0];
      if not FileExists(ImgPath) then
        ImgPath := SourcePaths[0];
      if not FileExists(ImgPath) then Continue;

      Pic := TPicture.Create;
      try
        if LoadPictureSafe(Pic, ImgPath) then
        begin
          MonBmp := CreateScreenFittedBitmapForSize(Pic, pf24bit, Mons[I].Width, Mons[I].Height, FitMode,
            (Config <> nil) and (Config.OrientationPreference <> opAny));
          try
            Result.Canvas.Draw(Mons[I].Left - MinL, Mons[I].Top - MinT, MonBmp);
            LoadedAny := True;
          finally
            MonBmp.Free;
          end;
        end;
      finally
        Pic.Free;
      end;
    end;

    if not LoadedAny then
    begin
      FreeAndNil(Result);
      Exit;
    end;

    if (Config <> nil) and Config.OverlayEnabled then
      RenderClockOverlayOnBitmap(Result, Config, PrimRect, ClockBox);

    if (Config <> nil) and Config.TagOverlayEnabled then
    begin
      for I := 0 to MonCount - 1 do
      begin
        if Mode = mmIndependent then
          ImgPath := SourcePaths[I mod Length(SourcePaths)]
        else
          ImgPath := SourcePaths[0];
        if not FileExists(ImgPath) then
          ImgPath := SourcePaths[0];
        if not FileExists(ImgPath) then Continue;

        MonRect := Rect(Mons[I].Left - MinL, Mons[I].Top - MinT,
                        Mons[I].Left - MinL + Mons[I].Width, Mons[I].Top - MinT + Mons[I].Height);
        if I = PrimIdx then
          RenderTagOverlayOnBitmap(Result, ImgPath, Config, MonRect, ClockBox)
        else if Mode = mmIndependent then
          RenderTagOverlayOnBitmap(Result, ImgPath, Config, MonRect, EmptyRect);
      end;
    end;
  except
    FreeAndNil(Result);
  end;
end;

function CreatePerOutputWallpaperBitmaps(const SourcePaths: array of string;
  Mode: TMultiMonitorMode; Config: TWallCycleConfig;
  const OutputRects: TRectArray; out OutBitmaps: TList): Boolean;
var
  I, J, Count, MinL, MinT, MaxR, MaxB, VirtW, VirtH, OutW, OutH, ImgW, ImgH, PickIdx: Integer;
  PrimRect, SrcSlice, DstSlice, ClockBox: TRect;
  SpanBmp, SliceBmp, MonBmp: TBitmap;
  Pic: TPicture;
  ImgPath: string;
  FitMode: TWallpaperFitMode;
  UsedSrc: array of Boolean;
  WantPortrait, MatchByOrient: Boolean;
begin
  Result := False;
  OutBitmaps := TList.Create;
  Count := Length(OutputRects);
  if (Length(SourcePaths) = 0) or (Count = 0) then Exit;

  if Config <> nil then
    FitMode := Config.WallpaperFitMode
  else
    FitMode := wfSmartAuto;

  // Span mode across multiple outputs: render full virtual canvas, then slice each output's exact rect
  if (Mode = mmSpan) and (Count > 1) then
  begin
    if not FileExists(SourcePaths[0]) then Exit;
    MinL := MaxInt; MinT := MaxInt; MaxR := -MaxInt; MaxB := -MaxInt;
    for I := 0 to Count - 1 do
    begin
      if OutputRects[I].Left < MinL then MinL := OutputRects[I].Left;
      if OutputRects[I].Top < MinT then MinT := OutputRects[I].Top;
      if OutputRects[I].Right > MaxR then MaxR := OutputRects[I].Right;
      if OutputRects[I].Bottom > MaxB then MaxB := OutputRects[I].Bottom;
    end;
    VirtW := Max(640, MaxR - MinL);
    VirtH := Max(480, MaxB - MinT);
    PrimRect := Rect(OutputRects[0].Left - MinL, OutputRects[0].Top - MinT,
                     OutputRects[0].Right - MinL, OutputRects[0].Bottom - MinT);
    ClockBox := Rect(0, 0, 0, 0);

    Pic := TPicture.Create;
    SpanBmp := nil;
    try
      if not LoadPictureSafe(Pic, SourcePaths[0]) then Exit;
      SpanBmp := CreateScreenFittedBitmapForSize(Pic, pf24bit, VirtW, VirtH, FitMode,
        (Config <> nil) and (Config.OrientationPreference <> opAny));
      if SpanBmp = nil then Exit;
      if (Config <> nil) and Config.OverlayEnabled then
        RenderClockOverlayOnBitmap(SpanBmp, Config, PrimRect, ClockBox);
      if (Config <> nil) and Config.TagOverlayEnabled then
        RenderTagOverlayOnBitmap(SpanBmp, SourcePaths[0], Config, PrimRect, ClockBox);

      for I := 0 to Count - 1 do
      begin
        OutW := Max(1, OutputRects[I].Right - OutputRects[I].Left);
        OutH := Max(1, OutputRects[I].Bottom - OutputRects[I].Top);
        SliceBmp := TBitmap.Create;
        SliceBmp.PixelFormat := pf24bit;
        SliceBmp.SetSize(OutW, OutH);
        SrcSlice := Rect(OutputRects[I].Left - MinL, OutputRects[I].Top - MinT,
                         OutputRects[I].Left - MinL + OutW, OutputRects[I].Top - MinT + OutH);
        DstSlice := Rect(0, 0, OutW, OutH);
        SliceBmp.Canvas.CopyRect(DstSlice, SpanBmp.Canvas, SrcSlice);
        OutBitmaps.Add(SliceBmp);
      end;
      Result := OutBitmaps.Count = Count;
    finally
      SpanBmp.Free;
      Pic.Free;
    end;
    Exit;
  end;

  // Mirror (mmPrimary) or Distinct (mmIndependent): fit every output independently to its own exact pixel size.
  // When OrientationPreference = opMatchMonitor on Distinct multi-monitor, match each output's orientation
  // to the corresponding SourcePath even if Wayland/macOS output order differs from GetDisplayMonitors.
  MatchByOrient := (Mode = mmIndependent) and (Length(SourcePaths) > 1) and
    (Config <> nil) and (Config.OrientationPreference = opMatchMonitor);
  SetLength(UsedSrc, Length(SourcePaths));
  for J := 0 to High(UsedSrc) do
    UsedSrc[J] := False;

  for I := 0 to Count - 1 do
  begin
    OutW := Max(1, OutputRects[I].Right - OutputRects[I].Left);
    OutH := Max(1, OutputRects[I].Bottom - OutputRects[I].Top);
    if Mode = mmIndependent then
    begin
      if MatchByOrient then
      begin
        WantPortrait := OutH > OutW;
        PickIdx := -1;
        // Prefer an unused source whose orientation matches this output
        for J := 0 to High(SourcePaths) do
        begin
          if UsedSrc[J] then Continue;
          if TryReadImageDimensionsFast(SourcePaths[J], ImgW, ImgH) and
             ImageMatchesOrientation(ImgW, ImgH, WantPortrait) then
          begin
            PickIdx := J;
            Break;
          end;
        end;
        // Fallback to any unused source
        if PickIdx < 0 then
        begin
          for J := 0 to High(SourcePaths) do
            if not UsedSrc[J] then
            begin
              PickIdx := J;
              Break;
            end;
        end;
        if PickIdx < 0 then
          PickIdx := I mod Length(SourcePaths);
        UsedSrc[PickIdx] := True;
        ImgPath := SourcePaths[PickIdx];
      end
      else
        ImgPath := SourcePaths[I mod Length(SourcePaths)];
    end
    else
      ImgPath := SourcePaths[0];
    if not FileExists(ImgPath) then
      ImgPath := SourcePaths[0];

    MonBmp := CreateRenderedWallpaperBitmapForSize(ImgPath, OutW, OutH,
      (Config <> nil) and Config.OverlayEnabled and (I = 0), Config);
    if MonBmp = nil then
    begin
      for J := 0 to OutBitmaps.Count - 1 do
        TObject(OutBitmaps[J]).Free;
      OutBitmaps.Clear;
      Exit(False);
    end;
    OutBitmaps.Add(MonBmp);
  end;
  Result := OutBitmaps.Count = Count;
end;

function RenderWallpaperFromBitmap(Bmp: TBitmap; const OutputDir: string;
  UseBMP: Boolean; var ToggleSlot: Integer; out OutputPath: string): Boolean;
var
  Dir, Ext, PrevPng, PrevBmp: string;
  PrevSlot: Integer;
begin
  Result := False;
  OutputPath := '';
  if Bmp = nil then Exit;

  Dir := IncludeTrailingPathDelimiter(OutputDir);
  ForceDirectories(Dir);

  PrevSlot := ToggleSlot;
  ToggleSlot := (ToggleSlot + 1) mod 2;
  if UseBMP then Ext := 'bmp' else Ext := 'png';

  OutputPath := Dir + Format('wallcycle_active_%d.%s', [ToggleSlot, Ext]);
  PrevPng := Dir + Format('wallcycle_active_%d.png', [PrevSlot]);
  PrevBmp := Dir + Format('wallcycle_active_%d.bmp', [PrevSlot]);

  if UseBMP then
  begin
    try
      Bmp.SaveToFile(OutputPath);
      Result := True;
    except
      Result := False;
    end;
  end
  else
    Result := SaveBitmapFastPNG(Bmp, OutputPath);

  if Result then
  begin
    if (PrevPng <> OutputPath) and FileExists(PrevPng) then DeleteFile(PrevPng);
    if (PrevBmp <> OutputPath) and FileExists(PrevBmp) then DeleteFile(PrevBmp);
  end;
end;

procedure CommitIntfImageToBitmapSafe(OutBmp: TBitmap; IntfOut: TLazIntfImage);
var
  TmpBmp: TBitmap;
begin
  if (OutBmp = nil) or (IntfOut = nil) then Exit;
  // On Qt5/Qt6 LCL, calling LoadFromIntfImage on a TBitmap whose Canvas has been
  // used can collide with an active QPainter; load into a fresh bitmap and blit.
  TmpBmp := TBitmap.Create;
  try
    TmpBmp.PixelFormat := OutBmp.PixelFormat;
    TmpBmp.SetSize(OutBmp.Width, OutBmp.Height);
    TmpBmp.LoadFromIntfImage(IntfOut);
    OutBmp.Canvas.Draw(0, 0, TmpBmp);
  finally
    TmpBmp.Free;
  end;
end;

procedure BlendBitmapsScanline(BmpA, BmpB, OutBmp: TBitmap; Progress: Double);
var
  IntfA, IntfB, IntfOut: TLazIntfImage;
  W, H, Y, X, RowBytes, AlphaW, InvW: Integer;
  PA, PB, POut: PByte;
begin
  W := OutBmp.Width;
  H := OutBmp.Height;
  if (BmpA.Width <> W) or (BmpA.Height <> H) or
     (BmpB.Width <> W) or (BmpB.Height <> H) then
  begin
    OutBmp.Canvas.Draw(0, 0, BmpB);
    Exit;
  end;

  AlphaW := EnsureRange(Round(Progress * 256.0), 0, 256);
  InvW := 256 - AlphaW;

  IntfA := BmpA.CreateIntfImage;
  IntfB := BmpB.CreateIntfImage;
  IntfOut := OutBmp.CreateIntfImage;
  try
    if (IntfA.DataDescription.BitsPerPixel = IntfB.DataDescription.BitsPerPixel) and
       (IntfA.DataDescription.BitsPerPixel = IntfOut.DataDescription.BitsPerPixel) and
       (IntfA.DataDescription.BitsPerPixel >= 24) then
    begin
      RowBytes := W * (IntfA.DataDescription.BitsPerPixel div 8);
      for Y := 0 to H - 1 do
      begin
        PA := PByte(IntfA.GetDataLineStart(Y));
        PB := PByte(IntfB.GetDataLineStart(Y));
        POut := PByte(IntfOut.GetDataLineStart(Y));
        if (PA = nil) or (PB = nil) or (POut = nil) then Break;
        for X := 0 to RowBytes - 1 do
        begin
          POut^ := Byte((Integer(PA^) * InvW + Integer(PB^) * AlphaW) shr 8);
          Inc(PA);
          Inc(PB);
          Inc(POut);
        end;
      end;
      CommitIntfImageToBitmapSafe(OutBmp, IntfOut);
    end
    else
      OutBmp.Canvas.Draw(0, 0, BmpB);
  finally
    IntfOut.Free;
    IntfB.Free;
    IntfA.Free;
  end;
end;

procedure BlendMonochromeMorphScanline(BmpA, BmpB, OutBmp: TBitmap; Progress: Double);
var
  IntfA, IntfB, IntfOut: TLazIntfImage;
  W, H, Y, X, Bpp, Off: Integer;
  PA, PB, POut: PByte;
  DesatA, MorphT, RecolorB: Double;
  InvDesatA, InvMorphT, InvRecolorB: Double;
  A0, A1, A2, B0, B1, B2: Integer;
  LumA, LumB, SA0, SA1, SA2, SB0, SB1, SB2: Double;
begin
  W := OutBmp.Width;
  H := OutBmp.Height;
  if (BmpA.Width <> W) or (BmpA.Height <> H) or
     (BmpB.Width <> W) or (BmpB.Height <> H) then
  begin
    OutBmp.Canvas.Draw(0, 0, BmpB);
    Exit;
  end;

  DesatA := EnsureRange((Progress - 0.02) / 0.26, 0.0, 1.0);
  MorphT := EnsureRange((Progress - 0.22) / 0.56, 0.0, 1.0);
  MorphT := MorphT * MorphT * (3.0 - 2.0 * MorphT);
  RecolorB := EnsureRange((Progress - 0.70) / 0.28, 0.0, 1.0);
  InvDesatA := 1.0 - DesatA;
  InvMorphT := 1.0 - MorphT;
  InvRecolorB := 1.0 - RecolorB;

  IntfA := BmpA.CreateIntfImage;
  IntfB := BmpB.CreateIntfImage;
  IntfOut := OutBmp.CreateIntfImage;
  try
    if (IntfA.DataDescription.BitsPerPixel = IntfB.DataDescription.BitsPerPixel) and
       (IntfA.DataDescription.BitsPerPixel = IntfOut.DataDescription.BitsPerPixel) and
       (IntfA.DataDescription.BitsPerPixel >= 24) then
    begin
      Bpp := IntfA.DataDescription.BitsPerPixel div 8;
      for Y := 0 to H - 1 do
      begin
        PA := PByte(IntfA.GetDataLineStart(Y));
        PB := PByte(IntfB.GetDataLineStart(Y));
        POut := PByte(IntfOut.GetDataLineStart(Y));
        if (PA = nil) or (PB = nil) or (POut = nil) then Break;
        Off := 0;
        for X := 0 to W - 1 do
        begin
          A0 := PA[Off]; A1 := PA[Off + 1]; A2 := PA[Off + 2];
          B0 := PB[Off]; B1 := PB[Off + 1]; B2 := PB[Off + 2];
          // Channel-order independent luminance approximation (symmetric R/B weights)
          LumA := 0.21 * A0 + 0.58 * A1 + 0.21 * A2;
          LumB := 0.21 * B0 + 0.58 * B1 + 0.21 * B2;

          SA0 := A0 * InvDesatA + LumA * DesatA;
          SA1 := A1 * InvDesatA + LumA * DesatA;
          SA2 := A2 * InvDesatA + LumA * DesatA;

          SB0 := LumB * InvRecolorB + B0 * RecolorB;
          SB1 := LumB * InvRecolorB + B1 * RecolorB;
          SB2 := LumB * InvRecolorB + B2 * RecolorB;

          POut[Off]     := Byte(EnsureRange(Round(SA0 * InvMorphT + SB0 * MorphT), 0, 255));
          POut[Off + 1] := Byte(EnsureRange(Round(SA1 * InvMorphT + SB1 * MorphT), 0, 255));
          POut[Off + 2] := Byte(EnsureRange(Round(SA2 * InvMorphT + SB2 * MorphT), 0, 255));
          if Bpp = 4 then
            POut[Off + 3] := 255;
          Inc(Off, Bpp);
        end;
      end;
      CommitIntfImageToBitmapSafe(OutBmp, IntfOut);
    end
    else
      OutBmp.Canvas.Draw(0, 0, BmpB);
  finally
    IntfOut.Free;
    IntfB.Free;
    IntfA.Free;
  end;
end;

procedure BlendSketchMorphScanline(BmpA, BmpB, OutBmp: TBitmap; Progress: Double);
var
  IntfA, IntfB, IntfOut: TLazIntfImage;
  W, H, Y, X, Bpp, Off, PrevOff, NextOff: Integer;
  PA, PANext, PB, PBNext, POut: PByte;
  SketchIn, MorphT, ColorOut: Double;
  EdgeA, EdgeB, MixEdge, ValA, ValB, OutV: Double;
  LumA, LumAR, LumAD, LumB, LumBR, LumBD: Integer;
  C0, C1, C2: Double;
begin
  W := OutBmp.Width;
  H := OutBmp.Height;
  if (BmpA.Width <> W) or (BmpA.Height <> H) or
     (BmpB.Width <> W) or (BmpB.Height <> H) or (W < 3) or (H < 3) then
  begin
    BlendBitmapsScanline(BmpA, BmpB, OutBmp, Progress);
    Exit;
  end;

  SketchIn := EnsureRange((Progress - 0.02) / 0.26, 0.0, 1.0);
  MorphT := EnsureRange((Progress - 0.24) / 0.52, 0.0, 1.0);
  MorphT := MorphT * MorphT * (3.0 - 2.0 * MorphT);
  ColorOut := EnsureRange((Progress - 0.70) / 0.28, 0.0, 1.0);

  IntfA := BmpA.CreateIntfImage;
  IntfB := BmpB.CreateIntfImage;
  IntfOut := OutBmp.CreateIntfImage;
  try
    if (IntfA.DataDescription.BitsPerPixel = IntfB.DataDescription.BitsPerPixel) and
       (IntfA.DataDescription.BitsPerPixel = IntfOut.DataDescription.BitsPerPixel) and
       (IntfA.DataDescription.BitsPerPixel >= 24) then
    begin
      Bpp := IntfA.DataDescription.BitsPerPixel div 8;
      for Y := 0 to H - 1 do
      begin
        PA := PByte(IntfA.GetDataLineStart(Y));
        PB := PByte(IntfB.GetDataLineStart(Y));
        if Y + 1 < H then
        begin
          PANext := PByte(IntfA.GetDataLineStart(Y + 1));
          PBNext := PByte(IntfB.GetDataLineStart(Y + 1));
        end
        else
        begin
          PANext := PA;
          PBNext := PB;
        end;
        POut := PByte(IntfOut.GetDataLineStart(Y));
        if (PA = nil) or (PB = nil) or (POut = nil) then Break;

        for X := 0 to W - 1 do
        begin
          Off := X * Bpp;
          if X + 1 < W then NextOff := Off + Bpp else NextOff := Off;
          PrevOff := Off;

          LumA  := (PA[PrevOff] + PA[PrevOff + 1] * 2 + PA[PrevOff + 2]) shr 2;
          LumAR := (PA[NextOff] + PA[NextOff + 1] * 2 + PA[NextOff + 2]) shr 2;
          LumAD := (PANext[PrevOff] + PANext[PrevOff + 1] * 2 + PANext[PrevOff + 2]) shr 2;

          LumB  := (PB[PrevOff] + PB[PrevOff + 1] * 2 + PB[PrevOff + 2]) shr 2;
          LumBR := (PB[NextOff] + PB[NextOff + 1] * 2 + PB[NextOff + 2]) shr 2;
          LumBD := (PBNext[PrevOff] + PBNext[PrevOff + 1] * 2 + PBNext[PrevOff + 2]) shr 2;

          if (Abs(LumA - LumAR) + Abs(LumA - LumAD)) >= 28 then EdgeA := 1.0 else EdgeA := 0.0;
          if (Abs(LumB - LumBR) + Abs(LumB - LumBD)) >= 28 then EdgeB := 1.0 else EdgeB := 0.0;

          MixEdge := EdgeA * (1.0 - MorphT) + EdgeB * MorphT;
          if MixEdge >= 0.42 then OutV := 245.0 else OutV := 10.0;

          if Progress < 0.28 then
          begin
            ValA := 10.0 + EdgeA * 235.0;
            C0 := PA[Off]     * (1.0 - SketchIn) + ValA * SketchIn;
            C1 := PA[Off + 1] * (1.0 - SketchIn) + ValA * SketchIn;
            C2 := PA[Off + 2] * (1.0 - SketchIn) + ValA * SketchIn;
          end
          else if Progress <= 0.72 then
          begin
            C0 := OutV; C1 := OutV; C2 := OutV;
          end
          else
          begin
            ValB := 10.0 + EdgeB * 235.0;
            C0 := ValB * (1.0 - ColorOut) + PB[Off]     * ColorOut;
            C1 := ValB * (1.0 - ColorOut) + PB[Off + 1] * ColorOut;
            C2 := ValB * (1.0 - ColorOut) + PB[Off + 2] * ColorOut;
          end;

          POut[Off]     := Byte(EnsureRange(Round(C0), 0, 255));
          POut[Off + 1] := Byte(EnsureRange(Round(C1), 0, 255));
          POut[Off + 2] := Byte(EnsureRange(Round(C2), 0, 255));
          if Bpp = 4 then
            POut[Off + 3] := 255;
        end;
      end;
      CommitIntfImageToBitmapSafe(OutBmp, IntfOut);
    end
    else
      OutBmp.Canvas.Draw(0, 0, BmpB);
  finally
    IntfOut.Free;
    IntfB.Free;
    IntfA.Free;
  end;
end;

procedure BlendDepthLayersScanline(BmpA, BmpB, OutBmp: TBitmap; Progress: Double);
var
  IntfA, IntfB, IntfOut: TLazIntfImage;
  W, H, Y, X, Bpp, Off, NextOff, LayerIdx: Integer;
  PA, PB, PBNext, POut: PByte;
  R, G, B, MaxC, MinC, LumB, LumBR, LumBD: Integer;
  YNorm, FocusCue, SatCue, DarkFg, SkyPush, Depth01: Double;
  FadeToBlack, BaseWeight, StartT, LayerAlpha, InvAlpha: Double;
  BaseB, BaseG, BaseR: Double;
begin
  W := OutBmp.Width;
  H := OutBmp.Height;
  if (BmpA.Width <> W) or (BmpA.Height <> H) or
     (BmpB.Width <> W) or (BmpB.Height <> H) or (W < 3) or (H < 3) then
  begin
    BlendBitmapsScanline(BmpA, BmpB, OutBmp, Progress);
    Exit;
  end;

  FadeToBlack := EnsureRange(Progress / 0.16, 0.0, 1.0);
  FadeToBlack := FadeToBlack * FadeToBlack * (3.0 - 2.0 * FadeToBlack);
  BaseWeight := 1.0 - FadeToBlack;

  IntfA := BmpA.CreateIntfImage;
  IntfB := BmpB.CreateIntfImage;
  IntfOut := OutBmp.CreateIntfImage;
  try
    if (IntfA.DataDescription.BitsPerPixel = IntfB.DataDescription.BitsPerPixel) and
       (IntfA.DataDescription.BitsPerPixel = IntfOut.DataDescription.BitsPerPixel) and
       (IntfA.DataDescription.BitsPerPixel >= 24) then
    begin
      Bpp := IntfA.DataDescription.BitsPerPixel div 8;
      for Y := 0 to H - 1 do
      begin
        PA := PByte(IntfA.GetDataLineStart(Y));
        PB := PByte(IntfB.GetDataLineStart(Y));
        if Y + 1 < H then
          PBNext := PByte(IntfB.GetDataLineStart(Y + 1))
        else
          PBNext := PB;
        POut := PByte(IntfOut.GetDataLineStart(Y));
        if (PA = nil) or (PB = nil) or (POut = nil) then Break;

        YNorm := Y / Max(1, H - 1);
        for X := 0 to W - 1 do
        begin
          Off := X * Bpp;
          if X + 1 < W then NextOff := Off + Bpp else NextOff := Off;

          B := PB[Off];
          G := PB[Off + 1];
          R := PB[Off + 2];
          MaxC := Max(R, Max(G, B));
          MinC := Min(R, Min(G, B));

          LumB  := (B + G * 2 + R) shr 2;
          LumBR := (PB[NextOff] + PB[NextOff + 1] * 2 + PB[NextOff + 2]) shr 2;
          LumBD := (PBNext[Off] + PBNext[Off + 1] * 2 + PBNext[Off + 2]) shr 2;

          FocusCue := EnsureRange((Abs(LumB - LumBR) + Abs(LumB - LumBD)) / 96.0, 0.0, 1.0);
          if MaxC > 0 then
            SatCue := (MaxC - MinC) / MaxC
          else
            SatCue := 0.0;
          DarkFg := (1.0 - EnsureRange((LumB - 45) / 165.0, 0.0, 1.0)) * EnsureRange((YNorm - 0.15) / 0.70, 0.0, 1.0);
          SkyPush := EnsureRange((LumB - 115) / 120.0, 0.0, 1.0) * (1.0 - EnsureRange(YNorm / 0.58, 0.0, 1.0)) * (1.0 - FocusCue * 0.7);

          Depth01 := EnsureRange((YNorm * 0.48 + FocusCue * 0.26 + SatCue * 0.16 + DarkFg * 0.14 - SkyPush * 0.24 - 0.08) / 0.84, 0.0, 0.999);
          LayerIdx := Trunc(Depth01 * 5.0);
          if LayerIdx > 4 then LayerIdx := 4;

          StartT := 0.12 + LayerIdx * 0.145;
          LayerAlpha := EnsureRange((Progress - StartT) / 0.28, 0.0, 1.0);
          LayerAlpha := LayerAlpha * LayerAlpha * (3.0 - 2.0 * LayerAlpha);
          InvAlpha := 1.0 - LayerAlpha;

          BaseB := PA[Off]     * BaseWeight;
          BaseG := PA[Off + 1] * BaseWeight;
          BaseR := PA[Off + 2] * BaseWeight;

          POut[Off]     := Byte(EnsureRange(Round(BaseB * InvAlpha + PB[Off]     * LayerAlpha), 0, 255));
          POut[Off + 1] := Byte(EnsureRange(Round(BaseG * InvAlpha + PB[Off + 1] * LayerAlpha), 0, 255));
          POut[Off + 2] := Byte(EnsureRange(Round(BaseR * InvAlpha + PB[Off + 2] * LayerAlpha), 0, 255));
          if Bpp = 4 then
            POut[Off + 3] := 255;
        end;
      end;
      CommitIntfImageToBitmapSafe(OutBmp, IntfOut);
    end
    else
      OutBmp.Canvas.Draw(0, 0, BmpB);
  finally
    IntfOut.Free;
    IntfB.Free;
    IntfA.Free;
  end;
end;

procedure RenderTransitionToBitmap(PrevBmp, NextBmp, OutBmp: TBitmap;
  Transition: TWallpaperTransition; Progress: Double);
var
  W, H, SplitX, CurW, CurH, X0, Y0: Integer;
  R: TRect;
begin
  if (NextBmp = nil) or (OutBmp = nil) then Exit;

  W := NextBmp.Width;
  H := NextBmp.Height;
  if (OutBmp.Width <> W) or (OutBmp.Height <> H) or (OutBmp.PixelFormat <> NextBmp.PixelFormat) then
  begin
    OutBmp.PixelFormat := NextBmp.PixelFormat;
    OutBmp.SetSize(W, H);
  end;

  if (PrevBmp = nil) or (Transition = wtNone) or (Progress >= 0.999) then
  begin
    OutBmp.Canvas.Draw(0, 0, NextBmp);
    Exit;
  end;
  if Progress <= 0.001 then
  begin
    OutBmp.Canvas.Draw(0, 0, PrevBmp);
    Exit;
  end;

  case Transition of
    wtWipe:
      begin
        SplitX := EnsureRange(Round(W * Progress), 0, W);
        if SplitX > 0 then
          OutBmp.Canvas.CopyRect(Rect(0, 0, SplitX, H), NextBmp.Canvas, Rect(0, 0, SplitX, H));
        if SplitX < W then
          OutBmp.Canvas.CopyRect(Rect(SplitX, 0, W, H), PrevBmp.Canvas, Rect(SplitX, 0, W, H));
      end;
    wtLeft:
      begin
        SplitX := EnsureRange(Round(W * Progress), 0, W);
        if SplitX < W then
          OutBmp.Canvas.CopyRect(Rect(0, 0, W - SplitX, H), PrevBmp.Canvas, Rect(SplitX, 0, W, H));
        if SplitX > 0 then
          OutBmp.Canvas.CopyRect(Rect(W - SplitX, 0, W, H), NextBmp.Canvas, Rect(0, 0, SplitX, H));
      end;
    wtRight:
      begin
        SplitX := EnsureRange(Round(W * Progress), 0, W);
        if SplitX > 0 then
          OutBmp.Canvas.CopyRect(Rect(0, 0, SplitX, H), NextBmp.Canvas, Rect(W - SplitX, 0, W, H));
        if SplitX < W then
          OutBmp.Canvas.CopyRect(Rect(SplitX, 0, W, H), PrevBmp.Canvas, Rect(0, 0, W - SplitX, H));
      end;
    wtCenter:
      begin
        OutBmp.Canvas.Draw(0, 0, PrevBmp);
        CurW := EnsureRange(Round(W * Progress), 2, W);
        CurH := EnsureRange(Round(H * Progress), 2, H);
        X0 := (W - CurW) div 2;
        Y0 := (H - CurH) div 2;
        R := Rect(X0, Y0, X0 + CurW, Y0 + CurH);
        OutBmp.Canvas.CopyRect(R, NextBmp.Canvas, R);
      end;
    wtMonoMorph:
      BlendMonochromeMorphScanline(PrevBmp, NextBmp, OutBmp, Progress);
    wtSketchMorph:
      BlendSketchMorphScanline(PrevBmp, NextBmp, OutBmp, Progress);
    wtDepthLayers:
      BlendDepthLayersScanline(PrevBmp, NextBmp, OutBmp, Progress);
  else
    BlendBitmapsScanline(PrevBmp, NextBmp, OutBmp, Progress);
  end;
end;

function RenderTransitionStep(PrevBmp, NextBmp: TBitmap;
  Transition: TWallpaperTransition; Progress: Double; const OutputDir: string;
  UseBMP: Boolean; var ToggleSlot: Integer; out OutputPath: string): Boolean;
var
  OutBmp: TBitmap;
begin
  Result := False;
  OutputPath := '';
  if NextBmp = nil then Exit;

  if (PrevBmp = nil) or (Transition = wtNone) or (Progress >= 0.999) then
  begin
    Result := RenderWallpaperFromBitmap(NextBmp, OutputDir, UseBMP, ToggleSlot, OutputPath);
    Exit;
  end;

  OutBmp := TBitmap.Create;
  try
    RenderTransitionToBitmap(PrevBmp, NextBmp, OutBmp, Transition, Progress);
    Result := RenderWallpaperFromBitmap(OutBmp, OutputDir, UseBMP, ToggleSlot, OutputPath);
  finally
    OutBmp.Free;
  end;
end;

function RenderWallpaperWithClock(const SourcePath, OutputDir: string;
  Config: TWallCycleConfig; var ToggleSlot: Integer; out OutputPath: string): Boolean;
var
  Bmp: TBitmap;
begin
  Result := False;
  OutputPath := '';
  Bmp := CreateRenderedWallpaperBitmap(SourcePath, Config);
  if Bmp = nil then Exit;
  try
    Result := RenderWallpaperFromBitmap(Bmp, OutputDir, False, ToggleSlot, OutputPath);
  finally
    Bmp.Free;
  end;
end;

function RenderMultiMonitorWallpapers(const SourcePaths: array of string;
  const OutputDir: string; Config: TWallCycleConfig; UsePerMonitorFiles: Boolean;
  var ToggleSlot: Integer; out OutputPaths: TStringList): Boolean;
var
  Dir, OutPath, PrevPath, ImgPath: string;
  I, MonCount, PrimIdx, PrevSlot, MinL, MinT: Integer;
  Mons: TDisplayMonitorArray;
  Bmp, SpanBmp, SliceBmp: TBitmap;
  SrcSlice, DstSlice: TRect;
begin
  Result := False;
  OutputPaths := TStringList.Create;
  if (Config = nil) or (Length(SourcePaths) = 0) then Exit;

  GetDisplayMonitors(Mons);
  MonCount := Length(Mons);

  // Per-monitor pixel-exact files for ALL modes (Mirror, Distinct, AND Span!)
  if UsePerMonitorFiles and (MonCount > 1) then
  begin
    Dir := IncludeTrailingPathDelimiter(OutputDir);
    ForceDirectories(Dir);

    PrimIdx := 0;
    MinL := MaxInt;
    MinT := MaxInt;
    for I := 0 to MonCount - 1 do
    begin
      if Mons[I].Primary then PrimIdx := I;
      if Mons[I].Left < MinL then MinL := Mons[I].Left;
      if Mons[I].Top < MinT then MinT := Mons[I].Top;
    end;

    PrevSlot := ToggleSlot;
    ToggleSlot := (ToggleSlot + 1) mod 2;

    if Config.MultiMonitorMode = mmSpan then
    begin
      SpanBmp := CreateMultiMonitorCompositeBitmap(SourcePaths, mmSpan, Config, True);
      if SpanBmp = nil then Exit;
      try
        for I := 0 to MonCount - 1 do
        begin
          SliceBmp := TBitmap.Create;
          try
            SliceBmp.PixelFormat := pf24bit;
            SliceBmp.SetSize(Mons[I].Width, Mons[I].Height);
            SrcSlice := Rect(Mons[I].Left - MinL, Mons[I].Top - MinT,
                             Mons[I].Left - MinL + Mons[I].Width,
                             Mons[I].Top - MinT + Mons[I].Height);
            DstSlice := Rect(0, 0, Mons[I].Width, Mons[I].Height);
            SliceBmp.Canvas.CopyRect(DstSlice, SpanBmp.Canvas, SrcSlice);
            OutPath := Dir + Format('wallcycle_active_%d_mon%d.png', [ToggleSlot, I]);
            if SaveBitmapFastPNG(SliceBmp, OutPath) then
            begin
              OutputPaths.Add(OutPath);
              PrevPath := Dir + Format('wallcycle_active_%d_mon%d.png', [PrevSlot, I]);
              if (PrevPath <> OutPath) and FileExists(PrevPath) then
                DeleteFile(PrevPath);
            end;
          finally
            SliceBmp.Free;
          end;
        end;
      finally
        SpanBmp.Free;
      end;
      Result := OutputPaths.Count > 0;
      Exit;
    end;

    for I := 0 to MonCount - 1 do
    begin
      if Config.MultiMonitorMode = mmIndependent then
        ImgPath := SourcePaths[I mod Length(SourcePaths)]
      else
        ImgPath := SourcePaths[0];
      if not FileExists(ImgPath) then
        ImgPath := SourcePaths[0];
      Bmp := CreateRenderedWallpaperBitmapForSize(ImgPath, Mons[I].Width, Mons[I].Height,
        Config.OverlayEnabled and (I = PrimIdx), Config);
      if Bmp = nil then Continue;
      try
        OutPath := Dir + Format('wallcycle_active_%d_mon%d.png', [ToggleSlot, I]);
        if SaveBitmapFastPNG(Bmp, OutPath) then
        begin
          OutputPaths.Add(OutPath);
          PrevPath := Dir + Format('wallcycle_active_%d_mon%d.png', [PrevSlot, I]);
          if (PrevPath <> OutPath) and FileExists(PrevPath) then
            DeleteFile(PrevPath);
        end;
      finally
        Bmp.Free;
      end;
    end;
    Result := OutputPaths.Count > 0;
    Exit;
  end;

  Bmp := CreateMultiMonitorCompositeBitmap(SourcePaths, Config.MultiMonitorMode, Config);
  if Bmp = nil then Exit;
  try
    if RenderWallpaperFromBitmap(Bmp, OutputDir, False, ToggleSlot, OutPath) then
    begin
      OutputPaths.Add(OutPath);
      Result := True;
    end;
  finally
    Bmp.Free;
  end;
end;

end.
