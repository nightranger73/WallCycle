unit uMacWallpaper;

{$mode objfpc}{$H+}
{$IFDEF DARWIN}
{$modeswitch objectivec1}
{$ENDIF}

interface

{$IFDEF DARWIN}
uses
  Classes, SysUtils;

// Main-thread lifecycle (must be called from LCL/AppKit main thread)
function InitMacDesktopSurface(out AWidth, AHeight: Integer): Boolean;
procedure ShutdownMacDesktopSurface;
procedure SetMacDesktopPreviewForeground(AForeground: Boolean);

// Background render-thread OpenGL surface helpers
function LoadMacOpenGLFunctions(out ErrMsg: string): Boolean;
function GetMacSurfaceSize(out AWidth, AHeight: Integer): Boolean;
function GetMacOutputCount: Integer;
function GetMacOutputRect(AIndex: Integer; out AX, AY, AWidth, AHeight: Integer): Boolean;
function MakeMacOutputCurrent(AIndex: Integer): Boolean;
procedure ClearMacCurrentContext;
procedure SwapMacOutputBuffers(AIndex: Integer);
function ConsumeMacOutputResized(AIndex: Integer; out AWidth, AHeight: Integer): Boolean;
function PollMacEvents: Boolean;
function GetMacWallpaperLastError: string;
function GetMacWallpaperModeInfo: string;

// Classic Cocoa desktop helpers (NSWorkspace fallback + Smart Pause fullscreen)
function SetMacDesktopWallpapers(const ImagePaths: TStrings; out ErrMsg: string): Boolean;
function IsMacFullscreenActive: Boolean;
{$ENDIF}

implementation

{$IFDEF DARWIN}
uses
  CocoaAll, MacOSAll, Math, SyncObjs, GL, GLExt;

const
  // Window collection behavior bitmasks (stable macOS AppKit ABI values)
  WC_NSWindowCollectionBehaviorCanJoinAllSpaces = 1 shl 0;
  WC_NSWindowCollectionBehaviorStationary       = 1 shl 4;
  WC_NSWindowCollectionBehaviorIgnoresCycle     = 1 shl 6;

  // OpenGL Core Profile pixel format attributes (macOS 10.7+ / 10.9+)
  WC_NSOpenGLPFADoubleBuffer    = 5;
  WC_NSOpenGLPFAColorSize       = 8;
  WC_NSOpenGLPFAAlphaSize       = 11;
  WC_NSOpenGLPFAAccelerated     = 73;
  WC_NSOpenGLPFAOpenGLProfile   = 99;
  WC_NSOpenGLProfile3_2Core     = $3200;
  WC_NSOpenGLProfile4_1Core     = $4100;
  WC_NSOpenGLCPSwapInterval     = 222;

  // Presentation options bitmasks for fullscreen detection
  WC_NSAppPresHideDock          = 1 shl 1;
  WC_NSAppPresHideMenuBar       = 1 shl 3;
  WC_NSAppPresFullScreen        = 1 shl 10;

  // CoreGraphics window level keys (kCGDesktopWindowLevelKey = 2, kCGScreenSaverWindowLevelKey = 13)
  WC_KCG_DESKTOP_WINDOW_LEVEL_KEY      = 2;
  WC_KCG_SCREENSAVER_WINDOW_LEVEL_KEY  = 13;

type
  // Safe Objective-C categories with prefixed Pascal names so FPC 3.2.2 CocoaAll
  // compiles cleanly without missing-member or duplicate-identifier errors.
  TWallCycleNSViewHiDPI = objccategory external (NSView)
    procedure wc_setWantsBestResolutionOpenGLSurface(flag: ObjCBOOL); message 'setWantsBestResolutionOpenGLSurface:';
  end;

  TWallCycleNSScreenHiDPI = objccategory external (NSScreen)
    function wc_backingScaleFactor: CGFloat; message 'backingScaleFactor';
  end;

  TWallCycleNSAppPres = objccategory external (NSApplication)
    function wc_currentSystemPresentationOptions: NSUInteger; message 'currentSystemPresentationOptions';
  end;

  TMacDesktopOutput = record
    Win: NSWindow;
    GLCtx: NSOpenGLContext;
    PixelX: Integer;
    PixelY: Integer;
    PixelW: Integer;
    PixelH: Integer;
    Resized: Boolean;
  end;

var
  GMacLock: TCriticalSection = nil;
  GMacOutputs: array of TMacDesktopOutput;
  GMacActive: Boolean = False;
  GMacLastError: string = '';
  GMacModeInfo: string = 'Cocoa kCGDesktopWindowLevel (OpenGL Core)';

