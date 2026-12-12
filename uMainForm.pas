unit uMainForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, DateUtils, Forms, Controls, Graphics, Dialogs, ComCtrls, StdCtrls,
  ExtCtrls, Spin, Menus, CheckLst, Clipbrd, Math, LCLType, LCLIntf, UniqueInstance,
  uConfig, uLuminanceFilter, uPlaylistScanner, uImageOverlay,
  uWallpaperBackend, uWallHavenClient, uEmbeddedIcon, uShaderEngine, uLiveWallpaper;

type
  TMainForm = class(TForm)
    PageControl1: TPageControl;
    TabSources: TTabSheet;
    TabSlideshow: TTabSheet;
    TabOverlay: TTabSheet;
    TabSystem: TTabSheet;

    // Unified Sources Checklist, WallHaven Feed Builder & Global Dark Filter
    LblSources: TLabel;
    CheckListSources: TCheckListBox;
    BtnAddFolder: TButton;
    BtnRemoveSource: TButton;
    BtnScanAllSources: TButton;
    ChkSubfolders: TCheckBox;
    ChkDailyRecheck: TCheckBox;

    GrpWallHavenAdd: TGroupBox;
    LblSourceProvider: TLabel;
    ComboSourceProvider: TComboBox;
    LblMaxCached: TLabel;
    SpinMaxCached: TSpinEdit;
    BtnAddWallHaven: TButton;
    BtnFetchWallHaven: TButton;

    PanelProvWallHaven: TPanel;
    LblQuery: TLabel;
    EditQuery: TEdit;
    LblSorting: TLabel;
    ComboSorting: TComboBox;
    LblCategories: TLabel;
    ChkCatGeneral: TCheckBox;
    ChkCatAnime: TCheckBox;
    ChkCatPeople: TCheckBox;
    LblPurity: TLabel;
    ChkPurSFW: TCheckBox;
    ChkPurSketchy: TCheckBox;
    ChkPurNSFW: TCheckBox;
    LblMaxPages: TLabel;
    SpinMaxPages: TSpinEdit;
    LblMinRes: TLabel;
    ComboMinRes: TComboBox;
    LblRatio: TLabel;
    ComboRatio: TComboBox;
    LblApiKey: TLabel;
    EditApiKey: TEdit;

    PanelProvBing: TPanel;
    LblBingMarket: TLabel;
    ComboBingMarket: TComboBox;
    LblBingCount: TLabel;
    SpinBingCount: TSpinEdit;
    ChkBingUHD: TCheckBox;
    LblBingHint: TLabel;

    PanelProvBimg: TPanel;
    LblBimgMarket: TLabel;
    ComboBimgMarket: TComboBox;
    LblBimgMode: TLabel;
    ComboBimgMode: TComboBox;
    LblBimgLimit: TLabel;
    SpinBimgLimit: TSpinEdit;
    ChkBimgUHD: TCheckBox;
    LblBimgHint: TLabel;

    PanelProvNasaApod: TPanel;
    LblNasaMode: TLabel;
    ComboNasaMode: TComboBox;
    LblNasaCount: TLabel;
    SpinNasaCount: TSpinEdit;
    LblNasaHint: TLabel;

    PanelProvNatGeo: TPanel;
    LblNatGeoCount: TLabel;
    SpinNatGeoCount: TSpinEdit;
    LblNatGeoHint: TLabel;

    PanelProvTenWallpaper: TPanel;
    LblTenWpCategory: TLabel;
    ComboTenWpCategory: TComboBox;
    LblTenWpMode: TLabel;
    ComboTenWpMode: TComboBox;
    LblTenWpRes: TLabel;
    ComboTenWpRes: TComboBox;
    LblTenWpCount: TLabel;
    SpinTenWpCount: TSpinEdit;
    LblTenWpHint: TLabel;

    GrpDarkFilter: TGroupBox;
    ChkDarkFilter: TCheckBox;
    LblMaxLum: TLabel;
    TrackMaxLum: TTrackBar;
    ChkIconZone: TCheckBox;
    LblIconLum: TLabel;
    TrackIconLum: TTrackBar;

    // Slideshow & Transitions tab controls
    GrpSlideshowSettings: TGroupBox;
    ChkShuffle: TCheckBox;
    LblInterval: TLabel;
    SpinIntervalMin: TSpinEdit;
    LblTransitionDur: TLabel;
    SpinTransitionMs: TSpinEdit;
    LblMultiMonitor: TLabel;
    ComboMultiMonitor: TComboBox;
    LblFitMode: TLabel;
    ComboFitMode: TComboBox;
    LblOrientation: TLabel;
    ComboOrientation: TComboBox;
    LblOrientationHint: TLabel;

    GrpTransitions: TGroupBox;
    ChkRandomTransition: TCheckBox;
    BtnSelectAllTransitions: TButton;
    BtnClearTransitions: TButton;
    LblTransitionModeHint: TLabel;
    CheckListTransitions: TCheckListBox;
    LblMutterNotice: TLabel;

    BtnPrevWallpaper: TButton;
    BtnPauseResume: TButton;
    BtnNextWallpaper: TButton;
    BtnFavorite: TButton;
    BtnBlacklist: TButton;
    BtnOpenWallHavenPage: TButton;
    LblCurrentFile: TLabel;

    // Overlay controls
    ChkOverlayEnabled: TCheckBox;
    RadioCorner: TRadioGroup;
    LblDateFmt: TLabel;
    EditDateFmt: TEdit;
    LblTimeFmt: TLabel;
    EditTimeFmt: TEdit;
    ChkShowSeconds: TCheckBox;
    LblTimeFont: TLabel;
    ComboTimeFont: TComboBox;
    SpinTimeFontSize: TSpinEdit;
    BtnPickTimeFont: TButton;
    LblDateFont: TLabel;
    ComboDateFont: TComboBox;
    SpinDateFontSize: TSpinEdit;
    BtnPickDateFont: TButton;
    ChkOverlayTransparentBg: TCheckBox;
    LblOpacity: TLabel;
    TrackOpacity: TTrackBar;
    LblMarginX: TLabel;
    SpinMarginX: TSpinEdit;
    LblMarginY: TLabel;
    SpinMarginY: TSpinEdit;
    BtnApplyOverlayNow: TButton;
    GrpOverlayPreview: TGroupBox;
    PanelOverlayPreview: TPanel;
    PanelPreviewCard: TPanel;
    LblPreviewTime: TLabel;
    LblPreviewDate: TLabel;
    PanelPreviewTags: TPanel;
    LblPreviewTagsHdr: TLabel;
    LblPreviewTagsBody: TLabel;
    GrpTagOverlay: TGroupBox;
    ChkTagOverlayEnabled: TCheckBox;
    LblTagCorner: TLabel;
    ComboTagCorner: TComboBox;
    LblTagWidth: TLabel;
    SpinTagWidth: TSpinEdit;
    LblTagFontSize: TLabel;
    SpinTagFontSize: TSpinEdit;
    LblTagMaxCount: TLabel;
    SpinTagMaxCount: TSpinEdit;
    LblTagMarginX: TLabel;
    SpinTagMarginX: TSpinEdit;
    LblTagMarginY: TLabel;
    SpinTagMarginY: TSpinEdit;
    LblTagOverlayHint: TLabel;

    // System & Logs
    LblDetectedDE: TLabel;
    LblBackendMode: TLabel;
    ComboBackend: TComboBox;
    ChkStartMinimized: TCheckBox;
    ChkAutoStart: TCheckBox;
    ChkSmartPauseFullscreen: TCheckBox;
    ChkSmartPauseBattery: TCheckBox;
    ChkUseOpenGLEngine: TCheckBox;
    BtnOpenFavorites: TButton;
    BtnClearBlacklist: TButton;
    BtnSavePrefs: TButton;
    MemoLog: TMemo;

    // Non-visual components
    SelectDirDlg: TSelectDirectoryDialog;
    FontDlg: TFontDialog;
    TrayIcon1: TTrayIcon;
    TrayMenu: TPopupMenu;
    MnuNext: TMenuItem;
    MnuPrev: TMenuItem;
    MnuPause: TMenuItem;
    MnuFavorite: TMenuItem;
    MnuBlacklist: TMenuItem;
    MnuFetchWH: TMenuItem;
    MnuOpenWallHavenPage: TMenuItem;
    MnuToggleTagOverlay: TMenuItem;
    MnuOpenFavorites: TMenuItem;
    MnuShowPrefs: TMenuItem;
    MnuExit: TMenuItem;
    TickTimer: TTimer;
    PreviewTimer: TTimer;
    UniqueInstance1: TUniqueInstance;

    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure CheckListSourcesClick(Sender: TObject);
    procedure CheckListSourcesClickCheck(Sender: TObject);
    procedure CheckListSourcesDblClick(Sender: TObject);
    procedure BtnAddFolderClick(Sender: TObject);
    procedure ComboSourceProviderChange(Sender: TObject);
    procedure BtnAddWallHavenClick(Sender: TObject);
    procedure BtnRemoveSourceClick(Sender: TObject);
    procedure BtnScanAllSourcesClick(Sender: TObject);
    procedure BtnPrevWallpaperClick(Sender: TObject);
    procedure BtnPauseResumeClick(Sender: TObject);
    procedure BtnNextWallpaperClick(Sender: TObject);
    procedure BtnFavoriteClick(Sender: TObject);
    procedure BtnBlacklistClick(Sender: TObject);
    procedure BtnOpenFavoritesClick(Sender: TObject);
    procedure BtnClearBlacklistClick(Sender: TObject);
    procedure BtnApplyOverlayNowClick(Sender: TObject);
    procedure ChkOverlayTransparentBgChange(Sender: TObject);
    procedure ComboFontDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure BtnPickTimeFontClick(Sender: TObject);
    procedure BtnPickDateFontClick(Sender: TObject);
    procedure OverlayControlChange(Sender: TObject);
    procedure PreviewTimerTimer(Sender: TObject);
    procedure BtnFetchWallHavenClick(Sender: TObject);
    procedure BtnSavePrefsClick(Sender: TObject);
    procedure ChkAutoStartChange(Sender: TObject);
    procedure TransitionControlChange(Sender: TObject);
    procedure CheckListTransitionsDblClick(Sender: TObject);
    procedure BtnSelectAllTransitionsClick(Sender: TObject);
    procedure BtnClearTransitionsClick(Sender: TObject);
    procedure LblMutterNoticeClick(Sender: TObject);
    procedure TrackMaxLumChange(Sender: TObject);
    procedure TrackIconLumChange(Sender: TObject);
    procedure TickTimerTimer(Sender: TObject);
    procedure MnuOpenWallHavenPageClick(Sender: TObject);
    procedure MnuToggleTagOverlayClick(Sender: TObject);
    procedure MnuShowPrefsClick(Sender: TObject);
    procedure MnuExitClick(Sender: TObject);
    procedure TrayIcon1Click(Sender: TObject);
    procedure UniqueInstance1OtherInstance(Sender: TObject; ParamCount: Integer;
      const Parameters: array of string);
  private
    FConfig: TWallCycleConfig;
    FLuminanceCache: TLuminanceCache;
    FScanThread: TPlaylistScanThread;
    FFetchThread: TWallHavenFetchThread;
    FTagFetchThread: TWallHavenTagFetchThread;
    FTagFailedTimestamps: TStringList;
    FTagRedrawPending: Boolean;
    FPlaylist: TStringList;
    FHistory: TStringList;
    FHistoryPos: Integer;
    FMonitorImages: TStringList;
    FCurrentIndex: Integer;
    FCurrentSourceImage: string;
    FToggleSlot: Integer;
    FRemainingSeconds: Integer;
    FLastTickTime: TDateTime;
    FLastMinuteRendered: Word;
    FPaused: Boolean;
    FSmartPaused: Boolean;
    FSmartPauseReason: string;
    FLastSmartCheckTime: TDateTime;
    FAllowClose: Boolean;
    FTickBusy: Boolean;
    FApplyingOverlay: Boolean;
    FAutoSelectOnReady: Boolean;
    FLoadingUI: Boolean;
    FTransitionToken: Integer;
    FLastDailyRecheckAttemptUtc: Int64;
    FStartupRecheckPending: Boolean;
    FLiveEngineActiveLogged: Boolean;
    FLiveEngineFallbackLogged: Boolean;
    FSequentialTransIdx: Integer;
    FSoftTransTimer: TTimer;
    FSoftTransPrevBmp: TBitmap;
    FSoftTransNextBmp: TBitmap;
    FSoftTransStyle: TWallpaperTransition;
    FSoftTransRenderDir: string;
    FSoftTransStep: Integer;
    FSoftTransTotalSteps: Integer;
    FSoftTransToken: Integer;
    FSoftTransUseFastBMP: Boolean;
    FSoftTransBusy: Boolean;
    FAppImageEnableCmd: string;

    procedure LogMsg(const S: string);
    procedure ScheduleOverlayPreviewRefresh;
    procedure RefreshOverlayPreviewUI;
    function ShouldUseLiveEngine: Boolean;
    procedure SyncLiveEngineLifecycle(ForceRestartIfFailed: Boolean = False);
    procedure PollLiveEngineStatus;
    procedure CancelSoftwareTransition;
    function IsSoftwareTransitioning: Boolean;
    procedure SoftTransTimerTick(Sender: TObject);
    procedure PopulateTransitionChecklist;
    procedure UpdateTransitionModeUI;
    procedure UpdateMutterNotice;
    procedure CheckAppImageGnomeExtAsync(Data: PtrInt);
    procedure ShowAppImageGnomeExtDialog(const DestDir, EnableCmd: string);
    procedure AppImageCopyCmdBtnClick(Sender: TObject);
    procedure SyncChecklistFromConfig;
    procedure LoadUIToConfig;
    procedure ConfigToUI;
    procedure StopAsyncScan;
    procedure StartAsyncScan(SelectFirstOnReady: Boolean);
    procedure PollScanThread;
    procedure StopWallHavenFetch;
    procedure StartWallHavenFetch(SelectFirstOnReady, IsDailyAuto: Boolean);
    procedure PollWallHavenFetch;
    procedure StopTagFetch;
    procedure EnsureCurrentWallHavenTagsFetched;
    procedure PollTagFetch;
    procedure SetTagOverlayEnabled(AEnabled: Boolean);
    procedure CheckDailySourceRecheck(ForceStartupCheck: Boolean = False);
    procedure CheckSmartPause;
    procedure ScheduleNextTick;
    function GetCandidateDimensions(const FilePath: string; out ImgW, ImgH: Integer): Boolean;
    procedure GetDesiredOrientationForRect(MonW, MonH: Integer; out RequireMatch, WantPortrait: Boolean);
    function CandidateMatchesOrientation(const FilePath: string; RequireMatch, WantPortrait: Boolean): Boolean;
    function IsCandidateEligible(const Candidate: string; out Stats: TLuminanceStats): Boolean;
    procedure PickDistinctMonitorImages(const PrimaryPath: string; TargetList: TStrings);
    procedure RecordHistory(const FilePath: string);
    procedure NavigatePrevious;
    procedure AdvanceWallpaper(Step: Integer; AddToHistory: Boolean = True);
    procedure ApplyCurrentImageWithOverlay;
    procedure ApplyWallpaperWithTransition(const PrevSourceImage: string;
      PrevMonList: TStrings);
    procedure SaveCurrentFavorite;
    procedure BlacklistCurrentWallpaper;
    procedure UpdateBlacklistButton;
    procedure UpdateCurrentStatusUI;
    procedure UpdateLuminanceLabels;
    procedure PopulateSystemFonts;
    procedure SelectFontInCombo(CB: TComboBox; const FontName: string);
    function GetSelectedFontName(CB: TComboBox; const Fallback: string): string;
    function SafeSpinValue(SE: TSpinEdit; DefaultVal, MinVal, MaxVal: Integer): Integer;
    function GetSelectedOnlineProvider: TSourceKind;
    procedure SelectOnlineProviderUI(AKind: TSourceKind);
    procedure UpdateOnlineProviderPanels;
    function AddOrUpdateActiveOnlineProvider(AEnabled: Boolean): Boolean;
    function GetWallHavenCategoriesStr: string;
    function GetWallHavenPurityStr: string;
    function ResolveScreenMinRes: string;
    procedure SelectMinResInUI(const Val: string);
    function GetMinResFromUI: string;
    procedure SelectRatioInUI(const Val: string);
    function GetRatioFromUI: string;
    procedure UpdateWallHavenInfoActions;
    procedure OpenCurrentWallHavenPage;
    procedure SetPausedState(APaused: Boolean);
    procedure LoadAppAndTrayIcon;
    procedure HandleCommandArgs(const Args: array of string; FromOtherInstance: Boolean);
  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

procedure TMainForm.PopulateSystemFonts;
var
  I: Integer;
begin
  ComboTimeFont.Items.BeginUpdate;
  ComboDateFont.Items.BeginUpdate;
  try
    ComboTimeFont.Items.Clear;
    ComboDateFont.Items.Clear;
    ComboTimeFont.Items.Add('Sans');
    ComboDateFont.Items.Add('Sans');
    for I := 0 to Screen.Fonts.Count - 1 do
    begin
      if not SameText(Screen.Fonts[I], 'Sans') then
      begin
        ComboTimeFont.Items.Add(Screen.Fonts[I]);
        ComboDateFont.Items.Add(Screen.Fonts[I]);
      end;
    end;
  finally
    ComboDateFont.Items.EndUpdate;
    ComboTimeFont.Items.EndUpdate;
  end;
end;

procedure TMainForm.SelectFontInCombo(CB: TComboBox; const FontName: string);
var
  CleanName: string;
  I, Idx: Integer;
begin
  CleanName := Trim(FontName);
  if CleanName = '' then CleanName := 'Sans';

  Idx := -1;
  for I := 0 to CB.Items.Count - 1 do
  begin
    if SameText(CB.Items[I], CleanName) then
    begin
      Idx := I;
      Break;
    end;
  end;

  if Idx < 0 then
    Idx := CB.Items.Add(CleanName);
  CB.ItemIndex := Idx;
