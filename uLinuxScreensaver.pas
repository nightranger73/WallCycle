unit uLinuxScreensaver;

{$mode objfpc}{$H+}

interface

{$IFDEF LINUX}
uses
  Classes, SysUtils;

function TryRunLinuxScreensaver: Boolean;
procedure ShowLinuxScreensaverConfigDialog(AOwner: TComponent = nil);
function DetectLinuxScreensaverBackend(out BackendId, Summary: string): Boolean;
function IsLinuxScreensaverIdleAutostartEnabled: Boolean;
function SetLinuxScreensaverIdleAutostart(AEnabled: Boolean; AIdleMinutes: Integer;
  out Msg: string): Boolean;
function InstallNativeLinuxScreensaverEntries(out Msg: string): Boolean;
procedure LaunchLinuxScreensaverPreviewNow;
{$ENDIF}

implementation

{$IFDEF LINUX}
uses
  ctypes, Math, Types, StrUtils, Process, BaseUnix, Unix, DynLibs,
  Forms, Controls, Graphics, ExtCtrls, StdCtrls, Spin, Dialogs, LCLType, FileUtil,
  GL, GLExt,
  uConfig, uLuminanceFilter, uPlaylistScanner, uImageOverlay, uShaderEngine,
  uLiveWallpaper, uWallpaperBackend, uEmbeddedIcon;

const
  LINUX_SCR_IDLE_AUTOSTART_NAME = 'wallcycle-screensaver-idle.desktop';
  LINUX_SCR_GRACE_MS = 500;
  LINUX_SCR_MOUSE_THRESHOLD = 10;

var
  GLinuxScrStopFlag: Boolean = False;
  GLinuxX11HadError: Boolean = False;

procedure HandleLinuxScrSignal(Sig: LongInt); cdecl;
begin
  if (Sig = SIGTERM) or (Sig = SIGINT) or (Sig = SIGHUP) then
    GLinuxScrStopFlag := True;
end;

function GetWallCycleExecPathForAutostart: string;
var
  AppImg: string;
begin
  AppImg := Trim(GetEnvironmentVariable('APPIMAGE'));
  if (AppImg <> '') and FileExists(AppImg) then
    Result := AppImg
  else
    Result := ParamStr(0);
end;

function FindExeInPath(const ExeName: string): string;
begin
  Result := FindDefaultExecutablePath(ExeName);
end;

function RunScrCmd(const Exe: string; const Params: array of string;
  out OutputStr: string; TimeoutMs: Integer = 1500): Boolean;
var
  P: TProcess;
  I, BytesRead: Integer;
  MS: TMemoryStream;
  Buf: array[0..2047] of Byte;
  StartTick: QWord;
  ResolvedExe: string;
begin
  Result := False;
  OutputStr := '';
  if Trim(Exe) = '' then Exit;
  if Pos('/', Exe) > 0 then
    ResolvedExe := Exe
  else
    ResolvedExe := FindExeInPath(Exe);
  if (ResolvedExe = '') or (not FileExists(ResolvedExe)) then Exit;

  P := TProcess.Create(nil);
  MS := TMemoryStream.Create;
  try
    P.Executable := ResolvedExe;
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
        OutputStr := Trim(OutputStr);
      end;
      Result := (P.ExitStatus = 0);
    except
      Result := False;
    end;
  finally
    MS.Free;
    P.Free;
  end;
end;

function SpawnDetachedWallCycle(const Args: array of string): Boolean;
var
  P: TProcess;
  I: Integer;
begin
  Result := False;
  P := TProcess.Create(nil);
  try
    P.Executable := GetWallCycleExecPathForAutostart;
    for I := Low(Args) to High(Args) do
      P.Parameters.Add(Args[I]);
    P.Options := [poNoConsole];
    try
      P.Execute;
      Result := True;
    except
      Result := False;
    end;
  finally
    P.Free;
  end;
end;

function ExtractFirstUint64FromText(const S: string; out Val: Int64): Boolean;
var
  I, StartPos: Integer;
  NumStr: string;
begin
  Result := False;
  Val := 0;
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] >= '0') and (S[I] <= '9') then
    begin
      StartPos := I;
      while (I <= Length(S)) and (S[I] >= '0') and (S[I] <= '9') do
        Inc(I);
      // Skip digits embedded in GVariant type identifiers such as "uint64" / "uint32"
      if (StartPos > 1) and (S[StartPos - 1] in ['a'..'z', 'A'..'Z', '_']) then
        Continue;
      NumStr := Copy(S, StartPos, I - StartPos);
      Result := TryStrToInt64(NumStr, Val);
      Exit;
    end;
    Inc(I);
  end;
end;

function IsDesktopKdePlasma: Boolean;
var
  DE: string;
begin
  DE := UpperCase(GetEnvironmentVariable('XDG_CURRENT_DESKTOP') + ' ' +
                  GetEnvironmentVariable('DESKTOP_SESSION'));
  Result := (Pos('KDE', DE) > 0) or (Pos('PLASMA', DE) > 0);
end;

function IsDesktopGnome: Boolean;
var
  DE: string;
begin
  DE := UpperCase(GetEnvironmentVariable('XDG_CURRENT_DESKTOP') + ' ' +
                  GetEnvironmentVariable('DESKTOP_SESSION'));
  Result := (Pos('GNOME', DE) > 0) or (Pos('UBUNTU', DE) > 0) or (Pos('POP', DE) > 0);
end;

function IsProcessNameRunning(const ProcName: string): Boolean;
var
  OutStr: string;
begin
  Result := RunScrCmd('pgrep', ['-x', ProcName], OutStr, 800) and (Trim(OutStr) <> '');
end;

function DetectLinuxScreensaverBackend(out BackendId, Summary: string): Boolean;
var
  DE: string;
begin
  DE := UpperCase(GetEnvironmentVariable('XDG_CURRENT_DESKTOP') + ' ' +
                  GetEnvironmentVariable('DESKTOP_SESSION'));

  // 1. Check active or installed native third-party Linux screensaver hosts
  if IsProcessNameRunning('xscreensaver') or (FindExeInPath('xscreensaver') <> '') then
  begin
    BackendId := 'xscreensaver';
    Summary := 'Native backend detected: XScreensaver (supports embedded GLSL & fullscreen)';
    Exit(True);
  end;
  if IsProcessNameRunning('xfce4-screensaver') or (FindExeInPath('xfce4-screensaver') <> '') then
  begin
    BackendId := 'xfce4-screensaver';
    Summary := 'Native backend detected: XFCE4 Screensaver (XDG screensaver entry supported)';
    Exit(True);
  end;
  if IsProcessNameRunning('mate-screensaver') or (FindExeInPath('mate-screensaver') <> '') then
  begin
    BackendId := 'mate-screensaver';
    Summary := 'Native backend detected: MATE Screensaver (XDG screensaver entry supported)';
    Exit(True);
  end;
  if IsProcessNameRunning('cinnamon-screensaver') or (FindExeInPath('cinnamon-screensaver') <> '') then
  begin
    BackendId := 'cinnamon-screensaver';
    Summary := 'Native backend detected: Cinnamon Screensaver (XDG screensaver entry supported)';
    Exit(True);
  end;

  // 2. Wayland wlroots idle daemons
  if (FindExeInPath('hypridle') <> '') or (Pos('HYPRLAND', DE) > 0) then
  begin
    BackendId := 'hypridle';
    Summary := 'Hyprland / hypridle detected (run "wallcycle --screensaver" or Idle Watcher)';
    Exit(True);
  end;
  if (FindExeInPath('swayidle') <> '') or (Pos('SWAY', DE) > 0) or (Pos('NIRI', DE) > 0) then
  begin
    BackendId := 'swayidle';
    Summary := 'Wayland swayidle detected (supports swayidle timeout or built-in Idle Watcher)';
    Exit(True);
  end;

  // 3. GNOME / KDE Plasma / other DEs without third-party screensaver hosts
  if IsDesktopGnome then
  begin
    BackendId := 'gnome-idle';
    Summary := 'GNOME detected: uses Idle Overlay Mode (reads Mutter IdleMonitor, never blocks system lock screen)';
    Exit(False);
  end;
  if IsDesktopKdePlasma then
  begin
    BackendId := 'kde-idle';
    Summary := 'KDE Plasma detected: uses Idle Overlay Mode (reads FreeDesktop idle time, never blocks KScreenLocker)';
    Exit(False);
  end;

  BackendId := 'generic-idle';
  Summary := 'Generic Linux desktop: uses Idle Overlay Mode (respects OS lock screen)';
  Result := False;
end;

function IsSystemScreenLocked: Boolean;
var
  OutStr, LowOut, SessId: string;
begin
  Result := False;

  // 1. FreeDesktop ScreenSaver (KDE Plasma, XFCE, MATE, Cinnamon, modern GNOME)
  if RunScrCmd('gdbus', ['call', '--session',
       '--dest', 'org.freedesktop.ScreenSaver',
       '--object-path', '/org/freedesktop/ScreenSaver',
       '--method', 'org.freedesktop.ScreenSaver.GetActive'], OutStr, 700) then
  begin
    LowOut := LowerCase(OutStr);
    if Pos('true', LowOut) > 0 then
      Exit(True);
  end;

  // 2. GNOME ScreenSaver D-Bus interface
  if IsDesktopGnome then
  begin
    if RunScrCmd('gdbus', ['call', '--session',
         '--dest', 'org.gnome.ScreenSaver',
         '--object-path', '/org/gnome/ScreenSaver',
         '--method', 'org.gnome.ScreenSaver.GetActive'], OutStr, 700) then
    begin
      LowOut := LowerCase(OutStr);
      if Pos('true', LowOut) > 0 then
        Exit(True);
    end;
  end;

  // 3. systemd-logind LockedHint check
  SessId := Trim(GetEnvironmentVariable('XDG_SESSION_ID'));
  if SessId <> '' then
  begin
    if RunScrCmd('loginctl', ['show-session', SessId, '-p', 'LockedHint', '--value'], OutStr, 600) then
    begin
      if LowerCase(Trim(OutStr)) = 'yes' then
        Exit(True);
    end;
  end;
end;

{ Optional dynamic X11 MIT-SCREEN-SAVER idle time query (zero link dependency) }
type
  TXScreenSaverInfoRec = record
    window: culong;
    state: cint;
    kind: cint;
    til_or_since: culong;
    idle: culong;
    eventMask: culong;
  end;
  PXScreenSaverInfoRec = ^TXScreenSaverInfoRec;

  TXOpenDisplayFn = function(display_name: PChar): Pointer; cdecl;
  TXCloseDisplayFn = function(display: Pointer): cint; cdecl;
  TXDefaultRootWindowFn = function(display: Pointer): culong; cdecl;
  TXFreeFn = function(data: Pointer): cint; cdecl;
  TXScreenSaverAllocInfoFn = function: PXScreenSaverInfoRec; cdecl;
  TXScreenSaverQueryInfoFn = function(display: Pointer; drawable: culong;
    info: PXScreenSaverInfoRec): cint; cdecl;

function TryGetX11IdleTimeMs(out IdleMs: Int64): Boolean;
var
  HLibX11, HLibXss: TLibHandle;
  fnOpenDisplay: TXOpenDisplayFn;
  fnCloseDisplay: TXCloseDisplayFn;
  fnDefaultRoot: TXDefaultRootWindowFn;
  fnXFree: TXFreeFn;
  fnAllocInfo: TXScreenSaverAllocInfoFn;
  fnQueryInfo: TXScreenSaverQueryInfoFn;
  Dpy: Pointer;
  Info: PXScreenSaverInfoRec;
  RootWin: culong;
