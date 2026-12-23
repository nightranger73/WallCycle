unit uWinScreensaver;

{$mode objfpc}{$H+}

interface

{$IFDEF WINDOWS}
uses
  Classes;

function TryRunWindowsScreensaver: Boolean;
procedure ShowWindowsScreensaverSetupDialog(AOwner: TComponent = nil);
{$ENDIF}

implementation

{$IFDEF WINDOWS}
uses
  Windows, Registry, Process, SysUtils, Math, Types, Graphics, Controls, Forms,
  StdCtrls, Spin, ExtCtrls, Dialogs, GL, GLExt,
  uConfig, uLuminanceFilter, uPlaylistScanner, uImageOverlay,
  uEmbeddedIcon, uShaderEngine, uLiveWallpaper;

type
  TScreensaverMode = (ssmNone, ssmRun, ssmConfig, ssmPreview, ssmNoOp);

  TwglCreateContextAttribsARB = function(hDC: HDC; hShareContext: HGLRC;
    attribList: PInteger): HGLRC; stdcall;
  TwglSwapIntervalEXT = function(interval: Integer): BOOL; stdcall;

const
  SCR_WM_MOUSEWHEEL = $020A;
  SCR_WGL_CONTEXT_MAJOR_VERSION_ARB = $2091;
  SCR_WGL_CONTEXT_MINOR_VERSION_ARB = $2092;
  SCR_WGL_CONTEXT_PROFILE_MASK_ARB  = $9126;
  SCR_WGL_CONTEXT_CORE_PROFILE_BIT_ARB = $00000001;
  SCR_GRACE_MS = 500;
  SCR_MOUSE_THRESHOLD_PX = 10;

var
  GScrWnd: HWND = 0;
  GScrPreview: Boolean = False;
  GScrShouldExit: Boolean = False;
  GScrNeedsRedraw: Boolean = False;
  GScrUseGL: Boolean = False;
  GScrStartTick: QWord = 0;
  GScrInitMouse: TPoint;
  GScrHasInitMouse: Boolean = False;
  GScrGdiBmp: TBitmap = nil;
  GScrGLModule: HMODULE = 0;

function ParseHwndArg(const S: string): HWND;
var
  U: QWord;
  I64: Int64;
  T: string;
begin
  T := Trim(S);
  if TryStrToQWord(T, U) then
    Result := HWND(PtrUInt(U))
  else if TryStrToInt64(T, I64) then
    Result := HWND(PtrInt(I64))
  else
    Result := 0;
end;

function ParseScreensaverCommand(out ParentHwnd: HWND): TScreensaverMode;
var
  Arg1, Tail: string;
  IsScrBinary: Boolean;
begin
  Result := ssmNone;
  ParentHwnd := 0;
  IsScrBinary := LowerCase(ExtractFileExt(ParamStr(0))) = '.scr';

  if ParamCount = 0 then
  begin
    // Windows convention: double-clicking a .scr with no args opens settings
    if IsScrBinary then
      Result := ssmConfig;
    Exit;
  end;

  Arg1 := LowerCase(Trim(ParamStr(1)));
  if (Arg1 = '/s') or (Arg1 = '-s') or (Arg1 = '--screensaver') then
    Exit(ssmRun);

  if (Arg1 = '/c') or (Arg1 = '-c') then
  begin
    if ParamCount >= 2 then
      ParentHwnd := ParseHwndArg(ParamStr(2));
    Exit(ssmConfig);
  end;

  if (Copy(Arg1, 1, 3) = '/c:') or (Copy(Arg1, 1, 3) = '-c:') then
  begin
    Tail := Copy(Arg1, 4, Length(Arg1));
    ParentHwnd := ParseHwndArg(Tail);
    Exit(ssmConfig);
  end;

  if (Arg1 = '/p') or (Arg1 = '-p') or (Arg1 = '/l') or (Arg1 = '-l') then
  begin
    if ParamCount >= 2 then
      ParentHwnd := ParseHwndArg(ParamStr(2));
    if ParentHwnd <> 0 then
      Exit(ssmPreview)
    else
      Exit(ssmNoOp);
  end;

  if (Copy(Arg1, 1, 3) = '/p:') or (Copy(Arg1, 1, 3) = '-p:') then
  begin
    Tail := Copy(Arg1, 4, Length(Arg1));
    ParentHwnd := ParseHwndArg(Tail);
    if ParentHwnd <> 0 then
      Exit(ssmPreview)
    else
      Exit(ssmNoOp);
  end;

  // Legacy Windows password dialog flag (/a): ignore cleanly when launched as .scr
  if IsScrBinary and ((Arg1 = '/a') or (Arg1 = '-a') or
      (Copy(Arg1, 1, 3) = '/a:') or (Copy(Arg1, 1, 3) = '-a:')) then
    Exit(ssmNoOp);
end;

procedure ShowScreensaverConfigDialog(ParentHwnd: HWND);
var
  Cfg: TWallCycleConfig;
  Frm: TForm;
  LblTitle, LblDesc, LblInterval, LblUnit, LblHint: TLabel;
  SpinInterval: TSpinEdit;
  Sep: TBevel;
  BtnOK, BtnCancel: TButton;
  PR, WorkR: TRect;
  Cx, Cy: Integer;
