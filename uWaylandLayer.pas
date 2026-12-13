unit uWaylandLayer;

{$mode objfpc}{$H+}
{$packrecords c}

interface

{$IFDEF LINUX}
uses
  BaseUnix, SysUtils, Classes, Process, FileUtil, ctypes, dynlibs, GL, GLExt;

type
  TGnomeExtState = (
    gesNone,
    gesWallCycleEnabled,
    gesWallCycleDisabled,
    gesHanabiEnabled,
    gesHidamariEnabled
  );

{ Detects installed/enabled GNOME Shell background helper extensions
  (wallcycle@nightranger73.github.io, hanabi-extension@jeffshee.github.io,
  hidamari@jeffshee.github.io) with bounded timeouts. }
function DetectGnomeBackgroundExtension(out DetailMsg: string): TGnomeExtState;
function GetWaylandLayerModeName: string;

{ Initializes a native Wayland EGL surface via zwlr_layer_shell_v1 on the
  BACKGROUND layer (-1 exclusive zone), or on GNOME Mutter via xdg_toplevel when
  wallcycle@nightranger73.github.io is enabled, isolated on its own wl_display
  socket so it stays 100% compatible with GTK2 / Qt5 / Qt6 main-thread LCL UI.
  Returns False cleanly on X11 or unsupported compositors. }
function InitWaylandBackgroundSurface(out AWidth, AHeight: Integer): Boolean;
function GetWaylandOutputCount: Integer;
function GetWaylandOutputRect(AIdx: Integer; out AX, AY, AW, AH: Integer): Boolean;
function ConsumeWaylandOutputResized(AIdx: Integer; out AW, AH: Integer): Boolean;
function MakeWaylandOutputCurrent(AIdx: Integer): Boolean;
function SwapWaylandOutputBuffers(AIdx: Integer): Boolean;
procedure FlushWaylandDisplay;
function GetWaylandSurfaceSize(out AWidth, AHeight: Integer): Boolean;
function GetWaylandLastError: string;
function SwapWaylandEGLBuffers: Boolean;
procedure SetWaylandLayerForeground(AForeground: Boolean);
function PlatformPollEvents: Boolean;
procedure ShutdownWaylandLayer;
{$ENDIF}

implementation

{$IFDEF LINUX}
const
  WALLCYCLE_GNOME_EXT_UUID = 'wallcycle@nightranger73.github.io';
  HANABI_GNOME_EXT_UUID    = 'hanabi-extension@jeffshee.github.io';
  HIDAMARI_GNOME_EXT_UUID  = 'hidamari@jeffshee.github.io';

type
  Pwl_interface = ^Twl_interface;
  PPwl_interface = ^Pwl_interface;
  Pwl_message = ^Twl_message;

  Twl_message = record
    name: PChar;
    signature: PChar;
    types: PPwl_interface;
  end;

  Twl_interface = record
    name: PChar;
    version: cint;
    method_count: cint;
    methods: Pwl_message;
    event_count: cint;
    events: Pwl_message;
  end;

  Pwl_argument = ^Twl_argument;
  Twl_argument = record
    case Integer of
      0: (i: cint32);
      1: (u: cuint32);
      2: (f: cint32);
      3: (s: PChar);
      4: (o: Pointer);
      5: (n: cuint32);
      6: (a: Pointer);
      7: (h: cint32);
  end;

  Pwl_display = Pointer;
  Pwl_proxy = Pointer;
  Pwl_egl_window = Pointer;
  TEGLDisplay = Pointer;
  TEGLSurface = Pointer;
  TEGLContext = Pointer;
  TEGLConfig = Pointer;

  Twl_registry_listener = record
    global: procedure(data: Pointer; registry: Pwl_proxy; name: cuint32;
      iface: PChar; version: cuint32); cdecl;
    global_remove: procedure(data: Pointer; registry: Pwl_proxy; name: cuint32); cdecl;
  end;

  Tzwlr_layer_surface_listener = record
    configure: procedure(data: Pointer; layer_surface: Pwl_proxy;
      serial, width, height: cuint32); cdecl;
    closed: procedure(data: Pointer; layer_surface: Pwl_proxy); cdecl;
  end;

  Txdg_wm_base_listener = record
    ping: procedure(data: Pointer; wm_base: Pwl_proxy; serial: cuint32); cdecl;
  end;

  Txdg_surface_listener = record
    configure: procedure(data: Pointer; xdg_surface: Pwl_proxy; serial: cuint32); cdecl;
  end;

  Twl_output_listener = record
    geometry: procedure(data: Pointer; output: Pwl_proxy;
      x, y, physical_width, physical_height, subpixel: cint32;
      make, model: PChar; transform: cint32); cdecl;
    mode: procedure(data: Pointer; output: Pwl_proxy;
      flags: cuint32; width, height, refresh: cint32); cdecl;
    done: procedure(data: Pointer; output: Pwl_proxy); cdecl;
    scale: procedure(data: Pointer; output: Pwl_proxy; factor: cint32); cdecl;
  end;

  Txdg_toplevel_listener = record
    configure: procedure(data: Pointer; toplevel: Pwl_proxy;
      width, height: cint32; states: Pointer); cdecl;
    close: procedure(data: Pointer; toplevel: Pwl_proxy); cdecl;
  end;

const
  WL_DISPLAY_GET_REGISTRY = 1;
  WL_REGISTRY_BIND = 0;
  WL_COMPOSITOR_CREATE_SURFACE = 0;
  WL_COMPOSITOR_CREATE_REGION = 1;
  WL_REGION_DESTROY = 0;
  WL_SURFACE_DESTROY = 0;
  WL_SURFACE_SET_INPUT_REGION = 5;
  WL_SURFACE_COMMIT = 6;
  WL_SURFACE_SET_BUFFER_SCALE = 8;

  ZWLR_LAYER_SHELL_GET_LAYER_SURFACE = 0;
  ZWLR_LAYER_SURFACE_SET_SIZE = 0;
  ZWLR_LAYER_SURFACE_SET_ANCHOR = 1;
  ZWLR_LAYER_SURFACE_SET_EXCLUSIVE_ZONE = 2;
  ZWLR_LAYER_SURFACE_SET_KEYBOARD_INTERACTIVITY = 4;
  ZWLR_LAYER_SURFACE_ACK_CONFIGURE = 6;
  ZWLR_LAYER_SURFACE_DESTROY = 7;
  ZWLR_LAYER_SURFACE_SET_LAYER = 8;

  ZWLR_LAYER_SHELL_V1_LAYER_BACKGROUND = 0;
  ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY = 3;
  ZWLR_LAYER_SURFACE_V1_ANCHOR_ALL = $0F;

  XDG_WM_BASE_DESTROY = 0;
  XDG_WM_BASE_GET_XDG_SURFACE = 2;
  XDG_WM_BASE_PONG = 3;

  XDG_SURFACE_DESTROY = 0;
  XDG_SURFACE_GET_TOPLEVEL = 1;
  XDG_SURFACE_ACK_CONFIGURE = 4;

  XDG_TOPLEVEL_DESTROY = 0;
  XDG_TOPLEVEL_SET_TITLE = 2;
  XDG_TOPLEVEL_SET_APP_ID = 3;
  XDG_TOPLEVEL_SET_FULLSCREEN = 11;

  MAX_WL_OUTPUTS = 16;

  // GNOME Mutter borderless-fullscreen workaround:
  // Sizing xdg_toplevel to (MonitorW - 1) x (MonitorH - 1) logical px prevents
  // Mutter from flagging monitor.inFullscreen and hiding secondary panels (e.g. Window List).
  // Previous Ubuntu-verified baseline: 0 (revert by setting to 0, or test at runtime via WALLCYCLE_GNOME_INSET=0).
  GNOME_MUTTER_LOGICAL_INSET_PX = 1;

type
  TWLOutputSlot = record
    RegistryName: cuint32;
    WLOutput: Pwl_proxy;
    WLSurface: Pwl_proxy;
    LayerSurface: Pwl_proxy;
    XdgSurface: Pwl_proxy;
    XdgToplevel: Pwl_proxy;
    EglWin: Pwl_egl_window;
    EglSurface: TEGLSurface;
    PosX, PosY: Integer;
    OutputW, OutputH: Integer;
    OutputScale: Integer;
    BufferScale: Integer;
    ConfiguredW, ConfiguredH: Integer;
    PendingXdgW, PendingXdgH: Integer;
    Configured: Boolean;
    Resized: Boolean;
  end;

