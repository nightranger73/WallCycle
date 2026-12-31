unit uPlatformDialogs;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Graphics, Clipbrd,
  uConfig, uWallpaperBackend;

type
  TWallCycleCliAction = (
    cliNone,
    cliNext,
    cliPrev,
    cliPause,
    cliResume,
    cliTogglePause,
    cliFavorite,
    cliBlacklist,
    cliApply,
    cliFetch,
    cliInfo,
    cliToggleTags,
    cliTagsOn,
    cliTagsOff,
    cliPicker,
    cliShow,
    cliMinimized,
    cliQuit,
    cliUnknown
  );

procedure ShowAppImageGnomeExtDialog(AOwner: TComponent; const DestDir, EnableCmd: string);
procedure UpdateMutterNoticeControls(Config: TWallCycleConfig; GrpTransitions: TGroupBox;
  CheckListTransitions: TControl; LblMutterNotice: TLabel);
function ParseWallCycleCliArg(const RawArg: string): TWallCycleCliAction;

implementation

type
  TAppImageCopyHelper = class
  private
    FCmd: string;
  public
    constructor Create(const ACmd: string);
    procedure OnCopyClick(Sender: TObject);
  end;

constructor TAppImageCopyHelper.Create(const ACmd: string);
begin
  inherited Create;
  FCmd := ACmd;
end;

procedure TAppImageCopyHelper.OnCopyClick(Sender: TObject);
begin
  if FCmd <> '' then
    Clipboard.AsText := FCmd;
  if Sender is TButton then
    TButton(Sender).Caption := 'Copied!';
end;

procedure ShowAppImageGnomeExtDialog(AOwner: TComponent; const DestDir, EnableCmd: string);
var
  Dlg: TForm;
  LblInfo: TLabel;
  EdtCmd: TEdit;
  BtnCopy, BtnOk: TButton;
  Helper: TAppImageCopyHelper;
begin
  Helper := TAppImageCopyHelper.Create(EnableCmd);
  Dlg := nil;
  try
    Dlg := TForm.CreateNew(nil);
    if AOwner is TForm then
      Dlg.PopupParent := TForm(AOwner);
    Dlg.Caption := 'WallCycle — GNOME Shell Extension Installed / Updated';
    Dlg.BorderStyle := bsDialog;
    Dlg.Position := poScreenCenter;
    Dlg.ClientWidth := Dlg.Scale96ToForm(580);
    Dlg.ClientHeight := Dlg.Scale96ToForm(250);

    LblInfo := TLabel.Create(Dlg);
    LblInfo.Parent := Dlg;
    LblInfo.Left := Dlg.Scale96ToForm(16);
    LblInfo.Top := Dlg.Scale96ToForm(14);
    LblInfo.Width := Dlg.ClientWidth - Dlg.Scale96ToForm(32);
    LblInfo.Height := Dlg.Scale96ToForm(124);
    LblInfo.AutoSize := False;
    LblInfo.WordWrap := True;
    LblInfo.Caption :=
      'GNOME / Mutter was detected and WallCycle has installed or updated its GNOME Shell extension in:' +
      LineEnding + DestDir + LineEnding + LineEnding +
      '1. Log out and log back in (required on GNOME Wayland so GNOME Shell loads the extension).' + LineEnding +
      '2. If not already enabled, run this command in a terminal and restart WallCycle:';

    EdtCmd := TEdit.Create(Dlg);
    EdtCmd.Parent := Dlg;
    EdtCmd.Left := Dlg.Scale96ToForm(16);
    EdtCmd.Top := Dlg.Scale96ToForm(146);
    EdtCmd.Width := Dlg.ClientWidth - Dlg.Scale96ToForm(32);
    EdtCmd.ReadOnly := True;
    EdtCmd.Text := EnableCmd;

    BtnCopy := TButton.Create(Dlg);
    BtnCopy.Parent := Dlg;
    BtnCopy.Left := Dlg.Scale96ToForm(16);
    BtnCopy.Top := Dlg.Scale96ToForm(196);
    BtnCopy.Width := Dlg.Scale96ToForm(150);
    BtnCopy.Height := Dlg.Scale96ToForm(34);
    BtnCopy.Caption := 'Copy Command';
    BtnCopy.OnClick := @Helper.OnCopyClick;

    BtnOk := TButton.Create(Dlg);
    BtnOk.Parent := Dlg;
    BtnOk.Left := Dlg.ClientWidth - Dlg.Scale96ToForm(116);
    BtnOk.Top := Dlg.Scale96ToForm(196);
    BtnOk.Width := Dlg.Scale96ToForm(100);
    BtnOk.Height := Dlg.Scale96ToForm(34);
    BtnOk.Caption := 'OK';
    BtnOk.ModalResult := mrOK;
    BtnOk.Default := True;
    BtnOk.Cancel := True;

    Dlg.ShowModal;
  finally
    Dlg.Free;
    Helper.Free;
  end;