begin
  Cfg := TWallCycleConfig.Create;
  try
    Cfg.Load;

    Frm := TForm.CreateNew(nil);
    try
      Frm.Caption := 'WallCycle — Impostazioni Screensaver';
      Frm.BorderStyle := bsDialog;
      Frm.BorderIcons := [biSystemMenu];
      Frm.ClientWidth := 430;
      Frm.ClientHeight := 215;
      Frm.Position := poScreenCenter;
      LoadEmbeddedAppIcon(Frm.Icon);

      if (ParentHwnd <> 0) and IsWindow(ParentHwnd) and GetWindowRect(ParentHwnd, PR) then
      begin
        Frm.Position := poDesigned;
        Cx := PR.Left + ((PR.Right - PR.Left) - Frm.Width) div 2;
        Cy := PR.Top + ((PR.Bottom - PR.Top) - Frm.Height) div 2;
        if SystemParametersInfo(SPI_GETWORKAREA, 0, @WorkR, 0) then
        begin
          if Cx < WorkR.Left then Cx := WorkR.Left;
          if Cy < WorkR.Top then Cy := WorkR.Top;
          if Cx + Frm.Width > WorkR.Right then Cx := WorkR.Right - Frm.Width;
          if Cy + Frm.Height > WorkR.Bottom then Cy := WorkR.Bottom - Frm.Height;
        end;
        Frm.Left := Cx;
        Frm.Top := Cy;
      end;

      LblTitle := TLabel.Create(Frm);
      LblTitle.Parent := Frm;
      LblTitle.Left := 18;
      LblTitle.Top := 16;
      LblTitle.Caption := 'Timer cambio immagine screensaver';
      LblTitle.Font.Style := [fsBold];
      LblTitle.Font.Size := 10;

      LblDesc := TLabel.Create(Frm);
      LblDesc.Parent := Frm;
      LblDesc.Left := 18;
      LblDesc.Top := 42;
      LblDesc.Width := 394;
      LblDesc.AutoSize := False;
      LblDesc.Height := 42;
      LblDesc.WordWrap := True;
      LblDesc.Caption :=
        'Lo screensaver utilizza automaticamente le cartelle, i 20 shader OpenGL 3.3, ' +
        'l''orologio e i filtri già configurati in WallCycle senza alterare le impostazioni ' +
        'dello sfondo desktop.';

      LblInterval := TLabel.Create(Frm);
      LblInterval.Parent := Frm;
      LblInterval.Left := 18;
      LblInterval.Top := 102;
      LblInterval.Caption := 'Cambia immagine ogni:';

      SpinInterval := TSpinEdit.Create(Frm);
      SpinInterval.Parent := Frm;
      SpinInterval.Left := 168;
      SpinInterval.Top := 98;
      SpinInterval.Width := 86;
      SpinInterval.MinValue := 3;
      SpinInterval.MaxValue := 3600;
      SpinInterval.Increment := 5;
      SpinInterval.Value := Cfg.ScreensaverIntervalSeconds;

      LblUnit := TLabel.Create(Frm);
      LblUnit.Parent := Frm;
      LblUnit.Left := 262;
      LblUnit.Top := 102;
      LblUnit.Caption := 'secondi (3 – 3600)';

      LblHint := TLabel.Create(Frm);
      LblHint.Parent := Frm;
      LblHint.Left := 18;
      LblHint.Top := 134;
      LblHint.Width := 394;
      LblHint.Font.Color := clGrayText;
      LblHint.Caption := 'Consigliato: 10–30 secondi. Modifica solo il timer dello screensaver.';

      Sep := TBevel.Create(Frm);
      Sep.Parent := Frm;
      Sep.Left := 14;
      Sep.Top := 162;
      Sep.Width := 402;
      Sep.Height := 2;
      Sep.Shape := bsTopLine;

      BtnOK := TButton.Create(Frm);
      BtnOK.Parent := Frm;
      BtnOK.Caption := 'OK';
      BtnOK.ModalResult := mrOK;
      BtnOK.Default := True;
      BtnOK.Width := 92;
      BtnOK.Height := 28;
      BtnOK.Left := 224;
      BtnOK.Top := 174;

      BtnCancel := TButton.Create(Frm);
      BtnCancel.Parent := Frm;
      BtnCancel.Caption := 'Annulla';
      BtnCancel.ModalResult := mrCancel;
      BtnCancel.Cancel := True;
      BtnCancel.Width := 92;
      BtnCancel.Height := 28;
      BtnCancel.Left := 322;
      BtnCancel.Top := 174;

      if Frm.ShowModal = mrOK then
        Cfg.SaveScreensaverIntervalOnly(SpinInterval.Value);
    finally
      Frm.Free;
    end;
  finally
    Cfg.Free;
  end;
end;

function GetWindowsScreensaverStatusText(out IsWallCycleActive: Boolean): string;
var
  Reg: TRegistry;
  ScrExe, ActiveVal, TimeoutVal: string;
begin
  IsWallCycleActive := False;
  ScrExe := '';
  ActiveVal := '';
  TimeoutVal := '';
  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKeyReadOnly('Control Panel\Desktop') then
    begin
      if Reg.ValueExists('SCRNSAVE.EXE') then
        ScrExe := Trim(Reg.ReadString('SCRNSAVE.EXE'));
      if Reg.ValueExists('ScreenSaveActive') then
        ActiveVal := Trim(Reg.ReadString('ScreenSaveActive'));
      if Reg.ValueExists('ScreenSaveTimeOut') then
        TimeoutVal := Trim(Reg.ReadString('ScreenSaveTimeOut'));
      Reg.CloseKey;
    end;
  finally
    Reg.Free;
  end;

  if (ScrExe <> '') and (Pos('wallcycle', LowerCase(ExtractFileName(ScrExe))) > 0) then
  begin
    IsWallCycleActive := True;
    Result := 'Active Windows screensaver: ' + ScrExe;
    if TimeoutVal <> '' then
      Result := Result + Format(' (timeout: %ss)', [TimeoutVal]);
  end
  else if ScrExe <> '' then
    Result := 'Current Windows screensaver: ' + ExtractFileName(ScrExe) + ' (WallCycle not active)'
  else if ActiveVal = '0' then
    Result := 'Windows screensaver is currently disabled.'
  else
    Result := 'No Windows screensaver is currently selected.';
end;

function ActivateWallCycleAsWindowsScreensaver(out StatusMsg: string): Boolean;
const
  WIN_SPI_SETSCREENSAVEACTIVE = $0011;
var
  ExePath, ScrPath, AppDataDir: string;
  Reg: TRegistry;
