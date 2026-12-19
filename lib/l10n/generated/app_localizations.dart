import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_tr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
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
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('tr'),
  ];

  /// Application title
  ///
  /// In en, this message translates to:
  /// **'Fir File Manager'**
  String get appTitle;

  /// No description provided for @navLocal.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get navLocal;

  /// No description provided for @navConnections.
  ///
  /// In en, this message translates to:
  /// **'Connections'**
  String get navConnections;

  /// No description provided for @navServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get navServer;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @categoryImages.
  ///
  /// In en, this message translates to:
  /// **'Images'**
  String get categoryImages;

  /// No description provided for @categoryDocuments.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get categoryDocuments;

  /// No description provided for @categoryAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get categoryAudio;

  /// No description provided for @categoryVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get categoryVideo;

  /// No description provided for @categoryDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get categoryDownloads;

  /// No description provided for @categoryMainStorage.
  ///
  /// In en, this message translates to:
  /// **'Main Storage'**
  String get categoryMainStorage;

  /// No description provided for @actionCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get actionCopy;

  /// No description provided for @actionMove.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get actionMove;

  /// No description provided for @actionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// No description provided for @actionRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get actionRename;

  /// No description provided for @actionNewFolder.
  ///
  /// In en, this message translates to:
  /// **'New Folder'**
  String get actionNewFolder;

  /// No description provided for @actionPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get actionPaste;

  /// No description provided for @actionSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select All'**
  String get actionSelectAll;

  /// No description provided for @actionRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get actionRefresh;

  /// No description provided for @actionOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get actionOpen;

  /// No description provided for @actionOpenDefault.
  ///
  /// In en, this message translates to:
  /// **'Open with Default Application'**
  String get actionOpenDefault;

  /// No description provided for @actionOpenWith.
  ///
  /// In en, this message translates to:
  /// **'Open With'**
  String get actionOpenWith;

  /// No description provided for @actionChooseApplication.
  ///
  /// In en, this message translates to:
  /// **'Choose Application…'**
  String get actionChooseApplication;

  /// No description provided for @actionProperties.
  ///
  /// In en, this message translates to:
  /// **'Properties'**
  String get actionProperties;

  /// No description provided for @actionRevealInFinder.
  ///
  /// In en, this message translates to:
  /// **'Reveal in Finder'**
  String get actionRevealInFinder;

  /// No description provided for @actionCompress.
  ///
  /// In en, this message translates to:
  /// **'Compress'**
  String get actionCompress;

  /// No description provided for @actionCompressZip.
  ///
  /// In en, this message translates to:
  /// **'Compress to ZIP'**
  String get actionCompressZip;

  /// No description provided for @actionCompressTar.
  ///
  /// In en, this message translates to:
  /// **'Compress to TAR'**
  String get actionCompressTar;

  /// No description provided for @actionCompressTarGz.
  ///
  /// In en, this message translates to:
  /// **'Compress to TAR.GZ'**
  String get actionCompressTarGz;

  /// No description provided for @actionExtract.
  ///
  /// In en, this message translates to:
  /// **'Extract Here'**
  String get actionExtract;

  /// No description provided for @actionExtractTo.
  ///
  /// In en, this message translates to:
  /// **'Extract to…'**
  String get actionExtractTo;

  /// No description provided for @actionClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get actionClose;

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @actionRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get actionRetry;

  /// No description provided for @actionSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// No description provided for @actionConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get actionConnect;

  /// No description provided for @actionDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get actionDisconnect;

  /// No description provided for @actionAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get actionAdd;

  /// No description provided for @actionEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get actionEdit;

  /// No description provided for @actionRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get actionRemove;

  /// No description provided for @sortByName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get sortByName;

  /// No description provided for @sortByDate.
  ///
  /// In en, this message translates to:
  /// **'Date Modified'**
  String get sortByDate;

  /// No description provided for @sortBySize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get sortBySize;

  /// No description provided for @sortByType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get sortByType;

  /// No description provided for @sortAscending.
  ///
  /// In en, this message translates to:
  /// **'Ascending'**
  String get sortAscending;

  /// No description provided for @sortDescending.
  ///
  /// In en, this message translates to:
  /// **'Descending'**
  String get sortDescending;

  /// No description provided for @panelLeft.
  ///
  /// In en, this message translates to:
  /// **'Left Panel'**
  String get panelLeft;

  /// No description provided for @panelRight.
  ///
  /// In en, this message translates to:
  /// **'Right Panel'**
  String get panelRight;

  /// No description provided for @panelActive.
  ///
  /// In en, this message translates to:
  /// **'Active Panel'**
  String get panelActive;

  /// No description provided for @operationCopying.
  ///
  /// In en, this message translates to:
  /// **'Copying {count} items…'**
  String operationCopying(int count);

  /// No description provided for @operationMoving.
  ///
  /// In en, this message translates to:
  /// **'Moving {count} items…'**
  String operationMoving(int count);

  /// No description provided for @operationDeleting.
  ///
  /// In en, this message translates to:
  /// **'Deleting {count} items…'**
  String operationDeleting(int count);

  /// No description provided for @operationComplete.
  ///
  /// In en, this message translates to:
  /// **'Operation complete'**
  String get operationComplete;

  /// No description provided for @operationFailed.
  ///
  /// In en, this message translates to:
  /// **'Operation failed: {error}'**
  String operationFailed(String error);

  /// No description provided for @operationProgress.
  ///
  /// In en, this message translates to:
  /// **'{current} / {total}'**
  String operationProgress(int current, int total);

  /// No description provided for @connectionTypeSftp.
  ///
  /// In en, this message translates to:
  /// **'SFTP'**
  String get connectionTypeSftp;

  /// No description provided for @connectionTypeFtp.
  ///
  /// In en, this message translates to:
  /// **'FTP'**
  String get connectionTypeFtp;

  /// No description provided for @connectionTypeWebdav.
  ///
  /// In en, this message translates to:
  /// **'WebDAV'**
  String get connectionTypeWebdav;

  /// No description provided for @connectionTypeSmb.
  ///
  /// In en, this message translates to:
  /// **'SMB'**
  String get connectionTypeSmb;

  /// No description provided for @connectionTypeGdrive.
  ///
  /// In en, this message translates to:
  /// **'Google Drive'**
  String get connectionTypeGdrive;

  /// No description provided for @connectionTypeDropbox.
  ///
  /// In en, this message translates to:
  /// **'Dropbox'**
  String get connectionTypeDropbox;

  /// No description provided for @connectionHost.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get connectionHost;

  /// No description provided for @connectionPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get connectionPort;

  /// No description provided for @connectionUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get connectionUsername;

  /// No description provided for @connectionPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get connectionPassword;

  /// No description provided for @connectionName.
  ///
  /// In en, this message translates to:
  /// **'Connection Name'**
  String get connectionName;

  /// No description provided for @connectionAuthMethod.
  ///
  /// In en, this message translates to:
  /// **'Authentication Method'**
  String get connectionAuthMethod;

  /// No description provided for @connectionAuthPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get connectionAuthPassword;

  /// No description provided for @connectionAuthKey.
  ///
  /// In en, this message translates to:
  /// **'Private Key'**
  String get connectionAuthKey;

  /// No description provided for @connectionAddNew.
  ///
  /// In en, this message translates to:
  /// **'Add New Connection'**
  String get connectionAddNew;

  /// No description provided for @connectionEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit Connection'**
  String get connectionEdit;

  /// No description provided for @connectionTest.
  ///
  /// In en, this message translates to:
  /// **'Test Connection'**
  String get connectionTest;

  /// No description provided for @connectionTestSuccess.
  ///
  /// In en, this message translates to:
  /// **'Connection successful'**
  String get connectionTestSuccess;

  /// No description provided for @connectionTestFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed: {error}'**
  String connectionTestFailed(String error);

  /// No description provided for @connectionDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get connectionDisconnected;

  /// No description provided for @connectionReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get connectionReconnecting;

  /// No description provided for @serverStart.
  ///
  /// In en, this message translates to:
  /// **'Start Server'**
  String get serverStart;

  /// No description provided for @serverStop.
  ///
  /// In en, this message translates to:
  /// **'Stop Server'**
  String get serverStop;

  /// No description provided for @serverRunning.
  ///
  /// In en, this message translates to:
  /// **'Server is running'**
  String get serverRunning;

  /// No description provided for @serverStopped.
  ///
  /// In en, this message translates to:
  /// **'Server is stopped'**
  String get serverStopped;

  /// No description provided for @serverSharedFolder.
  ///
  /// In en, this message translates to:
  /// **'Shared Folder'**
  String get serverSharedFolder;

  /// No description provided for @serverPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get serverPort;

  /// No description provided for @serverUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get serverUsername;

  /// No description provided for @serverPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get serverPassword;

  /// No description provided for @serverActiveConnections.
  ///
  /// In en, this message translates to:
  /// **'Active Connections'**
  String get serverActiveConnections;

  /// No description provided for @serverNoConnections.
  ///
  /// In en, this message translates to:
  /// **'No active connections'**
  String get serverNoConnections;

  /// No description provided for @serverFtp.
  ///
  /// In en, this message translates to:
  /// **'FTP Server'**
  String get serverFtp;

  /// No description provided for @serverWebdav.
  ///
  /// In en, this message translates to:
  /// **'WebDAV Server'**
  String get serverWebdav;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsTheme;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsThemeSystem;

  /// No description provided for @errorAccessDenied.
  ///
  /// In en, this message translates to:
  /// **'Access denied'**
  String get errorAccessDenied;

  /// No description provided for @errorNotFound.
  ///
  /// In en, this message translates to:
  /// **'Not found: {path}'**
  String errorNotFound(String path);

  /// No description provided for @errorAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'Already exists: {path}'**
  String errorAlreadyExists(String path);

  /// No description provided for @errorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network error: {error}'**
  String errorNetwork(String error);

  /// No description provided for @errorTimeout.
  ///
  /// In en, this message translates to:
  /// **'Operation timed out'**
  String get errorTimeout;

  /// No description provided for @errorUnknown.
  ///
  /// In en, this message translates to:
  /// **'An unknown error occurred'**
  String get errorUnknown;

  /// No description provided for @confirmDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get confirmDeleteTitle;

  /// No description provided for @confirmDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete {count} item(s)?'**
  String confirmDeleteMessage(int count);

  /// No description provided for @confirmOverwriteTitle.
  ///
  /// In en, this message translates to:
  /// **'Overwrite'**
  String get confirmOverwriteTitle;

  /// No description provided for @confirmOverwriteMessage.
  ///
  /// In en, this message translates to:
  /// **'{name} already exists. Overwrite?'**
  String confirmOverwriteMessage(String name);

  /// No description provided for @propertiesName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get propertiesName;

  /// No description provided for @propertiesPath.
  ///
  /// In en, this message translates to:
  /// **'Path'**
  String get propertiesPath;

  /// No description provided for @propertiesSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get propertiesSize;

  /// No description provided for @propertiesType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get propertiesType;

  /// No description provided for @propertiesModified.
  ///
  /// In en, this message translates to:
  /// **'Date Modified'**
  String get propertiesModified;

  /// No description provided for @propertiesPermissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get propertiesPermissions;

  /// No description provided for @propertiesFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get propertiesFolder;

  /// No description provided for @propertiesFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get propertiesFile;

  /// No description provided for @itemsSelected.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String itemsSelected(int count);

  /// No description provided for @itemsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String itemsCount(int count);

  /// No description provided for @emptyFolder.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get emptyFolder;

  /// No description provided for @progressCurrentFile.
  ///
  /// In en, this message translates to:
  /// **'Current file'**
  String get progressCurrentFile;

  /// No description provided for @progressOverall.
  ///
  /// In en, this message translates to:
  /// **'Overall'**
  String get progressOverall;

  /// No description provided for @progressRemaining.
  ///
  /// In en, this message translates to:
  /// **'{size} remaining'**
  String progressRemaining(String size);

  /// No description provided for @progressSpeed.
  ///
  /// In en, this message translates to:
  /// **'{speed}/s'**
  String progressSpeed(String speed);

  /// No description provided for @progressEta.
  ///
  /// In en, this message translates to:
  /// **'ETA {time}'**
  String progressEta(String time);

  /// No description provided for @progressEtaCalculating.
  ///
  /// In en, this message translates to:
  /// **'Calculating ETA…'**
  String get progressEtaCalculating;

  /// No description provided for @syncPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Smart Synchronization'**
  String get syncPreviewTitle;

  /// No description provided for @syncScanningFiles.
  ///
  /// In en, this message translates to:
  /// **'Comparing files…'**
  String get syncScanningFiles;

  /// No description provided for @syncSelectingTargets.
  ///
  /// In en, this message translates to:
  /// **'Preparing targets…'**
  String get syncSelectingTargets;

  /// No description provided for @contextMenuFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the menu: {reason}'**
  String contextMenuFailed(String reason);

  /// No description provided for @fileOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open: {name}'**
  String fileOpenFailed(String name);

  /// No description provided for @syncNoTargetSelected.
  ///
  /// In en, this message translates to:
  /// **'No target panel to synchronize with. The target must be connected and in a different location than the source.'**
  String get syncNoTargetSelected;

  /// No description provided for @syncScanningTarget.
  ///
  /// In en, this message translates to:
  /// **'Scanning targets…'**
  String get syncScanningTarget;

  /// No description provided for @syncFailedWithReason.
  ///
  /// In en, this message translates to:
  /// **'Synchronization could not start: {reason}'**
  String syncFailedWithReason(String reason);

  /// No description provided for @syncSourcePanel.
  ///
  /// In en, this message translates to:
  /// **'Selected panel'**
  String get syncSourcePanel;

  /// No description provided for @syncDestinationPanel.
  ///
  /// In en, this message translates to:
  /// **'Destination panel'**
  String get syncDestinationPanel;

  /// No description provided for @syncSelectedSummary.
  ///
  /// In en, this message translates to:
  /// **'{selected} of {total} files selected'**
  String syncSelectedSummary(int selected, int total);

  /// No description provided for @syncSelectChanges.
  ///
  /// In en, this message translates to:
  /// **'Select differences'**
  String get syncSelectChanges;

  /// No description provided for @syncSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get syncSelectAll;

  /// No description provided for @syncClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get syncClearAll;

  /// No description provided for @syncStartSelected.
  ///
  /// In en, this message translates to:
  /// **'Synchronize ({count})'**
  String syncStartSelected(int count);

  /// No description provided for @syncColumnFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get syncColumnFile;

  /// No description provided for @syncColumnSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get syncColumnSize;

  /// No description provided for @syncColumnModified.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get syncColumnModified;

  /// No description provided for @syncColumnStatus.
  ///
  /// In en, this message translates to:
  /// **'Comparison'**
  String get syncColumnStatus;

  /// No description provided for @syncStatusNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get syncStatusNew;

  /// No description provided for @syncStatusDifferent.
  ///
  /// In en, this message translates to:
  /// **'Different'**
  String get syncStatusDifferent;

  /// No description provided for @syncStatusEqual.
  ///
  /// In en, this message translates to:
  /// **'Equal'**
  String get syncStatusEqual;

  /// No description provided for @syncMissingDestination.
  ///
  /// In en, this message translates to:
  /// **'Not present'**
  String get syncMissingDestination;

  /// No description provided for @syncNoChanges.
  ///
  /// In en, this message translates to:
  /// **'No differences found. The destination already matches the selected panel.'**
  String get syncNoChanges;

  /// No description provided for @syncResultSummary.
  ///
  /// In en, this message translates to:
  /// **'Synchronization completed: {updated} files replaced and {created} new files copied.'**
  String syncResultSummary(int updated, int created);

  /// No description provided for @syncResultFailures.
  ///
  /// In en, this message translates to:
  /// **'Synchronization finished: {updated} files replaced, {created} new files copied, {failed} failed.'**
  String syncResultFailures(int updated, int created, int failed);

  /// No description provided for @syncCancelled.
  ///
  /// In en, this message translates to:
  /// **'Synchronization cancelled.'**
  String get syncCancelled;

  /// No description provided for @syncStatusInaccessible.
  ///
  /// In en, this message translates to:
  /// **'Inaccessible'**
  String get syncStatusInaccessible;

  /// No description provided for @syncShowSelectedOnly.
  ///
  /// In en, this message translates to:
  /// **'Selected only'**
  String get syncShowSelectedOnly;

  /// No description provided for @syncSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search files'**
  String get syncSearchHint;

  /// No description provided for @syncSaveJob.
  ///
  /// In en, this message translates to:
  /// **'Save task…'**
  String get syncSaveJob;

  /// No description provided for @syncEditJob.
  ///
  /// In en, this message translates to:
  /// **'Edit synchronization task'**
  String get syncEditJob;

  /// No description provided for @syncJobName.
  ///
  /// In en, this message translates to:
  /// **'Task name'**
  String get syncJobName;

  /// No description provided for @syncJobNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a task name.'**
  String get syncJobNameRequired;

  /// No description provided for @syncWeekdayRequired.
  ///
  /// In en, this message translates to:
  /// **'Select at least one weekday.'**
  String get syncWeekdayRequired;

  /// No description provided for @syncSchedule.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get syncSchedule;

  /// No description provided for @syncScheduleManual.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get syncScheduleManual;

  /// No description provided for @syncScheduleOnce.
  ///
  /// In en, this message translates to:
  /// **'Once'**
  String get syncScheduleOnce;

  /// No description provided for @syncScheduleDaily.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get syncScheduleDaily;

  /// No description provided for @syncScheduleWeekly.
  ///
  /// In en, this message translates to:
  /// **'Every week'**
  String get syncScheduleWeekly;

  /// No description provided for @syncJobEnabled.
  ///
  /// In en, this message translates to:
  /// **'Automation enabled'**
  String get syncJobEnabled;

  /// No description provided for @syncRequireWifi.
  ///
  /// In en, this message translates to:
  /// **'Run only on Wi-Fi'**
  String get syncRequireWifi;

  /// No description provided for @syncAllowMobileData.
  ///
  /// In en, this message translates to:
  /// **'Allow mobile data'**
  String get syncAllowMobileData;

  /// No description provided for @syncRequireCharging.
  ///
  /// In en, this message translates to:
  /// **'Run only while charging'**
  String get syncRequireCharging;

  /// No description provided for @weekdayMonday.
  ///
  /// In en, this message translates to:
  /// **'Mon'**
  String get weekdayMonday;

  /// No description provided for @weekdayTuesday.
  ///
  /// In en, this message translates to:
  /// **'Tue'**
  String get weekdayTuesday;

  /// No description provided for @weekdayWednesday.
  ///
  /// In en, this message translates to:
  /// **'Wed'**
  String get weekdayWednesday;

  /// No description provided for @weekdayThursday.
  ///
  /// In en, this message translates to:
  /// **'Thu'**
  String get weekdayThursday;

  /// No description provided for @weekdayFriday.
  ///
  /// In en, this message translates to:
  /// **'Fri'**
  String get weekdayFriday;

  /// No description provided for @weekdaySaturday.
  ///
  /// In en, this message translates to:
  /// **'Sat'**
  String get weekdaySaturday;

  /// No description provided for @weekdaySunday.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get weekdaySunday;

  /// No description provided for @syncJobSaved.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" was saved.'**
  String syncJobSaved(String name);

  /// No description provided for @syncJobNameConflict.
  ///
  /// In en, this message translates to:
  /// **'A task named \"{name}\" already exists.'**
  String syncJobNameConflict(String name);

  /// No description provided for @syncJobsTitle.
  ///
  /// In en, this message translates to:
  /// **'Fir SmartSync'**
  String get syncJobsTitle;

  /// No description provided for @syncJobsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Saved synchronization tasks'**
  String get syncJobsSubtitle;

  /// No description provided for @syncJobsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No synchronization tasks have been saved.'**
  String get syncJobsEmpty;

  /// No description provided for @syncJobsEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Open synchronization from a file panel, choose the files, then select Save task.'**
  String get syncJobsEmptyHint;

  /// No description provided for @syncRunSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Synchronization completed: {updated} updated, {created} created.'**
  String syncRunSucceeded(int updated, int created);

  /// No description provided for @syncRunFailed.
  ///
  /// In en, this message translates to:
  /// **'Synchronization failed for {failed} files.'**
  String syncRunFailed(int failed);

  /// No description provided for @syncDeleteJob.
  ///
  /// In en, this message translates to:
  /// **'Delete synchronization task'**
  String get syncDeleteJob;

  /// No description provided for @syncDeleteJobConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\" and its schedule?'**
  String syncDeleteJobConfirm(String name);

  /// No description provided for @syncHistoryFor.
  ///
  /// In en, this message translates to:
  /// **'{name} history'**
  String syncHistoryFor(String name);

  /// No description provided for @syncHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No runs have been recorded.'**
  String get syncHistoryEmpty;

  /// No description provided for @syncFailedLabel.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get syncFailedLabel;

  /// No description provided for @syncFailureDetails.
  ///
  /// In en, this message translates to:
  /// **'Failure details'**
  String get syncFailureDetails;

  /// No description provided for @syncRunNow.
  ///
  /// In en, this message translates to:
  /// **'Run now'**
  String get syncRunNow;

  /// No description provided for @syncHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get syncHistory;

  /// No description provided for @panelAdd.
  ///
  /// In en, this message translates to:
  /// **'Add panel'**
  String get panelAdd;

  /// No description provided for @panelClose.
  ///
  /// In en, this message translates to:
  /// **'Close panel'**
  String get panelClose;

  /// No description provided for @panelNumber.
  ///
  /// In en, this message translates to:
  /// **'Panel {number}'**
  String panelNumber(int number);

  /// No description provided for @targetPanels.
  ///
  /// In en, this message translates to:
  /// **'Target panels'**
  String get targetPanels;

  /// No description provided for @targetSourcePanel.
  ///
  /// In en, this message translates to:
  /// **'Source panel'**
  String get targetSourcePanel;

  /// No description provided for @targetOperationSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get targetOperationSync;

  /// No description provided for @targetSelectedSummary.
  ///
  /// In en, this message translates to:
  /// **'{selected} of {total} selected'**
  String targetSelectedSummary(int selected, int total);

  /// No description provided for @targetSameLocation.
  ///
  /// In en, this message translates to:
  /// **'Same location as the source panel'**
  String get targetSameLocation;

  /// No description provided for @targetConnectionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Connection is unavailable'**
  String get targetConnectionUnavailable;

  /// No description provided for @targetLocalPanelRequired.
  ///
  /// In en, this message translates to:
  /// **'Select a local destination panel for compression'**
  String get targetLocalPanelRequired;

  /// No description provided for @targetContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get targetContinue;

  /// No description provided for @multiTransferResultTitle.
  ///
  /// In en, this message translates to:
  /// **'Transfer results'**
  String get multiTransferResultTitle;

  /// No description provided for @multiTransferSuccess.
  ///
  /// In en, this message translates to:
  /// **'Transfer completed for {count} target panels'**
  String multiTransferSuccess(int count);

  /// No description provided for @multiTransferPartial.
  ///
  /// In en, this message translates to:
  /// **'{successful} of {total} target panels completed successfully'**
  String multiTransferPartial(int successful, int total);

  /// No description provided for @multiTransferCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get multiTransferCompleted;

  /// No description provided for @multiTransferFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get multiTransferFailed;

  /// No description provided for @multiTransferCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get multiTransferCancelled;

  /// No description provided for @multiTransferSkipped.
  ///
  /// In en, this message translates to:
  /// **'Not started'**
  String get multiTransferSkipped;

  /// No description provided for @multiTransferSourcePreserved.
  ///
  /// In en, this message translates to:
  /// **'The source was preserved because not every target completed successfully.'**
  String get multiTransferSourcePreserved;

  /// No description provided for @multiArchiveResultTitle.
  ///
  /// In en, this message translates to:
  /// **'Compression results'**
  String get multiArchiveResultTitle;

  /// No description provided for @multiArchiveSuccess.
  ///
  /// In en, this message translates to:
  /// **'Archive created in {count} target panels'**
  String multiArchiveSuccess(int count);

  /// No description provided for @archiveLocalSourceRequired.
  ///
  /// In en, this message translates to:
  /// **'Compression currently supports files from local panels only.'**
  String get archiveLocalSourceRequired;

  /// No description provided for @multiSyncResultTitle.
  ///
  /// In en, this message translates to:
  /// **'Synchronization results'**
  String get multiSyncResultTitle;

  /// No description provided for @multiSyncSummary.
  ///
  /// In en, this message translates to:
  /// **'{successful} of {total} target panels completed successfully'**
  String multiSyncSummary(int successful, int total);

  /// No description provided for @multiSyncCompleted.
  ///
  /// In en, this message translates to:
  /// **'Synchronization completed'**
  String get multiSyncCompleted;

  /// No description provided for @multiSyncNoChanges.
  ///
  /// In en, this message translates to:
  /// **'Already up to date'**
  String get multiSyncNoChanges;

  /// No description provided for @multiSyncFailed.
  ///
  /// In en, this message translates to:
  /// **'Synchronization failed'**
  String get multiSyncFailed;

  /// No description provided for @multiSyncCancelled.
  ///
  /// In en, this message translates to:
  /// **'Synchronization cancelled'**
  String get multiSyncCancelled;

  /// No description provided for @multiSyncSkipped.
  ///
  /// In en, this message translates to:
  /// **'Not started'**
  String get multiSyncSkipped;

  /// No description provided for @itemIconChangeAction.
  ///
  /// In en, this message translates to:
  /// **'Change icon'**
  String get itemIconChangeAction;

  /// No description provided for @itemIconSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search icons'**
  String get itemIconSearchHint;

  /// No description provided for @itemIconNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No matching icon'**
  String get itemIconNoMatch;

  /// No description provided for @itemIconReset.
  ///
  /// In en, this message translates to:
  /// **'Restore default'**
  String get itemIconReset;

  /// No description provided for @itemIconColor.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get itemIconColor;

  /// No description provided for @itemIconDefaultColor.
  ///
  /// In en, this message translates to:
  /// **'Default colour'**
  String get itemIconDefaultColor;

  /// No description provided for @fontsSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Fonts'**
  String get fontsSectionTitle;

  /// No description provided for @fontMenuLabel.
  ///
  /// In en, this message translates to:
  /// **'Menus'**
  String get fontMenuLabel;

  /// No description provided for @fontPanelLabel.
  ///
  /// In en, this message translates to:
  /// **'File lists'**
  String get fontPanelLabel;

  /// No description provided for @fontMenuPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Menu font'**
  String get fontMenuPickerTitle;

  /// No description provided for @fontPanelPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'File list font'**
  String get fontPanelPickerTitle;

  /// No description provided for @fontSystemDefault.
  ///
  /// In en, this message translates to:
  /// **'System font'**
  String get fontSystemDefault;

  /// No description provided for @fontSameAsMenu.
  ///
  /// In en, this message translates to:
  /// **'Same as menus'**
  String get fontSameAsMenu;

  /// No description provided for @fontSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search fonts'**
  String get fontSearchHint;

  /// No description provided for @fontListUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Installed fonts could not be read'**
  String get fontListUnavailable;

  /// No description provided for @fontNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No matching font'**
  String get fontNoMatch;

  /// No description provided for @fontSizeLabel.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get fontSizeLabel;

  /// No description provided for @progressPercent.
  ///
  /// In en, this message translates to:
  /// **'{value}%'**
  String progressPercent(String value);

  /// No description provided for @progressPhasePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing'**
  String get progressPhasePreparing;

  /// No description provided for @progressPhaseTransferring.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get progressPhaseTransferring;

  /// No description provided for @progressPhaseFinishing.
  ///
  /// In en, this message translates to:
  /// **'Finishing'**
  String get progressPhaseFinishing;

  /// No description provided for @progressPhaseVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying'**
  String get progressPhaseVerifying;

  /// No description provided for @progressTimeAbout.
  ///
  /// In en, this message translates to:
  /// **'about {time}'**
  String progressTimeAbout(String time);

  /// No description provided for @progressTimeUnknown.
  ///
  /// In en, this message translates to:
  /// **'time unknown'**
  String get progressTimeUnknown;

  /// No description provided for @progressTimeCalculating.
  ///
  /// In en, this message translates to:
  /// **'estimating time…'**
  String get progressTimeCalculating;

  /// No description provided for @progressDurationHours.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String progressDurationHours(String hours, String minutes);

  /// No description provided for @progressDurationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min {seconds} s'**
  String progressDurationMinutes(String minutes, String seconds);

  /// No description provided for @progressDurationSeconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String progressDurationSeconds(String seconds);

  /// No description provided for @progressPaused.
  ///
  /// In en, this message translates to:
  /// **'paused'**
  String get progressPaused;

  /// No description provided for @progressFiles.
  ///
  /// In en, this message translates to:
  /// **'{done}/{total} files'**
  String progressFiles(String done, String total);

  /// No description provided for @progressScanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning contents'**
  String get progressScanning;

  /// No description provided for @progressScanned.
  ///
  /// In en, this message translates to:
  /// **'{count} files, {size} found'**
  String progressScanned(String count, String size);

  /// No description provided for @progressDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get progressDone;

  /// No description provided for @progressFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get progressFailed;

  /// No description provided for @progressCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get progressCancelled;

  /// No description provided for @progressPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get progressPause;

  /// No description provided for @progressResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get progressResume;

  /// No description provided for @progressMinimize.
  ///
  /// In en, this message translates to:
  /// **'Move to background'**
  String get progressMinimize;

  /// No description provided for @progressRetryAsAdmin.
  ///
  /// In en, this message translates to:
  /// **'Retry as administrator'**
  String get progressRetryAsAdmin;

  /// No description provided for @progressInaccessible.
  ///
  /// In en, this message translates to:
  /// **'Inaccessible paths: {paths}'**
  String progressInaccessible(String paths);

  /// No description provided for @progressZipping.
  ///
  /// In en, this message translates to:
  /// **'Compressing {done}/{total} items…'**
  String progressZipping(String done, String total);

  /// No description provided for @progressUnzipping.
  ///
  /// In en, this message translates to:
  /// **'Extracting {count} items…'**
  String progressUnzipping(String count);

  /// No description provided for @progressSyncing.
  ///
  /// In en, this message translates to:
  /// **'Synchronizing…'**
  String get progressSyncing;

  /// No description provided for @progressReading.
  ///
  /// In en, this message translates to:
  /// **'Reading…'**
  String get progressReading;

  /// No description provided for @progressWriting.
  ///
  /// In en, this message translates to:
  /// **'Writing…'**
  String get progressWriting;

  /// No description provided for @progressRestore.
  ///
  /// In en, this message translates to:
  /// **'Show the panel'**
  String get progressRestore;

  /// No description provided for @assistantTitle.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get assistantTitle;

  /// No description provided for @assistantInputHint.
  ///
  /// In en, this message translates to:
  /// **'What should I do? E.g. copy the report on the Desktop to Documents'**
  String get assistantInputHint;

  /// No description provided for @assistantSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get assistantSend;

  /// No description provided for @assistantThinking.
  ///
  /// In en, this message translates to:
  /// **'Thinking…'**
  String get assistantThinking;

  /// No description provided for @assistantClear.
  ///
  /// In en, this message translates to:
  /// **'Clear the conversation'**
  String get assistantClear;

  /// No description provided for @assistantClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get assistantClose;

  /// No description provided for @assistantEmpty.
  ///
  /// In en, this message translates to:
  /// **'Ask for file tasks in your own words. Every operation is shown to you first; nothing runs until you approve it.'**
  String get assistantEmpty;

  /// No description provided for @assistantApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get assistantApprove;

  /// No description provided for @assistantDecline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get assistantDecline;

  /// No description provided for @assistantStatusRunning.
  ///
  /// In en, this message translates to:
  /// **'Running…'**
  String get assistantStatusRunning;

  /// No description provided for @assistantStatusDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get assistantStatusDone;

  /// No description provided for @assistantStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed: {error}'**
  String assistantStatusFailed(String error);

  /// No description provided for @assistantStatusDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined'**
  String get assistantStatusDeclined;

  /// No description provided for @assistantProposalCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get assistantProposalCopy;

  /// No description provided for @assistantProposalMove.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get assistantProposalMove;

  /// No description provided for @assistantProposalRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get assistantProposalRename;

  /// No description provided for @assistantProposalCreateFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get assistantProposalCreateFolder;

  /// No description provided for @assistantFieldSource.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get assistantFieldSource;

  /// No description provided for @assistantFieldTarget.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get assistantFieldTarget;

  /// No description provided for @assistantFieldNewName.
  ///
  /// In en, this message translates to:
  /// **'New name'**
  String get assistantFieldNewName;

  /// No description provided for @assistantFieldLocation.
  ///
  /// In en, this message translates to:
  /// **'In'**
  String get assistantFieldLocation;

  /// No description provided for @assistantKeepBothNote.
  ///
  /// In en, this message translates to:
  /// **'An item with the same name at the destination is kept; the new one gets a copy name.'**
  String get assistantKeepBothNote;

  /// No description provided for @assistantRefusalUnknownTool.
  ///
  /// In en, this message translates to:
  /// **'I cannot do this yet: {detail}'**
  String assistantRefusalUnknownTool(String detail);

  /// No description provided for @assistantRefusalMissingArgument.
  ///
  /// In en, this message translates to:
  /// **'Some information is missing ({detail}). Could you say it more precisely?'**
  String assistantRefusalMissingArgument(String detail);

  /// No description provided for @assistantRefusalNotFound.
  ///
  /// In en, this message translates to:
  /// **'Not found: {detail}'**
  String assistantRefusalNotFound(String detail);

  /// No description provided for @assistantRefusalNotAFolder.
  ///
  /// In en, this message translates to:
  /// **'The destination is not a folder: {detail}'**
  String assistantRefusalNotAFolder(String detail);

  /// No description provided for @assistantRefusalRemote.
  ///
  /// In en, this message translates to:
  /// **'I cannot reach remote addresses yet: {detail}. Open the destination in the other panel and name the folder.'**
  String assistantRefusalRemote(String detail);

  /// No description provided for @assistantRefusalMixedSources.
  ///
  /// In en, this message translates to:
  /// **'Items from different places cannot be handled in one operation.'**
  String get assistantRefusalMixedSources;

  /// No description provided for @assistantRefusalAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'This name is already taken: {detail}'**
  String assistantRefusalAlreadyExists(String detail);

  /// No description provided for @assistantRefusalInvalidName.
  ///
  /// In en, this message translates to:
  /// **'Not a valid name: {detail}'**
  String assistantRefusalInvalidName(String detail);

  /// No description provided for @assistantErrorModelMissing.
  ///
  /// In en, this message translates to:
  /// **'The model was not found. Choose one under Settings → Assistant.'**
  String get assistantErrorModelMissing;

  /// No description provided for @assistantErrorServerMissing.
  ///
  /// In en, this message translates to:
  /// **'llama-server was not found. Choose it under Settings → Assistant.'**
  String get assistantErrorServerMissing;

  /// No description provided for @assistantErrorStartFailed.
  ///
  /// In en, this message translates to:
  /// **'The model could not be started. The log has the details.'**
  String get assistantErrorStartFailed;

  /// No description provided for @assistantErrorTimeout.
  ///
  /// In en, this message translates to:
  /// **'The model did not answer in time.'**
  String get assistantErrorTimeout;

  /// No description provided for @assistantErrorCancelled.
  ///
  /// In en, this message translates to:
  /// **'Stopped.'**
  String get assistantErrorCancelled;

  /// No description provided for @assistantStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get assistantStop;

  /// No description provided for @assistantErrorServer.
  ///
  /// In en, this message translates to:
  /// **'Talking to the model failed. The log has the details.'**
  String get assistantErrorServer;

  /// No description provided for @assistantErrorUnreachable.
  ///
  /// In en, this message translates to:
  /// **'The model service could not be reached. Check that Ollama or LM Studio is running, or your connection for a service on the internet, and try again.'**
  String get assistantErrorUnreachable;

  /// No description provided for @assistantErrorModelRemoved.
  ///
  /// In en, this message translates to:
  /// **'The chosen model can no longer be found. Choose another one under Settings → Assistant.'**
  String get assistantErrorModelRemoved;

  /// No description provided for @assistantErrorTooLong.
  ///
  /// In en, this message translates to:
  /// **'The conversation is too long for this model. Clear it and ask again.'**
  String get assistantErrorTooLong;

  /// No description provided for @assistantErrorEmpty.
  ///
  /// In en, this message translates to:
  /// **'The model gave an empty answer. Ask again in other words, or choose another model.'**
  String get assistantErrorEmpty;

  /// No description provided for @assistantSourceModel.
  ///
  /// In en, this message translates to:
  /// **'Model that answers'**
  String get assistantSourceModel;

  /// No description provided for @assistantSourceOwn.
  ///
  /// In en, this message translates to:
  /// **'The app\'s own model'**
  String get assistantSourceOwn;

  /// No description provided for @assistantSourceNoTools.
  ///
  /// In en, this message translates to:
  /// **'cannot use tools'**
  String get assistantSourceNoTools;

  /// No description provided for @assistantSourceCloud.
  ///
  /// In en, this message translates to:
  /// **'runs on the internet'**
  String get assistantSourceCloud;

  /// No description provided for @assistantSourceNone.
  ///
  /// In en, this message translates to:
  /// **'No model chosen'**
  String get assistantSourceNone;

  /// No description provided for @assistantSourceOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get assistantSourceOpen;

  /// No description provided for @assistantSourceOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening {service}…'**
  String assistantSourceOpening(String service);

  /// No description provided for @assistantSourceNotOpened.
  ///
  /// In en, this message translates to:
  /// **'{service} did not answer. Open it yourself and refresh the list.'**
  String assistantSourceNotOpened(String service);

  /// No description provided for @assistantSourceInstalled.
  ///
  /// In en, this message translates to:
  /// **'{service} is installed but closed.'**
  String assistantSourceInstalled(String service);

  /// No description provided for @assistantSourceLmStudioServerOff.
  ///
  /// In en, this message translates to:
  /// **'LM Studio is installed but its server is off. Start it in the Developer tab.'**
  String get assistantSourceLmStudioServerOff;

  /// No description provided for @assistantSourceGuide.
  ///
  /// In en, this message translates to:
  /// **'The assistant needs a model. Any one of these will do:\n• Ollama (ollama.com): install it, then download a model, such as qwen3.5:4b.\n• LM Studio (lmstudio.ai): install it, download a model and start its server.\n• Claude or an OpenAI-compatible service: add its address and key.\nThe first two run on this computer; the last one sends what you write to the internet.'**
  String get assistantSourceGuide;

  /// No description provided for @assistantSourceRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh the list'**
  String get assistantSourceRefresh;

  /// No description provided for @assistantSourceLooking.
  ///
  /// In en, this message translates to:
  /// **'Looking for {service}…'**
  String assistantSourceLooking(String service);

  /// No description provided for @assistantSourceFound.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{{service} is running but has no models.} =1{{service}: found 1 model.} other{{service}: found {count} models.}}'**
  String assistantSourceFound(String service, int count);

  /// No description provided for @assistantSourceClosed.
  ///
  /// In en, this message translates to:
  /// **'{service} is closed or not installed.'**
  String assistantSourceClosed(String service);

  /// No description provided for @assistantErrorContextTooSmall.
  ///
  /// In en, this message translates to:
  /// **'LM Studio loaded the model with a small context. Unload it there and ask again; the assistant then loads it with the right setting.'**
  String get assistantErrorContextTooSmall;

  /// No description provided for @assistantSourceLmStudioClosed.
  ///
  /// In en, this message translates to:
  /// **'LM Studio could not be reached. If it is installed, start its server in the Developer tab.'**
  String get assistantSourceLmStudioClosed;

  /// No description provided for @assistantSourceNeedsKey.
  ///
  /// In en, this message translates to:
  /// **'{service} asks for a key, which is not supported yet.'**
  String assistantSourceNeedsKey(String service);

  /// No description provided for @assistantSourceUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{service} gave an unexpected answer. It may be an old version; update it and try again.'**
  String assistantSourceUnsupported(String service);

  /// No description provided for @assistantErrorRefused.
  ///
  /// In en, this message translates to:
  /// **'The model declined this request because of its safety rules. Ask in other words or choose another model.'**
  String get assistantErrorRefused;

  /// No description provided for @assistantErrorKeyRejected.
  ///
  /// In en, this message translates to:
  /// **'The service did not accept the key. Check it or create a new one.'**
  String get assistantErrorKeyRejected;

  /// No description provided for @assistantErrorOutOfCredit.
  ///
  /// In en, this message translates to:
  /// **'Your account at the service has no credit left.'**
  String get assistantErrorOutOfCredit;

  /// No description provided for @assistantErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'The service\'s usage limit was reached. Try again later.'**
  String get assistantErrorRateLimited;

  /// No description provided for @assistantErrorRateLimitedWait.
  ///
  /// In en, this message translates to:
  /// **'The service\'s usage limit was reached. Try again in {seconds} seconds.'**
  String assistantErrorRateLimitedWait(int seconds);

  /// No description provided for @assistantSourceGone.
  ///
  /// In en, this message translates to:
  /// **'Deleted service'**
  String get assistantSourceGone;

  /// No description provided for @assistantPlaceHere.
  ///
  /// In en, this message translates to:
  /// **'on this computer'**
  String get assistantPlaceHere;

  /// No description provided for @assistantPlaceNetwork.
  ///
  /// In en, this message translates to:
  /// **'on the local network'**
  String get assistantPlaceNetwork;

  /// No description provided for @assistantPlaceInternet.
  ///
  /// In en, this message translates to:
  /// **'internet'**
  String get assistantPlaceInternet;

  /// No description provided for @assistantDataTitle.
  ///
  /// In en, this message translates to:
  /// **'Send data to {name}?'**
  String assistantDataTitle(String name);

  /// No description provided for @assistantDataSent.
  ///
  /// In en, this message translates to:
  /// **'With this model, your questions, the errors you ask about and the earlier messages of this conversation go to {host}. If you also allow actions, the paths of open folders and the names of saved jobs and connections may go there too. Your connection passwords are not sent.'**
  String assistantDataSent(String host);

  /// No description provided for @assistantDataTerms.
  ///
  /// In en, this message translates to:
  /// **'Free services may store what you write or use it for training. Read the service\'s terms first.'**
  String get assistantDataTerms;

  /// No description provided for @assistantDataActions.
  ///
  /// In en, this message translates to:
  /// **'This does not let it act on your computer; that is asked separately when needed.'**
  String get assistantDataActions;

  /// No description provided for @assistantDataAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get assistantDataAllow;

  /// No description provided for @assistantPermissionData.
  ///
  /// In en, this message translates to:
  /// **'{name}: send data'**
  String assistantPermissionData(String name);

  /// No description provided for @assistantPermissionDataHint.
  ///
  /// In en, this message translates to:
  /// **'While off, nothing is sent to this service.'**
  String get assistantPermissionDataHint;

  /// No description provided for @assistantPermissionActions.
  ///
  /// In en, this message translates to:
  /// **'{name}: scans and actions on this computer'**
  String assistantPermissionActions(String name);

  /// No description provided for @assistantPermissionActionsHint.
  ///
  /// In en, this message translates to:
  /// **'While on, it can scan and propose actions; every action still waits for your approval.'**
  String get assistantPermissionActionsHint;

  /// No description provided for @assistantActionsAsk.
  ///
  /// In en, this message translates to:
  /// **'For your question, {name} may scan this computer, look at lists and propose actions. What it finds may go to the service. Do you allow this? Every action still waits for your approval.'**
  String assistantActionsAsk(String name);

  /// No description provided for @assistantActionsOnce.
  ///
  /// In en, this message translates to:
  /// **'Only this time'**
  String get assistantActionsOnce;

  /// No description provided for @assistantActionsAlways.
  ///
  /// In en, this message translates to:
  /// **'Always for this service'**
  String get assistantActionsAlways;

  /// No description provided for @assistantActionsNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get assistantActionsNo;

  /// No description provided for @assistantActionsOnceGiven.
  ///
  /// In en, this message translates to:
  /// **'You allowed {name} to scan and act for this question only.'**
  String assistantActionsOnceGiven(String name);

  /// No description provided for @assistantActionsAlwaysGiven.
  ///
  /// In en, this message translates to:
  /// **'You allowed {name} to scan and act. You can take this back under Settings → Assistant.'**
  String assistantActionsAlwaysGiven(String name);

  /// No description provided for @assistantActionsNotGiven.
  ///
  /// In en, this message translates to:
  /// **'You did not allow {name}; it only answers with text in this conversation.'**
  String assistantActionsNotGiven(String name);

  /// No description provided for @assistantErrorDataNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Sending data to this service is not allowed. You can allow it under Settings → Assistant.'**
  String get assistantErrorDataNotAllowed;

  /// No description provided for @assistantErrorActionsNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'This service may not scan or act on this computer; nothing was done.'**
  String get assistantErrorActionsNotAllowed;

  /// No description provided for @assistantServicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Claude and OpenAI-compatible services'**
  String get assistantServicesTitle;

  /// No description provided for @assistantServicesHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the address and key and try the connection. Then choose it in the list above.'**
  String get assistantServicesHint;

  /// No description provided for @assistantServiceAdd.
  ///
  /// In en, this message translates to:
  /// **'Add a service'**
  String get assistantServiceAdd;

  /// No description provided for @assistantServiceEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit the service'**
  String get assistantServiceEdit;

  /// No description provided for @assistantServiceRemove.
  ///
  /// In en, this message translates to:
  /// **'Delete the service'**
  String get assistantServiceRemove;

  /// No description provided for @assistantServiceRemoveAsk.
  ///
  /// In en, this message translates to:
  /// **'Delete {name} and its saved key?'**
  String assistantServiceRemoveAsk(String name);

  /// No description provided for @assistantServiceToolsYes.
  ///
  /// In en, this message translates to:
  /// **'can call tools'**
  String get assistantServiceToolsYes;

  /// No description provided for @assistantServiceToolsNo.
  ///
  /// In en, this message translates to:
  /// **'chat only'**
  String get assistantServiceToolsNo;

  /// No description provided for @assistantServiceNotTried.
  ///
  /// In en, this message translates to:
  /// **'not tried'**
  String get assistantServiceNotTried;

  /// No description provided for @assistantServiceTemplate.
  ///
  /// In en, this message translates to:
  /// **'Template'**
  String get assistantServiceTemplate;

  /// No description provided for @assistantServiceTemplateOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get assistantServiceTemplateOther;

  /// No description provided for @assistantServiceName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get assistantServiceName;

  /// No description provided for @assistantServiceAddress.
  ///
  /// In en, this message translates to:
  /// **'Address (URL)'**
  String get assistantServiceAddress;

  /// No description provided for @assistantServiceAddressUsed.
  ///
  /// In en, this message translates to:
  /// **'Address used: {address}'**
  String assistantServiceAddressUsed(String address);

  /// No description provided for @assistantServiceAddressInvalid.
  ///
  /// In en, this message translates to:
  /// **'This is not an https address.'**
  String get assistantServiceAddressInvalid;

  /// No description provided for @assistantServiceAddressSecret.
  ///
  /// In en, this message translates to:
  /// **'The address cannot contain a user name, a key or anything after a question mark. Enter the key in its own field.'**
  String get assistantServiceAddressSecret;

  /// No description provided for @assistantServiceAddressPlain.
  ///
  /// In en, this message translates to:
  /// **'An address on the internet must start with https.'**
  String get assistantServiceAddressPlain;

  /// No description provided for @assistantServiceKey.
  ///
  /// In en, this message translates to:
  /// **'API key (if needed)'**
  String get assistantServiceKey;

  /// No description provided for @assistantServiceKeyKept.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to keep a saved key; it is deleted if the address moves to another server.'**
  String get assistantServiceKeyKept;

  /// No description provided for @assistantServiceKeyInvalid.
  ///
  /// In en, this message translates to:
  /// **'The key contains a space or an invalid character.'**
  String get assistantServiceKeyInvalid;

  /// No description provided for @assistantServiceKeyPlain.
  ///
  /// In en, this message translates to:
  /// **'A key is not sent to an unencrypted address. Use https or leave the key empty.'**
  String get assistantServiceKeyPlain;

  /// No description provided for @assistantServiceKeyPage.
  ///
  /// In en, this message translates to:
  /// **'Open the key page'**
  String get assistantServiceKeyPage;

  /// No description provided for @assistantServiceKeySession.
  ///
  /// In en, this message translates to:
  /// **'The keychain is not available. The key is only used until the app closes.'**
  String get assistantServiceKeySession;

  /// No description provided for @assistantServiceModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get assistantServiceModel;

  /// No description provided for @assistantServiceModelHint.
  ///
  /// In en, this message translates to:
  /// **'Pick from the list or type its name.'**
  String get assistantServiceModelHint;

  /// No description provided for @assistantServiceGetModels.
  ///
  /// In en, this message translates to:
  /// **'Get the models'**
  String get assistantServiceGetModels;

  /// No description provided for @assistantServiceModelsFound.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Found 1 model.} other{Found {count} models.}}'**
  String assistantServiceModelsFound(int count);

  /// No description provided for @assistantServiceNoPrices.
  ///
  /// In en, this message translates to:
  /// **'The service gives no price information.'**
  String get assistantServiceNoPrices;

  /// No description provided for @assistantServiceNoList.
  ///
  /// In en, this message translates to:
  /// **'The service gives no list of models. Type the model\'s name.'**
  String get assistantServiceNoList;

  /// No description provided for @assistantServiceFreeOnly.
  ///
  /// In en, this message translates to:
  /// **'Free only'**
  String get assistantServiceFreeOnly;

  /// No description provided for @assistantServiceTry.
  ///
  /// In en, this message translates to:
  /// **'Try the connection (uses a few hundred tokens)'**
  String get assistantServiceTry;

  /// No description provided for @assistantServiceAsking.
  ///
  /// In en, this message translates to:
  /// **'Asking the service…'**
  String get assistantServiceAsking;

  /// No description provided for @assistantServiceWorks.
  ///
  /// In en, this message translates to:
  /// **'It works. The model can call tools.'**
  String get assistantServiceWorks;

  /// No description provided for @assistantServiceWorksNoTools.
  ///
  /// In en, this message translates to:
  /// **'It answers but did not call a tool; it can only be used for chat.'**
  String get assistantServiceWorksNoTools;

  /// No description provided for @assistantServiceUnreachable.
  ///
  /// In en, this message translates to:
  /// **'No secure connection to the service. Check the address and your internet connection.'**
  String get assistantServiceUnreachable;

  /// No description provided for @assistantServiceNotFound.
  ///
  /// In en, this message translates to:
  /// **'The service did not find this model or address.'**
  String get assistantServiceNotFound;

  /// No description provided for @assistantSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Assistant (experimental)'**
  String get assistantSettingsTitle;

  /// No description provided for @assistantSettingsEnable.
  ///
  /// In en, this message translates to:
  /// **'Show the assistant'**
  String get assistantSettingsEnable;

  /// No description provided for @assistantSettingsEnableHint.
  ///
  /// In en, this message translates to:
  /// **'A model on this computer sends nothing anywhere. A service on the internet needs your permission first.'**
  String get assistantSettingsEnableHint;

  /// No description provided for @assistantSettingsModel.
  ///
  /// In en, this message translates to:
  /// **'Model file'**
  String get assistantSettingsModel;

  /// No description provided for @assistantSettingsServer.
  ///
  /// In en, this message translates to:
  /// **'llama-server program'**
  String get assistantSettingsServer;

  /// No description provided for @assistantSettingsDefault.
  ///
  /// In en, this message translates to:
  /// **'Default location'**
  String get assistantSettingsDefault;

  /// No description provided for @assistantSettingsAuto.
  ///
  /// In en, this message translates to:
  /// **'Found automatically'**
  String get assistantSettingsAuto;

  /// No description provided for @assistantSettingsChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get assistantSettingsChoose;

  /// No description provided for @assistantSettingsReset.
  ///
  /// In en, this message translates to:
  /// **'Use the default'**
  String get assistantSettingsReset;

  /// No description provided for @assistantModelMissing.
  ///
  /// In en, this message translates to:
  /// **'The model is not on this computer yet ({size}).'**
  String assistantModelMissing(String size);

  /// No description provided for @assistantModelReady.
  ///
  /// In en, this message translates to:
  /// **'The model is ready.'**
  String get assistantModelReady;

  /// No description provided for @assistantModelChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the model…'**
  String get assistantModelChecking;

  /// No description provided for @assistantModelDownload.
  ///
  /// In en, this message translates to:
  /// **'Download the model'**
  String get assistantModelDownload;

  /// No description provided for @assistantModelRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get assistantModelRetry;

  /// No description provided for @assistantModelCancel.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get assistantModelCancel;

  /// No description provided for @assistantModelDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading the model: {done} of {total}'**
  String assistantModelDownloading(String done, String total);

  /// No description provided for @assistantModelResumeNote.
  ///
  /// In en, this message translates to:
  /// **'A stopped download continues where it stopped.'**
  String get assistantModelResumeNote;

  /// No description provided for @assistantModelFailedNetwork.
  ///
  /// In en, this message translates to:
  /// **'The download failed; check the connection and try again. It continues where it stopped.'**
  String get assistantModelFailedNetwork;

  /// No description provided for @assistantModelFailedIntegrity.
  ///
  /// In en, this message translates to:
  /// **'The downloaded file was damaged and was deleted. Try again.'**
  String get assistantModelFailedIntegrity;

  /// No description provided for @assistantModelFailedStorage.
  ///
  /// In en, this message translates to:
  /// **'The model could not be saved. Is there enough free space?'**
  String get assistantModelFailedStorage;

  /// No description provided for @assistantOfferTitle.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get assistantOfferTitle;

  /// No description provided for @assistantOfferBody.
  ///
  /// In en, this message translates to:
  /// **'Fir File Manager has an assistant you can ask for file work in your own words. It shows you every action first.\n\nYou choose a model for it: one from Ollama or LM Studio on this computer, or a service you enter a key for. The app downloads nothing and sends nothing to the internet by itself.\n\nIf you decline, the app works without the assistant. You can switch it on later under Settings → Assistant.'**
  String get assistantOfferBody;

  /// No description provided for @assistantOfferOpen.
  ///
  /// In en, this message translates to:
  /// **'Open the assistant'**
  String get assistantOfferOpen;

  /// No description provided for @assistantOfferSkip.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get assistantOfferSkip;

  /// No description provided for @assistantSettingsModelFolder.
  ///
  /// In en, this message translates to:
  /// **'Download folder'**
  String get assistantSettingsModelFolder;

  /// No description provided for @assistantSettingsAppFolder.
  ///
  /// In en, this message translates to:
  /// **'The app\'s own folder'**
  String get assistantSettingsAppFolder;

  /// No description provided for @assistantSettingsFolderNote.
  ///
  /// In en, this message translates to:
  /// **'A model already downloaded stays where it is; move it into the new folder or download it again.'**
  String get assistantSettingsFolderNote;

  /// No description provided for @assistantAsk.
  ///
  /// In en, this message translates to:
  /// **'Ask the assistant'**
  String get assistantAsk;

  /// No description provided for @assistantExplainCaption.
  ///
  /// In en, this message translates to:
  /// **'What does this error mean?'**
  String get assistantExplainCaption;

  /// No description provided for @assistantRefusalInvalidSchedule.
  ///
  /// In en, this message translates to:
  /// **'I could not use this time: {detail}. Could you give the time as HH:MM and the day or date clearly?'**
  String assistantRefusalInvalidSchedule(String detail);

  /// No description provided for @assistantRefusalJobNotFound.
  ///
  /// In en, this message translates to:
  /// **'No saved job has this name: {detail}'**
  String assistantRefusalJobNotFound(String detail);

  /// No description provided for @assistantRefusalJobNameTaken.
  ///
  /// In en, this message translates to:
  /// **'A saved job already has this name: {detail}'**
  String assistantRefusalJobNameTaken(String detail);

  /// No description provided for @assistantRefusalSameFolder.
  ///
  /// In en, this message translates to:
  /// **'The destination is the source folder or inside it: {detail}'**
  String assistantRefusalSameFolder(String detail);

  /// No description provided for @assistantProposalSaveJob.
  ///
  /// In en, this message translates to:
  /// **'Save a job'**
  String get assistantProposalSaveJob;

  /// No description provided for @assistantProposalRunJob.
  ///
  /// In en, this message translates to:
  /// **'Run a saved job'**
  String get assistantProposalRunJob;

  /// No description provided for @assistantFieldName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get assistantFieldName;

  /// No description provided for @assistantFieldSchedule.
  ///
  /// In en, this message translates to:
  /// **'When'**
  String get assistantFieldSchedule;

  /// No description provided for @assistantScheduleManual.
  ///
  /// In en, this message translates to:
  /// **'By hand, when you run it'**
  String get assistantScheduleManual;

  /// No description provided for @assistantScheduleDaily.
  ///
  /// In en, this message translates to:
  /// **'Every day at {time}'**
  String assistantScheduleDaily(String time);

  /// No description provided for @assistantScheduleWeekly.
  ///
  /// In en, this message translates to:
  /// **'Every {days} at {time}'**
  String assistantScheduleWeekly(String days, String time);

  /// No description provided for @assistantScheduleOnce.
  ///
  /// In en, this message translates to:
  /// **'Once, {date}'**
  String assistantScheduleOnce(String date);

  /// No description provided for @assistantSaveJobNote.
  ///
  /// In en, this message translates to:
  /// **'New and changed files are copied to the destination; nothing is deleted there. A scheduled job also runs while the app is closed.'**
  String get assistantSaveJobNote;

  /// No description provided for @assistantJobsTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved jobs'**
  String get assistantJobsTitle;

  /// No description provided for @assistantJobsEmpty.
  ///
  /// In en, this message translates to:
  /// **'There are no saved jobs yet.'**
  String get assistantJobsEmpty;

  /// No description provided for @assistantJobNext.
  ///
  /// In en, this message translates to:
  /// **'Next run: {date}'**
  String assistantJobNext(String date);

  /// No description provided for @assistantJobLast.
  ///
  /// In en, this message translates to:
  /// **'Last run: {date}, {outcome}'**
  String assistantJobLast(String date, String outcome);

  /// No description provided for @assistantReportTitle.
  ///
  /// In en, this message translates to:
  /// **'Report: {name}'**
  String assistantReportTitle(String name);

  /// No description provided for @assistantReportNone.
  ///
  /// In en, this message translates to:
  /// **'This job has not run yet.'**
  String get assistantReportNone;

  /// No description provided for @assistantReportNoneAny.
  ///
  /// In en, this message translates to:
  /// **'No saved job has run yet.'**
  String get assistantReportNoneAny;

  /// No description provided for @assistantOutcomeSuccess.
  ///
  /// In en, this message translates to:
  /// **'completed'**
  String get assistantOutcomeSuccess;

  /// No description provided for @assistantOutcomePartial.
  ///
  /// In en, this message translates to:
  /// **'completed with errors'**
  String get assistantOutcomePartial;

  /// No description provided for @assistantOutcomeFailed.
  ///
  /// In en, this message translates to:
  /// **'failed'**
  String get assistantOutcomeFailed;

  /// No description provided for @assistantOutcomeCancelled.
  ///
  /// In en, this message translates to:
  /// **'cancelled'**
  String get assistantOutcomeCancelled;

  /// No description provided for @assistantReportCounts.
  ///
  /// In en, this message translates to:
  /// **'{scanned} files checked, {created} new, {updated} updated, {failed} failed'**
  String assistantReportCounts(
    String scanned,
    String created,
    String updated,
    String failed,
  );

  /// No description provided for @assistantReportTransfer.
  ///
  /// In en, this message translates to:
  /// **'{size} copied in {duration}'**
  String assistantReportTransfer(String size, String duration);

  /// No description provided for @assistantReportMoreFailures.
  ///
  /// In en, this message translates to:
  /// **'and {count} more'**
  String assistantReportMoreFailures(String count);

  /// No description provided for @assistantMakeJob.
  ///
  /// In en, this message translates to:
  /// **'Save as a job'**
  String get assistantMakeJob;

  /// No description provided for @assistantMakeJobDraft.
  ///
  /// In en, this message translates to:
  /// **'Create a saved job that synchronizes {source} into {destination} every day at 02:00'**
  String assistantMakeJobDraft(String source, String destination);

  /// No description provided for @assistantRefusalUnknownConnectionType.
  ///
  /// In en, this message translates to:
  /// **'I could not tell the connection type: {detail}. Is it SFTP, FTP, WebDAV, SMB or a cloud drive?'**
  String assistantRefusalUnknownConnectionType(String detail);

  /// No description provided for @assistantRefusalInvalidAddress.
  ///
  /// In en, this message translates to:
  /// **'This server address cannot be used: {detail}'**
  String assistantRefusalInvalidAddress(String detail);

  /// No description provided for @assistantRefusalInvalidPort.
  ///
  /// In en, this message translates to:
  /// **'The port must be a number from 1 to 65535: {detail}'**
  String assistantRefusalInvalidPort(String detail);

  /// No description provided for @assistantRefusalConnectionExists.
  ///
  /// In en, this message translates to:
  /// **'This connection is already saved: {detail}'**
  String assistantRefusalConnectionExists(String detail);

  /// No description provided for @assistantProposalConnection.
  ///
  /// In en, this message translates to:
  /// **'New connection'**
  String get assistantProposalConnection;

  /// No description provided for @assistantProposalScan.
  ///
  /// In en, this message translates to:
  /// **'Scan the local network'**
  String get assistantProposalScan;

  /// No description provided for @assistantScanNote.
  ///
  /// In en, this message translates to:
  /// **'Devices on this computer\'s network are tried on the file server ports (21, 22, 443, 445, 8080). It takes a few seconds.'**
  String get assistantScanNote;

  /// No description provided for @assistantFieldType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get assistantFieldType;

  /// No description provided for @assistantFieldAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get assistantFieldAddress;

  /// No description provided for @assistantFieldUser.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get assistantFieldUser;

  /// No description provided for @assistantFieldFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get assistantFieldFolder;

  /// No description provided for @assistantConnectionPasswordNote.
  ///
  /// In en, this message translates to:
  /// **'You type the password in the form that opens; the assistant never sees it.'**
  String get assistantConnectionPasswordNote;

  /// No description provided for @assistantConnectionCloudNote.
  ///
  /// In en, this message translates to:
  /// **'You sign in to your account in the browser; the assistant never sees it.'**
  String get assistantConnectionCloudNote;

  /// No description provided for @assistantOpenForm.
  ///
  /// In en, this message translates to:
  /// **'Open the form'**
  String get assistantOpenForm;

  /// No description provided for @assistantConnectionSaved.
  ///
  /// In en, this message translates to:
  /// **'Connection saved. Open it from the connections on the left.'**
  String get assistantConnectionSaved;

  /// No description provided for @assistantConnectionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved connections'**
  String get assistantConnectionsTitle;

  /// No description provided for @assistantConnectionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'There are no saved connections yet.'**
  String get assistantConnectionsEmpty;

  /// No description provided for @assistantScanTitle.
  ///
  /// In en, this message translates to:
  /// **'Found on the network'**
  String get assistantScanTitle;

  /// No description provided for @assistantScanEmpty.
  ///
  /// In en, this message translates to:
  /// **'No file server was found. Is the device on and on the same network?'**
  String get assistantScanEmpty;

  /// No description provided for @assistantScanPrepare.
  ///
  /// In en, this message translates to:
  /// **'Prepare'**
  String get assistantScanPrepare;

  /// No description provided for @assistantScanSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get assistantScanSaved;

  /// No description provided for @assistantScanWebHint.
  ///
  /// In en, this message translates to:
  /// **'Ports 443 and 8080 are open on any web server; it may not be WebDAV.'**
  String get assistantScanWebHint;

  /// No description provided for @assistantRefusalUnknownSetting.
  ///
  /// In en, this message translates to:
  /// **'The assistant cannot change this setting: {detail}. Open Settings for it.'**
  String assistantRefusalUnknownSetting(String detail);

  /// No description provided for @assistantRefusalInvalidSettingValue.
  ///
  /// In en, this message translates to:
  /// **'This setting cannot take this value: {detail}'**
  String assistantRefusalInvalidSettingValue(String detail);

  /// No description provided for @assistantRefusalSettingUnchanged.
  ///
  /// In en, this message translates to:
  /// **'The setting already has this value: {detail}'**
  String assistantRefusalSettingUnchanged(String detail);

  /// No description provided for @assistantProposalSetting.
  ///
  /// In en, this message translates to:
  /// **'Change a setting'**
  String get assistantProposalSetting;

  /// No description provided for @assistantFieldSetting.
  ///
  /// In en, this message translates to:
  /// **'Setting'**
  String get assistantFieldSetting;

  /// No description provided for @assistantFieldNow.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get assistantFieldNow;

  /// No description provided for @assistantFieldNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get assistantFieldNew;

  /// No description provided for @assistantSettingSinglePanel.
  ///
  /// In en, this message translates to:
  /// **'Single panel'**
  String get assistantSettingSinglePanel;

  /// No description provided for @assistantSettingShowHidden.
  ///
  /// In en, this message translates to:
  /// **'Show hidden files'**
  String get assistantSettingShowHidden;

  /// No description provided for @assistantSettingVerifyCopies.
  ///
  /// In en, this message translates to:
  /// **'Verify copies'**
  String get assistantSettingVerifyCopies;

  /// No description provided for @assistantSettingAnimationSounds.
  ///
  /// In en, this message translates to:
  /// **'Animation sounds'**
  String get assistantSettingAnimationSounds;

  /// No description provided for @assistantSettingMenuFontSize.
  ///
  /// In en, this message translates to:
  /// **'Menu font size'**
  String get assistantSettingMenuFontSize;

  /// No description provided for @assistantSettingPanelFontSize.
  ///
  /// In en, this message translates to:
  /// **'Panel font size'**
  String get assistantSettingPanelFontSize;

  /// No description provided for @assistantSettingSortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort files by'**
  String get assistantSettingSortBy;

  /// No description provided for @assistantSettingSortAscending.
  ///
  /// In en, this message translates to:
  /// **'Sort order'**
  String get assistantSettingSortAscending;

  /// No description provided for @assistantSettingDriveDisplay.
  ///
  /// In en, this message translates to:
  /// **'Drive buttons'**
  String get assistantSettingDriveDisplay;

  /// No description provided for @assistantSettingFilePartSize.
  ///
  /// In en, this message translates to:
  /// **'Split file part size (MB)'**
  String get assistantSettingFilePartSize;

  /// No description provided for @assistantValueOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get assistantValueOn;

  /// No description provided for @assistantValueOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get assistantValueOff;

  /// No description provided for @assistantValueAscending.
  ///
  /// In en, this message translates to:
  /// **'Ascending'**
  String get assistantValueAscending;

  /// No description provided for @assistantValueDescending.
  ///
  /// In en, this message translates to:
  /// **'Descending'**
  String get assistantValueDescending;

  /// No description provided for @assistantValueSortName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get assistantValueSortName;

  /// No description provided for @assistantValueSortDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get assistantValueSortDate;

  /// No description provided for @assistantValueSortSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get assistantValueSortSize;

  /// No description provided for @assistantValueSortType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get assistantValueSortType;

  /// No description provided for @assistantValueIconOnly.
  ///
  /// In en, this message translates to:
  /// **'Icon only'**
  String get assistantValueIconOnly;

  /// No description provided for @assistantValueLabelOnly.
  ///
  /// In en, this message translates to:
  /// **'Name only'**
  String get assistantValueLabelOnly;

  /// No description provided for @assistantValueIconAndLabel.
  ///
  /// In en, this message translates to:
  /// **'Icon and name'**
  String get assistantValueIconAndLabel;

  /// No description provided for @assistantValueSystemLanguage.
  ///
  /// In en, this message translates to:
  /// **'System language'**
  String get assistantValueSystemLanguage;

  /// No description provided for @assistantRefusalEmptySearch.
  ///
  /// In en, this message translates to:
  /// **'What should I look for? Give a name, a kind (photo, video, document…), a size or a date.'**
  String get assistantRefusalEmptySearch;

  /// No description provided for @assistantSearchTitle.
  ///
  /// In en, this message translates to:
  /// **'File search'**
  String get assistantSearchTitle;

  /// No description provided for @assistantAnalysisTitle.
  ///
  /// In en, this message translates to:
  /// **'Disk analysis'**
  String get assistantAnalysisTitle;

  /// No description provided for @assistantTaskScanned.
  ///
  /// In en, this message translates to:
  /// **'{count} files checked'**
  String assistantTaskScanned(String count);

  /// No description provided for @assistantTaskStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get assistantTaskStop;

  /// No description provided for @assistantSearchFound.
  ///
  /// In en, this message translates to:
  /// **'{count} files found'**
  String assistantSearchFound(String count);

  /// No description provided for @assistantSearchNone.
  ///
  /// In en, this message translates to:
  /// **'No file matches.'**
  String get assistantSearchNone;

  /// No description provided for @assistantSearchShowing.
  ///
  /// In en, this message translates to:
  /// **'Showing the newest {count}.'**
  String assistantSearchShowing(String count);

  /// No description provided for @assistantRevealHint.
  ///
  /// In en, this message translates to:
  /// **'Click a file to open its folder.'**
  String get assistantRevealHint;

  /// No description provided for @assistantGapUnreadable.
  ///
  /// In en, this message translates to:
  /// **'{count} items could not be read and were skipped.'**
  String assistantGapUnreadable(String count);

  /// No description provided for @assistantGapLimit.
  ///
  /// In en, this message translates to:
  /// **'The folder holds too many items; only part was checked.'**
  String get assistantGapLimit;

  /// No description provided for @assistantGapStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped; this is what was found until then.'**
  String get assistantGapStopped;

  /// No description provided for @assistantTaskFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not finish: {error}'**
  String assistantTaskFailed(String error);

  /// No description provided for @assistantAnalysisTotal.
  ///
  /// In en, this message translates to:
  /// **'{size} in {count} files'**
  String assistantAnalysisTotal(String size, String count);

  /// No description provided for @assistantAnalysisDisk.
  ///
  /// In en, this message translates to:
  /// **'Disk: {free} free of {total}'**
  String assistantAnalysisDisk(String free, String total);

  /// No description provided for @assistantAnalysisBiggest.
  ///
  /// In en, this message translates to:
  /// **'Biggest items'**
  String get assistantAnalysisBiggest;

  /// No description provided for @assistantAnalysisLargestFiles.
  ///
  /// In en, this message translates to:
  /// **'Largest files'**
  String get assistantAnalysisLargestFiles;

  /// No description provided for @assistantAnalysisKinds.
  ///
  /// In en, this message translates to:
  /// **'By kind'**
  String get assistantAnalysisKinds;

  /// No description provided for @assistantAnalysisHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden files: {size}'**
  String assistantAnalysisHidden(String size);

  /// No description provided for @assistantKindImage.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get assistantKindImage;

  /// No description provided for @assistantKindVideo.
  ///
  /// In en, this message translates to:
  /// **'Videos'**
  String get assistantKindVideo;

  /// No description provided for @assistantKindAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get assistantKindAudio;

  /// No description provided for @assistantKindDocument.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get assistantKindDocument;

  /// No description provided for @assistantKindArchive.
  ///
  /// In en, this message translates to:
  /// **'Archives'**
  String get assistantKindArchive;

  /// No description provided for @assistantKindOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get assistantKindOther;

  /// No description provided for @assistantRefusalNoPackageManager.
  ///
  /// In en, this message translates to:
  /// **'This computer has no package manager the app can use. On a Mac, install Homebrew from brew.sh; on Windows, winget comes with App Installer.'**
  String get assistantRefusalNoPackageManager;

  /// No description provided for @assistantRefusalPackageNotFound.
  ///
  /// In en, this message translates to:
  /// **'No program with this name was found: {detail}'**
  String assistantRefusalPackageNotFound(String detail);

  /// No description provided for @assistantRefusalAlreadyInstalled.
  ///
  /// In en, this message translates to:
  /// **'This program is already installed: {detail}'**
  String assistantRefusalAlreadyInstalled(String detail);

  /// No description provided for @assistantProposalInstall.
  ///
  /// In en, this message translates to:
  /// **'Install a program'**
  String get assistantProposalInstall;

  /// No description provided for @assistantFieldProgram.
  ///
  /// In en, this message translates to:
  /// **'Program'**
  String get assistantFieldProgram;

  /// No description provided for @assistantFieldAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get assistantFieldAbout;

  /// No description provided for @assistantFieldVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get assistantFieldVersion;

  /// No description provided for @assistantFieldCommand.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get assistantFieldCommand;

  /// No description provided for @assistantInstallNote.
  ///
  /// In en, this message translates to:
  /// **'The program is downloaded from the internet and installed with {manager}. Its license is accepted with the install.'**
  String assistantInstallNote(String manager);

  /// No description provided for @assistantInstallAdminNote.
  ///
  /// In en, this message translates to:
  /// **'This installer may ask for an administrator password; installed from here it may fail. Then run the command in Terminal yourself.'**
  String get assistantInstallAdminNote;

  /// No description provided for @assistantInstallDone.
  ///
  /// In en, this message translates to:
  /// **'Installed.'**
  String get assistantInstallDone;

  /// No description provided for @assistantPackagesTitle.
  ///
  /// In en, this message translates to:
  /// **'Programs for “{query}”'**
  String assistantPackagesTitle(String query);

  /// No description provided for @assistantPackagesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No program was found.'**
  String get assistantPackagesEmpty;

  /// No description provided for @assistantPackageInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get assistantPackageInstalled;

  /// No description provided for @assistantPackageInstall.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get assistantPackageInstall;

  /// No description provided for @assistantPackageApp.
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get assistantPackageApp;

  /// No description provided for @assistantPackageTool.
  ///
  /// In en, this message translates to:
  /// **'Command-line tool'**
  String get assistantPackageTool;

  /// No description provided for @assistantRefusalNoMole.
  ///
  /// In en, this message translates to:
  /// **'Mole is not installed; it does cleaning and app removal. Say “install Mole” and I will set it up.'**
  String get assistantRefusalNoMole;

  /// No description provided for @assistantRefusalAppNotFound.
  ///
  /// In en, this message translates to:
  /// **'No installed app has this name: {detail}'**
  String assistantRefusalAppNotFound(String detail);

  /// No description provided for @assistantRefusalAppAmbiguous.
  ///
  /// In en, this message translates to:
  /// **'Several apps fit this name; say which one: {detail}'**
  String assistantRefusalAppAmbiguous(String detail);

  /// No description provided for @assistantCleanScanTitle.
  ///
  /// In en, this message translates to:
  /// **'Cleanup scan'**
  String get assistantCleanScanTitle;

  /// No description provided for @assistantCleanScanning.
  ///
  /// In en, this message translates to:
  /// **'Mole is looking for caches, logs and leftovers…'**
  String get assistantCleanScanning;

  /// No description provided for @assistantCleanFound.
  ///
  /// In en, this message translates to:
  /// **'Can free about {size}'**
  String assistantCleanFound(String size);

  /// No description provided for @assistantCleanNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing to clean.'**
  String get assistantCleanNothing;

  /// No description provided for @assistantCleanSystemSkipped.
  ///
  /// In en, this message translates to:
  /// **'System caches are left out: they need an administrator password.'**
  String get assistantCleanSystemSkipped;

  /// No description provided for @assistantProposalClean.
  ///
  /// In en, this message translates to:
  /// **'Clean up'**
  String get assistantProposalClean;

  /// No description provided for @assistantFieldSpace.
  ///
  /// In en, this message translates to:
  /// **'Space'**
  String get assistantFieldSpace;

  /// No description provided for @assistantFieldItems.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get assistantFieldItems;

  /// No description provided for @assistantCleanNote.
  ///
  /// In en, this message translates to:
  /// **'Mole moves these to the Trash, so they can be put back. The space is freed when the Trash is emptied.'**
  String get assistantCleanNote;

  /// No description provided for @assistantCleanDone.
  ///
  /// In en, this message translates to:
  /// **'Cleaned; the files are in the Trash.'**
  String get assistantCleanDone;

  /// No description provided for @assistantProposalUninstall.
  ///
  /// In en, this message translates to:
  /// **'Remove an app'**
  String get assistantProposalUninstall;

  /// No description provided for @assistantFieldApp.
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get assistantFieldApp;

  /// No description provided for @assistantFieldFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get assistantFieldFiles;

  /// No description provided for @assistantUninstallNote.
  ///
  /// In en, this message translates to:
  /// **'The app and its leftovers go to the Trash, so they can be put back. An app that needs an administrator password cannot be removed from here.'**
  String get assistantUninstallNote;

  /// No description provided for @assistantUninstallDone.
  ///
  /// In en, this message translates to:
  /// **'Removed; it is in the Trash.'**
  String get assistantUninstallDone;

  /// No description provided for @assistantMoreFiles.
  ///
  /// In en, this message translates to:
  /// **'and {count} more'**
  String assistantMoreFiles(String count);

  /// No description provided for @assistantProposalCompress.
  ///
  /// In en, this message translates to:
  /// **'Compress'**
  String get assistantProposalCompress;

  /// No description provided for @assistantProposalExtract.
  ///
  /// In en, this message translates to:
  /// **'Open an archive'**
  String get assistantProposalExtract;

  /// No description provided for @assistantFieldExcluded.
  ///
  /// In en, this message translates to:
  /// **'Left out'**
  String get assistantFieldExcluded;

  /// No description provided for @assistantFieldArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get assistantFieldArchive;

  /// No description provided for @assistantRefusalArchiveNotLocal.
  ///
  /// In en, this message translates to:
  /// **'Archives are made and opened only on this computer: {detail}'**
  String assistantRefusalArchiveNotLocal(String detail);

  /// No description provided for @assistantRefusalNothingToArchive.
  ///
  /// In en, this message translates to:
  /// **'Nothing is left to archive after the exclusions.'**
  String get assistantRefusalNothingToArchive;

  /// No description provided for @assistantRefusalNotAnArchive.
  ///
  /// In en, this message translates to:
  /// **'Not a zip, tar or tar.gz archive: {detail}'**
  String assistantRefusalNotAnArchive(String detail);

  /// No description provided for @assistantHintUnknownTool.
  ///
  /// In en, this message translates to:
  /// **'Do it from the app: right-click an item for its menu, or use the buttons along the bottom.'**
  String get assistantHintUnknownTool;

  /// No description provided for @assistantHintMissingArgument.
  ///
  /// In en, this message translates to:
  /// **'Say what and where in one sentence, e.g. “Copy report.pdf on the Desktop to Documents”.'**
  String get assistantHintMissingArgument;

  /// No description provided for @assistantHintNotFound.
  ///
  /// In en, this message translates to:
  /// **'Write the name as the panel shows it or give the full path (e.g. ~/Documents/report.pdf). “panel 1” and “panel 2” pick a panel.'**
  String get assistantHintNotFound;

  /// No description provided for @assistantHintNotAFolder.
  ///
  /// In en, this message translates to:
  /// **'Name a folder as the destination.'**
  String get assistantHintNotAFolder;

  /// No description provided for @assistantHintMixedSources.
  ///
  /// In en, this message translates to:
  /// **'Send one request for each place.'**
  String get assistantHintMixedSources;

  /// No description provided for @assistantHintAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'Give another name, or rename the existing one first.'**
  String get assistantHintAlreadyExists;

  /// No description provided for @assistantHintInvalidName.
  ///
  /// In en, this message translates to:
  /// **'Leave out / \\ : * ? \" < > | in the name.'**
  String get assistantHintInvalidName;

  /// No description provided for @assistantHintJobNotFound.
  ///
  /// In en, this message translates to:
  /// **'Say “show my saved jobs” to see their names.'**
  String get assistantHintJobNotFound;

  /// No description provided for @assistantHintJobNameTaken.
  ///
  /// In en, this message translates to:
  /// **'Give the job another name.'**
  String get assistantHintJobNameTaken;

  /// No description provided for @assistantHintSameFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose a destination outside the source folder.'**
  String get assistantHintSameFolder;

  /// No description provided for @assistantHintInvalidAddress.
  ///
  /// In en, this message translates to:
  /// **'Write the address like 192.168.1.10 or nas.local.'**
  String get assistantHintInvalidAddress;

  /// No description provided for @assistantHintConnectionExists.
  ///
  /// In en, this message translates to:
  /// **'Open it from Connections in the left sidebar.'**
  String get assistantHintConnectionExists;

  /// No description provided for @assistantHintInvalidSettingValue.
  ///
  /// In en, this message translates to:
  /// **'Settings (bottom left) shows the values this setting takes.'**
  String get assistantHintInvalidSettingValue;

  /// No description provided for @assistantHintPackageNotFound.
  ///
  /// In en, this message translates to:
  /// **'Say “search for …” and I list programs with similar names.'**
  String get assistantHintPackageNotFound;

  /// No description provided for @assistantHintAppNotFound.
  ///
  /// In en, this message translates to:
  /// **'Write the app\'s name as it appears in the Applications folder.'**
  String get assistantHintAppNotFound;

  /// No description provided for @assistantHintArchiveNotLocal.
  ///
  /// In en, this message translates to:
  /// **'Copy the items to this computer first, then compress them.'**
  String get assistantHintArchiveNotLocal;

  /// No description provided for @assistantHintNothingToArchive.
  ///
  /// In en, this message translates to:
  /// **'Leave out fewer items.'**
  String get assistantHintNothingToArchive;

  /// No description provided for @assistantHintNotAnArchive.
  ///
  /// In en, this message translates to:
  /// **'Pick a .zip, .tar or .tar.gz file.'**
  String get assistantHintNotAnArchive;

  /// No description provided for @assistantDidYouMean.
  ///
  /// In en, this message translates to:
  /// **'Did you mean: {names}'**
  String assistantDidYouMean(String names);

  /// No description provided for @assistantExplainFailure.
  ///
  /// In en, this message translates to:
  /// **'Why?'**
  String get assistantExplainFailure;

  /// No description provided for @assistantRefusalCannotDelete.
  ///
  /// In en, this message translates to:
  /// **'I don\'t delete files: a wrong deletion may not be undone.'**
  String get assistantRefusalCannotDelete;

  /// No description provided for @assistantHintCannotDelete.
  ///
  /// In en, this message translates to:
  /// **'Select them in the panel and press F8 Delete at the bottom. To see them first, say “find the photos on the Desktop” and I list them.'**
  String get assistantHintCannotDelete;

  /// No description provided for @assistantRefusalNeedsPassword.
  ///
  /// In en, this message translates to:
  /// **'A password-protected ZIP needs a password, and I never ask for or take passwords.'**
  String get assistantRefusalNeedsPassword;

  /// No description provided for @assistantHintNeedsPassword.
  ///
  /// In en, this message translates to:
  /// **'Select the items, right-click and choose Compress > Encrypted ZIP…; you type the password there yourself.'**
  String get assistantHintNeedsPassword;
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
      <String>['en', 'tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'tr':
      return AppLocalizationsTr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