begin
  Result := False;
  IdleMs := 0;
  if GetEnvironmentVariable('DISPLAY') = '' then Exit;

  HLibX11 := LoadLibrary('libX11.so.6');
  if HLibX11 = NilHandle then Exit;
  HLibXss := LoadLibrary('libXss.so.1');
  if HLibXss = NilHandle then
  begin
    UnloadLibrary(HLibX11);
    Exit;
  end;

  try
    Pointer(fnOpenDisplay) := GetProcedureAddress(HLibX11, 'XOpenDisplay');
    Pointer(fnCloseDisplay) := GetProcedureAddress(HLibX11, 'XCloseDisplay');
    Pointer(fnDefaultRoot) := GetProcedureAddress(HLibX11, 'XDefaultRootWindow');
    Pointer(fnXFree) := GetProcedureAddress(HLibX11, 'XFree');
    Pointer(fnAllocInfo) := GetProcedureAddress(HLibXss, 'XScreenSaverAllocInfo');
    Pointer(fnQueryInfo) := GetProcedureAddress(HLibXss, 'XScreenSaverQueryInfo');

    if Assigned(fnOpenDisplay) and Assigned(fnCloseDisplay) and
       Assigned(fnDefaultRoot) and Assigned(fnXFree) and
       Assigned(fnAllocInfo) and Assigned(fnQueryInfo) then
    begin
      Dpy := fnOpenDisplay(nil);
      if Dpy <> nil then
      begin
        try
          Info := fnAllocInfo();
          if Info <> nil then
          begin
            try
              RootWin := fnDefaultRoot(Dpy);
              if fnQueryInfo(Dpy, RootWin, Info) <> 0 then
              begin
                IdleMs := Int64(Info^.idle);
                Result := True;
              end;
            finally
              fnXFree(Info);
            end;
          end;
        finally
          fnCloseDisplay(Dpy);
        end;
      end;
    end;
  finally
    UnloadLibrary(HLibXss);
    UnloadLibrary(HLibX11);
  end;
end;

function GetSystemIdleTimeMs(out IdleMs: Int64): Boolean;
var
  OutStr: string;
  Val: Int64;
  IsWayland: Boolean;
begin
  Result := False;
  IdleMs := 0;
  IsWayland := Trim(GetEnvironmentVariable('WAYLAND_DISPLAY')) <> '';

  // 1. GNOME / Mutter IdleMonitor (works natively on GNOME Wayland & X11; returns milliseconds)
  if IsDesktopGnome or IsWayland then
  begin
    if RunScrCmd('gdbus', ['call', '--session',
         '--dest', 'org.gnome.Mutter.IdleMonitor',
         '--object-path', '/org/gnome/Mutter/IdleMonitor/Core',
         '--method', 'org.gnome.Mutter.IdleMonitor.GetIdletime'], OutStr, 700) then
    begin
      if ExtractFirstUint64FromText(OutStr, Val) then
      begin
        IdleMs := Val;
        Exit(True);
      end;
    end;
  end;

  // 2. X11 native MIT-SCREEN-SAVER extension (pure X11 sessions — zero process spawn)
  if (not IsWayland) and TryGetX11IdleTimeMs(IdleMs) then
    Exit(True);

  // 3. KDE Plasma / FreeDesktop ScreenSaver D-Bus interface
  if RunScrCmd('gdbus', ['call', '--session',
       '--dest', 'org.freedesktop.ScreenSaver',
       '--object-path', '/org/freedesktop/ScreenSaver',
       '--method', 'org.freedesktop.ScreenSaver.GetSessionIdleTime'], OutStr, 700) then
  begin
    if ExtractFirstUint64FromText(OutStr, Val) then
    begin
      // KDE Plasma returns milliseconds; older FreeDesktop/MATE/XFCE daemons return seconds.
      if IsDesktopKdePlasma then
        IdleMs := Val
      else
        IdleMs := Val * 1000;
      Exit(True);
    end;
  end;

  // 4. qdbus6 / qdbus fallback (KDE Plasma systems without gdbus)
  if RunScrCmd('qdbus6', ['org.freedesktop.ScreenSaver', '/org/freedesktop/ScreenSaver',
       'org.freedesktop.ScreenSaver.GetSessionIdleTime'], OutStr, 700) or
     RunScrCmd('qdbus', ['org.freedesktop.ScreenSaver', '/org/freedesktop/ScreenSaver',
       'org.freedesktop.ScreenSaver.GetSessionIdleTime'], OutStr, 700) then
  begin
    if ExtractFirstUint64FromText(OutStr, Val) then
    begin
      if IsDesktopKdePlasma then
        IdleMs := Val
      else
        IdleMs := Val * 1000;
      Exit(True);
    end;
  end;

  // 5. X11 / XWayland fallback: libXss or xprintidle
  if TryGetX11IdleTimeMs(IdleMs) then
    Exit(True);
  if RunScrCmd('xprintidle', [], OutStr, 700) and ExtractFirstUint64FromText(OutStr, Val) then
  begin
    IdleMs := Val;
    Exit(True);
  end;
end;

{ ============================================================================ }
{ Shared Screensaver Playlist / Slide Helpers                                  }
{ ============================================================================ }

function CreateLinuxScrFallbackBitmap(W, H: Integer; const Msg: string;
  Config: TWallCycleConfig): TBitmap;
var
  Y, R, G, B, BoxW, BoxH, CX, CY: Integer;
  T: Double;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf24bit;
  Result.SetSize(Max(160, W), Max(120, H));
  with Result.Canvas do
  begin
    for Y := 0 to Result.Height - 1 do
    begin
      T := Y / Max(1, Result.Height - 1);
      R := Round(12 + 18 * T);
      G := Round(16 + 24 * T);
      B := Round(26 + 38 * T);
      Pen.Color := RGBToColor(Byte(R), Byte(G), Byte(B));
      MoveTo(0, Y);
      LineTo(Result.Width, Y);
    end;

    Font.Name := 'Sans';
    Font.Size := Max(10, Min(22, Result.Height div 36));
    Font.Style := [fsBold];
    Font.Color := RGBToColor(225, 232, 245);
    Brush.Style := bsClear;
    BoxW := TextWidth(Msg);
    BoxH := TextHeight(Msg);
    CX := (Result.Width - BoxW) div 2;
    CY := (Result.Height - BoxH) div 2;
    if CX < 12 then CX := 12;
    if CY < 12 then CY := 12;
    TextOut(CX, CY, Msg);
  end;
  if (Config <> nil) and Config.OverlayEnabled and (W >= 240) and (H >= 160) then
  begin
    Result.Canvas.Font.Name := 'Sans';
    Result.Canvas.Font.Size := Max(14, Min(32, Result.Height div 24));
    Result.Canvas.Font.Style := [fsBold];
    DrawOutlinedText(Result.Canvas, Max(16, Result.Width - 200), 20,
      FormatDateTime('hh:nn', Now), 2, clWhite, clBlack);
  end;
end;

function PickNextScrImage(Playlist: TStrings; var CurIdx: Integer;
  Config: TWallCycleConfig; LumCache: TLuminanceCache): string;
var
  I, CandIdx: Integer;
  CandPath: string;
  Stats: TLuminanceStats;
begin
  Result := '';
  if (Playlist = nil) or (Playlist.Count = 0) then Exit;
  for I := 0 to Playlist.Count - 1 do
  begin
    if (Config <> nil) and Config.ShuffleOrder and (Playlist.Count > 1) then
    begin
      CandIdx := Random(Playlist.Count);
      if CandIdx = CurIdx then
        CandIdx := (CandIdx + 1) mod Playlist.Count;
    end
    else
      CandIdx := (CurIdx + 1) mod Playlist.Count;
    CurIdx := CandIdx;
    CandPath := Playlist[CurIdx];
    if not FileExists(CandPath) then Continue;
    if (Config <> nil) and Config.IsBlacklisted(CandPath) then Continue;
    if (Config <> nil) and Config.DarkFilterEnabled then
    begin
      if not IsImageDarkEnough(CandPath, Config.MaxLuminance,
        Config.IconZoneMaxLuminance, Config.CheckIconZone, Stats, LumCache) then
        Continue;
    end;
    Exit(CandPath);
  end;
end;

{ ============================================================================ }
{ Mode 1: Native X11 Embedded Host (XScreensaver / XFCE / MATE / Cinnamon)     }
{ Supports OpenGL 3.3 Core GLX shaders + XPutImage software fallback           }
{ ============================================================================ }

type
  PXVisualInfo = ^TXVisualInfo;
  TXVisualInfo = record
    visual: Pointer;
    visualid: culong;
    screen: cint;
    depth: cint;
    c_class: cint;
    red_mask: culong;
    green_mask: culong;
    blue_mask: culong;
    colormap_size: cint;
    bits_per_rgb: cint;
  end;

  TXWindowAttributes = record
    x, y: cint;
    width, height: cint;
    border_width: cint;
    depth: cint;
    visual: Pointer;
    root: culong;
    c_class: cint;
    bit_gravity: cint;
    win_gravity: cint;
    backing_store: cint;
    backing_planes: culong;
    backing_pixel: culong;
    save_under: cint;
    colormap: culong;
    map_installed: cint;
    map_state: cint;
    all_event_masks: clong;
    your_event_mask: clong;
    do_not_propagate_mask: clong;
    override_redirect: cint;
    screen: Pointer;
  end;

  TXErrorHandlerFn = function(display: Pointer; error_event: Pointer): cint; cdecl;
  TXSetErrorHandlerFn = function(handler: TXErrorHandlerFn): TXErrorHandlerFn; cdecl;
  TXGetWindowAttributesFn = function(display: Pointer; w: culong;
    attr: Pointer): cint; cdecl;
  TXDefaultScreenFn = function(display: Pointer): cint; cdecl;
  TXDefaultGCFn = function(display: Pointer; screen_number: cint): Pointer; cdecl;
  TXCreateImageFn = function(display: Pointer; visual: Pointer; depth: cuint;
    format: cint; offset: cint; data: PChar; width, height: cuint;
    bitmap_pad, bytes_per_line: cint): Pointer; cdecl;
  TXPutImageFn = function(display: Pointer; drawable: culong; gc: Pointer;
    image: Pointer; src_x, src_y, dest_x, dest_y: cint; width, height: cuint): cint; cdecl;
  TXFlushFn = function(display: Pointer): cint; cdecl;
  TXSyncFn = function(display: Pointer; discard: cint): cint; cdecl;

  TglXGetProcAddressFn = function(procName: PChar): Pointer; cdecl;
  TglXChooseFBConfigFn = function(dpy: Pointer; screen: cint;
    attribList: PInteger; nitems: PInteger): PPointer; cdecl;
  TglXCreateContextAttribsARBFn = function(dpy: Pointer; config: Pointer;
    share_context: Pointer; direct: cint; attrib_list: PInteger): Pointer; cdecl;
  TglXChooseVisualFn = function(dpy: Pointer; screen: cint;
    attribList: PInteger): PXVisualInfo; cdecl;
  TglXCreateContextFn = function(dpy: Pointer; vis: PXVisualInfo;
    shareList: Pointer; direct: cint): Pointer; cdecl;
  TglXMakeCurrentFn = function(dpy: Pointer; drawable: culong; ctx: Pointer): cint; cdecl;
  TglXSwapBuffersFn = procedure(dpy: Pointer; drawable: culong); cdecl;
  TglXDestroyContextFn = procedure(dpy: Pointer; ctx: Pointer); cdecl;

