unit uOverlayPreview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Controls, Graphics, ComCtrls, StdCtrls, ExtCtrls, Spin, LCLType,
  uImageOverlay;

type
  TOverlayPreviewWidgets = record
    PanelOverlayPreview: TPanel;
    PanelPreviewCard: TPanel;
    LblPreviewTime: TLabel;
    LblPreviewDate: TLabel;
    PanelPreviewTags: TPanel;
    LblPreviewTagsHdr: TLabel;
    LblPreviewTagsBody: TLabel;
    LblOverlayOverlapWarn: TLabel;
    ChkOverlayEnabled: TCheckBox;
    ChkOverlayTransparentBg: TCheckBox;
    TrackOpacity: TTrackBar;
    LblOpacity: TLabel;
    EditTimeFmt: TEdit;
    EditDateFmt: TEdit;
    ChkShowSeconds: TCheckBox;
    ComboTimeFont: TComboBox;
    ComboDateFont: TComboBox;
    SpinTimeFontSize: TSpinEdit;
    SpinDateFontSize: TSpinEdit;
    ComboClockCorner: TComboBox;
    SpinMarginX: TSpinEdit;
    SpinMarginY: TSpinEdit;
    ChkTagOverlayEnabled: TCheckBox;
    ComboTagCorner: TComboBox;
    SpinTagWidth: TSpinEdit;
    SpinTagFontSize: TSpinEdit;
    SpinTagMarginX: TSpinEdit;
    SpinTagMarginY: TSpinEdit;
  end;

function SafeReadSpinValue(SE: TSpinEdit; DefaultVal, MinVal, MaxVal: Integer): Integer;
function GetComboSelectedFontName(CB: TComboBox; const Fallback: string): string;
procedure UpdateOverlayPreviewWidgets(const W: TOverlayPreviewWidgets;
  out OpacityControlsEnabled: Boolean);
procedure DrawFontComboBoxItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);

implementation

function SafeReadSpinValue(SE: TSpinEdit; DefaultVal, MinVal, MaxVal: Integer): Integer;
begin
  Result := DefaultVal;
  if not Assigned(SE) then Exit;
  try
    Result := EnsureRange(SE.Value, MinVal, MaxVal);
  except
    Result := DefaultVal;
  end;
end;

function GetComboSelectedFontName(CB: TComboBox; const Fallback: string): string;
begin
  Result := Fallback;
  if not Assigned(CB) then Exit;
  if (CB.ItemIndex >= 0) and (CB.ItemIndex < CB.Items.Count) then
    Result := Trim(CB.Items[CB.ItemIndex])
  else
    Result := Trim(CB.Text);
  if Result = '' then
    Result := Fallback;
end;

function BlendPreviewColor(BgR, BgG, BgB, FgR, FgG, FgB: Integer; Alpha01: Double): TColor;
var
  A: Double;
  R, G, B: Byte;
begin
  A := EnsureRange(Alpha01, 0.0, 1.0);
  R := Byte(EnsureRange(Round(BgR * (1.0 - A) + FgR * A), 0, 255));
  G := Byte(EnsureRange(Round(BgG * (1.0 - A) + FgG * A), 0, 255));
  B := Byte(EnsureRange(Round(BgB * (1.0 - A) + FgB * A), 0, 255));
  Result := RGBToColor(R, G, B);
end;

procedure UpdateOverlayPreviewWidgets(const W: TOverlayPreviewWidgets;
  out OpacityControlsEnabled: Boolean);
const
  BG_R = 30;
  BG_G = 42;
  BG_B = 58;
  CARD_R = 8;
  CARD_G = 11;
  CARD_B = 18;
  MIN_PAD = 4;
  MIN_GAP = 8;
