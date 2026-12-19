/// Why the model could not answer. The UI turns [code] into a message
/// in the user's language; [message] is for the log.
enum AiErrorCode {
  /// The model file is not where the settings say.
  modelMissing,

  /// No llama-server program was found for this platform.
  serverMissing,

  /// llama-server stopped or never became ready.
  startFailed,

  /// The model did not answer in time.
  timeout,

  /// The service answered with an error or something unreadable.
  serverError,

  /// Nothing answers at the service's address.
  unreachable,

  /// The service no longer has the chosen model.
  modelRemoved,

  /// The conversation does not fit into the model's context.
  tooLong,

  /// The model is loaded with too little context for the assistant.
  contextTooSmall,

  /// The model answered with nothing.
  emptyAnswer,

  /// The user stopped the question.
  cancelled,
}

class AiException implements Exception {
  const AiException(this.code, this.message);

  final AiErrorCode code;
  final String message;

  @override
  String toString() => 'AiException(${code.name}): $message';
}
