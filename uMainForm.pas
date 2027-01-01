unit uMainForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, Types, DateUtils, Forms, Controls, Graphics, Dialogs,
  ComCtrls, StdCtrls, ExtCtrls, Spin, Menus, CheckLst, Grids, Math, LCLType, LCLIntf,
  Clipbrd, UniqueInstance,
  uConfig, uLuminanceFilter, uPlaylistScanner, uImageOverlay,
  uWallpaperBackend, uWallHavenClient, uEmbeddedIcon, uShaderEngine, uLiveWallpaper,
  uGalleryThumbEngine, uSlideshowEngine, uEffectPreview, uWallpaperPicker,
  uOverlayPreview, uPlatformDialogs, uUpdater;

type
  TMainForm = class(TForm)
    PageControl1: TPageControl;
    TabSources: TTabSheet;
    TabSlideshow: TTabSheet;
    TabOverlay: TTabSheet;
    TabGallery: TTabSheet;
    TabSystem: TTabSheet;

    // Unified Sources Checklist, Online Feed Editor & Global Brightness Filter
    GrpActiveSources: TGroupBox;
    CheckListSources: TCheckListBox;
    BtnAddFolder: TButton;
    BtnRemoveSource: TButton;
    BtnFetchWallHaven: TButton;
    BtnScanAllSources: TButton;
    ChkSubfolders: TCheckBox;
    ChkDailyRecheck: TCheckBox;
    LblMaxCached: TLabel;
    SpinMaxCached: TSpinEdit;

    GrpWallHavenAdd: TGroupBox;
    LblSourceProvider: TLabel;
    ComboSourceProvider: TComboBox;
    LblFeedEditMode: TLabel;
    BtnNewOnlineFeed: TButton;
    BtnAddWallHaven: TButton;
    BevelProvSep: TBevel;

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
    LblWhGlobalNote: TLabel;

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
    BtnPreviewEffect: TButton;
    BtnSelectAllTransitions: TButton;
    BtnClearTransitions: TButton;
    LblTransitionModeHint: TLabel;
    CheckListTransitions: TCheckListBox;
    LblMutterNotice: TLabel;

    // Persistent Bottom Footer Bar
    PanelFooter: TPanel;
    BevelFooter: TBevel;
    LblCurrentFile: TLabel;
    LblUnsavedNotice: TLabel;
    BtnPrevWallpaper: TButton;
    BtnPauseResume: TButton;
    BtnNextWallpaper: TButton;
    BtnFavorite: TButton;
    BtnBlacklist: TButton;
    BtnOpenWallHavenPage: TButton;
    BtnSavePrefs: TButton;

    // Overlay controls
    GrpClockOverlay: TGroupBox;
    ChkOverlayEnabled: TCheckBox;
    LblClockCorner: TLabel;
    ComboClockCorner: TComboBox;
    LblDateFmt: TLabel;
    EditDateFmt: TEdit;
    ComboDatePreset: TComboBox;
    LblTimeFmt: TLabel;
    EditTimeFmt: TEdit;
    ComboTimePreset: TComboBox;
    ChkShowSeconds: TCheckBox;
    LblFormatTip: TLabel;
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
    GrpOverlayPreview: TGroupBox;
    PanelOverlayPreview: TPanel;
    PanelPreviewCard: TPanel;
    LblPreviewTime: TLabel;
    LblPreviewDate: TLabel;
    PanelPreviewTags: TPanel;
    LblPreviewTagsHdr: TLabel;
    LblPreviewTagsBody: TLabel;
    LblOverlayOverlapWarn: TLabel;
    LblPreviewHint: TLabel;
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

    // Gallery & History controls
    ComboGalleryFilter: TComboBox;
    LblGallerySearch: TLabel;
    EdtGallerySearch: TEdit;
    LblGalleryCount: TLabel;
    BtnGalleryRefresh: TButton;
    GridGallery: TDrawGrid;
    GrpGallerySelected: TGroupBox;
    LblGalleryFile: TLabel;
    LblGalleryMeta: TLabel;
    LblGalleryTags: TLabel;
    BtnGalleryApply: TButton;
    BtnGalleryFavorite: TButton;
    BtnGalleryBlacklist: TButton;
    BtnGalleryOpenWeb: TButton;

    // System & Logs
    GrpRenderEngine: TGroupBox;
    LblDetectedDE: TLabel;
    LblAppVersion: TLabel;
    LblBackendMode: TLabel;
    ComboBackend: TComboBox;
    ChkUseOpenGLEngine: TCheckBox;
    GrpBehaviorTools: TGroupBox;
    ChkAutoCheckUpdates: TCheckBox;
    ChkStartMinimized: TCheckBox;
    ChkAutoStart: TCheckBox;
    ChkSmartPauseFullscreen: TCheckBox;
    ChkSmartPauseBattery: TCheckBox;
    BtnOpenFavorites: TButton;
    BtnClearBlacklist: TButton;
    BtnScreensaver: TButton;
    BtnCheckUpdates: TButton;
    GrpActivityLog: TGroupBox;
    MemoLog: TMemo;
    BtnCopyLog: TButton;
    BtnClearLog: TButton;

    // Non-visual components
    SelectDirDlg: TSelectDirectoryDialog;
    FontDlg: TFontDialog;
    TrayIcon1: TTrayIcon;
    TrayMenu: TPopupMenu;
    MnuWallpaperPicker: TMenuItem;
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
    procedure BtnNewOnlineFeedClick(Sender: TObject);
    procedure BtnAddWallHavenClick(Sender: TObject);
    procedure BtnRemoveSourceClick(Sender: TObject);
    procedure BtnScanAllSourcesClick(Sender: TObject);
    procedure GeneralSettingChange(Sender: TObject);
    procedure DarkFilterControlChange(Sender: TObject);
    procedure BtnPrevWallpaperClick(Sender: TObject);
    procedure BtnPauseResumeClick(Sender: TObject);
    procedure BtnNextWallpaperClick(Sender: TObject);
    procedure BtnFavoriteClick(Sender: TObject);
    procedure BtnBlacklistClick(Sender: TObject);
    procedure BtnOpenFavoritesClick(Sender: TObject);
    procedure BtnClearBlacklistClick(Sender: TObject);
    procedure BtnScreensaverClick(Sender: TObject);
    procedure BtnCheckUpdatesClick(Sender: TObject);
    procedure BtnCopyLogClick(Sender: TObject);
    procedure BtnClearLogClick(Sender: TObject);
    procedure ComboTimePresetChange(Sender: TObject);
    procedure ComboDatePresetChange(Sender: TObject);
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
    procedure BtnPreviewEffectClick(Sender: TObject);
    procedure BtnSelectAllTransitionsClick(Sender: TObject);
    procedure BtnClearTransitionsClick(Sender: TObject);
    procedure LblMutterNoticeClick(Sender: TObject);
    procedure PageControl1Change(Sender: TObject);
    procedure GalleryFilterChange(Sender: TObject);
    procedure BtnGalleryRefreshClick(Sender: TObject);
    procedure GridGalleryDrawCell(Sender: TObject; aCol, aRow: Integer;
      aRect: TRect; aState: TGridDrawState);
    procedure GridGallerySelectCell(Sender: TObject; aCol, aRow: Integer;
      var CanSelect: Boolean);
    procedure GridGalleryDblClick(Sender: TObject);
    procedure GridGalleryResize(Sender: TObject);
    procedure BtnGalleryApplyClick(Sender: TObject);
    procedure BtnGalleryFavoriteClick(Sender: TObject);
    procedure BtnGalleryBlacklistClick(Sender: TObject);
    procedure BtnGalleryOpenWebClick(Sender: TObject);
    procedure TrackMaxLumChange(Sender: TObject);
    procedure TrackIconLumChange(Sender: TObject);
    procedure TickTimerTimer(Sender: TObject);
    procedure MnuWallpaperPickerClick(Sender: TObject);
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
    FHistory: TWallpaperHistory;
    FMonitorImages: TStringList;
    FCurrentIndex: Integer;
    FCurrentSourceImage: string;
    FToggleSlot: Integer;
    FRemainingSeconds: Integer;
    FLastTickTime: TDateTime;
    FLastMinuteRendered: Word;
    FPaused: Boolean;
    FSmartPaused: Boolean;
    FFullscreenSmartPaused: Boolean;
    FFullscreenPauseSinceTick: QWord;
    FLiveEngineSuspendedForVram: Boolean;
    FLiveResumeRedrawPending: Boolean;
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
    FLiveEngineEverReady: Boolean;
    FLiveAutoRecoverCount: Integer;
    FLiveLastRecoverTick: QWord;
    FLiveReadySinceTick: QWord;
    FSequentialTransIdx: Integer;
    FEditingSourceIdx: Integer;
    FHasUnsavedChanges: Boolean;

    // Modular engine controllers
    FSoftTransRunner: TSoftTransitionRunner;
    FEffectPreview: TEffectPreviewController;
    FWallpaperPicker: TWallpaperPickerController;
    FPickerOpenPending: Boolean;

    // Visual Gallery & History state
    FGalleryItems: TStringList;
    FGalleryCache: TGalleryThumbCache;
    FGalleryThumbThread: TGalleryThumbThread;
    FGalleryThumbTimer: TTimer;
    FGallerySelectedIdx: Integer;
    FGalleryFilterSrcMap: array of Integer;

    // GitHub Releases update checker
    FUpdateThread: TUpdateCheckThread;
    FPendingUpdateValid: Boolean;
    FPendingUpdateRes: TUpdateCheckResult;

    procedure StartUpdateCheck(ManualCheck: Boolean);
    procedure StopUpdateCheck;
    procedure PollUpdateCheck;
    procedure ShowUpdateDialogAndHandle(const CheckRes: TUpdateCheckResult);

    procedure LogMsg(const S: string);
    procedure MarkSettingsDirty;
    procedure ClearSettingsDirty;
    procedure ResetOnlineFeedEditorMode;
    procedure UpdateDarkFilterControlsEnabled;
    procedure UpdateOverlayControlsEnabled;
    procedure SyncOverlayFormatPresets;
    procedure ScheduleOverlayPreviewRefresh;
    procedure RefreshOverlayPreviewUI;
    function ShouldUseLiveEngine: Boolean;
    procedure SyncLiveEngineLifecycle(ForceRestartIfFailed: Boolean = False);
    procedure SuspendLiveEngineForVramFlush;
    procedure ResumeLiveEngineFromVramFlush(RedrawNow: Boolean);
    procedure PollLiveEngineStatus;
    procedure CancelSoftwareTransition;
    function IsSoftwareTransitioning: Boolean;
    function ResolveSelectedPreviewTransition: TWallpaperTransition;
    procedure PopulateTransitionChecklist;
    procedure UpdateTransitionModeUI;
    procedure UpdateMutterNotice;
    procedure CheckAppImageGnomeExtAsync(Data: PtrInt);
    procedure SyncChecklistFromConfig;
    procedure SyncGalleryFilterCombo;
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
    procedure OpenWallpaperPicker(AllowToggle: Boolean);
    procedure OnWallpaperPickerSelect(const SelectedPath: string);

    // Visual Gallery & History helpers
    procedure StopGalleryThumbThread;
    procedure EnsureGalleryThumbThread;
    procedure GalleryThumbTimerTick(Sender: TObject);
    procedure RebuildGalleryList;
    procedure UpdateGalleryGridLayout;
    function GetSelectedGalleryPath: string;
    procedure UpdateGallerySelectedDetails;
    procedure ApplySpecificWallpaper(const TargetPath: string);
  end;