function LinuxScrX11ErrorHandler(display: Pointer; error_event: Pointer): cint; cdecl;
begin
  GLinuxX11HadError := True;
  Result := 0;
end;

procedure ResolveLinuxGLX33Procs(fnGetProc: TglXGetProcAddressFn);
begin
  Load_GL_version_3_3();
  if not Assigned(fnGetProc) then Exit;
  if Pointer(glCreateShader) = nil then Pointer(glCreateShader) := fnGetProc('glCreateShader');
  if Pointer(glShaderSource) = nil then Pointer(glShaderSource) := fnGetProc('glShaderSource');
  if Pointer(glCompileShader) = nil then Pointer(glCompileShader) := fnGetProc('glCompileShader');
  if Pointer(glGetShaderiv) = nil then Pointer(glGetShaderiv) := fnGetProc('glGetShaderiv');
  if Pointer(glGetShaderInfoLog) = nil then Pointer(glGetShaderInfoLog) := fnGetProc('glGetShaderInfoLog');
  if Pointer(glDeleteShader) = nil then Pointer(glDeleteShader) := fnGetProc('glDeleteShader');
  if Pointer(glCreateProgram) = nil then Pointer(glCreateProgram) := fnGetProc('glCreateProgram');
  if Pointer(glAttachShader) = nil then Pointer(glAttachShader) := fnGetProc('glAttachShader');
  if Pointer(glLinkProgram) = nil then Pointer(glLinkProgram) := fnGetProc('glLinkProgram');
  if Pointer(glGetProgramiv) = nil then Pointer(glGetProgramiv) := fnGetProc('glGetProgramiv');
  if Pointer(glGetProgramInfoLog) = nil then Pointer(glGetProgramInfoLog) := fnGetProc('glGetProgramInfoLog');
  if Pointer(glDeleteProgram) = nil then Pointer(glDeleteProgram) := fnGetProc('glDeleteProgram');
  if Pointer(glUseProgram) = nil then Pointer(glUseProgram) := fnGetProc('glUseProgram');
  if Pointer(glGetUniformLocation) = nil then Pointer(glGetUniformLocation) := fnGetProc('glGetUniformLocation');
  if Pointer(glUniform1i) = nil then Pointer(glUniform1i) := fnGetProc('glUniform1i');
  if Pointer(glUniform1f) = nil then Pointer(glUniform1f) := fnGetProc('glUniform1f');
  if Pointer(glUniform2f) = nil then Pointer(glUniform2f) := fnGetProc('glUniform2f');
  if Pointer(glActiveTexture) = nil then Pointer(glActiveTexture) := fnGetProc('glActiveTexture');
  if Pointer(glGenVertexArrays) = nil then Pointer(glGenVertexArrays) := fnGetProc('glGenVertexArrays');
  if Pointer(glBindVertexArray) = nil then Pointer(glBindVertexArray) := fnGetProc('glBindVertexArray');
  if Pointer(glDeleteVertexArrays) = nil then Pointer(glDeleteVertexArrays) := fnGetProc('glDeleteVertexArrays');
  if Pointer(glGenBuffers) = nil then Pointer(glGenBuffers) := fnGetProc('glGenBuffers');
  if Pointer(glBindBuffer) = nil then Pointer(glBindBuffer) := fnGetProc('glBindBuffer');
  if Pointer(glBufferData) = nil then Pointer(glBufferData) := fnGetProc('glBufferData');
  if Pointer(glDeleteBuffers) = nil then Pointer(glDeleteBuffers) := fnGetProc('glDeleteBuffers');
  if Pointer(glEnableVertexAttribArray) = nil then Pointer(glEnableVertexAttribArray) := fnGetProc('glEnableVertexAttribArray');
  if Pointer(glVertexAttribPointer) = nil then Pointer(glVertexAttribPointer) := fnGetProc('glVertexAttribPointer');
end;

procedure BlitBitmapToX11Window(Dpy: Pointer; Win: culong; GC: Pointer;
  Visual: Pointer; Depth: cint; Bmp: TBitmap;
  fnCreateImage: TXCreateImageFn; fnPutImage: TXPutImageFn;
  fnFlush: TXFlushFn; fnXFree: TXFreeFn);
const
  ZPixmap = 2;
var
  Tex: TShaderTextureData;
  Buf: TBytes;
  W, H, X, Y, SrcIdx, DstIdx: Integer;
  XImg: Pointer;
begin
  if (Bmp = nil) or (not Assigned(fnCreateImage)) or (not Assigned(fnPutImage)) then Exit;
  Tex := BitmapToShaderTexture(Bmp);
  W := Tex.Width;
  H := Tex.Height;
  if (W <= 0) or (H <= 0) or (Length(Tex.RGB) < W * H * 3) then Exit;

  // Convert RGB24 -> 32-bit BGRX (little-endian X11 ZPixmap)
  SetLength(Buf, W * H * 4);
  for Y := 0 to H - 1 do
  begin
    for X := 0 to W - 1 do
    begin
      SrcIdx := (Y * W + X) * 3;
      DstIdx := (Y * W + X) * 4;
      Buf[DstIdx + 0] := Tex.RGB[SrcIdx + 2]; // B
      Buf[DstIdx + 1] := Tex.RGB[SrcIdx + 1]; // G
      Buf[DstIdx + 2] := Tex.RGB[SrcIdx + 0]; // R
      Buf[DstIdx + 3] := 255;
    end;
  end;

  XImg := fnCreateImage(Dpy, Visual, cuint(Depth), ZPixmap, 0, PChar(@Buf[0]),
    cuint(W), cuint(H), 32, W * 4);
  if XImg <> nil then
  begin
    fnPutImage(Dpy, Win, GC, XImg, 0, 0, 0, 0, cuint(W), cuint(H));
    if Assigned(fnFlush) then fnFlush(Dpy);
    // Detach data pointer before freeing XImage struct (Pascal owns Buf)
    // XImage.data is at offset 16 on 64-bit / 12 on 32-bit; simply call XFree
    // on XImage header (XFree frees only the XImage struct, NOT data buffer).
    if Assigned(fnXFree) then
      fnXFree(XImg);
  end;
end;

procedure RunX11EmbeddedScreensaver(HostXid: QWord);
const
  GLX_RGBA_BIT = $00000001;
  GLX_WINDOW_BIT = $00000001;
  GLX_RENDER_TYPE = $8011;
  GLX_DRAWABLE_TYPE = $8010;
  GLX_DOUBLEBUFFER = 5;
  GLX_RED_SIZE = 8;
  GLX_GREEN_SIZE = 9;
  GLX_BLUE_SIZE = 10;
  GLX_CONTEXT_MAJOR_VERSION_ARB = $2091;
  GLX_CONTEXT_MINOR_VERSION_ARB = $2092;
  GLX_CONTEXT_PROFILE_MASK_ARB = $9126;
  GLX_CONTEXT_CORE_PROFILE_BIT_ARB = $00000001;
  FBAttribs: array[0..12] of Integer = (
    GLX_RENDER_TYPE, GLX_RGBA_BIT,
    GLX_DRAWABLE_TYPE, GLX_WINDOW_BIT,
    GLX_DOUBLEBUFFER, 1,
    GLX_RED_SIZE, 8,
    GLX_GREEN_SIZE, 8,
    GLX_BLUE_SIZE, 8,
    0
  );
  CtxAttribs: array[0..6] of Integer = (
    GLX_CONTEXT_MAJOR_VERSION_ARB, 3,
    GLX_CONTEXT_MINOR_VERSION_ARB, 3,
    GLX_CONTEXT_PROFILE_MASK_ARB, GLX_CONTEXT_CORE_PROFILE_BIT_ARB,
    0
  );
var
  HLibX11, HLibGL: TLibHandle;
  fnOpenDisplay: TXOpenDisplayFn;
  fnCloseDisplay: TXCloseDisplayFn;
  fnSetErrHandler: TXSetErrorHandlerFn;
  fnGetWinAttrs: TXGetWindowAttributesFn;
  fnDefScreen: TXDefaultScreenFn;
  fnDefGC: TXDefaultGCFn;
  fnCreateImage: TXCreateImageFn;
  fnPutImage: TXPutImageFn;
  fnFlush: TXFlushFn;
  fnSync: TXSyncFn;
  fnXFree: TXFreeFn;
  fnGetProc: TglXGetProcAddressFn;
  fnChooseFB: TglXChooseFBConfigFn;
  fnCreateCtxARB: TglXCreateContextAttribsARBFn;
  fnMakeCurrent: TglXMakeCurrentFn;
  fnSwapBuffers: TglXSwapBuffersFn;
  fnDestroyCtx: TglXDestroyContextFn;
  Dpy, GC, GLCtx: Pointer;
  FBConfigs: PPointer;
  NumFB, ScrNum: cint;
  Attrs: TXWindowAttributes;
  UseGL: Boolean;
  SurfW, SurfH: Integer;
  Config: TWallCycleConfig;
  LumCache: TLuminanceCache;
  ScanThread: TPlaylistScanThread;
  Playlist, TempList: TStringList;
  CurIdx, SeqTransIdx: Integer;
  CurPath, NextPath, CacheFile: string;
  PrevBmp, NextBmp, FrameBmp: TBitmap;
  ActiveTrans: TWallpaperTransition;
  InTransition, HasSlide, ShownFallback: Boolean;
  SlideShownTick, TransStartTick, NowTick, IntervalMs, TransDurMs: QWord;
  Prog, Eased: Single;
  H, M, S, MS, LastClockMin, LastClockSec: Word;
  Tex: TShaderTextureData;
