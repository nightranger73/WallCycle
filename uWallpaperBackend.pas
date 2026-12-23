unit uWallpaperBackend;

{$mode objfpc}{$H+}

interface

uses
  {$IFDEF WINDOWS}
  Windows, Registry,
  {$ENDIF}
  Classes, SysUtils, Math, Process, FileUtil,
  uConfig;

type
  TBackendResult = record
    Success: Boolean;
    BackendName: string;
    CommandExecuted: string;
    Message: string;
  end;

function DetectDesktopEnvironment(Mode: TLinuxBackendMode): string;
function GetMutterExtensionNotice(Mode: TLinuxBackendMode; out NoticeText: string;
  out ExtensionActive: Boolean): Boolean;
function TryInstallAppImageGnomeExtension(Mode: TLinuxBackendMode;
  out DestDir, EnableCmd, ErrMsg: string): Boolean;
function BackendHasNativeTransition(Mode: TLinuxBackendMode): Boolean;
function BackendSupportsPerMonitorFiles(Mode: TLinuxBackendMode): Boolean;
function RecommendedSoftwareTransitionSteps(Mode: TLinuxBackendMode): Integer;

function ApplySystemWallpaper(const ImagePath: string;
  Mode: TLinuxBackendMode; Transition: TWallpaperTransition = wtFade;
  TransitionMs: Integer = 600;
  MultiMode: TMultiMonitorMode = mmPrimary): TBackendResult;

function ApplySystemMultiMonitorWallpapers(const ImagePaths: TStrings;
  Mode: TLinuxBackendMode; MultiMode: TMultiMonitorMode;
  Transition: TWallpaperTransition = wtFade;
  TransitionMs: Integer = 600): TBackendResult;

function IsFullscreenAppActive: Boolean;
function IsRunningOnBattery: Boolean;

function IsAutoStartEnabled: Boolean;
function SetAutoStartEnabled(Enabled: Boolean; out Msg: string): Boolean;

implementation

uses
  {$IFDEF WINDOWS}
  Forms,
  {$ENDIF}
  {$IFDEF LINUX}
  uWaylandLayer,
  {$ENDIF}
  {$IFDEF DARWIN}
  uMacWallpaper,
  {$ENDIF}
  uImageOverlay;

{$IFDEF UNIX}
function ExecCmd(const Exe: string; const Params: array of string;
  out OutputStr: string; WaitExit: Boolean = True; TimeoutMs: Integer = 5000): Boolean;
var
  P: TProcess;
  I, BytesRead: Integer;
  MS: TMemoryStream;
  Buf: array[0..4095] of Byte;
  StartTick: QWord;
begin
  Result := False;
  OutputStr := '';
  if Exe = '' then Exit;

  P := TProcess.Create(nil);
  MS := TMemoryStream.Create;
  try
    P.Executable := Exe;
    for I := Low(Params) to High(Params) do
      P.Parameters.Add(Params[I]);
    if WaitExit then
      P.Options := [poUsePipes, poStderrToOutPut, poNoConsole]
    else
      P.Options := [poNoConsole];
    try
      P.Execute;
      if WaitExit then
      begin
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
              OutputStr := 'Command timed out';
              Exit(False);
            end;
            Sleep(10);
          end;
        end;
        if MS.Size > 0 then
        begin
          SetLength(OutputStr, MS.Size);
          MS.Position := 0;
          MS.ReadBuffer(OutputStr[1], MS.Size);
          OutputStr := Trim(OutputStr);
        end;
        Result := (P.ExitStatus = 0);
      end
      else
        Result := True;
    except
      on E: Exception do
      begin
        OutputStr := E.Message;
        Result := False;
      end;
    end;
  finally
    MS.Free;
    P.Free;
  end;
end;

function FindExe(const Name: string): string;
begin
  Result := FindDefaultExecutablePath(Name);
end;
{$ENDIF}

function FormatGnomeStatusLabel(const BaseLabel: string): string;
{$IFDEF LINUX}
var
  ExtState: TGnomeExtState;
  Detail: string;
{$ENDIF}
begin
  Result := BaseLabel;
  {$IFDEF LINUX}
  ExtState := DetectGnomeBackgroundExtension(Detail);
  case ExtState of
    gesWallCycleEnabled:
      Result := 'GNOME Mutter (WallCycle Extension + OpenGL 3.3 / gsettings)';
    gesWallCycleDisabled:
      Result := BaseLabel + ' | Ext disabled: wallcycle@nightranger73.github.io';
    gesHanabiEnabled:
      Result := BaseLabel + ' | Hanabi detected (install WallCycle ext for GL shaders)';
    gesHidamariEnabled:
      Result := BaseLabel + ' | Hidamari detected (install WallCycle ext for GL shaders)';
  end;
  {$ENDIF}
end;

function DetectDesktopEnvironment(Mode: TLinuxBackendMode): string;
{$IFDEF LINUX}
var
  XDG, WaylandDisp, HyprSig, SwaySock, NiriSock, UmbrielSock: string;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  Exit('Windows Desktop (WorkerW OpenGL 3.3 / SystemParametersInfoW)');
  {$ENDIF}
  {$IFDEF DARWIN}
  Exit('macOS (Cocoa OpenGL / NSWorkspace)');
  {$ENDIF}

  {$IFDEF LINUX}
  if Mode <> lbAuto then
  begin
    case Mode of
      lbGnome: Exit(FormatGnomeStatusLabel('GNOME (gsettings)'));
      lbCinnamon: Exit('Cinnamon (gsettings)');
      lbMate: Exit('MATE (gsettings)');
      lbKDE: Exit('KDE Plasma (qdbus)');
      lbXFCE: Exit('XFCE 4 (xfconf-query)');
      lbHyprland: Exit('Hyprland (hyprpaper / awww / swww)');
      lbSway: Exit('Sway (swaymsg)');
      lbNiri: Exit('Niri (awww)');
      lbUmbriel: Exit('Umbriel (awww)');
      lbAwww: Exit('Wayland (awww)');
      lbSwww: Exit('Wayland (swww)');
      lbFeh: Exit('X11 (feh)');
      lbNitrogen: Exit('X11 (nitrogen)');
      lbOpenGLLayer: Exit('OpenGL 3.3 Live Shader Engine (Wayland Layer)');
    end;
  end;

  HyprSig := GetEnvironmentVariable('HYPRLAND_INSTANCE_SIGNATURE');
  SwaySock := GetEnvironmentVariable('SWAYSOCK');
  NiriSock := GetEnvironmentVariable('NIRI_SOCKET');
  UmbrielSock := GetEnvironmentVariable('UMBRIEL_SOCKET');
  WaylandDisp := GetEnvironmentVariable('WAYLAND_DISPLAY');
  XDG := UpperCase(GetEnvironmentVariable('XDG_CURRENT_DESKTOP') + ' ' +
    GetEnvironmentVariable('DESKTOP_SESSION'));

  if HyprSig <> '' then Exit('Hyprland (hyprpaper / awww / swww)');
  if SwaySock <> '' then Exit('Sway (swaymsg)');
  if (NiriSock <> '') or (Pos('NIRI', XDG) > 0) then Exit('Niri (awww)');
  if (UmbrielSock <> '') or (Pos('UMBRIEL', XDG) > 0) then Exit('Umbriel (awww)');
  if Pos('GNOME', XDG) > 0 then Exit(FormatGnomeStatusLabel('GNOME (gsettings)'));
  if Pos('UBUNTU', XDG) > 0 then Exit(FormatGnomeStatusLabel('GNOME / Ubuntu (gsettings)'));
  if Pos('BUDGIE', XDG) > 0 then Exit('GNOME / Budgie (gsettings)');
  if Pos('CINNAMON', XDG) > 0 then Exit('Cinnamon (gsettings)');
  if Pos('MATE', XDG) > 0 then Exit('MATE (gsettings)');
  if (Pos('KDE', XDG) > 0) or (Pos('PLASMA', XDG) > 0) then Exit('KDE Plasma (qdbus)');
  if Pos('XFCE', XDG) > 0 then Exit('XFCE 4 (xfconf-query)');
  if Pos('LXQT', XDG) > 0 then Exit('LXQt (pcmanfm-qt)');
  if (WaylandDisp <> '') and (FindExe('awww') <> '') then Exit('Wayland (awww)');
  if (WaylandDisp <> '') and (FindExe('swww') <> '') then Exit('Wayland (swww)');
  if FindExe('feh') <> '' then Exit('X11 (feh)');
  if FindExe('nitrogen') <> '' then Exit('X11 (nitrogen)');
  Result := 'Unknown Linux Environment';
  {$ENDIF}
