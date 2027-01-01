unit uWinWallpaper;

{$mode objfpc}{$H+}

interface

{$IFDEF WINDOWS}
uses
  Windows, SysUtils, GL, GLExt;

function InitWindowsWorkerWSurface(out AWidth, AHeight: Integer): Boolean;
function GetWindowsSurfaceSize(out AWidth, AHeight: Integer): Boolean;
function GetWinWallpaperLastError: string;
function GetWinWallpaperModeInfo: string;
function ConsumeWindowsRedrawFlag: Boolean;
function EnsureWindowsGLCurrent: Boolean;
procedure SwapWindowsGLBuffers;
procedure SetWindowsWallpaperPreviewForeground(AForeground: Boolean);
function PlatformPollEvents: Boolean;
procedure ShutdownWindowsWorkerW;
{$ENDIF}

implementation

{$IFDEF WINDOWS}
const
  WM_SPAWN_WORKER = $052C;
  WALL_WS_EX_TRANSPARENT = $00000020;
  WALL_WS_EX_LAYERED = $00080000;
  WALL_WS_EX_NOREDIRECTIONBITMAP = $00200000;
  WALL_LWA_ALPHA = $00000002;
  WALL_PFD_SUPPORT_COMPOSITION = $00008000;
  WALL_DWMWA_TRANSITIONS_FORCEDISABLED = 3;
  WALL_DWMWA_EXCLUDED_FROM_PEEK = 12;
  WALL_SPI_GETSCREENSAVERRUNNING = $0072;
  WALL_WM_SETTINGCHANGE = $001A;
  WALL_WM_DISPLAYCHANGE = $007E;
  WALL_WM_POWERBROADCAST = $0218;
  WALL_WM_WTSSESSION_CHANGE = $02B1;
  WALL_WM_DWMCOMPOSITIONCHANGED = $031E;
  WALL_WTS_CONSOLE_CONNECT = 1;
  WALL_WTS_REMOTE_CONNECT = 3;
  WALL_WTS_SESSION_LOCK = 7;
  WALL_WTS_SESSION_UNLOCK = 8;
  WALL_NOTIFY_FOR_THIS_SESSION = 0;
  WALL_SWP_ASYNCWINDOWPOS = $4000;
  WALL_RDW_INVALIDATE = $0001;
  WALL_RDW_ERASE = $0004;
  WALL_RDW_ALLCHILDREN = $0080;
  WALL_PBT_APMRESUMECRITICAL = $0006;
  WALL_PBT_APMRESUMESUSPEND = $0007;
  WALL_PBT_APMRESUMEAUTOMATIC = $0012;
  WGL_CONTEXT_MAJOR_VERSION_ARB = $2091;
  WGL_CONTEXT_MINOR_VERSION_ARB = $2092;
  WGL_CONTEXT_PROFILE_MASK_ARB  = $9126;
  WGL_CONTEXT_CORE_PROFILE_BIT_ARB = $00000001;

type
  TwglCreateContextAttribsARB = function(hDC: HDC; hShareContext: HGLRC;
    attribList: PInteger): HGLRC; stdcall;
  TwglSwapIntervalEXT = function(interval: Integer): BOOL; stdcall;
  TSetLayeredWindowAttributesFn = function(hwnd: HWND; crKey: COLORREF;
    bAlpha: Byte; dwFlags: DWORD): BOOL; stdcall;
  TDwmSetWindowAttributeFn = function(hwnd: HWND; dwAttribute: DWORD;
    pvAttribute: Pointer; cbAttribute: DWORD): HRESULT; stdcall;
  TWTSRegisterSessionNotificationFn = function(hWnd: HWND; dwFlags: DWORD): BOOL; stdcall;
  TWTSUnRegisterSessionNotificationFn = function(hWnd: HWND): BOOL; stdcall;
  TOpenInputDesktopFn = function(dwFlags: DWORD; fInherit: BOOL; dwDesiredAccess: DWORD): THandle; stdcall;
  TCloseDesktopFn = function(hDesktop: THandle): BOOL; stdcall;
  TwglGetCurrentContextFn = function: HGLRC; stdcall;

var
  GProgmanWnd: HWND = 0;
  GProgmanPid: DWORD = 0;
  GWorkerW: HWND = 0;
  GShellParent: HWND = 0;
  GShellView: HWND = 0;
  GHostWnd: HWND = 0;
  GEventWnd: HWND = 0;
  GWtsModule: HMODULE = 0;
  GWtsLoadedHere: Boolean = False;
  GWtsRegistered: Boolean = False;
  GTaskbarCreatedMsg: UINT = 0;
  GHDC: HDC = 0;
  GHRC: HGLRC = 0;
  GGLModule: HMODULE = 0;
  GLastError: string = '';
  GModeInfo: string = '';
  GIsRaisedDesktop: Boolean = False;
  GUseLayered: Boolean = True;
  GNeedsRedraw: LongInt = 0;
  GForceZOrderRepair: LongInt = 0;
  GPrevLocX: Integer = 0;
  GPrevLocY: Integer = 0;
  GPrevW: Integer = 0;
  GPrevH: Integer = 0;
  GHostParent: HWND = 0;
  GAttachBehindShellView: Boolean = False;
  GPreviewForeground: Boolean = False;
  GWasScreensaverRunning: Boolean = False;
  GSessionLocked: Boolean = False;
  GSurfaceLost: Boolean = False;
  GSwapFailCount: Integer = 0;
  GLastScrCheckTick: QWord = 0;
  GLastHierarchyCheckTick: QWord = 0;
  GPostResumeChecksLeft: Integer = 0;
  GNextPostResumeCheckTick: QWord = 0;
  // Scratch state used only during EnumWindows desktop hierarchy discovery
  GEnumProgmanWnd: HWND = 0;
  GEnumProgmanPid: DWORD = 0;
  GEnumShellParent: HWND = 0;
  GEnumShellView: HWND = 0;
  GEnumWorkerW: HWND = 0;

function GetWinWallpaperLastError: string;
begin
  Result := GLastError;
end;

function GetWinWallpaperModeInfo: string;
begin
  Result := GModeInfo;
end;

function ConsumeWindowsRedrawFlag: Boolean;
begin
  Result := InterlockedExchange(GNeedsRedraw, 0) <> 0;
end;

procedure SchedulePostResumeRepair;
begin
  InterlockedExchange(GForceZOrderRepair, 1);
  GPostResumeChecksLeft := 4;
  GNextPostResumeCheckTick := GetTickCount64 + 350;
  InterlockedExchange(GNeedsRedraw, 1);
end;

function IsInputDesktopAccessible: Boolean;
const
  WALL_DESKTOP_READOBJECTS = $0001;
