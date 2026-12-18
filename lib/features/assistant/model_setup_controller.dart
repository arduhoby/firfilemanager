import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/local_model_service.dart';
import '../../core/ai/model_download.dart';
import '../../core/settings/settings_provider.dart';
import '../../core/storage/models/transfer_progress.dart';

enum ModelSetupPhase { checking, missing, downloading, ready, failed }

@immutable
class ModelSetupState {
  const ModelSetupState({
    this.phase = ModelSetupPhase.checking,
    this.received = 0,
    this.total = 0,
    this.failure,
  });

  final ModelSetupPhase phase;
  final int received;
  final int total;
  final ModelDownloadFailure? failure;

  double? get fraction => total > 0 ? received / total : null;
}

/// What the download needs; tests replace it.
@immutable
class ModelSetupEnvironment {
  const ModelSetupEnvironment({
    required this.source,
    required this.folder,
    required this.resolveModel,
    required this.downloader,
  });

  final ModelSource source;

  /// The download folder for the folder setting.
  final Future<Directory> Function(String? chosen) folder;

  /// The model file for the model and folder settings.
  final Future<String> Function(String? configured, String? folder)
  resolveModel;
  final ModelDownloader downloader;
}

final modelSetupEnvironmentProvider = Provider<ModelSetupEnvironment>(
  (ref) => ModelSetupEnvironment(
    source: defaultModelSource,
    folder: modelsDirectory,
    resolveModel: (configured, folder) =>
        resolveModelPath(configured, folder: folder),
    downloader: ModelDownloader(),
  ),
);

/// Whether the assistant's model is on this computer, and its download.
/// The model is only downloaded when the user asks for it.
class ModelSetupController extends Notifier<ModelSetupState> {
  CancelToken? _cancel;

  @override
  ModelSetupState build() {
    final (configured, folder) = ref.watch(
      settingsProvider.select((s) => (s.aiModelPath, s.aiModelFolder)),
    );
    unawaited(_check(configured, folder));
    ref.onDispose(() => _cancel?.cancel());
    return const ModelSetupState();
  }

  Future<void> _check(String? configured, String? folder) async {
    final path = await ref
        .read(modelSetupEnvironmentProvider)
        .resolveModel(configured, folder);
    if (state.phase == ModelSetupPhase.downloading) return;
    state = ModelSetupState(
      phase: File(path).existsSync()
          ? ModelSetupPhase.ready
          : ModelSetupPhase.missing,
    );
  }

  /// Downloads the model into the app's folder and uses it. A download
  /// that stopped continues where it stopped.
  Future<void> download() async {
    if (state.phase == ModelSetupPhase.downloading) return;
    final environment = ref.read(modelSetupEnvironmentProvider);
    final cancel = _cancel = CancelToken();
    state = ModelSetupState(
      phase: ModelSetupPhase.downloading,
      total: environment.source.size,
    );
    try {
      await environment.downloader.download(
        environment.source,
        await environment.folder(ref.read(settingsProvider).aiModelFolder),
        cancel: cancel,
        onProgress: (received, total) {
          if (!cancel.isCancelled) {
            state = ModelSetupState(
              phase: ModelSetupPhase.downloading,
              received: received,
              total: total,
            );
          }
        },
      );
      state = const ModelSetupState(phase: ModelSetupPhase.ready);
      // The downloaded model replaces a model file chosen earlier.
      if (ref.read(settingsProvider).aiModelPath != null) {
        await ref.read(settingsProvider.notifier).setAiModelPath(null);
      }
    } on ModelDownloadException catch (error) {
      debugPrint(
        'MODEL DOWNLOAD FAILED: ${error.failure.name}: '
        '${error.message}',
      );
      state = error.failure == ModelDownloadFailure.cancelled
          ? const ModelSetupState(phase: ModelSetupPhase.missing)
          : ModelSetupState(
              phase: ModelSetupPhase.failed,
              failure: error.failure,
            );
    } finally {
      if (identical(_cancel, cancel)) _cancel = null;
    }
  }

  void cancel() => _cancel?.cancel();
}

final modelSetupProvider =
    NotifierProvider<ModelSetupController, ModelSetupState>(
      ModelSetupController.new,
    );