var
  LibWL: TLibHandle = NilHandle;
  LibWLEGL: TLibHandle = NilHandle;
  LibEGL: TLibHandle = NilHandle;
  GWLDisplay: Pwl_display = nil;
  GWLRegistry: Pwl_proxy = nil;
  GWLCompositor: Pwl_proxy = nil;
  GWLCompositorVer: cuint32 = 1;
  GWLLayerShell: Pwl_proxy = nil;
  GWLLayerShellVer: cuint32 = 0;
  GWLXdgWmBase: Pwl_proxy = nil;
  GEGLDisplay: TEGLDisplay = nil;
  GEGLContext: TEGLContext = nil;

  GOutputs: array[0..MAX_WL_OUTPUTS - 1] of TWLOutputSlot;
  GOutputCount: Integer = 0;

  GClosedRequested: Boolean = False;
  GLastError: string = '';
  GWLActiveMode: string = '';

  wl_registry_interface: Pwl_interface = nil;
  wl_compositor_interface: Pwl_interface = nil;
  wl_surface_interface: Pwl_interface = nil;
  wl_region_interface: Pwl_interface = nil;
  wl_output_interface: Pwl_interface = nil;

  zwlr_layer_shell_v1_interface: Twl_interface;
  zwlr_layer_surface_v1_interface: Twl_interface;
  LayerShellMethods: array[0..1] of Twl_message;
  LayerSurfaceMethods: array[0..8] of Twl_message;
  LayerSurfaceEvents: array[0..1] of Twl_message;
  GetLayerSurfaceTypes: array[0..4] of Pwl_interface;

  xdg_wm_base_interface: Twl_interface;
  xdg_surface_interface: Twl_interface;
  xdg_toplevel_interface: Twl_interface;
  XdgWmBaseMethods: array[0..3] of Twl_message;
  XdgWmBaseEvents: array[0..0] of Twl_message;
  GetXdgSurfaceTypes: array[0..1] of Pwl_interface;
  XdgSurfaceMethods: array[0..4] of Twl_message;
  XdgSurfaceEvents: array[0..0] of Twl_message;
  GetXdgToplevelTypes: array[0..0] of Pwl_interface;
  XdgToplevelMethods: array[0..13] of Twl_message;
  XdgToplevelEvents: array[0..1] of Twl_message;
  XdgFullscreenTypes: array[0..0] of Pwl_interface;

  GRegistryListener: Twl_registry_listener;
  GOutputListener: Twl_output_listener;
  GLayerSurfaceListener: Tzwlr_layer_surface_listener;
  GXdgWmBaseListener: Txdg_wm_base_listener;
  GXdgSurfaceListener: Txdg_surface_listener;
  GXdgToplevelListener: Txdg_toplevel_listener;

  wl_display_connect: function(name: PChar): Pwl_display; cdecl;
  wl_display_disconnect: procedure(dpy: Pwl_display); cdecl;
  wl_display_dispatch_pending: function(dpy: Pwl_display): cint; cdecl;
  wl_display_flush: function(dpy: Pwl_display): cint; cdecl;
  wl_display_roundtrip: function(dpy: Pwl_display): cint; cdecl;
  wl_display_get_error: function(dpy: Pwl_display): cint; cdecl;
  wl_display_get_fd: function(dpy: Pwl_display): cint; cdecl;
  wl_display_prepare_read: function(dpy: Pwl_display): cint; cdecl;
  wl_display_read_events: function(dpy: Pwl_display): cint; cdecl;
  wl_display_cancel_read: procedure(dpy: Pwl_display); cdecl;
  wl_proxy_add_listener: function(proxy: Pwl_proxy; impl: Pointer; data: Pointer): cint; cdecl;
  wl_proxy_destroy: procedure(proxy: Pwl_proxy); cdecl;

  // Non-variadic libwayland-client marshaling (ABI safe on x86_64/aarch64)
  wl_proxy_marshal_array: procedure(proxy: Pwl_proxy; opcode: cuint32;
    args: Pwl_argument); cdecl;
  wl_proxy_marshal_array_constructor: function(proxy: Pwl_proxy; opcode: cuint32;
    args: Pwl_argument; iface: Pwl_interface): Pwl_proxy; cdecl;
  wl_proxy_marshal_array_constructor_versioned: function(proxy: Pwl_proxy;
    opcode: cuint32; args: Pwl_argument; iface: Pwl_interface;
    version: cuint32): Pwl_proxy; cdecl;

  wl_egl_window_create: function(surface: Pwl_proxy; w, h: cint): Pwl_egl_window; cdecl;
  wl_egl_window_destroy: procedure(win: Pwl_egl_window); cdecl;
  wl_egl_window_resize: procedure(win: Pwl_egl_window; w, h, dx, dy: cint); cdecl;

  eglGetDisplay: function(native_dpy: Pointer): TEGLDisplay; cdecl;
  eglInitialize: function(dpy: TEGLDisplay; major, minor: PInteger): cint; cdecl;
  eglBindAPI: function(api: LongWord): cint; cdecl;
  eglChooseConfig: function(dpy: TEGLDisplay; attrib: PInteger; cfg: PPointer;
    sz: cint; num: PInteger): cint; cdecl;
  eglCreateContext: function(dpy: TEGLDisplay; cfg: TEGLConfig; share: TEGLContext;
    attrib: PInteger): TEGLContext; cdecl;
  eglCreateWindowSurface: function(dpy: TEGLDisplay; cfg: TEGLConfig; win: Pointer;
    attrib: PInteger): TEGLSurface; cdecl;
  eglMakeCurrent: function(dpy: TEGLDisplay; draw, read: TEGLSurface;
    ctx: TEGLContext): cint; cdecl;
  eglDestroySurface: function(dpy: TEGLDisplay; surf: TEGLSurface): cint; cdecl;
  eglDestroyContext: function(dpy: TEGLDisplay; ctx: TEGLContext): cint; cdecl;
  eglTerminate: function(dpy: TEGLDisplay): cint; cdecl;
  eglSwapInterval: function(dpy: TEGLDisplay; interval: cint): cint; cdecl;
  eglSwapBuffers: function(dpy: TEGLDisplay; surf: TEGLSurface): cint; cdecl;
  eglGetProcAddress: function(procname: PChar): Pointer; cdecl;

function GetWaylandLastError: string;
begin
  Result := GLastError;
end;

function GetWaylandLayerModeName: string;
begin
  if GWLActiveMode <> '' then
    Result := GWLActiveMode
  else
    Result := 'Wayland zwlr_layer_shell_v1';
end;

function RunGnomeExtCmd(const Exe: string; const Params: array of string;
  out OutputStr: string; TimeoutMs: Integer = 1500): Boolean;
var
  P: TProcess;
  I, BytesRead: Integer;
  MS: TMemoryStream;
  Buf: array[0..2047] of Byte;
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
    except
      Result := False;
    end;
  finally
    MS.Free;
    P.Free;
  end;
end;

function GnomeExtDirExists(const UUID: string): Boolean;
var
  HomeDir: string;
begin
  HomeDir := IncludeTrailingPathDelimiter(GetEnvironmentVariable('HOME'));
  Result := DirectoryExists(HomeDir + '.local/share/gnome-shell/extensions/' + UUID) or
            DirectoryExists('/usr/share/gnome-shell/extensions/' + UUID) or
            DirectoryExists('/usr/local/share/gnome-shell/extensions/' + UUID);
end;

function ListContainsExt(const ListText, UUID: string): Boolean;
var
  SL: TStringList;
  I: Integer;
begin
  Result := False;
  if Trim(ListText) = '' then Exit;
  SL := TStringList.Create;
  try
    SL.Text := ListText;
    for I := 0 to SL.Count - 1 do
      if SameText(Trim(SL[I]), UUID) then
        Exit(True);
  finally
    SL.Free;
  end;
end;

function DetectGnomeBackgroundExtension(out DetailMsg: string): TGnomeExtState;
var
  CliPath, EnabledOut, AllOut: string;
begin
  Result := gesNone;
  DetailMsg := '';
  CliPath := FindDefaultExecutablePath('gnome-extensions');
  if CliPath <> '' then
  begin
    if RunGnomeExtCmd(CliPath, ['list', '--enabled'], EnabledOut, 1500) then
    begin
      if ListContainsExt(EnabledOut, WALLCYCLE_GNOME_EXT_UUID) then
      begin
        DetailMsg := 'wallcycle@nightranger73.github.io enabled';
        Exit(gesWallCycleEnabled);
      end;
      if ListContainsExt(EnabledOut, HANABI_GNOME_EXT_UUID) then
      begin
        DetailMsg := 'hanabi-extension@jeffshee.github.io enabled (no external GL host; install WallCycle GNOME extension for shaders)';
        Exit(gesHanabiEnabled);
      end;
      if ListContainsExt(EnabledOut, HIDAMARI_GNOME_EXT_UUID) then
      begin
        DetailMsg := 'hidamari@jeffshee.github.io enabled (no external GL host; install WallCycle GNOME extension for shaders)';
        Exit(gesHidamariEnabled);
      end;
    end;

    if RunGnomeExtCmd(CliPath, ['list'], AllOut, 1500) then
    begin
      if ListContainsExt(AllOut, WALLCYCLE_GNOME_EXT_UUID) then
      begin
        DetailMsg := 'wallcycle@nightranger73.github.io installed but disabled (run: gnome-extensions enable wallcycle@nightranger73.github.io)';
        Exit(gesWallCycleDisabled);
      end;
    end;
  end;

  if GnomeExtDirExists(WALLCYCLE_GNOME_EXT_UUID) then
  begin
    DetailMsg := 'wallcycle@nightranger73.github.io found on disk (enable via: gnome-extensions enable wallcycle@nightranger73.github.io)';
    Exit(gesWallCycleDisabled);
  end;
  if GnomeExtDirExists(HANABI_GNOME_EXT_UUID) then
  begin
    DetailMsg := 'Hanabi folder found (video-only extension)';
    Exit(gesHanabiEnabled);
  end;
  if GnomeExtDirExists(HIDAMARI_GNOME_EXT_UUID) then
  begin
    DetailMsg := 'Hidamari folder found (video-only extension)';
    Exit(gesHidamariEnabled);
  end;
end;