var
  UserMod: HMODULE;
  OpenDeskFn: TOpenInputDesktopFn;
  CloseDeskFn: TCloseDesktopFn;
  Desk: THandle;
begin
  Result := True;
  UserMod := GetModuleHandle('user32.dll');
  if UserMod = 0 then Exit;
  Pointer(OpenDeskFn) := GetProcAddress(UserMod, 'OpenInputDesktop');
  Pointer(CloseDeskFn) := GetProcAddress(UserMod, 'CloseDesktop');
  if (not Assigned(OpenDeskFn)) or (not Assigned(CloseDeskFn)) then Exit;
  Desk := OpenDeskFn(0, False, WALL_DESKTOP_READOBJECTS);
  if Desk <> 0 then
  begin
    CloseDeskFn(Desk);
    Result := True;
  end
  else
    Result := False;
end;

procedure MarkSurfaceLost(const Reason: string);
begin
  if Reason <> '' then
    GLastError := Reason;
  GSurfaceLost := True;
end;

procedure ApplyLayeredOpaqueAttr(Wnd: HWND);
var
  UserMod: HMODULE;
  SetLayeredFn: TSetLayeredWindowAttributesFn;
begin
  if Wnd = 0 then Exit;
  UserMod := GetModuleHandle('user32.dll');
  if UserMod = 0 then Exit;
  Pointer(SetLayeredFn) := GetProcAddress(UserMod, 'SetLayeredWindowAttributes');
  if Assigned(SetLayeredFn) then
    SetLayeredFn(Wnd, 0, 255, WALL_LWA_ALPHA);
end;

procedure ApplyDwmBackgroundHints(Wnd: HWND);
var
  DwmMod: HMODULE;
  LoadedHere: Boolean;
  DwmSetAttrFn: TDwmSetWindowAttributeFn;
  FlagVal: BOOL;
begin
  if Wnd = 0 then Exit;
  LoadedHere := False;
  DwmMod := GetModuleHandle('dwmapi.dll');
  if DwmMod = 0 then
  begin
    DwmMod := LoadLibrary('dwmapi.dll');
    LoadedHere := DwmMod <> 0;
  end;
  if DwmMod = 0 then Exit;
  try
    Pointer(DwmSetAttrFn) := GetProcAddress(DwmMod, 'DwmSetWindowAttribute');
    if Assigned(DwmSetAttrFn) then
    begin
      FlagVal := True;
      DwmSetAttrFn(Wnd, WALL_DWMWA_TRANSITIONS_FORCEDISABLED, @FlagVal, SizeOf(FlagVal));
      DwmSetAttrFn(Wnd, WALL_DWMWA_EXCLUDED_FROM_PEEK, @FlagVal, SizeOf(FlagVal));
    end;
  finally
    if LoadedHere then
      FreeLibrary(DwmMod);
  end;
end;

procedure RegisterSessionWatcher;
var
  RegFn: TWTSRegisterSessionNotificationFn;
begin
  if (GEventWnd = 0) or GWtsRegistered then Exit;
  GWtsLoadedHere := False;
  GWtsModule := GetModuleHandle('wtsapi32.dll');
  if GWtsModule = 0 then
  begin
    GWtsModule := LoadLibrary('wtsapi32.dll');
    GWtsLoadedHere := GWtsModule <> 0;
  end;
  if GWtsModule = 0 then Exit;
  Pointer(RegFn) := GetProcAddress(GWtsModule, 'WTSRegisterSessionNotification');
  if Assigned(RegFn) then
    GWtsRegistered := RegFn(GEventWnd, WALL_NOTIFY_FOR_THIS_SESSION);
end;

procedure UnregisterSessionWatcher;
var
  UnregFn: TWTSUnRegisterSessionNotificationFn;
begin
  if GWtsRegistered and (GWtsModule <> 0) and (GEventWnd <> 0) then
  begin
    Pointer(UnregFn) := GetProcAddress(GWtsModule, 'WTSUnRegisterSessionNotification');
    if Assigned(UnregFn) then
      UnregFn(GEventWnd);
  end;
  GWtsRegistered := False;
  if GWtsLoadedHere and (GWtsModule <> 0) then
    FreeLibrary(GWtsModule);
  GWtsModule := 0;
  GWtsLoadedHere := False;
end;

function EnumWindowsProc(Wnd: HWND; lParam: LPARAM): BOOL; stdcall;
var
  SV, Sibling: HWND;
  SibPid: DWORD;
  R: TRect;
begin
  SV := FindWindowEx(Wnd, 0, 'SHELLDLL_DefView', nil);
  if SV <> 0 then
  begin
    GEnumShellParent := Wnd;
    GEnumShellView := SV;
    Sibling := FindWindowEx(0, Wnd, 'WorkerW', nil);
    while Sibling <> 0 do
    begin
      SibPid := 0;
      if (Sibling <> Wnd) and (Sibling <> GEnumProgmanWnd) and IsWindow(Sibling) then
      begin
        GetWindowThreadProcessId(Sibling, @SibPid);
        if ((GEnumProgmanPid = 0) or (SibPid = GEnumProgmanPid)) and
           GetWindowRect(Sibling, R) and
           ((R.Right - R.Left) >= 320) and ((R.Bottom - R.Top) >= 200) then
        begin
          GEnumWorkerW := Sibling;
          Exit(False);
        end;
      end;
      Sibling := FindWindowEx(0, Sibling, 'WorkerW', nil);
    end;
  end;
  Result := True;
end;

function ResolveCurrentShellHierarchy(AllowSpawnWorker: Boolean;
  out NewProgman, NewHostParent, NewWorkerW, NewShellParent, NewShellView: HWND;
  out NewAttachBehindShell, NewIsRaised: Boolean;
  out ModeTag: string): Boolean;
var
  Progman, ChildWorker, ShellInProgman: HWND;
  ProgmanPid: DWORD;
  ProgmanExStyle: DWORD;
  DummyRes: DWORD_PTR;
  Retry: Integer;
