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
  Dlg := TForm.CreateNew(AOwner);
  try
    Dlg.Caption := 'WallCycle — GNOME Shell Extension Installed';
    Dlg.BorderStyle := bsDialog;
    Dlg.Position := poScreenCenter;
    Dlg.ClientWidth := 560;
    Dlg.ClientHeight := 230;

    LblInfo := TLabel.Create(Dlg);
    LblInfo.Parent := Dlg;
    LblInfo.Left := 16;
    LblInfo.Top := 14;
    LblInfo.Width := 528;
    LblInfo.Height := 112;
    LblInfo.AutoSize := False;
    LblInfo.WordWrap := True;
    LblInfo.Caption :=
      'GNOME / Mutter was detected and WallCycle has automatically copied its GNOME Shell extension to:' +
      LineEnding + DestDir + LineEnding + LineEnding +
      '1. Log out and log back in (required on GNOME Wayland so GNOME Shell detects the new extension).' + LineEnding +
      '2. After logging back in, run this command in a terminal to enable it and restart WallCycle:';

    EdtCmd := TEdit.Create(Dlg);
    EdtCmd.Parent := Dlg;
    EdtCmd.Left := 16;
    EdtCmd.Top := 134;
    EdtCmd.Width := 528;
    EdtCmd.ReadOnly := True;
    EdtCmd.Text := EnableCmd;

    BtnCopy := TButton.Create(Dlg);
    BtnCopy.Parent := Dlg;
    BtnCopy.Left := 16;
    BtnCopy.Top := 178;
    BtnCopy.Width := 140;
    BtnCopy.Height := 32;
    BtnCopy.Caption := 'Copy Command';
    BtnCopy.OnClick := @Helper.OnCopyClick;

    BtnOk := TButton.Create(Dlg);
    BtnOk.Parent := Dlg;
    BtnOk.Left := 444;
    BtnOk.Top := 178;
    BtnOk.Width := 100;
    BtnOk.Height := 32;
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
  if AvailH > 80 then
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