procedure InitLayerShellInterfaces;
begin
  GetLayerSurfaceTypes[0] := @zwlr_layer_surface_v1_interface;
  GetLayerSurfaceTypes[1] := wl_surface_interface;
  GetLayerSurfaceTypes[2] := wl_output_interface;
  GetLayerSurfaceTypes[3] := nil;
  GetLayerSurfaceTypes[4] := nil;

  LayerShellMethods[0].name := 'get_layer_surface';
  LayerShellMethods[0].signature := 'no?ous';
  LayerShellMethods[0].types := @GetLayerSurfaceTypes[0];
  LayerShellMethods[1].name := 'destroy';
  LayerShellMethods[1].signature := '';
  LayerShellMethods[1].types := nil;

  zwlr_layer_shell_v1_interface.name := 'zwlr_layer_shell_v1';
  zwlr_layer_shell_v1_interface.version := 4;
  zwlr_layer_shell_v1_interface.method_count := 2;
  zwlr_layer_shell_v1_interface.methods := @LayerShellMethods[0];
  zwlr_layer_shell_v1_interface.event_count := 0;
  zwlr_layer_shell_v1_interface.events := nil;

  LayerSurfaceMethods[0].name := 'set_size';
  LayerSurfaceMethods[0].signature := 'uu';
  LayerSurfaceMethods[0].types := nil;
  LayerSurfaceMethods[1].name := 'set_anchor';
  LayerSurfaceMethods[1].signature := 'u';
  LayerSurfaceMethods[1].types := nil;
  LayerSurfaceMethods[2].name := 'set_exclusive_zone';
  LayerSurfaceMethods[2].signature := 'i';
  LayerSurfaceMethods[2].types := nil;
  LayerSurfaceMethods[3].name := 'set_margin';
  LayerSurfaceMethods[3].signature := 'iiii';
  LayerSurfaceMethods[3].types := nil;
  LayerSurfaceMethods[4].name := 'set_keyboard_interactivity';
  LayerSurfaceMethods[4].signature := 'u';
  LayerSurfaceMethods[4].types := nil;
  LayerSurfaceMethods[5].name := 'get_popup';
  LayerSurfaceMethods[5].signature := 'o';
  LayerSurfaceMethods[5].types := nil;
  LayerSurfaceMethods[6].name := 'ack_configure';
  LayerSurfaceMethods[6].signature := 'u';
  LayerSurfaceMethods[6].types := nil;
  LayerSurfaceMethods[7].name := 'destroy';
  LayerSurfaceMethods[7].signature := '';
  LayerSurfaceMethods[7].types := nil;
  LayerSurfaceMethods[8].name := 'set_layer';
  LayerSurfaceMethods[8].signature := '2u';
  LayerSurfaceMethods[8].types := nil;

  LayerSurfaceEvents[0].name := 'configure';
  LayerSurfaceEvents[0].signature := 'uuu';
  LayerSurfaceEvents[0].types := nil;
  LayerSurfaceEvents[1].name := 'closed';
  LayerSurfaceEvents[1].signature := '';
  LayerSurfaceEvents[1].types := nil;

  zwlr_layer_surface_v1_interface.name := 'zwlr_layer_surface_v1';
  zwlr_layer_surface_v1_interface.version := 4;
  zwlr_layer_surface_v1_interface.method_count := 9;
  zwlr_layer_surface_v1_interface.methods := @LayerSurfaceMethods[0];
  zwlr_layer_surface_v1_interface.event_count := 2;
  zwlr_layer_surface_v1_interface.events := @LayerSurfaceEvents[0];
end;

procedure InitXdgShellInterfaces;
begin
  GetXdgSurfaceTypes[0] := @xdg_surface_interface;
  GetXdgSurfaceTypes[1] := wl_surface_interface;

  XdgWmBaseMethods[0].name := 'destroy';
  XdgWmBaseMethods[0].signature := '';
  XdgWmBaseMethods[0].types := nil;
  XdgWmBaseMethods[1].name := 'create_positioner';
  XdgWmBaseMethods[1].signature := 'n';
  XdgWmBaseMethods[1].types := nil;
  XdgWmBaseMethods[2].name := 'get_xdg_surface';
  XdgWmBaseMethods[2].signature := 'no';
  XdgWmBaseMethods[2].types := @GetXdgSurfaceTypes[0];
  XdgWmBaseMethods[3].name := 'pong';
  XdgWmBaseMethods[3].signature := 'u';
  XdgWmBaseMethods[3].types := nil;

  XdgWmBaseEvents[0].name := 'ping';
  XdgWmBaseEvents[0].signature := 'u';
  XdgWmBaseEvents[0].types := nil;

  xdg_wm_base_interface.name := 'xdg_wm_base';
  xdg_wm_base_interface.version := 1;
  xdg_wm_base_interface.method_count := 4;
  xdg_wm_base_interface.methods := @XdgWmBaseMethods[0];
  xdg_wm_base_interface.event_count := 1;
  xdg_wm_base_interface.events := @XdgWmBaseEvents[0];

  GetXdgToplevelTypes[0] := @xdg_toplevel_interface;

  XdgSurfaceMethods[0].name := 'destroy';
  XdgSurfaceMethods[0].signature := '';
  XdgSurfaceMethods[0].types := nil;
  XdgSurfaceMethods[1].name := 'get_toplevel';
  XdgSurfaceMethods[1].signature := 'n';
  XdgSurfaceMethods[1].types := @GetXdgToplevelTypes[0];
  XdgSurfaceMethods[2].name := 'get_popup';
  XdgSurfaceMethods[2].signature := 'n?oo';
  XdgSurfaceMethods[2].types := nil;
  XdgSurfaceMethods[3].name := 'set_window_geometry';
  XdgSurfaceMethods[3].signature := 'iiii';
  XdgSurfaceMethods[3].types := nil;
  XdgSurfaceMethods[4].name := 'ack_configure';
  XdgSurfaceMethods[4].signature := 'u';
  XdgSurfaceMethods[4].types := nil;

  XdgSurfaceEvents[0].name := 'configure';
  XdgSurfaceEvents[0].signature := 'u';
  XdgSurfaceEvents[0].types := nil;

  xdg_surface_interface.name := 'xdg_surface';
  xdg_surface_interface.version := 1;
  xdg_surface_interface.method_count := 5;
  xdg_surface_interface.methods := @XdgSurfaceMethods[0];
  xdg_surface_interface.event_count := 1;
  xdg_surface_interface.events := @XdgSurfaceEvents[0];

  XdgFullscreenTypes[0] := wl_output_interface;

  XdgToplevelMethods[0].name := 'destroy';
  XdgToplevelMethods[0].signature := '';
  XdgToplevelMethods[0].types := nil;
  XdgToplevelMethods[1].name := 'set_parent';
  XdgToplevelMethods[1].signature := '?o';
  XdgToplevelMethods[1].types := nil;
  XdgToplevelMethods[2].name := 'set_title';
  XdgToplevelMethods[2].signature := 's';
  XdgToplevelMethods[2].types := nil;
  XdgToplevelMethods[3].name := 'set_app_id';
  XdgToplevelMethods[3].signature := 's';
  XdgToplevelMethods[3].types := nil;
  XdgToplevelMethods[4].name := 'show_window_menu';
  XdgToplevelMethods[4].signature := 'ouii';
  XdgToplevelMethods[4].types := nil;
  XdgToplevelMethods[5].name := 'move';
  XdgToplevelMethods[5].signature := 'ou';
  XdgToplevelMethods[5].types := nil;
  XdgToplevelMethods[6].name := 'resize';
  XdgToplevelMethods[6].signature := 'ouu';
  XdgToplevelMethods[6].types := nil;
  XdgToplevelMethods[7].name := 'set_max_size';
  XdgToplevelMethods[7].signature := 'ii';
  XdgToplevelMethods[7].types := nil;
  XdgToplevelMethods[8].name := 'set_min_size';
  XdgToplevelMethods[8].signature := 'ii';
  XdgToplevelMethods[8].types := nil;
  XdgToplevelMethods[9].name := 'set_maximized';
  XdgToplevelMethods[9].signature := '';
  XdgToplevelMethods[9].types := nil;
  XdgToplevelMethods[10].name := 'unset_maximized';
  XdgToplevelMethods[10].signature := '';
  XdgToplevelMethods[10].types := nil;
  XdgToplevelMethods[11].name := 'set_fullscreen';
  XdgToplevelMethods[11].signature := '?o';
  XdgToplevelMethods[11].types := @XdgFullscreenTypes[0];
  XdgToplevelMethods[12].name := 'unset_fullscreen';
  XdgToplevelMethods[12].signature := '';
  XdgToplevelMethods[12].types := nil;
  XdgToplevelMethods[13].name := 'set_minimized';
  XdgToplevelMethods[13].signature := '';
  XdgToplevelMethods[13].types := nil;

  XdgToplevelEvents[0].name := 'configure';
  XdgToplevelEvents[0].signature := 'iia';
  XdgToplevelEvents[0].types := nil;
  XdgToplevelEvents[1].name := 'close';
  XdgToplevelEvents[1].signature := '';
  XdgToplevelEvents[1].types := nil;

  xdg_toplevel_interface.name := 'xdg_toplevel';
  xdg_toplevel_interface.version := 1;
  xdg_toplevel_interface.method_count := 14;
  xdg_toplevel_interface.methods := @XdgToplevelMethods[0];
  xdg_toplevel_interface.event_count := 2;
  xdg_toplevel_interface.events := @XdgToplevelEvents[0];
end;

function RegistryBind(ARegistry: Pwl_proxy; AName: cuint32;
  AIface: Pwl_interface; AVersion: cuint32): Pwl_proxy;
var
  Args: array[0..3] of Twl_argument;
begin
  FillChar(Args, SizeOf(Args), 0);
  Args[0].u := AName;
  Args[1].s := AIface^.name;
  Args[2].u := AVersion;
  Args[3].n := 0;
  Result := wl_proxy_marshal_array_constructor_versioned(
    ARegistry, WL_REGISTRY_BIND, @Args[0], AIface, AVersion
  );
end;

procedure ResetOutputSlot(var Slot: TWLOutputSlot);
begin
  FillChar(Slot, SizeOf(Slot), 0);
  Slot.OutputScale := 1;
  Slot.BufferScale := 1;
  Slot.ConfiguredW := 1920;
  Slot.ConfiguredH := 1080;
end;

procedure OnOutputGeometry(data: Pointer; output: Pwl_proxy;
  x, y, physical_width, physical_height, subpixel: cint32;
  make, model: PChar; transform: cint32); cdecl;
var
  Idx: PtrInt;
begin
  Idx := PtrInt(data);
  if (Idx >= 0) and (Idx < GOutputCount) then
  begin
    GOutputs[Idx].PosX := Integer(x);
    GOutputs[Idx].PosY := Integer(y);
  end;
end;

procedure OnOutputMode(data: Pointer; output: Pwl_proxy;
  flags: cuint32; width, height, refresh: cint32); cdecl;
var
  Idx: PtrInt;
begin
  Idx := PtrInt(data);
  // WL_OUTPUT_MODE_CURRENT = 1
  if (Idx >= 0) and (Idx < GOutputCount) and
     ((flags and 1) <> 0) and (width > 0) and (height > 0) then
  begin
    GOutputs[Idx].OutputW := Integer(width);
    GOutputs[Idx].OutputH := Integer(height);
  end;