begin
  Result := False;
  NewProgman := 0;
  NewHostParent := 0;
  NewWorkerW := 0;
  NewShellParent := 0;
  NewShellView := 0;
  NewAttachBehindShell := False;
  NewIsRaised := False;
  ModeTag := 'WorkerW Classic (Layered)';

  Progman := FindWindow('Progman', nil);
  if (Progman = 0) or (not IsWindow(Progman)) then Exit;

  ProgmanPid := 0;
  GetWindowThreadProcessId(Progman, @ProgmanPid);
  NewProgman := Progman;

  if AllowSpawnWorker then
    SendMessageTimeout(Progman, WM_SPAWN_WORKER, $000D, $0001, SMTO_NORMAL, 1000, @DummyRes);

  ProgmanExStyle := DWORD(GetWindowLong(Progman, GWL_EXSTYLE));
  ShellInProgman := FindWindowEx(Progman, 0, 'SHELLDLL_DefView', nil);
  ChildWorker := FindWindowEx(Progman, 0, 'WorkerW', nil);
  NewIsRaised := (ProgmanExStyle and WALL_WS_EX_NOREDIRECTIONBITMAP) <> 0;

  if NewIsRaised and (ShellInProgman <> 0) then
  begin
    // Windows 11 24H2+ Raised Desktop: Progman owns WS_EX_NOREDIRECTIONBITMAP,
    // SHELLDLL_DefView, and a child WorkerW rendering the system wallpaper.
    NewHostParent := Progman;
    NewWorkerW := Progman;
    NewShellParent := Progman;
    NewShellView := ShellInProgman;
    NewAttachBehindShell := True;
    ModeTag := 'Progman Raised (NoRedir+Layered)';
    Exit(True);
  end;

  GEnumProgmanWnd := Progman;
  GEnumProgmanPid := ProgmanPid;
  GEnumShellParent := 0;
  GEnumShellView := 0;
  GEnumWorkerW := 0;
  EnumWindows(@EnumWindowsProc, 0);

  if (GEnumWorkerW = 0) and AllowSpawnWorker then
  begin
    SendMessageTimeout(Progman, WM_SPAWN_WORKER, 0, 0, SMTO_NORMAL, 1000, @DummyRes);
    for Retry := 0 to 3 do
    begin
      GEnumShellParent := 0;
      GEnumShellView := 0;
      GEnumWorkerW := 0;
      EnumWindows(@EnumWindowsProc, 0);
      if GEnumWorkerW <> 0 then Break;
      Sleep(50);
    end;
  end;

  if (GEnumWorkerW <> 0) and (GEnumShellParent <> 0) and (GEnumShellView <> 0) then
  begin
    // Classic Windows 10 / 11 sibling WorkerW behind SHELLDLL_DefView
    NewHostParent := GEnumWorkerW;
    NewWorkerW := GEnumWorkerW;
    NewShellParent := GEnumShellParent;
    NewShellView := GEnumShellView;
    NewAttachBehindShell := False;
    ModeTag := 'WorkerW Classic (Layered)';
    Exit(True);
  end;

  // Fallback: attach directly inside Progman immediately behind SHELLDLL_DefView
  ShellInProgman := FindWindowEx(Progman, 0, 'SHELLDLL_DefView', nil);
  ChildWorker := FindWindowEx(Progman, 0, 'WorkerW', nil);
  if (GEnumShellParent = Progman) and (GEnumShellView <> 0) then
  begin
    NewHostParent := Progman;
    NewWorkerW := Progman;
    NewShellParent := Progman;
    NewShellView := GEnumShellView;
    NewAttachBehindShell := True;
    ModeTag := 'Progman Layered';
    Exit(True);
  end;
  if ShellInProgman <> 0 then
  begin
    NewHostParent := Progman;
    NewWorkerW := Progman;
    NewShellParent := Progman;
    NewShellView := ShellInProgman;
    NewAttachBehindShell := True;
    ModeTag := 'Progman Layered';
    Exit(True);
  end;
  if ChildWorker <> 0 then
  begin
    NewHostParent := ChildWorker;
    NewWorkerW := ChildWorker;
    NewShellParent := GEnumShellParent;
    NewShellView := GEnumShellView;
    NewAttachBehindShell := False;
    ModeTag := 'Progman Child WorkerW (Layered)';
    Exit(True);
  end;
end;

function EventWndProc(Wnd: HWND; Msg: UINT; wParam: WPARAM; lParam: LPARAM): LRESULT; stdcall;
begin
  if (GTaskbarCreatedMsg <> 0) and (Msg = GTaskbarCreatedMsg) then
  begin
    // Explorer restarted and replaced Progman/WorkerW — trigger clean surface recreation
    MarkSurfaceLost('Explorer restarted (TaskbarCreated) — recreating desktop OpenGL surface');
    Exit(0);
  end;

  case Msg of
    WALL_WM_WTSSESSION_CHANGE:
      begin
        case wParam of
          WALL_WTS_SESSION_LOCK:
            GSessionLocked := True;
          WALL_WTS_SESSION_UNLOCK,
          WALL_WTS_CONSOLE_CONNECT,
          WALL_WTS_REMOTE_CONNECT:
            begin
              GSessionLocked := False;
              SchedulePostResumeRepair;
            end;
        end;
        Exit(0);
      end;
    WALL_WM_POWERBROADCAST:
      begin
        case wParam of
          WALL_PBT_APMRESUMECRITICAL,
          WALL_PBT_APMRESUMESUSPEND,
          WALL_PBT_APMRESUMEAUTOMATIC:
            begin
              if GSessionLocked and IsInputDesktopAccessible then
                GSessionLocked := False;
              SchedulePostResumeRepair;
            end;
        end;
      end;
    WALL_WM_DWMCOMPOSITIONCHANGED:
      begin
        MarkSurfaceLost('DWM composition reset — recreating desktop OpenGL surface');
      end;
    WALL_WM_DISPLAYCHANGE,
    WALL_WM_SETTINGCHANGE:
      begin
        SchedulePostResumeRepair;
      end;
  end;
  Result := DefWindowProc(Wnd, Msg, wParam, lParam);
end;

procedure CreateEventListenerWindow;
var
  WC: WNDCLASSEX;
begin
  if GEventWnd <> 0 then Exit;
  GTaskbarCreatedMsg := RegisterWindowMessage('TaskbarCreated');
  FillChar(WC, SizeOf(WC), 0);
  WC.cbSize := SizeOf(WC);
  WC.lpfnWndProc := @EventWndProc;
  WC.hInstance := HInstance;
  WC.lpszClassName := 'WallCycle_WinEventListener';
  RegisterClassEx(WC);

  // Hidden top-level window on the live wallpaper thread so Windows delivers
  // broadcast messages (WM_WTSSESSION_CHANGE, WM_DISPLAYCHANGE, WM_POWERBROADCAST).
  GEventWnd := CreateWindowEx(
    WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE,
    'WallCycle_WinEventListener',
    'WallCycleEvt',
    WS_OVERLAPPED,
    0, 0, 0, 0,
    0, 0, HInstance, nil
  );
  if GEventWnd <> 0 then
    RegisterSessionWatcher;
end;

procedure DestroyEventListenerWindow;
begin
  UnregisterSessionWatcher;
  if (GEventWnd <> 0) and IsWindow(GEventWnd) then
    DestroyWindow(GEventWnd);
  GEventWnd := 0;
end;