var
  MainForm: TMainForm;

implementation

{$IFDEF LINUX}
uses
  uLinuxScreensaver;
{$ENDIF}
{$IFDEF WINDOWS}
uses
  uWinScreensaver;
{$ENDIF}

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
  Result := GetComboSelectedFontName(CB, Fallback);
end;

function TMainForm.SafeSpinValue(SE: TSpinEdit; DefaultVal, MinVal, MaxVal: Integer): Integer;
begin
  Result := SafeReadSpinValue(SE, DefaultVal, MinVal, MaxVal);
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
    if FLiveEngineSuspendedForVram then Exit;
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
    FLiveEngineSuspendedForVram := False;
    FLiveResumeRedrawPending := False;
    if St <> lesStopped then
    begin
      StopLiveWallpaperEngine;
      LogMsg('OpenGL 3.3 Live Engine stopped (using classic OS wallpaper backend).');
    end;
    FLiveEngineActiveLogged := False;
    FLiveEngineFallbackLogged := False;
  end;
end;

procedure TMainForm.SuspendLiveEngineForVramFlush;
var
  St: TLiveEngineStatus;
  Msg: string;
begin
  if FLiveEngineSuspendedForVram or (not ShouldUseLiveEngine) then Exit;
  if (FEffectPreview <> nil) and FEffectPreview.Active then Exit;
  if (FWallpaperPicker <> nil) and FWallpaperPicker.Active then Exit;
  St := GetLiveEngineStatus(Msg);
  if St = lesStopped then Exit;

  FLiveEngineSuspendedForVram := True;
  FLiveResumeRedrawPending := False;
  StopLiveWallpaperEngine;
  FLiveEngineActiveLogged := False;
  FLiveEngineFallbackLogged := False;
  FLiveAutoRecoverCount := 0;
  FLiveLastRecoverTick := 0;
  FLiveReadySinceTick := 0;
  LogMsg('Fullscreen VRAM flush: OpenGL 3.3 Live Engine suspended (VRAM released).');
  UpdateCurrentStatusUI;
end;

procedure TMainForm.ResumeLiveEngineFromVramFlush(RedrawNow: Boolean);
begin
  if not FLiveEngineSuspendedForVram then Exit;
  FLiveEngineSuspendedForVram := False;

  if ShouldUseLiveEngine then
  begin
    FLiveEngineActiveLogged := False;
    FLiveEngineFallbackLogged := False;
    LogMsg('Fullscreen ended — restarting OpenGL 3.3 Live Engine.');
    StartLiveWallpaperEngine;
    if RedrawNow and (FCurrentSourceImage <> '') and FileExists(FCurrentSourceImage) then
    begin
      if WaitForLiveEngineReady(600) and IsLiveEngineReady then
        ApplyCurrentImageWithOverlay
      else
        FLiveResumeRedrawPending := True;
    end;
  end;
  UpdateCurrentStatusUI;
end;

procedure TMainForm.PollLiveEngineStatus;
var
  St: TLiveEngineStatus;
  Msg: string;
  ShaderLogs: TStringList;
  I: Integer;
  NowTick, CooldownMs: QWord;
begin
  if (not ShouldUseLiveEngine) or FLiveEngineSuspendedForVram then Exit;
  St := GetLiveEngineStatus(Msg);
  NowTick := GetTickCount64;

  if St = lesReady then
  begin
    FLiveEngineEverReady := True;
    if FLiveReadySinceTick = 0 then
      FLiveReadySinceTick := NowTick
    else if (FLiveAutoRecoverCount > 0) and ((NowTick - FLiveReadySinceTick) >= 60000) then
      FLiveAutoRecoverCount := 0;

    if not FLiveEngineActiveLogged then
    begin
      FLiveEngineActiveLogged := True;
      LogMsg('OpenGL 3.3 Live Engine active: ' + Msg);
    end;
  end
  else if St = lesFailed then
  begin
    FLiveReadySinceTick := 0;
    // If the OpenGL desktop surface was previously working and was lost
    // (e.g. Windows sleep/Explorer restart/DWM reset/GPU TDR), auto-recreate it cleanly.
    if FLiveEngineEverReady and (FLiveAutoRecoverCount < 6) then
    begin
      if FLiveAutoRecoverCount = 0 then
        CooldownMs := 1200
      else
        CooldownMs := 5000;
      if (FLiveLastRecoverTick = 0) or ((NowTick - FLiveLastRecoverTick) >= CooldownMs) then
      begin
        Inc(FLiveAutoRecoverCount);
        FLiveLastRecoverTick := NowTick;
        LogMsg(Format('OpenGL 3.3 Live Engine surface lost (%s) — auto-recreating (%d/6)...',
          [Msg, FLiveAutoRecoverCount]));
        StopLiveWallpaperEngine;
        FLiveEngineActiveLogged := False;
        FLiveEngineFallbackLogged := False;
        StartLiveWallpaperEngine;
        if (FCurrentSourceImage <> '') and FileExists(FCurrentSourceImage) then
          FLiveResumeRedrawPending := True;
        UpdateCurrentStatusUI;
        Exit;
      end;
    end
    else if not FLiveEngineFallbackLogged then
    begin
      FLiveEngineFallbackLogged := True;
      FLiveResumeRedrawPending := False;
      LogMsg('OpenGL 3.3 Live Engine unavailable (' + Msg + ') — using classic OS backend fallback.');
    end;
  end;

  ShaderLogs := TStringList.Create;
  try
    DrainShaderEngineLogs(ShaderLogs);
    for I := 0 to ShaderLogs.Count - 1 do
      LogMsg(ShaderLogs[I]);
  finally
    ShaderLogs.Free;
  end;

  if (St = lesReady) and FLiveResumeRedrawPending then
  begin
    FLiveResumeRedrawPending := False;
    if (FCurrentSourceImage <> '') and FileExists(FCurrentSourceImage) then
      ApplyCurrentImageWithOverlay;
  end;
end;

procedure TMainForm.CancelSoftwareTransition;
begin
  if FSoftTransRunner <> nil then
    FSoftTransRunner.Cancel;
end;

function TMainForm.IsSoftwareTransitioning: Boolean;
begin
  Result := (FSoftTransRunner <> nil) and FSoftTransRunner.IsRunning;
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
  {$IFNDEF LINUX}
  if Assigned(LblBackendMode) then LblBackendMode.Visible := False;
  if Assigned(ComboBackend) then ComboBackend.Visible := False;
  if Assigned(GrpRenderEngine) and Assigned(GrpBehaviorTools) and Assigned(GrpActivityLog) then
  begin
    GrpRenderEngine.Height := GrpRenderEngine.Height - Scale96ToForm(36);
    GrpBehaviorTools.Top := GrpRenderEngine.Top + GrpRenderEngine.Height + Scale96ToForm(8);
    GrpActivityLog.Top := GrpBehaviorTools.Top + GrpBehaviorTools.Height + Scale96ToForm(8);
    GrpActivityLog.Height := TabSystem.ClientHeight - GrpActivityLog.Top - Scale96ToForm(12);
  end;
  {$ENDIF}
  {$IFDEF DARWIN}
  if Assigned(BtnScreensaver) then
    BtnScreensaver.Visible := False;
  {$ENDIF}

  CacheFile := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'luminance_cache.json';
  FLuminanceCache := TLuminanceCache.Create(CacheFile);
  FLuminanceCache.Load;

  FScanThread := nil;
  FFetchThread := nil;
  FTagFetchThread := nil;
  FUpdateThread := nil;
  FPendingUpdateValid := False;
  FillChar(FPendingUpdateRes, SizeOf(FPendingUpdateRes), 0);
  FTagFailedTimestamps := TStringList.Create;
  FTagFailedTimestamps.CaseSensitive := False;
  FTagRedrawPending := False;
  FPlaylist := TStringList.Create;
  FHistory := TWallpaperHistory.Create;
  FMonitorImages := TStringList.Create;
  FCurrentIndex := -1;
  FToggleSlot := 0;
  FSequentialTransIdx := 0;
  FEditingSourceIdx := -1;
  FHasUnsavedChanges := False;
  FRemainingSeconds := FConfig.IntervalMinutes * 60;
  FLastTickTime := Now;
  FLastMinuteRendered := 99;
  FPaused := False;
  FSmartPaused := False;
  FFullscreenSmartPaused := False;
  FFullscreenPauseSinceTick := 0;
  FLiveEngineSuspendedForVram := False;
  FLiveResumeRedrawPending := False;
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
  FLiveEngineEverReady := False;
  FLiveAutoRecoverCount := 0;
  FLiveLastRecoverTick := 0;
  FLiveReadySinceTick := 0;

  FSoftTransRunner := TSoftTransitionRunner.Create(Self, FConfig, @LogMsg, @UpdateCurrentStatusUI);
  FEffectPreview := TEffectPreviewController.Create(Self, @LogMsg);
  FWallpaperPicker := TWallpaperPickerController.Create(Self, FConfig, FLuminanceCache,
    @OnWallpaperPickerSelect, @LogMsg);
  FPickerOpenPending := False;

  FGalleryItems := TStringList.Create;
  FGalleryCache := TGalleryThumbCache.Create;
  FGalleryThumbThread := nil;
  FGallerySelectedIdx := -1;
  SetLength(FGalleryFilterSrcMap, 0);
  FGalleryThumbTimer := TTimer.Create(Self);
  FGalleryThumbTimer.Enabled := False;
  FGalleryThumbTimer.Interval := 60;
  FGalleryThumbTimer.OnTimer := @GalleryThumbTimerTick;

  Randomize;
  PopulateSystemFonts;
  PopulateTransitionChecklist;
  ConfigToUI;
  LblDetectedDE.Caption := 'Detected environment: ' + DetectDesktopEnvironment(FConfig.LinuxBackend);
  if Assigned(LblAppVersion) then
    LblAppVersion.Caption := 'Version: ' + GetAppVersionDisplay;
  LogMsg('WallCycle ' + GetAppVersionDisplay + ' started.');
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

  if (not Application.Terminated) and FConfig.AutoCheckUpdates and
     ((FConfig.LastUpdateCheckUtc <= 0) or
      ((DateTimeToUnix(Now) - FConfig.LastUpdateCheckUtc) >= 86400)) then
    StartUpdateCheck(False);
end;

procedure TMainForm.FormDestroy(Sender: TObject);
begin
  FAllowClose := True;
  Inc(FTransitionToken);
  if FEffectPreview <> nil then
    FEffectPreview.Stop(False);
  CancelSoftwareTransition;
  if Assigned(TickTimer) then
    TickTimer.Enabled := False;
  if Assigned(PreviewTimer) then
    PreviewTimer.Enabled := False;
  if Assigned(FGalleryThumbTimer) then
    FGalleryThumbTimer.Enabled := False;
  StopUpdateCheck;
  StopGalleryThumbThread;
  StopTagFetch;
  StopWallHavenFetch;
  StopAsyncScan;
  StopLiveWallpaperEngine;
  FreeAndNil(FWallpaperPicker);
  FreeAndNil(FEffectPreview);
  FreeAndNil(FSoftTransRunner);
  FreeAndNil(FGalleryCache);
  FreeAndNil(FGalleryItems);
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