function GetScreenScaleFactor(Scr: NSScreen): Double;
begin
  Result := 1.0;
  if Scr = nil then Exit;
  if Scr.respondsToSelector(objcselector('backingScaleFactor')) then
    Result := Double(Scr.wc_backingScaleFactor);
  if (Result < 1.0) or (Result > 4.0) then
    Result := 1.0;
end;

function MakeNSStringUTF8(const S: string): NSString;
begin
  if S = '' then
    Result := NSString.stringWithUTF8String('')
  else
    Result := NSString.stringWithUTF8String(PChar(S));
end;

function CreateCorePixelFormat(out ProfileLabel: string): NSOpenGLPixelFormat;
var
  Attrs: array[0..8] of NSOpenGLPixelFormatAttribute;
begin
  Result := nil;
  ProfileLabel := 'OpenGL 4.1 Core';

  Attrs[0] := WC_NSOpenGLPFAOpenGLProfile;
  Attrs[1] := WC_NSOpenGLProfile4_1Core;
  Attrs[2] := WC_NSOpenGLPFAColorSize;
  Attrs[3] := 24;
  Attrs[4] := WC_NSOpenGLPFAAlphaSize;
  Attrs[5] := 8;
  Attrs[6] := WC_NSOpenGLPFADoubleBuffer;
  Attrs[7] := WC_NSOpenGLPFAAccelerated;
  Attrs[8] := 0;

  Result := NSOpenGLPixelFormat.alloc.initWithAttributes(@Attrs[0]);
  if Result <> nil then Exit;

  // Fallback to OpenGL 3.2 Core Profile on older GPUs
  ProfileLabel := 'OpenGL 3.2 Core';
  Attrs[1] := WC_NSOpenGLProfile3_2Core;
  Result := NSOpenGLPixelFormat.alloc.initWithAttributes(@Attrs[0]);
end;

function InitMacDesktopSurface(out AWidth, AHeight: Integer): Boolean;
var
  Screens: NSArray;
  Scr: NSScreen;
  FrameRect: NSRect;
  PF: NSOpenGLPixelFormat;
  Win: NSWindow;
  View: NSView;
  Ctx, ShareCtx: NSOpenGLContext;
  DesktopLevel: NSInteger;
  SwapInt: GLint;
  Scale: Double;
  ProfileLabel: string;
  Count, I, ValidCount: Integer;