end;

{$IFDEF LINUX}
function ResolveEffectiveLinuxMode(Mode: TLinuxBackendMode): TLinuxBackendMode;
var
  Detected: string;
begin
  // If lbOpenGLLayer falls back to the classic CLI backend, auto-detect the DE
  if (Mode <> lbAuto) and (Mode <> lbOpenGLLayer) then Exit(Mode);
  Detected := UpperCase(DetectDesktopEnvironment(lbAuto));
  if Pos('HYPRLAND', Detected) > 0 then Result := lbHyprland
  else if Pos('SWAY', Detected) > 0 then Result := lbSway
  else if Pos('NIRI', Detected) > 0 then Result := lbNiri
  else if Pos('UMBRIEL', Detected) > 0 then Result := lbUmbriel
  else if Pos('GNOME', Detected) > 0 then Result := lbGnome
  else if Pos('CINNAMON', Detected) > 0 then Result := lbCinnamon
  else if Pos('MATE', Detected) > 0 then Result := lbMate
  else if Pos('KDE', Detected) > 0 then Result := lbKDE
  else if Pos('XFCE', Detected) > 0 then Result := lbXFCE
  else if Pos('AWWW', Detected) > 0 then Result := lbAwww
  else if Pos('SWWW', Detected) > 0 then Result := lbSwww
  else if Pos('NITROGEN', Detected) > 0 then Result := lbNitrogen
  else Result := lbFeh;
end;

function AwwwTransitionName(T: TWallpaperTransition): string;
begin
  case T of
    wtNone: Result := 'none';
    wtFade: Result := 'fade';
    wtWipe: Result := 'wipe';
    wtLeft: Result := 'left';
    wtRight: Result := 'right';
    wtCenter: Result := 'center';
  else
    Result := 'fade';
  end;
end;

function FormatTransitionSec(Ms: Integer): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := FormatFloat('0.00', EnsureRange(Ms, 200, 5000) / 1000.0, FS);
end;
{$ENDIF}

function GetMutterExtensionNotice(Mode: TLinuxBackendMode; out NoticeText: string;
  out ExtensionActive: Boolean): Boolean;
{$IFDEF LINUX}
var
  Eff: TLinuxBackendMode;
  XDG, Detail: string;
  ExtState: TGnomeExtState;
  IsMutter: Boolean;
{$ENDIF}
begin
  Result := False;
  NoticeText := '';
  ExtensionActive := False;
  {$IFDEF LINUX}
  Eff := ResolveEffectiveLinuxMode(Mode);
  XDG := UpperCase(GetEnvironmentVariable('XDG_CURRENT_DESKTOP') + ' ' +
    GetEnvironmentVariable('DESKTOP_SESSION'));
  IsMutter := (Eff = lbGnome) or
    ((Mode = lbOpenGLLayer) and
     ((Pos('GNOME', XDG) > 0) or (Pos('UBUNTU', XDG) > 0) or (Pos('BUDGIE', XDG) > 0)));
  if not IsMutter then Exit;

  Result := True;
  ExtState := DetectGnomeBackgroundExtension(Detail);
  ExtensionActive := (ExtState = gesWallCycleEnabled);
  case ExtState of
    gesWallCycleEnabled:
      NoticeText :=
        'GNOME Mutter detected — WallCycle GNOME Shell extension is active (https://github.com/nightranger73/WallCycle)';
    gesWallCycleDisabled:
      NoticeText :=
        'GNOME Mutter detected: enable the WallCycle GNOME Shell extension for GLSL transitions — https://github.com/nightranger73/WallCycle';
  else
    NoticeText :=
      'GNOME Mutter detected: install the WallCycle GNOME Shell extension for GLSL transitions — https://github.com/nightranger73/WallCycle';
  end;
  {$ENDIF}
end;

{$IFDEF LINUX}
function ReadSmallFileBytes(const FilePath: string; out Content: string): Boolean;
var
  FS: TFileStream;
begin
  Result := False;
  Content := '';
  if not FileExists(FilePath) then Exit;
  try
    FS := TFileStream.Create(FilePath, fmOpenRead or fmShareDenyNone);
    try
      if FS.Size > 1024 * 1024 then Exit(False);
      if FS.Size > 0 then
      begin
        SetLength(Content, FS.Size);
        FS.ReadBuffer(Content[1], FS.Size);
      end;
      Result := True;
    finally
      FS.Free;
    end;
  except
    Result := False;
  end;
end;
{$ENDIF}

function TryInstallAppImageGnomeExtension(Mode: TLinuxBackendMode;
  out DestDir, EnableCmd, ErrMsg: string): Boolean;
{$IFDEF LINUX}
const
  EXT_UUID = 'wallcycle@nightranger73.github.io';
var
  AppImageEnv, AppDirEnv, HomeDir, XDG, SrcDir: string;
  SrcMeta, SrcJs, DstMeta, DstJs: string;
  UserMetaPath, UserJsPath: string;
  HasUserMeta, HasUserJs, HasSysExt, NeedsInstallOrUpdate: Boolean;
  Eff: TLinuxBackendMode;
  IsMutter: Boolean;
{$ENDIF}
begin
  Result := False;
  DestDir := '';
  EnableCmd := 'gnome-extensions enable wallcycle@nightranger73.github.io';
  ErrMsg := '';
  {$IFDEF LINUX}
  // Only run when executed from an AppImage package
  AppImageEnv := Trim(GetEnvironmentVariable('APPIMAGE'));
  AppDirEnv := Trim(GetEnvironmentVariable('APPDIR'));
  if (AppImageEnv = '') or (AppDirEnv = '') then Exit;

  // Only run when GNOME / Mutter desktop is detected
  Eff := ResolveEffectiveLinuxMode(Mode);
  XDG := UpperCase(GetEnvironmentVariable('XDG_CURRENT_DESKTOP') + ' ' +
    GetEnvironmentVariable('DESKTOP_SESSION'));
  IsMutter := (Eff = lbGnome) or
    (Pos('GNOME', XDG) > 0) or (Pos('UBUNTU', XDG) > 0) or (Pos('BUDGIE', XDG) > 0);
  if not IsMutter then Exit;

  HomeDir := Trim(GetEnvironmentVariable('HOME'));
  if HomeDir = '' then Exit;
  HomeDir := IncludeTrailingPathDelimiter(HomeDir);

  SrcDir := IncludeTrailingPathDelimiter(AppDirEnv) +
    'usr/share/gnome-shell/extensions/' + EXT_UUID;
  if (not ReadSmallFileBytes(SrcDir + '/metadata.json', SrcMeta)) or
     (not ReadSmallFileBytes(SrcDir + '/extension.js', SrcJs)) then
  begin
    ErrMsg := 'Bundled GNOME Shell extension files not found inside AppImage';
    Exit;
  end;

  DestDir := HomeDir + '.local/share/gnome-shell/extensions/' + EXT_UUID;
  UserMetaPath := DestDir + '/metadata.json';
  UserJsPath := DestDir + '/extension.js';

  HasUserMeta := ReadSmallFileBytes(UserMetaPath, DstMeta);
  HasUserJs := ReadSmallFileBytes(UserJsPath, DstJs);
  HasSysExt :=
    (FileExists('/usr/share/gnome-shell/extensions/' + EXT_UUID + '/metadata.json') and
     FileExists('/usr/share/gnome-shell/extensions/' + EXT_UUID + '/extension.js')) or
    (FileExists('/usr/local/share/gnome-shell/extensions/' + EXT_UUID + '/metadata.json') and
     FileExists('/usr/local/share/gnome-shell/extensions/' + EXT_UUID + '/extension.js'));

  // If a complete system-wide extension exists and no user override is present, leave it to the OS package
  if HasSysExt and (not HasUserMeta) and (not HasUserJs) then
    Exit;

  // Install if missing/incomplete, or auto-update user copy when AppImage ships newer files
  NeedsInstallOrUpdate :=
    (not HasUserMeta) or (not HasUserJs) or (DstMeta <> SrcMeta) or (DstJs <> SrcJs);
  if not NeedsInstallOrUpdate then
    Exit;

  if not ForceDirectories(DestDir) then
  begin
    ErrMsg := 'Unable to create directory: ' + DestDir;
    Exit;
  end;

  // Write extension.js first, then metadata.json atomically so partial writes never leave a broken install
  if (not AtomicWriteTextFile(UserJsPath, SrcJs)) or
     (not AtomicWriteTextFile(UserMetaPath, SrcMeta)) then
  begin
    ErrMsg := 'Failed to copy GNOME Shell extension files to ' + DestDir;
    Exit;
  end;

  Result := True;
  {$ENDIF}