end;

function TMainForm.GetSelectedFontName(CB: TComboBox; const Fallback: string): string;
begin
  Result := '';
  if CB <> nil then
  begin
    if (CB.ItemIndex >= 0) and (CB.ItemIndex < CB.Items.Count) then
      Result := Trim(CB.Items[CB.ItemIndex])
    else
      Result := Trim(CB.Text);
  end;

  if Result = '' then
    Result := Fallback;
end;

function TMainForm.SafeSpinValue(SE: TSpinEdit; DefaultVal, MinVal, MaxVal: Integer): Integer;
var
  V: Integer;
begin
  Result := EnsureRange(DefaultVal, MinVal, MaxVal);
  if SE = nil then Exit;
  try
    V := SE.Value;
    Result := EnsureRange(V, MinVal, MaxVal);
  except
    Result := EnsureRange(DefaultVal, MinVal, MaxVal);
  end;
end;

procedure TMainForm.SelectMinResInUI(const Val: string);
var
  LowVal: string;
  I: Integer;
begin
  LowVal := LowerCase(Trim(Val));
  if (LowVal = '') or (LowVal = 'any') then
  begin
    ComboMinRes.ItemIndex := 1;
    Exit;
  end;
  if LowVal = 'auto' then
  begin
    ComboMinRes.ItemIndex := 0;
    Exit;
  end;
  for I := 2 to ComboMinRes.Items.Count - 1 do
  begin
    if SameText(ComboMinRes.Items[I], LowVal) then
    begin
      ComboMinRes.ItemIndex := I;
      Exit;
    end;
  end;
  ComboMinRes.ItemIndex := 0;
end;

function TMainForm.GetMinResFromUI: string;
begin
  if ComboMinRes.ItemIndex <= 0 then
    Result := 'auto'
  else if ComboMinRes.ItemIndex = 1 then
    Result := 'any'
  else
    Result := ComboMinRes.Items[ComboMinRes.ItemIndex];
end;

procedure TMainForm.SelectRatioInUI(const Val: string);
var
  LowVal: string;
  I: Integer;
begin
  LowVal := LowerCase(Trim(Val));
  if (LowVal = '') or (LowVal = 'any') then
  begin
    ComboRatio.ItemIndex := 0;
    Exit;
  end;
  for I := 1 to ComboRatio.Items.Count - 1 do
  begin
    if SameText(ComboRatio.Items[I], LowVal) then
    begin
      ComboRatio.ItemIndex := I;
      Exit;
    end;
  end;
  ComboRatio.ItemIndex := 0;
end;

function TMainForm.GetRatioFromUI: string;
begin
  if ComboRatio.ItemIndex <= 0 then
    Result := ''
  else
    Result := ComboRatio.Items[ComboRatio.ItemIndex];
end;

function TMainForm.ResolveScreenMinRes: string;
var
  W, H: Integer;
begin
  if SameText(FConfig.WallHavenAtLeast, 'any') then Exit('');
  if not SameText(FConfig.WallHavenAtLeast, 'auto') then
    Exit(FConfig.WallHavenAtLeast);

  GetTargetScreenSize(W, H);
  if (W >= 800) and (H >= 600) then
    Result := Format('%dx%d', [W, H])
  else
    Result := '1920x1080';
end;

function TMainForm.ShouldUseLiveEngine: Boolean;
begin
  Result := FConfig.UseOpenGLEngine or (FConfig.LinuxBackend = lbOpenGLLayer);
end;

procedure TMainForm.SyncLiveEngineLifecycle(ForceRestartIfFailed: Boolean);
var
  St: TLiveEngineStatus;
  Msg: string;
begin
  St := GetLiveEngineStatus(Msg);
  if ShouldUseLiveEngine then
  begin
    if (St = lesFailed) and ForceRestartIfFailed then
    begin
      StopLiveWallpaperEngine;
      St := lesStopped;
    end;
    if St = lesStopped then
    begin
      FLiveEngineActiveLogged := False;
      FLiveEngineFallbackLogged := False;
      StartLiveWallpaperEngine;
    end;
  end
  else
  begin
    if St <> lesStopped then
    begin
      StopLiveWallpaperEngine;
      LogMsg('OpenGL 3.3 Live Engine stopped (using classic OS wallpaper backend).');
    end;
    FLiveEngineActiveLogged := False;
    FLiveEngineFallbackLogged := False;
  end;
end;

procedure TMainForm.PollLiveEngineStatus;
var
  St: TLiveEngineStatus;
  Msg: string;
  ShaderLogs: TStringList;
  I: Integer;
begin
  if not ShouldUseLiveEngine then Exit;
  St := GetLiveEngineStatus(Msg);
  if (St = lesReady) and (not FLiveEngineActiveLogged) then
  begin
    FLiveEngineActiveLogged := True;
    LogMsg('OpenGL 3.3 Live Engine active: ' + Msg);
  end
  else if (St = lesFailed) and (not FLiveEngineFallbackLogged) then
  begin
    FLiveEngineFallbackLogged := True;
    LogMsg('OpenGL 3.3 Live Engine unavailable (' + Msg + ') — using classic OS backend fallback.');
  end;

  ShaderLogs := TStringList.Create;
  try
    DrainShaderEngineLogs(ShaderLogs);
    for I := 0 to ShaderLogs.Count - 1 do
      LogMsg(ShaderLogs[I]);
  finally
    ShaderLogs.Free;
  end;
end;

procedure TMainForm.CancelSoftwareTransition;
begin
  if Assigned(FSoftTransTimer) then
    FSoftTransTimer.Enabled := False;
  FreeAndNil(FSoftTransPrevBmp);
  FreeAndNil(FSoftTransNextBmp);
  FSoftTransStep := 0;
  FSoftTransTotalSteps := 0;
  FSoftTransBusy := False;
end;

function TMainForm.IsSoftwareTransitioning: Boolean;
begin
  Result := Assigned(FSoftTransTimer) and FSoftTransTimer.Enabled and (FSoftTransNextBmp <> nil);
end;

procedure TMainForm.SoftTransTimerTick(Sender: TObject);
var
  Progress, Eased: Double;
  RenderedPath: string;
  Res: TBackendResult;
begin
  if FSoftTransBusy then Exit;
  if FAllowClose or Application.Terminated or (FSoftTransToken <> FTransitionToken) or
     (FSoftTransNextBmp = nil) then
  begin
    CancelSoftwareTransition;
    Exit;
  end;

  FSoftTransBusy := True;
  try
    if (FSoftTransPrevBmp <> nil) and (FSoftTransStep < FSoftTransTotalSteps) then
    begin
      Progress := FSoftTransStep / FSoftTransTotalSteps;
      Eased := Progress * Progress * (3.0 - 2.0 * Progress);
      if RenderTransitionStep(FSoftTransPrevBmp, FSoftTransNextBmp,
           FSoftTransStyle, Eased, FSoftTransRenderDir,
           FSoftTransUseFastBMP, FToggleSlot, RenderedPath) then
        ApplySystemWallpaper(RenderedPath, FConfig.LinuxBackend,
          wtNone, 0, FConfig.MultiMonitorMode);
      Inc(FSoftTransStep);
      Exit;
    end;

    if Assigned(FSoftTransTimer) then
      FSoftTransTimer.Enabled := False;

    if RenderWallpaperFromBitmap(FSoftTransNextBmp, FSoftTransRenderDir,
         False, FToggleSlot, RenderedPath) then
    begin
      Res := ApplySystemWallpaper(RenderedPath, FConfig.LinuxBackend,
        wtNone, 0, FConfig.MultiMonitorMode);
      if Res.Success then
        UpdateCurrentStatusUI
      else
        LogMsg('Backend error [' + Res.BackendName + ']: ' + Res.Message);
    end;

    CancelSoftwareTransition;
  finally
    FSoftTransBusy := False;
  end;
end;

procedure TMainForm.FormCreate(Sender: TObject);
var
  CacheFile: string;
  InitArgs: array of string;
  I: Integer;
begin
  // TUniqueInstance.Loaded sets Application.Terminated when an existing
  // instance (or a stale SimpleIPC pipe for 'WallCycle_SingleInstance') is
  // detected. Bail out immediately so we don't spawn a second OpenGL layer
  // or background scanner thread only to tear it down on Application.Run.
  if Application.Terminated then
  begin
    {$IFDEF UNIX}
    try
      WriteLn(StdErr,
        'WallCycle: another instance is already running (or stale IPC pipe for "WallCycle_SingleInstance"); exiting.');
    except
    end;
    {$ENDIF}
    Exit;
  end;

  FConfig := TWallCycleConfig.Create;
  FConfig.Load;

  CacheFile := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'luminance_cache.json';
  FLuminanceCache := TLuminanceCache.Create(CacheFile);
  FLuminanceCache.Load;

  FScanThread := nil;
  FFetchThread := nil;
  FTagFetchThread := nil;
  FTagFailedTimestamps := TStringList.Create;
  FTagFailedTimestamps.CaseSensitive := False;
  FTagRedrawPending := False;
  FPlaylist := TStringList.Create;
  FHistory := TStringList.Create;
  FHistoryPos := -1;
  FMonitorImages := TStringList.Create;
  FCurrentIndex := -1;
  FToggleSlot := 0;
  FSequentialTransIdx := 0;
  FRemainingSeconds := FConfig.IntervalMinutes * 60;
  FLastTickTime := Now;
  FLastMinuteRendered := 99;
  FPaused := False;
  FSmartPaused := False;
  FSmartPauseReason := '';
  FLastSmartCheckTime := 0;
  FAllowClose := False;
  FTickBusy := False;
  FApplyingOverlay := False;
  FAutoSelectOnReady := False;
  FLoadingUI := False;
  FTransitionToken := 0;
  FLastDailyRecheckAttemptUtc := 0;
  FStartupRecheckPending := True;
  FLiveEngineActiveLogged := False;
  FLiveEngineFallbackLogged := False;
  FSoftTransPrevBmp := nil;
  FSoftTransNextBmp := nil;
  FSoftTransStyle := wtNone;
  FSoftTransRenderDir := '';
  FSoftTransStep := 0;
  FSoftTransTotalSteps := 0;
  FSoftTransToken := 0;
  FSoftTransUseFastBMP := False;
  FSoftTransBusy := False;
  FSoftTransTimer := TTimer.Create(Self);
  FSoftTransTimer.Enabled := False;
  FSoftTransTimer.Interval := 40;
  FSoftTransTimer.OnTimer := @SoftTransTimerTick;

  Randomize;
  PopulateSystemFonts;
  PopulateTransitionChecklist;
  ConfigToUI;
  LblDetectedDE.Caption := 'Detected environment: ' + DetectDesktopEnvironment(FConfig.LinuxBackend);
  UpdateMutterNotice;

  SyncLiveEngineLifecycle;

  LoadAppAndTrayIcon;
  TrayIcon1.Hint := 'WallCycle — Click: next wallpaper';
  TrayIcon1.Visible := True;
  UpdateWallHavenInfoActions;
  UpdateBlacklistButton;

  StartAsyncScan(True);

  if FConfig.StartMinimized then
  begin
    Application.ShowMainForm := False;
    Visible := False;
  end;

  if ParamCount > 0 then
  begin
    SetLength(InitArgs, ParamCount);
    for I := 1 to ParamCount do
      InitArgs[I - 1] := ParamStr(I);
    HandleCommandArgs(InitArgs, False);
  end;

  {$IFDEF LINUX}
  if not Application.Terminated then
    Application.QueueAsyncCall(@CheckAppImageGnomeExtAsync, 0);
  {$ENDIF}
end;

procedure TMainForm.FormDestroy(Sender: TObject);
begin
  FAllowClose := True;
  Inc(FTransitionToken);
  CancelSoftwareTransition;
  if Assigned(TickTimer) then
    TickTimer.Enabled := False;
  if Assigned(PreviewTimer) then
    PreviewTimer.Enabled := False;
  StopTagFetch;
  StopWallHavenFetch;
  StopAsyncScan;
  StopLiveWallpaperEngine;
  FreeAndNil(FTagFailedTimestamps);
  FreeAndNil(FMonitorImages);
  FreeAndNil(FHistory);
  FreeAndNil(FPlaylist);
  FreeAndNil(FLuminanceCache);
  FreeAndNil(FConfig);
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if not FAllowClose then
  begin
    CanClose := False;
    Hide;
    TrayIcon1.ShowBalloonHint;
  end;
end;

procedure TMainForm.LoadAppAndTrayIcon;
var
  AppDir, IcoPath, PngPath: string;
  Candidates: array[0..4] of string;
  Idx: Integer;
  Pic: TPicture;
  TempBmp: TBitmap;
  IL: TImageList;
begin
  if Application.Icon.Empty then
  begin
    try
      Application.Icon.LoadFromResourceName(HInstance, 'MAINICON');
    except
    end;
  end;

  AppDir := ExtractFilePath(ParamStr(0));
  if Application.Icon.Empty then
  begin
    IcoPath := AppDir + 'WallCycle.ico';
    if not FileExists(IcoPath) then
      IcoPath := ExpandFileName(AppDir + '..' + DirectorySeparator + 'WallCycle.ico');
    if FileExists(IcoPath) then
    begin
      try
        Application.Icon.LoadFromFile(IcoPath);
      except
      end;
    end;
  end;

  if Application.Icon.Empty then
  begin
    Candidates[0] := AppDir + 'wallcycle.png';
    Candidates[1] := ExpandFileName(AppDir + '..' + DirectorySeparator + 'wallcycle.png');
    Candidates[2] := ExpandFileName(AppDir + '..' + DirectorySeparator + 'share' +
      DirectorySeparator + 'icons' + DirectorySeparator + 'hicolor' +
      DirectorySeparator + '512x512' + DirectorySeparator + 'apps' +
      DirectorySeparator + 'wallcycle.png');
    Candidates[3] := '/usr/share/icons/hicolor/512x512/apps/wallcycle.png';
    Candidates[4] := '/usr/share/pixmaps/wallcycle.png';

    PngPath := '';
    for Idx := Low(Candidates) to High(Candidates) do
    begin
      if FileExists(Candidates[Idx]) then
      begin
        PngPath := Candidates[Idx];
        Break;
      end;
    end;

    if PngPath <> '' then
    begin
      Pic := TPicture.Create;
      TempBmp := TBitmap.Create;
      try
        try
          Pic.LoadFromFile(PngPath);
          if (Pic.Width > 0) and (Pic.Height > 0) then
          begin
            TempBmp.Assign(Pic.Graphic);
            IL := TImageList.CreateSize(TempBmp.Width, TempBmp.Height);
            try
              IL.Add(TempBmp, nil);
              IL.GetIcon(0, Application.Icon);
            finally
              IL.Free;
            end;
          end;
        except
        end;
      finally
        TempBmp.Free;
        Pic.Free;
      end;
    end;
  end;

  if Application.Icon.Empty then
  begin
    try
      LoadEmbeddedAppIcon(Application.Icon);
    except
    end;
  end;

  if not Application.Icon.Empty then
  begin
    Self.Icon.Assign(Application.Icon);
    TrayIcon1.Icon.Assign(Application.Icon);
  end;
end;

procedure TMainForm.LogMsg(const S: string);
begin
  MemoLog.Lines.Add(FormatDateTime('[hh:nn:ss] ', Now) + S);
  if MemoLog.Lines.Count > 250 then
    MemoLog.Lines.Delete(0);
end;

procedure TMainForm.PopulateTransitionChecklist;
var
  T: TWallpaperTransition;
begin
  CheckListTransitions.Items.BeginUpdate;
  try
    CheckListTransitions.Items.Clear;
    for T := wtFade to wtMosaicOverlay do
      CheckListTransitions.Items.Add(TransitionLabel(T));
  finally
    CheckListTransitions.Items.EndUpdate;
  end;
end;

procedure TMainForm.UpdateTransitionModeUI;
var
  I, CheckedCount: Integer;
  SingleName: string;
begin
  CheckedCount := 0;
  SingleName := '';
  for I := 0 to CheckListTransitions.Items.Count - 1 do
  begin
    if CheckListTransitions.Checked[I] then
    begin
      Inc(CheckedCount);
      if CheckedCount = 1 then
        SingleName := CheckListTransitions.Items[I];
    end;
  end;

  ChkRandomTransition.Enabled := CheckedCount >= 2;
  BtnClearTransitions.Enabled := CheckedCount > 0;
  BtnSelectAllTransitions.Enabled := CheckedCount < CheckListTransitions.Items.Count;

  if CheckedCount = 0 then
    LblTransitionModeHint.Caption := 'Mode: Immediate change (no transition selected)'
  else if CheckedCount = 1 then
    LblTransitionModeHint.Caption := 'Mode: Fixed effect — ' + SingleName
  else if ChkRandomTransition.Checked then
    LblTransitionModeHint.Caption := Format('Mode: Random pick across %d selected effects', [CheckedCount])
  else
    LblTransitionModeHint.Caption := Format('Mode: Sequential cycle across %d selected effects', [CheckedCount]);
end;

procedure TMainForm.SyncChecklistFromConfig;
var
  I: Integer;
  Src: TWallpaperSource;
begin
  CheckListSources.Items.BeginUpdate;
  try
    CheckListSources.Items.Clear;
    for I := 0 to FConfig.Sources.Count - 1 do
    begin
      Src := FConfig.GetSource(I);
      CheckListSources.Items.Add(Src.DisplayLabel);
      CheckListSources.Checked[I] := Src.Enabled;
    end;
  finally
    CheckListSources.Items.EndUpdate;
  end;
end;

procedure TMainForm.UpdateBlacklistButton;
begin
  BtnClearBlacklist.Caption := Format('Clear Blacklist (%d)', [FConfig.BlacklistedItems.Count]);
  BtnClearBlacklist.Enabled := FConfig.BlacklistedItems.Count > 0;
end;

procedure TMainForm.UpdateCurrentStatusUI;
var
  BaseLabel, TooltipText: string;
