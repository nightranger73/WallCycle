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
    RadioCorner: TRadioGroup;
    ChkTagOverlayEnabled: TCheckBox;
    SpinTagWidth: TSpinEdit;
    SpinTagFontSize: TSpinEdit;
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

procedure UpdateOverlayPreviewWidgets(const W: TOverlayPreviewWidgets;
  out OpacityControlsEnabled: Boolean);
var
  TransparentChecked, TransparentBg, AlignRight, ShowTags: Boolean;
  TimeFmt, DateFmt, TimeStr, DateStr, TimeFontName, DateFontName: string;
  TimeSpinVal, DateSpinVal, TimePt, DatePt, TagWidthVal, TagFontVal, EstCols: Integer;
  AvailW, AvailH, CardW, CardX, TagsW, TagsX: Integer;
  CardColor: TColor;
  CardBevel: TBevelCut;
  TextAlign: TAlignment;
  TagSample: string;
begin
  TransparentChecked := Assigned(W.ChkOverlayTransparentBg) and W.ChkOverlayTransparentBg.Checked;
  OpacityControlsEnabled := not TransparentChecked;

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
  TimePt := EnsureRange(Round(TimeSpinVal * 0.52), 11, 24);
  DatePt := EnsureRange(Round(DateSpinVal * 0.68), 8, 13);

  TransparentBg := TransparentChecked or
                   (Assigned(W.TrackOpacity) and (W.TrackOpacity.Position = 0));
  AlignRight := Assigned(W.RadioCorner) and (W.RadioCorner.ItemIndex in [1, 3]);
  ShowTags := Assigned(W.ChkTagOverlayEnabled) and W.ChkTagOverlayEnabled.Checked;

  if TransparentBg then
  begin
    CardColor := TColor($00281A12);
    CardBevel := bvNone;
  end
  else
  begin
    CardColor := TColor($00160E0A);
    CardBevel := bvRaised;
  end;

  if AlignRight then
    TextAlign := taRightJustify
  else
    TextAlign := taLeftJustify;

  AvailW := Max(240, W.PanelOverlayPreview.ClientWidth);
  AvailH := Max(90, W.PanelOverlayPreview.ClientHeight);

  if ShowTags then
  begin
    TagsW := EnsureRange(Round(AvailW * 0.38), 118, 160);
    CardW := Max(110, AvailW - TagsW - 28);
  end
  else
  begin
    TagsW := 136;
    CardW := EnsureRange(AvailW - 24, 160, 260);
  end;

  if AlignRight then
  begin
    CardX := Max(10, AvailW - CardW - 10);
    TagsX := 10;
  end
  else
  begin
    CardX := 10;
    TagsX := Max(10, AvailW - TagsW - 10);
  end;

  if Assigned(W.PanelPreviewCard) then
  begin
    if W.PanelPreviewCard.Color <> CardColor then
      W.PanelPreviewCard.Color := CardColor;
    if W.PanelPreviewCard.BevelOuter <> CardBevel then
      W.PanelPreviewCard.BevelOuter := CardBevel;
    if W.PanelPreviewCard.Width <> CardW then
      W.PanelPreviewCard.Width := CardW;
    if W.PanelPreviewCard.Left <> CardX then
      W.PanelPreviewCard.Left := CardX;
    W.PanelPreviewCard.Top := Max(8, (AvailH - W.PanelPreviewCard.Height) div 2);
  end;

  if Assigned(W.LblPreviewTime) then
  begin
    if W.LblPreviewTime.Width <> Max(60, CardW - 20) then
      W.LblPreviewTime.Width := Max(60, CardW - 20);
    if W.LblPreviewTime.Alignment <> TextAlign then
      W.LblPreviewTime.Alignment := TextAlign;
    if W.LblPreviewTime.Font.Name <> TimeFontName then
      W.LblPreviewTime.Font.Name := TimeFontName;
    if W.LblPreviewTime.Font.Size <> TimePt then
      W.LblPreviewTime.Font.Size := TimePt;
    if W.LblPreviewTime.Caption <> TimeStr then
      W.LblPreviewTime.Caption := TimeStr;
  end;

  if Assigned(W.LblPreviewDate) then
  begin
    if W.LblPreviewDate.Width <> Max(60, CardW - 20) then
      W.LblPreviewDate.Width := Max(60, CardW - 20);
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
      if W.PanelPreviewTags.Width <> TagsW then
        W.PanelPreviewTags.Width := TagsW;
      if W.PanelPreviewTags.Left <> TagsX then
        W.PanelPreviewTags.Left := TagsX;
      W.PanelPreviewTags.Top := Max(8, (AvailH - W.PanelPreviewTags.Height) div 2);

      TagWidthVal := SafeReadSpinValue(W.SpinTagWidth, 480, 160, 1600);
      TagFontVal := SafeReadSpinValue(W.SpinTagFontSize, 11, 8, 36);
      EstCols := EnsureRange(TagWidthVal div Max(110, TagFontVal * 11), 1, 6);

      if Assigned(W.LblPreviewTagsHdr) then
      begin
        if W.LblPreviewTagsHdr.Width <> Max(48, TagsW - 16) then
          W.LblPreviewTagsHdr.Width := Max(48, TagsW - 16);
        if W.LblPreviewTagsHdr.Font.Name <> DateFontName then
          W.LblPreviewTagsHdr.Font.Name := DateFontName;
        W.LblPreviewTagsHdr.Caption := Format('Tags (~%d col)', [EstCols]);
      end;

      if Assigned(W.LblPreviewTagsBody) then
      begin
        if W.LblPreviewTagsBody.Width <> Max(48, TagsW - 16) then
          W.LblPreviewTagsBody.Width := Max(48, TagsW - 16);
        if W.LblPreviewTagsBody.Font.Name <> DateFontName then
          W.LblPreviewTagsBody.Font.Name := DateFontName;
        if EstCols >= 2 then
          TagSample := '#landscape  #night' + LineEnding + '#mountains  #stars' + LineEnding + '#dark  #nature'
        else
          TagSample := '#landscape' + LineEnding + '#night' + LineEnding + '#mountains';
        if W.LblPreviewTagsBody.Caption <> TagSample then
          W.LblPreviewTagsBody.Caption := TagSample;
      end;
    end;
  end;
end;

procedure DrawFontComboBoxItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  CB: TComboBox;
  FontName, LabelText: string;
  TextY: Integer;
  IsHighlight: Boolean;
begin
  if not (Control is TComboBox) then Exit;
  CB := TComboBox(Control);
  if (CB.Canvas = nil) or (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  if (Index < 0) or (Index >= CB.Items.Count) then Exit;

  try
    IsHighlight := (odSelected in State) and (not (odComboBoxEdit in State) or CB.Focused);
    CB.Canvas.Brush.Style := bsSolid;
    if IsHighlight then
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