begin
  if HostXid = 0 then Exit;
  EnsureLocalizedDateNames;
  Randomize;
  GLinuxScrStopFlag := False;
  GLinuxX11HadError := False;
  fpSignal(SIGTERM, SignalHandler(@HandleLinuxScrSignal));
  fpSignal(SIGINT, SignalHandler(@HandleLinuxScrSignal));

  HLibX11 := LoadLibrary('libX11.so.6');
  if HLibX11 = NilHandle then Exit;
  HLibGL := LoadLibrary('libGL.so.1');

  Dpy := nil;
  GLCtx := nil;
  UseGL := False;
  Config := nil;
  LumCache := nil;
  ScanThread := nil;
  Playlist := nil;
  TempList := nil;
  PrevBmp := nil;
  NextBmp := nil;
  FrameBmp := nil;

  try
    Pointer(fnOpenDisplay) := GetProcedureAddress(HLibX11, 'XOpenDisplay');
    Pointer(fnCloseDisplay) := GetProcedureAddress(HLibX11, 'XCloseDisplay');
    Pointer(fnSetErrHandler) := GetProcedureAddress(HLibX11, 'XSetErrorHandler');
    Pointer(fnGetWinAttrs) := GetProcedureAddress(HLibX11, 'XGetWindowAttributes');
    Pointer(fnDefScreen) := GetProcedureAddress(HLibX11, 'XDefaultScreen');
    Pointer(fnDefGC) := GetProcedureAddress(HLibX11, 'XDefaultGC');
    Pointer(fnCreateImage) := GetProcedureAddress(HLibX11, 'XCreateImage');
    Pointer(fnPutImage) := GetProcedureAddress(HLibX11, 'XPutImage');
    Pointer(fnFlush) := GetProcedureAddress(HLibX11, 'XFlush');
    Pointer(fnSync) := GetProcedureAddress(HLibX11, 'XSync');
    Pointer(fnXFree) := GetProcedureAddress(HLibX11, 'XFree');

    if (not Assigned(fnOpenDisplay)) or (not Assigned(fnCloseDisplay)) or
       (not Assigned(fnGetWinAttrs)) then Exit;

    if Assigned(fnSetErrHandler) then
      fnSetErrHandler(@LinuxScrX11ErrorHandler);

    Dpy := fnOpenDisplay(nil);
    if Dpy = nil then Exit;

    FillChar(Attrs, SizeOf(Attrs), 0);
    if (fnGetWinAttrs(Dpy, culong(HostXid), @Attrs) = 0) or GLinuxX11HadError then
      Exit;

    SurfW := Max(64, Attrs.width);
    SurfH := Max(48, Attrs.height);
    ScrNum := 0;
    if Assigned(fnDefScreen) then ScrNum := fnDefScreen(Dpy);
    GC := nil;
    if Assigned(fnDefGC) then GC := fnDefGC(Dpy, ScrNum);

    Config := TWallCycleConfig.Create;
    Config.Load;

    // Attempt OpenGL 3.3 Core GLX context on the native XScreensaver host window
    if Config.UseOpenGLEngine and (HLibGL <> NilHandle) then
    begin
      Pointer(fnGetProc) := GetProcedureAddress(HLibGL, 'glXGetProcAddressARB');
      if not Assigned(fnGetProc) then
        Pointer(fnGetProc) := GetProcedureAddress(HLibGL, 'glXGetProcAddress');
      Pointer(fnChooseFB) := GetProcedureAddress(HLibGL, 'glXChooseFBConfig');
      Pointer(fnMakeCurrent) := GetProcedureAddress(HLibGL, 'glXMakeCurrent');
      Pointer(fnSwapBuffers) := GetProcedureAddress(HLibGL, 'glXSwapBuffers');
      Pointer(fnDestroyCtx) := GetProcedureAddress(HLibGL, 'glXDestroyContext');
      if Assigned(fnGetProc) then
        Pointer(fnCreateCtxARB) := fnGetProc('glXCreateContextAttribsARB')
      else
        fnCreateCtxARB := nil;

      if Assigned(fnChooseFB) and Assigned(fnCreateCtxARB) and
         Assigned(fnMakeCurrent) and Assigned(fnSwapBuffers) then
      begin
        NumFB := 0;
        FBConfigs := fnChooseFB(Dpy, ScrNum, @FBAttribs[0], @NumFB);
        if (FBConfigs <> nil) and (NumFB > 0) then
        begin
          try
            GLCtx := fnCreateCtxARB(Dpy, FBConfigs^, nil, 1, @CtxAttribs[0]);
            if (GLCtx <> nil) and (not GLinuxX11HadError) then
            begin
              if (fnMakeCurrent(Dpy, culong(HostXid), GLCtx) <> 0) and (not GLinuxX11HadError) then
              begin
                ResolveLinuxGLX33Procs(fnGetProc);
                if (Pointer(glCreateShader) <> nil) and (Pointer(glCreateProgram) <> nil) and
                   (Pointer(glGenVertexArrays) <> nil) and (Pointer(glGenBuffers) <> nil) then
                begin
                  InitShaderEngine(SurfW, SurfH);
                  UseGL := True;
                end;
              end;
            end;
          finally
            if Assigned(fnXFree) then fnXFree(FBConfigs);
          end;
        end;
      end;

      if (not UseGL) and (GLCtx <> nil) then
      begin
        if Assigned(fnMakeCurrent) then fnMakeCurrent(Dpy, 0, nil);
        if Assigned(fnDestroyCtx) then fnDestroyCtx(Dpy, GLCtx);
        GLCtx := nil;
        // Flush async GLX errors before clearing the flag so X11 software fallback succeeds
        if Assigned(fnSync) then fnSync(Dpy, 0);
        GLinuxX11HadError := False;
      end;
    end;

    CacheFile := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'luminance_cache.json';
    LumCache := TLuminanceCache.Create(CacheFile);
    LumCache.Load;

    Playlist := TStringList.Create;
    TempList := TStringList.Create;
    ScanThread := TPlaylistScanThread.Create(Config, LumCache);

    CurIdx := -1;
    SeqTransIdx := 0;
    CurPath := '';
    NextPath := '';
    ActiveTrans := wtFade;
    InTransition := False;
    HasSlide := False;
    ShownFallback := False;
    IntervalMs := QWord(Max(3, Config.ScreensaverIntervalSeconds)) * 1000;
    if (SurfW <= 420) or (SurfH <= 320) then
      IntervalMs := QWord(Min(Config.ScreensaverIntervalSeconds, 5)) * 1000;
    TransDurMs := QWord(Max(200, Config.TransitionDurationMs));
    SlideShownTick := GetTickCount64;
    TransStartTick := SlideShownTick;

    DecodeTime(Now, H, M, S, MS);
    LastClockMin := M;
    LastClockSec := S;

    while not GLinuxScrStopFlag do
    begin
      if Assigned(fnSync) then fnSync(Dpy, 0);
      FillChar(Attrs, SizeOf(Attrs), 0);
      if (fnGetWinAttrs(Dpy, culong(HostXid), @Attrs) = 0) or GLinuxX11HadError then
        Break;

      if (Attrs.width > 16) and (Attrs.height > 16) and
         ((Attrs.width <> SurfW) or (Attrs.height <> SurfH)) then
      begin
        SurfW := Attrs.width;
        SurfH := Attrs.height;
        if UseGL then
          UpdateShaderViewport(SurfW, SurfH);
        FreeAndNil(FrameBmp);
      end;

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
          CurIdx := Playlist.IndexOf(CurPath);
        end;
      end;

      NowTick := GetTickCount64;

      // Show initial loading / empty banner until playlist arrives
      if (not HasSlide) and (Playlist.Count = 0) then
      begin
        if (not ShownFallback) and ((NowTick - SlideShownTick) > 600) then
        begin
          FreeAndNil(PrevBmp);
          PrevBmp := CreateLinuxScrFallbackBitmap(SurfW, SurfH,
            'WallCycle Screensaver — Scanning configured sources...', Config);
          if UseGL then
          begin
            Tex := BitmapToShaderTexture(PrevBmp);
            UploadTextureDataA(Tex);
            RenderStaticWallpaper;
            fnSwapBuffers(Dpy, culong(HostXid));
          end
          else
            BlitBitmapToX11Window(Dpy, culong(HostXid), GC, Attrs.visual, Attrs.depth,
              PrevBmp, fnCreateImage, fnPutImage, fnFlush, fnXFree);
          ShownFallback := True;
        end;
        Sleep(40);
        Continue;
      end;

      // Advance to next slide
      if (not InTransition) and (Playlist.Count > 0) and
         ((not HasSlide) or ((NowTick - SlideShownTick) >= IntervalMs)) then
      begin
        NextPath := PickNextScrImage(Playlist, CurIdx, Config, LumCache);
        if NextPath <> '' then
        begin
          FreeAndNil(NextBmp);
          NextBmp := CreateRenderedWallpaperBitmapForSize(NextPath, SurfW, SurfH,
            (SurfW >= 320) and (SurfH >= 200), Config);
          if NextBmp <> nil then
          begin
            if not HasSlide then
            begin
              FreeAndNil(PrevBmp);
              PrevBmp := NextBmp;
              NextBmp := nil;
              CurPath := NextPath;
              HasSlide := True;
              SlideShownTick := NowTick;
              if UseGL then
              begin
                Tex := BitmapToShaderTexture(PrevBmp);
                UploadTextureDataA(Tex);
                RenderStaticWallpaper;
                fnSwapBuffers(Dpy, culong(HostXid));
              end
              else
                BlitBitmapToX11Window(Dpy, culong(HostXid), GC, Attrs.visual, Attrs.depth,
                  PrevBmp, fnCreateImage, fnPutImage, fnFlush, fnXFree);
            end
            else
            begin
              ActiveTrans := Config.ResolveNextTransition(SeqTransIdx);
              if ActiveTrans = wtNone then
              begin
                FreeAndNil(PrevBmp);
                PrevBmp := NextBmp;
                NextBmp := nil;
                CurPath := NextPath;
                SlideShownTick := NowTick;
                if UseGL then
                begin
                  Tex := BitmapToShaderTexture(PrevBmp);
                  UploadTextureDataA(Tex);
                  RenderStaticWallpaper;
                  fnSwapBuffers(Dpy, culong(HostXid));
                end
                else
                  BlitBitmapToX11Window(Dpy, culong(HostXid), GC, Attrs.visual, Attrs.depth,
                    PrevBmp, fnCreateImage, fnPutImage, fnFlush, fnXFree);
              end
              else
              begin
                InTransition := True;
                TransStartTick := NowTick;
                if UseGL then
                begin
                  Tex := BitmapToShaderTexture(NextBmp);
                  UploadTextureDataB(Tex);
                  SelectActiveShader(TransitionToShaderName(ActiveTrans));
                end;
              end;
            end;
          end;
        end;
      end;

      // Render active transition frame
      if InTransition then
      begin
        Prog := (NowTick - TransStartTick) / Max(1, TransDurMs);
        if Prog >= 1.0 then
        begin
          if UseGL then
          begin
            PromoteTextureBToA;
            RenderStaticWallpaper;
            fnSwapBuffers(Dpy, culong(HostXid));
          end
          else if NextBmp <> nil then
            BlitBitmapToX11Window(Dpy, culong(HostXid), GC, Attrs.visual, Attrs.depth,
              NextBmp, fnCreateImage, fnPutImage, fnFlush, fnXFree);

          FreeAndNil(PrevBmp);
          PrevBmp := NextBmp;
          NextBmp := nil;
          CurPath := NextPath;
          InTransition := False;
          SlideShownTick := NowTick;
        end
        else
        begin
          Eased := Prog * Prog * (3.0 - 2.0 * Prog);
          if UseGL then
          begin
            RenderWallpaperFrame(Eased, (NowTick - TransStartTick) / 1000.0);
            fnSwapBuffers(Dpy, culong(HostXid));
          end
          else if (PrevBmp <> nil) and (NextBmp <> nil) then
          begin
            if (FrameBmp = nil) or (FrameBmp.Width <> SurfW) or (FrameBmp.Height <> SurfH) then
            begin
              FreeAndNil(FrameBmp);
              FrameBmp := TBitmap.Create;
              FrameBmp.PixelFormat := pf24bit;
              FrameBmp.SetSize(SurfW, SurfH);
            end;
            RenderTransitionToBitmap(PrevBmp, NextBmp, FrameBmp, ActiveTrans, Eased);
            BlitBitmapToX11Window(Dpy, culong(HostXid), GC, Attrs.visual, Attrs.depth,
              FrameBmp, fnCreateImage, fnPutImage, fnFlush, fnXFree);
          end;
        end;
        Sleep(16);
      end
      else
      begin
        // Live clock refresh when overlay is active
        if HasSlide and Config.OverlayEnabled and (CurPath <> '') and (SurfW >= 320) then
        begin
          DecodeTime(Now, H, M, S, MS);
          if (Config.OverlayShowSeconds and (S <> LastClockSec)) or
             ((not Config.OverlayShowSeconds) and (M <> LastClockMin)) then
          begin
            LastClockMin := M;
            LastClockSec := S;
            FreeAndNil(PrevBmp);
            PrevBmp := CreateRenderedWallpaperBitmapForSize(CurPath, SurfW, SurfH, True, Config);
            if PrevBmp <> nil then
            begin
              if UseGL then
              begin
                Tex := BitmapToShaderTexture(PrevBmp);
                UploadTextureDataA(Tex);
                RenderStaticWallpaper;
                fnSwapBuffers(Dpy, culong(HostXid));
              end
              else
                BlitBitmapToX11Window(Dpy, culong(HostXid), GC, Attrs.visual, Attrs.depth,
                  PrevBmp, fnCreateImage, fnPutImage, fnFlush, fnXFree);
            end;
          end;
        end;
        Sleep(50);
      end;
    end;
  finally
    if ScanThread <> nil then
    begin
      ScanThread.Terminate;
      ScanThread.WaitFor;
      FreeAndNil(ScanThread);
    end;
    FreeAndNil(FrameBmp);
    FreeAndNil(NextBmp);
    FreeAndNil(PrevBmp);
    FreeAndNil(TempList);
    FreeAndNil(Playlist);
    FreeAndNil(LumCache);
    FreeAndNil(Config);

    if UseGL then
      ShutdownShaderEngine;
    if (Dpy <> nil) and (GLCtx <> nil) then
    begin
      if Assigned(fnMakeCurrent) then fnMakeCurrent(Dpy, 0, nil);
      if Assigned(fnDestroyCtx) then fnDestroyCtx(Dpy, GLCtx);
    end;
    if (Dpy <> nil) and Assigned(fnCloseDisplay) then
      fnCloseDisplay(Dpy);
    if HLibGL <> NilHandle then
      UnloadLibrary(HLibGL);
    UnloadLibrary(HLibX11);
  end;
