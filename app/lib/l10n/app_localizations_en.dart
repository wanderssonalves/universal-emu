// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Universal_Emu';

  @override
  String get navHome => 'Home';

  @override
  String get navLibrary => 'Library';

  @override
  String get navEngines => 'Cores';

  @override
  String get navProfile => 'Profile';

  @override
  String get navSettings => 'Settings';

  @override
  String get navSearchHint => 'Search games or systems...';

  @override
  String get navAddGame => 'Add Game';

  @override
  String get navFilters => 'Filters';

  @override
  String get navQuickMenu => 'Quick Menu';

  @override
  String get navFullscreen => 'Fullscreen';

  @override
  String get footerSwitchTab => 'Switch tab';

  @override
  String get footerSwitchCategory => 'Switch category';

  @override
  String get footerBrowseSystems => 'Browse systems';

  @override
  String get footerSwitchSection => 'Switch section';

  @override
  String get footerDetails => 'Details';

  @override
  String get footerOptions => 'Options';

  @override
  String get footerRestoreDefaults => 'Restore Defaults';

  @override
  String get homeContinuePlaying => 'Continue Playing';

  @override
  String get homeRecentGames => 'Recently Played';

  @override
  String get homeFavorites => 'Favorites';

  @override
  String get homeQuickLaunch => 'Play Now';

  @override
  String get homeOpenLibrary => 'Open Library';

  @override
  String get homeEmptyTitle => 'Your collection starts here';

  @override
  String get homeEmptySubtitle => 'Add ROMs or pick a folder to start playing.';

  @override
  String get libraryAllSystems => 'All';

  @override
  String get libraryGridView => 'Grid View';

  @override
  String get libraryListView => 'List View';

  @override
  String get libraryEmptyTitle => 'No games found';

  @override
  String get libraryEmptySubtitle =>
      'Import ROM files or adjust your search filters.';

  @override
  String get libraryAddRoms => 'Add ROMs';

  @override
  String get libraryScanFolder => 'Scan Folder';

  @override
  String get libraryFavoritesOnly => 'Favorites Only';

  @override
  String get librarySortBy => 'Sort by';

  @override
  String get detailsPlay => 'Play';

  @override
  String get detailsResume => 'Resume';

  @override
  String get detailsFavorite => 'Favorite';

  @override
  String get detailsUnfavorite => 'Unfavorite';

  @override
  String get detailsChangeCover => 'Change Cover';

  @override
  String get detailsRemoveGame => 'Remove Game';

  @override
  String get detailsPlayTime => 'Play Time';

  @override
  String get detailsLastPlayed => 'Last Played';

  @override
  String get detailsCore => 'Core';

  @override
  String get detailsPerGameSettings => 'Per-Game Settings';

  @override
  String get detailsSaveStates => 'Save States';

  @override
  String get detailsCheats => 'Cheats';

  @override
  String get playerResume => 'Resume Game';

  @override
  String get playerSaveState => 'Save State';

  @override
  String get playerLoadState => 'Load State';

  @override
  String get playerFastForward => 'Fast Forward';

  @override
  String get playerRewind => 'Rewind';

  @override
  String get playerScreenshot => 'Screenshot';

  @override
  String get playerMute => 'Mute';

  @override
  String get playerUnmute => 'Unmute';

  @override
  String get playerAspectRatio => 'Aspect Ratio';

  @override
  String get playerShaderFilter => 'Visual Filter';

  @override
  String get playerControls => 'Controls';

  @override
  String get playerExitGame => 'Exit Game';

  @override
  String get playerPaused => 'Paused';

  @override
  String get playerSlot => 'Slot';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsTabGeneral => 'General';

  @override
  String get settingsTabPathsBios => 'Paths & BIOS';

  @override
  String get settingsTabControls => 'Controls';

  @override
  String get settingsTabAchievements => 'Achievements';

  @override
  String get settingsTabGraphics => 'Graphics';

  @override
  String get settingsTabSystem => 'System';

  @override
  String get settingsLanguageTitle => 'Language';

  @override
  String get settingsLanguageSubtitle =>
      'Changes the interface language instantaneously without restarting the app.';

  @override
  String get settingsLanguageSystem => 'Automatic (System)';

  @override
  String get settingsLanguagePt => 'Português (Brasil)';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get settingsQuickTitle => 'Global Quick Settings (EmuDeck style)';

  @override
  String get settingsQuickSubtitle =>
      'Automatically applied to all integrated emulators when launching and exiting games.';

  @override
  String get settingsAutoSaveLoad => 'Auto-Save / Auto-Load (Quick Resume)';

  @override
  String get settingsAutoSaveLoadSubtitle =>
      'Automatically saves when exiting a game and resumes from the same spot on launch.';

  @override
  String get settingsShowBezel => 'Show Console Bezel / Frame';

  @override
  String get settingsShowBezelSubtitle =>
      'Displays the themed console frame around the game viewport.';

  @override
  String get settingsGlobalAspect => 'Global Aspect Ratio';

  @override
  String get settingsGlobalFilter => 'Global Visual Filter (Shaders)';

  @override
  String get settingsBackupTitle => 'Quick Backup of Saves & States';

  @override
  String get settingsBackupSubtitle =>
      'Compresses all saves into a .zip archive in your Downloads folder.';

  @override
  String get settingsBackupButton => 'Backup (.zip)';

  @override
  String get settingsBackupCompressing => 'Compressing...';

  @override
  String get settingsRestoreButton => 'Restore (.zip)';

  @override
  String get settingsOpenSavesFolder => 'Open Saves Folder';

  @override
  String get settingsHideTouchWithGamepad =>
      'Hide touch controls with physical gamepad';

  @override
  String get settingsHideTouchWithGamepadSubtitle =>
      'Hides on-screen controls whenever a USB/Bluetooth gamepad is connected.';

  @override
  String get settingsVideoRendering => 'Video & Rendering';

  @override
  String get settingsAudio => 'Audio';

  @override
  String get settingsMasterVolume => 'Master Volume';

  @override
  String get settingsSystemDiagnostics => 'System, Diagnostics & Paths';

  @override
  String get settingsClearCoverCache => 'Clear Cover Cache';

  @override
  String get settingsViewLogs => 'View System Logs';

  @override
  String get settingsExportDiagnostic => 'Export diagnostic';

  @override
  String get settingsAboutTitle => 'About Universal Emu';

  @override
  String get settingsAboutSubtitle =>
      'Modular emulation hub with libretro, RetroAchievements and standalone emulators.';

  @override
  String get settingsCheckUpdates => 'Check for Updates';

  @override
  String get settingsCheckingUpdates => 'Checking...';

  @override
  String get settingsUpdateAvailable => 'New version available';

  @override
  String get settingsUpToDate => 'You are already on the latest version.';

  @override
  String get settingsOpenRelease => 'Open Release';

  @override
  String get settingsDownloadApk => 'Download APK';

  @override
  String get settingsChangelog => 'Release notes';

  @override
  String get settingsCreditsLicensesButton => 'Credits & Open-Source Licenses';

  @override
  String get settingsCreditsLicensesSubtitle =>
      'Attribution to Libretro cores, community emulators, libraries, and GPL source-code offers.';

  @override
  String get creditsTitle => 'Credits & Open-Source Licenses';

  @override
  String get creditsAboutSectionTitle => 'About Universal_Emu';

  @override
  String get creditsAboutBody =>
      'Universal_Emu is an open-source emulation frontend and hub (MIT License) built on top of the Libretro API and community-developed emulators. This application does not include, distribute, or provide ROMs, games, or BIOS files.';

  @override
  String get creditsCoresSectionTitle =>
      'Emulation Cores (Libretro & Third-Party Emulators)';

  @override
  String get creditsCoresSectionSubtitle =>
      'All cores below belong to their respective authors. The .so binaries bundled in the Android APK retain their original licenses, with corresponding source code available at the official repositories below.';

  @override
  String get creditsSnes9xNotice =>
      'Non-Commercial License Notice (Snes9x): Snes9x is licensed strictly for non-commercial use. Universal_Emu is distributed free of charge and strictly for non-commercial purposes.';

  @override
  String get creditsLibsSectionTitle => 'APIs, Libraries & Fonts';

  @override
  String get creditsFlutterLicensesSectionTitle => 'Complete Flutter Licenses';

  @override
  String get creditsFlutterLicensesSubtitle =>
      'Inspect full legal notices for every Dart/Flutter package included in this build.';

  @override
  String get creditsViewPackageLicenses => 'View package licenses';

  @override
  String get creditsCopyUrl => 'Copy link';

  @override
  String get creditsOpenRepo => 'Open source repo';

  @override
  String get creditsUrlCopied => 'Link copied to clipboard.';

  @override
  String get onboardingWelcomeTitle => 'Welcome to Universal_Emu';

  @override
  String get onboardingWelcomeSubtitle =>
      'Set up your folders, cores and controls in just a few steps.';

  @override
  String get onboardingNext => 'Next';

  @override
  String get onboardingBack => 'Back';

  @override
  String get onboardingSkip => 'Skip';

  @override
  String get onboardingFinish => 'Start Playing';

  @override
  String get onboardingSetupFolders => 'Set Up ROM Folders';

  @override
  String get onboardingInstallCores => 'Install Recommended Cores';

  @override
  String get onboardingReady => 'All set to play!';

  @override
  String get cloudSyncTitle => 'Cloud Sync';

  @override
  String get cloudSyncProvider => 'Google Drive';

  @override
  String get cloudSyncConnect => 'Connect';

  @override
  String get cloudSyncDisconnect => 'Disconnect';

  @override
  String get cloudSyncNow => 'Sync Now';

  @override
  String get cloudSyncLastSync => 'Last sync';

  @override
  String get cloudSyncConflictTitle => 'Save Conflict Detected';

  @override
  String get cloudSyncKeepLocal => 'Keep Local';

  @override
  String get cloudSyncKeepRemote => 'Download from Cloud';

  @override
  String get cloudSyncSynced => 'Synced';

  @override
  String get cloudSyncError => 'Failed to sync with the cloud.';

  @override
  String get cloudStatusConnectedTooltip => 'Cloud synced (Google Drive)';

  @override
  String get cloudStatusSyncingTooltip => 'Syncing saves with Google Drive...';

  @override
  String get cloudStatusAlertTooltip =>
      'Cloud alert: conflict or pending upload';

  @override
  String get cloudStatusDisconnectedTooltip =>
      'Google Drive disconnected (tap to set up)';

  @override
  String get cloudSheetTitle => 'Google Drive Cloud';

  @override
  String get cloudSheetSubtitleConnected =>
      'Your saves sync automatically across PC and Android.';

  @override
  String get cloudSheetSubtitleDisconnected =>
      'Connect your Google account for automatic Steam Cloud-style save sync.';

  @override
  String get cloudSheetConnectButton => 'Connect Google Drive';

  @override
  String get cloudSheetResolveConflicts => 'Resolve Conflict(s)';

  @override
  String get cloudSheetAutoSyncTitle => 'Automatic Sync';

  @override
  String get cloudSheetAutoSyncSubtitle =>
      'Downloads before launch and uploads on save or exit';

  @override
  String get cloudSheetPendingQueue => 'Pending uploads in offline queue';

  @override
  String get cloudSheetNeverSynced => 'Never synced';

  @override
  String get cloudSheetJustNow => 'just now';

  @override
  String cloudPullUpdated(int downloaded, int uploaded) {
    return 'Cloud updated: $downloaded downloaded, $uploaded uploaded';
  }

  @override
  String get cloudPullUpToDate =>
      'Everything is already up to date with the cloud';

  @override
  String get cloudPullOfflineQueued =>
      'Offline — saves kept in the upload queue';

  @override
  String get cloudPullDisconnected =>
      'Connect Google Drive via the top cloud icon to sync.';

  @override
  String get cloudGameSynced => 'Cloud save up to date';

  @override
  String get cloudGameChecking => 'Checking cloud save...';

  @override
  String get cloudGamePendingOffline => 'Upload pending (offline)';

  @override
  String get cloudGameConflict => 'Cloud save conflict';

  @override
  String get cloudGameDisconnected => 'Cloud disconnected';

  @override
  String get cloudGameSyncNowTooltip => 'Sync this game\'s save now';

  @override
  String get playerSyncCloudSave => 'Sync Save to Cloud';

  @override
  String get playerCloudSaveSentToast => 'Save uploaded to Google Drive ✓';

  @override
  String get playerCloudSaveQueuedToast =>
      'Offline: save queued for cloud upload';

  @override
  String get errorGeneric => 'An unexpected error occurred.';

  @override
  String get errorNetwork => 'No internet connection available right now.';

  @override
  String get errorCoreMissing =>
      'Emulation core is not installed for this system.';

  @override
  String get errorBiosMissing => 'Required BIOS file is missing.';

  @override
  String get errorRomNotFound => 'ROM file could not be found on the device.';

  @override
  String get errorSaveFailed => 'Could not save game state.';

  @override
  String get errorLoadFailed => 'Could not load game state.';

  @override
  String get errorUpdateCheckFailed => 'Could not check for updates.';

  @override
  String get errorChecksumMismatch =>
      'Integrity verification failed (SHA-256).';

  @override
  String get errorInsufficientStorage =>
      'Insufficient storage space on device.';

  @override
  String get externalLauncherSectionTitle =>
      'Android External Emulators (App Launcher)';

  @override
  String get externalLauncherSectionSubtitle =>
      'Launch modern console games directly in installed Android emulators. Universal_Emu tracks your playtime and XP when you return.';

  @override
  String get externalLauncherConnectedPrefix => 'Connected';

  @override
  String get externalLauncherExternalBadge => 'External App';

  @override
  String get externalLauncherOpenApp => 'Open App';

  @override
  String get externalLauncherDownloadOfficial =>
      'Download from GitHub/Official Site';

  @override
  String get externalLauncherCustomPackage => 'Set custom package';

  @override
  String get externalLauncherCustomPackageHint => 'e.g. dev.eden.eden_emulator';

  @override
  String get externalLauncherPreferredApp => 'Preferred app';

  @override
  String get externalLauncherInstallSheetTitle => 'Android Emulator Required';

  @override
  String get externalLauncherInstallSheetSubtitle =>
      'Install one of the official emulators below to launch this game directly from Universal_Emu.';

  @override
  String get externalLauncherAppHomeFallback =>
      'App opened directly. Select the game inside the emulator if needed.';

  @override
  String get externalLauncherPs2OptionalNote =>
      'Optional · External alternative to bundled Play!';

  @override
  String get dualScreenSectionTitle => 'DS / 3DS Screens';

  @override
  String get dualScreenLayoutHybrid => 'Hybrid';

  @override
  String get dualScreenLayoutTopBottom => 'Vertical';

  @override
  String get dualScreenLayoutSideBySide => 'Side by Side';

  @override
  String get dualScreenLayoutSingle => 'Single';

  @override
  String get dualScreenLayoutCustom => 'Custom';

  @override
  String get dualScreenSwapScreens => 'Swap Screens';

  @override
  String get dualScreenCycleLayout => 'Cycle Layout';

  @override
  String get dualScreenFlipSide => 'Flip Side';

  @override
  String get dualScreenPrimaryRatio => 'Primary Screen';

  @override
  String get dualScreenMicBlow => 'Microphone';

  @override
  String get dualScreenLidToggle => 'Lid';

  @override
  String get dualScreenLidClosed => 'Lid closed';

  @override
  String get dualScreenLidOpened => 'Lid opened';

  @override
  String get dualScreenEditCustom => 'Edit Screen Positions';

  @override
  String get dualScreenSaveForGame => 'Save layout for this game';

  @override
  String get dualScreenSavedForGame => 'Dual-Screen layout saved for this game';
}