end;

function BackendHasNativeTransition(Mode: TLinuxBackendMode): Boolean;
{$IFDEF LINUX}
var
  Eff: TLinuxBackendMode;
  OutStr: string;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  Exit(False);
  {$ENDIF}
  {$IFDEF DARWIN}
  Exit(False);
  {$ENDIF}
  {$IFDEF LINUX}
  Eff := ResolveEffectiveLinuxMode(Mode);
  if Eff in [lbGnome, lbNiri, lbUmbriel, lbAwww, lbSwww] then
    Exit(True);
  if Eff = lbHyprland then
  begin
    if (FindExe('awww') <> '') and ExecCmd(FindExe('awww'), ['query'], OutStr) then Exit(True);
    if (FindExe('swww') <> '') and ExecCmd(FindExe('swww'), ['query'], OutStr) then Exit(True);
  end;
  Result := False;
  {$ENDIF}
end;

function BackendSupportsPerMonitorFiles(Mode: TLinuxBackendMode): Boolean;
{$IFDEF LINUX}
var
  Eff: TLinuxBackendMode;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  Exit(False);
  {$ENDIF}
  {$IFDEF DARWIN}
  Exit(True);
  {$ENDIF}
  {$IFDEF LINUX}
  Eff := ResolveEffectiveLinuxMode(Mode);
  Result := Eff in [lbKDE, lbXFCE, lbHyprland, lbSway, lbNiri, lbUmbriel, lbAwww, lbSwww, lbFeh, lbNitrogen];
  {$ENDIF}
end;

function RecommendedSoftwareTransitionSteps(Mode: TLinuxBackendMode): Integer;
{$IFDEF LINUX}
var
  Eff: TLinuxBackendMode;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  Exit(6);
  {$ENDIF}
  {$IFDEF DARWIN}
  Exit(4);
  {$ENDIF}
  {$IFDEF LINUX}
  Eff := ResolveEffectiveLinuxMode(Mode);
  if Eff in [lbFeh, lbNitrogen] then
    Result := 6
  else
    Result := 4;
  {$ENDIF}
end;