end;

procedure OnOutputDone(data: Pointer; output: Pwl_proxy); cdecl;
begin
end;

procedure OnOutputScale(data: Pointer; output: Pwl_proxy; factor: cint32); cdecl;
var
  Idx: PtrInt;
begin
  Idx := PtrInt(data);
  if (Idx >= 0) and (Idx < GOutputCount) and (factor > 0) then
    GOutputs[Idx].OutputScale := Integer(factor);
end;

procedure OnRegistryGlobal(data: Pointer; registry: Pwl_proxy; name: cuint32;
  iface: PChar; version: cuint32); cdecl;
var
  Ver: cuint32;
  Idx: Integer;
begin
  if iface = nil then Exit;
  if StrComp(iface, 'wl_compositor') = 0 then
  begin
    if version > 4 then Ver := 4 else Ver := version;
    GWLCompositorVer := Ver;
    GWLCompositor := RegistryBind(registry, name, wl_compositor_interface, Ver);
  end
  else if (StrComp(iface, 'wl_output') = 0) and (GOutputCount < MAX_WL_OUTPUTS) then
  begin
    if version > 2 then Ver := 2 else Ver := version;
    Idx := GOutputCount;
    ResetOutputSlot(GOutputs[Idx]);
    GOutputs[Idx].RegistryName := name;
    GOutputs[Idx].WLOutput := RegistryBind(registry, name, wl_output_interface, Ver);
    if GOutputs[Idx].WLOutput <> nil then
    begin
      Inc(GOutputCount);
      GOutputListener.geometry := @OnOutputGeometry;
      GOutputListener.mode := @OnOutputMode;
      GOutputListener.done := @OnOutputDone;
      GOutputListener.scale := @OnOutputScale;
      wl_proxy_add_listener(GOutputs[Idx].WLOutput, @GOutputListener, Pointer(PtrInt(Idx)));
    end;
  end
  else if StrComp(iface, 'zwlr_layer_shell_v1') = 0 then
  begin
    if version > 4 then Ver := 4 else Ver := version;
    GWLLayerShellVer := Ver;
    GWLLayerShell := RegistryBind(registry, name, @zwlr_layer_shell_v1_interface, Ver);
  end
  else if StrComp(iface, 'xdg_wm_base') = 0 then
  begin
    // Bind version 1 so Mutter only emits v1 configure/close events matching our struct
    GWLXdgWmBase := RegistryBind(registry, name, @xdg_wm_base_interface, 1);
  end;
end;

procedure OnRegistryGlobalRemove(data: Pointer; registry: Pwl_proxy; name: cuint32); cdecl;
var
  I: Integer;
begin
  for I := 0 to GOutputCount - 1 do
    if GOutputs[I].RegistryName = name then
    begin
      if GLastError = '' then
        GLastError := 'Display output disconnected (restarting Wayland layer)';
      GClosedRequested := True;
      Exit;
    end;
end;

procedure OnLayerSurfaceConfigure(data: Pointer; layer_surface: Pwl_proxy;
  serial, width, height: cuint32); cdecl;
var
  Args: array[0..0] of Twl_argument;
  Idx: PtrInt;
  OldW, OldH, NewW, NewH: Integer;
begin
  FillChar(Args, SizeOf(Args), 0);
  Args[0].u := serial;
  wl_proxy_marshal_array(layer_surface, ZWLR_LAYER_SURFACE_ACK_CONFIGURE, @Args[0]);

  Idx := PtrInt(data);
  if (Idx < 0) or (Idx >= GOutputCount) then Exit;

  OldW := GOutputs[Idx].ConfiguredW;
  OldH := GOutputs[Idx].ConfiguredH;
  NewW := OldW;
  NewH := OldH;
  if width > 0 then NewW := Integer(width) * GOutputs[Idx].BufferScale;
  if height > 0 then NewH := Integer(height) * GOutputs[Idx].BufferScale;
  if (NewW > 0) and (NewH > 0) then
  begin
    GOutputs[Idx].ConfiguredW := NewW;
    GOutputs[Idx].ConfiguredH := NewH;
  end;
  GOutputs[Idx].Configured := True;
  if (GOutputs[Idx].EglWin <> nil) and ((NewW <> OldW) or (NewH <> OldH)) then
  begin
    wl_egl_window_resize(GOutputs[Idx].EglWin, GOutputs[Idx].ConfiguredW, GOutputs[Idx].ConfiguredH, 0, 0);
    GOutputs[Idx].Resized := True;
  end;
end;

procedure OnLayerSurfaceClosed(data: Pointer; layer_surface: Pwl_proxy); cdecl;
begin
  if GLastError = '' then
    GLastError := 'Compositor closed zwlr_layer_surface_v1';
  GClosedRequested := True;
end;

procedure OnXdgWmBasePing(data: Pointer; wm_base: Pwl_proxy; serial: cuint32); cdecl;
var
  Args: array[0..0] of Twl_argument;
begin
  FillChar(Args, SizeOf(Args), 0);
  Args[0].u := serial;
  wl_proxy_marshal_array(wm_base, XDG_WM_BASE_PONG, @Args[0]);
  if (GWLDisplay <> nil) and Assigned(wl_display_flush) then
    wl_display_flush(GWLDisplay);
end;

procedure OnXdgToplevelConfigure(data: Pointer; toplevel: Pwl_proxy;
  width, height: cint32; states: Pointer); cdecl;
var
  Idx: PtrInt;
begin
  Idx := PtrInt(data);
  if (Idx >= 0) and (Idx < GOutputCount) then
  begin
    GOutputs[Idx].PendingXdgW := Integer(width);
    GOutputs[Idx].PendingXdgH := Integer(height);
  end;
end;

procedure OnXdgToplevelClose(data: Pointer; toplevel: Pwl_proxy); cdecl;
begin
  if GLastError = '' then
    GLastError := 'Compositor sent xdg_toplevel.close';
  GClosedRequested := True;
end;

function GetGnomeLogicalInsetPx: Integer;
var
  EnvVal: string;
  Parsed: Integer;
begin
  Result := GNOME_MUTTER_LOGICAL_INSET_PX;
  EnvVal := Trim(GetEnvironmentVariable('WALLCYCLE_GNOME_INSET'));
  if (EnvVal <> '') and TryStrToInt(EnvVal, Parsed) then
  begin
    if Parsed < 0 then Parsed := 0
    else if Parsed > 8 then Parsed := 8;
    Result := Parsed;
  end;
end;

procedure ApplyGnomeMutterInset(var AW, AH: Integer;
  ABufferScale, AOutputW, AOutputH, AOutputScale: Integer);
var
  InsetLog, InsetBuf, Scale, MaxW, MaxH: Integer;
begin
  InsetLog := GetGnomeLogicalInsetPx;
  if InsetLog <= 0 then Exit; // Baseline Ubuntu behavior (full monitor size)

  Scale := ABufferScale;
  if Scale < 1 then Scale := 1;
  InsetBuf := InsetLog * Scale;

  if (AOutputW > 0) and (AOutputH > 0) then
  begin
    if (AOutputScale > 1) and (Scale = 1) then
    begin
      MaxW := AOutputW div AOutputScale;
      MaxH := AOutputH div AOutputScale;
    end
    else
    begin
      MaxW := AOutputW;
      MaxH := AOutputH;
    end;
    if (MaxW > InsetBuf + 64) and (AW >= MaxW) then
      AW := MaxW - InsetBuf;
    if (MaxH > InsetBuf + 64) and (AH >= MaxH) then
      AH := MaxH - InsetBuf;
  end
  else
  begin
    if AW > InsetBuf + 64 then Dec(AW, InsetBuf);
    if AH > InsetBuf + 64 then Dec(AH, InsetBuf);
  end;

  if Scale > 1 then
  begin
    AW := (AW div Scale) * Scale;
    AH := (AH div Scale) * Scale;
  end;
end;

procedure OnXdgSurfaceConfigure(data: Pointer; xdg_surface: Pwl_proxy;
  serial: cuint32); cdecl;
var
  Args: array[0..0] of Twl_argument;
  Idx: PtrInt;
  OldW, OldH, NewW, NewH, Scale: Integer;
begin
  FillChar(Args, SizeOf(Args), 0);
  Args[0].u := serial;
  wl_proxy_marshal_array(xdg_surface, XDG_SURFACE_ACK_CONFIGURE, @Args[0]);
  if (GWLDisplay <> nil) and Assigned(wl_display_flush) then
    wl_display_flush(GWLDisplay);

  Idx := PtrInt(data);
  if (Idx < 0) or (Idx >= GOutputCount) then Exit;

  OldW := GOutputs[Idx].ConfiguredW;
  OldH := GOutputs[Idx].ConfiguredH;
  Scale := GOutputs[Idx].BufferScale;
  if Scale < 1 then Scale := 1;

  if (GOutputs[Idx].PendingXdgW > 0) and (GOutputs[Idx].PendingXdgH > 0) then
  begin
    NewW := GOutputs[Idx].PendingXdgW * Scale;
    NewH := GOutputs[Idx].PendingXdgH * Scale;
  end
  else if (GOutputs[Idx].OutputW > 0) and (GOutputs[Idx].OutputH > 0) then
  begin
    if (GOutputs[Idx].OutputScale > 1) and (Scale = 1) then
    begin
      NewW := GOutputs[Idx].OutputW div GOutputs[Idx].OutputScale;
      NewH := GOutputs[Idx].OutputH div GOutputs[Idx].OutputScale;
    end
    else
    begin
      NewW := GOutputs[Idx].OutputW;
      NewH := GOutputs[Idx].OutputH;
    end;
  end
  else
  begin
    NewW := OldW;
    NewH := OldH;
  end;
  GOutputs[Idx].PendingXdgW := 0;
  GOutputs[Idx].PendingXdgH := 0;

  if Scale > 1 then
  begin
    NewW := (NewW div Scale) * Scale;
    NewH := (NewH div Scale) * Scale;
  end;
  ApplyGnomeMutterInset(NewW, NewH, Scale,
    GOutputs[Idx].OutputW, GOutputs[Idx].OutputH, GOutputs[Idx].OutputScale);
  if (NewW > 0) and (NewH > 0) then
  begin
    GOutputs[Idx].ConfiguredW := NewW;
    GOutputs[Idx].ConfiguredH := NewH;
  end;
  GOutputs[Idx].Configured := True;
  if (GOutputs[Idx].EglWin <> nil) and
     ((GOutputs[Idx].ConfiguredW <> OldW) or (GOutputs[Idx].ConfiguredH <> OldH)) then
  begin
    wl_egl_window_resize(GOutputs[Idx].EglWin, GOutputs[Idx].ConfiguredW, GOutputs[Idx].ConfiguredH, 0, 0);
    GOutputs[Idx].Resized := True;
  end;