function WndProc(Wnd: HWND; Msg: UINT; wParam: WPARAM; lParam: LPARAM): LRESULT; stdcall;
begin
  case Msg of
    WM_ERASEBKGND: Exit(1);
    WM_PAINT:
      begin
        ValidateRect(Wnd, nil);
        InterlockedExchange(GNeedsRedraw, 1);
        Exit(0);
      end;
    WM_WINDOWPOSCHANGED:
      begin
        InterlockedExchange(GNeedsRedraw, 1);
      end;
    WM_MOUSEACTIVATE: Exit(3); // MA_NOACTIVATE
    WM_NCHITTEST: Exit(-1);    // HTTRANSPARENT
    WM_DESTROY:
      begin
        PostQuitMessage(0);
        Exit(0);
      end;
  end;
  Result := DefWindowProc(Wnd, Msg, wParam, lParam);
end;

function ResolveWinGLProc(const AName: PChar): Pointer;
var
  P: Pointer;
begin
  P := wglGetProcAddress(AName);
  // Per Microsoft WGL spec, invalid proc addresses can be 0, 1, 2, 3, or -1
  if (P = nil) or (PtrUInt(P) <= 3) or (PtrInt(P) = -1) then
  begin
    if GGLModule = 0 then
      GGLModule := GetModuleHandle('opengl32.dll');
    if GGLModule <> 0 then
      P := GetProcAddress(GGLModule, AName)
    else
      P := nil;
  end;
  Result := P;
end;

procedure ResolveRequiredGL33Procs;
begin
  Load_GL_version_3_3();
  if Pointer(glCreateShader) = nil then Pointer(glCreateShader) := ResolveWinGLProc('glCreateShader');
  if Pointer(glShaderSource) = nil then Pointer(glShaderSource) := ResolveWinGLProc('glShaderSource');
  if Pointer(glCompileShader) = nil then Pointer(glCompileShader) := ResolveWinGLProc('glCompileShader');
  if Pointer(glGetShaderiv) = nil then Pointer(glGetShaderiv) := ResolveWinGLProc('glGetShaderiv');
  if Pointer(glGetShaderInfoLog) = nil then Pointer(glGetShaderInfoLog) := ResolveWinGLProc('glGetShaderInfoLog');
  if Pointer(glDeleteShader) = nil then Pointer(glDeleteShader) := ResolveWinGLProc('glDeleteShader');
  if Pointer(glCreateProgram) = nil then Pointer(glCreateProgram) := ResolveWinGLProc('glCreateProgram');
  if Pointer(glAttachShader) = nil then Pointer(glAttachShader) := ResolveWinGLProc('glAttachShader');
  if Pointer(glLinkProgram) = nil then Pointer(glLinkProgram) := ResolveWinGLProc('glLinkProgram');
  if Pointer(glGetProgramiv) = nil then Pointer(glGetProgramiv) := ResolveWinGLProc('glGetProgramiv');
  if Pointer(glGetProgramInfoLog) = nil then Pointer(glGetProgramInfoLog) := ResolveWinGLProc('glGetProgramInfoLog');
  if Pointer(glDeleteProgram) = nil then Pointer(glDeleteProgram) := ResolveWinGLProc('glDeleteProgram');
  if Pointer(glUseProgram) = nil then Pointer(glUseProgram) := ResolveWinGLProc('glUseProgram');
  if Pointer(glGetUniformLocation) = nil then Pointer(glGetUniformLocation) := ResolveWinGLProc('glGetUniformLocation');
  if Pointer(glUniform1i) = nil then Pointer(glUniform1i) := ResolveWinGLProc('glUniform1i');
  if Pointer(glUniform1f) = nil then Pointer(glUniform1f) := ResolveWinGLProc('glUniform1f');
  if Pointer(glUniform2f) = nil then Pointer(glUniform2f) := ResolveWinGLProc('glUniform2f');
  if Pointer(glActiveTexture) = nil then Pointer(glActiveTexture) := ResolveWinGLProc('glActiveTexture');
  if Pointer(glGenVertexArrays) = nil then Pointer(glGenVertexArrays) := ResolveWinGLProc('glGenVertexArrays');
  if Pointer(glBindVertexArray) = nil then Pointer(glBindVertexArray) := ResolveWinGLProc('glBindVertexArray');
  if Pointer(glDeleteVertexArrays) = nil then Pointer(glDeleteVertexArrays) := ResolveWinGLProc('glDeleteVertexArrays');
  if Pointer(glGenBuffers) = nil then Pointer(glGenBuffers) := ResolveWinGLProc('glGenBuffers');
  if Pointer(glBindBuffer) = nil then Pointer(glBindBuffer) := ResolveWinGLProc('glBindBuffer');
  if Pointer(glBufferData) = nil then Pointer(glBufferData) := ResolveWinGLProc('glBufferData');
  if Pointer(glDeleteBuffers) = nil then Pointer(glDeleteBuffers) := ResolveWinGLProc('glDeleteBuffers');
  if Pointer(glEnableVertexAttribArray) = nil then Pointer(glEnableVertexAttribArray) := ResolveWinGLProc('glEnableVertexAttribArray');
  if Pointer(glVertexAttribPointer) = nil then Pointer(glVertexAttribPointer) := ResolveWinGLProc('glVertexAttribPointer');
end;

function ComputeHostBounds(out LocX, LocY, W, H: Integer): Boolean;
var
  VirtX, VirtY: Integer;
  Pt: TPoint;
  ParentTarget: HWND;
begin
  VirtX := GetSystemMetrics(SM_XVIRTUALSCREEN);
  VirtY := GetSystemMetrics(SM_YVIRTUALSCREEN);
  W := GetSystemMetrics(SM_CXVIRTUALSCREEN);
  H := GetSystemMetrics(SM_CYVIRTUALSCREEN);
  if W <= 0 then
  begin
    VirtX := 0;
    VirtY := 0;
    W := GetSystemMetrics(SM_CXSCREEN);
  end;
  if H <= 0 then
    H := GetSystemMetrics(SM_CYSCREEN);
  if W <= 0 then W := 1920;
  if H <= 0 then H := 1080;

  // Keep height 1px shy of exact full virtual/monitor bounds (tucked behind
  // taskbar) so WDDM OpenGL drivers NEVER promote SwapBuffers to DirectFlip /
  // Independent Flip / MPO over Shell_TrayWnd when all windows are minimized.
  if H > 200 then
    Dec(H);

  if GHostWnd <> 0 then
    ParentTarget := GetParent(GHostWnd)
  else
    ParentTarget := GWorkerW;

  Pt.X := VirtX;
  Pt.Y := VirtY;
  if ParentTarget <> 0 then
    ScreenToClient(ParentTarget, Pt);
  LocX := Pt.X;
  LocY := Pt.Y;
  Result := (W > 0) and (H > 0);
end;

function IsWindowAboveInZOrder(TargetWnd, RefWnd: HWND): Boolean;
var
  Cur: HWND;
  Steps: Integer;