begin
  Result := False;
  StatusMsg := '';
  ExePath := ParamStr(0);

  // Prefer existing WallCycle.scr next to WallCycle.exe; otherwise deploy a copy
  // alongside WallCycle.exe or in %LOCALAPPDATA%\WallCycle\WallCycle.scr (no admin needed).
  ScrPath := ChangeFileExt(ExePath, '.scr');
  if not FileExists(ScrPath) then
  begin
    if not Windows.CopyFileW(PWideChar(UnicodeString(ExePath)),
         PWideChar(UnicodeString(ScrPath)), False) then
    begin
      AppDataDir := IncludeTrailingPathDelimiter(GetAppConfigDir(False));
      ForceDirectories(AppDataDir);
      ScrPath := AppDataDir + 'WallCycle.scr';
      if not Windows.CopyFileW(PWideChar(UnicodeString(ExePath)),
           PWideChar(UnicodeString(ScrPath)), False) then
      begin
        StatusMsg := 'Unable to create WallCycle.scr copy from ' + ExePath;
        Exit(False);
      end;
    end;
  end;

  Reg := TRegistry.Create(KEY_WRITE or KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if not Reg.OpenKey('Control Panel\Desktop', True) then
    begin
      StatusMsg := 'Unable to open HKCU\Control Panel\Desktop registry key.';
      Exit(False);
    end;
    try
      Reg.WriteString('SCRNSAVE.EXE', ScrPath);
      Reg.WriteString('ScreenSaveActive', '1');
      if (not Reg.ValueExists('ScreenSaveTimeOut')) or (Trim(Reg.ReadString('ScreenSaveTimeOut')) = '') then
        Reg.WriteString('ScreenSaveTimeOut', '300');
    finally
      Reg.CloseKey;
    end;
  finally
    Reg.Free;
  end;

  SystemParametersInfo(WIN_SPI_SETSCREENSAVEACTIVE, 1, nil,
    SPIF_UPDATEINIFILE or SPIF_SENDCHANGE);
  StatusMsg := 'WallCycle has been registered as your active Windows screensaver (' + ScrPath + ').';
  Result := True;
end;

procedure OpenWindowsControlPanelScreensaver;
var
  P: TProcess;
  SysDirBuf: array[0..MAX_PATH] of WideChar;
  SysDirLen: UINT;
  RundllPath, SysRoot: string;
begin
  FillChar(SysDirBuf, SizeOf(SysDirBuf), 0);
  SysDirLen := GetSystemDirectoryW(@SysDirBuf[0], MAX_PATH);
  if (SysDirLen > 0) and (SysDirLen < MAX_PATH) then
    RundllPath := IncludeTrailingPathDelimiter(UTF8Encode(UnicodeString(PWideChar(@SysDirBuf[0])))) + 'rundll32.exe'
  else
  begin
    SysRoot := GetEnvironmentVariable('SystemRoot');
    if SysRoot = '' then SysRoot := 'C:\Windows';
    RundllPath := IncludeTrailingPathDelimiter(SysRoot) + 'System32\rundll32.exe';
  end;
  if not FileExists(RundllPath) then Exit;

  P := TProcess.Create(nil);
  try
    P.Executable := RundllPath;
    P.Parameters.Add('shell32.dll,Control_RunDLL');
    P.Parameters.Add('desk.cpl,,1');
    P.Options := [poNoConsole];
    try
      P.Execute;
    except
      // Ignore if blocked by policy
    end;
  finally
    P.Free;
  end;
end;

type
  TWinScrSetupHelper = class
  private
    FCfg: TWallCycleConfig;
    FSpinInterval: TSpinEdit;
    FLblStatus: TLabel;
  public
    procedure OnTestClick(Sender: TObject);
    procedure OnActivateClick(Sender: TObject);
    procedure OnOpenWinPanelClick(Sender: TObject);
    procedure OnSaveClick(Sender: TObject);
  end;

procedure TWinScrSetupHelper.OnTestClick(Sender: TObject);
var
  P: TProcess;
begin
  if (FCfg <> nil) and (FSpinInterval <> nil) then
    FCfg.SaveScreensaverIntervalOnly(FSpinInterval.Value);
  P := TProcess.Create(nil);
  try
    P.Executable := ParamStr(0);
    P.Parameters.Add('/s');
    P.Options := [poNoConsole];
    try
      P.Execute;
    except
      on E: Exception do
        MessageDlg('WallCycle Screensaver', 'Unable to start screensaver preview: ' + E.Message,
          mtWarning, [mbOK], 0);
    end;
  finally
    P.Free;
  end;
end;

procedure TWinScrSetupHelper.OnActivateClick(Sender: TObject);
var
  Msg: string;
  IsAct: Boolean;
begin
  if (FCfg <> nil) and (FSpinInterval <> nil) then
    FCfg.SaveScreensaverIntervalOnly(FSpinInterval.Value);
  if ActivateWallCycleAsWindowsScreensaver(Msg) then
  begin
    if FLblStatus <> nil then
      FLblStatus.Caption := GetWindowsScreensaverStatusText(IsAct);
    MessageDlg('WallCycle Screensaver', Msg, mtInformation, [mbOK], 0);
  end
  else
    MessageDlg('WallCycle Screensaver', Msg, mtWarning, [mbOK], 0);
end;

procedure TWinScrSetupHelper.OnOpenWinPanelClick(Sender: TObject);
begin
  if (FCfg <> nil) and (FSpinInterval <> nil) then
    FCfg.SaveScreensaverIntervalOnly(FSpinInterval.Value);
  OpenWindowsControlPanelScreensaver;
end;

procedure TWinScrSetupHelper.OnSaveClick(Sender: TObject);
begin
  if (FCfg <> nil) and (FSpinInterval <> nil) then
    FCfg.SaveScreensaverIntervalOnly(FSpinInterval.Value);
end;

procedure ShowWindowsScreensaverSetupDialog(AOwner: TComponent);
var
  Cfg: TWallCycleConfig;
  Dlg: TForm;
  Helper: TWinScrSetupHelper;
  LblTitle, LblStatus, LblDesc, LblInterval, LblUnit: TLabel;
  SpinInterval: TSpinEdit;
  Sep: TBevel;
  BtnTest, BtnActivate, BtnWinPanel, BtnSave, BtnClose: TButton;
  IsAct: Boolean;
begin
  Cfg := TWallCycleConfig.Create;
  Helper := TWinScrSetupHelper.Create;
  Dlg := TForm.CreateNew(AOwner);
  try
    Cfg.Load;

    Dlg.Caption := 'WallCycle — Windows Screensaver Setup';
    Dlg.BorderStyle := bsDialog;
    Dlg.BorderIcons := [biSystemMenu];
    Dlg.Position := poScreenCenter;
    Dlg.ClientWidth := 540;
    Dlg.ClientHeight := 296;
    LoadEmbeddedAppIcon(Dlg.Icon);

    LblTitle := TLabel.Create(Dlg);
    LblTitle.Parent := Dlg;
    LblTitle.Left := 18;
    LblTitle.Top := 14;
    LblTitle.Font.Style := [fsBold];
    LblTitle.Caption := 'Windows Screensaver Configuration (WallCycle.scr)';

    LblStatus := TLabel.Create(Dlg);
    LblStatus.Parent := Dlg;
    LblStatus.Left := 18;
    LblStatus.Top := 38;
    LblStatus.Width := 504;
    LblStatus.Height := 34;
    LblStatus.AutoSize := False;
    LblStatus.WordWrap := True;
    LblStatus.Caption := GetWindowsScreensaverStatusText(IsAct);

    LblDesc := TLabel.Create(Dlg);
    LblDesc.Parent := Dlg;
    LblDesc.Left := 18;
    LblDesc.Top := 78;
    LblDesc.Width := 504;
    LblDesc.Height := 44;
    LblDesc.AutoSize := False;
    LblDesc.WordWrap := True;
    LblDesc.Caption :=
      'WallCycle Screensaver automatically reuses your configured sources, all 20 OpenGL 3.3 ' +
      'shaders, Date/Time & Tags overlays, luminance filter, and blacklist without altering your desktop wallpaper settings.';

    LblInterval := TLabel.Create(Dlg);
    LblInterval.Parent := Dlg;
    LblInterval.Left := 18;
    LblInterval.Top := 138;
    LblInterval.Caption := 'Image change interval (seconds):';

    SpinInterval := TSpinEdit.Create(Dlg);
    SpinInterval.Parent := Dlg;
    SpinInterval.Left := 240;
    SpinInterval.Top := 134;
    SpinInterval.Width := 96;
    SpinInterval.MinValue := 3;
    SpinInterval.MaxValue := 3600;
    SpinInterval.Increment := 5;
    SpinInterval.Value := Cfg.ScreensaverIntervalSeconds;

    LblUnit := TLabel.Create(Dlg);
    LblUnit.Parent := Dlg;
    LblUnit.Left := 344;
    LblUnit.Top := 138;
    LblUnit.Caption := 'sec (3 – 3600)';

    Helper.FCfg := Cfg;
    Helper.FSpinInterval := SpinInterval;
    Helper.FLblStatus := LblStatus;

    BtnActivate := TButton.Create(Dlg);
    BtnActivate.Parent := Dlg;
    BtnActivate.Left := 18;
    BtnActivate.Top := 178;
    BtnActivate.Width := 246;
    BtnActivate.Height := 32;
    BtnActivate.Caption := 'Activate as Windows Screensaver';
    BtnActivate.OnClick := @Helper.OnActivateClick;

    BtnWinPanel := TButton.Create(Dlg);
    BtnWinPanel.Parent := Dlg;
    BtnWinPanel.Left := 274;
    BtnWinPanel.Top := 178;
    BtnWinPanel.Width := 248;
    BtnWinPanel.Height := 32;
    BtnWinPanel.Caption := 'Open Windows Screen Saver Settings...';
    BtnWinPanel.OnClick := @Helper.OnOpenWinPanelClick;

    Sep := TBevel.Create(Dlg);
    Sep.Parent := Dlg;
    Sep.Left := 14;
    Sep.Top := 228;
    Sep.Width := 512;
    Sep.Height := 2;
    Sep.Shape := bsTopLine;

    BtnTest := TButton.Create(Dlg);
    BtnTest.Parent := Dlg;
    BtnTest.Left := 18;
    BtnTest.Top := 244;
    BtnTest.Width := 120;
    BtnTest.Height := 32;
    BtnTest.Caption := 'Test Now';
    BtnTest.OnClick := @Helper.OnTestClick;

    BtnSave := TButton.Create(Dlg);
    BtnSave.Parent := Dlg;
    BtnSave.Left := 334;
    BtnSave.Top := 244;
    BtnSave.Width := 90;
    BtnSave.Height := 32;
    BtnSave.Caption := 'Save';
    BtnSave.ModalResult := mrOK;
    BtnSave.Default := True;
    BtnSave.OnClick := @Helper.OnSaveClick;

    BtnClose := TButton.Create(Dlg);
    BtnClose.Parent := Dlg;
    BtnClose.Left := 432;
    BtnClose.Top := 244;
    BtnClose.Width := 90;
    BtnClose.Height := 32;
    BtnClose.Caption := 'Close';
    BtnClose.ModalResult := mrCancel;
    BtnClose.Cancel := True;

    Dlg.ShowModal;
  finally
    Dlg.Free;
    Helper.Free;
    Cfg.Free;
  end;
end;

function ResolveScrGLProc(const AName: PChar): Pointer;
var
  P: Pointer;
begin
  P := wglGetProcAddress(AName);
  if (P = nil) or (PtrUInt(P) <= 3) or (PtrInt(P) = -1) then
  begin
    if GScrGLModule = 0 then
      GScrGLModule := GetModuleHandle('opengl32.dll');
    if GScrGLModule <> 0 then
      P := GetProcAddress(GScrGLModule, AName)
    else
      P := nil;
  end;
  Result := P;
end;

procedure ResolveScrGL33Procs;
begin
  Load_GL_version_3_3();
  if Pointer(glCreateShader) = nil then Pointer(glCreateShader) := ResolveScrGLProc('glCreateShader');
  if Pointer(glShaderSource) = nil then Pointer(glShaderSource) := ResolveScrGLProc('glShaderSource');
  if Pointer(glCompileShader) = nil then Pointer(glCompileShader) := ResolveScrGLProc('glCompileShader');
  if Pointer(glGetShaderiv) = nil then Pointer(glGetShaderiv) := ResolveScrGLProc('glGetShaderiv');
  if Pointer(glGetShaderInfoLog) = nil then Pointer(glGetShaderInfoLog) := ResolveScrGLProc('glGetShaderInfoLog');
  if Pointer(glDeleteShader) = nil then Pointer(glDeleteShader) := ResolveScrGLProc('glDeleteShader');
  if Pointer(glCreateProgram) = nil then Pointer(glCreateProgram) := ResolveScrGLProc('glCreateProgram');
  if Pointer(glAttachShader) = nil then Pointer(glAttachShader) := ResolveScrGLProc('glAttachShader');
  if Pointer(glLinkProgram) = nil then Pointer(glLinkProgram) := ResolveScrGLProc('glLinkProgram');
  if Pointer(glGetProgramiv) = nil then Pointer(glGetProgramiv) := ResolveScrGLProc('glGetProgramiv');
  if Pointer(glGetProgramInfoLog) = nil then Pointer(glGetProgramInfoLog) := ResolveScrGLProc('glGetProgramInfoLog');
  if Pointer(glDeleteProgram) = nil then Pointer(glDeleteProgram) := ResolveScrGLProc('glDeleteProgram');
  if Pointer(glUseProgram) = nil then Pointer(glUseProgram) := ResolveScrGLProc('glUseProgram');
  if Pointer(glGetUniformLocation) = nil then Pointer(glGetUniformLocation) := ResolveScrGLProc('glGetUniformLocation');
  if Pointer(glUniform1i) = nil then Pointer(glUniform1i) := ResolveScrGLProc('glUniform1i');
  if Pointer(glUniform1f) = nil then Pointer(glUniform1f) := ResolveScrGLProc('glUniform1f');
  if Pointer(glUniform2f) = nil then Pointer(glUniform2f) := ResolveScrGLProc('glUniform2f');
  if Pointer(glActiveTexture) = nil then Pointer(glActiveTexture) := ResolveScrGLProc('glActiveTexture');
  if Pointer(glGenVertexArrays) = nil then Pointer(glGenVertexArrays) := ResolveScrGLProc('glGenVertexArrays');
  if Pointer(glBindVertexArray) = nil then Pointer(glBindVertexArray) := ResolveScrGLProc('glBindVertexArray');
  if Pointer(glDeleteVertexArrays) = nil then Pointer(glDeleteVertexArrays) := ResolveScrGLProc('glDeleteVertexArrays');
  if Pointer(glGenBuffers) = nil then Pointer(glGenBuffers) := ResolveScrGLProc('glGenBuffers');
  if Pointer(glBindBuffer) = nil then Pointer(glBindBuffer) := ResolveScrGLProc('glBindBuffer');
  if Pointer(glBufferData) = nil then Pointer(glBufferData) := ResolveScrGLProc('glBufferData');
  if Pointer(glDeleteBuffers) = nil then Pointer(glDeleteBuffers) := ResolveScrGLProc('glDeleteBuffers');
  if Pointer(glEnableVertexAttribArray) = nil then Pointer(glEnableVertexAttribArray) := ResolveScrGLProc('glEnableVertexAttribArray');
  if Pointer(glVertexAttribPointer) = nil then Pointer(glVertexAttribPointer) := ResolveScrGLProc('glVertexAttribPointer');
end;

function InitScrOpenGL(Wnd: HWND; W, H: Integer; out DC: HDC; out RC: HGLRC): Boolean;
var
  PFD: PIXELFORMATDESCRIPTOR;
  PixFmt: Integer;
  TempRC, CoreRC: HGLRC;
  CreateAttribs: TwglCreateContextAttribsARB;
  SwapInt: TwglSwapIntervalEXT;
  Attribs: array[0..6] of Integer;
begin
  Result := False;
  DC := GetDC(Wnd);
  RC := 0;
  if DC = 0 then Exit;

  FillChar(PFD, SizeOf(PFD), 0);
  PFD.nSize := SizeOf(PFD);
  PFD.nVersion := 1;
  PFD.dwFlags := PFD_DRAW_TO_WINDOW or PFD_SUPPORT_OPENGL or PFD_DOUBLEBUFFER;
  PFD.iPixelType := PFD_TYPE_RGBA;
  PFD.cColorBits := 32;
  PFD.cAlphaBits := 8;
  PFD.iLayerType := PFD_MAIN_PLANE;

  PixFmt := ChoosePixelFormat(DC, @PFD);
  if (PixFmt = 0) or (not SetPixelFormat(DC, PixFmt, @PFD)) then
  begin
    ReleaseDC(Wnd, DC);
    DC := 0;
    Exit;
  end;

  TempRC := wglCreateContext(DC);
  if (TempRC = 0) or (not wglMakeCurrent(DC, TempRC)) then
  begin
    if TempRC <> 0 then wglDeleteContext(TempRC);
    ReleaseDC(Wnd, DC);
    DC := 0;
    Exit;
  end;

  RC := TempRC;
  Pointer(CreateAttribs) := wglGetProcAddress('wglCreateContextAttribsARB');
  if (Pointer(CreateAttribs) <> nil) and
     (PtrUInt(Pointer(CreateAttribs)) <> 1) and
     (PtrUInt(Pointer(CreateAttribs)) <> 2) and
     (PtrUInt(Pointer(CreateAttribs)) <> 3) and
     (PtrUInt(Pointer(CreateAttribs)) <> PtrUInt(-1)) then
  begin
    Attribs[0] := SCR_WGL_CONTEXT_MAJOR_VERSION_ARB; Attribs[1] := 3;
    Attribs[2] := SCR_WGL_CONTEXT_MINOR_VERSION_ARB; Attribs[3] := 3;
    Attribs[4] := SCR_WGL_CONTEXT_PROFILE_MASK_ARB;  Attribs[5] := SCR_WGL_CONTEXT_CORE_PROFILE_BIT_ARB;
    Attribs[6] := 0;
    CoreRC := CreateAttribs(DC, 0, @Attribs[0]);
    if (CoreRC <> 0) and wglMakeCurrent(DC, CoreRC) then
    begin
      wglDeleteContext(TempRC);
      RC := CoreRC;
    end
    else if CoreRC <> 0 then
      wglDeleteContext(CoreRC);
  end;

  ResolveScrGL33Procs;
  if (Pointer(glCreateShader) = nil) or (Pointer(glCreateProgram) = nil) or
     (Pointer(glGenVertexArrays) = nil) or (Pointer(glGenBuffers) = nil) or
     (Pointer(glActiveTexture) = nil) then
  begin
    wglMakeCurrent(0, 0);
    wglDeleteContext(RC);
    RC := 0;
    ReleaseDC(Wnd, DC);
    DC := 0;
    Exit;
  end;

  Pointer(SwapInt) := wglGetProcAddress('wglSwapIntervalEXT');
  if (Pointer(SwapInt) <> nil) and
     (PtrUInt(Pointer(SwapInt)) <> 1) and
     (PtrUInt(Pointer(SwapInt)) <> 2) and
     (PtrUInt(Pointer(SwapInt)) <> 3) and
     (PtrUInt(Pointer(SwapInt)) <> PtrUInt(-1)) then
    SwapInt(0);

  glViewport(0, 0, Max(1, W), Max(1, H));
  InitShaderEngine(Max(1, W), Max(1, H), ExtractFilePath(ParamStr(0)) + 'shaders');
  Result := True;
end;

function ScreensaverWndProc(Wnd: HWND; Msg: UINT; wParam: WPARAM; lParam: LPARAM): LRESULT; stdcall;
var
  PS: PAINTSTRUCT;
  PaintDC: HDC;
  CR: TRect;
  Pt: TPoint;
  PastGrace: Boolean;
begin
  PastGrace := (SysUtils.GetTickCount64 - GScrStartTick) >= SCR_GRACE_MS;

  case Msg of
    WM_ERASEBKGND:
      Exit(1);

    WM_SETCURSOR:
      if not GScrPreview then
      begin
        SetCursor(0);
        Exit(1);
      end;

    WM_PAINT:
      begin
        if GScrUseGL then
        begin
          ValidateRect(Wnd, nil);
          GScrNeedsRedraw := True;
          Exit(0);
        end
        else
        begin
          PaintDC := BeginPaint(Wnd, PS);
          try
            GetClientRect(Wnd, CR);
            if (GScrGdiBmp <> nil) and (GScrGdiBmp.Width > 0) and (GScrGdiBmp.Height > 0) then
            begin
              SetStretchBltMode(PaintDC, HALFTONE);
              SetBrushOrgEx(PaintDC, 0, 0, nil);
              StretchBlt(
                PaintDC, 0, 0, CR.Right - CR.Left, CR.Bottom - CR.Top,
                GScrGdiBmp.Canvas.Handle, 0, 0, GScrGdiBmp.Width, GScrGdiBmp.Height,
                SRCCOPY
              );
            end
            else
              FillRect(PaintDC, CR, GetStockObject(BLACK_BRUSH));
          finally
            EndPaint(Wnd, PS);
          end;
          Exit(0);
        end;
      end;

    WM_MOUSEMOVE:
      if not GScrPreview then
      begin
        if GetCursorPos(Pt) then
        begin
          if (not PastGrace) or (not GScrHasInitMouse) then
          begin
            GScrInitMouse := Pt;
            GScrHasInitMouse := True;
          end
          else if (Abs(Pt.X - GScrInitMouse.X) > SCR_MOUSE_THRESHOLD_PX) or
                  (Abs(Pt.Y - GScrInitMouse.Y) > SCR_MOUSE_THRESHOLD_PX) then
            GScrShouldExit := True;
        end;
        Exit(0);
      end;

    WM_KEYDOWN, WM_SYSKEYDOWN:
      if (not GScrPreview) and (PastGrace or (wParam = VK_ESCAPE)) then
      begin
        GScrShouldExit := True;
        Exit(0);
      end;

    WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN,
    SCR_WM_MOUSEWHEEL:
      if (not GScrPreview) and PastGrace then
      begin
        GScrShouldExit := True;
        Exit(0);
      end;

    WM_ACTIVATEAPP:
      if (not GScrPreview) and PastGrace and (wParam = 0) then
      begin
        GScrShouldExit := True;
        Exit(0);
      end;

    WM_SYSCOMMAND:
      if (not GScrPreview) and ((wParam and $FFF0) = SC_SCREENSAVE) then
        Exit(0);

    WM_CLOSE, WM_DESTROY:
      begin
        GScrShouldExit := True;
        PostQuitMessage(0);
        Exit(0);
      end;
  end;

  Result := DefWindowProc(Wnd, Msg, wParam, lParam);
end;

function CreateFallbackClockBitmap(W, H: Integer; Config: TWallCycleConfig;
  const Subtitle: string): TBitmap;
var
  TimeStr, DateStr, Tfmt: string;
  TW, TH, DW, DH, SW: Integer;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf24bit;
  Result.SetSize(Max(320, W), Max(200, H));
  Result.Canvas.Brush.Style := bsSolid;
  Result.Canvas.Brush.Color := $001B1410;
  Result.Canvas.FillRect(0, 0, Result.Width, Result.Height);

  if Config.OverlayEnabled then
  begin
    EnsureLocalizedDateNames;
    Tfmt := Config.OverlayTimeFormat;
    if Config.OverlayShowSeconds and (Pos('s', LowerCase(Tfmt)) = 0) then
      Tfmt := Tfmt + ':ss';
    TimeStr := FormatDateTime(Tfmt, Now);
    DateStr := FormatDateTime(Config.OverlayDateFormat, Now);

    Result.Canvas.Brush.Style := bsClear;
    Result.Canvas.Font.Name := Config.OverlayTimeFontName;
    Result.Canvas.Font.Size := Max(24, Config.OverlayTimeFontSize);
    Result.Canvas.Font.Style := [fsBold];
    TW := Result.Canvas.TextWidth(TimeStr);
    TH := Result.Canvas.TextHeight(TimeStr);
    DrawOutlinedText(Result.Canvas, (Result.Width - TW) div 2,
      (Result.Height div 2) - TH, TimeStr, 2, clWhite, clBlack);

    Result.Canvas.Font.Name := Config.OverlayDateFontName;
    Result.Canvas.Font.Size := Max(12, Config.OverlayDateFontSize);
    Result.Canvas.Font.Style := [];
    DW := Result.Canvas.TextWidth(DateStr);
    DH := Result.Canvas.TextHeight(DateStr);
    DrawOutlinedText(Result.Canvas, (Result.Width - DW) div 2,
      (Result.Height div 2) + 8, DateStr, 1, $00E0E0E0, clBlack);

    if Subtitle <> '' then
    begin
      Result.Canvas.Font.Size := 10;
      SW := Result.Canvas.TextWidth(Subtitle);
      DrawOutlinedText(Result.Canvas, (Result.Width - SW) div 2,
        (Result.Height div 2) + DH + 26, Subtitle, 1, $00A0A0A0, clBlack);
    end;
  end;
end;

function RenderScreensaverSlide(const Paths: array of string; PreviewMode: Boolean;
  SurfW, SurfH: Integer; Config: TWallCycleConfig): TBitmap;
var
  RenderW, RenderH: Integer;
begin
  Result := nil;
  if Length(Paths) = 0 then Exit;
  try
    if PreviewMode then
    begin
      // Render preview on a proportional virtual canvas so the clock overlay
      // scales down cleanly into the tiny Windows Screen Saver preview box.
      RenderW := 960;
      RenderH := Max(360, Round(960.0 * Max(1, SurfH) / Max(1, SurfW)));
      Result := CreateRenderedWallpaperBitmapForSize(
        Paths[0], RenderW, RenderH, Config.OverlayEnabled, Config);
    end
    else
      Result := CreateMultiMonitorCompositeBitmap(Paths, Config.MultiMonitorMode, Config);
  except
    FreeAndNil(Result);
  end;
end;

function PickNextEligiblePaths(Playlist: TStringList; var CurIdx: Integer;
  Config: TWallCycleConfig; LumCache: TLuminanceCache; PreviewMode: Boolean;
  out OutPaths: TStringArray): Boolean;
var
  NeedCount, Found, Attempts, MaxAttempts, Idx: Integer;
  Cand: string;
  Stats: TLuminanceStats;
  AlreadyUsed: Boolean;
  K: Integer;
begin
  Result := False;
  SetLength(OutPaths, 0);
  if (Playlist = nil) or (Playlist.Count = 0) then Exit;

  if (not PreviewMode) and (Config.MultiMonitorMode = mmIndependent) and (Screen.MonitorCount > 1) then
    NeedCount := Screen.MonitorCount
  else
    NeedCount := 1;

  SetLength(OutPaths, NeedCount);
  Found := 0;
  Attempts := 0;
  MaxAttempts := Playlist.Count * 2;
  if MaxAttempts < 8 then MaxAttempts := 8;

  while (Found < NeedCount) and (Attempts < MaxAttempts) do
  begin
    Inc(Attempts);
    Inc(CurIdx);
    if CurIdx >= Playlist.Count then
      CurIdx := 0;
    Idx := CurIdx;
    Cand := Playlist[Idx];

    if (Trim(Cand) = '') or (not FileExists(Cand)) then Continue;
    if Config.IsBlacklisted(Cand) then Continue;

    if Config.DarkFilterEnabled then
    begin
      if not IsImageDarkEnough(Cand, Config.MaxLuminance,
        Config.IconZoneMaxLuminance, Config.CheckIconZone, Stats, LumCache) then
        Continue;
    end;

    AlreadyUsed := False;
    if Playlist.Count >= NeedCount then
    begin
      for K := 0 to Found - 1 do
        if SameText(OutPaths[K], Cand) then
        begin
          AlreadyUsed := True;
          Break;
        end;
    end;
    if AlreadyUsed then Continue;

    OutPaths[Found] := Cand;
    Inc(Found);
  end;

  if Found = 0 then
  begin
    SetLength(OutPaths, 0);
    Exit;
  end;

  while Found < NeedCount do
  begin
    OutPaths[Found] := OutPaths[Found - 1];
    Inc(Found);
  end;
  Result := True;
end;

procedure RunScreensaverEngine(PreviewMode: Boolean; ParentHwnd: HWND);
var
  Config: TWallCycleConfig;
  LumCache: TLuminanceCache;
  ScanThread: TPlaylistScanThread;
  Playlist, TempList: TStringList;
  State: TScanState;
  WC: WNDCLASSEX;
  R: TRect;
  VirtX, VirtY, SurfW, SurfH: Integer;
  DC: HDC;
  RC: HGLRC;
  Msg: TMsg;
  CurIdx, SeqTransIdx, FirstSlideFailCount: Integer;
  CurrentPaths, NextPaths: TStringArray;
  HasSlide, ShownEmptyFallback, InTransition: Boolean;
  SlideShownTick, TransStartTick, NowTick, IntervalMs, TransDurationMs, NextSlideRetryTick: QWord;
  NextBmp, CurBmp: TBitmap;
  NextTex: TShaderTextureData;
  ActiveTrans: TWallpaperTransition;
  ShaderName: string;
  H, M, S, MS: Word;
  LastClockMin, LastClockSec: Integer;
  Progress, TimeSec: Single;
  NeedClockRefresh, CursorHidden: Boolean;
  CacheFile: string;

  procedure PresentBitmapImmediate(Bmp: TBitmap);
  var
    Tex: TShaderTextureData;
  begin
    if Bmp = nil then Exit;
    if GScrUseGL then
    begin
      Tex := BitmapToShaderTexture(Bmp);
      if Length(Tex.RGB) > 0 then
      begin
        UploadTextureDataA(Tex);
        RenderStaticWallpaper;
        SwapBuffers(DC);
      end;
    end
    else
    begin
      FreeAndNil(GScrGdiBmp);
      GScrGdiBmp := TBitmap.Create;
      GScrGdiBmp.Assign(Bmp);
      InvalidateRect(GScrWnd, nil, False);
      UpdateWindow(GScrWnd);
    end;
  end;

begin
  if PreviewMode and ((ParentHwnd = 0) or (not IsWindow(ParentHwnd))) then
    Exit;

  EnsureLocalizedDateNames;
  Randomize;

  GScrWnd := 0;
  GScrPreview := PreviewMode;
  GScrShouldExit := False;
  GScrNeedsRedraw := False;
  GScrUseGL := False;
  GScrHasInitMouse := False;
  GScrStartTick := SysUtils.GetTickCount64;
  FreeAndNil(GScrGdiBmp);

  Config := nil;
  LumCache := nil;
  ScanThread := nil;
  Playlist := nil;
  TempList := nil;
  DC := 0;
  RC := 0;
  CursorHidden := False;

  try
    Config := TWallCycleConfig.Create;
    Config.Load;

    CacheFile := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'luminance_cache.json';
    LumCache := TLuminanceCache.Create(CacheFile);
    LumCache.Load;

    Playlist := TStringList.Create;
    TempList := TStringList.Create;
    SetLength(CurrentPaths, 0);
    SetLength(NextPaths, 0);
    CurIdx := -1;
    SeqTransIdx := 0;
    FirstSlideFailCount := 0;
    NextSlideRetryTick := 0;
    HasSlide := False;
    ShownEmptyFallback := False;
    InTransition := False;
    SlideShownTick := SysUtils.GetTickCount64;
    TransStartTick := SlideShownTick;

    if PreviewMode then
      IntervalMs := QWord(Min(Config.ScreensaverIntervalSeconds, 5)) * 1000
    else
      IntervalMs := QWord(Max(3, Config.ScreensaverIntervalSeconds)) * 1000;
    TransDurationMs := QWord(Max(200, Config.TransitionDurationMs));

    FillChar(WC, SizeOf(WC), 0);
    WC.cbSize := SizeOf(WC);
    WC.style := CS_OWNDC or CS_HREDRAW or CS_VREDRAW;
    WC.lpfnWndProc := @ScreensaverWndProc;
    WC.hInstance := HInstance;
    WC.hbrBackground := GetStockObject(BLACK_BRUSH);
    WC.lpszClassName := 'WallCycle_ScreensaverWnd';
    RegisterClassEx(WC);

    if PreviewMode then
    begin
      GetClientRect(ParentHwnd, R);
      SurfW := Max(16, R.Right - R.Left);
      SurfH := Max(16, R.Bottom - R.Top);
      GScrWnd := CreateWindowEx(
        0,
        'WallCycle_ScreensaverWnd',
        'WallCycle Screensaver Preview',
        WS_CHILD or WS_VISIBLE or WS_CLIPSIBLINGS or WS_CLIPCHILDREN,
        0, 0, SurfW, SurfH,
        ParentHwnd, 0, HInstance, nil
      );
    end
    else
    begin
      VirtX := GetSystemMetrics(SM_XVIRTUALSCREEN);
      VirtY := GetSystemMetrics(SM_YVIRTUALSCREEN);
      SurfW := GetSystemMetrics(SM_CXVIRTUALSCREEN);
      SurfH := GetSystemMetrics(SM_CYVIRTUALSCREEN);
      if (SurfW <= 0) or (SurfH <= 0) then
      begin
        VirtX := 0;
        VirtY := 0;
        SurfW := Max(320, GetSystemMetrics(SM_CXSCREEN));
        SurfH := Max(200, GetSystemMetrics(SM_CYSCREEN));
      end;

      GScrWnd := CreateWindowEx(
        WS_EX_TOPMOST or WS_EX_TOOLWINDOW,
        'WallCycle_ScreensaverWnd',
        'WallCycle Screensaver',
        WS_POPUP or WS_VISIBLE or WS_CLIPSIBLINGS or WS_CLIPCHILDREN,
        VirtX, VirtY, SurfW, SurfH,
        0, 0, HInstance, nil
      );
    end;

    if GScrWnd = 0 then Exit;

    ShowWindow(GScrWnd, SW_SHOW);
    UpdateWindow(GScrWnd);

    if not PreviewMode then
    begin
      SetForegroundWindow(GScrWnd);
      SetFocus(GScrWnd);
      while ShowCursor(False) >= 0 do ;
      CursorHidden := True;
      if GetCursorPos(GScrInitMouse) then
        GScrHasInitMouse := True;
    end;

    if Config.UseOpenGLEngine then
      GScrUseGL := InitScrOpenGL(GScrWnd, SurfW, SurfH, DC, RC);

    // Start async scan using WallCycle's configured sources & filters
    ScanThread := TPlaylistScanThread.Create(Config, LumCache);

    DecodeTime(Now, H, M, S, MS);
    LastClockMin := M;
    LastClockSec := S;

    while not GScrShouldExit do
    begin
      if PreviewMode and (not IsWindow(ParentHwnd)) then
        Break;
      if not IsWindow(GScrWnd) then
        Break;

      while PeekMessage(Msg, 0, 0, 0, PM_REMOVE) do
      begin
        if Msg.message = WM_QUIT then
        begin
          GScrShouldExit := True;
          Break;
        end;
        TranslateMessage(Msg);
        DispatchMessage(Msg);
      end;
      if GScrShouldExit then Break;

      // Poll background playlist scan
      if ScanThread <> nil then
      begin
        if ScanThread.ConsumeDiscoveredList(TempList) then
        begin
          Playlist.Assign(TempList);
          CurIdx := -1;
        end;
        if ScanThread.ConsumeEligibleList(TempList) then
        begin
          Playlist.Assign(TempList);
          if (Length(CurrentPaths) > 0) then
            CurIdx := Playlist.IndexOf(CurrentPaths[0]);
        end;
        State := ScanThread.GetState;
        if not State.Running then
        begin
          ScanThread.WaitFor;
          FreeAndNil(ScanThread);
        end;
      end;

      NowTick := SysUtils.GetTickCount64;

      // Show first wallpaper as soon as any images are available
      if (not HasSlide) and (Playlist.Count > 0) and (NowTick >= NextSlideRetryTick) then
      begin
        if PickNextEligiblePaths(Playlist, CurIdx, Config, LumCache, PreviewMode, NextPaths) then
        begin
          NextBmp := RenderScreensaverSlide(NextPaths, PreviewMode, SurfW, SurfH, Config);
          try
            if NextBmp <> nil then
            begin
              PresentBitmapImmediate(NextBmp);
              CurrentPaths := NextPaths;
              HasSlide := True;
              ShownEmptyFallback := False;
              FirstSlideFailCount := 0;
              SlideShownTick := SysUtils.GetTickCount64;
              DecodeTime(Now, H, M, S, MS);
              LastClockMin := M;
              LastClockSec := S;
            end
            else
            begin
              Inc(FirstSlideFailCount);
              NextSlideRetryTick := NowTick + 1000;
            end;
          finally
            NextBmp.Free;
          end;
        end
        else
        begin
          Inc(FirstSlideFailCount);
          NextSlideRetryTick := NowTick + 1000;
        end;
      end;

      if (not HasSlide) and (ScanThread = nil) and (not ShownEmptyFallback) and
         ((Playlist.Count = 0) or (FirstSlideFailCount >= Min(Playlist.Count, 12))) then
      begin
        // No wallpapers available (or all failed to decode): show clean dark clock screen
        CurBmp := CreateFallbackClockBitmap(SurfW, SurfH, Config,
          'Nessuna immagine trovata nelle sorgenti attive di WallCycle');
        try
          PresentBitmapImmediate(CurBmp);
          ShownEmptyFallback := True;
          DecodeTime(Now, H, M, S, MS);
          LastClockMin := M;
          LastClockSec := S;
        finally
          CurBmp.Free;
        end;
      end;

      // Advance active 60 FPS OpenGL shader transition
      if InTransition and GScrUseGL then
      begin
        if TransDurationMs > 0 then
          Progress := (NowTick - TransStartTick) / TransDurationMs
        else
          Progress := 1.0;

        if Progress >= 1.0 then
        begin
          RenderWallpaperFrame(1.0, (NowTick - TransStartTick) / 1000.0);
          SwapBuffers(DC);
          PromoteTextureBToA;
          RenderStaticWallpaper;
          SwapBuffers(DC);
          InTransition := False;
          SlideShownTick := SysUtils.GetTickCount64;
          DecodeTime(Now, H, M, S, MS);
          LastClockMin := M;
          LastClockSec := S;
        end
        else
        begin
          TimeSec := (NowTick - TransStartTick) / 1000.0;
          RenderWallpaperFrame(Progress, TimeSec);
          SwapBuffers(DC);
        end;
        Sleep(12);
        Continue;
      end;

      // Trigger next wallpaper change on screensaver interval
      if HasSlide and (Playlist.Count > 1) and ((NowTick - SlideShownTick) >= IntervalMs) then
      begin
        if PickNextEligiblePaths(Playlist, CurIdx, Config, LumCache, PreviewMode, NextPaths) then
        begin
          NextBmp := RenderScreensaverSlide(NextPaths, PreviewMode, SurfW, SurfH, Config);
          try
            if NextBmp <> nil then
            begin
              CurrentPaths := NextPaths;
              ActiveTrans := Config.ResolveNextTransition(SeqTransIdx);
              if GScrUseGL and (ActiveTrans <> wtNone) then
              begin
                NextTex := BitmapToShaderTexture(NextBmp);
                if Length(NextTex.RGB) > 0 then
                begin
                  ShaderName := TransitionToShaderName(ActiveTrans);
                  UploadTextureDataB(NextTex);
                  SelectActiveShader(ShaderName);
                  TransStartTick := SysUtils.GetTickCount64;
                  InTransition := True;
                  RenderWallpaperFrame(0.0, 0.0);
                  SwapBuffers(DC);
                end
                else
                  SlideShownTick := SysUtils.GetTickCount64;
              end
              else
              begin
                PresentBitmapImmediate(NextBmp);
                SlideShownTick := SysUtils.GetTickCount64;
                DecodeTime(Now, H, M, S, MS);
                LastClockMin := M;
                LastClockSec := S;
              end;
            end
            else
              SlideShownTick := SysUtils.GetTickCount64;
          finally
            NextBmp.Free;
          end;
        end
        else
          SlideShownTick := SysUtils.GetTickCount64;
      end;

      // Refresh live clock/date overlay when minute (or second) changes
      if (not InTransition) and Config.OverlayEnabled and (HasSlide or ShownEmptyFallback) then
      begin
        DecodeTime(Now, H, M, S, MS);
        NeedClockRefresh := (M <> LastClockMin) or (Config.OverlayShowSeconds and (S <> LastClockSec));
        if NeedClockRefresh then
        begin
          LastClockMin := M;
          LastClockSec := S;
          if HasSlide and (Length(CurrentPaths) > 0) then
            CurBmp := RenderScreensaverSlide(CurrentPaths, PreviewMode, SurfW, SurfH, Config)
          else
            CurBmp := CreateFallbackClockBitmap(SurfW, SurfH, Config,
              'Nessuna immagine trovata nelle sorgenti attive di WallCycle');
          try
            if CurBmp <> nil then
              PresentBitmapImmediate(CurBmp);
          finally
            CurBmp.Free;
          end;
        end;
      end;

      // Repaint GL surface if WM_PAINT requested a refresh
      if GScrNeedsRedraw and GScrUseGL and HasTextureA then
      begin
        GScrNeedsRedraw := False;
        RenderStaticWallpaper;
        SwapBuffers(DC);
      end;

      Sleep(20);
    end;
  finally
    if ScanThread <> nil then
    begin
      ScanThread.Terminate;
      ScanThread.WaitFor;
      FreeAndNil(ScanThread);
    end;

    if GScrUseGL then
    begin
      ShutdownShaderEngine;
      wglMakeCurrent(0, 0);
      if RC <> 0 then
        wglDeleteContext(RC);
      if (DC <> 0) and (GScrWnd <> 0) and IsWindow(GScrWnd) then
        ReleaseDC(GScrWnd, DC);
    end;

    if (GScrWnd <> 0) and IsWindow(GScrWnd) then
      DestroyWindow(GScrWnd);
    GScrWnd := 0;

    if CursorHidden then
      while ShowCursor(True) < 0 do ;

    FreeAndNil(GScrGdiBmp);
    TempList.Free;
    Playlist.Free;
    LumCache.Free;
    Config.Free;
  end;
end;

function TryRunWindowsScreensaver: Boolean;
var
  Mode: TScreensaverMode;
  ParentHwnd: HWND;
begin
  Mode := ParseScreensaverCommand(ParentHwnd);
  case Mode of
    ssmNone:
      Result := False;
    ssmNoOp:
      Result := True;
    ssmConfig:
      begin
        ShowScreensaverConfigDialog(ParentHwnd);
        Result := True;
      end;
    ssmRun:
      begin
        RunScreensaverEngine(False, 0);
        Result := True;
      end;
    ssmPreview:
      begin
        RunScreensaverEngine(True, ParentHwnd);
        Result := True;
      end;
  else
    Result := False;
  end;
end;
{$ENDIF}

end.