end;

{ ============================================================================ }
{ Mode 2: Fullscreen Overlay Mode (GNOME / KDE Plasma / Wayland / X11)         }
{ Borderless topmost multi-monitor window; never blocks OS lock screen         }
{ ============================================================================ }

type
  TScrMonitorSlot = record
    Form: TForm;
    PaintBox: TPaintBox;
    MonW, MonH: Integer;
    CurPath: string;
    NextPath: string;
    PrevBmp: TBitmap;
    NextBmp: TBitmap;
    FrameBmp: TBitmap;
  end;

  TLinuxFullscreenScreensaver = class
  private
    FConfig: TWallCycleConfig;
    FLumCache: TLuminanceCache;
    FScanThread: TPlaylistScanThread;
    FPlaylist: TStringList;
    FTempList: TStringList;
    FSlots: array of TScrMonitorSlot;
    FTimer: TTimer;
    FCurIdx: Integer;
    FSeqTransIdx: Integer;
    FActiveTrans: TWallpaperTransition;
    FHasSlide: Boolean;
    FShownFallback: Boolean;
    FInTransition: Boolean;
    FStartTick: QWord;
    FSlideShownTick: QWord;
    FTransStartTick: QWord;
    FLastLockCheckTick: QWord;
    FIntervalMs: QWord;
    FTransDurMs: QWord;
    FLastClockMin: Word;
    FLastClockSec: Word;
    FHasInitMouse: Boolean;
    FInitMousePos: TPoint;
    FDismissed: Boolean;
    procedure Dismiss;
    procedure OnSlotPaint(Sender: TObject);
    procedure OnSlotKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure OnSlotMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure OnSlotMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure OnSlotClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure OnTick(Sender: TObject);
    procedure AdvanceAllSlots;
    procedure RefreshClocks;
  public
    procedure Run;
  end;

procedure TLinuxFullscreenScreensaver.Dismiss;
var
  I: Integer;
begin
  if FDismissed then Exit;
  FDismissed := True;
  if FTimer <> nil then
    FTimer.Enabled := False;
  for I := 0 to High(FSlots) do
    if FSlots[I].Form <> nil then
      FSlots[I].Form.Hide;
  Application.Terminate;
end;

procedure TLinuxFullscreenScreensaver.OnSlotPaint(Sender: TObject);
var
  Idx: PtrInt;
  PB: TPaintBox;
  Bmp: TBitmap;
begin
  if not (Sender is TPaintBox) then Exit;
  PB := TPaintBox(Sender);
  Idx := PB.Tag;
  if (Idx < 0) or (Idx > High(FSlots)) then Exit;

  if FInTransition and (FSlots[Idx].FrameBmp <> nil) then
    Bmp := FSlots[Idx].FrameBmp
  else
    Bmp := FSlots[Idx].PrevBmp;

  if Bmp <> nil then
    PB.Canvas.StretchDraw(Rect(0, 0, PB.Width, PB.Height), Bmp)
  else
  begin
    PB.Canvas.Brush.Color := clBlack;
    PB.Canvas.FillRect(Rect(0, 0, PB.Width, PB.Height));
  end;
end;

procedure TLinuxFullscreenScreensaver.OnSlotKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  if (GetTickCount64 - FStartTick) >= LINUX_SCR_GRACE_MS then
    Dismiss;
end;

procedure TLinuxFullscreenScreensaver.OnSlotMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if (GetTickCount64 - FStartTick) >= LINUX_SCR_GRACE_MS then
    Dismiss;
end;

procedure TLinuxFullscreenScreensaver.OnSlotMouseMove(Sender: TObject;
  Shift: TShiftState; X, Y: Integer);
var
  P: TPoint;
begin
  if (GetTickCount64 - FStartTick) < LINUX_SCR_GRACE_MS then Exit;
  P := Mouse.CursorPos;
  if not FHasInitMouse then
  begin
    FInitMousePos := P;
    FHasInitMouse := True;
    Exit;
  end;
  if (Abs(P.X - FInitMousePos.X) > LINUX_SCR_MOUSE_THRESHOLD) or
     (Abs(P.Y - FInitMousePos.Y) > LINUX_SCR_MOUSE_THRESHOLD) then
    Dismiss;
end;

procedure TLinuxFullscreenScreensaver.AdvanceAllSlots;
var
  I: Integer;
  SharedPath, ChosenPath: string;
  NowTick: QWord;
  AnyReady: Boolean;
begin
  if FPlaylist.Count = 0 then Exit;
  NowTick := GetTickCount64;
  SharedPath := PickNextScrImage(FPlaylist, FCurIdx, FConfig, FLumCache);
  if SharedPath = '' then
  begin
    FSlideShownTick := NowTick;
    Exit;
  end;

  AnyReady := False;
  for I := 0 to High(FSlots) do
  begin
    if (FConfig.MultiMonitorMode = mmIndependent) and (I > 0) and (FPlaylist.Count > 1) then
    begin
      ChosenPath := PickNextScrImage(FPlaylist, FCurIdx, FConfig, FLumCache);
      if ChosenPath = '' then ChosenPath := SharedPath;
    end
    else
      ChosenPath := SharedPath;

    FSlots[I].NextPath := ChosenPath;
    FreeAndNil(FSlots[I].NextBmp);
    FSlots[I].NextBmp := CreateRenderedWallpaperBitmapForSize(
      ChosenPath, FSlots[I].MonW, FSlots[I].MonH, True, FConfig);
    if FSlots[I].NextBmp <> nil then
      AnyReady := True;
  end;

  if not AnyReady then
  begin
    FSlideShownTick := NowTick;
    Exit;
  end;

  if not FHasSlide then
  begin
    for I := 0 to High(FSlots) do
    begin
      if FSlots[I].NextBmp <> nil then
      begin
        FreeAndNil(FSlots[I].PrevBmp);
        FSlots[I].PrevBmp := FSlots[I].NextBmp;
        FSlots[I].NextBmp := nil;
        FSlots[I].CurPath := FSlots[I].NextPath;
        if FSlots[I].PaintBox <> nil then
          FSlots[I].PaintBox.Invalidate;
      end;
    end;
    FHasSlide := True;
    FSlideShownTick := NowTick;
    Exit;
  end;

  FActiveTrans := FConfig.ResolveNextTransition(FSeqTransIdx);
  if FActiveTrans = wtNone then
  begin
    for I := 0 to High(FSlots) do
    begin
      if FSlots[I].NextBmp <> nil then
      begin
        FreeAndNil(FSlots[I].PrevBmp);
        FSlots[I].PrevBmp := FSlots[I].NextBmp;
        FSlots[I].NextBmp := nil;
        FSlots[I].CurPath := FSlots[I].NextPath;
        if FSlots[I].PaintBox <> nil then
          FSlots[I].PaintBox.Invalidate;
      end;
    end;
    FSlideShownTick := NowTick;
  end
  else
  begin
    FInTransition := True;
    FTransStartTick := NowTick;
  end;
end;

procedure TLinuxFullscreenScreensaver.RefreshClocks;
var
  I: Integer;
  NewBmp: TBitmap;
begin
  for I := 0 to High(FSlots) do
  begin
    if FSlots[I].CurPath <> '' then
    begin
      NewBmp := CreateRenderedWallpaperBitmapForSize(
        FSlots[I].CurPath, FSlots[I].MonW, FSlots[I].MonH, True, FConfig);
      if NewBmp <> nil then
      begin
        FreeAndNil(FSlots[I].PrevBmp);
        FSlots[I].PrevBmp := NewBmp;
        if FSlots[I].PaintBox <> nil then
          FSlots[I].PaintBox.Invalidate;
      end;
    end;
  end;
end;

procedure TLinuxFullscreenScreensaver.OnTick(Sender: TObject);
var
  NowTick: QWord;
  I: Integer;
  Prog, Eased: Double;
  H, M, S, MS: Word;