begin
  Result := False;
  AWidth := 1920;
  AHeight := 1080;
  GMacLastError := '';

  ShutdownMacDesktopSurface;

  Screens := NSScreen.screens;
  if (Screens = nil) or (Screens.count = 0) then
  begin
    GMacLastError := 'NSScreen.screens returned no displays';
    Exit;
  end;

  PF := CreateCorePixelFormat(ProfileLabel);
  if PF = nil then
  begin
    GMacLastError := 'Unable to create macOS OpenGL 3.2/4.1 Core NSOpenGLPixelFormat';
    Exit;
  end;

  try
    DesktopLevel := NSInteger(CGWindowLevelForKey(CGWindowLevelKey(WC_KCG_DESKTOP_WINDOW_LEVEL_KEY)));
    Count := Integer(Screens.count);
    ValidCount := 0;
    ShareCtx := nil;

    if GMacLock <> nil then GMacLock.Enter;
    try
      SetLength(GMacOutputs, Count);
      for I := 0 to Count - 1 do
      begin
        FillChar(GMacOutputs[I], SizeOf(TMacDesktopOutput), 0);
        Scr := NSScreen(Screens.objectAtIndex(NSUInteger(I)));
        if Scr = nil then Continue;

        FrameRect := Scr.frame;
        if (FrameRect.size.width < 16) or (FrameRect.size.height < 16) then Continue;

        Scale := GetScreenScaleFactor(Scr);

        Win := NSWindow.alloc.initWithContentRect_styleMask_backing_defer(
          FrameRect,
          NSBorderlessWindowMask,
          NSBackingStoreBuffered,
          False
        );
        if Win = nil then Continue;

        Win.setLevel(DesktopLevel);
        Win.setOpaque(True);
        Win.setHasShadow(False);
        Win.setBackgroundColor(NSColor.blackColor);
        Win.setIgnoresMouseEvents(True);
        Win.setReleasedWhenClosed(False);
        Win.setCollectionBehavior(NSWindowCollectionBehavior(
          WC_NSWindowCollectionBehaviorCanJoinAllSpaces or
          WC_NSWindowCollectionBehaviorStationary or
          WC_NSWindowCollectionBehaviorIgnoresCycle
        ));

        View := Win.contentView;
        if View = nil then
        begin
          Win.close;
          Win.release;
          Continue;
        end;

        if View.respondsToSelector(objcselector('setWantsBestResolutionOpenGLSurface:')) then
          View.wc_setWantsBestResolutionOpenGLSurface(ObjCBOOL(True));

        Ctx := NSOpenGLContext.alloc.initWithFormat_shareContext(PF, ShareCtx);
        if Ctx = nil then
        begin
          Win.close;
          Win.release;
          Continue;
        end;

        if ShareCtx = nil then
          ShareCtx := Ctx;

        Ctx.setView(View);
        SwapInt := 1;
        Ctx.setValues_forParameter(@SwapInt, NSOpenGLContextParameter(WC_NSOpenGLCPSwapInterval));
        Win.orderFrontRegardless;
        Ctx.update;

        GMacOutputs[ValidCount].Win := Win;
        GMacOutputs[ValidCount].GLCtx := Ctx;
        GMacOutputs[ValidCount].PixelX := Round(FrameRect.origin.x * Scale);
        GMacOutputs[ValidCount].PixelY := Round(FrameRect.origin.y * Scale);
        GMacOutputs[ValidCount].PixelW := Max(16, Round(FrameRect.size.width * Scale));
        GMacOutputs[ValidCount].PixelH := Max(16, Round(FrameRect.size.height * Scale));
        GMacOutputs[ValidCount].Resized := False;
        Inc(ValidCount);
      end;

      SetLength(GMacOutputs, ValidCount);
      if ValidCount > 0 then
      begin
        AWidth := GMacOutputs[0].PixelW;
        AHeight := GMacOutputs[0].PixelH;
        GMacActive := True;
        GMacModeInfo := Format('Cocoa Desktop Layer %s (%d display(s))', [ProfileLabel, ValidCount]);
        Result := True;
      end
      else
        GMacLastError := 'Failed to initialize any macOS Cocoa desktop OpenGL window';
    finally
      if GMacLock <> nil then GMacLock.Leave;
    end;

    // Detach context from main thread so the render thread can safely claim it
    NSOpenGLContext.clearCurrentContext;
  finally
    PF.release;
  end;
end;

procedure ShutdownMacDesktopSurface;
var
  I: Integer;
begin
  if GMacLock <> nil then GMacLock.Enter;
  try
    GMacActive := False;
    NSOpenGLContext.clearCurrentContext;
    for I := 0 to High(GMacOutputs) do
    begin
      if GMacOutputs[I].GLCtx <> nil then
      begin
        GMacOutputs[I].GLCtx.clearDrawable;
        GMacOutputs[I].GLCtx.release;
        GMacOutputs[I].GLCtx := nil;
      end;
      if GMacOutputs[I].Win <> nil then
      begin
        GMacOutputs[I].Win.orderOut(nil);
        GMacOutputs[I].Win.close;
        GMacOutputs[I].Win.release;
        GMacOutputs[I].Win := nil;
      end;
    end;
    SetLength(GMacOutputs, 0);
  finally
    if GMacLock <> nil then GMacLock.Leave;
  end;
end;

procedure SetMacDesktopPreviewForeground(AForeground: Boolean);
var
  I: Integer;
  TargetLevel: NSInteger;
begin
  if GMacLock <> nil then GMacLock.Enter;
  try
    if not GMacActive then Exit;
    if AForeground then
      TargetLevel := NSInteger(CGWindowLevelForKey(CGWindowLevelKey(WC_KCG_SCREENSAVER_WINDOW_LEVEL_KEY)))
    else
      TargetLevel := NSInteger(CGWindowLevelForKey(CGWindowLevelKey(WC_KCG_DESKTOP_WINDOW_LEVEL_KEY)));

    for I := 0 to High(GMacOutputs) do
    begin
      if GMacOutputs[I].Win = nil then Continue;
      GMacOutputs[I].Win.setLevel(TargetLevel);
      GMacOutputs[I].Win.orderFrontRegardless;
    end;
  finally
    if GMacLock <> nil then GMacLock.Leave;
  end;
end;