end;

function InitWaylandBackgroundSurface(out AWidth, AHeight: Integer): Boolean;
const
  EGL_OPENGL_API = $30A2;
  CfgAttribsOpaque: array[0..12] of Integer = (
    $3033, $0004, // EGL_SURFACE_TYPE = EGL_WINDOW_BIT
    $3040, $0008, // EGL_RENDERABLE_TYPE = EGL_OPENGL_BIT
    $3024, 8,     // EGL_RED_SIZE
    $3023, 8,     // EGL_GREEN_SIZE
    $3022, 8,     // EGL_BLUE_SIZE
    $3021, 0,     // EGL_ALPHA_SIZE = 0 (prefer opaque XRGB8888 surface)
    $3038         // EGL_NONE
  );
  CfgAttribs: array[0..10] of Integer = (
    $3033, $0004, // EGL_SURFACE_TYPE = EGL_WINDOW_BIT
    $3040, $0008, // EGL_RENDERABLE_TYPE = EGL_OPENGL_BIT
    $3024, 8,     // EGL_RED_SIZE
    $3023, 8,     // EGL_GREEN_SIZE
    $3022, 8,     // EGL_BLUE_SIZE
    $3038         // EGL_NONE
  );
  CtxAttribs: array[0..4] of Integer = (
    $3098, 3,     // EGL_CONTEXT_MAJOR_VERSION = 3
    $30FB, 3,     // EGL_CONTEXT_MINOR_VERSION = 3
    $3038         // EGL_NONE
  );
var
  Cfg: TEGLConfig;
  NumCfg, I: Integer;
  Args: array[0..4] of Twl_argument;
  EmptyRegion: Pwl_proxy;
  ExtState: TGnomeExtState;
  ExtDetail, TitleStr: string;
  AllConfigured: Boolean;

  function LoadSym(ALib: TLibHandle; const AName: PChar): Pointer;
  begin
    Result := GetProcedureAddress(ALib, AName);
  end;