begin
  Result := False;
  if (TargetWnd = 0) or (RefWnd = 0) or (TargetWnd = RefWnd) then Exit;
  Cur := GetWindow(RefWnd, GW_HWNDPREV);
  Steps := 0;
  while (Cur <> 0) and (Steps < 2048) do
  begin
    if Cur = TargetWnd then
      Exit(True);
    Cur := GetWindow(Cur, GW_HWNDPREV);
    Inc(Steps);
  end;
end;

procedure UpdateScreensaverState;
var
  NowTick: QWord;
  ScrRunning: BOOL;
begin
  NowTick := GetTickCount64;
  if (NowTick - GLastScrCheckTick) < 350 then Exit;
  GLastScrCheckTick := NowTick;

  // Self-heal missed WTS_SESSION_UNLOCK notifications (common after Modern Standby / sleep):
  // if the interactive input desktop is accessible again, clear GSessionLocked immediately.
  if GSessionLocked and IsInputDesktopAccessible then
  begin
    GSessionLocked := False;
    SchedulePostResumeRepair;
  end;

  ScrRunning := False;
  if SystemParametersInfo(WALL_SPI_GETSCREENSAVERRUNNING, 0, @ScrRunning, 0) then
  begin
    if ScrRunning then
      GWasScreensaverRunning := True
    else if GWasScreensaverRunning then
    begin
      GWasScreensaverRunning := False;
      SchedulePostResumeRepair;
    end;
  end;
end;

function InitWindowsWorkerWSurface(out AWidth, AHeight: Integer): Boolean;
var
  Progman, HostParent, InsertAfterWnd: HWND;
  ExStyle: DWORD;
  WC: WNDCLASSEX;
  PFD: PIXELFORMATDESCRIPTOR;
  PixFmt, LocX, LocY: Integer;
  TempRC, CoreRC: HGLRC;
  CreateAttribs: TwglCreateContextAttribsARB;
  SwapInt: TwglSwapIntervalEXT;
  Attribs: array[0..6] of Integer;
  AttachBehindShellView, UseLayered, PixOk: Boolean;
  RendererPtr: PAnsiChar;
  RendererStr, ModeTag: string;
