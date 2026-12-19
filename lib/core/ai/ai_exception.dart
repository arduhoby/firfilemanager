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

  /// The service does not accept the key, or asks for one.
  keyRejected,

  /// The account at the service has no credit left.
  outOfCredit,

  /// Too many questions, or tokens, for now.
  rateLimited,

  /// The user has not allowed sending data to this service.
  dataNotAllowed,

  /// The user has not allowed this service to act on this computer.
  actionsNotAllowed,

  /// The model declined to answer.
  refused,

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
  const AiException(this.code, this.message, {this.retryAfter});

  final AiErrorCode code;
  final String message;

  /// How long the service asks to wait; null when it does not say.
  final Duration? retryAfter;

  @override
  String toString() => 'AiException(${code.name}): $message';
}