begin
  Result := False;
  GLastError := '';
  GWLActiveMode := '';
  GWLCompositorVer := 1;
  GClosedRequested := False;
  GOutputCount := 0;
  for I := 0 to MAX_WL_OUTPUTS - 1 do
    ResetOutputSlot(GOutputs[I]);

  if Trim(GetEnvironmentVariable('WAYLAND_DISPLAY')) = '' then
  begin
    GLastError := 'Not a Wayland session (WAYLAND_DISPLAY is empty)';
    Exit;
  end;

  LibWL := LoadLibrary('libwayland-client.so.0');
  LibWLEGL := LoadLibrary('libwayland-egl.so.1');
  LibEGL := LoadLibrary('libEGL.so.1');
  if (LibWL = NilHandle) or (LibWLEGL = NilHandle) or (LibEGL = NilHandle) then
  begin
    GLastError := 'Missing libwayland-client.so.0 / libwayland-egl.so.1 / libEGL.so.1';
    Exit;
  end;

  Pointer(wl_display_connect) := LoadSym(LibWL, 'wl_display_connect');
  Pointer(wl_display_disconnect) := LoadSym(LibWL, 'wl_display_disconnect');
  Pointer(wl_display_dispatch_pending) := LoadSym(LibWL, 'wl_display_dispatch_pending');
  Pointer(wl_display_flush) := LoadSym(LibWL, 'wl_display_flush');
  Pointer(wl_display_roundtrip) := LoadSym(LibWL, 'wl_display_roundtrip');
  Pointer(wl_display_get_error) := LoadSym(LibWL, 'wl_display_get_error');
  Pointer(wl_display_get_fd) := LoadSym(LibWL, 'wl_display_get_fd');
  Pointer(wl_display_prepare_read) := LoadSym(LibWL, 'wl_display_prepare_read');
  Pointer(wl_display_read_events) := LoadSym(LibWL, 'wl_display_read_events');
  Pointer(wl_display_cancel_read) := LoadSym(LibWL, 'wl_display_cancel_read');
  Pointer(wl_proxy_add_listener) := LoadSym(LibWL, 'wl_proxy_add_listener');
  Pointer(wl_proxy_destroy) := LoadSym(LibWL, 'wl_proxy_destroy');

  Pointer(wl_proxy_marshal_array) := LoadSym(LibWL, 'wl_proxy_marshal_array');
  Pointer(wl_proxy_marshal_array_constructor) := LoadSym(LibWL, 'wl_proxy_marshal_array_constructor');
  Pointer(wl_proxy_marshal_array_constructor_versioned) := LoadSym(LibWL, 'wl_proxy_marshal_array_constructor_versioned');

  wl_registry_interface := Pwl_interface(LoadSym(LibWL, 'wl_registry_interface'));
  wl_compositor_interface := Pwl_interface(LoadSym(LibWL, 'wl_compositor_interface'));
  wl_surface_interface := Pwl_interface(LoadSym(LibWL, 'wl_surface_interface'));
  wl_region_interface := Pwl_interface(LoadSym(LibWL, 'wl_region_interface'));
  wl_output_interface := Pwl_interface(LoadSym(LibWL, 'wl_output_interface'));

  Pointer(wl_egl_window_create) := LoadSym(LibWLEGL, 'wl_egl_window_create');
  Pointer(wl_egl_window_destroy) := LoadSym(LibWLEGL, 'wl_egl_window_destroy');
  Pointer(wl_egl_window_resize) := LoadSym(LibWLEGL, 'wl_egl_window_resize');

  Pointer(eglGetDisplay) := LoadSym(LibEGL, 'eglGetDisplay');
  Pointer(eglInitialize) := LoadSym(LibEGL, 'eglInitialize');
  Pointer(eglBindAPI) := LoadSym(LibEGL, 'eglBindAPI');
  Pointer(eglChooseConfig) := LoadSym(LibEGL, 'eglChooseConfig');
  Pointer(eglCreateContext) := LoadSym(LibEGL, 'eglCreateContext');
  Pointer(eglCreateWindowSurface) := LoadSym(LibEGL, 'eglCreateWindowSurface');
  Pointer(eglMakeCurrent) := LoadSym(LibEGL, 'eglMakeCurrent');
  Pointer(eglDestroySurface) := LoadSym(LibEGL, 'eglDestroySurface');
  Pointer(eglDestroyContext) := LoadSym(LibEGL, 'eglDestroyContext');
  Pointer(eglTerminate) := LoadSym(LibEGL, 'eglTerminate');
  Pointer(eglSwapInterval) := LoadSym(LibEGL, 'eglSwapInterval');
  Pointer(eglSwapBuffers) := LoadSym(LibEGL, 'eglSwapBuffers');
  Pointer(eglGetProcAddress) := LoadSym(LibEGL, 'eglGetProcAddress');

  if (not Assigned(wl_display_connect)) or (not Assigned(wl_display_disconnect)) or
     (not Assigned(wl_proxy_add_listener)) or (not Assigned(wl_proxy_destroy)) or
     (not Assigned(wl_proxy_marshal_array)) or (not Assigned(wl_proxy_marshal_array_constructor)) or
     (not Assigned(wl_proxy_marshal_array_constructor_versioned)) or
     (wl_registry_interface = nil) or (wl_compositor_interface = nil) or
     (wl_surface_interface = nil) or (wl_output_interface = nil) or
     (not Assigned(wl_egl_window_create)) or (not Assigned(eglGetDisplay)) or
     (not Assigned(eglGetProcAddress)) then
  begin
    GLastError := 'Incomplete Wayland / EGL symbol resolution';
    Exit;
  end;

  InitLayerShellInterfaces;
  InitXdgShellInterfaces;

  GWLDisplay := wl_display_connect(nil);
  if GWLDisplay = nil then
  begin
    GLastError := 'Failed to connect to Wayland display socket';
    Exit;
  end;

  FillChar(Args, SizeOf(Args), 0);
  Args[0].n := 0;
  GWLRegistry := wl_proxy_marshal_array_constructor(
    GWLDisplay, WL_DISPLAY_GET_REGISTRY, @Args[0], wl_registry_interface
  );
  if GWLRegistry = nil then
  begin
    GLastError := 'Failed to obtain wl_registry';
    ShutdownWaylandLayer;
    Exit;
  end;

  GRegistryListener.global := @OnRegistryGlobal;
  GRegistryListener.global_remove := @OnRegistryGlobalRemove;
  wl_proxy_add_listener(GWLRegistry, @GRegistryListener, nil);
  wl_display_roundtrip(GWLDisplay);

  if GWLCompositor = nil then
  begin
    GLastError := 'Wayland compositor did not expose wl_compositor';
    ShutdownWaylandLayer;
    Exit;
  end;

  // Receive geometry, mode, and scale events for all bound wl_outputs
  if GOutputCount > 0 then
    wl_display_roundtrip(GWLDisplay)
  else
  begin
    GOutputCount := 1;
    ResetOutputSlot(GOutputs[0]);
  end;

  if GWLLayerShell <> nil then
  begin
    GLayerSurfaceListener.configure := @OnLayerSurfaceConfigure;
    GLayerSurfaceListener.closed := @OnLayerSurfaceClosed;

    for I := 0 to GOutputCount - 1 do
    begin
      FillChar(Args, SizeOf(Args), 0);
      Args[0].n := 0;
      GOutputs[I].WLSurface := wl_proxy_marshal_array_constructor(
        GWLCompositor, WL_COMPOSITOR_CREATE_SURFACE, @Args[0], wl_surface_interface
      );
      if GOutputs[I].WLSurface = nil then
      begin
        GLastError := Format('Failed to create wl_surface for output %d', [I]);
        ShutdownWaylandLayer;
        Exit;
      end;

      // Preserve native HiDPI resolution when compositor supports wl_surface.set_buffer_scale
      if (GOutputs[I].OutputScale > 1) and (GWLCompositorVer >= 3) then
      begin
        GOutputs[I].BufferScale := GOutputs[I].OutputScale;
        FillChar(Args, SizeOf(Args), 0);
        Args[0].i := GOutputs[I].BufferScale;
        wl_proxy_marshal_array(GOutputs[I].WLSurface, WL_SURFACE_SET_BUFFER_SCALE, @Args[0]);
      end
      else
        GOutputs[I].BufferScale := 1;

      if (GOutputs[I].OutputW > 0) and (GOutputs[I].OutputH > 0) then
      begin
        if (GOutputs[I].OutputScale > 1) and (GOutputs[I].BufferScale = 1) then
        begin
          GOutputs[I].ConfiguredW := GOutputs[I].OutputW div GOutputs[I].OutputScale;
          GOutputs[I].ConfiguredH := GOutputs[I].OutputH div GOutputs[I].OutputScale;
        end
        else
        begin
          GOutputs[I].ConfiguredW := GOutputs[I].OutputW;
          GOutputs[I].ConfiguredH := GOutputs[I].OutputH;
        end;
      end;

      FillChar(Args, SizeOf(Args), 0);
      Args[0].n := 0;
      Args[1].o := GOutputs[I].WLSurface;
      Args[2].o := GOutputs[I].WLOutput;
      Args[3].u := ZWLR_LAYER_SHELL_V1_LAYER_BACKGROUND;
      Args[4].s := PChar('wallcycle');
      GOutputs[I].LayerSurface := wl_proxy_marshal_array_constructor(
        GWLLayerShell, ZWLR_LAYER_SHELL_GET_LAYER_SURFACE, @Args[0], @zwlr_layer_surface_v1_interface
      );
      if GOutputs[I].LayerSurface = nil then
      begin
        GLastError := Format('Failed to create zwlr_layer_surface_v1 for output %d', [I]);
        ShutdownWaylandLayer;
        Exit;
      end;

      wl_proxy_add_listener(GOutputs[I].LayerSurface, @GLayerSurfaceListener, Pointer(PtrInt(I)));

      FillChar(Args, SizeOf(Args), 0);
      Args[0].u := 0;
      Args[1].u := 0;
      wl_proxy_marshal_array(GOutputs[I].LayerSurface, ZWLR_LAYER_SURFACE_SET_SIZE, @Args[0]);

      FillChar(Args, SizeOf(Args), 0);
      Args[0].u := ZWLR_LAYER_SURFACE_V1_ANCHOR_ALL;
      wl_proxy_marshal_array(GOutputs[I].LayerSurface, ZWLR_LAYER_SURFACE_SET_ANCHOR, @Args[0]);

      FillChar(Args, SizeOf(Args), 0);
      Args[0].i := -1;
      wl_proxy_marshal_array(GOutputs[I].LayerSurface, ZWLR_LAYER_SURFACE_SET_EXCLUSIVE_ZONE, @Args[0]);

      FillChar(Args, SizeOf(Args), 0);
      Args[0].u := 0;
      wl_proxy_marshal_array(GOutputs[I].LayerSurface, ZWLR_LAYER_SURFACE_SET_KEYBOARD_INTERACTIVITY, @Args[0]);

      wl_proxy_marshal_array(GOutputs[I].WLSurface, WL_SURFACE_COMMIT, nil);
    end;

    wl_display_roundtrip(GWLDisplay);
    GWLActiveMode := Format('Wayland zwlr_layer_shell_v1 (%d display(s))', [GOutputCount]);
  end
  else
  begin
    // Mutter / GNOME Shell omits zwlr_layer_shell_v1: probe installed GNOME extensions
    ExtState := DetectGnomeBackgroundExtension(ExtDetail);
    if (ExtState <> gesWallCycleEnabled) or (GWLXdgWmBase = nil) then
    begin
      case ExtState of
        gesWallCycleDisabled:
          GLastError := 'Compositor lacks zwlr_layer_shell_v1; ' + ExtDetail;
        gesHanabiEnabled:
          GLastError := 'Compositor lacks zwlr_layer_shell_v1; ' + ExtDetail;
        gesHidamariEnabled:
          GLastError := 'Compositor lacks zwlr_layer_shell_v1; ' + ExtDetail;
      else
        GLastError := 'Compositor does not expose zwlr_layer_shell_v1 (on GNOME Mutter, install & enable gnome-extension/wallcycle@nightranger73.github.io for 60 FPS OpenGL shaders)';
      end;
      ShutdownWaylandLayer;
      Exit;
    end;

    GXdgWmBaseListener.ping := @OnXdgWmBasePing;
    wl_proxy_add_listener(GWLXdgWmBase, @GXdgWmBaseListener, nil);
    GXdgSurfaceListener.configure := @OnXdgSurfaceConfigure;
    GXdgToplevelListener.configure := @OnXdgToplevelConfigure;
    GXdgToplevelListener.close := @OnXdgToplevelClose;

    for I := 0 to GOutputCount - 1 do
    begin
      FillChar(Args, SizeOf(Args), 0);
      Args[0].n := 0;
      GOutputs[I].WLSurface := wl_proxy_marshal_array_constructor(
        GWLCompositor, WL_COMPOSITOR_CREATE_SURFACE, @Args[0], wl_surface_interface
      );
      if GOutputs[I].WLSurface = nil then
      begin
        GLastError := Format('Failed to create wl_surface for GNOME xdg_toplevel %d', [I]);
        ShutdownWaylandLayer;
        Exit;
      end;

      if (GOutputs[I].OutputScale > 1) and (GWLCompositorVer >= 3) and
         (GOutputs[I].OutputW > 0) and (GOutputs[I].OutputH > 0) and
         ((GOutputs[I].OutputW mod GOutputs[I].OutputScale) = 0) and
         ((GOutputs[I].OutputH mod GOutputs[I].OutputScale) = 0) then
      begin
        GOutputs[I].BufferScale := GOutputs[I].OutputScale;
        FillChar(Args, SizeOf(Args), 0);
        Args[0].i := GOutputs[I].BufferScale;
        wl_proxy_marshal_array(GOutputs[I].WLSurface, WL_SURFACE_SET_BUFFER_SCALE, @Args[0]);
      end
      else
        GOutputs[I].BufferScale := 1;

      if (GOutputs[I].OutputW > 0) and (GOutputs[I].OutputH > 0) then
      begin
        if (GOutputs[I].OutputScale > 1) and (GOutputs[I].BufferScale = 1) then
        begin
          GOutputs[I].ConfiguredW := GOutputs[I].OutputW div GOutputs[I].OutputScale;
          GOutputs[I].ConfiguredH := GOutputs[I].OutputH div GOutputs[I].OutputScale;
        end
        else
        begin
          GOutputs[I].ConfiguredW := GOutputs[I].OutputW;
          GOutputs[I].ConfiguredH := GOutputs[I].OutputH;
        end;
        ApplyGnomeMutterInset(GOutputs[I].ConfiguredW, GOutputs[I].ConfiguredH,
          GOutputs[I].BufferScale, GOutputs[I].OutputW, GOutputs[I].OutputH,
          GOutputs[I].OutputScale);
      end;

      // Make the background surface click-through at the Wayland protocol level
      if wl_region_interface <> nil then
      begin
        FillChar(Args, SizeOf(Args), 0);
        Args[0].n := 0;
        EmptyRegion := wl_proxy_marshal_array_constructor(
          GWLCompositor, WL_COMPOSITOR_CREATE_REGION, @Args[0], wl_region_interface
        );
        if EmptyRegion <> nil then
        begin
          FillChar(Args, SizeOf(Args), 0);
          Args[0].o := EmptyRegion;
          wl_proxy_marshal_array(GOutputs[I].WLSurface, WL_SURFACE_SET_INPUT_REGION, @Args[0]);
          wl_proxy_marshal_array(EmptyRegion, WL_REGION_DESTROY, nil);
          wl_proxy_destroy(EmptyRegion);
        end;
      end;

      FillChar(Args, SizeOf(Args), 0);
      Args[0].n := 0;
      Args[1].o := GOutputs[I].WLSurface;
      GOutputs[I].XdgSurface := wl_proxy_marshal_array_constructor(
        GWLXdgWmBase, XDG_WM_BASE_GET_XDG_SURFACE, @Args[0], @xdg_surface_interface
      );
      if GOutputs[I].XdgSurface = nil then
      begin
        GLastError := Format('Failed to create xdg_surface for output %d', [I]);
        ShutdownWaylandLayer;
        Exit;
      end;
      wl_proxy_add_listener(GOutputs[I].XdgSurface, @GXdgSurfaceListener, Pointer(PtrInt(I)));

      FillChar(Args, SizeOf(Args), 0);
      Args[0].n := 0;
      GOutputs[I].XdgToplevel := wl_proxy_marshal_array_constructor(
        GOutputs[I].XdgSurface, XDG_SURFACE_GET_TOPLEVEL, @Args[0], @xdg_toplevel_interface
      );
      if GOutputs[I].XdgToplevel = nil then
      begin
        GLastError := Format('Failed to create xdg_toplevel for output %d', [I]);
        ShutdownWaylandLayer;
        Exit;
      end;
      wl_proxy_add_listener(GOutputs[I].XdgToplevel, @GXdgToplevelListener, Pointer(PtrInt(I)));

      FillChar(Args, SizeOf(Args), 0);
      Args[0].s := PChar('wallcycle-gl-bg');
      wl_proxy_marshal_array(GOutputs[I].XdgToplevel, XDG_TOPLEVEL_SET_APP_ID, @Args[0]);

      TitleStr := 'WallCycle-GL-Background-' + IntToStr(I);
      FillChar(Args, SizeOf(Args), 0);
      Args[0].s := PChar(TitleStr);
      wl_proxy_marshal_array(GOutputs[I].XdgToplevel, XDG_TOPLEVEL_SET_TITLE, @Args[0]);

      // Never call set_fullscreen on GNOME Mutter: the WallCycle GNOME extension
      // pins each WallCycle-GL-Background-<Idx> window to monitor <Idx> behind all bars.
      wl_proxy_marshal_array(GOutputs[I].WLSurface, WL_SURFACE_COMMIT, nil);
    end;

    wl_display_roundtrip(GWLDisplay);
    AllConfigured := True;
    for I := 0 to GOutputCount - 1 do
      if not GOutputs[I].Configured then AllConfigured := False;
    if not AllConfigured then
      wl_display_roundtrip(GWLDisplay);
    GWLActiveMode := Format('GNOME Mutter xdg_toplevel + Extension (%d display(s))', [GOutputCount]);
  end;

  GEGLDisplay := eglGetDisplay(GWLDisplay);
  if (GEGLDisplay = nil) or (eglInitialize(GEGLDisplay, nil, nil) = 0) then
  begin
    GLastError := 'eglInitialize failed on Wayland display';
    ShutdownWaylandLayer;
    Exit;
  end;

  if eglBindAPI(EGL_OPENGL_API) = 0 then
  begin
    GLastError := 'eglBindAPI(EGL_OPENGL_API) failed';
    ShutdownWaylandLayer;
    Exit;
  end;

  NumCfg := 0;
  Cfg := nil;
  if (eglChooseConfig(GEGLDisplay, @CfgAttribsOpaque[0], @Cfg, 1, @NumCfg) = 0) or (NumCfg = 0) then
  begin
    NumCfg := 0;
    Cfg := nil;
    if (eglChooseConfig(GEGLDisplay, @CfgAttribs[0], @Cfg, 1, @NumCfg) = 0) or (NumCfg = 0) then
    begin
      GLastError := 'No compatible OpenGL EGL config found';
      ShutdownWaylandLayer;
      Exit;
    end;
  end;

  GEGLContext := eglCreateContext(GEGLDisplay, Cfg, nil, @CtxAttribs[0]);
  if GEGLContext = nil then
  begin
    GLastError := 'eglCreateContext (GL 3.3) returned nil';
    ShutdownWaylandLayer;
    Exit;
  end;

  for I := 0 to GOutputCount - 1 do
  begin
    GOutputs[I].EglWin := wl_egl_window_create(
      GOutputs[I].WLSurface, GOutputs[I].ConfiguredW, GOutputs[I].ConfiguredH
    );
    if GOutputs[I].EglWin = nil then
    begin
      GLastError := Format('wl_egl_window_create returned nil for output %d', [I]);
      ShutdownWaylandLayer;
      Exit;
    end;

    GOutputs[I].EglSurface := eglCreateWindowSurface(GEGLDisplay, Cfg, GOutputs[I].EglWin, nil);
    if GOutputs[I].EglSurface = nil then
    begin
      GLastError := Format('eglCreateWindowSurface returned nil for output %d', [I]);
      ShutdownWaylandLayer;
      Exit;
    end;
  end;

  if eglMakeCurrent(GEGLDisplay, GOutputs[0].EglSurface, GOutputs[0].EglSurface, GEGLContext) = 0 then
  begin
    GLastError := 'eglMakeCurrent failed';
    ShutdownWaylandLayer;
    Exit;
  end;

  // Swap interval 0 prevents eglSwapBuffers from blocking forever waiting for
  // wl_surface.frame when the display blanks, locks, or suspends. Frame rate
  // is paced cleanly by Sleep() inside TLiveWallpaperThread.
  if Assigned(eglSwapInterval) then
    eglSwapInterval(GEGLDisplay, 0);

  Load_GL_version_3_3();
  if Pointer(glCreateShader) = nil then Pointer(glCreateShader) := eglGetProcAddress('glCreateShader');
  if Pointer(glShaderSource) = nil then Pointer(glShaderSource) := eglGetProcAddress('glShaderSource');
  if Pointer(glCompileShader) = nil then Pointer(glCompileShader) := eglGetProcAddress('glCompileShader');
  if Pointer(glGetShaderiv) = nil then Pointer(glGetShaderiv) := eglGetProcAddress('glGetShaderiv');
  if Pointer(glGetShaderInfoLog) = nil then Pointer(glGetShaderInfoLog) := eglGetProcAddress('glGetShaderInfoLog');
  if Pointer(glDeleteShader) = nil then Pointer(glDeleteShader) := eglGetProcAddress('glDeleteShader');
  if Pointer(glCreateProgram) = nil then Pointer(glCreateProgram) := eglGetProcAddress('glCreateProgram');
  if Pointer(glAttachShader) = nil then Pointer(glAttachShader) := eglGetProcAddress('glAttachShader');
  if Pointer(glLinkProgram) = nil then Pointer(glLinkProgram) := eglGetProcAddress('glLinkProgram');
  if Pointer(glGetProgramiv) = nil then Pointer(glGetProgramiv) := eglGetProcAddress('glGetProgramiv');
  if Pointer(glGetProgramInfoLog) = nil then Pointer(glGetProgramInfoLog) := eglGetProcAddress('glGetProgramInfoLog');
  if Pointer(glDeleteProgram) = nil then Pointer(glDeleteProgram) := eglGetProcAddress('glDeleteProgram');
  if Pointer(glUseProgram) = nil then Pointer(glUseProgram) := eglGetProcAddress('glUseProgram');
  if Pointer(glGetUniformLocation) = nil then Pointer(glGetUniformLocation) := eglGetProcAddress('glGetUniformLocation');
  if Pointer(glUniform1i) = nil then Pointer(glUniform1i) := eglGetProcAddress('glUniform1i');
  if Pointer(glUniform1f) = nil then Pointer(glUniform1f) := eglGetProcAddress('glUniform1f');
  if Pointer(glUniform2f) = nil then Pointer(glUniform2f) := eglGetProcAddress('glUniform2f');
  if Pointer(glActiveTexture) = nil then Pointer(glActiveTexture) := eglGetProcAddress('glActiveTexture');
  if Pointer(glGenVertexArrays) = nil then Pointer(glGenVertexArrays) := eglGetProcAddress('glGenVertexArrays');
  if Pointer(glBindVertexArray) = nil then Pointer(glBindVertexArray) := eglGetProcAddress('glBindVertexArray');
  if Pointer(glDeleteVertexArrays) = nil then Pointer(glDeleteVertexArrays) := eglGetProcAddress('glDeleteVertexArrays');
  if Pointer(glGenBuffers) = nil then Pointer(glGenBuffers) := eglGetProcAddress('glGenBuffers');
  if Pointer(glBindBuffer) = nil then Pointer(glBindBuffer) := eglGetProcAddress('glBindBuffer');
  if Pointer(glBufferData) = nil then Pointer(glBufferData) := eglGetProcAddress('glBufferData');
  if Pointer(glDeleteBuffers) = nil then Pointer(glDeleteBuffers) := eglGetProcAddress('glDeleteBuffers');
  if Pointer(glEnableVertexAttribArray) = nil then Pointer(glEnableVertexAttribArray) := eglGetProcAddress('glEnableVertexAttribArray');
  if Pointer(glVertexAttribPointer) = nil then Pointer(glVertexAttribPointer) := eglGetProcAddress('glVertexAttribPointer');

  if (Pointer(glCreateShader) = nil) or (Pointer(glCreateProgram) = nil) or
     (Pointer(glGenVertexArrays) = nil) or (Pointer(glGenBuffers) = nil) or
     (Pointer(glActiveTexture) = nil) then
  begin
    GLastError := 'Failed to resolve OpenGL 3.3 Core entry points via eglGetProcAddress';
    ShutdownWaylandLayer;
    Exit;
  end;

  if Assigned(wl_display_get_error) and (wl_display_get_error(GWLDisplay) <> 0) then
  begin
    GLastError := Format('Wayland protocol error (%d) during surface init', [wl_display_get_error(GWLDisplay)]);
    ShutdownWaylandLayer;
    Exit;
  end;

  AWidth := GOutputs[0].ConfiguredW;
  AHeight := GOutputs[0].ConfiguredH;
  glViewport(0, 0, AWidth, AHeight);
  Result := True;