begin
  if FDismissed or GLinuxScrStopFlag then
  begin
    Dismiss;
    Exit;
  end;

  NowTick := GetTickCount64;

  // Check if OS lock screen activated (every 1.5s) — immediately step aside
  if (NowTick - FLastLockCheckTick) >= 1500 then
  begin
    FLastLockCheckTick := NowTick;
    if IsSystemScreenLocked then
    begin
      Dismiss;
      Exit;
    end;
  end;

  // Poll background playlist scan
  if FScanThread <> nil then
  begin
    if FScanThread.ConsumeDiscoveredList(FTempList) then
    begin
      FPlaylist.Assign(FTempList);
      FCurIdx := -1;
    end;
    if FScanThread.ConsumeEligibleList(FTempList) then
    begin
      FPlaylist.Assign(FTempList);
      if (Length(FSlots) > 0) and (FSlots[0].CurPath <> '') then
        FCurIdx := FPlaylist.IndexOf(FSlots[0].CurPath)
      else
        FCurIdx := -1;
    end;
  end;

  if (not FHasSlide) and (FPlaylist.Count = 0) then
  begin
    if (not FShownFallback) and ((NowTick - FStartTick) > 650) then
    begin
      for I := 0 to High(FSlots) do
      begin
        FreeAndNil(FSlots[I].PrevBmp);
        FSlots[I].PrevBmp := CreateLinuxScrFallbackBitmap(
          FSlots[I].MonW, FSlots[I].MonH,
          'WallCycle Screensaver — Move mouse or press any key to exit', FConfig);
        if FSlots[I].PaintBox <> nil then
          FSlots[I].PaintBox.Invalidate;
      end;
      FShownFallback := True;
    end;
    Exit;
  end;

  if (not FInTransition) and (FPlaylist.Count > 0) and
     ((not FHasSlide) or ((NowTick - FSlideShownTick) >= FIntervalMs)) then
  begin
    AdvanceAllSlots;
    Exit;
  end;

  if FInTransition then
  begin
    Prog := (NowTick - FTransStartTick) / Max(1, FTransDurMs);
    if Prog >= 1.0 then
    begin
      for I := 0 to High(FSlots) do
      begin
        if FSlots[I].NextBmp <> nil then
        begin
          FreeAndNil(FSlots[I].PrevBmp);
          FSlots[I].PrevBmp := FSlots[I].NextBmp;
          FSlots[I].NextBmp := nil;
          FSlots[I].CurPath := FSlots[I].NextPath;
        end;
        if FSlots[I].PaintBox <> nil then
          FSlots[I].PaintBox.Invalidate;
      end;
      FInTransition := False;
      FSlideShownTick := NowTick;
    end
    else
    begin
      Eased := Prog * Prog * (3.0 - 2.0 * Prog);
      for I := 0 to High(FSlots) do
      begin
        if (FSlots[I].PrevBmp <> nil) and (FSlots[I].NextBmp <> nil) then
        begin
          if (FSlots[I].FrameBmp = nil) or
             (FSlots[I].FrameBmp.Width <> FSlots[I].MonW) or
             (FSlots[I].FrameBmp.Height <> FSlots[I].MonH) then
          begin
            FreeAndNil(FSlots[I].FrameBmp);
            FSlots[I].FrameBmp := TBitmap.Create;
            FSlots[I].FrameBmp.PixelFormat := pf24bit;
            FSlots[I].FrameBmp.SetSize(FSlots[I].MonW, FSlots[I].MonH);
          end;
          RenderTransitionToBitmap(FSlots[I].PrevBmp, FSlots[I].NextBmp,
            FSlots[I].FrameBmp, FActiveTrans, Eased);
          if FSlots[I].PaintBox <> nil then
            FSlots[I].PaintBox.Invalidate;
        end;
      end;
    end;
    Exit;
  end;

  // Live clock tick while showing static slide
  if FHasSlide and FConfig.OverlayEnabled then
  begin
    DecodeTime(Now, H, M, S, MS);
    if (FConfig.OverlayShowSeconds and (S <> FLastClockSec)) or
       ((not FConfig.OverlayShowSeconds) and (M <> FLastClockMin)) then
    begin
      FLastClockMin := M;
      FLastClockSec := S;
      RefreshClocks;
    end;
  end;
end;

procedure TLinuxFullscreenScreensaver.OnSlotClose(Sender: TObject;
  var CloseAction: TCloseAction);
begin
  CloseAction := caHide;
  Dismiss;
end;

procedure TLinuxFullscreenScreensaver.Run;
var
  CacheFile: string;
  I, MonCount: Integer;
  Mon: TMonitor;
  Frm: TForm;
  PB: TPaintBox;
  H, M, S, MS: Word;
begin
  // Do not start on top of an already-locked screen
  if IsSystemScreenLocked then Exit;

  EnsureLocalizedDateNames;
  Randomize;
  GLinuxScrStopFlag := False;
  fpSignal(SIGTERM, SignalHandler(@HandleLinuxScrSignal));
  fpSignal(SIGINT, SignalHandler(@HandleLinuxScrSignal));

  FDismissed := False;
  FHasInitMouse := False;
  FHasSlide := False;
  FShownFallback := False;
  FInTransition := False;
  FCurIdx := -1;
  FSeqTransIdx := 0;
  FActiveTrans := wtFade;
  FStartTick := GetTickCount64;
  FSlideShownTick := FStartTick;
  FTransStartTick := FStartTick;
  FLastLockCheckTick := FStartTick;

  FConfig := TWallCycleConfig.Create;
  FLumCache := nil;
  FScanThread := nil;
  FPlaylist := TStringList.Create;
  FTempList := TStringList.Create;
  FTimer := nil;

  try
    FConfig.Load;
    FIntervalMs := QWord(Max(3, FConfig.ScreensaverIntervalSeconds)) * 1000;
    FTransDurMs := QWord(Max(200, FConfig.TransitionDurationMs));

    CacheFile := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'luminance_cache.json';
    FLumCache := TLuminanceCache.Create(CacheFile);
    FLumCache.Load;

    FScanThread := TPlaylistScanThread.Create(FConfig, FLumCache);

    DecodeTime(Now, H, M, S, MS);
    FLastClockMin := M;
    FLastClockSec := S;

    MonCount := Max(1, Screen.MonitorCount);
    SetLength(FSlots, MonCount);
    for I := 0 to MonCount - 1 do
    begin
      FillChar(FSlots[I], SizeOf(TScrMonitorSlot), 0);
      Frm := TForm.CreateNew(nil);
      Frm.Caption := 'WallCycle Screensaver';
      Frm.BorderStyle := bsNone;
      Frm.FormStyle := fsSystemStayOnTop;
      Frm.Color := clBlack;
      Frm.Cursor := crNone;
      Frm.KeyPreview := True;
      Frm.ShowInTaskBar := stNever;

      if I < Screen.MonitorCount then
      begin
        Mon := Screen.Monitors[I];
        FSlots[I].MonW := Max(320, Mon.Width);
        FSlots[I].MonH := Max(240, Mon.Height);
        Frm.SetBounds(Mon.Left, Mon.Top, Mon.Width, Mon.Height);
      end
      else
      begin
        FSlots[I].MonW := Max(320, Screen.Width);
        FSlots[I].MonH := Max(240, Screen.Height);
        Frm.SetBounds(0, 0, FSlots[I].MonW, FSlots[I].MonH);
      end;

      Frm.WindowState := wsFullScreen;
      Frm.OnKeyDown := @OnSlotKeyDown;
      Frm.OnMouseDown := @OnSlotMouseDown;
      Frm.OnMouseMove := @OnSlotMouseMove;
      Frm.OnClose := @OnSlotClose;

      PB := TPaintBox.Create(Frm);
      PB.Parent := Frm;
      PB.Align := alClient;
      PB.Cursor := crNone;
      PB.Tag := I;
      PB.OnPaint := @OnSlotPaint;
      PB.OnMouseDown := @OnSlotMouseDown;
      PB.OnMouseMove := @OnSlotMouseMove;

      FSlots[I].Form := Frm;
      FSlots[I].PaintBox := PB;
    end;

    for I := 0 to High(FSlots) do
    begin
      FSlots[I].Form.Show;
      FSlots[I].Form.BringToFront;
    end;
    if Length(FSlots) > 0 then
    begin
      FSlots[0].Form.SetFocus;
      FTimer := TTimer.Create(FSlots[0].Form);
      FTimer.Interval := 33;
      FTimer.OnTimer := @OnTick;
      FTimer.Enabled := True;
    end;

    FInitMousePos := Mouse.CursorPos;
    FHasInitMouse := True;

    Application.Run;
  finally
    if FTimer <> nil then
      FTimer.Enabled := False;
    if FScanThread <> nil then
    begin
      FScanThread.Terminate;
      FScanThread.WaitFor;
      FreeAndNil(FScanThread);
    end;
    for I := 0 to High(FSlots) do
    begin
      FreeAndNil(FSlots[I].FrameBmp);
      FreeAndNil(FSlots[I].NextBmp);
      FreeAndNil(FSlots[I].PrevBmp);
      FreeAndNil(FSlots[I].Form);
    end;
    SetLength(FSlots, 0);
    FreeAndNil(FTempList);
    FreeAndNil(FPlaylist);
    FreeAndNil(FLumCache);
    FreeAndNil(FConfig);
  end;
end;

{ ============================================================================ }
{ Mode 3: Built-in Idle Watcher Daemon (--screensaver-idle [seconds])          }
{ Reads user idle time (GNOME Mutter / KDE FreeDesktop / X11) without blocking }
{ the system lock screen                                                       }
{ ============================================================================ }

function AcquireIdleWatcherLock(out LockFd: cint): Boolean;
const
  WALLCYCLE_FD_CLOEXEC = 1;
var
  LockDir, LockPath, PrivateTmpDir: string;
  Flags: cint;
  CurrentUid: TUid;
  DirSt, FileSt: Stat;
begin
  Result := False;
  LockFd := -1;
  CurrentUid := FpGetUID;
  LockDir := Trim(GetEnvironmentVariable('XDG_RUNTIME_DIR'));
  if (LockDir = '') or (FpLstat(PChar(LockDir), DirSt) <> 0) or
     (not fpS_ISDIR(DirSt.st_mode)) or (DirSt.st_uid <> CurrentUid) then
  begin
    LockDir := IncludeTrailingPathDelimiter(GetAppConfigDir(False));
    ForceDirectories(LockDir);
    if (FpLstat(PChar(ExcludeTrailingPathDelimiter(LockDir)), DirSt) <> 0) or
       (not fpS_ISDIR(DirSt.st_mode)) or (DirSt.st_uid <> CurrentUid) then
    begin
      PrivateTmpDir := '/tmp/wallcycle-run-' + IntToStr(QWord(CurrentUid));
      FpMkdir(PChar(PrivateTmpDir), $1C0); // 0700
      if (FpLstat(PChar(PrivateTmpDir), DirSt) = 0) and
         fpS_ISDIR(DirSt.st_mode) and (DirSt.st_uid = CurrentUid) then
      begin
        FpChmod(PChar(PrivateTmpDir), $1C0);
        LockDir := PrivateTmpDir;
      end
      else
        Exit;
    end;
  end;

  LockPath := IncludeTrailingPathDelimiter(LockDir) +
              'wallcycle-screensaver-idle-' + IntToStr(QWord(CurrentUid)) + '.lock';
  LockFd := FpOpen(PChar(LockPath), O_RDWR or O_CREAT or O_NOFOLLOW, $180);
  if LockFd < 0 then Exit;
  if (FpFStat(LockFd, FileSt) <> 0) or (not fpS_ISREG(FileSt.st_mode)) or
     (FileSt.st_uid <> CurrentUid) then
  begin
    FpClose(LockFd);
    LockFd := -1;
    Exit;
  end;
  Flags := FpFcntl(LockFd, F_GETFD);
  if Flags >= 0 then
    FpFcntl(LockFd, F_SETFD, Flags or WALLCYCLE_FD_CLOEXEC);
  if fpFlock(LockFd, LOCK_EX or LOCK_NB) <> 0 then
  begin
    FpClose(LockFd);
    LockFd := -1;
    Exit;
  end;
  Result := True;
end;

procedure RunLinuxScreensaverIdleWatcher(OverrideIdleSec: Integer);
var
  LockFd: cint;
  Config: TWallCycleConfig;
  IdleMs, ThresholdMs: Int64;
  TriggeredThisStreak: Boolean;
  LastCfgReload: QWord;
  P: TProcess;