var
  ShowClock, TransparentChecked, TransparentBg, ShowTags: Boolean;
  ClockCorner, TagCorner, OpacityPos, Pct: Integer;
  ClockMarginX, ClockMarginY, TagMarginX, TagMarginY: Integer;
  DeltaX, DeltaY, AbsDX, AbsDY, DynGap, SlidePx: Integer;
  RefW, RefH: Integer;
  PrevClockR, PrevTagR, InterR: TRect;
  TimeFmt, DateFmt, TimeStr, DateStr, TimeFontName, DateFontName: string;
  TimeSpinVal, DateSpinVal, TimePt, DatePt, TagWidthVal, TagFontVal, TagPt, EstCols: Integer;
  AvailW, AvailH, CardW, CardH, CardX, CardY, TimeH, DateH: Integer;
  TagsW, TagsH, TagsX, TagsY: Integer;
  ScaleX, ScaleY: Double;
  CardColor, BgColor: TColor;
  CardBevel: TBevelCut;
  TextAlign: TAlignment;
  TagSample, OpLabel: string;
  IsTopCorner, IsLeftCorner, ShowOverlapWarn: Boolean;

  function PlaceCornerX(Corner, BoxW, MarginX, TotalW: Integer): Integer;
  begin
    if Corner in [1, 3] then
      Result := TotalW - BoxW - MarginX
    else
      Result := MarginX;
  end;

  function PlaceCornerY(Corner, BoxH, MarginY, TotalH: Integer): Integer;
  begin
    if Corner in [2, 3] then
      Result := TotalH - BoxH - MarginY
    else
      Result := MarginY;
  end;