end;

function GetWaylandOutputCount: Integer;
begin
  Result := GOutputCount;
end;

function GetWaylandOutputRect(AIdx: Integer; out AX, AY, AW, AH: Integer): Boolean;
begin
  AX := 0;
  AY := 0;
  AW := 0;
  AH := 0;
  if (AIdx < 0) or (AIdx >= GOutputCount) or (GOutputs[AIdx].EglWin = nil) then
    Exit(False);
  AX := GOutputs[AIdx].PosX;
  AY := GOutputs[AIdx].PosY;
  AW := GOutputs[AIdx].ConfiguredW;
  AH := GOutputs[AIdx].ConfiguredH;
  Result := (AW > 0) and (AH > 0);
end;

function ConsumeWaylandOutputResized(AIdx: Integer; out AW, AH: Integer): Boolean;
begin
  AW := 0;
  AH := 0;
  if (AIdx < 0) or (AIdx >= GOutputCount) or (GOutputs[AIdx].EglWin = nil) then
    Exit(False);
  AW := GOutputs[AIdx].ConfiguredW;
  AH := GOutputs[AIdx].ConfiguredH;
  Result := GOutputs[AIdx].Resized;
  GOutputs[AIdx].Resized := False;
end;

function MakeWaylandOutputCurrent(AIdx: Integer): Boolean;
begin
  if (GEGLDisplay = nil) or (GEGLContext = nil) or
     (AIdx < 0) or (AIdx >= GOutputCount) or (GOutputs[AIdx].EglSurface = nil) then
    Exit(False);
  Result := eglMakeCurrent(GEGLDisplay, GOutputs[AIdx].EglSurface,
    GOutputs[AIdx].EglSurface, GEGLContext) <> 0;