begin
  if (FCurrentSourceImage = '') then
    BaseLabel := 'Active wallpaper: none'
  else if (FMonitorImages.Count > 1) and (FConfig.MultiMonitorMode = mmIndependent) then
    BaseLabel := Format('Active (%d monitors): %s', [FMonitorImages.Count, ExtractFileName(FCurrentSourceImage)])
  else
    BaseLabel := 'Active wallpaper: ' + ExtractFileName(FCurrentSourceImage);

  if ShouldUseLiveEngine and IsLiveEngineReady then
    BaseLabel := BaseLabel + '  [OpenGL 3.3]';

  if FPaused then
    BaseLabel := BaseLabel + '  [Paused]'
  else if FSmartPaused then
    BaseLabel := BaseLabel + '  [Smart Pause: ' + FSmartPauseReason + ']';

  LblCurrentFile.Caption := BaseLabel;

  if FCurrentSourceImage <> '' then
    TooltipText := 'WallCycle — ' + ExtractFileName(FCurrentSourceImage)
  else
    TooltipText := 'WallCycle — Click: next wallpaper';

  if FPaused then
    TooltipText := TooltipText + ' [Paused]'
  else if FSmartPaused then
    TooltipText := TooltipText + ' [Smart Pause]';

  if Length(TooltipText) > 120 then
    TooltipText := Copy(TooltipText, 1, 117) + '...';
  TrayIcon1.Hint := TooltipText;
end;

procedure TMainForm.ConfigToUI;
var
  I: Integer;
  T: TWallpaperTransition;
begin
  FLoadingUI := True;
  try
    SyncChecklistFromConfig;
    ChkSubfolders.Checked := FConfig.IncludeSubfolders;
    ChkShuffle.Checked := FConfig.ShuffleOrder;
    SpinIntervalMin.Value := FConfig.IntervalMinutes;
    for I := 0 to CheckListTransitions.Items.Count - 1 do
    begin
      T := TWallpaperTransition(Ord(wtFade) + I);
      CheckListTransitions.Checked[I] :=
        FConfig.EnabledTransitions.IndexOf(TransitionToStr(T)) >= 0;
    end;
    ChkRandomTransition.Checked := FConfig.RandomTransition;
    UpdateTransitionModeUI;
    SpinTransitionMs.Value := EnsureRange(FConfig.TransitionDurationMs,
      SpinTransitionMs.MinValue, SpinTransitionMs.MaxValue);
    ComboMultiMonitor.ItemIndex := EnsureRange(Ord(FConfig.MultiMonitorMode), 0, ComboMultiMonitor.Items.Count - 1);
    if Assigned(ComboFitMode) and (ComboFitMode.Items.Count > 0) then
      ComboFitMode.ItemIndex := EnsureRange(Ord(FConfig.WallpaperFitMode), 0, ComboFitMode.Items.Count - 1);
    if Assigned(ComboOrientation) and (ComboOrientation.Items.Count > 0) then
      ComboOrientation.ItemIndex := EnsureRange(Ord(FConfig.OrientationPreference), 0, ComboOrientation.Items.Count - 1);
    ChkDailyRecheck.Checked := FConfig.DailySourceRecheck;

    EditApiKey.Text := FConfig.WallHavenApiKey;
    if ComboSorting.Items.Count > 0 then ComboSorting.ItemIndex := 0;
    if Assigned(ComboSourceProvider) and (ComboSourceProvider.Items.Count > 0) then
      ComboSourceProvider.ItemIndex := 0;
    if Assigned(ComboBingMarket) and (ComboBingMarket.Items.Count > 0) then
      ComboBingMarket.ItemIndex := 0;
    if Assigned(ComboBimgMarket) and (ComboBimgMarket.Items.Count > 0) then
      ComboBimgMarket.ItemIndex := 0;
    if Assigned(ComboBimgMode) and (ComboBimgMode.Items.Count > 0) then
      ComboBimgMode.ItemIndex := 0;
    if Assigned(ComboNasaMode) and (ComboNasaMode.Items.Count > 0) then
      ComboNasaMode.ItemIndex := 0;
    if Assigned(ComboTenWpCategory) and (ComboTenWpCategory.Items.Count > 0) then
      ComboTenWpCategory.ItemIndex := 0;
    if Assigned(ComboTenWpMode) and (ComboTenWpMode.Items.Count > 0) then
      ComboTenWpMode.ItemIndex := 0;
    if Assigned(ComboTenWpRes) and (ComboTenWpRes.Items.Count > 0) then
      ComboTenWpRes.ItemIndex := 0;
    UpdateOnlineProviderPanels;
    SelectMinResInUI(FConfig.WallHavenAtLeast);
    SelectRatioInUI(FConfig.WallHavenRatio);
    ChkCatGeneral.Checked := (Length(FConfig.WallHavenCategories) < 1) or (FConfig.WallHavenCategories[1] = '1');
    ChkCatAnime.Checked := (Length(FConfig.WallHavenCategories) >= 2) and (FConfig.WallHavenCategories[2] = '1');
    ChkCatPeople.Checked := (Length(FConfig.WallHavenCategories) >= 3) and (FConfig.WallHavenCategories[3] = '1');
    ChkPurSFW.Checked := (Length(FConfig.WallHavenPurity) < 1) or (FConfig.WallHavenPurity[1] = '1');
    ChkPurSketchy.Checked := (Length(FConfig.WallHavenPurity) >= 2) and (FConfig.WallHavenPurity[2] = '1');
    ChkPurNSFW.Checked := (Length(FConfig.WallHavenPurity) >= 3) and (FConfig.WallHavenPurity[3] = '1');
    SpinMaxPages.Value := EnsureRange(FConfig.WallHavenMaxPages, SpinMaxPages.MinValue, SpinMaxPages.MaxValue);
    SpinMaxCached.Value := EnsureRange(FConfig.WallHavenMaxCached, SpinMaxCached.MinValue, SpinMaxCached.MaxValue);

    ChkDarkFilter.Checked := FConfig.DarkFilterEnabled;
    TrackMaxLum.Position := Round(FConfig.MaxLuminance * 100);
    ChkIconZone.Checked := FConfig.CheckIconZone;
    TrackIconLum.Position := Round(FConfig.IconZoneMaxLuminance * 100);
    UpdateLuminanceLabels;

    if Assigned(ChkOverlayEnabled) then
      ChkOverlayEnabled.Checked := FConfig.OverlayEnabled;
    if Assigned(RadioCorner) and (RadioCorner.Items.Count > 0) then
      RadioCorner.ItemIndex := EnsureRange(Ord(FConfig.OverlayCorner), 0, RadioCorner.Items.Count - 1);
    if Assigned(EditDateFmt) then
      EditDateFmt.Text := FConfig.OverlayDateFormat;
    if Assigned(EditTimeFmt) then
      EditTimeFmt.Text := FConfig.OverlayTimeFormat;
    if Assigned(ChkShowSeconds) then
      ChkShowSeconds.Checked := FConfig.OverlayShowSeconds;
    if Assigned(ComboTimeFont) then
      SelectFontInCombo(ComboTimeFont, FConfig.OverlayTimeFontName);
    if Assigned(SpinTimeFontSize) then
      SpinTimeFontSize.Value := EnsureRange(FConfig.OverlayTimeFontSize, SpinTimeFontSize.MinValue, SpinTimeFontSize.MaxValue);
    if Assigned(ComboDateFont) then
      SelectFontInCombo(ComboDateFont, FConfig.OverlayDateFontName);
    if Assigned(SpinDateFontSize) then
      SpinDateFontSize.Value := EnsureRange(FConfig.OverlayDateFontSize, SpinDateFontSize.MinValue, SpinDateFontSize.MaxValue);
    if Assigned(ChkOverlayTransparentBg) then
      ChkOverlayTransparentBg.Checked := FConfig.OverlayTransparentBg;
    if Assigned(TrackOpacity) then
    begin
      TrackOpacity.Position := EnsureRange(Integer(FConfig.OverlayBackdropOpacity), TrackOpacity.Min, TrackOpacity.Max);
      TrackOpacity.Enabled := not FConfig.OverlayTransparentBg;
    end;
    if Assigned(LblOpacity) then
      LblOpacity.Enabled := not FConfig.OverlayTransparentBg;
    if Assigned(SpinMarginX) then
      SpinMarginX.Value := EnsureRange(FConfig.OverlayMarginX, SpinMarginX.MinValue, SpinMarginX.MaxValue);
    if Assigned(SpinMarginY) then
      SpinMarginY.Value := EnsureRange(FConfig.OverlayMarginY, SpinMarginY.MinValue, SpinMarginY.MaxValue);

    if Assigned(ChkTagOverlayEnabled) then
      ChkTagOverlayEnabled.Checked := FConfig.TagOverlayEnabled;
    if Assigned(ComboTagCorner) and (ComboTagCorner.Items.Count > 0) then
      ComboTagCorner.ItemIndex := EnsureRange(Ord(FConfig.TagOverlayCorner), 0, ComboTagCorner.Items.Count - 1);
    if Assigned(SpinTagWidth) then
      SpinTagWidth.Value := EnsureRange(FConfig.TagOverlayWidthPx, SpinTagWidth.MinValue, SpinTagWidth.MaxValue);
    if Assigned(SpinTagFontSize) then
      SpinTagFontSize.Value := EnsureRange(FConfig.TagOverlayFontSize, SpinTagFontSize.MinValue, SpinTagFontSize.MaxValue);
    if Assigned(SpinTagMaxCount) then
      SpinTagMaxCount.Value := EnsureRange(FConfig.TagOverlayMaxTags, SpinTagMaxCount.MinValue, SpinTagMaxCount.MaxValue);
    if Assigned(SpinTagMarginX) then
      SpinTagMarginX.Value := EnsureRange(FConfig.TagOverlayMarginX, SpinTagMarginX.MinValue, SpinTagMarginX.MaxValue);
    if Assigned(SpinTagMarginY) then
      SpinTagMarginY.Value := EnsureRange(FConfig.TagOverlayMarginY, SpinTagMarginY.MinValue, SpinTagMarginY.MaxValue);
    if Assigned(MnuToggleTagOverlay) then
      MnuToggleTagOverlay.Checked := FConfig.TagOverlayEnabled;

    ComboBackend.ItemIndex := EnsureRange(Ord(FConfig.LinuxBackend), 0, ComboBackend.Items.Count - 1);
    ChkUseOpenGLEngine.Checked := FConfig.UseOpenGLEngine;
    ChkStartMinimized.Checked := FConfig.StartMinimized;
    ChkAutoStart.Checked := IsAutoStartEnabled or FConfig.AutoStart;
    ChkSmartPauseFullscreen.Checked := FConfig.SmartPauseFullscreen;
    ChkSmartPauseBattery.Checked := FConfig.SmartPauseOnBattery;
    UpdateBlacklistButton;
  finally
    FLoadingUI := False;
  end;
  ScheduleOverlayPreviewRefresh;
end;

function TMainForm.GetWallHavenCategoriesStr: string;
begin
  Result := '';
  if ChkCatGeneral.Checked then Result := Result + '1' else Result := Result + '0';
  if ChkCatAnime.Checked then Result := Result + '1' else Result := Result + '0';
  if ChkCatPeople.Checked then Result := Result + '1' else Result := Result + '0';
  if Result = '000' then Result := '100';
end;

function TMainForm.GetWallHavenPurityStr: string;
begin
  Result := '';
  if ChkPurSFW.Checked then Result := Result + '1' else Result := Result + '0';
  if ChkPurSketchy.Checked then Result := Result + '1' else Result := Result + '0';
  if ChkPurNSFW.Checked then Result := Result + '1' else Result := Result + '0';
  if Result = '000' then Result := '100';
end;

procedure TMainForm.LoadUIToConfig;
var
  I: Integer;
begin
  for I := 0 to Min(CheckListSources.Count, FConfig.Sources.Count) - 1 do
    FConfig.GetSource(I).Enabled := CheckListSources.Checked[I];

  FConfig.IncludeSubfolders := ChkSubfolders.Checked;
  FConfig.ShuffleOrder := ChkShuffle.Checked;
  FConfig.IntervalMinutes := SpinIntervalMin.Value;
  FConfig.EnabledTransitions.Clear;
  for I := 0 to CheckListTransitions.Items.Count - 1 do
  begin
    if CheckListTransitions.Checked[I] then
      FConfig.EnabledTransitions.Add(TransitionToStr(TWallpaperTransition(Ord(wtFade) + I)));
  end;
  FConfig.RandomTransition := ChkRandomTransition.Checked;
  if FConfig.EnabledTransitions.Count = 0 then
    FConfig.TransitionStyle := wtNone
  else
    FConfig.TransitionStyle := StrToTransition(FConfig.EnabledTransitions[0]);
  FConfig.TransitionDurationMs := SpinTransitionMs.Value;
  if ComboMultiMonitor.ItemIndex >= 0 then
    FConfig.MultiMonitorMode := TMultiMonitorMode(ComboMultiMonitor.ItemIndex);
  if Assigned(ComboFitMode) and (ComboFitMode.ItemIndex >= 0) then
    FConfig.WallpaperFitMode := TWallpaperFitMode(EnsureRange(ComboFitMode.ItemIndex, Ord(wfSmartAuto), Ord(wfStretch)));
  if Assigned(ComboOrientation) and (ComboOrientation.ItemIndex >= 0) then
    FConfig.OrientationPreference := TOrientationPreference(EnsureRange(ComboOrientation.ItemIndex, Ord(opAny), Ord(opPortrait)));
  FConfig.DailySourceRecheck := ChkDailyRecheck.Checked;

  FConfig.WallHavenApiKey := Trim(EditApiKey.Text);
  FConfig.WallHavenAtLeast := GetMinResFromUI;
  FConfig.WallHavenRatio := GetRatioFromUI;
  FConfig.WallHavenCategories := GetWallHavenCategoriesStr;
  FConfig.WallHavenPurity := GetWallHavenPurityStr;
  FConfig.WallHavenMaxPages := SpinMaxPages.Value;
  FConfig.WallHavenMaxCached := SpinMaxCached.Value;

  FConfig.DarkFilterEnabled := ChkDarkFilter.Checked;
  FConfig.MaxLuminance := TrackMaxLum.Position / 100.0;
  FConfig.CheckIconZone := ChkIconZone.Checked;
  FConfig.IconZoneMaxLuminance := TrackIconLum.Position / 100.0;

  if Assigned(ChkOverlayEnabled) then
    FConfig.OverlayEnabled := ChkOverlayEnabled.Checked;
  if Assigned(RadioCorner) and (RadioCorner.ItemIndex >= 0) then
    FConfig.OverlayCorner := TOverlayCorner(EnsureRange(RadioCorner.ItemIndex, Ord(ocTopLeft), Ord(ocBottomRight)));
  if Assigned(EditDateFmt) then
    FConfig.OverlayDateFormat := EditDateFmt.Text;
  if Assigned(EditTimeFmt) then
    FConfig.OverlayTimeFormat := EditTimeFmt.Text;
  if Assigned(ChkShowSeconds) then
    FConfig.OverlayShowSeconds := ChkShowSeconds.Checked;
  FConfig.OverlayTimeFontName := GetSelectedFontName(ComboTimeFont, 'Sans');
  FConfig.OverlayTimeFontSize := SafeSpinValue(SpinTimeFontSize, FConfig.OverlayTimeFontSize, 10, 144);
  FConfig.OverlayDateFontName := GetSelectedFontName(ComboDateFont, 'Sans');
  FConfig.OverlayDateFontSize := SafeSpinValue(SpinDateFontSize, FConfig.OverlayDateFontSize, 8, 96);
  if Assigned(ChkOverlayTransparentBg) then
    FConfig.OverlayTransparentBg := ChkOverlayTransparentBg.Checked;
  if Assigned(TrackOpacity) then
    FConfig.OverlayBackdropOpacity := Byte(EnsureRange(TrackOpacity.Position, 0, 255));
  FConfig.OverlayMarginX := SafeSpinValue(SpinMarginX, FConfig.OverlayMarginX, 0, 400);
  FConfig.OverlayMarginY := SafeSpinValue(SpinMarginY, FConfig.OverlayMarginY, 0, 400);

  if Assigned(ChkTagOverlayEnabled) then
    FConfig.TagOverlayEnabled := ChkTagOverlayEnabled.Checked;
  if Assigned(ComboTagCorner) and (ComboTagCorner.ItemIndex >= 0) then
    FConfig.TagOverlayCorner := TOverlayCorner(EnsureRange(ComboTagCorner.ItemIndex, Ord(ocTopLeft), Ord(ocBottomRight)));
  FConfig.TagOverlayWidthPx := SafeSpinValue(SpinTagWidth, FConfig.TagOverlayWidthPx, 160, 1600);
  FConfig.TagOverlayFontSize := SafeSpinValue(SpinTagFontSize, FConfig.TagOverlayFontSize, 8, 36);
  FConfig.TagOverlayMaxTags := SafeSpinValue(SpinTagMaxCount, FConfig.TagOverlayMaxTags, 0, 100);
  FConfig.TagOverlayMarginX := SafeSpinValue(SpinTagMarginX, FConfig.TagOverlayMarginX, 0, 400);
  FConfig.TagOverlayMarginY := SafeSpinValue(SpinTagMarginY, FConfig.TagOverlayMarginY, 0, 400);
  if Assigned(MnuToggleTagOverlay) then
    MnuToggleTagOverlay.Checked := FConfig.TagOverlayEnabled;

  if ComboBackend.ItemIndex >= 0 then
    FConfig.LinuxBackend := TLinuxBackendMode(ComboBackend.ItemIndex);
  FConfig.UseOpenGLEngine := ChkUseOpenGLEngine.Checked;
  FConfig.StartMinimized := ChkStartMinimized.Checked;
  FConfig.AutoStart := ChkAutoStart.Checked;
  FConfig.SmartPauseFullscreen := ChkSmartPauseFullscreen.Checked;
  FConfig.SmartPauseOnBattery := ChkSmartPauseBattery.Checked;