end;

procedure UpdateMutterNoticeControls(Config: TWallCycleConfig; GrpTransitions: TGroupBox;
  CheckListTransitions: TControl; LblMutterNotice: TLabel);
var
  NoticeText: string;
  ExtActive, ShowNotice: Boolean;
  AvailH: Integer;
begin
  if (not Assigned(LblMutterNotice)) or (not Assigned(CheckListTransitions)) or
     (not Assigned(GrpTransitions)) or (Config = nil) then Exit;

  ShowNotice := GetMutterExtensionNotice(Config.LinuxBackend, NoticeText, ExtActive);
  LblMutterNotice.Visible := ShowNotice;
  if ShowNotice then
  begin
    LblMutterNotice.Caption := NoticeText;
    if ExtActive then
      LblMutterNotice.Font.Color := clHighlight
    else
      LblMutterNotice.Font.Color := $001A78D8;
  end;

  AvailH := GrpTransitions.ClientHeight - CheckListTransitions.Top - 10;
  if ShowNotice then
  begin
    LblMutterNotice.Top := GrpTransitions.ClientHeight - LblMutterNotice.Height - 8;
    AvailH := LblMutterNotice.Top - CheckListTransitions.Top - 8;
  end;
  if AvailH < 48 then
    AvailH := 48;
  CheckListTransitions.Height := AvailH;
end;

function ParseWallCycleCliArg(const RawArg: string): TWallCycleCliAction;
var
  Arg: string;
begin
  Arg := LowerCase(Trim(RawArg));
  if Arg = '' then Exit(cliNone);

  if (Arg = '--next') or (Arg = '-n') then
    Result := cliNext
  else if (Arg = '--previous') or (Arg = '--prev') or (Arg = '-p') then
    Result := cliPrev
  else if Arg = '--pause' then
    Result := cliPause
  else if Arg = '--resume' then
    Result := cliResume
  else if Arg = '--toggle-pause' then
    Result := cliTogglePause
  else if (Arg = '--favorite') or (Arg = '-f') then
    Result := cliFavorite
  else if (Arg = '--blacklist') or (Arg = '-b') then
    Result := cliBlacklist
  else if (Arg = '--apply') or (Arg = '--refresh') then
    Result := cliApply
  else if Arg = '--fetch' then
    Result := cliFetch
  else if (Arg = '--info') or (Arg = '--wallhaven-info') or
          (Arg = '--open-wallhaven') or (Arg = '-i') then
    Result := cliInfo
  else if (Arg = '--toggle-tags') or (Arg = '--tags') then
    Result := cliToggleTags
  else if Arg = '--tags-on' then
    Result := cliTagsOn
  else if Arg = '--tags-off' then
    Result := cliTagsOff
  else if (Arg = '--picker') or (Arg = '--pick') or (Arg = '--filmstrip') or (Arg = '-k') then
    Result := cliPicker
  else if Arg = '--show' then
    Result := cliShow
  else if Arg = '--minimized' then
    Result := cliMinimized
  else if (Arg = '--quit') or (Arg = '--exit') then
    Result := cliQuit
  else
    Result := cliUnknown;
end;

end.