begin
  if not AcquireIdleWatcherLock(LockFd) then
    Exit; // Another idle watcher instance is already running

  GLinuxScrStopFlag := False;
  fpSignal(SIGTERM, SignalHandler(@HandleLinuxScrSignal));
  fpSignal(SIGINT, SignalHandler(@HandleLinuxScrSignal));
  fpSignal(SIGHUP, SignalHandler(@HandleLinuxScrSignal));

  Config := TWallCycleConfig.Create;
  try
    Config.Load;
    LastCfgReload := GetTickCount64;
    TriggeredThisStreak := False;

    while not GLinuxScrStopFlag do
    begin
      // Periodically pick up updated idle timeout from wallcycle.json
      if (OverrideIdleSec <= 0) and ((GetTickCount64 - LastCfgReload) >= 15000) then
      begin
        Config.Load;
        LastCfgReload := GetTickCount64;
      end;

      if OverrideIdleSec > 0 then
        ThresholdMs := Int64(Max(10, OverrideIdleSec)) * 1000
      else
        ThresholdMs := Int64(Max(1, Config.ScreensaverIdleMinutes)) * 60 * 1000;

      if IsSystemScreenLocked then
      begin
        TriggeredThisStreak := True;
        Sleep(2000);
        Continue;
      end;

      if GetSystemIdleTimeMs(IdleMs) then
      begin
        if IdleMs < 2000 then
          TriggeredThisStreak := False
        else if (not TriggeredThisStreak) and (IdleMs >= ThresholdMs) then
        begin
          if (not Config.SmartPauseFullscreen) or (not IsFullscreenAppActive) then
          begin
            TriggeredThisStreak := True;
            P := TProcess.Create(nil);
            try
              P.Executable := GetWallCycleExecPathForAutostart;
              P.Parameters.Add('--screensaver');
              P.Options := [poNoConsole];
              try
                P.Execute;
                while P.Running and (not GLinuxScrStopFlag) do
                  Sleep(250);
                if P.Running and GLinuxScrStopFlag then
                  P.Terminate(0);
              except
                // Ignore launch failure and retry on next idle streak
              end;
            finally
              P.Free;
            end;
          end;
        end;
      end;

      Sleep(1000);
    end;
  finally
    Config.Free;
    if LockFd >= 0 then
    begin
      FpFlock(LockFd, LOCK_UN);
      FpClose(LockFd);
    end;
  end;
end;

{ ============================================================================ }
{ Autostart & Native Backend Registration Helpers                              }
{ ============================================================================ }

function GetIdleAutostartDesktopPath: string;
var
  CfgHome: string;
begin
  CfgHome := Trim(GetEnvironmentVariable('XDG_CONFIG_HOME'));
  if CfgHome = '' then
    CfgHome := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME')) + '.config';
  Result := IncludeTrailingPathDelimiter(CfgHome) + 'autostart/' + LINUX_SCR_IDLE_AUTOSTART_NAME;
end;

function IsLinuxScreensaverIdleAutostartEnabled: Boolean;
begin
  Result := FileExists(GetIdleAutostartDesktopPath);
end;

procedure StopRunningIdleWatchers;
var
  OutStr: string;
begin
  RunScrCmd('pkill', ['-fi', 'wallcycle.*--screensaver-idle'], OutStr, 1000);
end;

function EscapeDesktopExecArg(const S: string): string;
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

function QuotePosixShellArg(const S: string): string;
var
  I: Integer;
  Ch: Char;