function HasControlChars(const S: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(S) do
    if (Ord(S[I]) < 32) or (Ord(S[I]) = 127) then
      Exit(True);
end;

function EncodeFileUri(const AbsPath: string): string;
var
  I: Integer;
  Ch: Char;
  B: Byte;
begin
  Result := 'file://';
  for I := 1 to Length(AbsPath) do
  begin
    Ch := AbsPath[I];
    B := Ord(Ch);
    if (Ch in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~', '/']) then
      Result := Result + Ch
    else
      Result := Result + '%' + IntToHex(B, 2);
  end;
end;

function EscapeJsString(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    case Ch of
      '\': Result := Result + '\\';
      '"': Result := Result + '\"';
      #10: Result := Result + '\n';
      #13: Result := Result + '\r';
      #0..#9, #11..#12, #14..#31: ; // Strip control chars
    else
      Result := Result + Ch;
    end;
  end;
end;

function QuoteSwayArg(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '"';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if (Ord(Ch) < 32) or (Ord(Ch) = 127) then Continue;
    if (Ch = '\') or (Ch = '"') then
      Result := Result + '\' + Ch
    else
      Result := Result + Ch;
  end;
  Result := Result + '"';
end;

function FormatXdgDesktopExecArg(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '"';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if (Ord(Ch) < 32) or (Ord(Ch) = 127) then Continue;
    if Ch = '%' then
      Result := Result + '%%'
    else if (Ch = '\') or (Ch = '"') or (Ch = '`') or (Ch = '$') then
      Result := Result + '\' + Ch
    else
      Result := Result + Ch;
  end;
  Result := Result + '"';
end;

{$IFDEF DARWIN}
function ApplyMacWallpapers(const ImagePaths: TStrings; out CmdLog, Msg: string): Boolean;
var
  OsaExe, Script, EscPath, OutStr: string;
begin
  CmdLog := 'NSWorkspace.setDesktopImageURL (per-screen)';
  if SetMacDesktopWallpapers(ImagePaths, Msg) then
    Exit(True);

  // Fallback to osascript if NSWorkspace failed
  OsaExe := FindExe('osascript');
  if (OsaExe <> '') and (ImagePaths.Count > 0) and (not HasControlChars(ImagePaths[0])) then
  begin
    EscPath := StringReplace(ImagePaths[0], '\', '\\', [rfReplaceAll]);
    EscPath := StringReplace(EscPath, '"', '\"', [rfReplaceAll]);
    Script := 'tell application "System Events" to tell every desktop to set picture to POSIX file "' + EscPath + '"';
    CmdLog := 'osascript (System Events desktop picture)';
    Result := ExecCmd(OsaExe, ['-e', Script], OutStr);
    if OutStr <> '' then Msg := OutStr;
    Exit;
  end;

  Result := False;
end;
{$ENDIF}

{$IFDEF LINUX}
function ApplyKDEMulti(const ImagePaths: TStrings; out CmdLog, Msg: string): Boolean;
var
  QDBus, Script, PathsArrayJS, OutStr, EscPath: string;
  I: Integer;
begin
  QDBus := FindExe('qdbus6');
  if QDBus = '' then QDBus := FindExe('qdbus-qt5');
  if QDBus = '' then QDBus := FindExe('qdbus');
  if QDBus = '' then
  begin
    CmdLog := 'qdbus';
    Msg := 'qdbus / qdbus6 not found in PATH';
    Exit(False);
  end;

  PathsArrayJS := '[';
  for I := 0 to ImagePaths.Count - 1 do
  begin
    EscPath := EscapeJsString(EncodeFileUri(ImagePaths[I]));
    if I > 0 then PathsArrayJS := PathsArrayJS + ',';
    PathsArrayJS := PathsArrayJS + '"' + EscPath + '"';
  end;
  PathsArrayJS := PathsArrayJS + ']';

  Script :=
    'var imgs = ' + PathsArrayJS + '; ' +
    'var allDesktops = desktops(); ' +
    'var active = []; ' +
    'for (var i = 0; i < allDesktops.length; i++) { ' +
    '  if (typeof allDesktops[i].screen === "undefined" || allDesktops[i].screen >= 0) ' +
    '    active.push(allDesktops[i]); ' +
    '} ' +
    'if (active.length === 0) active = allDesktops; ' +
    'active.sort(function(a, b) { return (a.screen || 0) - (b.screen || 0); }); ' +
    'for (var k = 0; k < active.length; k++) { ' +
    '  var d = active[k]; ' +
    '  d.wallpaperPlugin = "org.kde.image"; ' +
    '  d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"]; ' +
    '  d.writeConfig("FillMode", 2); ' +
    '  d.writeConfig("Image", imgs[k % imgs.length]); ' +
    '  try { d.reloadConfig(); } catch(e) {} ' +
    '}';

  CmdLog := QDBus + ' org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript';
  Result := ExecCmd(QDBus, [
    'org.kde.plasmashell',
    '/PlasmaShell',
    'org.kde.PlasmaShell.evaluateScript',
    Script
  ], OutStr);
  Msg := OutStr;
end;

function ApplyKDE(const ImagePath: string; out CmdLog, Msg: string): Boolean;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.Add(ImagePath);
    Result := ApplyKDEMulti(SL, CmdLog, Msg);
  finally
    SL.Free;
  end;
end;

function ExtractXfceMonitorPrefix(const PropPath: string): string;
var
  P: Integer;
begin
  Result := '';
  P := Pos('/monitor', PropPath);
  if P = 0 then Exit;
  P := Pos('/', Copy(PropPath, P + 1, Length(PropPath)));
  if P = 0 then Exit;
  Result := Copy(PropPath, 1, Pos('/monitor', PropPath) + P);
end;

function ApplyXFCEMulti(const ImagePaths: TStrings; out CmdLog, Msg: string): Boolean;
var
  Xfconf, OutStr, Prop, StyleProp, Prefix, ImgPath, MonKey: string;
  Props, Monitors: TStringList;
  PhysMons: TDisplayMonitorArray;
  I, J, MonIdx: Integer;
  AlreadyKnown: Boolean;
begin
  Xfconf := FindExe('xfconf-query');
  if Xfconf = '' then
  begin
    CmdLog := 'xfconf-query';
    Msg := 'xfconf-query not found in PATH';
    Exit(False);
  end;

  CmdLog := 'xfconf-query -c xfce4-desktop -l';
  ExecCmd(Xfconf, ['-c', 'xfce4-desktop', '-l'], OutStr);

  Result := False;
  Props := TStringList.Create;
  Monitors := TStringList.Create;
  try
    Monitors.CaseSensitive := False;
    Props.Text := OutStr;
    for I := 0 to Props.Count - 1 do
    begin
      Prop := Trim(Props[I]);
      if (Pos('/last-image', Prop) > 0) or (Pos('/image-path', Prop) > 0) then
      begin
        Prefix := ExtractXfceMonitorPrefix(Prop);
        if Prefix = '' then Prefix := 'default';
        MonIdx := Monitors.IndexOf(Prefix);
        if MonIdx < 0 then
          MonIdx := Monitors.Add(Prefix);
        ImgPath := ImagePaths[MonIdx mod ImagePaths.Count];
        if ExecCmd(Xfconf, ['-c', 'xfce4-desktop', '-p', Prop, '-s', ImgPath], OutStr) then
          Result := True;

        if Pos('/last-image', Prop) > 0 then
          StyleProp := Copy(Prop, 1, Pos('/last-image', Prop)) + 'image-style'
        else
          StyleProp := Copy(Prop, 1, Pos('/image-path', Prop)) + 'image-style';
        ExecCmd(Xfconf, ['-c', 'xfce4-desktop', '-p', StyleProp, '--create', '-t', 'int', '-s', '5'], OutStr);
      end;
    end;

    // Ensure connected secondary monitors that never had an xfconf entry also get updated
    GetDisplayMonitors(PhysMons);
    for I := 0 to High(PhysMons) do
    begin
      if (PhysMons[I].Name = '') or (Pos('Monitor-', PhysMons[I].Name) = 1) then Continue;
      MonKey := '/monitor' + PhysMons[I].Name + '/';
      AlreadyKnown := False;
      for J := 0 to Monitors.Count - 1 do
        if Pos(LowerCase(MonKey), LowerCase(Monitors[J])) > 0 then
        begin
          AlreadyKnown := True;
          Break;
        end;
      if not AlreadyKnown then
      begin
        MonIdx := Monitors.Add('/backdrop/screen0' + MonKey);
        ImgPath := ImagePaths[MonIdx mod ImagePaths.Count];
        Prop := '/backdrop/screen0' + MonKey + 'workspace0/last-image';
        StyleProp := '/backdrop/screen0' + MonKey + 'workspace0/image-style';
        if ExecCmd(Xfconf, ['-c', 'xfce4-desktop', '-p', Prop, '--create', '-t', 'string', '-s', ImgPath], OutStr) then
          Result := True;
        ExecCmd(Xfconf, ['-c', 'xfce4-desktop', '-p', StyleProp, '--create', '-t', 'int', '-s', '5'], OutStr);
      end;
    end;

    if Result then
      Msg := Format('Updated %d XFCE monitor(s)', [Max(1, Monitors.Count)])
    else
      Msg := 'No /last-image property found in xfce4-desktop';
  finally
    Monitors.Free;
    Props.Free;
  end;
end;

function ApplyXFCE(const ImagePath: string; out CmdLog, Msg: string): Boolean;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.Add(ImagePath);
    Result := ApplyXFCEMulti(SL, CmdLog, Msg);
  finally
    SL.Free;
  end;
end;

procedure QueryAwwwOutputs(const ExeName: string; Outputs: TStringList);
var
  OutStr, Line, OutName: string;
  Lines: TStringList;
  I, ColonPos: Integer;
begin
  Outputs.Clear;
  if not ExecCmd(ExeName, ['query'], OutStr) then Exit;
  Lines := TStringList.Create;
  try
    Lines.Text := OutStr;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if Line = '' then Continue;
      if Pos('Output ', Line) = 1 then
        Delete(Line, 1, 7);
      ColonPos := Pos(':', Line);
      if ColonPos > 1 then
      begin
        OutName := Trim(Copy(Line, 1, ColonPos - 1));
        if (OutName <> '') and (Outputs.IndexOf(OutName) < 0) then
          Outputs.Add(OutName);
      end;
    end;
  finally
    Lines.Free;
  end;
end;

procedure QuerySwayOutputs(const SwayExe: string; Outputs: TStringList);
var
  OutStr, Chunk, OutName: string;
  P, Q1, Q2: Integer;
begin
  Outputs.Clear;
  if not ExecCmd(SwayExe, ['-t', 'get_outputs'], OutStr) then Exit;
  Chunk := OutStr;
  while True do
  begin
    P := Pos('"name":', Chunk);
    if P = 0 then Break;
    Delete(Chunk, 1, P + 6);
    Q1 := Pos('"', Chunk);
    if Q1 = 0 then Break;
    Delete(Chunk, 1, Q1);
    Q2 := Pos('"', Chunk);
    if Q2 = 0 then Break;
    OutName := Trim(Copy(Chunk, 1, Q2 - 1));
    Delete(Chunk, 1, Q2);
    if (OutName <> '') and (Outputs.IndexOf(OutName) < 0) then
      Outputs.Add(OutName);
  end;
end;

procedure QueryHyprOutputs(const HyprCtl: string; Outputs: TStringList);
var
  OutStr, Line, Rest, OutName: string;
  Lines: TStringList;
  I, Sp: Integer;
begin
  Outputs.Clear;
  if not ExecCmd(HyprCtl, ['monitors'], OutStr) then Exit;
  Lines := TStringList.Create;
  try
    Lines.Text := OutStr;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if Pos('Monitor ', Line) = 1 then
      begin
        Rest := Trim(Copy(Line, 9, Length(Line)));
        Sp := Pos(' ', Rest);
        if Sp > 1 then
          OutName := Copy(Rest, 1, Sp - 1)
        else
          OutName := Rest;
        if (OutName <> '') and (Outputs.IndexOf(OutName) < 0) then
          Outputs.Add(OutName);
      end;
    end;
  finally
    Lines.Free;
  end;
end;

function RunAwwwMulti(const ExePath: string; const ImagePaths: TStrings;
  Transition: TWallpaperTransition; TransitionMs: Integer;
  out CmdLog, Msg: string): Boolean;
var
  Outputs: TStringList;
  TName, TDur, OutStr, ImgPath: string;
  I: Integer;
begin
  Result := False;
  TName := AwwwTransitionName(Transition);
  TDur := FormatTransitionSec(TransitionMs);
  Outputs := TStringList.Create;
  try
    if ImagePaths.Count > 1 then
      QueryAwwwOutputs(ExePath, Outputs);

    if Outputs.Count > 1 then
    begin
      Result := True;
      for I := 0 to Outputs.Count - 1 do
      begin
        ImgPath := ImagePaths[I mod ImagePaths.Count];
        if Transition = wtNone then
        begin
          if not ExecCmd(ExePath, ['img', '-o', Outputs[I], '--resize', 'crop', ImgPath, '--transition-type', 'none'], OutStr) then
            Result := False;
        end
        else
        begin
          if not ExecCmd(ExePath, ['img', '-o', Outputs[I], '--resize', 'crop', ImgPath, '--transition-type', TName,
            '--transition-duration', TDur], OutStr) then
            Result := False;
        end;
      end;
      CmdLog := Format('%s img -o <each monitor> (%d outputs)', [ExtractFileName(ExePath), Outputs.Count]);
      Msg := OutStr;
      Exit;
    end;

    ImgPath := ImagePaths[0];
    if Transition = wtNone then
    begin
      CmdLog := ExtractFileName(ExePath) + ' img --resize crop ' + ImgPath + ' --transition-type none';
      Result := ExecCmd(ExePath, ['img', '--resize', 'crop', ImgPath, '--transition-type', 'none'], OutStr);
    end
    else
    begin
      CmdLog := Format('%s img --resize crop %s --transition-type %s --transition-duration %s',
        [ExtractFileName(ExePath), ImgPath, TName, TDur]);
      Result := ExecCmd(ExePath, ['img', '--resize', 'crop', ImgPath, '--transition-type', TName,
        '--transition-duration', TDur], OutStr);
    end;
    Msg := OutStr;
  finally
    Outputs.Free;
  end;
end;

function ApplyNitrogenMulti(const ImagePaths: TStrings; out CmdLog, Msg: string): Boolean;
var
  Exe, OutStr, ImgPath: string;
  HeadCount, I: Integer;
begin
  Result := False;
  Exe := FindExe('nitrogen');
  if Exe = '' then
  begin
    CmdLog := 'nitrogen';
    Msg := 'nitrogen not found in PATH';
    Exit;
  end;

  HeadCount := Max(ImagePaths.Count, GetDisplayMonitorCount);
  Result := True;
  for I := 0 to HeadCount - 1 do
  begin
    ImgPath := ImagePaths[I mod ImagePaths.Count];
    if not ExecCmd(Exe, ['--head=' + IntToStr(I), '--set-zoom-fill', '--save', ImgPath], OutStr) then
      Result := False;
  end;
  CmdLog := Format('nitrogen --head=0..%d --set-zoom-fill --save', [HeadCount - 1]);
  Msg := OutStr;
end;

function ApplyAwwwMulti(const ImagePaths: TStrings; Transition: TWallpaperTransition;
  TransitionMs: Integer; out CmdLog, Msg: string): Boolean;
var
  Awww, Swww, OutStr: string;
begin
  Awww := FindExe('awww');
  if Awww <> '' then
  begin
    if not ExecCmd(Awww, ['query'], OutStr) then
    begin
      if FindExe('awww-daemon') <> '' then
      begin
        ExecCmd(FindExe('awww-daemon'), [], OutStr, False);
        Sleep(250);
      end;
    end;
    Result := RunAwwwMulti(Awww, ImagePaths, Transition, TransitionMs, CmdLog, Msg);
    Exit;
  end;

  Swww := FindExe('swww');
  if Swww <> '' then
  begin
    Result := RunAwwwMulti(Swww, ImagePaths, Transition, TransitionMs, CmdLog, Msg);
    Exit;
  end;

  CmdLog := 'awww img';
  Msg := 'awww not found in PATH (install awww and start awww-daemon)';
  Result := False;
end;

function ApplyAwww(const ImagePath: string; Transition: TWallpaperTransition;
  TransitionMs: Integer; out CmdLog, Msg: string): Boolean;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.Add(ImagePath);
    Result := ApplyAwwwMulti(SL, Transition, TransitionMs, CmdLog, Msg);
  finally
    SL.Free;
  end;
end;

function ApplyHyprlandMulti(const ImagePaths: TStrings; Transition: TWallpaperTransition;
  TransitionMs: Integer; out CmdLog, Msg: string): Boolean;
var
  HyprCtl, Awww, Swww, OutStr, ImgPath: string;
  Outputs: TStringList;
  I: Integer;
begin
  Awww := FindExe('awww');
  if (Awww <> '') and ExecCmd(Awww, ['query'], OutStr) then
  begin
    Result := RunAwwwMulti(Awww, ImagePaths, Transition, TransitionMs, CmdLog, Msg);
    Exit;
  end;

  Swww := FindExe('swww');
  if (Swww <> '') and ExecCmd(Swww, ['query'], OutStr) then
  begin
    Result := RunAwwwMulti(Swww, ImagePaths, Transition, TransitionMs, CmdLog, Msg);
    Exit;
  end;

  HyprCtl := FindExe('hyprctl');
  if HyprCtl = '' then
  begin
    CmdLog := 'hyprctl';
    Msg := 'hyprctl, awww and swww not found';
    Exit(False);
  end;

  Outputs := TStringList.Create;
  try
    if ImagePaths.Count > 1 then
      QueryHyprOutputs(HyprCtl, Outputs);

    if Outputs.Count > 1 then
    begin
      Result := True;
      for I := 0 to Outputs.Count - 1 do
      begin
        ImgPath := ImagePaths[I mod ImagePaths.Count];
        ExecCmd(HyprCtl, ['hyprpaper', 'preload', ImgPath], OutStr);
        if not ExecCmd(HyprCtl, ['hyprpaper', 'wallpaper', Outputs[I] + ',' + ImgPath], OutStr) then
          Result := False;
      end;
      ExecCmd(HyprCtl, ['hyprpaper', 'unload', 'unused'], OutStr);
      CmdLog := Format('hyprctl hyprpaper per monitor (%d outputs)', [Outputs.Count]);
      Msg := OutStr;
      Exit;
    end;

    ImgPath := ImagePaths[0];
    ExecCmd(HyprCtl, ['hyprpaper', 'preload', ImgPath], OutStr);
    CmdLog := 'hyprctl hyprpaper wallpaper ,' + ImgPath;
    Result := ExecCmd(HyprCtl, ['hyprpaper', 'wallpaper', ',' + ImgPath], OutStr);
    ExecCmd(HyprCtl, ['hyprpaper', 'unload', 'unused'], OutStr);
    Msg := OutStr;
  finally
    Outputs.Free;
  end;
end;

function ApplyHyprland(const ImagePath: string; Transition: TWallpaperTransition;
  TransitionMs: Integer; out CmdLog, Msg: string): Boolean;
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.Add(ImagePath);
    Result := ApplyHyprlandMulti(SL, Transition, TransitionMs, CmdLog, Msg);
  finally
    SL.Free;
  end;
end;
{$ENDIF}

function ApplySystemWallpaper(const ImagePath: string;
  Mode: TLinuxBackendMode; Transition: TWallpaperTransition;
  TransitionMs: Integer; MultiMode: TMultiMonitorMode): TBackendResult;
{$IFDEF WINDOWS}
var
  Reg: TRegistry;
  WPath: UnicodeString;
  StyleVal: string;
{$ENDIF}
{$IFDEF DARWIN}
var
  MacPaths: TStringList;
{$ENDIF}
{$IFDEF LINUX}
var
  Exe, OutStr, PicOpt: string;
  TargetMode: TLinuxBackendMode;
  Outputs: TStringList;
{$ENDIF}
begin
  Result.Success := False;
  Result.BackendName := DetectDesktopEnvironment(Mode);
  Result.CommandExecuted := '';
  Result.Message := '';

  if not FileExists(ImagePath) then
  begin
    Result.Message := 'Image file not found: ' + ImagePath;
    Exit;
  end;

  {$IFDEF WINDOWS}
  if NeedsCompositeForSingleFileBackend(MultiMode) then
    StyleVal := '22'
  else
    StyleVal := '10';

  Reg := TRegistry.Create(KEY_WRITE);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKey('Control Panel\Desktop', True) then
    begin
      Reg.WriteString('WallpaperStyle', StyleVal);
      Reg.WriteString('TileWallpaper', '0');
      Reg.CloseKey;
    end;
  finally
    Reg.Free;
  end;

  WPath := UnicodeString(ImagePath);
  Result.CommandExecuted := 'SystemParametersInfoW(SPI_SETDESKWALLPAPER)';
  if SystemParametersInfoW(SPI_SETDESKWALLPAPER, 0, PWideChar(WPath),
    SPIF_UPDATEINIFILE or SPIF_SENDCHANGE) then
  begin
    Result.Success := True;
    Result.Message := 'Windows wallpaper updated successfully';
  end
  else
  begin
    Result.Message := 'Win32 error: ' + SysErrorMessage(GetLastOSError);
  end;
  {$ENDIF}

  {$IFDEF DARWIN}
  MacPaths := TStringList.Create;
  try
    MacPaths.Add(ImagePath);
    Result.Success := ApplyMacWallpapers(MacPaths, Result.CommandExecuted, Result.Message);
  finally
    MacPaths.Free;
  end;
  {$ENDIF}

  {$IFDEF LINUX}
  TargetMode := ResolveEffectiveLinuxMode(Mode);
  if NeedsCompositeForSingleFileBackend(MultiMode) then
    PicOpt := 'spanned'
  else
    PicOpt := 'zoom';

  case TargetMode of
    lbGnome:
      begin
        Exe := FindExe('gsettings');
        Result.CommandExecuted := 'gsettings set org.gnome.desktop.background picture-uri ' + EncodeFileUri(ImagePath);
        ExecCmd(Exe, ['set', 'org.gnome.desktop.background', 'picture-options', PicOpt], OutStr);
        Result.Success := ExecCmd(Exe, ['set', 'org.gnome.desktop.background', 'picture-uri', EncodeFileUri(ImagePath)], OutStr) and
          ExecCmd(Exe, ['set', 'org.gnome.desktop.background', 'picture-uri-dark', EncodeFileUri(ImagePath)], OutStr);
        Result.Message := OutStr;
      end;
    lbCinnamon:
      begin
        Exe := FindExe('gsettings');
        Result.CommandExecuted := 'gsettings set org.cinnamon.desktop.background picture-uri ' + EncodeFileUri(ImagePath);
        ExecCmd(Exe, ['set', 'org.cinnamon.desktop.background', 'picture-options', PicOpt], OutStr);
        Result.Success := ExecCmd(Exe, ['set', 'org.cinnamon.desktop.background', 'picture-uri', EncodeFileUri(ImagePath)], OutStr);
        Result.Message := OutStr;
      end;
    lbMate:
      begin
        Exe := FindExe('gsettings');
        Result.CommandExecuted := 'gsettings set org.mate.desktop.background picture-filename ' + ImagePath;
        ExecCmd(Exe, ['set', 'org.mate.desktop.background', 'picture-options', PicOpt], OutStr);
        Result.Success := ExecCmd(Exe, ['set', 'org.mate.desktop.background', 'picture-filename', ImagePath], OutStr);
        Result.Message := OutStr;
      end;
    lbKDE:
      Result.Success := ApplyKDE(ImagePath, Result.CommandExecuted, Result.Message);
    lbXFCE:
      Result.Success := ApplyXFCE(ImagePath, Result.CommandExecuted, Result.Message);
    lbHyprland:
      Result.Success := ApplyHyprland(ImagePath, Transition, TransitionMs, Result.CommandExecuted, Result.Message);
    lbSway:
      begin
        Exe := FindExe('swaymsg');
        if HasControlChars(ImagePath) then
        begin
          Result.Message := 'Invalid control characters in wallpaper path';
          Exit;
        end;
        Result.CommandExecuted := 'swaymsg output * bg ' + QuoteSwayArg(ImagePath) + ' fill';
        Result.Success := ExecCmd(Exe, ['--', 'output * bg ' + QuoteSwayArg(ImagePath) + ' fill'], OutStr);
        Result.Message := OutStr;
      end;
    lbNiri, lbUmbriel, lbAwww:
      Result.Success := ApplyAwww(ImagePath, Transition, TransitionMs, Result.CommandExecuted, Result.Message);
    lbSwww:
      begin
        Exe := FindExe('swww');
        if Transition = wtNone then
        begin
          Result.CommandExecuted := 'swww img --resize crop ' + ImagePath + ' --transition-type none';
          Result.Success := ExecCmd(Exe, ['img', '--resize', 'crop', ImagePath, '--transition-type', 'none'], OutStr);
        end
        else
        begin
          Result.CommandExecuted := Format('swww img --resize crop %s --transition-type %s --transition-duration %s',
            [ImagePath, AwwwTransitionName(Transition), FormatTransitionSec(TransitionMs)]);
          Result.Success := ExecCmd(Exe, ['img', '--resize', 'crop', ImagePath, '--transition-type', AwwwTransitionName(Transition),
            '--transition-duration', FormatTransitionSec(TransitionMs)], OutStr);
        end;
        Result.Message := OutStr;
      end;
    lbNitrogen:
      begin
        Outputs := TStringList.Create;
        try
          Outputs.Add(ImagePath);
          Result.Success := ApplyNitrogenMulti(Outputs, Result.CommandExecuted, Result.Message);
        finally
          Outputs.Free;
        end;
      end;
  else
    begin
      Exe := FindExe('feh');
      Result.CommandExecuted := 'feh --bg-fill ' + ImagePath;
      Result.Success := ExecCmd(Exe, ['--bg-fill', ImagePath], OutStr);
      Result.Message := OutStr;
    end;
  end;
  {$ENDIF}
end;

function ApplySystemMultiMonitorWallpapers(const ImagePaths: TStrings;
  Mode: TLinuxBackendMode; MultiMode: TMultiMonitorMode;
  Transition: TWallpaperTransition; TransitionMs: Integer): TBackendResult;
{$IFDEF LINUX}
var
  Exe, OutStr: string;
  TargetMode: TLinuxBackendMode;
  Outputs: TStringList;
  FehArgs: array of string;
  I: Integer;
{$ENDIF}
begin
  Result.Success := False;
  Result.BackendName := DetectDesktopEnvironment(Mode);
  Result.CommandExecuted := '';
  Result.Message := '';

  if (ImagePaths = nil) or (ImagePaths.Count = 0) then
  begin
    Result.Message := 'No image paths supplied.';
    Exit;
  end;

  if ImagePaths.Count = 1 then
  begin
    Result := ApplySystemWallpaper(ImagePaths[0], Mode, Transition, TransitionMs, MultiMode);
    Exit;
  end;

  {$IFDEF WINDOWS}
  Result := ApplySystemWallpaper(ImagePaths[0], Mode, Transition, TransitionMs, MultiMode);
  {$ENDIF}

  {$IFDEF DARWIN}
  Result.Success := ApplyMacWallpapers(ImagePaths, Result.CommandExecuted, Result.Message);
  {$ENDIF}

  {$IFDEF LINUX}
  TargetMode := ResolveEffectiveLinuxMode(Mode);
  case TargetMode of
    lbKDE:
      Result.Success := ApplyKDEMulti(ImagePaths, Result.CommandExecuted, Result.Message);
    lbXFCE:
      Result.Success := ApplyXFCEMulti(ImagePaths, Result.CommandExecuted, Result.Message);
    lbHyprland:
      Result.Success := ApplyHyprlandMulti(ImagePaths, Transition, TransitionMs, Result.CommandExecuted, Result.Message);
    lbSway:
      begin
        Exe := FindExe('swaymsg');
        Outputs := TStringList.Create;
        try
          QuerySwayOutputs(Exe, Outputs);
          if Outputs.Count > 1 then
          begin
            Result.Success := True;
            for I := 0 to Outputs.Count - 1 do
            begin
              if HasControlChars(Outputs[I]) or HasControlChars(ImagePaths[I mod ImagePaths.Count]) then
              begin
                Result.Success := False;
                Continue;
              end;
              if not ExecCmd(Exe, ['--', 'output ' + QuoteSwayArg(Outputs[I]) + ' bg ' +
                QuoteSwayArg(ImagePaths[I mod ImagePaths.Count]) + ' fill'], OutStr) then
                Result.Success := False;
            end;
            Result.CommandExecuted := Format('swaymsg output <each> (%d outputs)', [Outputs.Count]);
            Result.Message := OutStr;
          end
          else
            Result := ApplySystemWallpaper(ImagePaths[0], Mode, Transition, TransitionMs, MultiMode);
        finally
          Outputs.Free;
        end;
      end;
    lbNiri, lbUmbriel, lbAwww:
      Result.Success := ApplyAwwwMulti(ImagePaths, Transition, TransitionMs, Result.CommandExecuted, Result.Message);
    lbSwww:
      begin
        Exe := FindExe('swww');
        if Exe <> '' then
          Result.Success := RunAwwwMulti(Exe, ImagePaths, Transition, TransitionMs,
            Result.CommandExecuted, Result.Message)
        else
          Result.Message := 'swww not found in PATH';
      end;
    lbFeh:
      begin
        Exe := FindExe('feh');
        SetLength(FehArgs, ImagePaths.Count + 1);
        FehArgs[0] := '--bg-fill';
        for I := 0 to ImagePaths.Count - 1 do
          FehArgs[I + 1] := ImagePaths[I];
        Result.CommandExecuted := Format('feh --bg-fill (%d files)', [ImagePaths.Count]);
        Result.Success := ExecCmd(Exe, FehArgs, OutStr);
        Result.Message := OutStr;
      end;
    lbNitrogen:
      Result.Success := ApplyNitrogenMulti(ImagePaths, Result.CommandExecuted, Result.Message);
  else
    Result := ApplySystemWallpaper(ImagePaths[0], Mode, Transition, TransitionMs, MultiMode);
  end;
  {$ENDIF}
end;

function IsFullscreenAppActive: Boolean;
{$IFDEF WINDOWS}
var
  FG: HWND;
  FgPid: DWORD;
  ClassBuf: array[0..255] of WideChar;
  ClsName: string;
  WinRect: TRect;
  I, MonW, MonH: Integer;
  Mon: TMonitor;
begin
  Result := False;
  FG := GetForegroundWindow;
  if (FG = 0) or (not IsWindowVisible(FG)) or IsIconic(FG) then Exit;
  if FG = GetDesktopWindow then Exit;

  FgPid := 0;
  GetWindowThreadProcessId(FG, @FgPid);
  if FgPid = GetCurrentProcessId then Exit;

  FillChar(ClassBuf, SizeOf(ClassBuf), 0);
  if GetClassNameW(FG, @ClassBuf[0], 255) > 0 then
  begin
    ClsName := string(UnicodeString(PWideChar(@ClassBuf[0])));
    if SameText(ClsName, 'Progman') or SameText(ClsName, 'WorkerW') or
       SameText(ClsName, 'Shell_TrayWnd') or SameText(ClsName, 'Shell_SecondaryTrayWnd') or
       SameText(ClsName, 'Windows.UI.Core.CoreWindow') then
      Exit;
  end;

  if not GetWindowRect(FG, WinRect) then Exit;

  if Assigned(Screen) and (Screen.MonitorCount > 0) then
  begin
    for I := 0 to Screen.MonitorCount - 1 do
    begin
      Mon := Screen.Monitors[I];
      if (WinRect.Left <= Mon.Left) and
         (WinRect.Top <= Mon.Top) and
         (WinRect.Right >= (Mon.Left + Mon.Width)) and
         (WinRect.Bottom >= (Mon.Top + Mon.Height)) then
        Exit(True);
    end;
  end
  else
  begin
    MonW := GetSystemMetrics(SM_CXSCREEN);
    MonH := GetSystemMetrics(SM_CYSCREEN);
    Result := (MonW > 0) and (MonH > 0) and
              (WinRect.Left <= 0) and
              (WinRect.Top <= 0) and
              (WinRect.Right >= MonW) and
              (WinRect.Bottom >= MonH);
  end;
end;
{$ENDIF}
{$IFDEF DARWIN}
begin
  Result := IsMacFullscreenActive;
end;
{$ENDIF}
{$IFDEF LINUX}
var
  Exe, OutStr, WinId: string;
  P, Q: Integer;
begin
  Result := False;

  if GetEnvironmentVariable('HYPRLAND_INSTANCE_SIGNATURE') <> '' then
  begin
    Exe := FindExe('hyprctl');
    if (Exe <> '') and ExecCmd(Exe, ['activewindow', '-j'], OutStr, True, 1200) then
    begin
      if (Pos('"fullscreen": 1', OutStr) > 0) or (Pos('"fullscreen": 2', OutStr) > 0) or
         (Pos('"fullscreen":1', OutStr) > 0) or (Pos('"fullscreen":2', OutStr) > 0) or
         (Pos('"fullscreen": true', OutStr) > 0) or (Pos('"fullscreen":true', OutStr) > 0) then
        Exit(True);
    end;
    Exit(False);
  end;

  if GetEnvironmentVariable('SWAYSOCK') <> '' then
  begin
    Exe := FindExe('swaymsg');
    if (Exe <> '') and ExecCmd(Exe, ['-t', 'get_tree'], OutStr, True, 1200) then
    begin
      if (Pos('"fullscreen_mode": 1', OutStr) > 0) or (Pos('"fullscreen_mode":1', OutStr) > 0) then
        Exit(True);
    end;
    Exit(False);
  end;

  if (GetEnvironmentVariable('DISPLAY') <> '') and (GetEnvironmentVariable('WAYLAND_DISPLAY') = '') then
  begin
    Exe := FindExe('xprop');
    if (Exe <> '') and ExecCmd(Exe, ['-root', '_NET_ACTIVE_WINDOW'], OutStr, True, 1200) then
    begin
      P := Pos('0x', OutStr);
      if P > 0 then
      begin
        WinId := Trim(Copy(OutStr, P, 32));
        Q := Pos(',', WinId);
        if Q > 0 then WinId := Trim(Copy(WinId, 1, Q - 1));
        if (WinId <> '') and (WinId <> '0x0') and
           ExecCmd(Exe, ['-id', WinId, '_NET_WM_STATE'], OutStr, True, 1200) then
        begin
          if Pos('_NET_WM_STATE_FULLSCREEN', OutStr) > 0 then
            Exit(True);
        end;
      end;
    end;
  end;
end;
{$ENDIF}

function IsRunningOnBattery: Boolean;
{$IFDEF WINDOWS}
var
  PS: TSystemPowerStatus;
begin
  Result := False;
  FillChar(PS, SizeOf(PS), 0);
  if GetSystemPowerStatus(PS) then
    Result := (PS.ACLineStatus = 0);
end;
{$ENDIF}
{$IFDEF DARWIN}
var
  PmExe, OutStr, LowOut: string;
begin
  Result := False;
  PmExe := FindExe('pmset');
  if PmExe = '' then PmExe := '/usr/bin/pmset';
  if FileExists(PmExe) and ExecCmd(PmExe, ['-g', 'batt'], OutStr, True, 1500) then
  begin
    LowOut := LowerCase(OutStr);
    Result := (Pos('battery power', LowOut) > 0) or (Pos('discharging', LowOut) > 0);
  end;
end;
{$ENDIF}
{$IFDEF LINUX}
var
  SR: TSearchRec;
  StatusFile, Line: string;
  SL: TStringList;
begin
  Result := False;
  if FindFirst('/sys/class/power_supply/BAT*', faDirectory, SR) = 0 then
  begin
    try
      repeat
        if (SR.Name = '.') or (SR.Name = '..') then Continue;
        StatusFile := '/sys/class/power_supply/' + SR.Name + '/status';
        if FileExists(StatusFile) then
        begin
          SL := TStringList.Create;
          try
            try
              SL.LoadFromFile(StatusFile);
              if SL.Count > 0 then
              begin
                Line := LowerCase(Trim(SL[0]));
                if Line = 'discharging' then
                  Exit(True);
              end;
            except
            end;
          finally
            SL.Free;
          end;
        end;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  end;
end;
{$ENDIF}

{$IFDEF LINUX}
function GetXdgAutostartFilePath: string;
var
  CfgHome: string;
begin
  CfgHome := GetEnvironmentVariable('XDG_CONFIG_HOME');
  if CfgHome = '' then
    CfgHome := IncludeTrailingPathDelimiter(GetUserDir) + '.config';
  Result := IncludeTrailingPathDelimiter(CfgHome) + 'autostart' + PathDelim + 'wallcycle.desktop';
end;
{$ENDIF}

{$IFDEF DARWIN}
function GetMacLaunchAgentPath: string;
begin
  Result := IncludeTrailingPathDelimiter(GetUserDir) +
    'Library' + PathDelim + 'LaunchAgents' + PathDelim + 'com.nightranger73.wallcycle.plist';
end;

function EscapeXmlValue(const S: string): string;
begin
  Result := StringReplace(S, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
end;
{$ENDIF}

function IsAutoStartEnabled: Boolean;
{$IFDEF WINDOWS}
var
  Reg: TRegistry;
begin
  Result := False;
  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKeyReadOnly('Software\Microsoft\Windows\CurrentVersion\Run') then
    begin
      Result := Reg.ValueExists('WallCycle') and (Trim(Reg.ReadString('WallCycle')) <> '');
      Reg.CloseKey;
    end;
  finally
    Reg.Free;
  end;
end;
{$ENDIF}
{$IFDEF DARWIN}
begin
  Result := FileExists(GetMacLaunchAgentPath);
end;
{$ENDIF}
{$IFDEF LINUX}
begin
  Result := FileExists(GetXdgAutostartFilePath);
end;
{$ENDIF}

function SetAutoStartEnabled(Enabled: Boolean; out Msg: string): Boolean;
{$IFDEF WINDOWS}
var
  Reg: TRegistry;
  ExeCmdLine: string;
begin
  Result := False;
  Msg := '';
  Reg := TRegistry.Create(KEY_WRITE);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKey('Software\Microsoft\Windows\CurrentVersion\Run', True) then
    begin
      if Enabled then
      begin
        ExeCmdLine := '"' + ParamStr(0) + '"';
        Reg.WriteString('WallCycle', ExeCmdLine);
        Msg := 'Autostart added to Windows Registry (HKCU\...\Run\WallCycle)';
      end
      else
      begin
        if Reg.ValueExists('WallCycle') then
          Reg.DeleteValue('WallCycle');
        Msg := 'Autostart removed from Windows Registry';
      end;
      Reg.CloseKey;
      Result := True;
    end
    else
      Msg := 'Unable to open Registry key HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  except
    on E: Exception do
    begin
      Result := False;
      Msg := 'Windows Registry error: ' + E.Message;
    end;
  end;
  Reg.Free;
end;
{$ENDIF}
{$IFDEF DARWIN}
var
  PlistPath, AgentsDir: string;
  SL: TStringList;
begin
  Result := False;
  Msg := '';
  PlistPath := GetMacLaunchAgentPath;
  AgentsDir := ExtractFileDir(PlistPath);

  if Enabled then
  begin
    try
      ForceDirectories(AgentsDir);
      SL := TStringList.Create;
      try
        SL.Add('<?xml version="1.0" encoding="UTF-8"?>');
        SL.Add('<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">');
        SL.Add('<plist version="1.0">');
        SL.Add('<dict>');
        SL.Add('  <key>Label</key>');
        SL.Add('  <string>com.nightranger73.wallcycle</string>');
        SL.Add('  <key>ProgramArguments</key>');
        SL.Add('  <array>');
        SL.Add('    <string>' + EscapeXmlValue(ParamStr(0)) + '</string>');
        SL.Add('    <string>--minimized</string>');
        SL.Add('  </array>');
        SL.Add('  <key>RunAtLoad</key>');
        SL.Add('  <true/>');
        SL.Add('</dict>');
        SL.Add('</plist>');
        SL.SaveToFile(PlistPath);
      finally
        SL.Free;
      end;
      Msg := 'Autostart enabled: ' + PlistPath;
      Result := True;
    except
      on E: Exception do
      begin
        Result := False;
        Msg := 'Error writing macOS LaunchAgent: ' + E.Message;
      end;
    end;
  end
  else
  begin
    if FileExists(PlistPath) then
    begin
      if DeleteFile(PlistPath) then
      begin
        Msg := 'Autostart removed: ' + PlistPath;
        Result := True;
      end
      else
      begin
        Msg := 'Unable to delete ' + PlistPath;
        Result := False;
      end;
    end
    else
    begin
      Msg := 'Autostart already disabled';
      Result := True;
    end;
  end;
end;
{$ENDIF}
{$IFDEF LINUX}
var
  DesktopPath, AutostartDir, ExecTarget: string;
  SL: TStringList;
begin
  Result := False;
  Msg := '';
  DesktopPath := GetXdgAutostartFilePath;
  AutostartDir := ExtractFileDir(DesktopPath);

  if Enabled then
  begin
    try
      ForceDirectories(AutostartDir);
      ExecTarget := Trim(GetEnvironmentVariable('APPIMAGE'));
      if (ExecTarget = '') or (not FileExists(ExecTarget)) then
        ExecTarget := ParamStr(0);
      SL := TStringList.Create;
      try
        SL.Add('[Desktop Entry]');
        SL.Add('Type=Application');
        SL.Add('Version=1.0');
        SL.Add('Name=WallCycle');
        SL.Add('Comment=Desktop wallpaper slideshow with real-time clock overlay');
        SL.Add('Exec=' + FormatXdgDesktopExecArg(ExecTarget));
        SL.Add('Icon=wallcycle');
        SL.Add('Terminal=false');
        SL.Add('Categories=Utility;DesktopSettings;');
        SL.Add('X-GNOME-Autostart-enabled=true');
        SL.SaveToFile(DesktopPath);
      finally
        SL.Free;
      end;
      Msg := 'Autostart enabled: ' + DesktopPath;
      Result := True;
    except
      on E: Exception do
      begin
        Result := False;
        Msg := 'Error writing XDG autostart: ' + E.Message;
      end;
    end;
  end
  else
  begin
    if FileExists(DesktopPath) then
    begin
      if DeleteFile(DesktopPath) then
      begin
        Msg := 'Autostart removed: ' + DesktopPath;
        Result := True;
      end
      else
      begin
        Msg := 'Unable to delete ' + DesktopPath;
        Result := False;
      end;
    end
    else
    begin
      Msg := 'Autostart already disabled';
      Result := True;
    end;
  end;
end;
{$ENDIF}

end.
