import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_pt.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('pt')
  ];

  /// No description provided for @appTitle.
  ///
  /// In pt, this message translates to:
  /// **'Universal_Emu'**
  String get appTitle;

  /// No description provided for @navHome.
  ///
  /// In pt, this message translates to:
  /// **'Início'**
  String get navHome;

  /// No description provided for @navLibrary.
  ///
  /// In pt, this message translates to:
  /// **'Biblioteca'**
  String get navLibrary;

  /// No description provided for @navEngines.
  ///
  /// In pt, this message translates to:
  /// **'Motores'**
  String get navEngines;

  /// No description provided for @navProfile.
  ///
  /// In pt, this message translates to:
  /// **'Perfil'**
  String get navProfile;

  /// No description provided for @navSettings.
  ///
  /// In pt, this message translates to:
  /// **'Ajustes'**
  String get navSettings;

  /// No description provided for @navSearchHint.
  ///
  /// In pt, this message translates to:
  /// **'Buscar jogos ou sistemas...'**
  String get navSearchHint;

  /// No description provided for @navAddGame.
  ///
  /// In pt, this message translates to:
  /// **'Adicionar Jogo'**
  String get navAddGame;

  /// No description provided for @navFilters.
  ///
  /// In pt, this message translates to:
  /// **'Filtros'**
  String get navFilters;

  /// No description provided for @navQuickMenu.
  ///
  /// In pt, this message translates to:
  /// **'Menu Rápido'**
  String get navQuickMenu;

  /// No description provided for @navFullscreen.
  ///
  /// In pt, this message translates to:
  /// **'Tela Cheia'**
  String get navFullscreen;

  /// No description provided for @footerSwitchTab.
  ///
  /// In pt, this message translates to:
  /// **'Alternar aba'**
  String get footerSwitchTab;

  /// No description provided for @footerSwitchCategory.
  ///
  /// In pt, this message translates to:
  /// **'Alternar categoria'**
  String get footerSwitchCategory;

  /// No description provided for @footerBrowseSystems.
  ///
  /// In pt, this message translates to:
  /// **'Navegar sistemas'**
  String get footerBrowseSystems;

  /// No description provided for @footerSwitchSection.
  ///
  /// In pt, this message translates to:
  /// **'Alternar seção'**
  String get footerSwitchSection;

  /// No description provided for @footerDetails.
  ///
  /// In pt, this message translates to:
  /// **'Detalhes'**
  String get footerDetails;

  /// No description provided for @footerOptions.
  ///
  /// In pt, this message translates to:
  /// **'Opções'**
  String get footerOptions;

  /// No description provided for @footerRestoreDefaults.
  ///
  /// In pt, this message translates to:
  /// **'Restaurar Padrão'**
  String get footerRestoreDefaults;

  /// No description provided for @homeContinuePlaying.
  ///
  /// In pt, this message translates to:
  /// **'Continuar Jogando'**
  String get homeContinuePlaying;

  /// No description provided for @homeRecentGames.
  ///
  /// In pt, this message translates to:
  /// **'Jogados Recentemente'**
  String get homeRecentGames;

  /// No description provided for @homeFavorites.
  ///
  /// In pt, this message translates to:
  /// **'Favoritos'**
  String get homeFavorites;

  /// No description provided for @homeQuickLaunch.
  ///
  /// In pt, this message translates to:
  /// **'Iniciar Agora'**
  String get homeQuickLaunch;

  /// No description provided for @homeOpenLibrary.
  ///
  /// In pt, this message translates to:
  /// **'Abrir Biblioteca'**
  String get homeOpenLibrary;

  /// No description provided for @homeEmptyTitle.
  ///
  /// In pt, this message translates to:
  /// **'Sua coleção começa aqui'**
  String get homeEmptyTitle;

  /// No description provided for @homeEmptySubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Adicione ROMs ou selecione uma pasta para começar a jogar.'**
  String get homeEmptySubtitle;

  /// No description provided for @libraryAllSystems.
  ///
  /// In pt, this message translates to:
  /// **'Todos'**
  String get libraryAllSystems;

  /// No description provided for @libraryGridView.
  ///
  /// In pt, this message translates to:
  /// **'Visualização em Grade'**
  String get libraryGridView;

  /// No description provided for @libraryListView.
  ///
  /// In pt, this message translates to:
  /// **'Visualização em Lista'**
  String get libraryListView;

  /// No description provided for @libraryEmptyTitle.
  ///
  /// In pt, this message translates to:
  /// **'Nenhum jogo encontrado'**
  String get libraryEmptyTitle;

  /// No description provided for @libraryEmptySubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Importe arquivos de ROM ou ajuste os filtros de busca.'**
  String get libraryEmptySubtitle;

  /// No description provided for @libraryAddRoms.
  ///
  /// In pt, this message translates to:
  /// **'Adicionar ROMs'**
  String get libraryAddRoms;

  /// No description provided for @libraryScanFolder.
  ///
  /// In pt, this message translates to:
  /// **'Escanear Pasta'**
  String get libraryScanFolder;

  /// No description provided for @libraryFavoritesOnly.
  ///
  /// In pt, this message translates to:
  /// **'Apenas Favoritos'**
  String get libraryFavoritesOnly;

  /// No description provided for @librarySortBy.
  ///
  /// In pt, this message translates to:
  /// **'Ordenar por'**
  String get librarySortBy;

  /// No description provided for @detailsPlay.
  ///
  /// In pt, this message translates to:
  /// **'Jogar'**
  String get detailsPlay;

  /// No description provided for @detailsResume.
  ///
  /// In pt, this message translates to:
  /// **'Continuar'**
  String get detailsResume;

  /// No description provided for @detailsFavorite.
  ///
  /// In pt, this message translates to:
  /// **'Favoritar'**
  String get detailsFavorite;

  /// No description provided for @detailsUnfavorite.
  ///
  /// In pt, this message translates to:
  /// **'Remover Favorito'**
  String get detailsUnfavorite;

  /// No description provided for @detailsChangeCover.
  ///
  /// In pt, this message translates to:
  /// **'Alterar Capa'**
  String get detailsChangeCover;

  /// No description provided for @detailsRemoveGame.
  ///
  /// In pt, this message translates to:
  /// **'Remover Jogo'**
  String get detailsRemoveGame;

  /// No description provided for @detailsPlayTime.
  ///
  /// In pt, this message translates to:
  /// **'Tempo de Jogo'**
  String get detailsPlayTime;

  /// No description provided for @detailsLastPlayed.
  ///
  /// In pt, this message translates to:
  /// **'Última Sessão'**
  String get detailsLastPlayed;

  /// No description provided for @detailsCore.
  ///
  /// In pt, this message translates to:
  /// **'Motor'**
  String get detailsCore;

  /// No description provided for @detailsPerGameSettings.
  ///
  /// In pt, this message translates to:
  /// **'Ajustes por Jogo'**
  String get detailsPerGameSettings;

  /// No description provided for @detailsSaveStates.
  ///
  /// In pt, this message translates to:
  /// **'Save States'**
  String get detailsSaveStates;

  /// No description provided for @detailsCheats.
  ///
  /// In pt, this message translates to:
  /// **'Trapaças (Cheats)'**
  String get detailsCheats;

  /// No description provided for @playerResume.
  ///
  /// In pt, this message translates to:
  /// **'Retomar Jogo'**
  String get playerResume;

  /// No description provided for @playerSaveState.
  ///
  /// In pt, this message translates to:
  /// **'Salvar Estado'**
  String get playerSaveState;

  /// No description provided for @playerLoadState.
  ///
  /// In pt, this message translates to:
  /// **'Carregar Estado'**
  String get playerLoadState;

  /// No description provided for @playerFastForward.
  ///
  /// In pt, this message translates to:
  /// **'Avanço Rápido'**
  String get playerFastForward;

  /// No description provided for @playerRewind.
  ///
  /// In pt, this message translates to:
  /// **'Rebobinar'**
  String get playerRewind;

  /// No description provided for @playerScreenshot.
  ///
  /// In pt, this message translates to:
  /// **'Captura de Tela'**
  String get playerScreenshot;

  /// No description provided for @playerMute.
  ///
  /// In pt, this message translates to:
  /// **'Silenciar'**
  String get playerMute;

  /// No description provided for @playerUnmute.
  ///
  /// In pt, this message translates to:
  /// **'Ativar Som'**
  String get playerUnmute;

  /// No description provided for @playerAspectRatio.
  ///
  /// In pt, this message translates to:
  /// **'Proporção de Tela'**
  String get playerAspectRatio;

  /// No description provided for @playerShaderFilter.
  ///
  /// In pt, this message translates to:
  /// **'Filtro Visual'**
  String get playerShaderFilter;

  /// No description provided for @playerControls.
  ///
  /// In pt, this message translates to:
  /// **'Controles'**
  String get playerControls;

  /// No description provided for @playerExitGame.
  ///
  /// In pt, this message translates to:
  /// **'Sair do Jogo'**
  String get playerExitGame;

  /// No description provided for @playerPaused.
  ///
  /// In pt, this message translates to:
  /// **'Pausado'**
  String get playerPaused;

  /// No description provided for @playerSlot.
  ///
  /// In pt, this message translates to:
  /// **'Slot'**
  String get playerSlot;

  /// No description provided for @settingsTitle.
  ///
  /// In pt, this message translates to:
  /// **'Ajustes'**
  String get settingsTitle;

  /// No description provided for @settingsTabGeneral.
  ///
  /// In pt, this message translates to:
  /// **'Geral'**
  String get settingsTabGeneral;

  /// No description provided for @settingsTabPathsBios.
  ///
  /// In pt, this message translates to:
  /// **'Pastas & BIOS'**
  String get settingsTabPathsBios;

  /// No description provided for @settingsTabControls.
  ///
  /// In pt, this message translates to:
  /// **'Controles'**
  String get settingsTabControls;

  /// No description provided for @settingsTabAchievements.
  ///
  /// In pt, this message translates to:
  /// **'Conquistas'**
  String get settingsTabAchievements;

  /// No description provided for @settingsTabGraphics.
  ///
  /// In pt, this message translates to:
  /// **'Gráficos'**
  String get settingsTabGraphics;

  /// No description provided for @settingsTabSystem.
  ///
  /// In pt, this message translates to:
  /// **'Sistema'**
  String get settingsTabSystem;

  /// No description provided for @settingsLanguageTitle.
  ///
  /// In pt, this message translates to:
  /// **'Idioma'**
  String get settingsLanguageTitle;

  /// No description provided for @settingsLanguageSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Altera o idioma da interface instantaneamente sem reiniciar o app.'**
  String get settingsLanguageSubtitle;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In pt, this message translates to:
  /// **'Automático (Sistema)'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsLanguagePt.
  ///
  /// In pt, this message translates to:
  /// **'Português (Brasil)'**
  String get settingsLanguagePt;

  /// No description provided for @settingsLanguageEn.
  ///
  /// In pt, this message translates to:
  /// **'English'**
  String get settingsLanguageEn;

  /// No description provided for @settingsQuickTitle.
  ///
  /// In pt, this message translates to:
  /// **'Quick Settings Globais (estilo EmuDeck)'**
  String get settingsQuickTitle;

  /// No description provided for @settingsQuickSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Aplica automaticamente em todos os emuladores integrados ao iniciar e sair dos jogos.'**
  String get settingsQuickSubtitle;

  /// No description provided for @settingsAutoSaveLoad.
  ///
  /// In pt, this message translates to:
  /// **'Auto-Save / Auto-Load (Quick Resume)'**
  String get settingsAutoSaveLoad;

  /// No description provided for @settingsAutoSaveLoadSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Salva automaticamente ao sair do jogo e retoma do mesmo ponto ao abrir.'**
  String get settingsAutoSaveLoadSubtitle;

  /// No description provided for @settingsShowBezel.
  ///
  /// In pt, this message translates to:
  /// **'Exibir Bezel / Moldura do Console'**
  String get settingsShowBezel;

  /// No description provided for @settingsShowBezelSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Mostra a moldura temática do console ao redor da tela do jogo.'**
  String get settingsShowBezelSubtitle;

  /// No description provided for @settingsGlobalAspect.
  ///
  /// In pt, this message translates to:
  /// **'Proporção de Tela Global'**
  String get settingsGlobalAspect;

  /// No description provided for @settingsGlobalFilter.
  ///
  /// In pt, this message translates to:
  /// **'Filtro Visual Global (Shaders)'**
  String get settingsGlobalFilter;

  /// No description provided for @settingsBackupTitle.
  ///
  /// In pt, this message translates to:
  /// **'Backup Rápido de Saves & States'**
  String get settingsBackupTitle;

  /// No description provided for @settingsBackupSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Compacta todos os saves em um .zip na pasta Downloads.'**
  String get settingsBackupSubtitle;

  /// No description provided for @settingsBackupButton.
  ///
  /// In pt, this message translates to:
  /// **'Backup (.zip)'**
  String get settingsBackupButton;

  /// No description provided for @settingsBackupCompressing.
  ///
  /// In pt, this message translates to:
  /// **'Compactando...'**
  String get settingsBackupCompressing;

  /// No description provided for @settingsRestoreButton.
  ///
  /// In pt, this message translates to:
  /// **'Restaurar (.zip)'**
  String get settingsRestoreButton;

  /// No description provided for @settingsOpenSavesFolder.
  ///
  /// In pt, this message translates to:
  /// **'Abrir Pasta de Saves'**
  String get settingsOpenSavesFolder;

  /// No description provided for @settingsHideTouchWithGamepad.
  ///
  /// In pt, this message translates to:
  /// **'Ocultar controles touch com gamepad físico'**
  String get settingsHideTouchWithGamepad;

  /// No description provided for @settingsHideTouchWithGamepadSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Esconde os botões na tela quando um controle USB/Bluetooth estiver conectado.'**
  String get settingsHideTouchWithGamepadSubtitle;

  /// No description provided for @settingsVideoRendering.
  ///
  /// In pt, this message translates to:
  /// **'Vídeo & Renderização'**
  String get settingsVideoRendering;

  /// No description provided for @settingsAudio.
  ///
  /// In pt, this message translates to:
  /// **'Áudio'**
  String get settingsAudio;

  /// No description provided for @settingsMasterVolume.
  ///
  /// In pt, this message translates to:
  /// **'Volume Master'**
  String get settingsMasterVolume;

  /// No description provided for @settingsSystemDiagnostics.
  ///
  /// In pt, this message translates to:
  /// **'Sistema, Diagnóstico & Caminhos'**
  String get settingsSystemDiagnostics;

  /// No description provided for @settingsClearCoverCache.
  ///
  /// In pt, this message translates to:
  /// **'Limpar Cache de Capas'**
  String get settingsClearCoverCache;

  /// No description provided for @settingsViewLogs.
  ///
  /// In pt, this message translates to:
  /// **'Ver Logs do Sistema'**
  String get settingsViewLogs;

  /// No description provided for @settingsExportDiagnostic.
  ///
  /// In pt, this message translates to:
  /// **'Exportar diagnóstico'**
  String get settingsExportDiagnostic;

  /// No description provided for @settingsAboutTitle.
  ///
  /// In pt, this message translates to:
  /// **'Sobre o Universal Emu'**
  String get settingsAboutTitle;

  /// No description provided for @settingsAboutSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Hub modular de emulação com libretro, RetroAchievements e emuladores standalone.'**
  String get settingsAboutSubtitle;

  /// No description provided for @settingsCheckUpdates.
  ///
  /// In pt, this message translates to:
  /// **'Verificar Atualizações'**
  String get settingsCheckUpdates;

  /// No description provided for @settingsCheckingUpdates.
  ///
  /// In pt, this message translates to:
  /// **'Verificando...'**
  String get settingsCheckingUpdates;

  /// No description provided for @settingsUpdateAvailable.
  ///
  /// In pt, this message translates to:
  /// **'Nova versão disponível'**
  String get settingsUpdateAvailable;

  /// No description provided for @settingsUpToDate.
  ///
  /// In pt, this message translates to:
  /// **'Você já está na versão mais recente.'**
  String get settingsUpToDate;

  /// No description provided for @settingsOpenRelease.
  ///
  /// In pt, this message translates to:
  /// **'Abrir Release'**
  String get settingsOpenRelease;

  /// No description provided for @settingsDownloadApk.
  ///
  /// In pt, this message translates to:
  /// **'Baixar APK'**
  String get settingsDownloadApk;

  /// No description provided for @settingsChangelog.
  ///
  /// In pt, this message translates to:
  /// **'Novidades da versão'**
  String get settingsChangelog;

  /// No description provided for @settingsCreditsLicensesButton.
  ///
  /// In pt, this message translates to:
  /// **'Créditos & Licenças Open-Source'**
  String get settingsCreditsLicensesButton;

  /// No description provided for @settingsCreditsLicensesSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Atribuição aos motores Libretro, emuladores da comunidade, bibliotecas e oferta de código-fonte GPL.'**
  String get settingsCreditsLicensesSubtitle;

  /// No description provided for @creditsTitle.
  ///
  /// In pt, this message translates to:
  /// **'Créditos & Licenças Open-Source'**
  String get creditsTitle;

  /// No description provided for @creditsAboutSectionTitle.
  ///
  /// In pt, this message translates to:
  /// **'Sobre o Universal_Emu'**
  String get creditsAboutSectionTitle;

  /// No description provided for @creditsAboutBody.
  ///
  /// In pt, this message translates to:
  /// **'Universal_Emu é um frontend e hub de emulação open-source (licença MIT) construído sobre a API Libretro e emuladores mantidos pela comunidade. O aplicativo não inclui, distribui ou fornece ROMs, jogos nem arquivos de BIOS.'**
  String get creditsAboutBody;

  /// No description provided for @creditsCoresSectionTitle.
  ///
  /// In pt, this message translates to:
  /// **'Motores de Emulação (Libretro & Emuladores de Terceiros)'**
  String get creditsCoresSectionTitle;

  /// No description provided for @creditsCoresSectionSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Todos os motores abaixo pertencem aos seus respectivos autores. Os binários .so embutidos no APK Android mantêm integralmente suas licenças originais, com oferta de código-fonte nos repositórios oficiais abaixo.'**
  String get creditsCoresSectionSubtitle;

  /// No description provided for @creditsSnes9xNotice.
  ///
  /// In pt, this message translates to:
  /// **'Aviso de licença não-comercial (Snes9x): O motor Snes9x é licenciado estritamente para uso não-comercial. O Universal_Emu é distribuído gratuitamente e sem fins comerciais.'**
  String get creditsSnes9xNotice;

  /// No description provided for @creditsLibsSectionTitle.
  ///
  /// In pt, this message translates to:
  /// **'APIs, Bibliotecas & Fontes'**
  String get creditsLibsSectionTitle;

  /// No description provided for @creditsFlutterLicensesSectionTitle.
  ///
  /// In pt, this message translates to:
  /// **'Licenças Completas do Flutter'**
  String get creditsFlutterLicensesSectionTitle;

  /// No description provided for @creditsFlutterLicensesSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Consulte os avisos legais completos de todos os pacotes Dart/Flutter incluídos nesta build.'**
  String get creditsFlutterLicensesSubtitle;

  /// No description provided for @creditsViewPackageLicenses.
  ///
  /// In pt, this message translates to:
  /// **'Ver licenças de pacotes'**
  String get creditsViewPackageLicenses;

  /// No description provided for @creditsCopyUrl.
  ///
  /// In pt, this message translates to:
  /// **'Copiar link'**
  String get creditsCopyUrl;

  /// No description provided for @creditsOpenRepo.
  ///
  /// In pt, this message translates to:
  /// **'Abrir código-fonte'**
  String get creditsOpenRepo;

  /// No description provided for @creditsUrlCopied.
  ///
  /// In pt, this message translates to:
  /// **'Link copiado para a área de transferência.'**
  String get creditsUrlCopied;

  /// No description provided for @onboardingWelcomeTitle.
  ///
  /// In pt, this message translates to:
  /// **'Bem-vindo ao Universal_Emu'**
  String get onboardingWelcomeTitle;

  /// No description provided for @onboardingWelcomeSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Configure suas pastas, motores e controles em poucos passos.'**
  String get onboardingWelcomeSubtitle;

  /// No description provided for @onboardingNext.
  ///
  /// In pt, this message translates to:
  /// **'Avançar'**
  String get onboardingNext;

  /// No description provided for @onboardingBack.
  ///
  /// In pt, this message translates to:
  /// **'Voltar'**
  String get onboardingBack;

  /// No description provided for @onboardingSkip.
  ///
  /// In pt, this message translates to:
  /// **'Pular'**
  String get onboardingSkip;

  /// No description provided for @onboardingFinish.
  ///
  /// In pt, this message translates to:
  /// **'Começar a Jogar'**
  String get onboardingFinish;

  /// No description provided for @onboardingSetupFolders.
  ///
  /// In pt, this message translates to:
  /// **'Configurar Pastas de ROMs'**
  String get onboardingSetupFolders;

  /// No description provided for @onboardingInstallCores.
  ///
  /// In pt, this message translates to:
  /// **'Instalar Motores Recomendados'**
  String get onboardingInstallCores;

  /// No description provided for @onboardingReady.
  ///
  /// In pt, this message translates to:
  /// **'Tudo pronto para jogar!'**
  String get onboardingReady;

  /// No description provided for @cloudSyncTitle.
  ///
  /// In pt, this message translates to:
  /// **'Sincronização em Nuvem'**
  String get cloudSyncTitle;

  /// No description provided for @cloudSyncProvider.
  ///
  /// In pt, this message translates to:
  /// **'Google Drive'**
  String get cloudSyncProvider;

  /// No description provided for @cloudSyncConnect.
  ///
  /// In pt, this message translates to:
  /// **'Conectar'**
  String get cloudSyncConnect;

  /// No description provided for @cloudSyncDisconnect.
  ///
  /// In pt, this message translates to:
  /// **'Desconectar'**
  String get cloudSyncDisconnect;

  /// No description provided for @cloudSyncNow.
  ///
  /// In pt, this message translates to:
  /// **'Sincronizar Agora'**
  String get cloudSyncNow;

  /// No description provided for @cloudSyncLastSync.
  ///
  /// In pt, this message translates to:
  /// **'Última sincronização'**
  String get cloudSyncLastSync;

  /// No description provided for @cloudSyncConflictTitle.
  ///
  /// In pt, this message translates to:
  /// **'Conflito de Save Detectado'**
  String get cloudSyncConflictTitle;

  /// No description provided for @cloudSyncKeepLocal.
  ///
  /// In pt, this message translates to:
  /// **'Manter Local'**
  String get cloudSyncKeepLocal;

  /// No description provided for @cloudSyncKeepRemote.
  ///
  /// In pt, this message translates to:
  /// **'Baixar da Nuvem'**
  String get cloudSyncKeepRemote;

  /// No description provided for @cloudSyncSynced.
  ///
  /// In pt, this message translates to:
  /// **'Sincronizado'**
  String get cloudSyncSynced;

  /// No description provided for @cloudSyncError.
  ///
  /// In pt, this message translates to:
  /// **'Falha ao sincronizar com a nuvem.'**
  String get cloudSyncError;

  /// No description provided for @cloudStatusConnectedTooltip.
  ///
  /// In pt, this message translates to:
  /// **'Nuvem sincronizada (Google Drive)'**
  String get cloudStatusConnectedTooltip;

  /// No description provided for @cloudStatusSyncingTooltip.
  ///
  /// In pt, this message translates to:
  /// **'Sincronizando saves com o Google Drive...'**
  String get cloudStatusSyncingTooltip;

  /// No description provided for @cloudStatusAlertTooltip.
  ///
  /// In pt, this message translates to:
  /// **'Atenção na nuvem: conflito ou envio pendente'**
  String get cloudStatusAlertTooltip;

  /// No description provided for @cloudStatusDisconnectedTooltip.
  ///
  /// In pt, this message translates to:
  /// **'Google Drive desconectado (toque para configurar)'**
  String get cloudStatusDisconnectedTooltip;

  /// No description provided for @cloudSheetTitle.
  ///
  /// In pt, this message translates to:
  /// **'Google Drive Cloud'**
  String get cloudSheetTitle;

  /// No description provided for @cloudSheetSubtitleConnected.
  ///
  /// In pt, this message translates to:
  /// **'Seus saves sincronizam automaticamente entre PC e Android.'**
  String get cloudSheetSubtitleConnected;

  /// No description provided for @cloudSheetSubtitleDisconnected.
  ///
  /// In pt, this message translates to:
  /// **'Conecte sua conta Google para sincronizar saves automaticamente estilo Steam Cloud.'**
  String get cloudSheetSubtitleDisconnected;

  /// No description provided for @cloudSheetConnectButton.
  ///
  /// In pt, this message translates to:
  /// **'Conectar Google Drive'**
  String get cloudSheetConnectButton;

  /// No description provided for @cloudSheetResolveConflicts.
  ///
  /// In pt, this message translates to:
  /// **'Resolver Conflito(s)'**
  String get cloudSheetResolveConflicts;

  /// No description provided for @cloudSheetAutoSyncTitle.
  ///
  /// In pt, this message translates to:
  /// **'Sincronização Automática'**
  String get cloudSheetAutoSyncTitle;

  /// No description provided for @cloudSheetAutoSyncSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Baixa ao abrir jogos e envia ao salvar ou sair'**
  String get cloudSheetAutoSyncSubtitle;

  /// No description provided for @cloudSheetPendingQueue.
  ///
  /// In pt, this message translates to:
  /// **'Envios pendentes na fila offline'**
  String get cloudSheetPendingQueue;

  /// No description provided for @cloudSheetNeverSynced.
  ///
  /// In pt, this message translates to:
  /// **'Nunca sincronizado'**
  String get cloudSheetNeverSynced;

  /// No description provided for @cloudSheetJustNow.
  ///
  /// In pt, this message translates to:
  /// **'agora mesmo'**
  String get cloudSheetJustNow;

  /// No description provided for @cloudPullUpdated.
  ///
  /// In pt, this message translates to:
  /// **'Nuvem atualizada: {downloaded} baixado(s), {uploaded} enviado(s)'**
  String cloudPullUpdated(int downloaded, int uploaded);

  /// No description provided for @cloudPullUpToDate.
  ///
  /// In pt, this message translates to:
  /// **'Tudo já está sincronizado com a nuvem'**
  String get cloudPullUpToDate;

  /// No description provided for @cloudPullOfflineQueued.
  ///
  /// In pt, this message translates to:
  /// **'Sem conexão — saves mantidos na fila offline'**
  String get cloudPullOfflineQueued;

  /// No description provided for @cloudPullDisconnected.
  ///
  /// In pt, this message translates to:
  /// **'Conecte o Google Drive no ícone de nuvem no topo para sincronizar.'**
  String get cloudPullDisconnected;

  /// No description provided for @cloudGameSynced.
  ///
  /// In pt, this message translates to:
  /// **'Save na nuvem atualizado'**
  String get cloudGameSynced;

  /// No description provided for @cloudGameChecking.
  ///
  /// In pt, this message translates to:
  /// **'Verificando save na nuvem...'**
  String get cloudGameChecking;

  /// No description provided for @cloudGamePendingOffline.
  ///
  /// In pt, this message translates to:
  /// **'Envio pendente (offline)'**
  String get cloudGamePendingOffline;

  /// No description provided for @cloudGameConflict.
  ///
  /// In pt, this message translates to:
  /// **'Conflito de save na nuvem'**
  String get cloudGameConflict;

  /// No description provided for @cloudGameDisconnected.
  ///
  /// In pt, this message translates to:
  /// **'Nuvem desconectada'**
  String get cloudGameDisconnected;

  /// No description provided for @cloudGameSyncNowTooltip.
  ///
  /// In pt, this message translates to:
  /// **'Sincronizar save deste jogo agora'**
  String get cloudGameSyncNowTooltip;

  /// No description provided for @playerSyncCloudSave.
  ///
  /// In pt, this message translates to:
  /// **'Sincronizar Save na Nuvem'**
  String get playerSyncCloudSave;

  /// No description provided for @playerCloudSaveSentToast.
  ///
  /// In pt, this message translates to:
  /// **'Save enviado para o Google Drive ✓'**
  String get playerCloudSaveSentToast;

  /// No description provided for @playerCloudSaveQueuedToast.
  ///
  /// In pt, this message translates to:
  /// **'Sem internet: save salvo na fila offline da nuvem'**
  String get playerCloudSaveQueuedToast;

  /// No description provided for @errorGeneric.
  ///
  /// In pt, this message translates to:
  /// **'Ocorreu um erro inesperado.'**
  String get errorGeneric;

  /// No description provided for @errorNetwork.
  ///
  /// In pt, this message translates to:
  /// **'Sem conexão com a internet no momento.'**
  String get errorNetwork;

  /// No description provided for @errorCoreMissing.
  ///
  /// In pt, this message translates to:
  /// **'Motor de emulação não instalado para este sistema.'**
  String get errorCoreMissing;

  /// No description provided for @errorBiosMissing.
  ///
  /// In pt, this message translates to:
  /// **'Arquivo de BIOS obrigatório ausente.'**
  String get errorBiosMissing;

  /// No description provided for @errorRomNotFound.
  ///
  /// In pt, this message translates to:
  /// **'Arquivo de ROM não encontrado no dispositivo.'**
  String get errorRomNotFound;

  /// No description provided for @errorSaveFailed.
  ///
  /// In pt, this message translates to:
  /// **'Não foi possível salvar o estado do jogo.'**
  String get errorSaveFailed;

  /// No description provided for @errorLoadFailed.
  ///
  /// In pt, this message translates to:
  /// **'Não foi possível carregar o estado do jogo.'**
  String get errorLoadFailed;

  /// No description provided for @errorUpdateCheckFailed.
  ///
  /// In pt, this message translates to:
  /// **'Não foi possível verificar atualizações.'**
  String get errorUpdateCheckFailed;

  /// No description provided for @errorChecksumMismatch.
  ///
  /// In pt, this message translates to:
  /// **'Falha na verificação de integridade (SHA-256).'**
  String get errorChecksumMismatch;

  /// No description provided for @errorInsufficientStorage.
  ///
  /// In pt, this message translates to:
  /// **'Espaço de armazenamento insuficiente no dispositivo.'**
  String get errorInsufficientStorage;

  /// No description provided for @externalLauncherSectionTitle.
  ///
  /// In pt, this message translates to:
  /// **'Emuladores Externos Android (App Launcher)'**
  String get externalLauncherSectionTitle;

  /// No description provided for @externalLauncherSectionSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Abra jogos de consoles modernos diretamente em emuladores Android instalados. O Universal_Emu registra tempo de jogo e XP ao retornar.'**
  String get externalLauncherSectionSubtitle;

  /// No description provided for @externalLauncherConnectedPrefix.
  ///
  /// In pt, this message translates to:
  /// **'Conectado'**
  String get externalLauncherConnectedPrefix;

  /// No description provided for @externalLauncherExternalBadge.
  ///
  /// In pt, this message translates to:
  /// **'App Externo'**
  String get externalLauncherExternalBadge;

  /// No description provided for @externalLauncherOpenApp.
  ///
  /// In pt, this message translates to:
  /// **'Abrir App'**
  String get externalLauncherOpenApp;

  /// No description provided for @externalLauncherDownloadOfficial.
  ///
  /// In pt, this message translates to:
  /// **'Baixar no GitHub/Site Oficial'**
  String get externalLauncherDownloadOfficial;

  /// No description provided for @externalLauncherCustomPackage.
  ///
  /// In pt, this message translates to:
  /// **'Definir pacote customizado'**
  String get externalLauncherCustomPackage;

  /// No description provided for @externalLauncherCustomPackageHint.
  ///
  /// In pt, this message translates to:
  /// **'Ex.: dev.eden.eden_emulator'**
  String get externalLauncherCustomPackageHint;

  /// No description provided for @externalLauncherPreferredApp.
  ///
  /// In pt, this message translates to:
  /// **'App preferido'**
  String get externalLauncherPreferredApp;

  /// No description provided for @externalLauncherInstallSheetTitle.
  ///
  /// In pt, this message translates to:
  /// **'Emulador Android necessário'**
  String get externalLauncherInstallSheetTitle;

  /// No description provided for @externalLauncherInstallSheetSubtitle.
  ///
  /// In pt, this message translates to:
  /// **'Instale um dos emuladores oficiais abaixo para abrir este jogo diretamente pelo Universal_Emu.'**
  String get externalLauncherInstallSheetSubtitle;

  /// No description provided for @externalLauncherAppHomeFallback.
  ///
  /// In pt, this message translates to:
  /// **'App aberto diretamente. Selecione o jogo dentro do emulador se necessário.'**
  String get externalLauncherAppHomeFallback;

  /// No description provided for @externalLauncherPs2OptionalNote.
  ///
  /// In pt, this message translates to:
  /// **'Opcional · Alternativa externa ao Play! integrado'**
  String get externalLauncherPs2OptionalNote;

  /// No description provided for @dualScreenSectionTitle.
  ///
  /// In pt, this message translates to:
  /// **'Telas DS / 3DS'**
  String get dualScreenSectionTitle;

  /// No description provided for @dualScreenLayoutHybrid.
  ///
  /// In pt, this message translates to:
  /// **'Híbrido'**
  String get dualScreenLayoutHybrid;

  /// No description provided for @dualScreenLayoutTopBottom.
  ///
  /// In pt, this message translates to:
  /// **'Vertical'**
  String get dualScreenLayoutTopBottom;

  /// No description provided for @dualScreenLayoutSideBySide.
  ///
  /// In pt, this message translates to:
  /// **'Lado a Lado'**
  String get dualScreenLayoutSideBySide;

  /// No description provided for @dualScreenLayoutSingle.
  ///
  /// In pt, this message translates to:
  /// **'Tela Única'**
  String get dualScreenLayoutSingle;

  /// No description provided for @dualScreenLayoutCustom.
  ///
  /// In pt, this message translates to:
  /// **'Livre'**
  String get dualScreenLayoutCustom;

  /// No description provided for @dualScreenSwapScreens.
  ///
  /// In pt, this message translates to:
  /// **'Trocar Telas'**
  String get dualScreenSwapScreens;

  /// No description provided for @dualScreenCycleLayout.
  ///
  /// In pt, this message translates to:
  /// **'Alternar Layout'**
  String get dualScreenCycleLayout;

  /// No description provided for @dualScreenFlipSide.
  ///
  /// In pt, this message translates to:
  /// **'Inverter Lado'**
  String get dualScreenFlipSide;

  /// No description provided for @dualScreenPrimaryRatio.
  ///
  /// In pt, this message translates to:
  /// **'Tela Principal'**
  String get dualScreenPrimaryRatio;

  /// No description provided for @dualScreenMicBlow.
  ///
  /// In pt, this message translates to:
  /// **'Microfone'**
  String get dualScreenMicBlow;

  /// No description provided for @dualScreenLidToggle.
  ///
  /// In pt, this message translates to:
  /// **'Tampa'**
  String get dualScreenLidToggle;

  /// No description provided for @dualScreenLidClosed.
  ///
  /// In pt, this message translates to:
  /// **'Tampa fechada'**
  String get dualScreenLidClosed;

  /// No description provided for @dualScreenLidOpened.
  ///
  /// In pt, this message translates to:
  /// **'Tampa aberta'**
  String get dualScreenLidOpened;

  /// No description provided for @dualScreenEditCustom.
  ///
  /// In pt, this message translates to:
  /// **'Editar Posição das Telas'**
  String get dualScreenEditCustom;

  /// No description provided for @dualScreenSaveForGame.
  ///
  /// In pt, this message translates to:
  /// **'Salvar layout para este jogo'**
  String get dualScreenSaveForGame;

  /// No description provided for @dualScreenSavedForGame.
  ///
  /// In pt, this message translates to:
  /// **'Layout Dual-Screen salvo para este jogo'**
  String get dualScreenSavedForGame;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'pt'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'pt':
      return AppLocalizationsPt();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