begin
  Result := False;
  GLastError := '';
  GModeInfo := '';
  GIsRaisedDesktop := False;
  GUseLayered := True;
  GProgmanWnd := 0;
  GProgmanPid := 0;
  GWorkerW := 0;
  GShellParent := 0;
  GShellView := 0;
  GHostWnd := 0;
  GHDC := 0;
  GHRC := 0;
  GPrevLocX := 0;
  GPrevLocY := 0;
  GPrevW := 0;
  GPrevH := 0;
  GWasScreensaverRunning := False;
  GSessionLocked := False;
  GSurfaceLost := False;
  GSwapFailCount := 0;
  GForceZOrderRepair := 0;
  GPostResumeChecksLeft := 0;
  GLastScrCheckTick := 0;
  GLastHierarchyCheckTick := GetTickCount64;

  if not ResolveCurrentShellHierarchy(True, Progman, HostParent, GWorkerW,
    GShellParent, GShellView, AttachBehindShellView, GIsRaisedDesktop, ModeTag) then
  begin
    GLastError := 'WorkerW / Progman SHELLDLL_DefView hierarchy not found';
    Exit;
  end;

  GProgmanWnd := Progman;
  GetWindowThreadProcessId(Progman, @GProgmanPid);

  InsertAfterWnd := 0;
  if AttachBehindShellView and (GShellView <> 0) then
    InsertAfterWnd := GShellView
  else if (HostParent <> 0) and (HostParent <> Progman) then
    ShowWindow(HostParent, SW_SHOWNA);

  // Always request WS_EX_LAYERED on Windows 8/10/11 child surfaces so DWM keeps
  // the OpenGL swapchain inside desktop composition instead of DirectFlip bypass.
  UseLayered := True;

  ComputeHostBounds(LocX, LocY, AWidth, AHeight);

  FillChar(WC, SizeOf(WC), 0);
  WC.cbSize := SizeOf(WC);
  WC.style := CS_OWNDC;
  WC.lpfnWndProc := @WndProc;
  WC.hInstance := HInstance;
  WC.hbrBackground := 0;
  WC.lpszClassName := 'WallCycle_GLWorkerSurface';
  RegisterClassEx(WC);

  ExStyle := WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW or WALL_WS_EX_TRANSPARENT or WALL_WS_EX_LAYERED;
  GHostWnd := CreateWindowEx(
    ExStyle,
    'WallCycle_GLWorkerSurface',
    'WallCycleGL',
    WS_CHILD or WS_VISIBLE or WS_CLIPSIBLINGS or WS_CLIPCHILDREN,
    LocX, LocY, AWidth, AHeight,
    HostParent, 0, HInstance, nil
  );
  if GHostWnd = 0 then
  begin
    // Legacy Windows 7 fallback where WS_EX_LAYERED is disallowed on WS_CHILD
    UseLayered := False;
    ExStyle := WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW or WALL_WS_EX_TRANSPARENT;
    GHostWnd := CreateWindowEx(
      ExStyle,
      'WallCycle_GLWorkerSurface',
      'WallCycleGL',
      WS_CHILD or WS_VISIBLE or WS_CLIPSIBLINGS or WS_CLIPCHILDREN,
      LocX, LocY, AWidth, AHeight,
      HostParent, 0, HInstance, nil
    );
  end;
  if GHostWnd = 0 then
  begin
    GLastError := 'CreateWindowEx child of desktop layer failed (Err=' + IntToStr(GetLastError) + ')';
    Exit;
  end;

  GUseLayered := UseLayered;
  if UseLayered then
    ApplyLayeredOpaqueAttr(GHostWnd);
  ApplyDwmBackgroundHints(GHostWnd);
  CreateEventListenerWindow;

  GHostParent := HostParent;
  GAttachBehindShellView := AttachBehindShellView;
  GPreviewForeground := False;

  ComputeHostBounds(LocX, LocY, AWidth, AHeight);
  GPrevLocX := LocX;
  GPrevLocY := LocY;
  GPrevW := AWidth;
  GPrevH := AHeight;

  if AttachBehindShellView and (InsertAfterWnd <> 0) then
  begin
    SetWindowPos(GHostWnd, InsertAfterWnd, LocX, LocY, AWidth, AHeight,
      SWP_NOACTIVATE or SWP_NOOWNERZORDER or SWP_SHOWWINDOW);
    SetWindowPos(InsertAfterWnd, HWND_TOP, 0, 0, 0, 0,
      SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER or WALL_SWP_ASYNCWINDOWPOS);
  end
  else
  begin
    if (GWorkerW <> 0) and (GShellParent <> 0) and (GWorkerW <> GShellParent) and
       (GetParent(GWorkerW) = 0) and IsWindowAboveInZOrder(GWorkerW, GShellParent) then
      SetWindowPos(GWorkerW, GShellParent, 0, 0, 0, 0,
        SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER or SWP_SHOWWINDOW or WALL_SWP_ASYNCWINDOWPOS);
    SetWindowPos(GHostWnd, HWND_BOTTOM, LocX, LocY, AWidth, AHeight,
      SWP_NOACTIVATE or SWP_NOOWNERZORDER or SWP_SHOWWINDOW);
  end;

  GHDC := GetDC(GHostWnd);
  FillChar(PFD, SizeOf(PFD), 0);
  PFD.nSize := SizeOf(PFD);
  PFD.nVersion := 1;
  PFD.dwFlags := PFD_DRAW_TO_WINDOW or PFD_SUPPORT_OPENGL or PFD_DOUBLEBUFFER or WALL_PFD_SUPPORT_COMPOSITION;
  PFD.iPixelType := PFD_TYPE_RGBA;
  PFD.cColorBits := 32;
  PFD.cAlphaBits := 8;
  PFD.iLayerType := PFD_MAIN_PLANE;

  PixFmt := ChoosePixelFormat(GHDC, @PFD);
  PixOk := (PixFmt <> 0) and SetPixelFormat(GHDC, PixFmt, @PFD);
  if not PixOk then
  begin
    // Fallback without PFD_SUPPORT_COMPOSITION for legacy software/VM drivers
    PFD.dwFlags := PFD_DRAW_TO_WINDOW or PFD_SUPPORT_OPENGL or PFD_DOUBLEBUFFER;
    PixFmt := ChoosePixelFormat(GHDC, @PFD);
    PixOk := (PixFmt <> 0) and SetPixelFormat(GHDC, PixFmt, @PFD);
  end;
  if not PixOk then
  begin
    GLastError := 'ChoosePixelFormat / SetPixelFormat failed';
    ShutdownWindowsWorkerW;
    Exit;
  end;

  TempRC := wglCreateContext(GHDC);
  if (TempRC = 0) or (not wglMakeCurrent(GHDC, TempRC)) then
  begin
    GLastError := 'wglCreateContext / wglMakeCurrent failed';
    if TempRC <> 0 then wglDeleteContext(TempRC);
    ShutdownWindowsWorkerW;
    Exit;
  end;

  GHRC := TempRC;
  Pointer(CreateAttribs) := wglGetProcAddress('wglCreateContextAttribsARB');
  if (Pointer(CreateAttribs) <> nil) and
     (PtrUInt(Pointer(CreateAttribs)) <> 1) and
     (PtrUInt(Pointer(CreateAttribs)) <> 2) and
     (PtrUInt(Pointer(CreateAttribs)) <> 3) and
     (PtrUInt(Pointer(CreateAttribs)) <> PtrUInt(-1)) then
  begin
    Attribs[0] := WGL_CONTEXT_MAJOR_VERSION_ARB; Attribs[1] := 3;
    Attribs[2] := WGL_CONTEXT_MINOR_VERSION_ARB; Attribs[3] := 3;
    Attribs[4] := WGL_CONTEXT_PROFILE_MASK_ARB;  Attribs[5] := WGL_CONTEXT_CORE_PROFILE_BIT_ARB;
    Attribs[6] := 0;
    CoreRC := CreateAttribs(GHDC, 0, @Attribs[0]);
    if (CoreRC <> 0) and wglMakeCurrent(GHDC, CoreRC) then
    begin
      wglDeleteContext(TempRC);
      GHRC := CoreRC;
    end
    else if CoreRC <> 0 then
      wglDeleteContext(CoreRC);
  end;

  ResolveRequiredGL33Procs;
  if (Pointer(glCreateShader) = nil) or (Pointer(glCreateProgram) = nil) or
     (Pointer(glGenVertexArrays) = nil) or (Pointer(glGenBuffers) = nil) or
     (Pointer(glActiveTexture) = nil) then
  begin
    GLastError := 'OpenGL 3.3 Core entry points not available in Windows GPU driver';
    ShutdownWindowsWorkerW;
    Exit;
  end;

  RendererStr := 'OpenGL 3.3';
  RendererPtr := PAnsiChar(glGetString(GL_RENDERER));
  if RendererPtr <> nil then
    RendererStr := Trim(string(RendererPtr));
  GModeInfo := ModeTag + ' | ' + RendererStr;

  Pointer(SwapInt) := wglGetProcAddress('wglSwapIntervalEXT');
  if (Pointer(SwapInt) <> nil) and
     (PtrUInt(Pointer(SwapInt)) <> 1) and
     (PtrUInt(Pointer(SwapInt)) <> 2) and
     (PtrUInt(Pointer(SwapInt)) <> 3) and
     (PtrUInt(Pointer(SwapInt)) <> PtrUInt(-1)) then
    SwapInt(0);

  glViewport(0, 0, AWidth, AHeight);
  Result := True;
end;

function GetWindowsSurfaceSize(out AWidth, AHeight: Integer): Boolean;
var
  LocX, LocY: Integer;
  BoundsChanged, ZOrderFix, NeedShow, SameParentShell: Boolean;
  ForceRepair, PostResumeVerify, PeriodicCheck, NeedReanchor, AboveIcons, WorkerAboveIcons: Boolean;
  SwpFlags: UINT;
  CurParent, NewProgman, NewHostParent, NewWorkerW, NewShellParent, NewShellView: HWND;
  NewAttachBehind, NewIsRaised: Boolean;
  NewModeTag: string;
  NowTick: QWord;
