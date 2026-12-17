// An in-process stand-in for llama-server: a fake Process whose "server" is
// a real HttpServer on the port the arguments name, so LlamaServer and
// LocalModelClient are tested over real HTTP without a model.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

class FakeLlamaProcess implements Process {
  FakeLlamaProcess(this.pid);

  @override
  final int pid;

  final _stdout = StreamController<List<int>>();
  final _stderr = StreamController<List<int>>();
  final _exit = Completer<int>();
  final List<ProcessSignal> signals = [];

  /// Ignores the first polite stop, as a hung server would.
  bool ignoreTerm = false;
  void Function()? onExit;

  void printErr(String line) => _stderr.add(utf8.encode('$line\n'));

  void exit(int code) {
    if (_exit.isCompleted) return;
    onExit?.call();
    unawaited(_stdout.close());
    unawaited(_stderr.close());
    _exit.complete(code);
  }

  @override
  Stream<List<int>> get stdout => _stdout.stream;

  @override
  Stream<List<int>> get stderr => _stderr.stream;

  @override
  IOSink get stdin => throw UnimplementedError();

  @override
  Future<int> get exitCode => _exit.future;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    signals.add(signal);
    if (signal == ProcessSignal.sigterm && ignoreTerm) return true;
    exit(-signal.signalNumber);
    return true;
  }
}

/// What the fake answers and what it saw.
class FakeLlamaServer {
  FakeLlamaServer({this.loadingPolls = 2, this.reply});

  /// /health answers 503 this many times before 200.
  int loadingPolls;

  /// The body of every chat answer; a tool call by default.
  Map<String, Object?>? reply;

  final List<List<String>> starts = [];
  final List<Map<String, String>?> environments = [];

  /// The key the last start was given, through its environment.
  String get apiKey => environments.last!['LLAMA_API_KEY']!;
  final List<Map<String, Object?>> chatBodies = [];
  final List<String?> chatAuthorizations = [];
  FakeLlamaProcess? process;
  HttpServer? _http;
  var _nextPid = 4000;

  /// Set to simulate a server that dies while loading.
  bool crashWhileLoading = false;

  /// Set to simulate a server that never becomes ready.
  bool neverReady = false;

  String argument(String name) {
    final arguments = starts.last;
    return arguments[arguments.indexOf(name) + 1];
  }

  Future<Process> start(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  }) async {
    starts.add(arguments);
    environments.add(environment);
    final fake = FakeLlamaProcess(_nextPid++);
    process = fake;
    final port = int.parse(arguments[arguments.indexOf('--port') + 1]);
    final key = environment?['LLAMA_API_KEY'] ?? '';
    fake.printErr('main: server is listening, api key $key');
    if (crashWhileLoading) {
      fake.printErr('error loading model: unknown architecture');
      Timer(const Duration(milliseconds: 20), () => fake.exit(1));
      return fake;
    }
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    _http = http;
    fake.onExit = () => unawaited(http.close(force: true));
    var polls = 0;
    http.listen((request) async {
      if (request.uri.path == '/health') {
        final ready = !neverReady && polls++ >= loadingPolls;
        request.response.statusCode = ready ? 200 : 503;
      } else if (request.uri.path == '/v1/chat/completions') {
        final body = await utf8.decoder.bind(request).join();
        chatBodies.add((jsonDecode(body) as Map).cast<String, Object?>());
        final auth = request.headers.value(HttpHeaders.authorizationHeader);
        chatAuthorizations.add(auth);
        if (auth != 'Bearer $key') {
          request.response.statusCode = 401;
        } else {
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode(reply ?? _toolCallReply));
        }
      } else {
        request.response.statusCode = 404;
      }
      await request.response.close();
    });
    return fake;
  }

  Future<void> close() async => _http?.close(force: true);
}

const _toolCallReply = {
  'choices': [
    {
      'message': {
        'role': 'assistant',
        'content': '',
        'tool_calls': [
          {
            'id': 'c1',
            'type': 'function',
            'function': {
              'name': 'install_program',
              'arguments': '{"name":"VLC"}',
            },
          },
        ],
      },
    },
  ],
  'usage': {
    'prompt_tokens': 1375,
    'prompt_tokens_details': {'cached_tokens': 1350},
  },
};