procedure TMainForm.MarkSettingsDirty;
begin
  if FLoadingUI or (csLoading in ComponentState) or (csDestroying in ComponentState) or FAllowClose then
    Exit;
  FHasUnsavedChanges := True;
  if Assigned(LblUnsavedNotice) then
    LblUnsavedNotice.Visible := True;
  if Assigned(BtnSavePrefs) then
    BtnSavePrefs.Caption := 'Save & Apply *';
end;

procedure TMainForm.ClearSettingsDirty;
begin
  FHasUnsavedChanges := False;
  if Assigned(LblUnsavedNotice) then
    LblUnsavedNotice.Visible := False;
  if Assigned(BtnSavePrefs) then
    BtnSavePrefs.Caption := 'Save & Apply';
end;

procedure TMainForm.ResetOnlineFeedEditorMode;
begin
  FEditingSourceIdx := -1;
  if Assigned(LblFeedEditMode) then
  begin
    LblFeedEditMode.Caption := 'Mode: Adding new online feed';
    LblFeedEditMode.Font.Color := clGrayText;
    LblFeedEditMode.Font.Style := [];
  end;
  if Assigned(BtnAddWallHaven) then
    BtnAddWallHaven.Caption := 'Add Feed';
end;

procedure TMainForm.UpdateDarkFilterControlsEnabled;
var
  EnDark, EnIcon: Boolean;
begin
  EnDark := Assigned(ChkDarkFilter) and ChkDarkFilter.Checked;
  EnIcon := EnDark and Assigned(ChkIconZone) and ChkIconZone.Checked;

  if Assigned(LblMaxLum) then LblMaxLum.Enabled := EnDark;
  if Assigned(TrackMaxLum) then TrackMaxLum.Enabled := EnDark;
  if Assigned(ChkIconZone) then ChkIconZone.Enabled := EnDark;
  if Assigned(LblIconLum) then LblIconLum.Enabled := EnIcon;
  if Assigned(TrackIconLum) then TrackIconLum.Enabled := EnIcon;
end;

procedure TMainForm.UpdateOverlayControlsEnabled;
var
  EnClock, EnTags, EnOp: Boolean;
begin
  EnClock := Assigned(ChkOverlayEnabled) and ChkOverlayEnabled.Checked;
  EnOp := EnClock and (not (Assigned(ChkOverlayTransparentBg) and ChkOverlayTransparentBg.Checked));
  EnTags := Assigned(ChkTagOverlayEnabled) and ChkTagOverlayEnabled.Checked;

  if Assigned(LblClockCorner) then LblClockCorner.Enabled := EnClock;
  if Assigned(ComboClockCorner) then ComboClockCorner.Enabled := EnClock;
  if Assigned(LblMarginX) then LblMarginX.Enabled := EnClock;
  if Assigned(SpinMarginX) then SpinMarginX.Enabled := EnClock;
  if Assigned(LblMarginY) then LblMarginY.Enabled := EnClock;
  if Assigned(SpinMarginY) then SpinMarginY.Enabled := EnClock;
  if Assigned(LblTimeFmt) then LblTimeFmt.Enabled := EnClock;
  if Assigned(EditTimeFmt) then EditTimeFmt.Enabled := EnClock;
  if Assigned(ComboTimePreset) then ComboTimePreset.Enabled := EnClock;
  if Assigned(LblDateFmt) then LblDateFmt.Enabled := EnClock;
  if Assigned(EditDateFmt) then EditDateFmt.Enabled := EnClock;
  if Assigned(ComboDatePreset) then ComboDatePreset.Enabled := EnClock;
  if Assigned(ChkShowSeconds) then ChkShowSeconds.Enabled := EnClock;
  if Assigned(LblTimeFont) then LblTimeFont.Enabled := EnClock;
  if Assigned(ComboTimeFont) then ComboTimeFont.Enabled := EnClock;
  if Assigned(SpinTimeFontSize) then SpinTimeFontSize.Enabled := EnClock;
  if Assigned(BtnPickTimeFont) then BtnPickTimeFont.Enabled := EnClock;
  if Assigned(LblDateFont) then LblDateFont.Enabled := EnClock;
  if Assigned(ComboDateFont) then ComboDateFont.Enabled := EnClock;
  if Assigned(SpinDateFontSize) then SpinDateFontSize.Enabled := EnClock;
  if Assigned(BtnPickDateFont) then BtnPickDateFont.Enabled := EnClock;
  if Assigned(ChkOverlayTransparentBg) then ChkOverlayTransparentBg.Enabled := EnClock;
  if Assigned(LblOpacity) then LblOpacity.Enabled := EnOp;
  if Assigned(TrackOpacity) then TrackOpacity.Enabled := EnOp;

  if Assigned(LblTagCorner) then LblTagCorner.Enabled := EnTags;
  if Assigned(ComboTagCorner) then ComboTagCorner.Enabled := EnTags;
  if Assigned(LblTagWidth) then LblTagWidth.Enabled := EnTags;
  if Assigned(SpinTagWidth) then SpinTagWidth.Enabled := EnTags;
  if Assigned(LblTagFontSize) then LblTagFontSize.Enabled := EnTags;
  if Assigned(SpinTagFontSize) then SpinTagFontSize.Enabled := EnTags;
  if Assigned(LblTagMaxCount) then LblTagMaxCount.Enabled := EnTags;
  if Assigned(SpinTagMaxCount) then SpinTagMaxCount.Enabled := EnTags;
  if Assigned(LblTagMarginX) then LblTagMarginX.Enabled := EnTags;
  if Assigned(SpinTagMarginX) then SpinTagMarginX.Enabled := EnTags;
  if Assigned(LblTagMarginY) then LblTagMarginY.Enabled := EnTags;
  if Assigned(SpinTagMarginY) then SpinTagMarginY.Enabled := EnTags;
end;

procedure TMainForm.SyncOverlayFormatPresets;
var
  TFmt, DFmt: string;
  OldLoading: Boolean;
begin
  OldLoading := FLoadingUI;
  FLoadingUI := True;
  try
    if Assigned(ComboTimePreset) and Assigned(EditTimeFmt) then
    begin
      TFmt := LowerCase(Trim(EditTimeFmt.Text));
      if TFmt = 'hh:nn' then
        ComboTimePreset.ItemIndex := 0
      else if TFmt = 'hh:nn:ss' then
        ComboTimePreset.ItemIndex := 1
      else if (TFmt = 'h:nn am/pm') or (TFmt = 'hh:nn am/pm') then
        ComboTimePreset.ItemIndex := 2
      else
        ComboTimePreset.ItemIndex := 3;
    end;

    if Assigned(ComboDatePreset) and Assigned(EditDateFmt) then
    begin
      DFmt := LowerCase(Trim(EditDateFmt.Text));
      if DFmt = 'ddd dd mmm yyyy' then
        ComboDatePreset.ItemIndex := 0
      else if DFmt = 'dddd, d mmmm yyyy' then
        ComboDatePreset.ItemIndex := 1
      else if DFmt = 'yyyy-mm-dd' then
        ComboDatePreset.ItemIndex := 2
      else if DFmt = 'dd/mm/yyyy' then
        ComboDatePreset.ItemIndex := 3
      else
        ComboDatePreset.ItemIndex := 4;
    end;
  finally
    FLoadingUI := OldLoading;
  end;
end;

procedure TMainForm.GeneralSettingChange(Sender: TObject);
begin
  MarkSettingsDirty;
end;