begin
  Result := False;
  if (GHostWnd = 0) or (not IsWindow(GHostWnd)) then Exit;
  if not ComputeHostBounds(LocX, LocY, AWidth, AHeight) then Exit;
  Result := True;
  if GPreviewForeground then Exit;

  UpdateScreensaverState;
  if GWasScreensaverRunning or GSessionLocked then Exit;

  NowTick := GetTickCount64;
  ForceRepair := InterlockedExchange(GForceZOrderRepair, 0) <> 0;
  PostResumeVerify := False;
  if (not ForceRepair) and (GPostResumeChecksLeft > 0) and (NowTick >= GNextPostResumeCheckTick) then
  begin
    Dec(GPostResumeChecksLeft);
    GNextPostResumeCheckTick := NowTick + 650;
    PostResumeVerify := True;
  end;

  PeriodicCheck := ForceRepair or PostResumeVerify or ((NowTick - GLastHierarchyCheckTick) >= 750);
  NeedReanchor := False;

  if PeriodicCheck then
  begin
    GLastHierarchyCheckTick := NowTick;
    // Re-discover live Progman / WorkerW / SHELLDLL_DefView hierarchy in case
    // Explorer shuffled or recreated desktop layers during screensaver / lock screen.
    if ResolveCurrentShellHierarchy(ForceRepair or PostResumeVerify, NewProgman, NewHostParent, NewWorkerW,
      NewShellParent, NewShellView, NewAttachBehind, NewIsRaised, NewModeTag) then
    begin
      GProgmanWnd := NewProgman;
      GetWindowThreadProcessId(NewProgman, @GProgmanPid);
      GWorkerW := NewWorkerW;
      GShellParent := NewShellParent;
      GShellView := NewShellView;
      GAttachBehindShellView := NewAttachBehind;
      GIsRaisedDesktop := NewIsRaised;

      CurParent := GetParent(GHostWnd);
      if (NewHostParent <> 0) and IsWindow(NewHostParent) and (CurParent <> NewHostParent) then
      begin
        // Reparenting a CS_OWNDC + WS_EX_LAYERED OpenGL child onto a new WorkerW/Progman
        // frequently detaches DWM composition on Windows 10/11 (freezing presentation silently).
        // Trigger a clean surface + WGL context recreation instead.
        MarkSurfaceLost('Desktop host parent changed (WorkerW/Progman rebuilt) — recreating OpenGL surface');
        Exit(False);
      end
      else
        GHostParent := NewHostParent;
    end;
  end;

  CurParent := GetParent(GHostWnd);
  if (CurParent <> 0) and (CurParent <> GProgmanWnd) and
     IsWindow(CurParent) and (not IsWindowVisible(CurParent)) then
    ShowWindow(CurParent, SW_SHOWNA);
  if (GShellParent <> 0) and (CurParent = GShellParent) and
     ((GShellView = 0) or (not IsWindow(GShellView))) then
    GShellView := FindWindowEx(GShellParent, 0, 'SHELLDLL_DefView', nil);

  SameParentShell := (GShellParent <> 0) and (GShellView <> 0) and
                     IsWindow(GShellView) and (CurParent = GShellParent) and
                     (GetParent(GShellView) = CurParent);

  BoundsChanged := (LocX <> GPrevLocX) or (LocY <> GPrevLocY) or
                   (AWidth <> GPrevW) or (AHeight <> GPrevH);
  NeedShow := not IsWindowVisible(GHostWnd);

  if SameParentShell then
  begin
    AboveIcons := IsWindowAboveInZOrder(GHostWnd, GShellView);
    ZOrderFix := AboveIcons or (GetWindow(GShellView, GW_HWNDNEXT) <> GHostWnd);

    if ForceRepair or NeedReanchor or BoundsChanged or ZOrderFix or NeedShow then
    begin
      GPrevLocX := LocX;
      GPrevLocY := LocY;
      GPrevW := AWidth;
      GPrevH := AHeight;

      // On screensaver/lock resume or if DWM promoted our GL surface over desktop icons,
      // briefly hide + re-apply layered attribute and re-insert strictly behind SHELLDLL_DefView.
      if ForceRepair or NeedReanchor or AboveIcons then
      begin
        ShowWindow(GHostWnd, SW_HIDE);
        if GUseLayered then
          ApplyLayeredOpaqueAttr(GHostWnd);
      end;

      SwpFlags := SWP_NOACTIVATE or SWP_NOOWNERZORDER or SWP_SHOWWINDOW;
      if ForceRepair or NeedReanchor or AboveIcons then
        SwpFlags := SwpFlags or SWP_FRAMECHANGED;
      SetWindowPos(GHostWnd, GShellView, LocX, LocY, AWidth, AHeight, SwpFlags);

      if ForceRepair or NeedReanchor or AboveIcons then
      begin
        SetWindowPos(GShellView, HWND_TOP, 0, 0, 0, 0,
          SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER or WALL_SWP_ASYNCWINDOWPOS);
        RedrawWindow(GShellView, nil, 0, WALL_RDW_INVALIDATE or WALL_RDW_ERASE or WALL_RDW_ALLCHILDREN);
      end;
      InterlockedExchange(GNeedsRedraw, 1);
    end;
  end
  else
  begin
    WorkerAboveIcons := (GWorkerW <> 0) and (GShellParent <> 0) and
                        (GWorkerW <> GShellParent) and (GetParent(GWorkerW) = 0) and
                        IsWindow(GWorkerW) and IsWindow(GShellParent) and
                        IsWindowAboveInZOrder(GWorkerW, GShellParent);

    if ForceRepair or NeedReanchor or WorkerAboveIcons or BoundsChanged or NeedShow then
    begin
      GPrevLocX := LocX;
      GPrevLocY := LocY;
      GPrevW := AWidth;
      GPrevH := AHeight;

      if ForceRepair or NeedReanchor or WorkerAboveIcons then
      begin
        ShowWindow(GHostWnd, SW_HIDE);
        if GUseLayered then
          ApplyLayeredOpaqueAttr(GHostWnd);
      end;

      if (GWorkerW <> 0) and (GShellParent <> 0) and (GWorkerW <> GShellParent) and
         (GetParent(GWorkerW) = 0) and IsWindow(GWorkerW) and IsWindow(GShellParent) and
         (ForceRepair or NeedReanchor or WorkerAboveIcons) then
      begin
        SetWindowPos(GWorkerW, GShellParent, 0, 0, 0, 0,
          SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER or SWP_SHOWWINDOW or WALL_SWP_ASYNCWINDOWPOS);
      end;

      SwpFlags := SWP_NOACTIVATE or SWP_NOOWNERZORDER or SWP_SHOWWINDOW;
      if ForceRepair or NeedReanchor or WorkerAboveIcons then
        SwpFlags := SwpFlags or SWP_FRAMECHANGED;
      SetWindowPos(GHostWnd, HWND_BOTTOM, LocX, LocY, AWidth, AHeight, SwpFlags);

      if (ForceRepair or NeedReanchor or WorkerAboveIcons) and
         (GShellView <> 0) and IsWindow(GShellView) then
        RedrawWindow(GShellView, nil, 0, WALL_RDW_INVALIDATE or WALL_RDW_ERASE or WALL_RDW_ALLCHILDREN);

      InterlockedExchange(GNeedsRedraw, 1);
    end;
  end;
end;

function EnsureWindowsGLCurrent: Boolean;
var
  GetCurFn: TwglGetCurrentContextFn;
  CurRC: HGLRC;
begin
  Result := False;
  if GSurfaceLost or (GHDC = 0) or (GHRC = 0) or (GHostWnd = 0) or (not IsWindow(GHostWnd)) then
    Exit;

  if GGLModule = 0 then
    GGLModule := GetModuleHandle('opengl32.dll');
  CurRC := 0;
  if GGLModule <> 0 then
  begin
    Pointer(GetCurFn) := GetProcAddress(GGLModule, 'wglGetCurrentContext');
    if Assigned(GetCurFn) then
      CurRC := GetCurFn();
  end;

  if CurRC = GHRC then
    Exit(True);

  if wglMakeCurrent(GHDC, GHRC) then
    Exit(True);

  MarkSurfaceLost('wglMakeCurrent failed (Err=' + IntToStr(GetLastError) + ') — recreating OpenGL surface');