begin
  ShowClock := (not Assigned(W.ChkOverlayEnabled)) or W.ChkOverlayEnabled.Checked;
  TransparentChecked := Assigned(W.ChkOverlayTransparentBg) and W.ChkOverlayTransparentBg.Checked;
  OpacityControlsEnabled := ShowClock and (not TransparentChecked);

  if Assigned(W.TrackOpacity) then
    OpacityPos := EnsureRange(W.TrackOpacity.Position, 0, 255)
  else
    OpacityPos := 175;

  if Assigned(W.LblOpacity) then
  begin
    if TransparentChecked or (OpacityPos = 0) then
      OpLabel := 'Card backdrop opacity: Transparent (0%)'
    else
    begin
      Pct := Round((OpacityPos * 100.0) / 255.0);
      OpLabel := Format('Card backdrop opacity: %d%% (%d/255)', [Pct, OpacityPos]);
    end;
    if W.LblOpacity.Caption <> OpLabel then
      W.LblOpacity.Caption := OpLabel;
  end;

  if not Assigned(W.PanelOverlayPreview) then Exit;

  EnsureLocalizedDateNames;
  if Assigned(W.EditTimeFmt) then
    TimeFmt := Trim(W.EditTimeFmt.Text)
  else
    TimeFmt := 'hh:nn';
  if TimeFmt = '' then TimeFmt := 'hh:nn';
  if Assigned(W.ChkShowSeconds) and W.ChkShowSeconds.Checked and (Pos('ss', LowerCase(TimeFmt)) = 0) then
    TimeFmt := TimeFmt + ':ss';

  if Assigned(W.EditDateFmt) then
    DateFmt := Trim(W.EditDateFmt.Text)
  else
    DateFmt := 'ddd dd mmm yyyy';
  if DateFmt = '' then DateFmt := 'ddd dd mmm yyyy';

  try
    TimeStr := FormatDateTime(TimeFmt, Now);
  except
    TimeStr := '12:34';
  end;
  try
    DateStr := FormatDateTime(DateFmt, Now);
  except
    DateStr := 'Mon 23 Nov 2026';
  end;

  TimeFontName := GetComboSelectedFontName(W.ComboTimeFont, 'Sans');
  DateFontName := GetComboSelectedFontName(W.ComboDateFont, 'Sans');
  TimeSpinVal := SafeReadSpinValue(W.SpinTimeFontSize, 32, 10, 144);
  DateSpinVal := SafeReadSpinValue(W.SpinDateFontSize, 14, 8, 96);
  TimePt := EnsureRange(Round(TimeSpinVal * 0.42), 10, 20);
  DatePt := EnsureRange(Round(DateSpinVal * 0.58), 8, 11);

  if Assigned(W.ComboClockCorner) and (W.ComboClockCorner.ItemIndex >= 0) then
    ClockCorner := EnsureRange(W.ComboClockCorner.ItemIndex, 0, 3)
  else
    ClockCorner := 1; // Top-right default

  if Assigned(W.ComboTagCorner) and (W.ComboTagCorner.ItemIndex >= 0) then
    TagCorner := EnsureRange(W.ComboTagCorner.ItemIndex, 0, 3)
  else
    TagCorner := 2; // Bottom-left default

  ClockMarginX := SafeReadSpinValue(W.SpinMarginX, 40, 0, 400);
  ClockMarginY := SafeReadSpinValue(W.SpinMarginY, 40, 0, 400);
  TagMarginX := SafeReadSpinValue(W.SpinTagMarginX, 40, 0, 400);
  TagMarginY := SafeReadSpinValue(W.SpinTagMarginY, 40, 0, 400);

  TagWidthVal := SafeReadSpinValue(W.SpinTagWidth, 480, 160, 1600);
  TagFontVal := SafeReadSpinValue(W.SpinTagFontSize, 11, 8, 36);
  EstCols := EnsureRange(TagWidthVal div Max(110, TagFontVal * 11), 1, 6);
  TagPt := EnsureRange(Round(TagFontVal * 0.70), 7, 10);

  ShowTags := Assigned(W.ChkTagOverlayEnabled) and W.ChkTagOverlayEnabled.Checked;
  TransparentBg := TransparentChecked or (OpacityPos = 0);

  BgColor := RGBToColor(BG_R, BG_G, BG_B);
  if W.PanelOverlayPreview.Color <> BgColor then
    W.PanelOverlayPreview.Color := BgColor;

  if TransparentBg then
  begin
    CardColor := BgColor;
    CardBevel := bvNone;
  end
  else
  begin
    CardColor := BlendPreviewColor(BG_R, BG_G, BG_B, CARD_R, CARD_G, CARD_B, OpacityPos / 255.0);
    CardBevel := bvRaised;
  end;

  if ClockCorner in [1, 3] then
    TextAlign := taRightJustify
  else
    TextAlign := taLeftJustify;

  // Map desktop margins proportionally into the preview canvas while preserving readability
  GetTargetScreenSize(RefW, RefH);
  if RefW < 800 then RefW := 1920;
  if RefH < 600 then RefH := 1080;

  AvailW := Max(240, W.PanelOverlayPreview.ClientWidth);
  AvailH := Max(140, W.PanelOverlayPreview.ClientHeight);
  ScaleX := AvailW / RefW;
  ScaleY := AvailH / RefH;

  TimeH := Max(24, Round(TimePt * 1.58) + 4);
  DateH := Max(16, Round(DatePt * 1.55) + 4);
  CardH := Min((AvailH - MIN_PAD * 2 - MIN_GAP) div 2, TimeH + DateH + 12);
  CardH := Max(52, Min(AvailH - MIN_PAD * 2, CardH));
  CardW := EnsureRange(Round(AvailW * 0.48), 134, 186);

  TagsW := EnsureRange(Round(AvailW * (0.34 + 0.14 * (TagWidthVal / 1600.0))), 122, Min(176, AvailW - MIN_PAD * 2));
  TagsH := EnsureRange(62 + (TagPt - 7) * 5, 58, Min((AvailH - MIN_PAD * 2 - MIN_GAP) div 2, 92));

  CardX := EnsureRange(PlaceCornerX(ClockCorner, CardW, Max(MIN_PAD, Round(ClockMarginX * ScaleX)), AvailW),
                       MIN_PAD, Max(MIN_PAD, AvailW - CardW - MIN_PAD));
  CardY := EnsureRange(PlaceCornerY(ClockCorner, CardH, Max(MIN_PAD, Round(ClockMarginY * ScaleY)), AvailH),
                       MIN_PAD, Max(MIN_PAD, AvailH - CardH - MIN_PAD));

  TagsX := EnsureRange(PlaceCornerX(TagCorner, TagsW, Max(MIN_PAD, Round(TagMarginX * ScaleX)), AvailW),
                       MIN_PAD, Max(MIN_PAD, AvailW - TagsW - MIN_PAD));
  TagsY := EnsureRange(PlaceCornerY(TagCorner, TagsH, Max(MIN_PAD, Round(TagMarginY * ScaleY)), AvailH),
                       MIN_PAD, Max(MIN_PAD, AvailH - TagsH - MIN_PAD));

  ShowOverlapWarn := False;

  // When both overlays share the same corner, use their independent X/Y margin offsets
  // directly (DeltaY = TagMarginY - ClockMarginY, DeltaX = TagMarginX - ClockMarginX)
  // to determine relative stacking order and clear separation in the preview.
  if ShowClock and ShowTags then
  begin
    if ClockCorner = TagCorner then
    begin
      DeltaY := TagMarginY - ClockMarginY;
      DeltaX := TagMarginX - ClockMarginX;
      AbsDY := Abs(DeltaY);
      AbsDX := Abs(DeltaX);
      IsTopCorner := ClockCorner in [0, 1];
      IsLeftCorner := ClockCorner in [0, 2];

      if (AbsDY >= 50) or ((AbsDY > 0) and (AbsDY >= AbsDX)) then
      begin
        // Vertical separation by Y margin difference:
        // - Top corners: smaller MarginY is higher (closer to top), larger MarginY is below it
        // - Bottom corners: smaller MarginY is lower (closer to bottom), larger MarginY is above it
        if AbsDY >= 50 then
        begin
          DynGap := EnsureRange(6 + Round((AbsDY - 50) * 0.14), 6, 36);
          if DeltaY > 0 then
          begin
            // TagMarginY > ClockMarginY: Clock stays near edge, Tags offset away from edge
            if IsTopCorner then
            begin
              if CardY + CardH + DynGap + TagsH > AvailH - MIN_PAD then
                CardY := Max(MIN_PAD, AvailH - MIN_PAD - TagsH - DynGap - CardH);
              TagsY := Min(AvailH - MIN_PAD - TagsH, CardY + CardH + DynGap);
            end
            else
            begin
              if CardY - DynGap - TagsH < MIN_PAD then
                CardY := Min(AvailH - MIN_PAD - CardH, MIN_PAD + TagsH + DynGap);
              TagsY := Max(MIN_PAD, CardY - DynGap - TagsH);
            end;
          end
          else
          begin
            // ClockMarginY > TagMarginY: Tags stays near edge, Clock offset away from edge
            if IsTopCorner then
            begin
              if TagsY + TagsH + DynGap + CardH > AvailH - MIN_PAD then
                TagsY := Max(MIN_PAD, AvailH - MIN_PAD - CardH - DynGap - TagsH);
              CardY := Min(AvailH - MIN_PAD - CardH, TagsY + TagsH + DynGap);
            end
            else
            begin
              if TagsY - DynGap - CardH < MIN_PAD then
                TagsY := Min(AvailH - MIN_PAD - TagsH, MIN_PAD + CardH + DynGap);
              CardY := Max(MIN_PAD, TagsY - DynGap - CardH);
            end;
          end;
          ShowOverlapWarn := False;
        end
        else
        begin
          // Small Y offset (< 50px): slide smoothly along the Y direction while still warning
          if DeltaY > 0 then
          begin
            SlidePx := Round((AbsDY / 50.0) * (CardH + 6));
            if IsTopCorner then
              TagsY := EnsureRange(CardY + SlidePx, MIN_PAD, Max(MIN_PAD, AvailH - MIN_PAD - TagsH))
            else
              TagsY := EnsureRange(CardY - SlidePx, MIN_PAD, Max(MIN_PAD, AvailH - MIN_PAD - TagsH));
          end
          else
          begin
            SlidePx := Round((AbsDY / 50.0) * (TagsH + 6));
            if IsTopCorner then
              CardY := EnsureRange(TagsY + SlidePx, MIN_PAD, Max(MIN_PAD, AvailH - MIN_PAD - CardH))
            else
              CardY := EnsureRange(TagsY - SlidePx, MIN_PAD, Max(MIN_PAD, AvailH - MIN_PAD - CardH));
          end;
          PrevClockR := Rect(CardX, CardY, CardX + CardW, CardY + CardH);
          PrevTagR := Rect(TagsX, TagsY, TagsX + TagsW, TagsY + TagsH);
          ShowOverlapWarn := IntersectRect(InterR, PrevClockR, PrevTagR);
        end;
      end
      else if AbsDX >= 100 then
      begin
        // Horizontal separation by X margin difference in the same corner
        DynGap := EnsureRange(6 + Round((AbsDX - 100) * 0.10), 6, 24);
        if CardW + TagsW + DynGap > AvailW - MIN_PAD * 2 then
        begin
          CardW := Max(112, (AvailW - MIN_PAD * 2 - DynGap) div 2);
          TagsW := Max(112, AvailW - MIN_PAD * 2 - DynGap - CardW);
        end;
        if DeltaX > 0 then
        begin
          // TagMarginX > ClockMarginX: Clock closer to horizontal edge, Tags further inward
          if IsLeftCorner then
          begin
            CardX := EnsureRange(CardX, MIN_PAD, Max(MIN_PAD, AvailW - MIN_PAD - TagsW - DynGap - CardW));
            TagsX := Min(AvailW - MIN_PAD - TagsW, CardX + CardW + DynGap);
          end
          else
          begin
            CardX := EnsureRange(CardX, MIN_PAD + TagsW + DynGap, Max(MIN_PAD, AvailW - MIN_PAD - CardW));
            TagsX := Max(MIN_PAD, CardX - DynGap - TagsW);
          end;
        end
        else
        begin
          // ClockMarginX > TagMarginX: Tags closer to horizontal edge, Clock further inward
          if IsLeftCorner then
          begin
            TagsX := EnsureRange(TagsX, MIN_PAD, Max(MIN_PAD, AvailW - MIN_PAD - CardW - DynGap - TagsW));
            CardX := Min(AvailW - MIN_PAD - CardW, TagsX + TagsW + DynGap);
          end
          else
          begin
            TagsX := EnsureRange(TagsX, MIN_PAD + CardW + DynGap, Max(MIN_PAD, AvailW - MIN_PAD - TagsW));
            CardX := Max(MIN_PAD, TagsX - DynGap - CardW);
          end;
        end;
        ShowOverlapWarn := False;
      end
      else
      begin
        // Same corner with matching / nearly identical X & Y margins -> real overlap
        PrevClockR := Rect(CardX, CardY, CardX + CardW, CardY + CardH);
        PrevTagR := Rect(TagsX, TagsY, TagsX + TagsW, TagsY + TagsH);
        ShowOverlapWarn := IntersectRect(InterR, PrevClockR, PrevTagR);
      end;
    end
    else
    begin
      // Different corners: warn only if extreme margins make them collide
      PrevClockR := Rect(CardX, CardY, CardX + CardW, CardY + CardH);
      PrevTagR := Rect(TagsX, TagsY, TagsX + TagsW, TagsY + TagsH);
      ShowOverlapWarn := IntersectRect(InterR, PrevClockR, PrevTagR);
    end;
  end;

  if Assigned(W.PanelPreviewCard) then
  begin
    if W.PanelPreviewCard.Visible <> ShowClock then
      W.PanelPreviewCard.Visible := ShowClock;
    if ShowClock then
    begin
      if W.PanelPreviewCard.Color <> CardColor then
        W.PanelPreviewCard.Color := CardColor;
      if W.PanelPreviewCard.BevelOuter <> CardBevel then
        W.PanelPreviewCard.BevelOuter := CardBevel;
      W.PanelPreviewCard.SetBounds(CardX, CardY, CardW, CardH);
    end;
  end;

  if ShowClock and Assigned(W.LblPreviewTime) then
  begin
    W.LblPreviewTime.SetBounds(8, 5, Max(60, CardW - 16), TimeH);
    if W.LblPreviewTime.Alignment <> TextAlign then
      W.LblPreviewTime.Alignment := TextAlign;
    if W.LblPreviewTime.Font.Name <> TimeFontName then
      W.LblPreviewTime.Font.Name := TimeFontName;
    if W.LblPreviewTime.Font.Size <> TimePt then
      W.LblPreviewTime.Font.Size := TimePt;
    if W.LblPreviewTime.Caption <> TimeStr then
      W.LblPreviewTime.Caption := TimeStr;
  end;

  if ShowClock and Assigned(W.LblPreviewDate) then
  begin
    W.LblPreviewDate.SetBounds(8, 5 + TimeH + 2, Max(60, CardW - 16), DateH);
    if W.LblPreviewDate.Alignment <> TextAlign then
      W.LblPreviewDate.Alignment := TextAlign;
    if W.LblPreviewDate.Font.Name <> DateFontName then
      W.LblPreviewDate.Font.Name := DateFontName;
    if W.LblPreviewDate.Font.Size <> DatePt then
      W.LblPreviewDate.Font.Size := DatePt;
    if W.LblPreviewDate.Caption <> DateStr then
      W.LblPreviewDate.Caption := DateStr;
  end;

  if Assigned(W.PanelPreviewTags) then
  begin
    if W.PanelPreviewTags.Visible <> ShowTags then
      W.PanelPreviewTags.Visible := ShowTags;
    if ShowTags then
    begin
      if W.PanelPreviewTags.Color <> CardColor then
        W.PanelPreviewTags.Color := CardColor;
      if W.PanelPreviewTags.BevelOuter <> CardBevel then
        W.PanelPreviewTags.BevelOuter := CardBevel;
      W.PanelPreviewTags.SetBounds(TagsX, TagsY, TagsW, TagsH);

      if Assigned(W.LblPreviewTagsHdr) then
      begin
        W.LblPreviewTagsHdr.SetBounds(8, 5, Max(48, TagsW - 16), Max(16, TagPt + 7));
        if W.LblPreviewTagsHdr.Font.Name <> DateFontName then
          W.LblPreviewTagsHdr.Font.Name := DateFontName;
        if W.LblPreviewTagsHdr.Font.Size <> Max(8, TagPt) then
          W.LblPreviewTagsHdr.Font.Size := Max(8, TagPt);
        W.LblPreviewTagsHdr.Caption := Format('Info / Tags (~%d col)', [EstCols]);
      end;

      if Assigned(W.LblPreviewTagsBody) then
      begin
        W.LblPreviewTagsBody.SetBounds(8, Max(21, TagPt + 12), Max(48, TagsW - 16), Max(22, TagsH - (TagPt + 16)));
        if W.LblPreviewTagsBody.Font.Name <> DateFontName then
          W.LblPreviewTagsBody.Font.Name := DateFontName;
        if W.LblPreviewTagsBody.Font.Size <> TagPt then
          W.LblPreviewTagsBody.Font.Size := TagPt;
        if EstCols >= 2 then
          TagSample := '#landscape  #night' + LineEnding + '#mountains  #stars' + LineEnding + '#dark  #nature'
        else
          TagSample := '#landscape' + LineEnding + '#night' + LineEnding + '#mountains';
        if W.LblPreviewTagsBody.Caption <> TagSample then
          W.LblPreviewTagsBody.Caption := TagSample;
      end;
    end;
  end;

  if Assigned(W.LblOverlayOverlapWarn) then
  begin
    if W.LblOverlayOverlapWarn.Visible <> ShowOverlapWarn then
      W.LblOverlayOverlapWarn.Visible := ShowOverlapWarn;
  end;