function LoadMacOpenGLFunctions(out ErrMsg: string): Boolean;
begin
  ErrMsg := '';
  // Load Core Profile functions via GLExt; ignore partial False returns caused by
  // deprecated compatibility symbols omitted from macOS Core Profile contexts.
  Load_GL_VERSION_2_0;
  Load_GL_VERSION_3_0;
  Load_GL_VERSION_3_2;
  Load_GL_VERSION_3_3;

  Result :=
    Assigned(glCreateShader) and
    Assigned(glShaderSource) and
    Assigned(glCompileShader) and
    Assigned(glGetShaderiv) and
    Assigned(glDeleteShader) and
    Assigned(glCreateProgram) and
    Assigned(glAttachShader) and
    Assigned(glLinkProgram) and
    Assigned(glDeleteProgram) and
    Assigned(glUseProgram) and
    Assigned(glGetUniformLocation) and
    Assigned(glUniform1i) and
    Assigned(glUniform1f) and
    Assigned(glUniform2f) and
    Assigned(glActiveTexture) and
    Assigned(glGenBuffers) and
    Assigned(glBindBuffer) and
    Assigned(glBufferData) and
    Assigned(glDeleteBuffers) and
    Assigned(glEnableVertexAttribArray) and
    Assigned(glVertexAttribPointer) and
    Assigned(glGenVertexArrays) and
    Assigned(glBindVertexArray) and
    Assigned(glDeleteVertexArrays);

  if not Result then
  begin
    ErrMsg := 'macOS OpenGL 3.2/3.3 Core entry points unavailable in GLExt';
    GMacLastError := ErrMsg;
  end;
end;

function GetMacSurfaceSize(out AWidth, AHeight: Integer): Boolean;
begin
  Result := False;
  AWidth := 0;
  AHeight := 0;
  if GMacLock <> nil then GMacLock.Enter;
  try
    if GMacActive and (Length(GMacOutputs) > 0) then
    begin
      AWidth := GMacOutputs[0].PixelW;
      AHeight := GMacOutputs[0].PixelH;
      Result := (AWidth > 0) and (AHeight > 0);
    end;
  finally
    if GMacLock <> nil then GMacLock.Leave;
  end;
end;

function GetMacOutputCount: Integer;
begin
  Result := 0;
  if GMacLock <> nil then GMacLock.Enter;
  try
    if GMacActive then
      Result := Length(GMacOutputs);
  finally
    if GMacLock <> nil then GMacLock.Leave;
  end;
end;

function GetMacOutputRect(AIndex: Integer; out AX, AY, AWidth, AHeight: Integer): Boolean;
begin
  Result := False;
  AX := 0;
  AY := 0;
  AWidth := 0;
  AHeight := 0;
  if GMacLock <> nil then GMacLock.Enter;
  try
    if GMacActive and (AIndex >= 0) and (AIndex < Length(GMacOutputs)) then
    begin
      AX := GMacOutputs[AIndex].PixelX;
      AY := GMacOutputs[AIndex].PixelY;
      AWidth := GMacOutputs[AIndex].PixelW;
      AHeight := GMacOutputs[AIndex].PixelH;
      Result := (AWidth > 0) and (AHeight > 0);
    end;
  finally
    if GMacLock <> nil then GMacLock.Leave;
  end;
end;

function MakeMacOutputCurrent(AIndex: Integer): Boolean;
var
  Pool: NSAutoreleasePool;
  Ctx: NSOpenGLContext;
begin
  Result := False;
  Ctx := nil;
  Pool := NSAutoreleasePool.alloc.init;
  try
    if GMacLock <> nil then GMacLock.Enter;
    try
      if GMacActive and (AIndex >= 0) and (AIndex < Length(GMacOutputs)) then
      begin
        Ctx := GMacOutputs[AIndex].GLCtx;
        if Ctx <> nil then
          Ctx.retain;
      end;
    finally
      if GMacLock <> nil then GMacLock.Leave;
    end;

    if Ctx <> nil then
    begin
      try
        Ctx.makeCurrentContext;
        Result := True;
      finally
        Ctx.release;
      end;
    end;
  finally
    Pool.release;
  end;
end;

procedure ClearMacCurrentContext;
var
  Pool: NSAutoreleasePool;
begin
  Pool := NSAutoreleasePool.alloc.init;
  try
    NSOpenGLContext.clearCurrentContext;
  finally
    Pool.release;
  end;
end;

procedure SwapMacOutputBuffers(AIndex: Integer);
var
  Pool: NSAutoreleasePool;
  Ctx: NSOpenGLContext;