end;

procedure SwapWindowsGLBuffers;
var
  Ok: BOOL;
begin
  if GSurfaceLost or (GHDC = 0) or (GHostWnd = 0) or (not IsWindow(GHostWnd)) then Exit;
  UpdateScreensaverState;
  if GWasScreensaverRunning or GSessionLocked then Exit;

  if not EnsureWindowsGLCurrent then Exit;

  Ok := SwapBuffers(GHDC);
  if not Ok then
  begin
    // Retry once after re-binding WGL context (recovers transient mode/power transitions)
    if wglMakeCurrent(GHDC, GHRC) then
      Ok := SwapBuffers(GHDC);
  end;

  if Ok then
    GSwapFailCount := 0
  else
  begin
    Inc(GSwapFailCount);
    if GSwapFailCount >= 3 then
      MarkSurfaceLost('SwapBuffers failed repeatedly (Err=' + IntToStr(GetLastError) + ') — recreating OpenGL surface');
  end;
end;

procedure SetWindowsWallpaperPreviewForeground(AForeground: Boolean);
var
  Style: LongInt;
  VirtX, VirtY, VirtW, VirtH, LocX, LocY, W, H: Integer;
  SameParentShell: Boolean;
begin
  if (GHostWnd = 0) or (not IsWindow(GHostWnd)) then Exit;
  if AForeground = GPreviewForeground then Exit;

  if AForeground then
  begin
    GPreviewForeground := True;
    VirtX := GetSystemMetrics(SM_XVIRTUALSCREEN);
    VirtY := GetSystemMetrics(SM_YVIRTUALSCREEN);
    VirtW := GetSystemMetrics(SM_CXVIRTUALSCREEN);
    VirtH := GetSystemMetrics(SM_CYVIRTUALSCREEN);
    if VirtW <= 0 then
    begin
      VirtX := 0;
      VirtY := 0;
      VirtW := GetSystemMetrics(SM_CXSCREEN);
    end;
    if VirtH <= 0 then
      VirtH := GetSystemMetrics(SM_CYSCREEN);
    if VirtW <= 0 then VirtW := 1920;
    if VirtH <= 0 then VirtH := 1080;

    SetParent(GHostWnd, 0);
    Style := GetWindowLong(GHostWnd, GWL_STYLE);
    Style := (Style and (not LongInt(WS_CHILD))) or LongInt(WS_POPUP) or LongInt(WS_VISIBLE);
    SetWindowLong(GHostWnd, GWL_STYLE, Style);
    SetWindowPos(GHostWnd, HWND_TOPMOST, VirtX, VirtY, VirtW, VirtH,
      SWP_NOACTIVATE or SWP_FRAMECHANGED or SWP_SHOWWINDOW);
    InterlockedExchange(GNeedsRedraw, 1);
  end
  else
  begin
    GPreviewForeground := False;
    // Clear topmost extended style before re-parenting back under the desktop host
    SetWindowPos(GHostWnd, HWND_NOTOPMOST, 0, 0, 0, 0,
      SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
    Style := GetWindowLong(GHostWnd, GWL_STYLE);
    Style := (Style and (not LongInt(WS_POPUP))) or LongInt(WS_CHILD) or LongInt(WS_VISIBLE);
    SetWindowLong(GHostWnd, GWL_STYLE, Style);
    if (GHostParent <> 0) and IsWindow(GHostParent) then
      SetParent(GHostWnd, GHostParent);

    if not ComputeHostBounds(LocX, LocY, W, H) then
    begin
      LocX := GPrevLocX;
      LocY := GPrevLocY;
      W := GPrevW;
      H := GPrevH;
      if W < 1 then W := 1920;
      if H < 1 then H := 1080;
    end;
    GPrevLocX := LocX;
    GPrevLocY := LocY;
    GPrevW := W;
    GPrevH := H;

    SameParentShell := GAttachBehindShellView and (GShellParent <> 0) and
                       (GShellView <> 0) and IsWindow(GShellView) and
                       (GetParent(GHostWnd) = GShellParent);
    if SameParentShell then
    begin
      SetWindowPos(GHostWnd, GShellView, LocX, LocY, W, H,
        SWP_NOACTIVATE or SWP_NOOWNERZORDER or SWP_FRAMECHANGED or SWP_SHOWWINDOW);
      SetWindowPos(GShellView, HWND_TOP, 0, 0, 0, 0,
        SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER or WALL_SWP_ASYNCWINDOWPOS);
    end
    else
      SetWindowPos(GHostWnd, HWND_BOTTOM, LocX, LocY, W, H,
        SWP_NOACTIVATE or SWP_NOOWNERZORDER or SWP_FRAMECHANGED or SWP_SHOWWINDOW);
    SchedulePostResumeRepair;
  end;
end;

function PlatformPollEvents: Boolean;
var
  Msg: TMsg;
begin
  Result := (not GSurfaceLost) and (GHostWnd <> 0) and IsWindow(GHostWnd);
  if not Result then Exit;
  while PeekMessage(Msg, 0, 0, 0, PM_REMOVE) do
  begin
    if Msg.message = WM_QUIT then Exit(False);
    TranslateMessage(Msg);
    DispatchMessage(Msg);
  end;
  Result := (not GSurfaceLost) and (GHostWnd <> 0) and IsWindow(GHostWnd);
end;

procedure ShutdownWindowsWorkerW;
begin
  DestroyEventListenerWindow;
  wglMakeCurrent(0, 0);
  if GHRC <> 0 then
  begin
    wglDeleteContext(GHRC);
    GHRC := 0;
  end;
  if (GHDC <> 0) and (GHostWnd <> 0) then
  begin
    ReleaseDC(GHostWnd, GHDC);
    GHDC := 0;
  end;
  if GHostWnd <> 0 then
  begin
    DestroyWindow(GHostWnd);
    GHostWnd := 0;
  end;
  GIsRaisedDesktop := False;
  GUseLayered := True;
  GPreviewForeground := False;
  GAttachBehindShellView := False;
  GWasScreensaverRunning := False;
  GSessionLocked := False;
  GSurfaceLost := False;
  GSwapFailCount := 0;
  GForceZOrderRepair := 0;
  GPostResumeChecksLeft := 0;
  GHostParent := 0;
  GProgmanWnd := 0;
  GProgmanPid := 0;
  GWorkerW := 0;
  GShellParent := 0;
  GShellView := 0;
end;
{$ENDIF}

end.