end;

function SwapWaylandOutputBuffers(AIdx: Integer): Boolean;
begin
  if (GEGLDisplay = nil) or (AIdx < 0) or (AIdx >= GOutputCount) or
     (GOutputs[AIdx].EglSurface = nil) then
    Exit(False);
  if eglSwapBuffers(GEGLDisplay, GOutputs[AIdx].EglSurface) = 0 then
  begin
    if GLastError = '' then
      GLastError := Format('eglSwapBuffers failed on Wayland output %d', [AIdx]);
    GClosedRequested := True;
    Exit(False);
  end;
  Result := True;
end;

procedure FlushWaylandDisplay;
begin
  if (GWLDisplay <> nil) and Assigned(wl_display_flush) then
    wl_display_flush(GWLDisplay);
end;

function GetWaylandSurfaceSize(out AWidth, AHeight: Integer): Boolean;
var
  DummyX, DummyY: Integer;
begin
  Result := GetWaylandOutputRect(0, DummyX, DummyY, AWidth, AHeight);
end;

function SwapWaylandEGLBuffers: Boolean;
begin
  Result := SwapWaylandOutputBuffers(0);
  FlushWaylandDisplay;
end;

procedure SetWaylandLayerForeground(AForeground: Boolean);
var
  I: Integer;
  Args: array[0..0] of Twl_argument;
  TargetLayer: cuint32;
begin
  if (GWLDisplay = nil) or (GWLLayerShell = nil) or (GWLLayerShellVer < 2) or
     (not Assigned(wl_proxy_marshal_array)) then
    Exit;

  if AForeground then
    TargetLayer := ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY
  else
    TargetLayer := ZWLR_LAYER_SHELL_V1_LAYER_BACKGROUND;

  for I := 0 to GOutputCount - 1 do
  begin
    if (GOutputs[I].LayerSurface = nil) or (GOutputs[I].WLSurface = nil) then Continue;
    FillChar(Args, SizeOf(Args), 0);
    Args[0].u := TargetLayer;
    wl_proxy_marshal_array(GOutputs[I].LayerSurface, ZWLR_LAYER_SURFACE_SET_LAYER, @Args[0]);
    wl_proxy_marshal_array(GOutputs[I].WLSurface, WL_SURFACE_COMMIT, nil);
  end;
  FlushWaylandDisplay;
end;

function PlatformPollEvents: Boolean;
var
  Pfd: TPollFd;
  WlErr: cint;
begin
  if (GWLDisplay = nil) or GClosedRequested or (not Assigned(wl_display_dispatch_pending)) then
    Exit(False);

  if Assigned(wl_display_get_error) then
  begin
    WlErr := wl_display_get_error(GWLDisplay);
    if WlErr <> 0 then
    begin
      if GLastError = '' then
        GLastError := Format('Wayland protocol error (%d)', [WlErr]);
      GClosedRequested := True;
      Exit(False);
    end;
  end;

  if wl_display_dispatch_pending(GWLDisplay) < 0 then
  begin
    if GLastError = '' then
      GLastError := 'Wayland display disconnected during dispatch';
    GClosedRequested := True;
    Exit(False);
  end;

  if Assigned(wl_display_prepare_read) and Assigned(wl_display_read_events) and
     Assigned(wl_display_cancel_read) and Assigned(wl_display_get_fd) then
  begin
    if wl_display_prepare_read(GWLDisplay) = 0 then
    begin
      if Assigned(wl_display_flush) then
        wl_display_flush(GWLDisplay);
      Pfd.fd := wl_display_get_fd(GWLDisplay);
      Pfd.events := POLLIN or POLLERR or POLLHUP;
      Pfd.revents := 0;
      if (Pfd.fd >= 0) and (fpPoll(@Pfd, 1, 0) > 0) then
      begin
        if (Pfd.revents and (POLLERR or POLLHUP or POLLNVAL)) <> 0 then
        begin
          wl_display_cancel_read(GWLDisplay);
          if GLastError = '' then
            GLastError := 'Wayland socket closed (POLLHUP/POLLERR)';
          GClosedRequested := True;
          Exit(False);
        end;
        if (Pfd.revents and POLLIN) <> 0 then
          wl_display_read_events(GWLDisplay)
        else
          wl_display_cancel_read(GWLDisplay);
      end
      else
        wl_display_cancel_read(GWLDisplay);
    end;
    if wl_display_dispatch_pending(GWLDisplay) < 0 then
    begin
      if GLastError = '' then
        GLastError := 'Wayland display disconnected after event read';
      GClosedRequested := True;
      Exit(False);
    end;
  end
  else if Assigned(wl_display_get_fd) then
  begin
    Pfd.fd := wl_display_get_fd(GWLDisplay);
    Pfd.events := POLLERR or POLLHUP;
    Pfd.revents := 0;
    if (Pfd.fd >= 0) and (fpPoll(@Pfd, 1, 0) > 0) and
       ((Pfd.revents and (POLLERR or POLLHUP or POLLNVAL)) <> 0) then
    begin
      if GLastError = '' then
        GLastError := 'Wayland socket closed';
      GClosedRequested := True;
      Exit(False);
    end;
  end;

  Result := not GClosedRequested;
end;

procedure ShutdownWaylandLayer;
var
  I: Integer;
begin
  if (GEGLDisplay <> nil) and Assigned(eglMakeCurrent) then
    eglMakeCurrent(GEGLDisplay, nil, nil, nil);
  if (GEGLDisplay <> nil) and (GEGLContext <> nil) and Assigned(eglDestroyContext) then
    eglDestroyContext(GEGLDisplay, GEGLContext);
  for I := 0 to MAX_WL_OUTPUTS - 1 do
  begin
    if (GEGLDisplay <> nil) and (GOutputs[I].EglSurface <> nil) and Assigned(eglDestroySurface) then
      eglDestroySurface(GEGLDisplay, GOutputs[I].EglSurface);
    GOutputs[I].EglSurface := nil;
  end;
  if (GEGLDisplay <> nil) and Assigned(eglTerminate) then
    eglTerminate(GEGLDisplay);
  GEGLContext := nil;
  GEGLDisplay := nil;

  for I := 0 to MAX_WL_OUTPUTS - 1 do
  begin
    if (GOutputs[I].EglWin <> nil) and Assigned(wl_egl_window_destroy) then
    begin
      wl_egl_window_destroy(GOutputs[I].EglWin);
      GOutputs[I].EglWin := nil;
    end;
    if (GOutputs[I].XdgToplevel <> nil) and Assigned(wl_proxy_marshal_array) and Assigned(wl_proxy_destroy) then
    begin
      wl_proxy_marshal_array(GOutputs[I].XdgToplevel, XDG_TOPLEVEL_DESTROY, nil);
      wl_proxy_destroy(GOutputs[I].XdgToplevel);
      GOutputs[I].XdgToplevel := nil;
    end;
    if (GOutputs[I].XdgSurface <> nil) and Assigned(wl_proxy_marshal_array) and Assigned(wl_proxy_destroy) then
    begin
      wl_proxy_marshal_array(GOutputs[I].XdgSurface, XDG_SURFACE_DESTROY, nil);
      wl_proxy_destroy(GOutputs[I].XdgSurface);
      GOutputs[I].XdgSurface := nil;
    end;
    if (GOutputs[I].LayerSurface <> nil) and Assigned(wl_proxy_marshal_array) and Assigned(wl_proxy_destroy) then
    begin
      wl_proxy_marshal_array(GOutputs[I].LayerSurface, ZWLR_LAYER_SURFACE_DESTROY, nil);
      wl_proxy_destroy(GOutputs[I].LayerSurface);
      GOutputs[I].LayerSurface := nil;
    end;
    if (GOutputs[I].WLSurface <> nil) and Assigned(wl_proxy_marshal_array) and Assigned(wl_proxy_destroy) then
    begin
      wl_proxy_marshal_array(GOutputs[I].WLSurface, WL_SURFACE_DESTROY, nil);
      wl_proxy_destroy(GOutputs[I].WLSurface);
      GOutputs[I].WLSurface := nil;
    end;
    if (GOutputs[I].WLOutput <> nil) and Assigned(wl_proxy_destroy) then
    begin
      wl_proxy_destroy(GOutputs[I].WLOutput);
      GOutputs[I].WLOutput := nil;
    end;
    ResetOutputSlot(GOutputs[I]);
  end;
  GOutputCount := 0;

  if (GWLXdgWmBase <> nil) and Assigned(wl_proxy_marshal_array) and Assigned(wl_proxy_destroy) then
  begin
    wl_proxy_marshal_array(GWLXdgWmBase, XDG_WM_BASE_DESTROY, nil);
    wl_proxy_destroy(GWLXdgWmBase);
    GWLXdgWmBase := nil;
  end;
  if (GWLRegistry <> nil) and Assigned(wl_proxy_destroy) then
  begin
    wl_proxy_destroy(GWLRegistry);
    GWLRegistry := nil;
  end;
  if (GWLCompositor <> nil) and Assigned(wl_proxy_destroy) then
  begin
    wl_proxy_destroy(GWLCompositor);
    GWLCompositor := nil;
  end;
  if (GWLLayerShell <> nil) and Assigned(wl_proxy_destroy) then
  begin
    wl_proxy_destroy(GWLLayerShell);
    GWLLayerShell := nil;
  end;
  if (GWLDisplay <> nil) and Assigned(wl_display_disconnect) then
  begin
    wl_display_disconnect(GWLDisplay);
    GWLDisplay := nil;
  end;
  GWLActiveMode := '';
  GWLCompositorVer := 1;
  GWLLayerShellVer := 0;
end;
{$ENDIF}

end.
