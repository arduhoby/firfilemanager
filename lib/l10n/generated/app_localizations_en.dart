// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Fir File Manager';

  @override
  String get navLocal => 'Local';

  @override
  String get navConnections => 'Connections';

  @override
  String get navServer => 'Server';

  @override
  String get navSettings => 'Settings';

  @override
  String get categoryImages => 'Images';

  @override
  String get categoryDocuments => 'Documents';

  @override
  String get categoryAudio => 'Audio';

  @override
  String get categoryVideo => 'Video';

  @override
  String get categoryDownloads => 'Downloads';

  @override
  String get categoryMainStorage => 'Main Storage';

  @override
  String get actionCopy => 'Copy';

  @override
  String get actionMove => 'Move';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionRename => 'Rename';

  @override
  String get actionNewFolder => 'New Folder';

  @override
  String get actionPaste => 'Paste';

  @override
  String get actionSelectAll => 'Select All';

  @override
  String get actionRefresh => 'Refresh';

  @override
  String get actionOpen => 'Open';

  @override
  String get actionOpenDefault => 'Open with Default Application';

  @override
  String get actionOpenWith => 'Open With';

  @override
  String get actionChooseApplication => 'Choose Application…';

  @override
  String get actionProperties => 'Properties';

  @override
  String get actionRevealInFinder => 'Reveal in Finder';

  @override
  String get actionCompress => 'Compress';

  @override
  String get actionCompressZip => 'Compress to ZIP';

  @override
  String get actionCompressTar => 'Compress to TAR';

  @override
  String get actionCompressTarGz => 'Compress to TAR.GZ';

  @override
  String get actionExtract => 'Extract Here';

  @override
  String get actionExtractTo => 'Extract to…';

  @override
  String get actionClose => 'Close';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionRetry => 'Retry';

  @override
  String get actionSave => 'Save';

  @override
  String get actionConnect => 'Connect';

  @override
  String get actionDisconnect => 'Disconnect';

  @override
  String get actionAdd => 'Add';

  @override
  String get actionEdit => 'Edit';

  @override
  String get actionRemove => 'Remove';

  @override
  String get sortByName => 'Name';

  @override
  String get sortByDate => 'Date Modified';

  @override
  String get sortBySize => 'Size';

  @override
  String get sortByType => 'Type';

  @override
  String get sortAscending => 'Ascending';

  @override
  String get sortDescending => 'Descending';

  @override
  String get panelLeft => 'Left Panel';

  @override
  String get panelRight => 'Right Panel';

  @override
  String get panelActive => 'Active Panel';

  @override
  String operationCopying(int count) {
    return 'Copying $count items…';
  }

  @override
  String operationMoving(int count) {
    return 'Moving $count items…';
  }

  @override
  String operationDeleting(int count) {
    return 'Deleting $count items…';
  }

  @override
  String get operationComplete => 'Operation complete';

  @override
  String operationFailed(String error) {
    return 'Operation failed: $error';
  }

  @override
  String operationProgress(int current, int total) {
    return '$current / $total';
  }

  @override
  String get connectionTypeSftp => 'SFTP';

  @override
  String get connectionTypeFtp => 'FTP';

  @override
  String get connectionTypeWebdav => 'WebDAV';

  @override
  String get connectionTypeSmb => 'SMB';

  @override
  String get connectionTypeGdrive => 'Google Drive';

  @override
  String get connectionTypeDropbox => 'Dropbox';

  @override
  String get connectionHost => 'Host';

  @override
  String get connectionPort => 'Port';

  @override
  String get connectionUsername => 'Username';

  @override
  String get connectionPassword => 'Password';

  @override
  String get connectionName => 'Connection Name';

  @override
  String get connectionAuthMethod => 'Authentication Method';

  @override
  String get connectionAuthPassword => 'Password';

  @override
  String get connectionAuthKey => 'Private Key';

  @override
  String get connectionAddNew => 'Add New Connection';

  @override
  String get connectionEdit => 'Edit Connection';

  @override
  String get connectionTest => 'Test Connection';

  @override
  String get connectionTestSuccess => 'Connection successful';

  @override
  String connectionTestFailed(String error) {
    return 'Connection failed: $error';
  }

  @override
  String get connectionDisconnected => 'Disconnected';

  @override
  String get connectionReconnecting => 'Reconnecting…';

  @override
  String get serverStart => 'Start Server';

  @override
  String get serverStop => 'Stop Server';

  @override
  String get serverRunning => 'Server is running';

  @override
  String get serverStopped => 'Server is stopped';

  @override
  String get serverSharedFolder => 'Shared Folder';

  @override
  String get serverPort => 'Port';

  @override
  String get serverUsername => 'Username';

  @override
  String get serverPassword => 'Password';

  @override
  String get serverActiveConnections => 'Active Connections';

  @override
  String get serverNoConnections => 'No active connections';

  @override
  String get serverFtp => 'FTP Server';

  @override
  String get serverWebdav => 'WebDAV Server';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get errorAccessDenied => 'Access denied';

  @override
  String errorNotFound(String path) {
    return 'Not found: $path';
  }

  @override
  String errorAlreadyExists(String path) {
    return 'Already exists: $path';
  }

  @override
  String errorNetwork(String error) {
    return 'Network error: $error';
  }

  @override
  String get errorTimeout => 'Operation timed out';

  @override
  String get errorUnknown => 'An unknown error occurred';

  @override
  String get confirmDeleteTitle => 'Delete';

  @override
  String confirmDeleteMessage(int count) {
    return 'Are you sure you want to delete $count item(s)?';
  }

  @override
  String get confirmOverwriteTitle => 'Overwrite';

  @override
  String confirmOverwriteMessage(String name) {
    return '$name already exists. Overwrite?';
  }

  @override
  String get propertiesName => 'Name';

  @override
  String get propertiesPath => 'Path';

  @override
  String get propertiesSize => 'Size';

  @override
  String get propertiesType => 'Type';

  @override
  String get propertiesModified => 'Date Modified';

  @override
  String get propertiesPermissions => 'Permissions';

  @override
  String get propertiesFolder => 'Folder';

  @override
  String get propertiesFile => 'File';

  @override
  String itemsSelected(int count) {
    return '$count selected';
  }

  @override
  String itemsCount(int count) {
    return '$count items';
  }

  @override
  String get emptyFolder => 'This folder is empty';

  @override
  String get progressCurrentFile => 'Current file';

  @override
  String get progressOverall => 'Overall';

  @override
  String progressRemaining(String size) {
    return '$size remaining';
  }

  @override
  String progressSpeed(String speed) {
    return '$speed/s';
  }

  @override
  String progressEta(String time) {
    return 'ETA $time';
  }

  @override
  String get progressEtaCalculating => 'Calculating ETA…';

  @override
  String get syncPreviewTitle => 'Smart Synchronization';

  @override
  String get syncScanningFiles => 'Comparing files…';

  @override
  String get syncSelectingTargets => 'Preparing targets…';

  @override
  String contextMenuFailed(String reason) {
    return 'Could not open the menu: $reason';
  }

  @override
  String fileOpenFailed(String name) {
    return 'Could not open: $name';
  }

  @override
  String get syncNoTargetSelected =>
      'No target panel to synchronize with. The target must be connected and in a different location than the source.';

  @override
  String get syncScanningTarget => 'Scanning targets…';

  @override
  String syncFailedWithReason(String reason) {
    return 'Synchronization could not start: $reason';
  }

  @override
  String get syncSourcePanel => 'Selected panel';

  @override
  String get syncDestinationPanel => 'Destination panel';

  @override
  String syncSelectedSummary(int selected, int total) {
    return '$selected of $total files selected';
  }

  @override
  String get syncSelectChanges => 'Select differences';

  @override
  String get syncSelectAll => 'Select all';

  @override
  String get syncClearAll => 'Clear all';

  @override
  String syncStartSelected(int count) {
    return 'Synchronize ($count)';
  }

  @override
  String get syncColumnFile => 'File';

  @override
  String get syncColumnSize => 'Size';

  @override
  String get syncColumnModified => 'Modified';

  @override
  String get syncColumnStatus => 'Comparison';

  @override
  String get syncStatusNew => 'New';

  @override
  String get syncStatusDifferent => 'Different';

  @override
  String get syncStatusEqual => 'Equal';

  @override
  String get syncMissingDestination => 'Not present';

  @override
  String get syncNoChanges =>
      'No differences found. The destination already matches the selected panel.';

  @override
  String syncResultSummary(int updated, int created) {
    return 'Synchronization completed: $updated files replaced and $created new files copied.';
  }

  @override
  String syncResultFailures(int updated, int created, int failed) {
    return 'Synchronization finished: $updated files replaced, $created new files copied, $failed failed.';
  }

  @override
  String get syncCancelled => 'Synchronization cancelled.';

  @override
  String get syncStatusInaccessible => 'Inaccessible';

  @override
  String get syncShowSelectedOnly => 'Selected only';

  @override
  String get syncSearchHint => 'Search files';

  @override
  String get syncSaveJob => 'Save task…';

  @override
  String get syncEditJob => 'Edit synchronization task';

  @override
  String get syncJobName => 'Task name';

  @override
  String get syncJobNameRequired => 'Enter a task name.';

  @override
  String get syncWeekdayRequired => 'Select at least one weekday.';

  @override
  String get syncSchedule => 'Schedule';

  @override
  String get syncScheduleManual => 'Manual';

  @override
  String get syncScheduleOnce => 'Once';

  @override
  String get syncScheduleDaily => 'Every day';

  @override
  String get syncScheduleWeekly => 'Every week';

  @override
  String get syncJobEnabled => 'Automation enabled';

  @override
  String get syncRequireWifi => 'Run only on Wi-Fi';

  @override
  String get syncAllowMobileData => 'Allow mobile data';

  @override
  String get syncRequireCharging => 'Run only while charging';

  @override
  String get weekdayMonday => 'Mon';

  @override
  String get weekdayTuesday => 'Tue';

  @override
  String get weekdayWednesday => 'Wed';

  @override
  String get weekdayThursday => 'Thu';

  @override
  String get weekdayFriday => 'Fri';

  @override
  String get weekdaySaturday => 'Sat';

  @override
  String get weekdaySunday => 'Sun';

  @override
  String syncJobSaved(String name) {
    return '\"$name\" was saved.';
  }

  @override
  String syncJobNameConflict(String name) {
    return 'A task named \"$name\" already exists.';
  }

  @override
  String get syncJobsTitle => 'Fir SmartSync';

  @override
  String get syncJobsSubtitle => 'Saved synchronization tasks';

  @override
  String get syncJobsEmpty => 'No synchronization tasks have been saved.';

  @override
  String get syncJobsEmptyHint =>
      'Open synchronization from a file panel, choose the files, then select Save task.';

  @override
  String syncRunSucceeded(int updated, int created) {
    return 'Synchronization completed: $updated updated, $created created.';
  }

  @override
  String syncRunFailed(int failed) {
    return 'Synchronization failed for $failed files.';
  }

  @override
  String get syncDeleteJob => 'Delete synchronization task';

  @override
  String syncDeleteJobConfirm(String name) {
    return 'Delete \"$name\" and its schedule?';
  }

  @override
  String syncHistoryFor(String name) {
    return '$name history';
  }

  @override
  String get syncHistoryEmpty => 'No runs have been recorded.';

  @override
  String get syncFailedLabel => 'Failed';

  @override
  String get syncFailureDetails => 'Failure details';

  @override
  String get syncRunNow => 'Run now';

  @override
  String get syncHistory => 'History';

  @override
  String get panelAdd => 'Add panel';

  @override
  String get panelClose => 'Close panel';

  @override
  String panelNumber(int number) {
    return 'Panel $number';
  }

  @override
  String get targetPanels => 'Target panels';

  @override
  String get targetSourcePanel => 'Source panel';

  @override
  String get targetOperationSync => 'Sync';

  @override
  String targetSelectedSummary(int selected, int total) {
    return '$selected of $total selected';
  }

  @override
  String get targetSameLocation => 'Same location as the source panel';

  @override
  String get targetConnectionUnavailable => 'Connection is unavailable';

  @override
  String get targetLocalPanelRequired =>
      'Select a local destination panel for compression';

  @override
  String get targetContinue => 'Continue';

  @override
  String get multiTransferResultTitle => 'Transfer results';

  @override
  String multiTransferSuccess(int count) {
    return 'Transfer completed for $count target panels';
  }

  @override
  String multiTransferPartial(int successful, int total) {
    return '$successful of $total target panels completed successfully';
  }

  @override
  String get multiTransferCompleted => 'Completed';

  @override
  String get multiTransferFailed => 'Failed';

  @override
  String get multiTransferCancelled => 'Cancelled';

  @override
  String get multiTransferSkipped => 'Not started';

  @override
  String get multiTransferSourcePreserved =>
      'The source was preserved because not every target completed successfully.';

  @override
  String get multiArchiveResultTitle => 'Compression results';

  @override
  String multiArchiveSuccess(int count) {
    return 'Archive created in $count target panels';
  }

  @override
  String get archiveLocalSourceRequired =>
      'Compression currently supports files from local panels only.';

  @override
  String get multiSyncResultTitle => 'Synchronization results';

  @override
  String multiSyncSummary(int successful, int total) {
    return '$successful of $total target panels completed successfully';
  }

  @override
  String get multiSyncCompleted => 'Synchronization completed';

  @override
  String get multiSyncNoChanges => 'Already up to date';

  @override
  String get multiSyncFailed => 'Synchronization failed';

  @override
  String get multiSyncCancelled => 'Synchronization cancelled';

  @override
  String get multiSyncSkipped => 'Not started';

  @override
  String get itemIconChangeAction => 'Change icon';

  @override
  String get itemIconSearchHint => 'Search icons';

  @override
  String get itemIconNoMatch => 'No matching icon';

  @override
  String get itemIconReset => 'Restore default';

  @override
  String get itemIconColor => 'Colour';

  @override
  String get itemIconDefaultColor => 'Default colour';

  @override
  String get fontsSectionTitle => 'Fonts';

  @override
  String get fontMenuLabel => 'Menus';

  @override
  String get fontPanelLabel => 'File lists';

  @override
  String get fontMenuPickerTitle => 'Menu font';

  @override
  String get fontPanelPickerTitle => 'File list font';

  @override
  String get fontSystemDefault => 'System font';

  @override
  String get fontSameAsMenu => 'Same as menus';

  @override
  String get fontSearchHint => 'Search fonts';

  @override
  String get fontListUnavailable => 'Installed fonts could not be read';

  @override
  String get fontNoMatch => 'No matching font';

  @override
  String get fontSizeLabel => 'Size';

  @override
  String progressPercent(String value) {
    return '$value%';
  }

  @override
  String get progressPhasePreparing => 'Preparing';

  @override
  String get progressPhaseTransferring => 'Transfer';

  @override
  String get progressPhaseFinishing => 'Finishing';

  @override
  String get progressPhaseVerifying => 'Verifying';

  @override
  String progressTimeAbout(String time) {
    return 'about $time';
  }

  @override
  String get progressTimeUnknown => 'time unknown';

  @override
  String get progressTimeCalculating => 'estimating time…';

  @override
  String progressDurationHours(String hours, String minutes) {
    return '$hours h $minutes min';
  }

  @override
  String progressDurationMinutes(String minutes, String seconds) {
    return '$minutes min $seconds s';
  }

  @override
  String progressDurationSeconds(String seconds) {
    return '$seconds s';
  }

  @override
  String get progressPaused => 'paused';

  @override
  String progressFiles(String done, String total) {
    return '$done/$total files';
  }

  @override
  String get progressScanning => 'Scanning contents';

  @override
  String progressScanned(String count, String size) {
    return '$count files, $size found';
  }

  @override
  String get progressDone => 'Done';

  @override
  String get progressFailed => 'Failed';

  @override
  String get progressCancelled => 'Cancelled';

  @override
  String get progressPause => 'Pause';

  @override
  String get progressResume => 'Resume';

  @override
  String get progressMinimize => 'Move to background';

  @override
  String get progressRetryAsAdmin => 'Retry as administrator';

  @override
  String progressInaccessible(String paths) {
    return 'Inaccessible paths: $paths';
  }

  @override
  String progressZipping(String done, String total) {
    return 'Compressing $done/$total items…';
  }

  @override
  String progressUnzipping(String count) {
    return 'Extracting $count items…';
  }

  @override
  String get progressSyncing => 'Synchronizing…';

  @override
  String get progressReading => 'Reading…';

  @override
  String get progressWriting => 'Writing…';

  @override
  String get progressRestore => 'Show the panel';

  @override
  String get assistantTitle => 'Assistant';

  @override
  String get assistantInputHint =>
      'What should I do? E.g. copy the report on the Desktop to Documents';

  @override
  String get assistantSend => 'Send';

  @override
  String get assistantThinking => 'Thinking…';

  @override
  String get assistantClear => 'Clear the conversation';

  @override
  String get assistantClose => 'Close';

  @override
  String get assistantEmpty =>
      'Ask for file tasks in your own words. Every operation is shown to you first; nothing runs until you approve it.';

  @override
  String get assistantApprove => 'Approve';

  @override
  String get assistantDecline => 'Decline';

  @override
  String get assistantStatusRunning => 'Running…';

  @override
  String get assistantStatusDone => 'Done';

  @override
  String assistantStatusFailed(String error) {
    return 'Failed: $error';
  }

  @override
  String get assistantStatusDeclined => 'Declined';

  @override
  String get assistantProposalCopy => 'Copy';

  @override
  String get assistantProposalMove => 'Move';

  @override
  String get assistantProposalRename => 'Rename';

  @override
  String get assistantProposalCreateFolder => 'New folder';

  @override
  String get assistantFieldSource => 'From';

  @override
  String get assistantFieldTarget => 'To';

  @override
  String get assistantFieldNewName => 'New name';

  @override
  String get assistantFieldLocation => 'In';

  @override
  String get assistantKeepBothNote =>
      'An item with the same name at the destination is kept; the new one gets a copy name.';

  @override
  String assistantRefusalUnknownTool(String detail) {
    return 'I cannot do this yet: $detail';
  }

  @override
  String assistantRefusalMissingArgument(String detail) {
    return 'Some information is missing ($detail). Could you say it more precisely?';
  }

  @override
  String assistantRefusalNotFound(String detail) {
    return 'Not found: $detail';
  }

  @override
  String assistantRefusalNotAFolder(String detail) {
    return 'The destination is not a folder: $detail';
  }

  @override
  String assistantRefusalRemote(String detail) {
    return 'I cannot reach remote addresses yet: $detail. Open the destination in the other panel and name the folder.';
  }

  @override
  String get assistantRefusalMixedSources =>
      'Items from different places cannot be handled in one operation.';

  @override
  String assistantRefusalAlreadyExists(String detail) {
    return 'This name is already taken: $detail';
  }

  @override
  String assistantRefusalInvalidName(String detail) {
    return 'Not a valid name: $detail';
  }

  @override
  String get assistantErrorModelMissing =>
      'The model was not found. Choose one under Settings → Assistant.';

  @override
  String get assistantErrorServerMissing =>
      'llama-server was not found. Choose it under Settings → Assistant.';

  @override
  String get assistantErrorStartFailed =>
      'The model could not be started. The log has the details.';

  @override
  String get assistantErrorTimeout => 'The model did not answer in time.';

  @override
  String get assistantErrorCancelled => 'Stopped.';

  @override
  String get assistantStop => 'Stop';

  @override
  String get assistantErrorServer =>
      'Talking to the model failed. The log has the details.';

  @override
  String get assistantErrorUnreachable =>
      'The model service could not be reached. Check that Ollama or LM Studio is running, or your connection for a service on the internet, and try again.';

  @override
  String get assistantErrorModelRemoved =>
      'The chosen model can no longer be found. Choose another one under Settings → Assistant.';

  @override
  String get assistantErrorTooLong =>
      'The conversation is too long for this model. Clear it and ask again.';

  @override
  String get assistantErrorEmpty =>
      'The model gave an empty answer. Ask again in other words, or choose another model.';

  @override
  String get assistantSourceModel => 'Model that answers';

  @override
  String get assistantSourceOwn => 'The app\'s own model';

  @override
  String get assistantSourceNoTools => 'cannot use tools';

  @override
  String get assistantSourceCloud => 'runs on the internet';

  @override
  String get assistantSourceNone => 'No model chosen';

  @override
  String get assistantSourceOpen => 'Open';

  @override
  String assistantSourceOpening(String service) {
    return 'Opening $service…';
  }

  @override
  String assistantSourceNotOpened(String service) {
    return '$service did not answer. Open it yourself and refresh the list.';
  }

  @override
  String assistantSourceInstalled(String service) {
    return '$service is installed but closed.';
  }

  @override
  String get assistantSourceLmStudioServerOff =>
      'LM Studio is installed but its server is off. Start it in the Developer tab.';

  @override
  String get assistantSourceGuide =>
      'The assistant needs a model. Any one of these will do:\n• Ollama (ollama.com): install it, then download a model, such as qwen3.5:4b.\n• LM Studio (lmstudio.ai): install it, download a model and start its server.\n• Claude or an OpenAI-compatible service: add its address and key.\nThe first two run on this computer; the last one sends what you write to the internet.';

  @override
  String get assistantSourceRefresh => 'Refresh the list';

  @override
  String assistantSourceLooking(String service) {
    return 'Looking for $service…';
  }

  @override
  String assistantSourceFound(String service, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$service: found $count models.',
      one: '$service: found 1 model.',
      zero: '$service is running but has no models.',
    );
    return '$_temp0';
  }

  @override
  String assistantSourceClosed(String service) {
    return '$service is closed or not installed.';
  }

  @override
  String get assistantErrorContextTooSmall =>
      'LM Studio loaded the model with a small context. Unload it there and ask again; the assistant then loads it with the right setting.';

  @override
  String get assistantSourceLmStudioClosed =>
      'LM Studio could not be reached. If it is installed, start its server in the Developer tab.';

  @override
  String assistantSourceNeedsKey(String service) {
    return '$service asks for a key, which is not supported yet.';
  }

  @override
  String assistantSourceUnsupported(String service) {
    return '$service gave an unexpected answer. It may be an old version; update it and try again.';
  }

  @override
  String get assistantErrorRefused =>
      'The model declined this request because of its safety rules. Ask in other words or choose another model.';

  @override
  String get assistantErrorKeyRejected =>
      'The service did not accept the key. Check it or create a new one.';

  @override
  String get assistantErrorOutOfCredit =>
      'Your account at the service has no credit left.';

  @override
  String get assistantErrorRateLimited =>
      'The service\'s usage limit was reached. Try again later.';

  @override
  String assistantErrorRateLimitedWait(int seconds) {
    return 'The service\'s usage limit was reached. Try again in $seconds seconds.';
  }

  @override
  String get assistantSourceGone => 'Deleted service';

  @override
  String get assistantPlaceHere => 'on this computer';

  @override
  String get assistantPlaceNetwork => 'on the local network';

  @override
  String get assistantPlaceInternet => 'internet';

  @override
  String assistantDataTitle(String name) {
    return 'Send data to $name?';
  }

  @override
  String assistantDataSent(String host) {
    return 'With this model, your questions, the errors you ask about and the earlier messages of this conversation go to $host. If you also allow actions, the paths of open folders and the names of saved jobs and connections may go there too. Your connection passwords are not sent.';
  }

  @override
  String get assistantDataTerms =>
      'Free services may store what you write or use it for training. Read the service\'s terms first.';

  @override
  String get assistantDataActions =>
      'This does not let it act on your computer; that is asked separately when needed.';

  @override
  String get assistantDataAllow => 'Allow';

  @override
  String assistantPermissionData(String name) {
    return '$name: send data';
  }

  @override
  String get assistantPermissionDataHint =>
      'While off, nothing is sent to this service.';

  @override
  String assistantPermissionActions(String name) {
    return '$name: scans and actions on this computer';
  }

  @override
  String get assistantPermissionActionsHint =>
      'While on, it can scan and propose actions; every action still waits for your approval.';

  @override
  String assistantActionsAsk(String name) {
    return 'For your question, $name may scan this computer, look at lists and propose actions. What it finds may go to the service. Do you allow this? Every action still waits for your approval.';
  }

  @override
  String get assistantActionsOnce => 'Only this time';

  @override
  String get assistantActionsAlways => 'Always for this service';

  @override
  String get assistantActionsNo => 'No';

  @override
  String assistantActionsOnceGiven(String name) {
    return 'You allowed $name to scan and act for this question only.';
  }

  @override
  String assistantActionsAlwaysGiven(String name) {
    return 'You allowed $name to scan and act. You can take this back under Settings → Assistant.';
  }

  @override
  String assistantActionsNotGiven(String name) {
    return 'You did not allow $name; it only answers with text in this conversation.';
  }

  @override
  String get assistantErrorDataNotAllowed =>
      'Sending data to this service is not allowed. You can allow it under Settings → Assistant.';

  @override
  String get assistantErrorActionsNotAllowed =>
      'This service may not scan or act on this computer; nothing was done.';

  @override
  String get assistantServicesTitle => 'Claude and OpenAI-compatible services';

  @override
  String get assistantServicesHint =>
      'Enter the address and key and try the connection. Then choose it in the list above.';

  @override
  String get assistantServiceAdd => 'Add a service';

  @override
  String get assistantServiceEdit => 'Edit the service';

  @override
  String get assistantServiceRemove => 'Delete the service';

  @override
  String assistantServiceRemoveAsk(String name) {
    return 'Delete $name and its saved key?';
  }

  @override
  String get assistantServiceToolsYes => 'can call tools';

  @override
  String get assistantServiceToolsNo => 'chat only';

  @override
  String get assistantServiceNotTried => 'not tried';

  @override
  String get assistantServiceTemplate => 'Template';

  @override
  String get assistantServiceTemplateOther => 'Other';

  @override
  String get assistantServiceName => 'Name';

  @override
  String get assistantServiceAddress => 'Address (URL)';

  @override
  String assistantServiceAddressUsed(String address) {
    return 'Address used: $address';
  }

  @override
  String get assistantServiceAddressInvalid => 'This is not an https address.';

  @override
  String get assistantServiceAddressSecret =>
      'The address cannot contain a user name, a key or anything after a question mark. Enter the key in its own field.';

  @override
  String get assistantServiceAddressPlain =>
      'An address on the internet must start with https.';

  @override
  String get assistantServiceKey => 'API key (if needed)';

  @override
  String get assistantServiceKeyKept =>
      'Leave empty to keep a saved key; it is deleted if the address moves to another server.';

  @override
  String get assistantServiceKeyInvalid =>
      'The key contains a space or an invalid character.';

  @override
  String get assistantServiceKeyPlain =>
      'A key is not sent to an unencrypted address. Use https or leave the key empty.';

  @override
  String get assistantServiceKeyPage => 'Open the key page';

  @override
  String get assistantServiceKeySession =>
      'The keychain is not available. The key is only used until the app closes.';

  @override
  String get assistantServiceModel => 'Model';

  @override
  String get assistantServiceModelHint =>
      'Pick from the list or type its name.';

  @override
  String get assistantServiceGetModels => 'Get the models';

  @override
  String assistantServiceModelsFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Found $count models.',
      one: 'Found 1 model.',
    );
    return '$_temp0';
  }

  @override
  String get assistantServiceNoPrices =>
      'The service gives no price information.';

  @override
  String get assistantServiceNoList =>
      'The service gives no list of models. Type the model\'s name.';

  @override
  String get assistantServiceFreeOnly => 'Free only';

  @override
  String get assistantServiceTry =>
      'Try the connection (uses a few hundred tokens)';

  @override
  String get assistantServiceAsking => 'Asking the service…';

  @override
  String get assistantServiceWorks => 'It works. The model can call tools.';

  @override
  String get assistantServiceWorksNoTools =>
      'It answers but did not call a tool; it can only be used for chat.';

  @override
  String get assistantServiceUnreachable =>
      'No secure connection to the service. Check the address and your internet connection.';

  @override
  String get assistantServiceNotFound =>
      'The service did not find this model or address.';

  @override
  String get assistantSettingsTitle => 'Assistant (experimental)';

  @override
  String get assistantSettingsEnable => 'Show the assistant';

  @override
  String get assistantSettingsEnableHint =>
      'A model on this computer sends nothing anywhere. A service on the internet needs your permission first.';

  @override
  String get assistantSettingsModel => 'Model file';

  @override
  String get assistantSettingsServer => 'llama-server program';

  @override
  String get assistantSettingsDefault => 'Default location';

  @override
  String get assistantSettingsAuto => 'Found automatically';

  @override
  String get assistantSettingsChoose => 'Choose';

  @override
  String get assistantSettingsReset => 'Use the default';

  @override
  String assistantModelMissing(String size) {
    return 'The model is not on this computer yet ($size).';
  }

  @override
  String get assistantModelReady => 'The model is ready.';

  @override
  String get assistantModelChecking => 'Checking the model…';

  @override
  String get assistantModelDownload => 'Download the model';

  @override
  String get assistantModelRetry => 'Try again';

  @override
  String get assistantModelCancel => 'Stop';

  @override
  String assistantModelDownloading(String done, String total) {
    return 'Downloading the model: $done of $total';
  }

  @override
  String get assistantModelResumeNote =>
      'A stopped download continues where it stopped.';

  @override
  String get assistantModelFailedNetwork =>
      'The download failed; check the connection and try again. It continues where it stopped.';

  @override
  String get assistantModelFailedIntegrity =>
      'The downloaded file was damaged and was deleted. Try again.';

  @override
  String get assistantModelFailedStorage =>
      'The model could not be saved. Is there enough free space?';

  @override
  String get assistantOfferTitle => 'Assistant';

  @override
  String get assistantOfferBody =>
      'Fir File Manager has an assistant you can ask for file work in your own words. It shows you every action first.\n\nYou choose a model for it: one from Ollama or LM Studio on this computer, or a service you enter a key for. The app downloads nothing and sends nothing to the internet by itself.\n\nIf you decline, the app works without the assistant. You can switch it on later under Settings → Assistant.';

  @override
  String get assistantOfferOpen => 'Open the assistant';

  @override
  String get assistantOfferSkip => 'Not now';

  @override
  String get assistantSettingsModelFolder => 'Download folder';

  @override
  String get assistantSettingsAppFolder => 'The app\'s own folder';

  @override
  String get assistantSettingsFolderNote =>
      'A model already downloaded stays where it is; move it into the new folder or download it again.';

  @override
  String get assistantAsk => 'Ask the assistant';

  @override
  String get assistantExplainCaption => 'What does this error mean?';

  @override
  String assistantRefusalInvalidSchedule(String detail) {
    return 'I could not use this time: $detail. Could you give the time as HH:MM and the day or date clearly?';
  }

  @override
  String assistantRefusalJobNotFound(String detail) {
    return 'No saved job has this name: $detail';
  }

  @override
  String assistantRefusalJobNameTaken(String detail) {
    return 'A saved job already has this name: $detail';
  }

  @override
  String assistantRefusalSameFolder(String detail) {
    return 'The destination is the source folder or inside it: $detail';
  }

  @override
  String get assistantProposalSaveJob => 'Save a job';

  @override
  String get assistantProposalRunJob => 'Run a saved job';

  @override
  String get assistantFieldName => 'Name';

  @override
  String get assistantFieldSchedule => 'When';

  @override
  String get assistantScheduleManual => 'By hand, when you run it';

  @override
  String assistantScheduleDaily(String time) {
    return 'Every day at $time';
  }

  @override
  String assistantScheduleWeekly(String days, String time) {
    return 'Every $days at $time';
  }

  @override
  String assistantScheduleOnce(String date) {
    return 'Once, $date';
  }

  @override
  String get assistantSaveJobNote =>
      'New and changed files are copied to the destination; nothing is deleted there. A scheduled job also runs while the app is closed.';

  @override
  String get assistantJobsTitle => 'Saved jobs';

  @override
  String get assistantJobsEmpty => 'There are no saved jobs yet.';

  @override
  String assistantJobNext(String date) {
    return 'Next run: $date';
  }

  @override
  String assistantJobLast(String date, String outcome) {
    return 'Last run: $date, $outcome';
  }

  @override
  String assistantReportTitle(String name) {
    return 'Report: $name';
  }

  @override
  String get assistantReportNone => 'This job has not run yet.';

  @override
  String get assistantReportNoneAny => 'No saved job has run yet.';

  @override
  String get assistantOutcomeSuccess => 'completed';

  @override
  String get assistantOutcomePartial => 'completed with errors';

  @override
  String get assistantOutcomeFailed => 'failed';

  @override
  String get assistantOutcomeCancelled => 'cancelled';

  @override
  String assistantReportCounts(
    String scanned,
    String created,
    String updated,
    String failed,
  ) {
    return '$scanned files checked, $created new, $updated updated, $failed failed';
  }

  @override
  String assistantReportTransfer(String size, String duration) {
    return '$size copied in $duration';
  }

  @override
  String assistantReportMoreFailures(String count) {
    return 'and $count more';
  }

  @override
  String get assistantMakeJob => 'Save as a job';

  @override
  String assistantMakeJobDraft(String source, String destination) {
    return 'Create a saved job that synchronizes $source into $destination every day at 02:00';
  }

  @override
  String assistantRefusalUnknownConnectionType(String detail) {
    return 'I could not tell the connection type: $detail. Is it SFTP, FTP, WebDAV, SMB or a cloud drive?';
  }

  @override
  String assistantRefusalInvalidAddress(String detail) {
    return 'This server address cannot be used: $detail';
  }

  @override
  String assistantRefusalInvalidPort(String detail) {
    return 'The port must be a number from 1 to 65535: $detail';
  }

  @override
  String assistantRefusalConnectionExists(String detail) {
    return 'This connection is already saved: $detail';
  }

  @override
  String get assistantProposalConnection => 'New connection';

  @override
  String get assistantProposalScan => 'Scan the local network';

  @override
  String get assistantScanNote =>
      'Devices on this computer\'s network are tried on the file server ports (21, 22, 443, 445, 8080). It takes a few seconds.';

  @override
  String get assistantFieldType => 'Type';

  @override
  String get assistantFieldAddress => 'Address';

  @override
  String get assistantFieldUser => 'User';

  @override
  String get assistantFieldFolder => 'Folder';

  @override
  String get assistantConnectionPasswordNote =>
      'You type the password in the form that opens; the assistant never sees it.';

  @override
  String get assistantConnectionCloudNote =>
      'You sign in to your account in the browser; the assistant never sees it.';

  @override
  String get assistantOpenForm => 'Open the form';

  @override
  String get assistantConnectionSaved =>
      'Connection saved. Open it from the connections on the left.';

  @override
  String get assistantConnectionsTitle => 'Saved connections';

  @override
  String get assistantConnectionsEmpty => 'There are no saved connections yet.';

  @override
  String get assistantScanTitle => 'Found on the network';

  @override
  String get assistantScanEmpty =>
      'No file server was found. Is the device on and on the same network?';

  @override
  String get assistantScanPrepare => 'Prepare';

  @override
  String get assistantScanSaved => 'Saved';

  @override
  String get assistantScanWebHint =>
      'Ports 443 and 8080 are open on any web server; it may not be WebDAV.';

  @override
  String assistantRefusalUnknownSetting(String detail) {
    return 'The assistant cannot change this setting: $detail. Open Settings for it.';
  }

  @override
  String assistantRefusalInvalidSettingValue(String detail) {
    return 'This setting cannot take this value: $detail';
  }

  @override
  String assistantRefusalSettingUnchanged(String detail) {
    return 'The setting already has this value: $detail';
  }

  @override
  String get assistantProposalSetting => 'Change a setting';

  @override
  String get assistantFieldSetting => 'Setting';

  @override
  String get assistantFieldNow => 'Now';

  @override
  String get assistantFieldNew => 'New';

  @override
  String get assistantSettingSinglePanel => 'Single panel';

  @override
  String get assistantSettingShowHidden => 'Show hidden files';

  @override
  String get assistantSettingVerifyCopies => 'Verify copies';

  @override
  String get assistantSettingAnimationSounds => 'Animation sounds';

  @override
  String get assistantSettingMenuFontSize => 'Menu font size';

  @override
  String get assistantSettingPanelFontSize => 'Panel font size';

  @override
  String get assistantSettingSortBy => 'Sort files by';

  @override
  String get assistantSettingSortAscending => 'Sort order';

  @override
  String get assistantSettingDriveDisplay => 'Drive buttons';

  @override
  String get assistantSettingFilePartSize => 'Split file part size (MB)';

  @override
  String get assistantValueOn => 'On';

  @override
  String get assistantValueOff => 'Off';

  @override
  String get assistantValueAscending => 'Ascending';

  @override
  String get assistantValueDescending => 'Descending';

  @override
  String get assistantValueSortName => 'Name';

  @override
  String get assistantValueSortDate => 'Date';

  @override
  String get assistantValueSortSize => 'Size';

  @override
  String get assistantValueSortType => 'Type';

  @override
  String get assistantValueIconOnly => 'Icon only';

  @override
  String get assistantValueLabelOnly => 'Name only';

  @override
  String get assistantValueIconAndLabel => 'Icon and name';

  @override
  String get assistantValueSystemLanguage => 'System language';

  @override
  String get assistantRefusalEmptySearch =>
      'What should I look for? Give a name, a kind (photo, video, document…), a size or a date.';

  @override
  String get assistantSearchTitle => 'File search';

  @override
  String get assistantAnalysisTitle => 'Disk analysis';

  @override
  String assistantTaskScanned(String count) {
    return '$count files checked';
  }

  @override
  String get assistantTaskStop => 'Stop';

  @override
  String assistantSearchFound(String count) {
    return '$count files found';
  }

  @override
  String get assistantSearchNone => 'No file matches.';

  @override
  String assistantSearchShowing(String count) {
    return 'Showing the newest $count.';
  }

  @override
  String get assistantRevealHint => 'Click a file to open its folder.';

  @override
  String assistantGapUnreadable(String count) {
    return '$count items could not be read and were skipped.';
  }

  @override
  String get assistantGapLimit =>
      'The folder holds too many items; only part was checked.';

  @override
  String get assistantGapStopped =>
      'Stopped; this is what was found until then.';

  @override
  String assistantTaskFailed(String error) {
    return 'Could not finish: $error';
  }

  @override
  String assistantAnalysisTotal(String size, String count) {
    return '$size in $count files';
  }

  @override
  String assistantAnalysisDisk(String free, String total) {
    return 'Disk: $free free of $total';
  }

  @override
  String get assistantAnalysisBiggest => 'Biggest items';

  @override
  String get assistantAnalysisLargestFiles => 'Largest files';

  @override
  String get assistantAnalysisKinds => 'By kind';

  @override
  String assistantAnalysisHidden(String size) {
    return 'Hidden files: $size';
  }

  @override
  String get assistantKindImage => 'Photos';

  @override
  String get assistantKindVideo => 'Videos';

  @override
  String get assistantKindAudio => 'Audio';

  @override
  String get assistantKindDocument => 'Documents';

  @override
  String get assistantKindArchive => 'Archives';

  @override
  String get assistantKindOther => 'Other';

  @override
  String get assistantRefusalNoPackageManager =>
      'This computer has no package manager the app can use. On a Mac, install Homebrew from brew.sh; on Windows, winget comes with App Installer.';

  @override
  String assistantRefusalPackageNotFound(String detail) {
    return 'No program with this name was found: $detail';
  }

  @override
  String assistantRefusalAlreadyInstalled(String detail) {
    return 'This program is already installed: $detail';
  }

  @override
  String get assistantProposalInstall => 'Install a program';

  @override
  String get assistantFieldProgram => 'Program';

  @override
  String get assistantFieldAbout => 'About';

  @override
  String get assistantFieldVersion => 'Version';

  @override
  String get assistantFieldCommand => 'Command';

  @override
  String assistantInstallNote(String manager) {
    return 'The program is downloaded from the internet and installed with $manager. Its license is accepted with the install.';
  }

  @override
  String get assistantInstallAdminNote =>
      'This installer may ask for an administrator password; installed from here it may fail. Then run the command in Terminal yourself.';

  @override
  String get assistantInstallDone => 'Installed.';

  @override
  String assistantPackagesTitle(String query) {
    return 'Programs for “$query”';
  }

  @override
  String get assistantPackagesEmpty => 'No program was found.';

  @override
  String get assistantPackageInstalled => 'Installed';

  @override
  String get assistantPackageInstall => 'Install';

  @override
  String get assistantPackageApp => 'App';

  @override
  String get assistantPackageTool => 'Command-line tool';

  @override
  String get assistantRefusalNoMole =>
      'Mole is not installed; it does cleaning and app removal. Say “install Mole” and I will set it up.';

  @override
  String assistantRefusalAppNotFound(String detail) {
    return 'No installed app has this name: $detail';
  }

  @override
  String assistantRefusalAppAmbiguous(String detail) {
    return 'Several apps fit this name; say which one: $detail';
  }

  @override
  String get assistantCleanScanTitle => 'Cleanup scan';

  @override
  String get assistantCleanScanning =>
      'Mole is looking for caches, logs and leftovers…';

  @override
  String assistantCleanFound(String size) {
    return 'Can free about $size';
  }

  @override
  String get assistantCleanNothing => 'Nothing to clean.';

  @override
  String get assistantCleanSystemSkipped =>
      'System caches are left out: they need an administrator password.';

  @override
  String get assistantProposalClean => 'Clean up';

  @override
  String get assistantFieldSpace => 'Space';

  @override
  String get assistantFieldItems => 'Items';

  @override
  String get assistantCleanNote =>
      'Mole moves these to the Trash, so they can be put back. The space is freed when the Trash is emptied.';

  @override
  String get assistantCleanDone => 'Cleaned; the files are in the Trash.';

  @override
  String get assistantProposalUninstall => 'Remove an app';

  @override
  String get assistantFieldApp => 'App';

  @override
  String get assistantFieldFiles => 'Files';

  @override
  String get assistantUninstallNote =>
      'The app and its leftovers go to the Trash, so they can be put back. An app that needs an administrator password cannot be removed from here.';

  @override
  String get assistantUninstallDone => 'Removed; it is in the Trash.';

  @override
  String assistantMoreFiles(String count) {
    return 'and $count more';
  }

  @override
  String get assistantProposalCompress => 'Compress';

  @override
  String get assistantProposalExtract => 'Open an archive';

  @override
  String get assistantFieldExcluded => 'Left out';

  @override
  String get assistantFieldArchive => 'Archive';

  @override
  String assistantRefusalArchiveNotLocal(String detail) {
    return 'Archives are made and opened only on this computer: $detail';
  }

  @override
  String get assistantRefusalNothingToArchive =>
      'Nothing is left to archive after the exclusions.';

  @override
  String assistantRefusalNotAnArchive(String detail) {
    return 'Not a zip, tar or tar.gz archive: $detail';
  }

  @override
  String get assistantHintUnknownTool =>
      'Do it from the app: right-click an item for its menu, or use the buttons along the bottom.';

  @override
  String get assistantHintMissingArgument =>
      'Say what and where in one sentence, e.g. “Copy report.pdf on the Desktop to Documents”.';

  @override
  String get assistantHintNotFound =>
      'Write the name as the panel shows it or give the full path (e.g. ~/Documents/report.pdf). “panel 1” and “panel 2” pick a panel.';

  @override
  String get assistantHintNotAFolder => 'Name a folder as the destination.';

  @override
  String get assistantHintMixedSources => 'Send one request for each place.';

  @override
  String get assistantHintAlreadyExists =>
      'Give another name, or rename the existing one first.';

  @override
  String get assistantHintInvalidName =>
      'Leave out / \\ : * ? \" < > | in the name.';

  @override
  String get assistantHintJobNotFound =>
      'Say “show my saved jobs” to see their names.';

  @override
  String get assistantHintJobNameTaken => 'Give the job another name.';

  @override
  String get assistantHintSameFolder =>
      'Choose a destination outside the source folder.';

  @override
  String get assistantHintInvalidAddress =>
      'Write the address like 192.168.1.10 or nas.local.';

  @override
  String get assistantHintConnectionExists =>
      'Open it from Connections in the left sidebar.';

  @override
  String get assistantHintInvalidSettingValue =>
      'Settings (bottom left) shows the values this setting takes.';

  @override
  String get assistantHintPackageNotFound =>
      'Say “search for …” and I list programs with similar names.';

  @override
  String get assistantHintAppNotFound =>
      'Write the app\'s name as it appears in the Applications folder.';

  @override
  String get assistantHintArchiveNotLocal =>
      'Copy the items to this computer first, then compress them.';

  @override
  String get assistantHintNothingToArchive => 'Leave out fewer items.';

  @override
  String get assistantHintNotAnArchive => 'Pick a .zip, .tar or .tar.gz file.';

  @override
  String assistantDidYouMean(String names) {
    return 'Did you mean: $names';
  }

  @override
  String get assistantExplainFailure => 'Why?';

  @override
  String get assistantRefusalCannotDelete =>
      'I don\'t delete files: a wrong deletion may not be undone.';

  @override
  String get assistantHintCannotDelete =>
      'Select them in the panel and press F8 Delete at the bottom. To see them first, say “find the photos on the Desktop” and I list them.';

  @override
  String get assistantRefusalNeedsPassword =>
      'A password-protected ZIP needs a password, and I never ask for or take passwords.';

  @override
  String get assistantHintNeedsPassword =>
      'Select the items, right-click and choose Compress > Encrypted ZIP…; you type the password there yourself.';
}