procedure TMainForm.DarkFilterControlChange(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or FAllowClose then Exit;
  UpdateDarkFilterControlsEnabled;
  MarkSettingsDirty;
end;

procedure TMainForm.ComboTimePresetChange(Sender: TObject);
var
  OldLoading: Boolean;
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or FLoadingUI or (not Assigned(ComboTimePreset)) or (not Assigned(EditTimeFmt)) then
    Exit;
  OldLoading := FLoadingUI;
  FLoadingUI := True;
  try
    case ComboTimePreset.ItemIndex of
      0:
        begin
          EditTimeFmt.Text := 'hh:nn';
          if Assigned(ChkShowSeconds) then ChkShowSeconds.Checked := False;
        end;
      1:
        begin
          EditTimeFmt.Text := 'hh:nn:ss';
          if Assigned(ChkShowSeconds) then ChkShowSeconds.Checked := True;
        end;
      2:
        begin
          EditTimeFmt.Text := 'h:nn am/pm';
          if Assigned(ChkShowSeconds) then ChkShowSeconds.Checked := False;
        end;
    end;
  finally
    FLoadingUI := OldLoading;
  end;
  MarkSettingsDirty;
  ScheduleOverlayPreviewRefresh;
end;

procedure TMainForm.ComboDatePresetChange(Sender: TObject);
var
  OldLoading: Boolean;
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or FLoadingUI or (not Assigned(ComboDatePreset)) or (not Assigned(EditDateFmt)) then
    Exit;
  OldLoading := FLoadingUI;
  FLoadingUI := True;
  try
    case ComboDatePreset.ItemIndex of
      0: EditDateFmt.Text := 'ddd dd mmm yyyy';
      1: EditDateFmt.Text := 'dddd, d mmmm yyyy';
      2: EditDateFmt.Text := 'yyyy-mm-dd';
      3: EditDateFmt.Text := 'dd/mm/yyyy';
    end;
  finally
    FLoadingUI := OldLoading;
  end;
  MarkSettingsDirty;
  ScheduleOverlayPreviewRefresh;
end;

procedure TMainForm.BtnCopyLogClick(Sender: TObject);
begin
  if Assigned(MemoLog) and (MemoLog.Lines.Count > 0) then
  begin
    Clipboard.AsText := MemoLog.Lines.Text;
    LogMsg('Activity log copied to clipboard.');
  end;
end;

procedure TMainForm.BtnClearLogClick(Sender: TObject);
begin
  if Assigned(MemoLog) then
    MemoLog.Lines.Clear;
end;

procedure TMainForm.PopulateTransitionChecklist;
var
  T: TWallpaperTransition;
begin
  CheckListTransitions.Items.BeginUpdate;
  try
    CheckListTransitions.Items.Clear;
    for T := wtFade to High(TWallpaperTransition) do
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
  I, OldIdx: Integer;
  Src: TWallpaperSource;
begin
  FConfig.EnsureFavoritesSourceFirst;
  OldIdx := CheckListSources.ItemIndex;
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
  if (OldIdx >= 0) and (OldIdx < CheckListSources.Items.Count) then
    CheckListSources.ItemIndex := OldIdx;
  if Assigned(BtnRemoveSource) then
  begin
    I := CheckListSources.ItemIndex;
    BtnRemoveSource.Enabled := (I >= 0) and (I < FConfig.Sources.Count) and
      (FConfig.GetSource(I).Kind <> skFavorites);
  end;
  SyncGalleryFilterCombo;
end;

procedure TMainForm.SyncGalleryFilterCombo;
var
  I, MapLen, NewIdx: Integer;
  PrevText: string;
  Src: TWallpaperSource;
  OldLoading: Boolean;
begin
  if (not Assigned(ComboGalleryFilter)) or (FConfig = nil) then Exit;

  if (ComboGalleryFilter.ItemIndex >= 0) and
     (ComboGalleryFilter.ItemIndex < ComboGalleryFilter.Items.Count) then
    PrevText := ComboGalleryFilter.Items[ComboGalleryFilter.ItemIndex]
  else
    PrevText := '';

  OldLoading := FLoadingUI;
  FLoadingUI := True;
  try
    ComboGalleryFilter.Items.BeginUpdate;
    try
      ComboGalleryFilter.Items.Clear;
      ComboGalleryFilter.Items.Add('All Wallpapers (Playlist)');
      ComboGalleryFilter.Items.Add('History (Recent)');
      ComboGalleryFilter.Items.Add('Favorites');
      SetLength(FGalleryFilterSrcMap, 0);

      for I := 0 to FConfig.Sources.Count - 1 do
      begin
        Src := FConfig.GetSource(I);
        if Src.Kind = skFavorites then Continue;
        ComboGalleryFilter.Items.Add(Src.DisplayLabel);
        MapLen := Length(FGalleryFilterSrcMap);
        SetLength(FGalleryFilterSrcMap, MapLen + 1);
        FGalleryFilterSrcMap[MapLen] := I;
      end;
    finally
      ComboGalleryFilter.Items.EndUpdate;
    end;

    NewIdx := -1;
    if PrevText <> '' then
      NewIdx := ComboGalleryFilter.Items.IndexOf(PrevText);
    if NewIdx < 0 then
      NewIdx := 0;
    ComboGalleryFilter.ItemIndex := NewIdx;
  finally
    FLoadingUI := OldLoading;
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

  if ShouldUseLiveEngine then
  begin
    if FLiveEngineSuspendedForVram then
      BaseLabel := BaseLabel + '  [OpenGL 3.3 · VRAM Freed]'
    else if IsLiveEngineReady then
      BaseLabel := BaseLabel + '  [OpenGL 3.3]';
  end;

  if FPaused then
    BaseLabel := BaseLabel + '  [Paused]'
  else if FSmartPaused then
    BaseLabel := BaseLabel + '  [Smart Pause: ' + FSmartPauseReason + ']';

  LblCurrentFile.Caption := BaseLabel;
  LblCurrentFile.Hint := FCurrentSourceImage;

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
    UpdateDarkFilterControlsEnabled;

    if Assigned(ChkOverlayEnabled) then
      ChkOverlayEnabled.Checked := FConfig.OverlayEnabled;
    if Assigned(ComboClockCorner) and (ComboClockCorner.Items.Count > 0) then
      ComboClockCorner.ItemIndex := EnsureRange(Ord(FConfig.OverlayCorner), 0, ComboClockCorner.Items.Count - 1);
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
      TrackOpacity.Position := EnsureRange(Integer(FConfig.OverlayBackdropOpacity), TrackOpacity.Min, TrackOpacity.Max);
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

    SyncOverlayFormatPresets;
    UpdateOverlayControlsEnabled;
    ResetOnlineFeedEditorMode;

    ComboBackend.ItemIndex := EnsureRange(Ord(FConfig.LinuxBackend), 0, ComboBackend.Items.Count - 1);
    ChkUseOpenGLEngine.Checked := FConfig.UseOpenGLEngine;
    ChkStartMinimized.Checked := FConfig.StartMinimized;
    ChkAutoStart.Checked := IsAutoStartEnabled or FConfig.AutoStart;
    ChkSmartPauseFullscreen.Checked := FConfig.SmartPauseFullscreen;
    ChkSmartPauseBattery.Checked := FConfig.SmartPauseOnBattery;
    if Assigned(ChkAutoCheckUpdates) then
      ChkAutoCheckUpdates.Checked := FConfig.AutoCheckUpdates;
    UpdateBlacklistButton;
    ClearSettingsDirty;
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
  if Assigned(ComboClockCorner) and (ComboClockCorner.ItemIndex >= 0) then
    FConfig.OverlayCorner := TOverlayCorner(EnsureRange(ComboClockCorner.ItemIndex, Ord(ocTopLeft), Ord(ocBottomRight)));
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
  if Assigned(ChkAutoCheckUpdates) then
    FConfig.AutoCheckUpdates := ChkAutoCheckUpdates.Checked;
end;

procedure TMainForm.UpdateLuminanceLabels;
begin
  LblMaxLum.Caption := Format('Global max luminance (BT.709): %d%%', [TrackMaxLum.Position]);
  LblIconLum.Caption := Format('Icon-zone max luminance (left 24%%): %d%%', [TrackIconLum.Position]);
end;

procedure TMainForm.TrackMaxLumChange(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or FAllowClose then Exit;
  if Assigned(LblMaxLum) and Assigned(LblIconLum) then
    UpdateLuminanceLabels;
  MarkSettingsDirty;
end;

procedure TMainForm.TrackIconLumChange(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or FAllowClose then Exit;
  if Assigned(LblMaxLum) and Assigned(LblIconLum) then
    UpdateLuminanceLabels;
  MarkSettingsDirty;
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
const
  FULLSCREEN_VRAM_FLUSH_DEBOUNCE_MS = 5000;
var
  ShouldPause, IsFullscreenNow, WasVramSuspended: Boolean;
  NewReason: string;
  MinCheckSec: Double;
begin
  if (not FConfig.SmartPauseFullscreen) and (not FConfig.SmartPauseOnBattery) then
  begin
    FFullscreenSmartPaused := False;
    FFullscreenPauseSinceTick := 0;
    if FLiveEngineSuspendedForVram then
      ResumeLiveEngineFromVramFlush(True);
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

  if FFullscreenSmartPaused and (not FLiveEngineSuspendedForVram) and ShouldUseLiveEngine then
    MinCheckSec := 1.8
  else
    MinCheckSec := 3.5;

  if (FLastSmartCheckTime > 0) and (((Now - FLastSmartCheckTime) * 86400.0) < MinCheckSec) then
    Exit;
  FLastSmartCheckTime := Now;

  ShouldPause := False;
  IsFullscreenNow := False;
  NewReason := '';

  if FConfig.SmartPauseFullscreen and IsFullscreenAppActive then
  begin
    ShouldPause := True;
    IsFullscreenNow := True;
    NewReason := 'Fullscreen app/game';
  end
  else if FConfig.SmartPauseOnBattery and IsRunningOnBattery then
  begin
    ShouldPause := True;
    NewReason := 'Battery power';
  end;

  WasVramSuspended := FLiveEngineSuspendedForVram;

  if IsFullscreenNow then
  begin
    if not FFullscreenSmartPaused then
    begin
      FFullscreenSmartPaused := True;
      FFullscreenPauseSinceTick := GetTickCount64;
    end
    else if ShouldUseLiveEngine and (not FLiveEngineSuspendedForVram) and
            ((GetTickCount64 - FFullscreenPauseSinceTick) >= FULLSCREEN_VRAM_FLUSH_DEBOUNCE_MS) then
    begin
      SuspendLiveEngineForVramFlush;
    end;
  end
  else
  begin
    FFullscreenSmartPaused := False;
    FFullscreenPauseSinceTick := 0;
    if FLiveEngineSuspendedForVram then
      ResumeLiveEngineFromVramFlush(True);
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
      if (not WasVramSuspended) and (FCurrentSourceImage <> '') and FConfig.OverlayEnabled then
        ApplyCurrentImageWithOverlay;
    end;
  end
  else if FSmartPaused and (NewReason <> FSmartPauseReason) then
  begin
    FSmartPauseReason := NewReason;
    UpdateCurrentStatusUI;
  end;
end;

procedure TMainForm.ScheduleNextTick;
var
  H, M, S, MS: Word;
  MsToNextMinute, MsToNextSlide, NextInterval: Int64;
  EffectivePaused: Boolean;
begin
  TickTimer.Enabled := False;

  if (FScanThread <> nil) or (FFetchThread <> nil) or (FTagFetchThread <> nil) or
     (FUpdateThread <> nil) or FTagRedrawPending or FLiveResumeRedrawPending then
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
    if FFullscreenSmartPaused and (not FLiveEngineSuspendedForVram) and ShouldUseLiveEngine then
      TickTimer.Interval := 2000
    else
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
      if FPickerOpenPending and (FPlaylist.Count > 0) then
      begin
        FPickerOpenPending := False;
        OpenWallpaperPicker(False);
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
    if FPickerOpenPending then
    begin
      FPickerOpenPending := False;
      OpenWallpaperPicker(False);
    end;
    if Assigned(PageControl1) and (PageControl1.ActivePage = TabGallery) then
      RebuildGalleryList;
    ScheduleNextTick;
    if FStartupRecheckPending then
    begin
      FStartupRecheckPending := False;
      CheckDailySourceRecheck(True);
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

  if FLiveEngineSuspendedForVram then
    ResumeLiveEngineFromVramFlush(False);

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

        if (Steps > 1) and (FSoftTransRunner <> nil) then
        begin
          FSoftTransRunner.Start(PrevBmp, NextBmp, ActiveTrans, RenderDir, Steps, StepDelay, UseFastBMP);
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

procedure TMainForm.NavigatePrevious;
var
  PrevIdx, Idx: Integer;
  Target, PrevImg: string;
  PrevMons: TStringList;
  Stats: TLuminanceStats;
begin
  if FHistory <> nil then
  begin
    PrevIdx := FHistory.Position - 1;
    while PrevIdx >= 0 do
    begin
      Target := FHistory.Items[PrevIdx];
      if IsCandidateEligible(Target, FConfig, FLuminanceCache, Stats, @LogMsg) then
      begin
        FHistory.Position := PrevIdx;
        PrevImg := FCurrentSourceImage;
        PrevMons := TStringList.Create;
        try
          PrevMons.Assign(FMonitorImages);
          FCurrentSourceImage := Target;
          Idx := FPlaylist.IndexOf(Target);
          if Idx >= 0 then FCurrentIndex := Idx;
          PickDistinctMonitorImages(Target, FConfig, FPlaylist, FLuminanceCache, FMonitorImages, @LogMsg);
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

  GetDesiredOrientationForRect(FConfig, TargetW, TargetH, RequireOrient, WantPortrait);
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

      if PassRequire and (not CandidateMatchesOrientation(Candidate, FLuminanceCache, True, WantPortrait)) then
        Continue;
      if not IsCandidateEligible(Candidate, FConfig, FLuminanceCache, Stats, @LogMsg) then Continue;

      FCurrentIndex := TryIdx;
      PrevImg := FCurrentSourceImage;
      PrevMons := TStringList.Create;
      try
        PrevMons.Assign(FMonitorImages);
        FCurrentSourceImage := Candidate;
        if AddToHistory and (FHistory <> nil) then
          FHistory.RecordPath(Candidate);
        PickDistinctMonitorImages(Candidate, FConfig, FPlaylist, FLuminanceCache, FMonitorImages, @LogMsg);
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
      if ShouldUseLiveEngine and (not FLiveEngineSuspendedForVram) then
      begin
        if not IsLiveEngineReady then
          SyncLiveEngineLifecycle(True)
        {$IFDEF WINDOWS}
        else if ElapsedSec >= 60 then
        begin
          // After long Windows standby/hibernate, recreate the WorkerW OpenGL surface
          // cleanly so a stale DWM layered redirection bitmap cannot freeze updates.
          StopLiveWallpaperEngine;
          FLiveEngineActiveLogged := False;
          FLiveEngineFallbackLogged := False;
          StartLiveWallpaperEngine;
          if (FCurrentSourceImage <> '') and FileExists(FCurrentSourceImage) then
            FLiveResumeRedrawPending := True;
        end
        {$ENDIF};
      end;
    end;

    PollLiveEngineStatus;
    PollScanThread;
    PollWallHavenFetch;
    PollTagFetch;
    PollUpdateCheck;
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
  if Assigned(BtnRemoveSource) then
    BtnRemoveSource.Enabled := (Idx >= 0) and (Idx < FConfig.Sources.Count) and
      (FConfig.GetSource(Idx).Kind <> skFavorites);
  if (Idx < 0) or (Idx >= FConfig.Sources.Count) then
  begin
    ResetOnlineFeedEditorMode;
    Exit;
  end;
  Src := FConfig.GetSource(Idx);
  if not IsOnlineSourceKind(Src.Kind) then
  begin
    ResetOnlineFeedEditorMode;
    Exit;
  end;

  FEditingSourceIdx := Idx;
  if Assigned(LblFeedEditMode) then
  begin
    LblFeedEditMode.Caption := 'Editing selected feed #' + IntToStr(Idx + 1);
    LblFeedEditMode.Font.Color := clHighlight;
    LblFeedEditMode.Font.Style := [fsBold];
  end;
  if Assigned(BtnAddWallHaven) then
    BtnAddWallHaven.Caption := 'Update Feed';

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
  TargetStr, SortStr, CatStr, PurStr, LogDetail: string;
  Cnt: Integer;
  EditSrc: TWallpaperSource;
begin
  Result := False;
  Kind := GetSelectedOnlineProvider;
  LoadUIToConfig;
  TargetStr := '';
  SortStr := '';
  CatStr := '';
  PurStr := '';
  LogDetail := '';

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
        LogDetail := Format('WallHaven.cc: "%s" (%s · Cat:%s · Pur:%s)',
          [TargetStr, SortStr, CatStr, PurStr]);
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
        CatStr := IntToStr(Cnt);
        PurStr := '';
        LogDetail := Format('Bing POTD: %s (%s · %d days)', [TargetStr, SortStr, Cnt]);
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
        PurStr := IntToStr(Cnt);
        LogDetail := Format('Bimg.cc: %s (%s · %s · %d imgs)',
          [TargetStr, SortStr, CatStr, Cnt]);
        Result := True;
      end;
    skNasaApod:
      begin
        TargetStr := 'archive';
        if Assigned(ComboNasaMode) and (ComboNasaMode.ItemIndex = 1) then
          SortStr := 'random'
        else
          SortStr := 'latest';
        Cnt := SafeSpinValue(SpinNasaCount, 20, 1, 50);
        CatStr := IntToStr(Cnt);
        PurStr := '';
        LogDetail := Format('NASA APOD: %s (%d imgs)', [SortStr, Cnt]);
        Result := True;
      end;
    skNatGeo:
      begin
        TargetStr := 'potd';
        SortStr := 'latest';
        Cnt := SafeSpinValue(SpinNatGeoCount, 12, 1, 30);
        CatStr := IntToStr(Cnt);
        PurStr := '';
        LogDetail := Format('National Geographic POTD (%d imgs)', [Cnt]);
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
        PurStr := IntToStr(Cnt);
        LogDetail := Format('10wallpaper.com: %s (%s · %s · %d imgs)',
          [TargetStr, SortStr, CatStr, Cnt]);
        Result := True;
      end;
  end;

  if Result then
  begin
    if (FEditingSourceIdx >= 0) and (FEditingSourceIdx < FConfig.Sources.Count) and
       IsOnlineSourceKind(FConfig.GetSource(FEditingSourceIdx).Kind) then
    begin
      EditSrc := FConfig.GetSource(FEditingSourceIdx);
      EditSrc.Kind := Kind;
      EditSrc.Target := TargetStr;
      EditSrc.Sorting := SortStr;
      EditSrc.Categories := CatStr;
      EditSrc.Purity := PurStr;
      if AEnabled then EditSrc.Enabled := True;
      LogMsg('Updated online feed: ' + LogDetail);
    end
    else
    begin
      FConfig.AddOnlineSource(Kind, TargetStr, SortStr, CatStr, PurStr, AEnabled);
      LogMsg('Added online feed: ' + LogDetail);
    end;
    FConfig.Save;
    SyncChecklistFromConfig;
    ResetOnlineFeedEditorMode;
  end;
end;

procedure TMainForm.BtnNewOnlineFeedClick(Sender: TObject);
begin
  if Assigned(CheckListSources) then
    CheckListSources.ItemIndex := -1;
  if Assigned(BtnRemoveSource) then
    BtnRemoveSource.Enabled := False;
  ResetOnlineFeedEditorMode;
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
    if FConfig.GetSource(Idx).Kind = skFavorites then
    begin
      LogMsg('Built-in Favorites source cannot be removed (uncheck its box to disable it).');
      Exit;
    end;
    FConfig.Sources.Delete(Idx);
    FConfig.Save;
    ResetOnlineFeedEditorMode;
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

  if FHistory <> nil then
    FHistory.RemoveMatching(TargetPath, FConfig);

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

procedure TMainForm.BtnScreensaverClick(Sender: TObject);
begin
  {$IFDEF LINUX}
  ShowLinuxScreensaverConfigDialog(Self);
  FConfig.Load;
  LogMsg(Format('Linux Screensaver settings updated (interval: %ds, idle timeout: %d min).',
    [FConfig.ScreensaverIntervalSeconds, FConfig.ScreensaverIdleMinutes]));
  {$ENDIF}
  {$IFDEF WINDOWS}
  ShowWindowsScreensaverSetupDialog(Self);
  FConfig.Load;
  LogMsg(Format('Windows Screensaver settings updated (interval: %ds).',
    [FConfig.ScreensaverIntervalSeconds]));
  {$ENDIF}
end;

procedure TMainForm.StopUpdateCheck;
begin
  if FUpdateThread <> nil then
  begin
    FUpdateThread.Terminate;
    FUpdateThread.WaitFor;
    FreeAndNil(FUpdateThread);
  end;
  if Assigned(BtnCheckUpdates) and (not (csDestroying in ComponentState)) then
    BtnCheckUpdates.Enabled := True;
end;

procedure TMainForm.StartUpdateCheck(ManualCheck: Boolean);
begin
  if FAllowClose or Application.Terminated then Exit;
  if FUpdateThread <> nil then
  begin
    if ManualCheck then
      LogMsg('Update check is already in progress...');
    Exit;
  end;

  if ManualCheck then
  begin
    LogMsg('Checking GitHub Releases for a newer WallCycle version...');
    if Assigned(BtnCheckUpdates) then
      BtnCheckUpdates.Enabled := False;
  end;

  FUpdateThread := TUpdateCheckThread.Create(ManualCheck);
  ScheduleNextTick;
end;

procedure TMainForm.ShowUpdateDialogAndHandle(const CheckRes: TUpdateCheckResult);
var
  Outcome: TUpdateDialogOutcome;
begin
  FPendingUpdateValid := False;
  Outcome := ShowUpdateAvailableDialog(Self, CheckRes);
  case Outcome of
    udoSkipVersion:
      begin
        FConfig.SkippedUpdateVersion := CheckRes.Release.Version;
        FConfig.Save;
        LogMsg('Skipped update notifications for version ' + CheckRes.Release.TagName + '.');
      end;
    udoInstallStarted:
      begin
        LogMsg('Windows installer launched for ' + CheckRes.Release.TagName + ' — exiting WallCycle to complete update...');
        FConfig.Save;
        MnuExitClick(nil);
      end;
  end;
end;

procedure TMainForm.PollUpdateCheck;
var
  Res: TUpdateCheckResult;
  IsManual: Boolean;
begin
  if FUpdateThread = nil then Exit;
  if not FUpdateThread.ConsumeResult(Res, IsManual) then Exit;

  FUpdateThread.WaitFor;
  FreeAndNil(FUpdateThread);
  if Assigned(BtnCheckUpdates) then
    BtnCheckUpdates.Enabled := True;

  if not Res.Success then
  begin
    LogMsg('Update check failed: ' + Res.ErrorMessage);
    if IsManual then
      MessageDlg('WallCycle Updates',
        'Could not check GitHub Releases:' + LineEnding + Res.ErrorMessage,
        mtWarning, [mbOK], 0);
    Exit;
  end;

  FConfig.LastUpdateCheckUtc := DateTimeToUnix(Now);
  FConfig.Save;

  if not Res.UpdateAvailable then
  begin
    LogMsg(Format('WallCycle is up to date (installed: %s, latest GitHub release: %s).',
      [GetAppVersionDisplay, Res.Release.TagName]));
    if IsManual then
      MessageDlg('WallCycle Updates',
        Format('WallCycle is up to date!%s%sInstalled version: %s%sLatest GitHub release: %s',
          [LineEnding, LineEnding, GetAppVersionDisplay, LineEnding, Res.Release.TagName]),
        mtInformation, [mbOK], 0);
    Exit;
  end;

  LogMsg(Format('New WallCycle version available: %s (installed: %s) — %s',
    [Res.Release.TagName, GetAppVersionDisplay, Res.Release.HtmlUrl]));

  if (not IsManual) and SameText(Res.LocalVersion, '0.0.0-dev') then
  begin
    LogMsg('Automatic update notification suppressed for untagged local dev build (0.0.0-dev). Use "Check for Updates..." to check manually.');
    Exit;
  end;

  if (not IsManual) and SameText(Trim(FConfig.SkippedUpdateVersion), Res.Release.Version) then
  begin
    LogMsg('Automatic notification suppressed because ' + Res.Release.TagName + ' was skipped by user.');
    Exit;
  end;

  if IsManual or (Visible and (WindowState <> wsMinimized) and (not FSmartPaused)) then
  begin
    ShowUpdateDialogAndHandle(Res);
  end
  else
  begin
    FPendingUpdateRes := Res;
    FPendingUpdateValid := True;
    if Assigned(TrayIcon1) and TrayIcon1.Visible then
    begin
      TrayIcon1.BalloonTitle := 'WallCycle Update Available';
      TrayIcon1.BalloonHint := Format('Version %s is available on GitHub (installed: %s). Open WallCycle to update.',
        [Res.Release.TagName, Res.LocalVersion]);
      TrayIcon1.BalloonTimeout := 8000;
      TrayIcon1.ShowBalloonHint;
    end;
  end;
end;

procedure TMainForm.BtnCheckUpdatesClick(Sender: TObject);
begin
  StartUpdateCheck(True);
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
    BtnPauseResume.Caption := 'Resume';
    MnuPause.Caption := 'Resume Slideshow';
    LogMsg('Slideshow paused.');
  end
  else
  begin
    BtnPauseResume.Caption := 'Pause';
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
  W: TOverlayPreviewWidgets;
  WantEnabled: Boolean;
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or Application.Terminated then Exit;

  try
    W.PanelOverlayPreview := PanelOverlayPreview;
    W.PanelPreviewCard := PanelPreviewCard;
    W.LblPreviewTime := LblPreviewTime;
    W.LblPreviewDate := LblPreviewDate;
    W.PanelPreviewTags := PanelPreviewTags;
    W.LblPreviewTagsHdr := LblPreviewTagsHdr;
    W.LblPreviewTagsBody := LblPreviewTagsBody;
    W.LblOverlayOverlapWarn := LblOverlayOverlapWarn;
    W.ChkOverlayEnabled := ChkOverlayEnabled;
    W.ChkOverlayTransparentBg := ChkOverlayTransparentBg;
    W.TrackOpacity := TrackOpacity;
    W.LblOpacity := LblOpacity;
    W.EditTimeFmt := EditTimeFmt;
    W.EditDateFmt := EditDateFmt;
    W.ChkShowSeconds := ChkShowSeconds;
    W.ComboTimeFont := ComboTimeFont;
    W.ComboDateFont := ComboDateFont;
    W.SpinTimeFontSize := SpinTimeFontSize;
    W.SpinDateFontSize := SpinDateFontSize;
    W.ComboClockCorner := ComboClockCorner;
    W.SpinMarginX := SpinMarginX;
    W.SpinMarginY := SpinMarginY;
    W.ChkTagOverlayEnabled := ChkTagOverlayEnabled;
    W.ComboTagCorner := ComboTagCorner;
    W.SpinTagWidth := SpinTagWidth;
    W.SpinTagFontSize := SpinTagFontSize;
    W.SpinTagMarginX := SpinTagMarginX;
    W.SpinTagMarginY := SpinTagMarginY;

    UpdateOverlayPreviewWidgets(W, WantEnabled);

    FLoadingUI := True;
    try
      UpdateOverlayControlsEnabled;
      if Assigned(TrackOpacity) and (TrackOpacity.Enabled <> WantEnabled) then
        TrackOpacity.Enabled := WantEnabled;
      if Assigned(LblOpacity) and (LblOpacity.Enabled <> WantEnabled) then
        LblOpacity.Enabled := WantEnabled;
    finally
      FLoadingUI := False;
    end;
  except
  end;
end;

procedure TMainForm.ChkOverlayTransparentBgChange(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or FLoadingUI then Exit;
  UpdateOverlayControlsEnabled;
  MarkSettingsDirty;
  ScheduleOverlayPreviewRefresh;
end;

procedure TMainForm.OverlayControlChange(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or
     FAllowClose or FLoadingUI then Exit;
  UpdateOverlayControlsEnabled;
  if (Sender = EditTimeFmt) or (Sender = EditDateFmt) then
    SyncOverlayFormatPresets;
  MarkSettingsDirty;
  ScheduleOverlayPreviewRefresh;
end;

procedure TMainForm.ComboFontDrawItem(Control: TWinControl; Index: Integer;
  ARect: TRect; State: TOwnerDrawState);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or FAllowClose then Exit;
  DrawFontComboBoxItem(Control, Index, ARect, State);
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
    MarkSettingsDirty;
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
    MarkSettingsDirty;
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
      BtnFetchWallHaven.Caption := 'Fetch Online Feeds';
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
    BtnFetchWallHaven.Caption := 'Fetch Online Feeds';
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
        if FHistory <> nil then
          FHistory.RecordPath(Files[0]);
        PickDistinctMonitorImages(Files[0], FConfig, FPlaylist, FLuminanceCache, FMonitorImages, @LogMsg);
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
  if Sender <> nil then
    MarkSettingsDirty;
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
  TransitionControlChange(CheckListTransitions);
end;

procedure TMainForm.BtnClearTransitionsClick(Sender: TObject);
var
  I: Integer;
begin
  for I := 0 to CheckListTransitions.Items.Count - 1 do
    CheckListTransitions.Checked[I] := False;
  TransitionControlChange(CheckListTransitions);
end;

procedure TMainForm.UpdateMutterNotice;
begin
  UpdateMutterNoticeControls(FConfig, GrpTransitions, CheckListTransitions, LblMutterNotice);
end;

procedure TMainForm.LblMutterNoticeClick(Sender: TObject);
begin
  OpenURL('https://github.com/nightranger73/WallCycle');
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
    ShowAppImageGnomeExtDialog(Self, DestDir, EnableCmd);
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
  ClearSettingsDirty;
  FRemainingSeconds := Min(FRemainingSeconds, Max(1, FConfig.IntervalMinutes) * 60);
  LblDetectedDE.Caption := 'Detected environment: ' + DetectDesktopEnvironment(FConfig.LinuxBackend);
  UpdateMutterNotice;

  FLastSmartCheckTime := 0;
  CheckSmartPause;
  SyncLiveEngineLifecycle((OldBackend <> FConfig.LinuxBackend) or (OldUseGL <> FConfig.UseOpenGLEngine) or ShouldUseLiveEngine);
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
      PickDistinctMonitorImages(FCurrentSourceImage, FConfig, FPlaylist, FLuminanceCache, FMonitorImages, @LogMsg);
    ApplyCurrentImageWithOverlay;
    ScheduleNextTick;
  end;
  if AutoMsg <> '' then LogMsg(AutoMsg);
  LogMsg('Preferences saved to ' + FConfig.GetConfigFilePath);
end;

procedure TMainForm.UpdateWallHavenInfoActions;
var
  SrcName, WebUrl, WebLbl: string;
  IsWeb, HasTarget: Boolean;
begin
  HasTarget := (Trim(FCurrentSourceImage) <> '') and FileExists(FCurrentSourceImage);
  SrcName := '';
  WebUrl := '';
  WebLbl := 'Source Info / Folder';
  IsWeb := False;
  if HasTarget then
  begin
    DetectGallerySourceInfo(FCurrentSourceImage, FConfig, SrcName, WebUrl, WebLbl, IsWeb);
    HasTarget := (WebUrl <> '');
  end;

  MnuOpenWallHavenPage.Enabled := HasTarget;
  BtnOpenWallHavenPage.Enabled := HasTarget;
  if HasTarget then
  begin
    BtnOpenWallHavenPage.Caption := WebLbl;
    MnuOpenWallHavenPage.Caption := WebLbl;
    BtnOpenWallHavenPage.Hint := WebUrl;
    BtnOpenWallHavenPage.ShowHint := True;
  end
  else
  begin
    BtnOpenWallHavenPage.Caption := 'Source Info / Folder';
    MnuOpenWallHavenPage.Caption := 'Open Source Info / Folder';
    BtnOpenWallHavenPage.Hint := 'Open online source page or local folder for active wallpaper';
    BtnOpenWallHavenPage.ShowHint := False;
  end;
end;

procedure TMainForm.OpenCurrentWallHavenPage;
var
  SrcName, WebUrl, WebLbl: string;
  IsWeb: Boolean;
begin
  if (Trim(FCurrentSourceImage) = '') or (not FileExists(FCurrentSourceImage)) then
  begin
    LogMsg('No active wallpaper at the moment.');
    Exit;
  end;

  DetectGallerySourceInfo(FCurrentSourceImage, FConfig, SrcName, WebUrl, WebLbl, IsWeb);
  if WebUrl = '' then
  begin
    LogMsg('Unable to determine source page or folder for: ' + ExtractFileName(FCurrentSourceImage));
    Exit;
  end;

  if OpenURL(WebUrl) then
    LogMsg('Opened source info: ' + WebUrl)
  else
    LogMsg('Failed to open: ' + WebUrl);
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
  UpdateOverlayControlsEnabled;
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
  if FPendingUpdateValid then
    ShowUpdateDialogAndHandle(FPendingUpdateRes);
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
begin
  if (Length(Args) = 0) and FromOtherInstance then
  begin
    MnuShowPrefsClick(nil);
    LogMsg('Second instance detected (TUniqueInstance): window brought to front.');
    Exit;
  end;

  for I := Low(Args) to High(Args) do
  begin
    case ParseWallCycleCliArg(Args[I]) of
      cliNext:
        begin
          LogMsg('CLI command: ' + Args[I]);
          AdvanceWallpaper(1, True);
        end;
      cliPrev:
        begin
          LogMsg('CLI command: ' + Args[I]);
          NavigatePrevious;
        end;
      cliPause:
        SetPausedState(True);
      cliResume:
        SetPausedState(False);
      cliTogglePause:
        SetPausedState(not FPaused);
      cliFavorite:
        SaveCurrentFavorite;
      cliBlacklist:
        BlacklistCurrentWallpaper;
      cliApply:
        begin
          LogMsg('CLI command: ' + Args[I]);
          ApplyCurrentImageWithOverlay;
          ScheduleNextTick;
        end;
      cliFetch:
        BtnFetchWallHavenClick(nil);
      cliInfo:
        begin
          LogMsg('CLI command: ' + Args[I]);
          OpenCurrentWallHavenPage;
        end;
      cliToggleTags:
        SetTagOverlayEnabled(not FConfig.TagOverlayEnabled);
      cliTagsOn:
        SetTagOverlayEnabled(True);
      cliTagsOff:
        SetTagOverlayEnabled(False);
      cliPicker:
        begin
          LogMsg('CLI command: ' + Args[I]);
          OpenWallpaperPicker(True);
        end;
      cliShow:
        MnuShowPrefsClick(nil);
      cliMinimized:
        begin
          Application.ShowMainForm := False;
          Visible := False;
          Hide;
        end;
      cliQuit:
        MnuExitClick(nil);
      cliUnknown:
        LogMsg('Ignored CLI argument: ' + Args[I]);
    end;
  end;
end;

procedure TMainForm.UniqueInstance1OtherInstance(Sender: TObject;
  ParamCount: Integer; const Parameters: array of string);
begin
  HandleCommandArgs(Parameters, True);
end;

procedure TMainForm.MnuWallpaperPickerClick(Sender: TObject);
begin
  OpenWallpaperPicker(True);
end;

procedure TMainForm.OpenWallpaperPicker(AllowToggle: Boolean);
begin
  if FAllowClose or Application.Terminated or (FWallpaperPicker = nil) then Exit;

  if AllowToggle and FWallpaperPicker.Active then
  begin
    FWallpaperPicker.ClosePicker;
    Exit;
  end;

  if (FPlaylist.Count = 0) and (FScanThread <> nil) then
  begin
    FPickerOpenPending := True;
    LogMsg('Wallpaper Picker queued — waiting for initial playlist scan...');
    Exit;
  end;

  if (FEffectPreview <> nil) and FEffectPreview.Active then
    FEffectPreview.Stop(False);

  FWallpaperPicker.OpenPicker(FPlaylist, FCurrentSourceImage);
end;

procedure TMainForm.OnWallpaperPickerSelect(const SelectedPath: string);
begin
  if FAllowClose or Application.Terminated or (SelectedPath = '') then Exit;
  LogMsg('Wallpaper Picker selected: ' + ExtractFileName(SelectedPath));
  ApplySpecificWallpaper(SelectedPath);
end;

{ --- Foreground Effect Preview UI Trigger --- }

function TMainForm.ResolveSelectedPreviewTransition: TWallpaperTransition;
var
  Idx, I: Integer;
begin
  Result := wtFade;
  if not Assigned(CheckListTransitions) then Exit;
  Idx := CheckListTransitions.ItemIndex;
  if (Idx >= 0) and (Idx < CheckListTransitions.Items.Count) then
    Exit(TWallpaperTransition(Ord(wtFade) + Idx));

  for I := 0 to CheckListTransitions.Items.Count - 1 do
    if CheckListTransitions.Checked[I] then
      Exit(TWallpaperTransition(Ord(wtFade) + I));
end;

procedure TMainForm.BtnPreviewEffectClick(Sender: TObject);
var
  SelTrans: TWallpaperTransition;
  DurMs: Integer;
begin
  if FAllowClose or Application.Terminated or (FConfig = nil) or (FEffectPreview = nil) then Exit;
  if FLiveEngineSuspendedForVram then
    ResumeLiveEngineFromVramFlush(False);
  CancelSoftwareTransition;
  SelTrans := ResolveSelectedPreviewTransition;
  DurMs := SafeSpinValue(SpinTransitionMs, FConfig.TransitionDurationMs, 250, 15000);
  FEffectPreview.StartPreview(FConfig, SelTrans, DurMs, ShouldUseLiveEngine,
    FCurrentSourceImage, FPlaylist, FMonitorImages, FCurrentIndex);
end;

{ --- Visual Gallery & History UI --- }

procedure TMainForm.StopGalleryThumbThread;
var
  Th: TGalleryThumbThread;
begin
  Th := FGalleryThumbThread;
  FGalleryThumbThread := nil;
  if Th <> nil then
  begin
    Th.Terminate;
    Th.WaitFor;
    Th.Free;
  end;
end;

procedure TMainForm.EnsureGalleryThumbThread;
begin
  if (FGalleryThumbThread = nil) and (not FAllowClose) and (not Application.Terminated) then
    FGalleryThumbThread := TGalleryThumbThread.Create;
end;

procedure TMainForm.GalleryThumbTimerTick(Sender: TObject);
var
  Batch: TGalleryThumbResultArray;
  Count, I: Integer;
  Bmp: TBitmap;
  SelPath: string;
  SelUpdated: Boolean;
begin
  if (FGalleryThumbThread = nil) or (FGalleryCache = nil) or FAllowClose or Application.Terminated then
  begin
    if Assigned(FGalleryThumbTimer) then
      FGalleryThumbTimer.Enabled := False;
    Exit;
  end;

  Count := FGalleryThumbThread.DrainResults(6, Batch);
  if Count > 0 then
  begin
    SelPath := GetSelectedGalleryPath;
    SelUpdated := False;
    for I := 0 to Count - 1 do
    begin
      if (SelPath <> '') and SameFileName(Batch[I].FilePath, SelPath) then
        SelUpdated := True;
      Bmp := FGalleryCache.DecodeResultToBitmap(Batch[I]);
      FGalleryCache.PutBitmap(Batch[I].FilePath, Bmp);
    end;

    if Assigned(GridGallery) then
      GridGallery.Invalidate;
    if SelUpdated then
      UpdateGallerySelectedDetails;
  end;

  if not FGalleryThumbThread.HasPendingWork then
    FGalleryThumbTimer.Enabled := False;
end;

procedure TMainForm.UpdateGalleryGridLayout;
var
  Cols, Rows, ItemCnt: Integer;
begin
  if (not Assigned(GridGallery)) or (FGalleryItems = nil) then Exit;
  Cols := Max(1, (GridGallery.ClientWidth - 4) div 184);
  ItemCnt := FGalleryItems.Count;
  Rows := Max(1, (ItemCnt + Cols - 1) div Cols);
  GridGallery.ColCount := Cols;
  GridGallery.RowCount := Rows;
  if (FGallerySelectedIdx >= 0) and (FGallerySelectedIdx < ItemCnt) then
  begin
    GridGallery.Col := FGallerySelectedIdx mod Cols;
    GridGallery.Row := FGallerySelectedIdx div Cols;
  end
  else if ItemCnt > 0 then
  begin
    FGallerySelectedIdx := 0;
    GridGallery.Col := 0;
    GridGallery.Row := 0;
  end
  else
    FGallerySelectedIdx := -1;
  GridGallery.Invalidate;
end;

procedure TMainForm.RebuildGalleryList;
var
  FilterIdx, SourceIdx, MapPos: Integer;
  QueryStr, PrevSel: string;
  HistList: TStrings;
begin
  if (FGalleryItems = nil) or (FConfig = nil) or (not Assigned(GridGallery)) then Exit;

  PrevSel := GetSelectedGalleryPath;
  if FGalleryThumbThread <> nil then
    FGalleryThumbThread.ClearQueue;

  if Assigned(ComboGalleryFilter) then
    FilterIdx := ComboGalleryFilter.ItemIndex
  else
    FilterIdx := 0;

  SourceIdx := -1;
  if FilterIdx >= 3 then
  begin
    MapPos := FilterIdx - 3;
    if (MapPos >= 0) and (MapPos < Length(FGalleryFilterSrcMap)) then
      SourceIdx := FGalleryFilterSrcMap[MapPos];
  end;

  if Assigned(EdtGallerySearch) then
    QueryStr := EdtGallerySearch.Text
  else
    QueryStr := '';

  if FHistory <> nil then
    HistList := FHistory.Items
  else
    HistList := nil;

  BuildGalleryFilteredList(FConfig, FPlaylist, HistList, FilterIdx, SourceIdx, QueryStr, FGalleryItems);

  if PrevSel <> '' then
    FGallerySelectedIdx := FGalleryItems.IndexOf(PrevSel)
  else
    FGallerySelectedIdx := -1;
  if (FGallerySelectedIdx < 0) and (FCurrentSourceImage <> '') then
    FGallerySelectedIdx := FGalleryItems.IndexOf(FCurrentSourceImage);
  if (FGallerySelectedIdx < 0) and (FGalleryItems.Count > 0) then
    FGallerySelectedIdx := 0;

  if Assigned(LblGalleryCount) then
    LblGalleryCount.Caption := Format('%d wallpaper(s)', [FGalleryItems.Count]);

  UpdateGalleryGridLayout;
  UpdateGallerySelectedDetails;
end;

function TMainForm.GetSelectedGalleryPath: string;
begin
  Result := '';
  if (FGalleryItems <> nil) and (FGallerySelectedIdx >= 0) and
     (FGallerySelectedIdx < FGalleryItems.Count) then
    Result := FGalleryItems[FGallerySelectedIdx];
end;

procedure TMainForm.UpdateGallerySelectedDetails;
var
  SelPath, SrcName, WebUrl, WebLbl, ResStr, LumStr, InfoStr, WhId, Token: string;
  IsWeb: Boolean;
  ImgW, ImgH: Integer;
  Stats: TLuminanceStats;
  TagCache: TWallHavenTagCache;
  MetaCache: TWallpaperMetadataCache;
  MetaEntry: TWallpaperMetaEntry;
  Tags: TStringList;
begin
  if not Assigned(LblGalleryFile) then Exit;
  SelPath := GetSelectedGalleryPath;
  if (SelPath = '') or (not FileExists(SelPath)) then
  begin
    LblGalleryFile.Caption := 'No wallpaper selected';
    LblGalleryFile.Hint := '';
    LblGalleryMeta.Caption := 'Resolution: --  |  Luminance: --  |  Source: --';
    LblGalleryTags.Caption := 'Info / Tags: --';
    BtnGalleryApply.Enabled := False;
    BtnGalleryFavorite.Enabled := False;
    BtnGalleryBlacklist.Enabled := False;
    BtnGalleryOpenWeb.Enabled := False;
    BtnGalleryOpenWeb.Caption := 'Open Web Page / Folder';
    Exit;
  end;

  DetectGallerySourceInfo(SelPath, FConfig, SrcName, WebUrl, WebLbl, IsWeb);

  ImgW := 0;
  ImgH := 0;
  Stats.Valid := False;
  if (FLuminanceCache <> nil) and FLuminanceCache.TryGet(SelPath, Stats) and Stats.Valid then
  begin
    ImgW := Stats.Width;
    ImgH := Stats.Height;
  end
  else
  begin
    GetCandidateDimensions(SelPath, FLuminanceCache, ImgW, ImgH);
    Stats := AnalyzeImageLuminance(SelPath);
    if Stats.Valid then
    begin
      if (ImgW <= 0) or (ImgH <= 0) then
      begin
        ImgW := Stats.Width;
        ImgH := Stats.Height;
      end;
      if FLuminanceCache <> nil then
        FLuminanceCache.Put(SelPath, Stats);
    end;
  end;

  if (ImgW > 0) and (ImgH > 0) then
    ResStr := Format('%dx%d', [ImgW, ImgH])
  else
    ResStr := 'Unknown';

  if Stats.Valid then
    LumStr := Format('Avg %.1f%% / Icon %.1f%% (BT.709)',
      [Stats.AverageLuminance * 100.0, Stats.IconZoneLuminance * 100.0])
  else
    LumStr := 'N/A';

  InfoStr := ExtractFilePath(SelPath);
  TagCache := GetWallHavenTagCache;
  MetaCache := GetWallpaperMetaCache;
  if (TagCache <> nil) and ExtractWallHavenIdFromPath(SelPath, WhId) then
  begin
    Tags := TStringList.Create;
    try
      if TagCache.TryGetTags(WhId, Tags) and (Tags.Count > 0) then
      begin
        Tags.Delimiter := ' ';
        InfoStr := '#' + StringReplace(Tags.CommaText, ',', '  #', [rfReplaceAll]);
      end
      else
        InfoStr := 'WallHaven ID: ' + WhId + ' (tags cached on display)';
    finally
      Tags.Free;
    end;
  end
  else if (MetaCache <> nil) and ExtractOnlineTokenFromPath(SelPath, Token) and
          MetaCache.TryGetMeta(Token, MetaEntry) then
  begin
    if (MetaEntry.Title <> '') and (MetaEntry.DateStr <> '') then
      InfoStr := Format('%s (%s)', [MetaEntry.Title, MetaEntry.DateStr])
    else if MetaEntry.Title <> '' then
      InfoStr := MetaEntry.Title
    else if MetaEntry.Description <> '' then
      InfoStr := MetaEntry.Description;
  end;

  LblGalleryFile.Caption := ExtractFileName(SelPath);
  LblGalleryFile.Hint := SelPath;
  LblGalleryMeta.Caption := Format('Resolution: %s   |   Luminance: %s   |   Source: %s',
    [ResStr, LumStr, SrcName]);
  LblGalleryTags.Caption := 'Info / Tags: ' + InfoStr;

  BtnGalleryApply.Enabled := True;
  BtnGalleryFavorite.Enabled := True;
  BtnGalleryBlacklist.Enabled := True;
  BtnGalleryOpenWeb.Enabled := True;
  BtnGalleryOpenWeb.Caption := WebLbl;
end;

procedure TMainForm.ApplySpecificWallpaper(const TargetPath: string);
var
  PrevImg: string;
  PrevMons: TStringList;
  PlIdx: Integer;
begin
  if (Trim(TargetPath) = '') or (not FileExists(TargetPath)) then Exit;
  TransitionControlChange(nil);

  PrevImg := FCurrentSourceImage;
  PrevMons := TStringList.Create;
  try
    PrevMons.Assign(FMonitorImages);
    FCurrentSourceImage := TargetPath;
    PlIdx := FPlaylist.IndexOf(TargetPath);
    if PlIdx >= 0 then
      FCurrentIndex := PlIdx;
    if FHistory <> nil then
      FHistory.RecordPath(TargetPath);
    PickDistinctMonitorImages(TargetPath, FConfig, FPlaylist, FLuminanceCache, FMonitorImages, @LogMsg);
    FRemainingSeconds := Max(1, FConfig.IntervalMinutes) * 60;
    FLastTickTime := Now;
    ApplyWallpaperWithTransition(PrevImg, PrevMons);
  finally
    PrevMons.Free;
  end;
  ScheduleNextTick;
  LogMsg('Applied wallpaper from Gallery: ' + ExtractFileName(TargetPath));
  if Assigned(GridGallery) then
    GridGallery.Invalidate;
end;

procedure TMainForm.PageControl1Change(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or FAllowClose then Exit;
  if Assigned(PageControl1) and (PageControl1.ActivePage = TabGallery) then
  begin
    SyncGalleryFilterCombo;
    RebuildGalleryList;
  end
  else if Assigned(PageControl1) and (PageControl1.ActivePage = TabOverlay) then
    ScheduleOverlayPreviewRefresh;
end;

procedure TMainForm.GalleryFilterChange(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or FAllowClose or FLoadingUI then Exit;
  RebuildGalleryList;
end;

procedure TMainForm.BtnGalleryRefreshClick(Sender: TObject);
begin
  if FGalleryCache <> nil then
    FGalleryCache.ClearBitmaps;
  SyncGalleryFilterCombo;
  RebuildGalleryList;
end;

procedure TMainForm.GridGalleryResize(Sender: TObject);
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or FAllowClose then Exit;
  UpdateGalleryGridLayout;
end;

procedure TMainForm.GridGallerySelectCell(Sender: TObject; aCol, aRow: Integer;
  var CanSelect: Boolean);
var
  Idx: Integer;
begin
  Idx := aRow * GridGallery.ColCount + aCol;
  if (FGalleryItems = nil) or (Idx < 0) or (Idx >= FGalleryItems.Count) then
  begin
    CanSelect := False;
    Exit;
  end;
  CanSelect := True;
  if FGallerySelectedIdx = Idx then Exit;
  FGallerySelectedIdx := Idx;
  GridGallery.Invalidate;
  UpdateGallerySelectedDetails;
end;

procedure TMainForm.GridGalleryDblClick(Sender: TObject);
var
  SelPath: string;
begin
  SelPath := GetSelectedGalleryPath;
  if SelPath <> '' then
    ApplySpecificWallpaper(SelPath);
end;

procedure TMainForm.GridGalleryDrawCell(Sender: TObject; aCol, aRow: Integer;
  aRect: TRect; aState: TGridDrawState);
var
  Idx, ThumbX, ThumbY: Integer;
  ItemPath, FileLabel, SubLabel, SrcName, WebUrl, WebLbl, DimStr: string;
  IsSel, IsActive, IsWeb: Boolean;
  CardR, ThumbR, BadgeR: TRect;
  Bmp: TBitmap;
  CachedStats: TLuminanceStats;
begin
  with GridGallery.Canvas do
  begin
    Brush.Style := bsSolid;
    Brush.Color := clWindow;
    FillRect(aRect);

    if FGalleryItems = nil then Exit;
    Idx := aRow * GridGallery.ColCount + aCol;
    if (Idx < 0) or (Idx >= FGalleryItems.Count) then Exit;

    ItemPath := FGalleryItems[Idx];
    IsSel := (Idx = FGallerySelectedIdx);
    IsActive := (FCurrentSourceImage <> '') and SameFileName(ItemPath, FCurrentSourceImage);

    CardR := aRect;
    InflateRect(CardR, -4, -4);

    if IsSel then
    begin
      Brush.Color := clHighlight;
      Pen.Color := clHighlight;
      Pen.Width := 2;
    end
    else
    begin
      Brush.Color := clBtnFace;
      Pen.Color := clBtnShadow;
      Pen.Width := 1;
    end;
    Rectangle(CardR);
    Pen.Width := 1;

    ThumbX := CardR.Left + Max(2, ((CardR.Right - CardR.Left) - GALLERY_THUMB_W) div 2);
    ThumbY := CardR.Top + 5;
    ThumbR := Rect(ThumbX, ThumbY, ThumbX + GALLERY_THUMB_W, ThumbY + GALLERY_THUMB_H);

    if (FGalleryCache <> nil) and FGalleryCache.HasEntry(ItemPath, Bmp) then
    begin
      if (Bmp <> nil) and (not Bmp.Empty) then
        Draw(ThumbR.Left, ThumbR.Top, Bmp)
      else
      begin
        Brush.Color := RGBToColor(28, 32, 40);
        Pen.Color := RGBToColor(65, 72, 84);
        Rectangle(ThumbR);
        Font.Color := RGBToColor(165, 175, 190);
        Font.Size := 8;
        Font.Style := [];
        Brush.Style := bsClear;
        TextOut(ThumbR.Left + 26, ThumbR.Top + 40, 'No preview');
      end;
    end
    else
    begin
      Brush.Color := RGBToColor(24, 28, 36);
      Pen.Color := RGBToColor(60, 68, 82);
      Rectangle(ThumbR);
      Font.Color := RGBToColor(150, 165, 185);
      Font.Size := 8;
      Font.Style := [];
      Brush.Style := bsClear;
      TextOut(ThumbR.Left + 52, ThumbR.Top + 40, 'Loading...');

      EnsureGalleryThumbThread;
      if FGalleryThumbThread <> nil then
      begin
        FGalleryThumbThread.Enqueue(ItemPath);
        if Assigned(FGalleryThumbTimer) and (not FGalleryThumbTimer.Enabled) then
          FGalleryThumbTimer.Enabled := True;
      end;
    end;

    if IsActive then
    begin
      BadgeR := Rect(ThumbR.Right - 50, ThumbR.Top + 4, ThumbR.Right - 4, ThumbR.Top + 20);
      Brush.Style := bsSolid;
      Brush.Color := RGBToColor(22, 163, 74);
      Pen.Color := RGBToColor(22, 163, 74);
      Rectangle(BadgeR);
      Font.Color := clWhite;
      Font.Size := 7;
      Font.Style := [fsBold];
      Brush.Style := bsClear;
      TextOut(BadgeR.Left + 5, BadgeR.Top + 2, 'ACTIVE');
    end;

    FileLabel := ExtractFileName(ItemPath);
    if Length(FileLabel) > 22 then
      FileLabel := Copy(FileLabel, 1, 19) + '...';

    DetectGallerySourceInfo(ItemPath, FConfig, SrcName, WebUrl, WebLbl, IsWeb);
    SrcName := ShortGallerySourceLabel(SrcName);

    if FGalleryCache <> nil then
      DimStr := FGalleryCache.GetDimStr(ItemPath)
    else
      DimStr := '';
    if (DimStr = '') and (FLuminanceCache <> nil) and
       FLuminanceCache.TryGet(ItemPath, CachedStats) and
       (CachedStats.Width > 0) and (CachedStats.Height > 0) then
      DimStr := Format('%dx%d', [CachedStats.Width, CachedStats.Height]);

    if DimStr <> '' then
      SubLabel := SrcName + ' · ' + DimStr
    else
      SubLabel := SrcName;

    Brush.Style := bsClear;
    if IsSel then
      Font.Color := clHighlightText
    else
      Font.Color := clWindowText;
    Font.Size := 8;
    if IsSel then
      Font.Style := [fsBold]
    else
      Font.Style := [];
    TextRect(Rect(CardR.Left + 5, ThumbR.Bottom + 4, CardR.Right - 5, ThumbR.Bottom + 20),
      CardR.Left + 6, ThumbR.Bottom + 4, FileLabel);

    Font.Style := [];
    if not IsSel then
      Font.Color := clGrayText;
    TextRect(Rect(CardR.Left + 5, ThumbR.Bottom + 20, CardR.Right - 5, CardR.Bottom - 2),
      CardR.Left + 6, ThumbR.Bottom + 20, SubLabel);
  end;
end;

procedure TMainForm.BtnGalleryApplyClick(Sender: TObject);
var
  SelPath: string;
begin
  SelPath := GetSelectedGalleryPath;
  if SelPath <> '' then
    ApplySpecificWallpaper(SelPath);
end;

procedure TMainForm.BtnGalleryFavoriteClick(Sender: TObject);
var
  SelPath, DestPath, ErrMsg: string;
begin
  SelPath := GetSelectedGalleryPath;
  if (SelPath = '') or (not FileExists(SelPath)) then Exit;
  if FConfig.SaveFavorite(SelPath, DestPath, ErrMsg) then
  begin
    FConfig.Save;
    LogMsg('Saved from Gallery to Favorites: ' + DestPath);
    if Assigned(ComboGalleryFilter) and (ComboGalleryFilter.ItemIndex = 2) then
      RebuildGalleryList;
  end
  else
    LogMsg('Failed to save Favorite: ' + ErrMsg);
end;

procedure TMainForm.BtnGalleryBlacklistClick(Sender: TObject);
var
  SelPath: string;
  DeletedFromCache, WasActive: Boolean;
  I: Integer;
begin
  SelPath := GetSelectedGalleryPath;
  if Trim(SelPath) = '' then Exit;

  if not FConfig.AddToBlacklist(SelPath, DeletedFromCache) then Exit;
  FConfig.Save;
  UpdateBlacklistButton;

  WasActive := SameFileName(FCurrentSourceImage, SelPath);

  for I := FPlaylist.Count - 1 downto 0 do
    if SameFileName(FPlaylist[I], SelPath) or FConfig.IsBlacklisted(FPlaylist[I]) then
      FPlaylist.Delete(I);

  if FHistory <> nil then
    FHistory.RemoveMatching(SelPath, FConfig);

  FCurrentIndex := Min(FCurrentIndex, FPlaylist.Count - 1);
  if DeletedFromCache then
    LogMsg('Blacklisted from Gallery and deleted from cache: ' + ExtractFileName(SelPath))
  else
    LogMsg('Blacklisted from Gallery: ' + ExtractFileName(SelPath));

  if WasActive then
  begin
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

  RebuildGalleryList;
end;

procedure TMainForm.BtnGalleryOpenWebClick(Sender: TObject);
var
  SelPath, SrcName, WebUrl, WebLbl: string;
  IsWeb: Boolean;
begin
  SelPath := GetSelectedGalleryPath;
  if Trim(SelPath) = '' then Exit;
  DetectGallerySourceInfo(SelPath, FConfig, SrcName, WebUrl, WebLbl, IsWeb);
  if WebUrl = '' then Exit;
  if OpenURL(WebUrl) then
    LogMsg('Opened from Gallery: ' + WebUrl)
  else
    LogMsg('Unable to open: ' + WebUrl);
end;

end.