end;

procedure TMainForm.UpdateLuminanceLabels;
begin
  LblMaxLum.Caption := Format('Global max luminance: %d%%', [TrackMaxLum.Position]);
  LblIconLum.Caption := Format('Icon-zone max luminance (24%%): %d%%', [TrackIconLum.Position]);
end;

procedure TMainForm.TrackMaxLumChange(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or FAllowClose then Exit;
  if Assigned(LblMaxLum) and Assigned(LblIconLum) then
    UpdateLuminanceLabels;
end;

procedure TMainForm.TrackIconLumChange(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or FAllowClose then Exit;
  if Assigned(LblMaxLum) and Assigned(LblIconLum) then
    UpdateLuminanceLabels;
end;

procedure TMainForm.StopAsyncScan;
begin
  if FScanThread <> nil then
  begin
    FScanThread.Terminate;
    FScanThread.WaitFor;
    FreeAndNil(FScanThread);
  end;
end;

procedure TMainForm.CheckSmartPause;
var
  ShouldPause: Boolean;
  NewReason: string;
begin
  if (not FConfig.SmartPauseFullscreen) and (not FConfig.SmartPauseOnBattery) then
  begin
    if FSmartPaused then
    begin
      FSmartPaused := False;
      FSmartPauseReason := '';
      FLastTickTime := Now;
      UpdateCurrentStatusUI;
      LogMsg('Smart Pause disabled.');
    end;
    Exit;
  end;

  if (FLastSmartCheckTime > 0) and (((Now - FLastSmartCheckTime) * 86400.0) < 3.5) then
    Exit;
  FLastSmartCheckTime := Now;

  ShouldPause := False;
  NewReason := '';

  if FConfig.SmartPauseFullscreen and IsFullscreenAppActive then
  begin
    ShouldPause := True;
    NewReason := 'Fullscreen app/game';
  end
  else if FConfig.SmartPauseOnBattery and IsRunningOnBattery then
  begin
    ShouldPause := True;
    NewReason := 'Battery power';
  end;

  if ShouldPause <> FSmartPaused then
  begin
    FSmartPaused := ShouldPause;
    FSmartPauseReason := NewReason;
    FLastTickTime := Now;
    UpdateCurrentStatusUI;
    if FSmartPaused then
      LogMsg('Smart Pause engaged (' + FSmartPauseReason + ').')
    else
    begin
      LogMsg('Smart Pause released — resuming slideshow & overlay.');
      if (FCurrentSourceImage <> '') and FConfig.OverlayEnabled then
        ApplyCurrentImageWithOverlay;
    end;
  end;
end;

procedure TMainForm.ScheduleNextTick;
var
  H, M, S, MS: Word;
  MsToNextMinute, MsToNextSlide, NextInterval: Int64;
  EffectivePaused: Boolean;
begin
  TickTimer.Enabled := False;

  if (FScanThread <> nil) or (FFetchThread <> nil) or (FTagFetchThread <> nil) or FTagRedrawPending then
  begin
    TickTimer.Interval := 150;
    TickTimer.Enabled := True;
    Exit;
  end;

  EffectivePaused := FPaused or FSmartPaused;

  if FConfig.OverlayEnabled and FConfig.OverlayShowSeconds and (not FSmartPaused) then
  begin
    TickTimer.Interval := 1000;
    TickTimer.Enabled := True;
    Exit;
  end;

  if FSmartPaused and (FConfig.SmartPauseFullscreen or FConfig.SmartPauseOnBattery) then
  begin
    TickTimer.Interval := 4000;
    TickTimer.Enabled := True;
    Exit;
  end;

  if (not FConfig.OverlayEnabled) or FSmartPaused then
  begin
    if EffectivePaused then Exit;
    MsToNextSlide := Int64(Max(1, FRemainingSeconds)) * 1000;
    if FConfig.SmartPauseFullscreen or FConfig.SmartPauseOnBattery then
      MsToNextSlide := Min(MsToNextSlide, Int64(5000))
    else if MsToNextSlide > 3600000 then
      MsToNextSlide := 3600000;
    TickTimer.Interval := Integer(MsToNextSlide);
    TickTimer.Enabled := True;
    Exit;
  end;

  DecodeTime(Now, H, M, S, MS);
  MsToNextMinute := (Int64(60 - S) * 1000) - Int64(MS) + 50;
  if MsToNextMinute < 250 then
    Inc(MsToNextMinute, 60000);

  if not EffectivePaused then
  begin
    MsToNextSlide := Int64(Max(1, FRemainingSeconds)) * 1000;
    NextInterval := Min(MsToNextMinute, MsToNextSlide);
  end
  else
    NextInterval := MsToNextMinute;

  if (FConfig.SmartPauseFullscreen or FConfig.SmartPauseOnBattery) and (NextInterval > 5000) then
    NextInterval := 5000;

  if NextInterval < 250 then NextInterval := 250;
  TickTimer.Interval := Integer(NextInterval);
  TickTimer.Enabled := True;
end;

procedure TMainForm.StartAsyncScan(SelectFirstOnReady: Boolean);
begin
  StopAsyncScan;
  FAutoSelectOnReady := SelectFirstOnReady;
  FScanThread := TPlaylistScanThread.Create(FConfig, FLuminanceCache);
  ScheduleNextTick;
  LogMsg('Background source scan started...');
end;

procedure TMainForm.PollScanThread;
var
  State: TScanState;
  NewList: TStringList;
begin
  if FScanThread = nil then Exit;

  NewList := TStringList.Create;
  try
    if FScanThread.ConsumeDiscoveredList(NewList) then
    begin
      FPlaylist.Assign(NewList);
      FCurrentIndex := -1;
      LogMsg(Format('Found %d files in active sources (indexing luminance in background).',
        [FPlaylist.Count]));

      if FAutoSelectOnReady and (FPlaylist.Count > 0) then
      begin
        FAutoSelectOnReady := False;
        AdvanceWallpaper(1, True);
      end;
    end;

    if FScanThread.ConsumeEligibleList(NewList) then
    begin
      FPlaylist.Assign(NewList);
      FCurrentIndex := FPlaylist.IndexOf(FCurrentSourceImage);
    end;
  finally
    NewList.Free;
  end;

  State := FScanThread.GetState;
  if not State.Running then
  begin
    if FConfig.DarkFilterEnabled then
      LogMsg(Format('Indexing complete: %d eligible, skipped too bright (%d local PC, %d online).',
        [FPlaylist.Count, State.RejectedLocal, State.RejectedWallHaven]));

    FScanThread.WaitFor;
    FreeAndNil(FScanThread);
    ScheduleNextTick;
    if FStartupRecheckPending then
    begin
      FStartupRecheckPending := False;
      CheckDailySourceRecheck(True);
    end;
  end;
end;

function TMainForm.GetCandidateDimensions(const FilePath: string;
  out ImgW, ImgH: Integer): Boolean;
var
  Cached: TLuminanceStats;
begin
  ImgW := 0;
  ImgH := 0;
  if (Trim(FilePath) = '') or (not FileExists(FilePath)) then Exit(False);
  if (FLuminanceCache <> nil) and FLuminanceCache.TryGet(FilePath, Cached) and
     (Cached.Width > 0) and (Cached.Height > 0) then
  begin
    ImgW := Cached.Width;
    ImgH := Cached.Height;
    Exit(True);
  end;
  Result := TryReadImageDimensionsFast(FilePath, ImgW, ImgH);
end;

procedure TMainForm.GetDesiredOrientationForRect(MonW, MonH: Integer;
  out RequireMatch, WantPortrait: Boolean);
begin
  RequireMatch := False;
  WantPortrait := False;
  if FConfig = nil then Exit;
  case FConfig.OrientationPreference of
    opMatchMonitor:
      begin
        RequireMatch := True;
        WantPortrait := (MonH > MonW);
      end;
    opLandscape:
      begin
        RequireMatch := True;
        WantPortrait := False;
      end;
    opPortrait:
      begin
        RequireMatch := True;
        WantPortrait := True;
      end;
  else
    RequireMatch := False;
  end;
end;

function TMainForm.CandidateMatchesOrientation(const FilePath: string;
  RequireMatch, WantPortrait: Boolean): Boolean;
var
  ImgW, ImgH: Integer;
begin
  if not RequireMatch then Exit(True);
  if not GetCandidateDimensions(FilePath, ImgW, ImgH) then Exit(False);
  Result := ImageMatchesOrientation(ImgW, ImgH, WantPortrait);
end;

function TMainForm.IsCandidateEligible(const Candidate: string;
  out Stats: TLuminanceStats): Boolean;
begin
  Result := False;
  if (Trim(Candidate) = '') or (not FileExists(Candidate)) then Exit;
  if FConfig.IsBlacklisted(Candidate) then Exit;

  if FConfig.DarkFilterEnabled then
  begin
    if not IsImageDarkEnough(Candidate, FConfig.MaxLuminance,
      FConfig.IconZoneMaxLuminance, FConfig.CheckIconZone, Stats, FLuminanceCache) then
    begin
      if not Stats.Valid then
        LogMsg(Format('Skipped corrupted image (%s): %s',
          [Stats.ErrorReason, ExtractFileName(Candidate)]))
      else
        LogMsg(Format('Skipped image too bright (Avg=%.0f%%, Icon=%.0f%%): %s',
          [Stats.AverageLuminance * 100, Stats.IconZoneLuminance * 100, ExtractFileName(Candidate)]));
      Exit;
    end;
  end
  else
  begin
    if not FLuminanceCache.TryGet(Candidate, Stats) then
    begin
      Stats := AnalyzeImageLuminance(Candidate);
      if Stats.Valid then FLuminanceCache.Put(Candidate, Stats);
    end;
    if not Stats.Valid then
    begin
      LogMsg(Format('Skipped corrupted image (%s): %s',
        [Stats.ErrorReason, ExtractFileName(Candidate)]));
      Exit;
    end;
  end;
  Result := True;
end;

procedure TMainForm.PickDistinctMonitorImages(const PrimaryPath: string;
  TargetList: TStrings);
var
  Mons: TDisplayMonitorArray;
  MonCount, MonIdx, StartIdx, I, TryIdx, Pass: Integer;
  Cand, Picked: string;
  Stats: TLuminanceStats;
  RequireOrient, WantPortrait, PassRequire: Boolean;
begin
  TargetList.Clear;
  if PrimaryPath = '' then Exit;
  TargetList.Add(PrimaryPath);

  GetDisplayMonitors(Mons);
  MonCount := Max(1, Length(Mons));

  if (FConfig.MultiMonitorMode <> mmIndependent) or (MonCount <= 1) then
    Exit;

  StartIdx := FPlaylist.IndexOf(PrimaryPath);
  if StartIdx < 0 then StartIdx := 0;

  for MonIdx := 1 to MonCount - 1 do
  begin
    if FPlaylist.Count = 0 then
    begin
      TargetList.Add(PrimaryPath);
      Continue;
    end;

    GetDesiredOrientationForRect(Mons[MonIdx].Width, Mons[MonIdx].Height, RequireOrient, WantPortrait);
    Picked := '';

    // Pass 0: prefer unused eligible image matching this monitor's orientation;
    // Pass 1: fallback to any unused eligible image (rendered with Blur Fill on orientation mismatch).
    for Pass := 0 to 1 do
    begin
      if (Pass = 0) and (not RequireOrient) then Continue;
      PassRequire := (Pass = 0);

      if FConfig.ShuffleOrder then
        StartIdx := Random(FPlaylist.Count)
      else
        StartIdx := (StartIdx + 1) mod FPlaylist.Count;

      for I := 0 to FPlaylist.Count - 1 do
      begin
        TryIdx := (StartIdx + I) mod FPlaylist.Count;
        Cand := FPlaylist[TryIdx];
        if TargetList.IndexOf(Cand) >= 0 then Continue;
        if PassRequire and (not CandidateMatchesOrientation(Cand, True, WantPortrait)) then Continue;
        if IsCandidateEligible(Cand, Stats) then
        begin
          Picked := Cand;
          Break;
        end;
      end;
      if Picked <> '' then Break;
    end;

    if Picked <> '' then
      TargetList.Add(Picked)
    else
      TargetList.Add(PrimaryPath);
  end;
end;

function BuildLiveOutputTextures(const SourcePaths: array of string;
  Config: TWallCycleConfig; const OutputRects: TRectArray;
  out OutTexs: TShaderTextureArray): Boolean;
var
  Bmps: TList;
  Bmp: TBitmap;
  I: Integer;
begin
  Result := False;
  SetLength(OutTexs, 0);
  if Length(OutputRects) = 0 then Exit;

  {$IFDEF WINDOWS}
  if Length(OutputRects) = 1 then
  begin
    Bmp := CreateMultiMonitorCompositeBitmap(SourcePaths, Config.MultiMonitorMode, Config);
    if Bmp = nil then Exit;
    try
      SetLength(OutTexs, 1);
      OutTexs[0] := BitmapToShaderTexture(Bmp);
      Result := Length(OutTexs[0].RGB) > 0;
    finally
      Bmp.Free;
    end;
    Exit;
  end;
  {$ENDIF}

  Bmps := nil;
  try
    if not CreatePerOutputWallpaperBitmaps(SourcePaths, Config.MultiMonitorMode, Config, OutputRects, Bmps) then
      Exit;
    if (Bmps = nil) or (Bmps.Count = 0) then Exit;
    SetLength(OutTexs, Bmps.Count);
    for I := 0 to Bmps.Count - 1 do
    begin
      Bmp := TBitmap(Bmps[I]);
      if Bmp <> nil then
      begin
        OutTexs[I] := BitmapToShaderTexture(Bmp);
        if Length(OutTexs[I].RGB) > 0 then
          Result := True;
      end;
    end;
  finally
    if Bmps <> nil then
    begin
      for I := 0 to Bmps.Count - 1 do
        if Bmps[I] <> nil then
          TBitmap(Bmps[I]).Free;
      Bmps.Free;
    end;
  end;
end;

procedure TMainForm.ApplyCurrentImageWithOverlay;
var
  RenderDir: string;
  Res: TBackendResult;
  H, M, S, MS: Word;
  MonPaths: array of string;
  OutPaths: TStringList;
  I: Integer;
  PerMonFiles: Boolean;
  LiveRects: TRectArray;
  NextTexs: TShaderTextureArray;
begin
  if (FConfig = nil) or FApplyingOverlay or FAllowClose or Application.Terminated then Exit;
  if (FCurrentSourceImage = '') or (not FileExists(FCurrentSourceImage)) then Exit;

  FApplyingOverlay := True;
  try
    DecodeTime(Now, H, M, S, MS);
    FLastMinuteRendered := M;
    UpdateWallHavenInfoActions;
    if FConfig.TagOverlayEnabled then
      EnsureCurrentWallHavenTagsFetched;

    if FMonitorImages.Count = 0 then
      FMonitorImages.Add(FCurrentSourceImage);

    SetLength(MonPaths, FMonitorImages.Count);
    for I := 0 to FMonitorImages.Count - 1 do
      MonPaths[I] := FMonitorImages[I];

    // Live OpenGL 3.3 GPU path (defer redraw cleanly if an animated shader is mid-flight)
    if ShouldUseLiveEngine and WaitForLiveEngineReady(400) and IsLiveEngineReady then
    begin
      if IsLiveEngineTransitioning then
      begin
        if FConfig.TagOverlayEnabled then
          FTagRedrawPending := True;
        Exit;
      end;
      FTagRedrawPending := False;
      LiveRects := GetLiveEngineOutputRects;
      if BuildLiveOutputTextures(MonPaths, FConfig, LiveRects, NextTexs) then
      begin
        LivePresentImmediateMulti(NextTexs);
        UpdateCurrentStatusUI;
        Exit;
      end;
      LogMsg('Overlay rendering error on: ' + FCurrentSourceImage);
      Exit;
    end
    else
      PollLiveEngineStatus;

    // Classic OS wallpaper backend fallback
    if IsSoftwareTransitioning then
    begin
      if FConfig.TagOverlayEnabled then
        FTagRedrawPending := True;
      Exit;
    end;
    RenderDir := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'rendered';
    PerMonFiles := (GetDisplayMonitorCount > 1) and
                   BackendSupportsPerMonitorFiles(FConfig.LinuxBackend);

    OutPaths := nil;
    if not RenderMultiMonitorWallpapers(MonPaths, RenderDir, FConfig, PerMonFiles,
      FToggleSlot, OutPaths) then
    begin
      if OutPaths <> nil then OutPaths.Free;
      LogMsg('Overlay rendering error on: ' + FCurrentSourceImage);
      Exit;
    end;

    try
      if OutPaths.Count > 1 then
        Res := ApplySystemMultiMonitorWallpapers(OutPaths, FConfig.LinuxBackend,
          FConfig.MultiMonitorMode, wtNone, 0)
      else
        Res := ApplySystemWallpaper(OutPaths[0], FConfig.LinuxBackend,
          wtNone, 0, FConfig.MultiMonitorMode);

      if Res.Success then
        UpdateCurrentStatusUI
      else
        LogMsg('Backend error [' + Res.BackendName + ']: ' + Res.Message);
    finally
      OutPaths.Free;
    end;
  finally
    FApplyingOverlay := False;
  end;
end;

procedure TMainForm.ApplyWallpaperWithTransition(const PrevSourceImage: string;
  PrevMonList: TStrings);
var
  RenderDir, RenderedPath: string;
  Res: TBackendResult;
  H, M, S, MS: Word;
  NextBmp, PrevBmp: TBitmap;
  LiveRects: TRectArray;
  NextTexs, PrevTexs: TShaderTextureArray;
  ActiveTrans: TWallpaperTransition;
  Steps, StepDelay, I, MyToken: Integer;
  UseFastBMP, PerMonFiles: Boolean;
  CurMonArr, PrevMonArr: array of string;
  OutPaths: TStringList;
begin
  if (FCurrentSourceImage = '') or (not FileExists(FCurrentSourceImage)) then Exit;

  Inc(FTransitionToken);
  MyToken := FTransitionToken;
  CancelSoftwareTransition;

  DecodeTime(Now, H, M, S, MS);
  FLastMinuteRendered := M;
  FTagRedrawPending := False;
  UpdateWallHavenInfoActions;
  if FConfig.TagOverlayEnabled then
    EnsureCurrentWallHavenTagsFetched;

  if FMonitorImages.Count = 0 then
    FMonitorImages.Add(FCurrentSourceImage);

  SetLength(CurMonArr, FMonitorImages.Count);
  for I := 0 to FMonitorImages.Count - 1 do
    CurMonArr[I] := FMonitorImages[I];

  ActiveTrans := FConfig.ResolveNextTransition(FSequentialTransIdx);

  // Primary GPU path: OpenGL 3.3 Core GLSL Shader Engine (60 FPS)
  if ShouldUseLiveEngine and WaitForLiveEngineReady(2500) and IsLiveEngineReady then
  begin
    LiveRects := GetLiveEngineOutputRects;
    if not BuildLiveOutputTextures(CurMonArr, FConfig, LiveRects, NextTexs) then
    begin
      LogMsg('Overlay rendering error on: ' + FCurrentSourceImage);
      Exit;
    end;

    if (ActiveTrans = wtNone) or (PrevSourceImage = '') or
       SameFileName(PrevSourceImage, FCurrentSourceImage) or (not FileExists(PrevSourceImage)) then
    begin
      LivePresentImmediateMulti(NextTexs);
      UpdateCurrentStatusUI;
      Exit;
    end;

    SetLength(PrevTexs, 0);
    if not HasLiveEnginePreviousFrame then
    begin
      if (PrevMonList <> nil) and (PrevMonList.Count > 0) then
      begin
        SetLength(PrevMonArr, PrevMonList.Count);
        for I := 0 to PrevMonList.Count - 1 do
          PrevMonArr[I] := PrevMonList[I];
      end
      else
      begin
        SetLength(PrevMonArr, 1);
        PrevMonArr[0] := PrevSourceImage;
      end;
      BuildLiveOutputTextures(PrevMonArr, FConfig, LiveRects, PrevTexs);
    end;

    LiveTransitionToMulti(NextTexs, PrevTexs, TransitionToShaderName(ActiveTrans),
      FConfig.TransitionDurationMs);
    UpdateCurrentStatusUI;
    Exit;
  end
  else
    PollLiveEngineStatus;

  // Classic OS wallpaper backend fallback (per-monitor / awww / gsettings / Win32)
  RenderDir := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'rendered';
  PerMonFiles := (GetDisplayMonitorCount > 1) and
                 BackendSupportsPerMonitorFiles(FConfig.LinuxBackend);

  if PerMonFiles then
  begin
    OutPaths := nil;
    if not RenderMultiMonitorWallpapers(CurMonArr, RenderDir, FConfig, True,
      FToggleSlot, OutPaths) then
    begin
      if OutPaths <> nil then OutPaths.Free;
      LogMsg('Overlay rendering error on: ' + FCurrentSourceImage);
      Exit;
    end;
    try
      if BackendHasNativeTransition(FConfig.LinuxBackend) and (ActiveTrans <> wtNone) then
        Res := ApplySystemMultiMonitorWallpapers(OutPaths, FConfig.LinuxBackend,
          FConfig.MultiMonitorMode, ActiveTrans, FConfig.TransitionDurationMs)
      else
        Res := ApplySystemMultiMonitorWallpapers(OutPaths, FConfig.LinuxBackend,
          FConfig.MultiMonitorMode, wtNone, 0);

      if Res.Success then
        UpdateCurrentStatusUI
      else
        LogMsg('Backend error [' + Res.BackendName + ']: ' + Res.Message);
    finally
      OutPaths.Free;
    end;
    Exit;
  end;

  NextBmp := CreateMultiMonitorCompositeBitmap(CurMonArr, FConfig.MultiMonitorMode, FConfig);
  if NextBmp = nil then
  begin
    LogMsg('Overlay rendering error on: ' + FCurrentSourceImage);
    Exit;
  end;

  try
    if (ActiveTrans = wtNone) or (PrevSourceImage = '') or
       SameFileName(PrevSourceImage, FCurrentSourceImage) or (not FileExists(PrevSourceImage)) then
    begin
      if RenderWallpaperFromBitmap(NextBmp, RenderDir, False, FToggleSlot, RenderedPath) then
      begin
        Res := ApplySystemWallpaper(RenderedPath, FConfig.LinuxBackend,
          wtNone, 0, FConfig.MultiMonitorMode);
        if Res.Success then
          UpdateCurrentStatusUI
        else
          LogMsg('Backend error [' + Res.BackendName + ']: ' + Res.Message);
      end;
      Exit;
    end;

    if BackendHasNativeTransition(FConfig.LinuxBackend) then
    begin
      if RenderWallpaperFromBitmap(NextBmp, RenderDir, False, FToggleSlot, RenderedPath) then
      begin
        Res := ApplySystemWallpaper(RenderedPath, FConfig.LinuxBackend,
          ActiveTrans, FConfig.TransitionDurationMs, FConfig.MultiMonitorMode);
        if Res.Success then
          UpdateCurrentStatusUI
        else
          LogMsg('Backend error [' + Res.BackendName + ']: ' + Res.Message);
      end;
      Exit;
    end;

    if (Int64(NextBmp.Width) * Int64(NextBmp.Height)) > (4096 * 2160) then
    begin
      if RenderWallpaperFromBitmap(NextBmp, RenderDir, False, FToggleSlot, RenderedPath) then
      begin
        Res := ApplySystemWallpaper(RenderedPath, FConfig.LinuxBackend,
          wtNone, 0, FConfig.MultiMonitorMode);
        if Res.Success then
          UpdateCurrentStatusUI
        else
          LogMsg('Backend error [' + Res.BackendName + ']: ' + Res.Message);
      end;
      Exit;
    end;

    if (PrevMonList <> nil) and (PrevMonList.Count > 0) then
    begin
      SetLength(PrevMonArr, PrevMonList.Count);
      for I := 0 to PrevMonList.Count - 1 do
        PrevMonArr[I] := PrevMonList[I];
    end
    else
    begin
      SetLength(PrevMonArr, 1);
      PrevMonArr[0] := PrevSourceImage;
    end;

    PrevBmp := CreateMultiMonitorCompositeBitmap(PrevMonArr, FConfig.MultiMonitorMode, FConfig);
    try
      if PrevBmp <> nil then
      begin
        Steps := RecommendedSoftwareTransitionSteps(FConfig.LinuxBackend);
        StepDelay := Max(25, FConfig.TransitionDurationMs div Max(1, Steps));
        {$IFDEF WINDOWS}
        UseFastBMP := True;
        {$ELSE}
        UseFastBMP := False;
        {$ENDIF}

        if Steps > 1 then
        begin
          // Hand off bitmaps to non-blocking TTimer state machine (zero UI Sleep/ProcessMessages)
          FSoftTransPrevBmp := PrevBmp;
          PrevBmp := nil;
          FSoftTransNextBmp := NextBmp;
          NextBmp := nil;
          FSoftTransStyle := ActiveTrans;
          FSoftTransRenderDir := RenderDir;
          FSoftTransTotalSteps := Steps;
          FSoftTransStep := 1;
          FSoftTransToken := MyToken;
          FSoftTransUseFastBMP := UseFastBMP;
          FSoftTransBusy := False;
          FSoftTransTimer.Interval := StepDelay;

          SoftTransTimerTick(FSoftTransTimer);
          if (FSoftTransNextBmp <> nil) and (not FAllowClose) and (not Application.Terminated) then
            FSoftTransTimer.Enabled := True;
          Exit;
        end;
      end;
    finally
      PrevBmp.Free;
    end;

    if (MyToken <> FTransitionToken) or Application.Terminated then Exit;
    if RenderWallpaperFromBitmap(NextBmp, RenderDir, False, FToggleSlot, RenderedPath) then
    begin
      Res := ApplySystemWallpaper(RenderedPath, FConfig.LinuxBackend,
        wtNone, 0, FConfig.MultiMonitorMode);
      if Res.Success then
        UpdateCurrentStatusUI
      else
        LogMsg('Backend error [' + Res.BackendName + ']: ' + Res.Message);
    end;
  finally
    NextBmp.Free;
  end;
end;

procedure TMainForm.RecordHistory(const FilePath: string);
begin
  if FilePath = '' then Exit;
  while (FHistoryPos >= 0) and (FHistory.Count - 1 > FHistoryPos) do
    FHistory.Delete(FHistory.Count - 1);

  if (FHistory.Count = 0) or (not SameFileName(FHistory[FHistory.Count - 1], FilePath)) then
    FHistory.Add(FilePath);

  while FHistory.Count > 200 do
    FHistory.Delete(0);

  FHistoryPos := FHistory.Count - 1;
end;

procedure TMainForm.NavigatePrevious;
var
  PrevIdx, Idx: Integer;
  Target, PrevImg: string;
  PrevMons: TStringList;
  Stats: TLuminanceStats;
begin
  PrevIdx := FHistoryPos - 1;
  while PrevIdx >= 0 do
  begin
    Target := FHistory[PrevIdx];
    if IsCandidateEligible(Target, Stats) then
    begin
      FHistoryPos := PrevIdx;
      PrevImg := FCurrentSourceImage;
      PrevMons := TStringList.Create;
      try
        PrevMons.Assign(FMonitorImages);
        FCurrentSourceImage := Target;
        Idx := FPlaylist.IndexOf(Target);
        if Idx >= 0 then FCurrentIndex := Idx;
        PickDistinctMonitorImages(Target, FMonitorImages);
        FRemainingSeconds := Max(1, FConfig.IntervalMinutes) * 60;
        FLastTickTime := Now;
        ApplyWallpaperWithTransition(PrevImg, PrevMons);
      finally
        PrevMons.Free;
      end;
      ScheduleNextTick;
      LogMsg('Restored previous wallpaper: ' + ExtractFileName(Target));
      Exit;
    end;
    Dec(PrevIdx);
  end;

  AdvanceWallpaper(-1, False);
end;

procedure TMainForm.AdvanceWallpaper(Step: Integer; AddToHistory: Boolean);
var
  Attempts, Pass, StartIdx, TryIdx, TargetW, TargetH, I, PrimIdx: Integer;
  MinL, MinT, MaxR, MaxB: Integer;
  Candidate, PrevImg: string;
  PrevMons: TStringList;
  Stats: TLuminanceStats;
  Mons: TDisplayMonitorArray;
  RequireOrient, WantPortrait, PassRequire: Boolean;
begin
  if FPlaylist.Count = 0 then
  begin
    if FScanThread = nil then
      StartAsyncScan(True);
    Exit;
  end;

  // Determine target orientation geometry for slot 0 (primary display, monitor 0 in Distinct, or spanned canvas)
  TargetW := 1920;
  TargetH := 1080;
  GetDisplayMonitors(Mons);
  if Length(Mons) > 0 then
  begin
    if (FConfig.MultiMonitorMode = mmSpan) and (Length(Mons) > 1) then
    begin
      MinL := MaxInt; MinT := MaxInt; MaxR := -MaxInt; MaxB := -MaxInt;
      for I := 0 to High(Mons) do
      begin
        if Mons[I].Left < MinL then MinL := Mons[I].Left;
        if Mons[I].Top < MinT then MinT := Mons[I].Top;
        if Mons[I].Left + Mons[I].Width > MaxR then MaxR := Mons[I].Left + Mons[I].Width;
        if Mons[I].Top + Mons[I].Height > MaxB then MaxB := Mons[I].Top + Mons[I].Height;
      end;
      TargetW := Max(1, MaxR - MinL);
      TargetH := Max(1, MaxB - MinT);
    end
    else if FConfig.MultiMonitorMode = mmIndependent then
    begin
      TargetW := Mons[0].Width;
      TargetH := Mons[0].Height;
    end
    else
    begin
      PrimIdx := 0;
      for I := 0 to High(Mons) do
        if Mons[I].Primary then begin PrimIdx := I; Break; end;
      TargetW := Mons[PrimIdx].Width;
      TargetH := Mons[PrimIdx].Height;
    end;
  end
  else
    GetTargetScreenSize(TargetW, TargetH);

  GetDesiredOrientationForRect(TargetW, TargetH, RequireOrient, WantPortrait);
  StartIdx := FCurrentIndex;

  // Pass 0: honor preferred orientation; Pass 1: fallback to any orientation (Blur Fill on mismatch)
  for Pass := 0 to 1 do
  begin
    if (Pass = 0) and (not RequireOrient) then Continue;
    PassRequire := (Pass = 0);

    TryIdx := StartIdx;
    Attempts := 0;
    while Attempts < FPlaylist.Count do
    begin
      if TryIdx < 0 then
        TryIdx := 0
      else
        TryIdx := (TryIdx + Step + FPlaylist.Count) mod FPlaylist.Count;

      Candidate := FPlaylist[TryIdx];
      Inc(Attempts);

      if PassRequire and (not CandidateMatchesOrientation(Candidate, True, WantPortrait)) then
        Continue;
      if not IsCandidateEligible(Candidate, Stats) then Continue;

      FCurrentIndex := TryIdx;
      PrevImg := FCurrentSourceImage;
      PrevMons := TStringList.Create;
      try
        PrevMons.Assign(FMonitorImages);
        FCurrentSourceImage := Candidate;
        if AddToHistory then
          RecordHistory(Candidate);
        PickDistinctMonitorImages(Candidate, FMonitorImages);
        FRemainingSeconds := Max(1, FConfig.IntervalMinutes) * 60;
        FLastTickTime := Now;
        ApplyWallpaperWithTransition(PrevImg, PrevMons);
      finally
        PrevMons.Free;
      end;
      ScheduleNextTick;
      if RequireOrient and (not PassRequire) then
        LogMsg('Applied wallpaper (orientation fallback -> Blur Fill): ' + ExtractFileName(Candidate))
      else
        LogMsg('Applied wallpaper: ' + ExtractFileName(Candidate));
      Exit;
    end;
  end;

  LogMsg('No eligible images found in active sources (all exceed luminance filter or are blacklisted).');
end;

procedure TMainForm.TickTimerTimer(Sender: TObject);
var
  H, M, S, MS: Word;
  ElapsedSec, ExpectedMaxSec: Integer;
  ResumedFromSleep: Boolean;
begin
  if FTickBusy or FAllowClose or Application.Terminated then Exit;
  FTickBusy := True;
  TickTimer.Enabled := False;
  try
    ElapsedSec := Max(0, Round((Now - FLastTickTime) * 86400.0));
    ExpectedMaxSec := Max(20, (TickTimer.Interval div 1000) + 20);
    ResumedFromSleep := (FLastTickTime > 0) and (ElapsedSec > ExpectedMaxSec);
    if ResumedFromSleep then
    begin
      FLastSmartCheckTime := 0;
      LogMsg(Format('System resume detected (slept ~%ds): refreshing engine & timers.', [ElapsedSec]));
      if ShouldUseLiveEngine and (not IsLiveEngineReady) then
        SyncLiveEngineLifecycle(True);
    end;

    PollLiveEngineStatus;
    PollScanThread;
    PollWallHavenFetch;
    PollTagFetch;
    if FTagRedrawPending and (FCurrentSourceImage <> '') and
       (not IsSoftwareTransitioning) and
       ((not ShouldUseLiveEngine) or (not IsLiveEngineReady) or (not IsLiveEngineTransitioning)) then
    begin
      FTagRedrawPending := False;
      ApplyCurrentImageWithOverlay;
    end;
    CheckSmartPause;

    if FAllowClose or Application.Terminated then Exit;

    if FScanThread <> nil then
    begin
      DecodeTime(Now, H, M, S, MS);
      if (FCurrentSourceImage <> '') and FConfig.OverlayEnabled and
         (not FSmartPaused) and (not IsSoftwareTransitioning) and (M <> FLastMinuteRendered) then
        ApplyCurrentImageWithOverlay;
      Exit;
    end;

    if (not FPaused) and (not FSmartPaused) then
    begin
      FLastTickTime := Now;
      Dec(FRemainingSeconds, ElapsedSec);
      if FRemainingSeconds <= 0 then
      begin
        AdvanceWallpaper(1, True);
        Exit;
      end;
    end
    else
      FLastTickTime := Now;

    DecodeTime(Now, H, M, S, MS);
    if (FCurrentSourceImage <> '') and FConfig.OverlayEnabled and
       (not FSmartPaused) and (not IsSoftwareTransitioning) then
    begin
      if FConfig.OverlayShowSeconds or (M <> FLastMinuteRendered) then
        ApplyCurrentImageWithOverlay;
    end;

    if (FScanThread = nil) and (FFetchThread = nil) and (not FStartupRecheckPending) and
       (not FSmartPaused) then
      CheckDailySourceRecheck(False);
  finally
    FTickBusy := False;
    if (not FAllowClose) and (not Application.Terminated) then
      ScheduleNextTick;
  end;
end;

function TMainForm.GetSelectedOnlineProvider: TSourceKind;
begin
  if not Assigned(ComboSourceProvider) then Exit(skWallHaven);
  case ComboSourceProvider.ItemIndex of
    1: Result := skBing;
    2: Result := skBimg;
    3: Result := skNasaApod;
    4: Result := skNatGeo;
    5: Result := skTenWallpaper;
  else
    Result := skWallHaven;
  end;
end;

procedure TMainForm.UpdateOnlineProviderPanels;
var
  Kind: TSourceKind;
begin
  Kind := GetSelectedOnlineProvider;
  if Assigned(PanelProvWallHaven) then    PanelProvWallHaven.Visible    := (Kind = skWallHaven);
  if Assigned(PanelProvBing) then         PanelProvBing.Visible         := (Kind = skBing);
  if Assigned(PanelProvBimg) then         PanelProvBimg.Visible         := (Kind = skBimg);
  if Assigned(PanelProvNasaApod) then     PanelProvNasaApod.Visible     := (Kind = skNasaApod);
  if Assigned(PanelProvNatGeo) then       PanelProvNatGeo.Visible       := (Kind = skNatGeo);
  if Assigned(PanelProvTenWallpaper) then PanelProvTenWallpaper.Visible := (Kind = skTenWallpaper);
end;

procedure TMainForm.SelectOnlineProviderUI(AKind: TSourceKind);
var
  Idx: Integer;
begin
  if not Assigned(ComboSourceProvider) then Exit;
  case AKind of
    skBing:         Idx := 1;
    skBimg:         Idx := 2;
    skNasaApod:     Idx := 3;
    skNatGeo:       Idx := 4;
    skTenWallpaper: Idx := 5;
  else
    Idx := 0;
  end;
  if (Idx >= 0) and (Idx < ComboSourceProvider.Items.Count) then
    ComboSourceProvider.ItemIndex := Idx;
  UpdateOnlineProviderPanels;
end;

procedure TMainForm.ComboSourceProviderChange(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or FAllowClose then Exit;
  UpdateOnlineProviderPanels;
end;

procedure TMainForm.CheckListSourcesClick(Sender: TObject);
var
  Idx, SIdx, Cnt: Integer;
  Src: TWallpaperSource;
begin
  Idx := CheckListSources.ItemIndex;
  if (Idx < 0) or (Idx >= FConfig.Sources.Count) then Exit;
  Src := FConfig.GetSource(Idx);
  if not IsOnlineSourceKind(Src.Kind) then Exit;

  FLoadingUI := True;
  try
    SelectOnlineProviderUI(Src.Kind);
    case Src.Kind of
      skWallHaven:
        begin
          EditQuery.Text := Src.Target;
          SIdx := ComboSorting.Items.IndexOf(Src.Sorting);
          if SIdx >= 0 then
            ComboSorting.ItemIndex := SIdx;
          ChkCatGeneral.Checked := (Length(Src.Categories) < 1) or (Src.Categories[1] = '1');
          ChkCatAnime.Checked := (Length(Src.Categories) >= 2) and (Src.Categories[2] = '1');
          ChkCatPeople.Checked := (Length(Src.Categories) >= 3) and (Src.Categories[3] = '1');
          ChkPurSFW.Checked := (Length(Src.Purity) < 1) or (Src.Purity[1] = '1');
          ChkPurSketchy.Checked := (Length(Src.Purity) >= 2) and (Src.Purity[2] = '1');
          ChkPurNSFW.Checked := (Length(Src.Purity) >= 3) and (Src.Purity[3] = '1');
        end;
      skBing:
        begin
          SIdx := ComboBingMarket.Items.IndexOf(Src.Target);
          if SIdx >= 0 then ComboBingMarket.ItemIndex := SIdx;
          ChkBingUHD.Checked := not SameText(Src.Sorting, '1080p');
          Cnt := EnsureRange(StrToIntDef(Trim(Src.Categories), 8), SpinBingCount.MinValue, SpinBingCount.MaxValue);
          SpinBingCount.Value := Cnt;
        end;
      skBimg:
        begin
          SIdx := ComboBimgMarket.Items.IndexOf(Src.Target);
          if SIdx >= 0 then ComboBimgMarket.ItemIndex := SIdx;
          SIdx := ComboBimgMode.Items.IndexOf(Src.Sorting);
          if SIdx >= 0 then ComboBimgMode.ItemIndex := SIdx;
          ChkBimgUHD.Checked := not SameText(Src.Categories, '1080p');
          Cnt := EnsureRange(StrToIntDef(Trim(Src.Purity), 20), SpinBimgLimit.MinValue, SpinBimgLimit.MaxValue);
          SpinBimgLimit.Value := Cnt;
        end;
      skNasaApod:
        begin
          if SameText(Src.Sorting, 'random') then
            ComboNasaMode.ItemIndex := 1
          else
            ComboNasaMode.ItemIndex := 0;
          Cnt := EnsureRange(StrToIntDef(Trim(Src.Categories), 20), SpinNasaCount.MinValue, SpinNasaCount.MaxValue);
          SpinNasaCount.Value := Cnt;
        end;
      skNatGeo:
        begin
          Cnt := EnsureRange(StrToIntDef(Trim(Src.Categories), 12), SpinNatGeoCount.MinValue, SpinNatGeoCount.MaxValue);
          SpinNatGeoCount.Value := Cnt;
        end;
      skTenWallpaper:
        begin
          SIdx := ComboTenWpCategory.Items.IndexOf(Src.Target);
          if SIdx >= 0 then ComboTenWpCategory.ItemIndex := SIdx;
          if SameText(Src.Sorting, 'random') then
            ComboTenWpMode.ItemIndex := 1
          else
            ComboTenWpMode.ItemIndex := 0;
          SIdx := ComboTenWpRes.Items.IndexOf(Src.Categories);
          if SIdx >= 0 then ComboTenWpRes.ItemIndex := SIdx
          else if ComboTenWpRes.Items.Count > 0 then ComboTenWpRes.ItemIndex := 0;
          Cnt := EnsureRange(StrToIntDef(Trim(Src.Purity), 20), SpinTenWpCount.MinValue, SpinTenWpCount.MaxValue);
          SpinTenWpCount.Value := Cnt;
        end;
    end;
  finally
    FLoadingUI := False;
  end;
end;

procedure TMainForm.CheckListSourcesClickCheck(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or FLoadingUI or (FConfig = nil) then Exit;
  LoadUIToConfig;
  FConfig.Save;
  StartAsyncScan(False);
end;

procedure TMainForm.CheckListSourcesDblClick(Sender: TObject);
var
  Idx: Integer;
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or FLoadingUI or (not Assigned(CheckListSources)) then Exit;
  Idx := CheckListSources.ItemIndex;
  if (Idx < 0) or (Idx >= CheckListSources.Items.Count) then Exit;
  CheckListSources.Checked[Idx] := not CheckListSources.Checked[Idx];
  CheckListSourcesClickCheck(Sender);
end;

procedure TMainForm.BtnAddFolderClick(Sender: TObject);
begin
  if SelectDirDlg.Execute then
  begin
    FConfig.AddLocalFolder(SelectDirDlg.FileName, True);
    FConfig.Save;
    SyncChecklistFromConfig;
    StartAsyncScan(FCurrentSourceImage = '');
  end;
end;

function TMainForm.AddOrUpdateActiveOnlineProvider(AEnabled: Boolean): Boolean;
var
  Kind: TSourceKind;
  TargetStr, SortStr, CatStr, PurStr: string;
  Cnt: Integer;
begin
  Result := False;
  Kind := GetSelectedOnlineProvider;
  LoadUIToConfig;

  case Kind of
    skWallHaven:
      begin
        TargetStr := Trim(EditQuery.Text);
        if TargetStr = '' then Exit(False);
        if ComboSorting.ItemIndex >= 0 then
          SortStr := ComboSorting.Items[ComboSorting.ItemIndex]
        else
          SortStr := 'toplist';
        CatStr := GetWallHavenCategoriesStr;
        PurStr := GetWallHavenPurityStr;
        if (Copy(PurStr, 3, 1) = '1') and (Trim(FConfig.WallHavenApiKey) = '') then
          LogMsg('Note: WallHaven NSFW filter requires a valid API Key.');
        FConfig.AddOnlineSource(skWallHaven, TargetStr, SortStr, CatStr, PurStr, AEnabled);
        LogMsg(Format('Saved WallHaven.cc source: "%s" (%s · Cat:%s · Pur:%s)',
          [TargetStr, SortStr, CatStr, PurStr]));
        Result := True;
      end;
    skBing:
      begin
        if (Assigned(ComboBingMarket)) and (ComboBingMarket.ItemIndex >= 0) then
          TargetStr := ComboBingMarket.Items[ComboBingMarket.ItemIndex]
        else
          TargetStr := 'en-US';
        if Assigned(ChkBingUHD) and (not ChkBingUHD.Checked) then
          SortStr := '1080p'
        else
          SortStr := 'uhd';
        Cnt := SafeSpinValue(SpinBingCount, 8, 1, 16);
        FConfig.AddOnlineSource(skBing, TargetStr, SortStr, IntToStr(Cnt), '', AEnabled);
        LogMsg(Format('Saved Bing POTD source: %s (%s · %d days)', [TargetStr, SortStr, Cnt]));
        Result := True;
      end;
    skBimg:
      begin
        if (Assigned(ComboBimgMarket)) and (ComboBimgMarket.ItemIndex >= 0) then
          TargetStr := ComboBimgMarket.Items[ComboBimgMarket.ItemIndex]
        else
          TargetStr := 'en-US';
        if (Assigned(ComboBimgMode)) and (ComboBimgMode.ItemIndex >= 0) then
          SortStr := ComboBimgMode.Items[ComboBimgMode.ItemIndex]
        else
          SortStr := 'latest';
        if Assigned(ChkBimgUHD) and (not ChkBimgUHD.Checked) then
          CatStr := '1080p'
        else
          CatStr := 'uhd';
        Cnt := SafeSpinValue(SpinBimgLimit, 20, 1, 50);
        FConfig.AddOnlineSource(skBimg, TargetStr, SortStr, CatStr, IntToStr(Cnt), AEnabled);
        LogMsg(Format('Saved Bimg.cc source: %s (%s · %s · %d imgs)',
          [TargetStr, SortStr, CatStr, Cnt]));
        Result := True;
      end;
    skNasaApod:
      begin
        if Assigned(ComboNasaMode) and (ComboNasaMode.ItemIndex = 1) then
          SortStr := 'random'
        else
          SortStr := 'latest';
        Cnt := SafeSpinValue(SpinNasaCount, 20, 1, 50);
        FConfig.AddOnlineSource(skNasaApod, 'archive', SortStr, IntToStr(Cnt), '', AEnabled);
        LogMsg(Format('Saved NASA APOD source: %s (%d imgs)', [SortStr, Cnt]));
        Result := True;
      end;
    skNatGeo:
      begin
        Cnt := SafeSpinValue(SpinNatGeoCount, 12, 1, 30);
        FConfig.AddOnlineSource(skNatGeo, 'potd', 'latest', IntToStr(Cnt), '', AEnabled);
        LogMsg(Format('Saved National Geographic POTD source (%d imgs)', [Cnt]));
        Result := True;
      end;
    skTenWallpaper:
      begin
        if Assigned(ComboTenWpCategory) and (ComboTenWpCategory.ItemIndex >= 0) then
          TargetStr := ComboTenWpCategory.Items[ComboTenWpCategory.ItemIndex]
        else
          TargetStr := 'Landscape';
        if Assigned(ComboTenWpMode) and (ComboTenWpMode.ItemIndex = 1) then
          SortStr := 'random'
        else
          SortStr := 'latest';
        if Assigned(ComboTenWpRes) and (ComboTenWpRes.ItemIndex >= 0) then
          CatStr := ComboTenWpRes.Items[ComboTenWpRes.ItemIndex]
        else
          CatStr := '3840x2160';
        Cnt := SafeSpinValue(SpinTenWpCount, 20, 1, 50);
        FConfig.AddOnlineSource(skTenWallpaper, TargetStr, SortStr, CatStr, IntToStr(Cnt), AEnabled);
        LogMsg(Format('Saved 10wallpaper.com source: %s (%s · %s · %d imgs)',
          [TargetStr, SortStr, CatStr, Cnt]));
        Result := True;
      end;
  end;

  if Result then
  begin
    FConfig.Save;
    SyncChecklistFromConfig;
  end;
end;

procedure TMainForm.BtnAddWallHavenClick(Sender: TObject);
begin
  AddOrUpdateActiveOnlineProvider(True);
end;

procedure TMainForm.BtnRemoveSourceClick(Sender: TObject);
var
  Idx: Integer;
begin
  Idx := CheckListSources.ItemIndex;
  if (Idx >= 0) and (Idx < FConfig.Sources.Count) then
  begin
    FConfig.Sources.Delete(Idx);
    FConfig.Save;
    SyncChecklistFromConfig;
    StartAsyncScan(False);
  end;
end;

procedure TMainForm.BtnScanAllSourcesClick(Sender: TObject);
begin
  LoadUIToConfig;
  FConfig.Save;
  StartAsyncScan(True);
end;

procedure TMainForm.BtnPrevWallpaperClick(Sender: TObject);
begin
  TransitionControlChange(nil);
  NavigatePrevious;
end;

procedure TMainForm.BtnNextWallpaperClick(Sender: TObject);
begin
  TransitionControlChange(nil);
  AdvanceWallpaper(1, True);
end;

procedure TMainForm.SaveCurrentFavorite;
var
  DestPath, ErrMsg: string;
begin
  if (FCurrentSourceImage = '') or (not FileExists(FCurrentSourceImage)) then
  begin
    LogMsg('No active wallpaper to save to Favorites.');
    Exit;
  end;

  if FConfig.SaveFavorite(FCurrentSourceImage, DestPath, ErrMsg) then
  begin
    FConfig.Save;
    LogMsg('Saved to Favorites: ' + DestPath);
  end
  else
    LogMsg('Failed to save Favorite: ' + ErrMsg);
end;

procedure TMainForm.BtnFavoriteClick(Sender: TObject);
begin
  SaveCurrentFavorite;
end;

procedure TMainForm.BlacklistCurrentWallpaper;
var
  TargetPath: string;
  DeletedFromCache: Boolean;
  I: Integer;
begin
  TargetPath := FCurrentSourceImage;
  if Trim(TargetPath) = '' then
  begin
    LogMsg('No active wallpaper to blacklist.');
    Exit;
  end;

  if not FConfig.AddToBlacklist(TargetPath, DeletedFromCache) then Exit;
  FConfig.Save;
  UpdateBlacklistButton;

  for I := FPlaylist.Count - 1 downto 0 do
    if SameFileName(FPlaylist[I], TargetPath) or FConfig.IsBlacklisted(FPlaylist[I]) then
      FPlaylist.Delete(I);

  for I := FHistory.Count - 1 downto 0 do
    if SameFileName(FHistory[I], TargetPath) or FConfig.IsBlacklisted(FHistory[I]) then
    begin
      FHistory.Delete(I);
      if I <= FHistoryPos then
        Dec(FHistoryPos);
    end;
  if FHistoryPos >= FHistory.Count then
    FHistoryPos := FHistory.Count - 1;

  FCurrentIndex := Min(FCurrentIndex, FPlaylist.Count - 1);
  if DeletedFromCache then
    LogMsg('Blacklisted permanently and deleted from cache: ' + ExtractFileName(TargetPath))
  else
    LogMsg('Blacklisted permanently: ' + ExtractFileName(TargetPath));

  if FPlaylist.Count > 0 then
    AdvanceWallpaper(1, True)
  else
  begin
    FCurrentSourceImage := '';
    FMonitorImages.Clear;
    UpdateWallHavenInfoActions;
    UpdateCurrentStatusUI;
  end;
end;

procedure TMainForm.BtnBlacklistClick(Sender: TObject);
begin
  BlacklistCurrentWallpaper;
end;

procedure TMainForm.BtnOpenFavoritesClick(Sender: TObject);
begin
  if Trim(FConfig.FavoritesDir) = '' then
    FConfig.FavoritesDir := FConfig.GetDefaultFavoritesDir;
  ForceDirectories(FConfig.FavoritesDir);
  if not OpenURL(FConfig.FavoritesDir) then
    LogMsg('Favorites folder: ' + FConfig.FavoritesDir);
end;

procedure TMainForm.BtnClearBlacklistClick(Sender: TObject);
var
  OldCount: Integer;
begin
  OldCount := FConfig.BlacklistedItems.Count;
  if OldCount = 0 then Exit;
  FConfig.ClearBlacklist;
  FConfig.Save;
  UpdateBlacklistButton;
  LogMsg(Format('Cleared permanent blacklist (%d item(s) restored).', [OldCount]));
  StartAsyncScan(False);
end;

procedure TMainForm.SetPausedState(APaused: Boolean);
var
  ElapsedSec: Integer;
begin
  if APaused and (not FPaused) then
  begin
    ElapsedSec := Max(0, Round((Now - FLastTickTime) * 86400.0));
    FRemainingSeconds := Max(1, FRemainingSeconds - ElapsedSec);
  end;
  FPaused := APaused;
  FLastTickTime := Now;
  if FPaused then
  begin
    BtnPauseResume.Caption := 'Resume Slideshow';
    MnuPause.Caption := 'Resume Slideshow';
    LogMsg('Slideshow paused.');
  end
  else
  begin
    BtnPauseResume.Caption := 'Pause Slideshow';
    MnuPause.Caption := 'Pause Slideshow';
    LogMsg('Slideshow resumed.');
  end;
  UpdateCurrentStatusUI;
  ScheduleNextTick;
end;

procedure TMainForm.BtnPauseResumeClick(Sender: TObject);
begin
  SetPausedState(not FPaused);
end;

procedure TMainForm.BtnApplyOverlayNowClick(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or (FConfig = nil) then Exit;
  Inc(FTransitionToken);
  LoadUIToConfig;
  FConfig.Save;
  if FTagFailedTimestamps <> nil then
    FTagFailedTimestamps.Clear;
  FTagRedrawPending := False;
  if FConfig.TagOverlayEnabled then
    EnsureCurrentWallHavenTagsFetched
  else
    StopTagFetch;
  ApplyCurrentImageWithOverlay;
  ScheduleNextTick;
end;

procedure TMainForm.ScheduleOverlayPreviewRefresh;
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or Application.Terminated then Exit;
  if Assigned(PreviewTimer) then
  begin
    PreviewTimer.Enabled := False;
    PreviewTimer.Enabled := True;
  end;
end;

procedure TMainForm.PreviewTimerTimer(Sender: TObject);
begin
  if Assigned(PreviewTimer) then
    PreviewTimer.Enabled := False;
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or Application.Terminated then Exit;
  RefreshOverlayPreviewUI;
end;

procedure TMainForm.RefreshOverlayPreviewUI;
var
  TransparentChecked, WantEnabled, TransparentBg, AlignRight, ShowTags: Boolean;
  TimeFmt, DateFmt, TimeStr, DateStr, TimeFontName, DateFontName: string;
  TimeSpinVal, DateSpinVal, TimePt, DatePt, TagWidthVal, TagFontVal, EstCols: Integer;
  AvailW, AvailH, CardW, CardX, TagsW, TagsX: Integer;
  CardColor: TColor;
  CardBevel: TBevelCut;
  TextAlign: TAlignment;
  TagSample: string;
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or Application.Terminated then Exit;

  try
    TransparentChecked := Assigned(ChkOverlayTransparentBg) and ChkOverlayTransparentBg.Checked;
    WantEnabled := not TransparentChecked;

    FLoadingUI := True;
    try
      if Assigned(TrackOpacity) and (TrackOpacity.Enabled <> WantEnabled) then
        TrackOpacity.Enabled := WantEnabled;
      if Assigned(LblOpacity) and (LblOpacity.Enabled <> WantEnabled) then
        LblOpacity.Enabled := WantEnabled;
    finally
      FLoadingUI := False;
    end;

    if not Assigned(PanelOverlayPreview) then Exit;

    EnsureLocalizedDateNames;
    if Assigned(EditTimeFmt) then
      TimeFmt := Trim(EditTimeFmt.Text)
    else
      TimeFmt := 'hh:nn';
    if TimeFmt = '' then TimeFmt := 'hh:nn';
    if Assigned(ChkShowSeconds) and ChkShowSeconds.Checked and (Pos('ss', LowerCase(TimeFmt)) = 0) then
      TimeFmt := TimeFmt + ':ss';

    if Assigned(EditDateFmt) then
      DateFmt := Trim(EditDateFmt.Text)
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

    TimeFontName := GetSelectedFontName(ComboTimeFont, 'Sans');
    DateFontName := GetSelectedFontName(ComboDateFont, 'Sans');
    TimeSpinVal := SafeSpinValue(SpinTimeFontSize, 32, 10, 144);
    DateSpinVal := SafeSpinValue(SpinDateFontSize, 14, 8, 96);
    TimePt := EnsureRange(Round(TimeSpinVal * 0.52), 11, 24);
    DatePt := EnsureRange(Round(DateSpinVal * 0.68), 8, 13);

    TransparentBg := TransparentChecked or
                     (Assigned(TrackOpacity) and (TrackOpacity.Position = 0));
    AlignRight := Assigned(RadioCorner) and (RadioCorner.ItemIndex in [1, 3]);
    ShowTags := Assigned(ChkTagOverlayEnabled) and ChkTagOverlayEnabled.Checked;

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

    AvailW := Max(240, PanelOverlayPreview.ClientWidth);
    AvailH := Max(90, PanelOverlayPreview.ClientHeight);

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

    if Assigned(PanelPreviewCard) then
    begin
      if PanelPreviewCard.Color <> CardColor then
        PanelPreviewCard.Color := CardColor;
      if PanelPreviewCard.BevelOuter <> CardBevel then
        PanelPreviewCard.BevelOuter := CardBevel;
      if PanelPreviewCard.Width <> CardW then
        PanelPreviewCard.Width := CardW;
      if PanelPreviewCard.Left <> CardX then
        PanelPreviewCard.Left := CardX;
      PanelPreviewCard.Top := Max(8, (AvailH - PanelPreviewCard.Height) div 2);
    end;

    if Assigned(LblPreviewTime) then
    begin
      if LblPreviewTime.Width <> Max(60, CardW - 20) then
        LblPreviewTime.Width := Max(60, CardW - 20);
      if LblPreviewTime.Alignment <> TextAlign then
        LblPreviewTime.Alignment := TextAlign;
      if LblPreviewTime.Font.Name <> TimeFontName then
        LblPreviewTime.Font.Name := TimeFontName;
      if LblPreviewTime.Font.Size <> TimePt then
        LblPreviewTime.Font.Size := TimePt;
      if LblPreviewTime.Caption <> TimeStr then
        LblPreviewTime.Caption := TimeStr;
    end;

    if Assigned(LblPreviewDate) then
    begin
      if LblPreviewDate.Width <> Max(60, CardW - 20) then
        LblPreviewDate.Width := Max(60, CardW - 20);
      if LblPreviewDate.Alignment <> TextAlign then
        LblPreviewDate.Alignment := TextAlign;
      if LblPreviewDate.Font.Name <> DateFontName then
        LblPreviewDate.Font.Name := DateFontName;
      if LblPreviewDate.Font.Size <> DatePt then
        LblPreviewDate.Font.Size := DatePt;
      if LblPreviewDate.Caption <> DateStr then
        LblPreviewDate.Caption := DateStr;
    end;

    if Assigned(PanelPreviewTags) then
    begin
      if PanelPreviewTags.Visible <> ShowTags then
        PanelPreviewTags.Visible := ShowTags;
      if ShowTags then
      begin
        if PanelPreviewTags.Color <> CardColor then
          PanelPreviewTags.Color := CardColor;
        if PanelPreviewTags.BevelOuter <> CardBevel then
          PanelPreviewTags.BevelOuter := CardBevel;
        if PanelPreviewTags.Width <> TagsW then
          PanelPreviewTags.Width := TagsW;
        if PanelPreviewTags.Left <> TagsX then
          PanelPreviewTags.Left := TagsX;
        PanelPreviewTags.Top := Max(8, (AvailH - PanelPreviewTags.Height) div 2);

        TagWidthVal := SafeSpinValue(SpinTagWidth, 480, 160, 1600);
        TagFontVal := SafeSpinValue(SpinTagFontSize, 11, 8, 36);
        EstCols := EnsureRange(TagWidthVal div Max(110, TagFontVal * 11), 1, 6);

        if Assigned(LblPreviewTagsHdr) then
        begin
          if LblPreviewTagsHdr.Width <> Max(48, TagsW - 16) then
            LblPreviewTagsHdr.Width := Max(48, TagsW - 16);
          if LblPreviewTagsHdr.Font.Name <> DateFontName then
            LblPreviewTagsHdr.Font.Name := DateFontName;
          LblPreviewTagsHdr.Caption := Format('Tags (~%d col)', [EstCols]);
        end;

        if Assigned(LblPreviewTagsBody) then
        begin
          if LblPreviewTagsBody.Width <> Max(48, TagsW - 16) then
            LblPreviewTagsBody.Width := Max(48, TagsW - 16);
          if LblPreviewTagsBody.Font.Name <> DateFontName then
            LblPreviewTagsBody.Font.Name := DateFontName;
          if EstCols >= 2 then
            TagSample := '#landscape  #night' + LineEnding + '#mountains  #stars' + LineEnding + '#dark  #nature'
          else
            TagSample := '#landscape' + LineEnding + '#night' + LineEnding + '#mountains';
          if LblPreviewTagsBody.Caption <> TagSample then
            LblPreviewTagsBody.Caption := TagSample;
        end;
      end;
    end;
  except
  end;
end;

procedure TMainForm.ChkOverlayTransparentBgChange(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or FLoadingUI then Exit;
  ScheduleOverlayPreviewRefresh;
end;

procedure TMainForm.OverlayControlChange(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or FLoadingUI then Exit;
  ScheduleOverlayPreviewRefresh;
end;

procedure TMainForm.ComboFontDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
var
  CB: TComboBox;
  FontName, LabelText: string;
  TextY: Integer;
  IsHighlight: Boolean;
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or FAllowClose then Exit;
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

procedure TMainForm.BtnPickTimeFontClick(Sender: TObject);
begin
  if not Assigned(FontDlg) then Exit;
  FontDlg.Font.Name := GetSelectedFontName(ComboTimeFont, 'Sans');
  FontDlg.Font.Size := SafeSpinValue(SpinTimeFontSize, 32, 10, 144);
  FontDlg.Font.Style := [fsBold];
  if FontDlg.Execute then
  begin
    if Assigned(ComboTimeFont) then
      SelectFontInCombo(ComboTimeFont, FontDlg.Font.Name);
    if Assigned(SpinTimeFontSize) then
      SpinTimeFontSize.Value := EnsureRange(FontDlg.Font.Size,
        SpinTimeFontSize.MinValue, SpinTimeFontSize.MaxValue);
    ScheduleOverlayPreviewRefresh;
  end;
end;

procedure TMainForm.BtnPickDateFontClick(Sender: TObject);
begin
  if not Assigned(FontDlg) then Exit;
  FontDlg.Font.Name := GetSelectedFontName(ComboDateFont, 'Sans');
  FontDlg.Font.Size := SafeSpinValue(SpinDateFontSize, 14, 8, 96);
  FontDlg.Font.Style := [];
  if FontDlg.Execute then
  begin
    if Assigned(ComboDateFont) then
      SelectFontInCombo(ComboDateFont, FontDlg.Font.Name);
    if Assigned(SpinDateFontSize) then
      SpinDateFontSize.Value := EnsureRange(FontDlg.Font.Size,
        SpinDateFontSize.MinValue, SpinDateFontSize.MaxValue);
    ScheduleOverlayPreviewRefresh;
  end;
end;

procedure TMainForm.StopWallHavenFetch;
begin
  if FFetchThread <> nil then
  begin
    FFetchThread.Terminate;
    FFetchThread.WaitFor;
    FreeAndNil(FFetchThread);
  end;
  if not (csDestroying in ComponentState) then
  begin
    if Assigned(BtnFetchWallHaven) then
    begin
      BtnFetchWallHaven.Enabled := True;
      BtnFetchWallHaven.Caption := 'Fetch Feeds';
    end;
    if Assigned(MnuFetchWH) then
      MnuFetchWH.Enabled := True;
  end;
end;

procedure TMainForm.StartWallHavenFetch(SelectFirstOnReady, IsDailyAuto: Boolean);
var
  I, EnabledOnline, MaxPerSrc: Integer;
  HasWallHavenNSFW: Boolean;
  PurStr, ResolvedRes, ResLabel: string;
  Src: TWallpaperSource;
begin
  if FFetchThread <> nil then
  begin
    if not IsDailyAuto then
      LogMsg('An online source background fetch is already running.');
    Exit;
  end;

  if not IsDailyAuto then
    LoadUIToConfig;

  EnabledOnline := 0;
  HasWallHavenNSFW := False;
  for I := 0 to FConfig.Sources.Count - 1 do
  begin
    Src := FConfig.GetSource(I);
    if Src.Enabled and IsOnlineSourceKind(Src.Kind) then
    begin
      Inc(EnabledOnline);
      if (Src.Kind = skWallHaven) and (Copy(Src.Purity, 3, 1) = '1') then
        HasWallHavenNSFW := True;
    end;
  end;

  if EnabledOnline = 0 then
  begin
    if (not IsDailyAuto) and AddOrUpdateActiveOnlineProvider(True) then
    begin
      EnabledOnline := 1;
      PurStr := GetWallHavenPurityStr;
      if (GetSelectedOnlineProvider = skWallHaven) and (Copy(PurStr, 3, 1) = '1') then
        HasWallHavenNSFW := True;
    end
    else
    begin
      if not IsDailyAuto then
        LogMsg('No active online source in checklist. Add or check at least one feed.');
      Exit;
    end;
  end;

  if (not IsDailyAuto) and HasWallHavenNSFW and (Trim(FConfig.WallHavenApiKey) = '') then
    LogMsg('Warning: WallHaven NSFW purity selected without API Key; WallHaven may return empty results or HTTP 401.');

  if not IsDailyAuto then
    FConfig.Save;

  BtnFetchWallHaven.Enabled := False;
  BtnFetchWallHaven.Caption := 'Fetching...';
  MnuFetchWH.Enabled := False;

  ResolvedRes := ResolveScreenMinRes;
  if ResolvedRes = '' then
    ResLabel := 'any'
  else
    ResLabel := ResolvedRes;
  LogMsg(Format('Fetching %d active online feed(s) in background (max %d/folder, res=%s)...',
    [EnabledOnline, FConfig.WallHavenMaxCached, ResLabel]));

  MaxPerSrc := Min(Max(12, FConfig.WallHavenMaxPages * 3), Max(5, FConfig.WallHavenMaxCached));
  FFetchThread := TWallHavenFetchThread.Create(FConfig, MaxPerSrc, FLuminanceCache,
    SelectFirstOnReady, IsDailyAuto, FCurrentSourceImage, ResolvedRes);
  ScheduleNextTick;
end;

procedure TMainForm.PollWallHavenFetch;
var
  State: TWallHavenFetchState;
  Stats: TWallHavenFetchStats;
  Files, Logs: TStringList;
  I: Integer;
  aSelectFirst, IsDailyAuto: Boolean;
  PrevImg: string;
  PrevMons: TStringList;
begin
  if FFetchThread = nil then Exit;

  Logs := TStringList.Create;
  try
    FFetchThread.ConsumeLogs(Logs);
    for I := 0 to Logs.Count - 1 do
      LogMsg(Logs[I]);
  finally
    Logs.Free;
  end;

  State := FFetchThread.GetState;
  if State.Running then Exit;

  Files := TStringList.Create;
  try
    FFetchThread.ConsumeResult(Stats, Files, aSelectFirst, IsDailyAuto);
    FFetchThread.WaitFor;
    FreeAndNil(FFetchThread);

    BtnFetchWallHaven.Enabled := True;
    BtnFetchWallHaven.Caption := 'Fetch Feeds';
    MnuFetchWH.Enabled := True;

    LogMsg(Format('Online fetch complete (%d batch/pg.): %d examined, %d skipped (palette), %d skipped (pixels), %d ready.',
      [Stats.PagesScanned, Stats.CandidatesExamined, Stats.RejectedByPalette, Stats.RejectedByPixels, Stats.DownloadedCount]));

    if Stats.PrunedCount > 0 then
      LogMsg(Format('Cache cleanup: removed %d oldest file(s) by creation date (limit: %d/folder).',
        [Stats.PrunedCount, FConfig.WallHavenMaxCached]));

    if (Stats.DownloadedCount = 0) and (Stats.CandidatesExamined > 0) and
       ((Stats.RejectedByPalette + Stats.RejectedByPixels) >= Stats.CandidatesExamined) then
      LogMsg('Tip: all examined images exceeded the luminance threshold (try raising thresholds or disabling the filter).');

    if (Stats.DownloadedCount > 0) or (Stats.LastError = '') then
    begin
      FConfig.LastDailyRecheckUtc := DateTimeToUnix(Now);
      FConfig.Save;
    end;

    if aSelectFirst and (Files.Count > 0) then
    begin
      PrevImg := FCurrentSourceImage;
      PrevMons := TStringList.Create;
      try
        PrevMons.Assign(FMonitorImages);
        FCurrentSourceImage := Files[0];
        RecordHistory(Files[0]);
        PickDistinctMonitorImages(Files[0], FMonitorImages);
        FRemainingSeconds := Max(1, FConfig.IntervalMinutes) * 60;
        FLastTickTime := Now;
        ApplyWallpaperWithTransition(PrevImg, PrevMons);
      finally
        PrevMons.Free;
      end;
    end;
    StartAsyncScan(FCurrentSourceImage = '');
    ScheduleNextTick;
  finally
    Files.Free;
  end;
end;

procedure TMainForm.CheckDailySourceRecheck(ForceStartupCheck: Boolean);
var
  NowUtc: Int64;
  I, EnabledOnline, EnabledLocal: Integer;
begin
  if not FConfig.DailySourceRecheck then Exit;
  if (FFetchThread <> nil) or (FScanThread <> nil) then Exit;

  NowUtc := DateTimeToUnix(Now);
  if (FConfig.LastDailyRecheckUtc > 0) and ((NowUtc - FConfig.LastDailyRecheckUtc) < 86400) then
    Exit;
  if (FLastDailyRecheckAttemptUtc > 0) and ((NowUtc - FLastDailyRecheckAttemptUtc) < 3600) then
    Exit;

  EnabledOnline := 0;
  EnabledLocal := 0;
  for I := 0 to FConfig.Sources.Count - 1 do
  begin
    if not FConfig.GetSource(I).Enabled then Continue;
    if IsOnlineSourceKind(FConfig.GetSource(I).Kind) then
      Inc(EnabledOnline)
    else
      Inc(EnabledLocal);
  end;

  if (EnabledOnline = 0) and (EnabledLocal = 0) then Exit;

  FLastDailyRecheckAttemptUtc := NowUtc;
  if EnabledOnline > 0 then
  begin
    LogMsg('Daily source recheck: fetching active online feeds in background...');
    StartWallHavenFetch(FCurrentSourceImage = '', True);
  end
  else
  begin
    FConfig.LastDailyRecheckUtc := NowUtc;
    FConfig.Save;
    if not ForceStartupCheck then
    begin
      LogMsg('Daily source recheck: rescanning local PC folders in background...');
      StartAsyncScan(FCurrentSourceImage = '');
    end;
  end;
end;

procedure TMainForm.BtnFetchWallHavenClick(Sender: TObject);
begin
  StartWallHavenFetch(True, False);
end;

procedure TMainForm.ChkAutoStartChange(Sender: TObject);
var
  Msg: string;
begin
  if FLoadingUI then Exit;
  FConfig.AutoStart := ChkAutoStart.Checked;
  if SetAutoStartEnabled(FConfig.AutoStart, Msg) then
  begin
    FConfig.Save;
    if Msg <> '' then LogMsg(Msg);
  end
  else
  begin
    if Msg <> '' then LogMsg(Msg);
    FLoadingUI := True;
    try
      ChkAutoStart.Checked := IsAutoStartEnabled;
      FConfig.AutoStart := ChkAutoStart.Checked;
    finally
      FLoadingUI := False;
    end;
  end;
end;

procedure TMainForm.TransitionControlChange(Sender: TObject);
var
  I: Integer;
begin
  if FLoadingUI then Exit;
  FConfig.EnabledTransitions.Clear;
  for I := 0 to CheckListTransitions.Items.Count - 1 do
  begin
    if CheckListTransitions.Checked[I] then
      FConfig.EnabledTransitions.Add(TransitionToStr(TWallpaperTransition(Ord(wtFade) + I)));
  end;
  FConfig.RandomTransition := ChkRandomTransition.Checked;
  if FConfig.EnabledTransitions.Count = 0 then
    FConfig.TransitionStyle := wtNone
  else
    FConfig.TransitionStyle := StrToTransition(FConfig.EnabledTransitions[0]);
  FConfig.TransitionDurationMs := EnsureRange(SpinTransitionMs.Value,
    SpinTransitionMs.MinValue, SpinTransitionMs.MaxValue);
  UpdateTransitionModeUI;
end;

procedure TMainForm.CheckListTransitionsDblClick(Sender: TObject);
var
  Idx: Integer;
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or FLoadingUI or (not Assigned(CheckListTransitions)) then Exit;
  Idx := CheckListTransitions.ItemIndex;
  if (Idx < 0) or (Idx >= CheckListTransitions.Items.Count) then Exit;
  CheckListTransitions.Checked[Idx] := not CheckListTransitions.Checked[Idx];
  TransitionControlChange(Sender);
end;

procedure TMainForm.BtnSelectAllTransitionsClick(Sender: TObject);
var
  I: Integer;
begin
  for I := 0 to CheckListTransitions.Items.Count - 1 do
    CheckListTransitions.Checked[I] := True;
  TransitionControlChange(nil);
end;

procedure TMainForm.BtnClearTransitionsClick(Sender: TObject);
var
  I: Integer;
begin
  for I := 0 to CheckListTransitions.Items.Count - 1 do
    CheckListTransitions.Checked[I] := False;
  TransitionControlChange(nil);
end;

procedure TMainForm.UpdateMutterNotice;
var
  NoticeText: string;
  ExtActive, ShowNotice: Boolean;
  AvailH: Integer;
begin
  if (not Assigned(LblMutterNotice)) or (not Assigned(CheckListTransitions)) or
     (not Assigned(GrpTransitions)) or (FConfig = nil) then Exit;

  ShowNotice := GetMutterExtensionNotice(FConfig.LinuxBackend, NoticeText, ExtActive);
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

procedure TMainForm.LblMutterNoticeClick(Sender: TObject);
begin
  OpenURL('https://github.com/nightranger73/WallCycle');
end;

procedure TMainForm.AppImageCopyCmdBtnClick(Sender: TObject);
begin
  if FAppImageEnableCmd <> '' then
    Clipboard.AsText := FAppImageEnableCmd;
  if Sender is TButton then
    TButton(Sender).Caption := 'Copied!';
end;

procedure TMainForm.ShowAppImageGnomeExtDialog(const DestDir, EnableCmd: string);
var
  Dlg: TForm;
  LblInfo: TLabel;
  EdtCmd: TEdit;
  BtnCopy, BtnOk: TButton;
begin
  FAppImageEnableCmd := EnableCmd;
  Dlg := TForm.CreateNew(Self);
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
    BtnCopy.OnClick := @AppImageCopyCmdBtnClick;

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
  end;
end;

procedure TMainForm.CheckAppImageGnomeExtAsync(Data: PtrInt);
var
  DestDir, EnableCmd, ErrMsg: string;
begin
  if Data = -1 then Exit;
  if FAllowClose or Application.Terminated or (FConfig = nil) then Exit;

  if TryInstallAppImageGnomeExtension(FConfig.LinuxBackend, DestDir, EnableCmd, ErrMsg) then
  begin
    UpdateMutterNotice;
    LogMsg('AppImage: GNOME Shell extension installed to ' + DestDir);
    LogMsg('Log out and log back in, then run: ' + EnableCmd);
    ShowAppImageGnomeExtDialog(DestDir, EnableCmd);
  end
  else if ErrMsg <> '' then
    LogMsg('AppImage GNOME extension install warning: ' + ErrMsg);
end;

procedure TMainForm.BtnSavePrefsClick(Sender: TObject);
var
  AutoMsg: string;
  OldMultiMode: TMultiMonitorMode;
  OldOrient: TOrientationPreference;
  OldBackend: TLinuxBackendMode;
  OldUseGL: Boolean;
begin
  OldMultiMode := FConfig.MultiMonitorMode;
  OldOrient := FConfig.OrientationPreference;
  OldBackend := FConfig.LinuxBackend;
  OldUseGL := FConfig.UseOpenGLEngine;

  LoadUIToConfig;
  SetAutoStartEnabled(FConfig.AutoStart, AutoMsg);
  FConfig.Save;
  FRemainingSeconds := Min(FRemainingSeconds, Max(1, FConfig.IntervalMinutes) * 60);
  LblDetectedDE.Caption := 'Detected environment: ' + DetectDesktopEnvironment(FConfig.LinuxBackend);
  UpdateMutterNotice;

  SyncLiveEngineLifecycle((OldBackend <> FConfig.LinuxBackend) or (OldUseGL <> FConfig.UseOpenGLEngine) or ShouldUseLiveEngine);
  CheckSmartPause;
  Inc(FTransitionToken);
  if FTagFailedTimestamps <> nil then
    FTagFailedTimestamps.Clear;
  FTagRedrawPending := False;
  if FConfig.TagOverlayEnabled then
    EnsureCurrentWallHavenTagsFetched
  else
    StopTagFetch;
  StartAsyncScan(False);
  if (OldOrient <> FConfig.OrientationPreference) and (FPlaylist.Count > 0) then
    AdvanceWallpaper(1, True)
  else
  begin
    if (OldMultiMode <> FConfig.MultiMonitorMode) and (FCurrentSourceImage <> '') then
      PickDistinctMonitorImages(FCurrentSourceImage, FMonitorImages);
    ApplyCurrentImageWithOverlay;
    ScheduleNextTick;
  end;
  if AutoMsg <> '' then LogMsg(AutoMsg);
  LogMsg('Preferences saved to ' + FConfig.GetConfigFilePath);
end;

procedure TMainForm.UpdateWallHavenInfoActions;
var
  WhId: string;
  HasId: Boolean;
begin
  HasId := ExtractWallHavenIdFromPath(FCurrentSourceImage, WhId);
  MnuOpenWallHavenPage.Enabled := HasId;
  BtnOpenWallHavenPage.Enabled := HasId;
  BtnOpenWallHavenPage.Caption := 'WallHaven.cc Info';
  if HasId then
  begin
    MnuOpenWallHavenPage.Caption := Format('Open Info on WallHaven.cc (%s)', [WhId]);
    BtnOpenWallHavenPage.Hint := 'Open https://wallhaven.cc/w/' + WhId;
    BtnOpenWallHavenPage.ShowHint := True;
  end
  else
  begin
    MnuOpenWallHavenPage.Caption := 'Open Info on WallHaven.cc';
    BtnOpenWallHavenPage.Hint := 'Available when active wallpaper is from WallHaven.cc';
    BtnOpenWallHavenPage.ShowHint := False;
  end;
end;

procedure TMainForm.OpenCurrentWallHavenPage;
var
  WhId, Url: string;
begin
  if Trim(FCurrentSourceImage) = '' then
  begin
    LogMsg('No active wallpaper at the moment: cannot determine WallHaven ID.');
    Exit;
  end;

  if not ExtractWallHavenIdFromPath(FCurrentSourceImage, WhId) then
  begin
    LogMsg('Active wallpaper is not from WallHaven.cc: ' + ExtractFileName(FCurrentSourceImage));
    Exit;
  end;

  Url := 'https://wallhaven.cc/w/' + WhId;
  if OpenURL(Url) then
    LogMsg('Opening WallHaven.cc info page: ' + Url)
  else
    LogMsg('Failed to launch browser to open: ' + Url);
end;

procedure TMainForm.MnuOpenWallHavenPageClick(Sender: TObject);
begin
  OpenCurrentWallHavenPage;
end;

procedure TMainForm.StopTagFetch;
var
  Th: TWallHavenTagFetchThread;
begin
  Th := FTagFetchThread;
  FTagFetchThread := nil;
  if Th <> nil then
  begin
    Th.Terminate;
    Th.WaitFor;
    Th.Free;
  end;
end;

procedure TMainForm.EnsureCurrentWallHavenTagsFetched;
var
  MissingIds: TStringList;
  IdsArr: array of string;
  WhId, FailTsStr: string;
  I: Integer;
  NowUtc, FailUtc: Int64;
  TagCache: TWallHavenTagCache;
  AllTracked, InCooldown: Boolean;
begin
  if (FConfig = nil) or (not FConfig.TagOverlayEnabled) or FAllowClose or Application.Terminated then Exit;

  NowUtc := DateTimeToUnix(Now);
  TagCache := GetWallHavenTagCache;
  if TagCache = nil then Exit;

  MissingIds := TStringList.Create;
  try
    MissingIds.CaseSensitive := False;
    MissingIds.Duplicates := dupIgnore;

    if ExtractWallHavenIdFromPath(FCurrentSourceImage, WhId) then
    begin
      if not TagCache.HasId(WhId) then
      begin
        if FTagFailedTimestamps <> nil then
          FailTsStr := FTagFailedTimestamps.Values[WhId]
        else
          FailTsStr := '';
        FailUtc := StrToInt64Def(FailTsStr, 0);
        InCooldown := (FailUtc > 0) and ((NowUtc - FailUtc) < 45);
        if not InCooldown then
          MissingIds.Add(WhId);
      end;
    end;

    if (FConfig.MultiMonitorMode = mmIndependent) and (FMonitorImages <> nil) then
    begin
      for I := 0 to FMonitorImages.Count - 1 do
      begin
        if ExtractWallHavenIdFromPath(FMonitorImages[I], WhId) then
        begin
          if not TagCache.HasId(WhId) then
          begin
            if FTagFailedTimestamps <> nil then
              FailTsStr := FTagFailedTimestamps.Values[WhId]
            else
              FailTsStr := '';
            FailUtc := StrToInt64Def(FailTsStr, 0);
            InCooldown := (FailUtc > 0) and ((NowUtc - FailUtc) < 45);
            if not InCooldown then
              MissingIds.Add(WhId);
          end;
        end;
      end;
    end;

    if MissingIds.Count = 0 then Exit;

    if FTagFetchThread <> nil then
    begin
      AllTracked := True;
      for I := 0 to MissingIds.Count - 1 do
        if not FTagFetchThread.IsTrackingId(MissingIds[I]) then
        begin
          AllTracked := False;
          Break;
        end;
      if AllTracked then Exit;
      StopTagFetch;
    end;

    SetLength(IdsArr, MissingIds.Count);
    for I := 0 to MissingIds.Count - 1 do
      IdsArr[I] := MissingIds[I];

    FTagFetchThread := TWallHavenTagFetchThread.Create(IdsArr, FConfig.WallHavenApiKey, TagCache);
  finally
    MissingIds.Free;
  end;
end;

procedure TMainForm.PollTagFetch;
var
  Th: TWallHavenTagFetchThread;
  FetchedIds, FailedIds: TStringList;
  TotalTags, I: Integer;
  NowUtc: Int64;
  LastErr, ActiveWhId: string;
  NeedRedraw: Boolean;
begin
  Th := FTagFetchThread;
  if (Th = nil) or Th.IsRunning then Exit;

  FetchedIds := TStringList.Create;
  FailedIds := TStringList.Create;
  try
    if Th.ConsumeResult(FetchedIds, FailedIds, TotalTags, LastErr) then
    begin
      FTagFetchThread := nil;
      Th.WaitFor;
      Th.Free;

      if (FailedIds.Count > 0) and (FTagFailedTimestamps <> nil) then
      begin
        NowUtc := DateTimeToUnix(Now);
        for I := 0 to FailedIds.Count - 1 do
          FTagFailedTimestamps.Values[FailedIds[I]] := IntToStr(NowUtc);
      end;

      if LastErr <> '' then
        LogMsg(LastErr);

      if FetchedIds.Count > 0 then
      begin
        if FTagFailedTimestamps <> nil then
          for I := 0 to FetchedIds.Count - 1 do
            FTagFailedTimestamps.Values[FetchedIds[I]] := '';
        LogMsg(Format('Cached %d WallHaven tag(s) for %d wallpaper(s).', [TotalTags, FetchedIds.Count]));
        NeedRedraw := False;
        if ExtractWallHavenIdFromPath(FCurrentSourceImage, ActiveWhId) and
           (FetchedIds.IndexOf(ActiveWhId) >= 0) then
          NeedRedraw := True;
        if (not NeedRedraw) and (FConfig.MultiMonitorMode = mmIndependent) and (FMonitorImages <> nil) then
        begin
          for I := 0 to FMonitorImages.Count - 1 do
            if ExtractWallHavenIdFromPath(FMonitorImages[I], ActiveWhId) and
               (FetchedIds.IndexOf(ActiveWhId) >= 0) then
            begin
              NeedRedraw := True;
              Break;
            end;
        end;

        if NeedRedraw and FConfig.TagOverlayEnabled then
        begin
          if IsSoftwareTransitioning or
             (ShouldUseLiveEngine and IsLiveEngineReady and IsLiveEngineTransitioning) then
            FTagRedrawPending := True
          else
            ApplyCurrentImageWithOverlay;
        end;
      end;
    end;
  finally
    FailedIds.Free;
    FetchedIds.Free;
  end;
end;

procedure TMainForm.SetTagOverlayEnabled(AEnabled: Boolean);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or (FConfig = nil) then Exit;
  Inc(FTransitionToken);
  CancelSoftwareTransition;
  FConfig.TagOverlayEnabled := AEnabled;
  FLoadingUI := True;
  try
    if Assigned(ChkTagOverlayEnabled) then
      ChkTagOverlayEnabled.Checked := AEnabled;
  finally
    FLoadingUI := False;
  end;
  if Assigned(MnuToggleTagOverlay) then
    MnuToggleTagOverlay.Checked := AEnabled;
  FConfig.Save;
  ScheduleOverlayPreviewRefresh;
  if AEnabled then
  begin
    if FTagFailedTimestamps <> nil then
      FTagFailedTimestamps.Clear;
    FTagRedrawPending := False;
    LogMsg('Wallpaper Info & Tags overlay enabled.');
    EnsureCurrentWallHavenTagsFetched;
  end
  else
  begin
    StopTagFetch;
    FTagRedrawPending := False;
    LogMsg('Wallpaper Info & Tags overlay disabled.');
  end;
  ApplyCurrentImageWithOverlay;
  ScheduleNextTick;
end;

procedure TMainForm.MnuToggleTagOverlayClick(Sender: TObject);
begin
  if FConfig <> nil then
    SetTagOverlayEnabled(not FConfig.TagOverlayEnabled);
end;

procedure TMainForm.MnuShowPrefsClick(Sender: TObject);
begin
  Application.ShowMainForm := True;
  Show;
  WindowState := wsNormal;
  BringToFront;
end;

procedure TMainForm.TrayIcon1Click(Sender: TObject);
begin
  TransitionControlChange(nil);
  AdvanceWallpaper(1, True);
end;

procedure TMainForm.MnuExitClick(Sender: TObject);
begin
  FAllowClose := True;
  Inc(FTransitionToken);
  TickTimer.Enabled := False;
  TrayIcon1.Visible := False;
  Close;
  if not Application.Terminated then
    Application.Terminate;
end;

procedure TMainForm.HandleCommandArgs(const Args: array of string;
  FromOtherInstance: Boolean);
var
  I: Integer;
  Arg: string;
begin
  if (Length(Args) = 0) and FromOtherInstance then
  begin
    MnuShowPrefsClick(nil);
    LogMsg('Second instance detected (TUniqueInstance): window brought to front.');
    Exit;
  end;

  for I := Low(Args) to High(Args) do
  begin
    Arg := LowerCase(Trim(Args[I]));
    if (Arg = '--next') or (Arg = '-n') then
    begin
      LogMsg('CLI command: ' + Arg);
      AdvanceWallpaper(1, True);
    end
    else if (Arg = '--previous') or (Arg = '--prev') or (Arg = '-p') then
    begin
      LogMsg('CLI command: ' + Arg);
      NavigatePrevious;
    end
    else if Arg = '--pause' then
      SetPausedState(True)
    else if Arg = '--resume' then
      SetPausedState(False)
    else if Arg = '--toggle-pause' then
      SetPausedState(not FPaused)
    else if (Arg = '--favorite') or (Arg = '-f') then
      SaveCurrentFavorite
    else if (Arg = '--blacklist') or (Arg = '-b') then
      BlacklistCurrentWallpaper
    else if (Arg = '--apply') or (Arg = '--refresh') then
    begin
      LogMsg('CLI command: ' + Arg);
      ApplyCurrentImageWithOverlay;
      ScheduleNextTick;
    end
    else if Arg = '--fetch' then
      BtnFetchWallHavenClick(nil)
    else if (Arg = '--info') or (Arg = '--wallhaven-info') or
            (Arg = '--open-wallhaven') or (Arg = '-i') then
    begin
      LogMsg('CLI command: ' + Arg);
      OpenCurrentWallHavenPage;
    end
    else if (Arg = '--toggle-tags') or (Arg = '--tags') then
      SetTagOverlayEnabled(not FConfig.TagOverlayEnabled)
    else if Arg = '--tags-on' then
      SetTagOverlayEnabled(True)
    else if Arg = '--tags-off' then
      SetTagOverlayEnabled(False)
    else if Arg = '--show' then
      MnuShowPrefsClick(nil)
    else if Arg = '--minimized' then
    begin
      Application.ShowMainForm := False;
      Visible := False;
      Hide;
    end
    else if (Arg = '--quit') or (Arg = '--exit') then
      MnuExitClick(nil)
    else if Arg <> '' then
      LogMsg('Ignored CLI argument: ' + Args[I]);
  end;
end;

procedure TMainForm.UniqueInstance1OtherInstance(Sender: TObject;
  ParamCount: Integer; const Parameters: array of string);
begin
  HandleCommandArgs(Parameters, True);
end;

end.