end;

procedure DrawFontComboBoxItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  CB: TComboBox;
  FontName, LabelText: string;
  TextY: Integer;
  IsHighlight, IsDisabled: Boolean;
begin
  if not (Control is TComboBox) then Exit;
  CB := TComboBox(Control);
  if (CB.Canvas = nil) or (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  if (Index < 0) or (Index >= CB.Items.Count) then Exit;

  try
    IsDisabled := (odDisabled in State) or (not CB.Enabled);
    IsHighlight := (not IsDisabled) and (odSelected in State) and
                   (not (odComboBoxEdit in State) or CB.Focused);
    CB.Canvas.Brush.Style := bsSolid;
    if IsDisabled then
    begin
      CB.Canvas.Brush.Color := clBtnFace;
      CB.Canvas.Font.Color := clGrayText;
    end
    else if IsHighlight then
    begin
      CB.Canvas.Brush.Color := clHighlight;
      CB.Canvas.Font.Color := clHighlightText;
    end
    else
    begin
      CB.Canvas.Brush.Color := clWindow;
      CB.Canvas.Font.Color := clWindowText;
    end;
    CB.Canvas.FillRect(ARect);

    FontName := CB.Items[Index];
    if Trim(FontName) = '' then FontName := 'Sans';
    CB.Canvas.Font.Name := FontName;
    CB.Canvas.Font.Size := 10;
    CB.Canvas.Font.Style := [];
    {$IFDEF WINDOWS}
    CB.Canvas.Font.Quality := fqAntialiased;
    {$ENDIF}

    if odComboBoxEdit in State then
      LabelText := FontName
    else
      LabelText := FontName + '  -  12:34';

    TextY := ARect.Top + Max(0, (ARect.Bottom - ARect.Top - CB.Canvas.TextHeight(LabelText)) div 2);
    CB.Canvas.TextRect(ARect, ARect.Left + 6, TextY, LabelText);
  except
  end;
end;

end.