begin
  Ctx := nil;
  Pool := NSAutoreleasePool.alloc.init;
  try
    if GMacLock <> nil then GMacLock.Enter;
    try
      if GMacActive and (AIndex >= 0) and (AIndex < Length(GMacOutputs)) then
      begin
        Ctx := GMacOutputs[AIndex].GLCtx;
        if Ctx <> nil then
          Ctx.retain;
      end;
    finally
      if GMacLock <> nil then GMacLock.Leave;
    end;

    if Ctx <> nil then
    begin
      try
        Ctx.flushBuffer;
      finally
        Ctx.release;
      end;
    end;
  finally
    Pool.release;
  end;
end;

function ConsumeMacOutputResized(AIndex: Integer; out AWidth, AHeight: Integer): Boolean;
begin
  Result := False;
  AWidth := 0;
  AHeight := 0;
  if GMacLock <> nil then GMacLock.Enter;
  try
    if GMacActive and (AIndex >= 0) and (AIndex < Length(GMacOutputs)) then
    begin
      AWidth := GMacOutputs[AIndex].PixelW;
      AHeight := GMacOutputs[AIndex].PixelH;
      if GMacOutputs[AIndex].Resized then
      begin
        GMacOutputs[AIndex].Resized := False;
        Result := True;
      end;
    end;
  finally
    if GMacLock <> nil then GMacLock.Leave;
  end;
end;

function PollMacEvents: Boolean;
begin
  if GMacLock <> nil then GMacLock.Enter;
  try
    Result := GMacActive and (Length(GMacOutputs) > 0);
  finally
    if GMacLock <> nil then GMacLock.Leave;
  end;
end;

function GetMacWallpaperLastError: string;
begin
  Result := GMacLastError;
end;

function GetMacWallpaperModeInfo: string;
begin
  Result := GMacModeInfo;
end;

function SetMacDesktopWallpapers(const ImagePaths: TStrings; out ErrMsg: string): Boolean;
var
  Pool: NSAutoreleasePool;
  WS: NSWorkspace;
  Screens: NSArray;
  Scr: NSScreen;
  NSImgPath: NSString;
  FileUrl: NSURL;
  Opts: NSDictionary;
  NSErr: NSError;
  I, ScreenCount: Integer;
  ImgPath: string;
  AnyOk: Boolean;
begin
  Result := False;
  ErrMsg := '';
  if (ImagePaths = nil) or (ImagePaths.Count = 0) then
  begin
    ErrMsg := 'No wallpaper paths provided';
    Exit;
  end;

  Pool := NSAutoreleasePool.alloc.init;
  try
    WS := NSWorkspace.sharedWorkspace;
    Screens := NSScreen.screens;
    if (WS = nil) or (Screens = nil) or (Screens.count = 0) then
    begin
      ErrMsg := 'NSWorkspace or NSScreen.screens unavailable';
      Exit;
    end;

    Opts := NSDictionary.dictionary;
    ScreenCount := Integer(Screens.count);
    AnyOk := False;

    for I := 0 to ScreenCount - 1 do
    begin
      Scr := NSScreen(Screens.objectAtIndex(NSUInteger(I)));
      if Scr = nil then Continue;
      ImgPath := ImagePaths[I mod ImagePaths.Count];
      if not FileExists(ImgPath) then Continue;

      NSImgPath := MakeNSStringUTF8(ImgPath);
      if NSImgPath = nil then Continue;
      FileUrl := NSURL.fileURLWithPath(NSImgPath);
      if FileUrl = nil then Continue;

      NSErr := nil;
      if WS.setDesktopImageURL_forScreen_options_error(FileUrl, Scr, Opts, @NSErr) then
        AnyOk := True
      else if (NSErr <> nil) and (ErrMsg = '') then
        ErrMsg := string(NSErr.localizedDescription.UTF8String);
    end;

    Result := AnyOk;
    if Result and (ErrMsg = '') then
      ErrMsg := Format('Updated %d macOS display(s) via NSWorkspace', [ScreenCount]);
  finally
    Pool.release;
  end;
end;

function IsMacFullscreenActive: Boolean;
var
  App: NSApplication;
  Opts: NSUInteger;
begin
  Result := False;
  App := NSApplication.sharedApplication;
  if App = nil then Exit;
  if App.respondsToSelector(objcselector('currentSystemPresentationOptions')) then
  begin
    Opts := App.wc_currentSystemPresentationOptions;
    Result := ((Opts and WC_NSAppPresFullScreen) <> 0) or
              (((Opts and WC_NSAppPresHideMenuBar) <> 0) and ((Opts and WC_NSAppPresHideDock) <> 0));
  end;
end;

initialization
  GMacLock := TCriticalSection.Create;

finalization
  ShutdownMacDesktopSurface;
  FreeAndNil(GMacLock);
{$ENDIF}

end.