begin
  Result := '''';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    if (Ord(Ch) < 32) or (Ord(Ch) = 127) then Continue;
    if Ch = '''' then
      Result := Result + '''\'''''
    else
      Result := Result + Ch;
  end;
  Result := Result + '''';
end;

function SetLinuxScreensaverIdleAutostart(AEnabled: Boolean; AIdleMinutes: Integer;
  out Msg: string): Boolean;
var
  Path, Dir, ExecCmd: string;
  SL: TStringList;
begin
  Result := False;
  Msg := '';
  Path := GetIdleAutostartDesktopPath;
  Dir := ExtractFileDir(Path);

  if not AEnabled then
  begin
    StopRunningIdleWatchers;
    if FileExists(Path) then
      DeleteFile(Path);
    Msg := 'Linux Screensaver Idle Watcher disabled and stopped.';
    Exit(True);
  end;

  if not ForceDirectories(Dir) then
  begin
    Msg := 'Unable to create autostart directory: ' + Dir;
    Exit(False);
  end;

  ExecCmd := EscapeDesktopExecArg(GetWallCycleExecPathForAutostart);

  SL := TStringList.Create;
  try
    SL.Add('[Desktop Entry]');
    SL.Add('Type=Application');
    SL.Add('Version=1.0');
    SL.Add('Name=WallCycle Screensaver Idle Watcher');
    SL.Add('Comment=Triggers WallCycle fullscreen screensaver on user inactivity without interfering with the OS lock screen');
    SL.Add('Exec=' + ExecCmd + ' --screensaver-idle');
    SL.Add('Icon=wallcycle');
    SL.Add('Terminal=false');
    SL.Add('X-GNOME-Autostart-enabled=true');
    try
      SL.SaveToFile(Path);
    except
      on E: Exception do
      begin
        Msg := 'Unable to write autostart entry: ' + E.Message;
        Exit(False);
      end;
    end;
  finally
    SL.Free;
  end;

  // Start immediately in background
  StopRunningIdleWatchers;
  Sleep(120);
  SpawnDetachedWallCycle(['--screensaver-idle']);
  Msg := Format('Idle Watcher enabled (triggers after %d min of inactivity) and started in background.',
    [Max(1, AIdleMinutes)]);
  Result := True;
end;

function InstallNativeLinuxScreensaverEntries(out Msg: string): Boolean;
var
  HomeDir, DataHome, DeskDir, DeskPath, XScrPath, RawExec, DeskExec, ShellExec, EntryLine, Content: string;
  SL: TStringList;
  I, ProgramsIdx: Integer;
  WroteDesk, UpdatedXScr: Boolean;
begin
  Result := False;
  Msg := '';
  WroteDesk := False;
  HomeDir := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME'));
  DataHome := Trim(GetEnvironmentVariable('XDG_DATA_HOME'));
  if DataHome = '' then
    DataHome := HomeDir + '.local/share';

  RawExec := GetWallCycleExecPathForAutostart;
  DeskExec := EscapeDesktopExecArg(RawExec);
  ShellExec := QuotePosixShellArg(RawExec);

  // 1. Install user-level XDG screensaver entry (MATE / XFCE4 / Cinnamon Screensaver)
  // Use a distinct filename (wallcycle-screensaver.desktop) and Name so app launchers
  // never collide with or hide the main wallcycle.desktop application entry.
  DeskDir := IncludeTrailingPathDelimiter(DataHome) + 'applications/screensavers';
  DeskPath := IncludeTrailingPathDelimiter(DeskDir) + 'wallcycle-screensaver.desktop';
  if ForceDirectories(DeskDir) then
  begin
    if FileExists(IncludeTrailingPathDelimiter(DeskDir) + 'wallcycle.desktop') then
      DeleteFile(IncludeTrailingPathDelimiter(DeskDir) + 'wallcycle.desktop');
    SL := TStringList.Create;
    try
      SL.Add('[Desktop Entry]');
      SL.Add('Name=WallCycle Screensaver');
      SL.Add('Comment=Slideshow screensaver with OpenGL shaders, luminance filter and live clock overlay');
      SL.Add('Exec=' + DeskExec + ' --screensaver');
      SL.Add('TryExec=' + RawExec);
      SL.Add('Icon=wallcycle');
      SL.Add('StartupNotify=false');
      SL.Add('Terminal=false');
      SL.Add('Type=Application');
      SL.Add('Categories=Screensaver;');
      SL.Add('OnlyShowIn=MATE;XFCE;X-Cinnamon;');
      try
        SL.SaveToFile(DeskPath);
        WroteDesk := True;
        Result := True;
      except
        WroteDesk := False;
      end;
    finally
      SL.Free;
    end;
  end;

  // 2. If XScreensaver is installed or ~/.xscreensaver exists, add WallCycle entry cleanly
  UpdatedXScr := False;
  XScrPath := HomeDir + '.xscreensaver';
  if FileExists(XScrPath) then
  begin
    SL := TStringList.Create;
    try
      try
        SL.LoadFromFile(XScrPath);
        Content := LowerCase(SL.Text);
        if Pos('wallcycle', Content) = 0 then
        begin
          EntryLine := #9'"WallCycle"'#9 + ShellExec + ' -root \n\';
          ProgramsIdx := -1;
          for I := 0 to SL.Count - 1 do
          begin
            if Pos('programs:', LowerCase(Trim(SL[I]))) = 1 then
            begin
              ProgramsIdx := I;
              Break;
            end;
          end;
          if ProgramsIdx >= 0 then
          begin
            SL.Insert(ProgramsIdx + 1, EntryLine);
            SL.SaveToFile(XScrPath);
            UpdatedXScr := True;
            Result := True;
          end;
        end
        else
          UpdatedXScr := True;
      except
        UpdatedXScr := False;
      end;
    finally
      SL.Free;
    end;
  end;

  if Result then
  begin
    if WroteDesk then
      Msg := 'Installed XDG screensaver entry: ' + DeskPath;
    if UpdatedXScr then
    begin
      if Msg <> '' then Msg := Msg + LineEnding;
      Msg := Msg + 'Registered "WallCycle" in ' + XScrPath;
    end;
  end
  else
    Msg := 'Could not write native screensaver entry to ' + DeskPath;
end;

procedure LaunchLinuxScreensaverPreviewNow;
begin
  SpawnDetachedWallCycle(['--screensaver']);
end;

function OpenNativeLinuxScreensaverPanel(out LaunchedTool: string): Boolean;
var
  P: TProcess;
  Exe: string;
begin
  Result := False;
  LaunchedTool := '';
  Exe := FindExeInPath('xscreensaver-settings');
  if Exe = '' then Exe := FindExeInPath('xscreensaver-demo');
  if Exe <> '' then
    LaunchedTool := ExtractFileName(Exe)
  else
  begin
    Exe := FindExeInPath('xfce4-screensaver-preferences');
    if Exe <> '' then
      LaunchedTool := ExtractFileName(Exe)
    else
    begin
      Exe := FindExeInPath('mate-screensaver-preferences');
      if Exe <> '' then
        LaunchedTool := ExtractFileName(Exe)
      else
      begin
        Exe := FindExeInPath('cinnamon-settings');
        if Exe <> '' then
          LaunchedTool := 'cinnamon-settings screensaver';
      end;
    end;
  end;

  if Exe = '' then Exit(False);

  P := TProcess.Create(nil);
  try
    P.Executable := Exe;
    if ExtractFileName(Exe) = 'cinnamon-settings' then
      P.Parameters.Add('screensaver');
    P.Options := [poNoConsole];
    try
      P.Execute;
      Result := True;
    except
      Result := False;
    end;
  finally
    P.Free;
  end;
end;

{ ============================================================================ }
{ Dedicated Linux Screensaver Settings Dialog (--screensaver-config / GUI)     }
{ ============================================================================ }

type
  TLinuxScrDialogHelper = class
  private
    FSpinInterval: TSpinEdit;
    FSpinIdle: TSpinEdit;
    FChkIdleAutostart: TCheckBox;
    FLblStatus: TLabel;
    FConfig: TWallCycleConfig;
  public
    procedure OnTestClick(Sender: TObject);
    procedure OnInstallNativeClick(Sender: TObject);
    procedure OnOpenNativePanelClick(Sender: TObject);
    procedure OnSaveClick(Sender: TObject);
  end;

procedure TLinuxScrDialogHelper.OnTestClick(Sender: TObject);
begin
  if (FConfig <> nil) and (FSpinInterval <> nil) and (FSpinIdle <> nil) then
    FConfig.SaveScreensaverSettingsOnly(FSpinInterval.Value, FSpinIdle.Value);
  LaunchLinuxScreensaverPreviewNow;
end;

procedure TLinuxScrDialogHelper.OnInstallNativeClick(Sender: TObject);
var
  Msg: string;
begin
  if InstallNativeLinuxScreensaverEntries(Msg) then
  begin
    if FLblStatus <> nil then
      FLblStatus.Caption := Msg;
    MessageDlg('WallCycle Linux Screensaver', Msg, mtInformation, [mbOK], 0);
  end
  else
    MessageDlg('WallCycle Linux Screensaver', Msg, mtWarning, [mbOK], 0);
end;

procedure TLinuxScrDialogHelper.OnOpenNativePanelClick(Sender: TObject);
var
  Tool: string;
begin
  if not OpenNativeLinuxScreensaverPanel(Tool) then
    MessageDlg('WallCycle Linux Screensaver',
      'No native desktop screensaver settings panel (xscreensaver / xfce4 / mate / cinnamon) was found. ' +
      'On GNOME or KDE Plasma, enable the Idle Watcher checkbox above.',
      mtInformation, [mbOK], 0)
  else if FLblStatus <> nil then
    FLblStatus.Caption := 'Opened system screensaver settings: ' + Tool;
end;

procedure TLinuxScrDialogHelper.OnSaveClick(Sender: TObject);
var
  Msg: string;
begin
  if (FConfig <> nil) and (FSpinInterval <> nil) and (FSpinIdle <> nil) then
    FConfig.SaveScreensaverSettingsOnly(FSpinInterval.Value, FSpinIdle.Value);
  if FChkIdleAutostart <> nil then
  begin
    SetLinuxScreensaverIdleAutostart(FChkIdleAutostart.Checked, FSpinIdle.Value, Msg);
    if FLblStatus <> nil then
      FLblStatus.Caption := Msg;
  end;
end;

procedure ShowLinuxScreensaverConfigDialog(AOwner: TComponent);
var
  Cfg: TWallCycleConfig;
  Dlg: TForm;
  Helper: TLinuxScrDialogHelper;
  LblTitle, LblBackend, LblInt, LblIdle, LblHint, LblStatus: TLabel;
  SpinInterval, SpinIdle: TSpinEdit;
  ChkIdleAuto: TCheckBox;
  BtnTest, BtnNative, BtnSysPanel, BtnSave, BtnClose: TButton;
  BackendId, BackendSummary: string;
  HasNative: Boolean;
begin
  Cfg := TWallCycleConfig.Create;
  Helper := TLinuxScrDialogHelper.Create;
  Dlg := TForm.CreateNew(AOwner);
  try
    Cfg.Load;
    HasNative := DetectLinuxScreensaverBackend(BackendId, BackendSummary);

    Dlg.Caption := 'WallCycle — Linux Screensaver Setup';
    Dlg.BorderStyle := bsDialog;
    Dlg.Position := poScreenCenter;
    Dlg.ClientWidth := 560;
    Dlg.ClientHeight := 378;
    LoadEmbeddedAppIcon(Dlg.Icon);

    LblTitle := TLabel.Create(Dlg);
    LblTitle.Parent := Dlg;
    LblTitle.Left := 18;
    LblTitle.Top := 14;
    LblTitle.Font.Style := [fsBold];
    LblTitle.Caption := 'Linux Screensaver Configuration';

    LblBackend := TLabel.Create(Dlg);
    LblBackend.Parent := Dlg;
    LblBackend.Left := 18;
    LblBackend.Top := 38;
    LblBackend.Width := 524;
    LblBackend.Height := 36;
    LblBackend.AutoSize := False;
    LblBackend.WordWrap := True;
    LblBackend.Caption := BackendSummary;

    LblInt := TLabel.Create(Dlg);
    LblInt.Parent := Dlg;
    LblInt.Left := 18;
    LblInt.Top := 88;
    LblInt.Caption := 'Image change interval (seconds):';

    SpinInterval := TSpinEdit.Create(Dlg);
    SpinInterval.Parent := Dlg;
    SpinInterval.Left := 280;
    SpinInterval.Top := 84;
    SpinInterval.Width := 110;
    SpinInterval.MinValue := 3;
    SpinInterval.MaxValue := 3600;
    SpinInterval.Value := Cfg.ScreensaverIntervalSeconds;

    LblIdle := TLabel.Create(Dlg);
    LblIdle.Parent := Dlg;
    LblIdle.Left := 18;
    LblIdle.Top := 124;
    LblIdle.Caption := 'Idle activation timeout (minutes):';

    SpinIdle := TSpinEdit.Create(Dlg);
    SpinIdle.Parent := Dlg;
    SpinIdle.Left := 280;
    SpinIdle.Top := 120;
    SpinIdle.Width := 110;
    SpinIdle.MinValue := 1;
    SpinIdle.MaxValue := 240;
    SpinIdle.Value := Cfg.ScreensaverIdleMinutes;

    ChkIdleAuto := TCheckBox.Create(Dlg);
    ChkIdleAuto.Parent := Dlg;
    ChkIdleAuto.Left := 18;
    ChkIdleAuto.Top := 160;
    ChkIdleAuto.Width := 524;
    ChkIdleAuto.Caption := 'Enable Idle Watcher on login (GNOME / KDE Plasma / Wayland overlay mode)';
    ChkIdleAuto.Checked := IsLinuxScreensaverIdleAutostartEnabled;

    LblHint := TLabel.Create(Dlg);
    LblHint.Parent := Dlg;
    LblHint.Left := 18;
    LblHint.Top := 190;
    LblHint.Width := 524;
    LblHint.Height := 52;
    LblHint.AutoSize := False;
    LblHint.WordWrap := True;
    LblHint.Caption :=
      'Idle Overlay Mode displays a fullscreen topmost window on inactivity and exits ' +
      'immediately on input or when the system lock screen activates (never interferes with GNOME/Plasma lock screen). ' +
      'On XScreensaver / XFCE / MATE / Cinnamon, register natively below.';

    LblStatus := TLabel.Create(Dlg);
    LblStatus.Parent := Dlg;
    LblStatus.Left := 18;
    LblStatus.Top := 248;
    LblStatus.Width := 524;
    LblStatus.Height := 34;
    LblStatus.AutoSize := False;
    LblStatus.WordWrap := True;
    LblStatus.Caption := 'CLI: wallcycle --screensaver  |  wallcycle --screensaver-idle  |  wallcycle-screensaver-idle';

    Helper.FConfig := Cfg;
    Helper.FSpinInterval := SpinInterval;
    Helper.FSpinIdle := SpinIdle;
    Helper.FChkIdleAutostart := ChkIdleAuto;
    Helper.FLblStatus := LblStatus;

    BtnNative := TButton.Create(Dlg);
    BtnNative.Parent := Dlg;
    BtnNative.Left := 18;
    BtnNative.Top := 288;
    BtnNative.Width := 256;
    BtnNative.Height := 32;
    if HasNative then
      BtnNative.Caption := 'Register in Native Screensaver'
    else
      BtnNative.Caption := 'Install XDG Screensaver Entry';
    BtnNative.OnClick := @Helper.OnInstallNativeClick;

    BtnSysPanel := TButton.Create(Dlg);
    BtnSysPanel.Parent := Dlg;
    BtnSysPanel.Left := 284;
    BtnSysPanel.Top := 288;
    BtnSysPanel.Width := 258;
    BtnSysPanel.Height := 32;
    BtnSysPanel.Caption := 'Open System Screensaver Settings...';
    BtnSysPanel.OnClick := @Helper.OnOpenNativePanelClick;

    BtnTest := TButton.Create(Dlg);
    BtnTest.Parent := Dlg;
    BtnTest.Left := 18;
    BtnTest.Top := 332;
    BtnTest.Width := 130;
    BtnTest.Height := 32;
    BtnTest.Caption := 'Test Now';
    BtnTest.OnClick := @Helper.OnTestClick;

    BtnSave := TButton.Create(Dlg);
    BtnSave.Parent := Dlg;
    BtnSave.Left := 356;
    BtnSave.Top := 332;
    BtnSave.Width := 90;
    BtnSave.Height := 32;
    BtnSave.Caption := 'Save';
    BtnSave.ModalResult := mrOK;
    BtnSave.Default := True;
    BtnSave.OnClick := @Helper.OnSaveClick;

    BtnClose := TButton.Create(Dlg);
    BtnClose.Parent := Dlg;
    BtnClose.Left := 454;
    BtnClose.Top := 332;
    BtnClose.Width := 88;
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

{ ============================================================================ }
{ Main Entry Point (called from WallCycle.lpr before TUniqueInstance)          }
{ ============================================================================ }

function TryParseXid(const RawStr: string; out Xid: QWord): Boolean;
var
  S: string;
begin
  Result := False;
  Xid := 0;
  S := Trim(RawStr);
  if S = '' then Exit;
  if (Copy(LowerCase(S), 1, 2) = '0x') then
    S := '$' + Copy(S, 3, Length(S));
  Result := TryStrToQWord(S, Xid) and (Xid > 0);
end;

function TryRunLinuxScreensaver: Boolean;
var
  I, IdleOverrideSec: Integer;
  Arg, LowArg, ValStr, EnvXid: string;
  WantRun, WantConfig, WantIdle: Boolean;
  HostXid: QWord;
  Runner: TLinuxFullscreenScreensaver;
begin
  Result := False;
  WantRun := False;
  WantConfig := False;
  WantIdle := False;
  IdleOverrideSec := 0;
  HostXid := 0;

  // Check XSCREENSAVER_WINDOW environment variable (set by xscreensaver / mate / xfce / cinnamon)
  EnvXid := Trim(GetEnvironmentVariable('XSCREENSAVER_WINDOW'));
  if TryParseXid(EnvXid, HostXid) then
    WantRun := True;

  I := 1;
  while I <= ParamCount do
  begin
    Arg := Trim(ParamStr(I));
    LowArg := LowerCase(Arg);

    if (LowArg = '--screensaver') or (LowArg = '-s') or (LowArg = '-root') or
       (LowArg = '--root') then
      WantRun := True
    else if (LowArg = '--screensaver-config') or (LowArg = '-c') then
      WantConfig := True
    else if (LowArg = '--screensaver-idle') then
    begin
      WantIdle := True;
      if (I < ParamCount) and TryStrToInt(Trim(ParamStr(I + 1)), IdleOverrideSec) then
        Inc(I);
    end
    else if Pos('--screensaver-idle=', LowArg) = 1 then
    begin
      WantIdle := True;
      ValStr := Copy(Arg, Length('--screensaver-idle=') + 1, Length(Arg));
      TryStrToInt(Trim(ValStr), IdleOverrideSec);
    end
    else if (LowArg = '-window-id') or (LowArg = '--window-id') then
    begin
      WantRun := True;
      if (I < ParamCount) and TryParseXid(ParamStr(I + 1), HostXid) then
        Inc(I);
    end
    else if (Pos('-window-id=', LowArg) = 1) then
    begin
      WantRun := True;
      TryParseXid(Copy(Arg, Length('-window-id=') + 1, Length(Arg)), HostXid);
    end
    else if (Pos('--window-id=', LowArg) = 1) then
    begin
      WantRun := True;
      TryParseXid(Copy(Arg, Length('--window-id=') + 1, Length(Arg)), HostXid);
    end;

    Inc(I);
  end;

  if WantConfig then
  begin
    ShowLinuxScreensaverConfigDialog(nil);
    Exit(True);
  end;

  if WantIdle then
  begin
    RunLinuxScreensaverIdleWatcher(IdleOverrideSec);
    Exit(True);
  end;

  if WantRun then
  begin
    if HostXid <> 0 then
      RunX11EmbeddedScreensaver(HostXid)
    else
    begin
      Runner := TLinuxFullscreenScreensaver.Create;
      try
        Runner.Run;
      finally
        Runner.Free;
      end;
    end;
    Exit(True);
  end;
end;
{$ENDIF}

end.
