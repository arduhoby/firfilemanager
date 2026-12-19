import 'dart:ffi';
import 'dart:io';

/// Makes Windows end the process [pid] together with this app, however the
/// app ends: closed, crashed or killed from the Task Manager.
///
/// The process joins a job object that only this app holds open; Windows
/// ends everything in the job when its last handle closes. Returns whether
/// the process was tied. Always false on other platforms, which stop their
/// children on a signal instead.
bool endWithThisProcess(int pid) {
  if (!Platform.isWindows) return false;
  final job = _job ??= _createJob();
  if (job == 0) return false;
  final process = _openProcess(_processTerminate | _processSetQuota, 0, pid);
  if (process == 0) return false;
  try {
    return _assignProcessToJobObject(job, process) != 0;
  } finally {
    _closeHandle(process);
  }
}

/// The job's handle, open until the app ends; 0 when it could not be made.
int? _job;

const _processTerminate = 0x0001;
const _processSetQuota = 0x0100;

// JOBOBJECT_EXTENDED_LIMIT_INFORMATION on 64-bit Windows, the only one
// Flutter builds for: its size and where LimitFlags is in it.
const _extendedLimitInformation = 9;
const _limitInformationSize = 144;
const _limitFlagsOffset = 16;
const _killOnJobClose = 0x2000;
const _zeroedMemory = 0x0040;

int _createJob() {
  final job = _createJobObject(nullptr, nullptr);
  if (job == 0) return 0;
  final information = _localAlloc(_zeroedMemory, _limitInformationSize);
  if (information == nullptr) {
    _closeHandle(job);
    return 0;
  }
  (information + _limitFlagsOffset).cast<Uint32>().value = _killOnJobClose;
  final limited = _setInformationJobObject(
    job,
    _extendedLimitInformation,
    information,
    _limitInformationSize,
  );
  _localFree(information);
  if (limited != 0) return job;
  _closeHandle(job);
  return 0;
}

final _kernel32 = DynamicLibrary.open('kernel32.dll');

final _createJobObject = _kernel32
    .lookupFunction<
      IntPtr Function(Pointer<Void>, Pointer<Void>),
      int Function(Pointer<Void>, Pointer<Void>)
    >('CreateJobObjectW');

final _setInformationJobObject = _kernel32
    .lookupFunction<
      Int32 Function(IntPtr, Int32, Pointer<Uint8>, Uint32),
      int Function(int, int, Pointer<Uint8>, int)
    >('SetInformationJobObject');

final _assignProcessToJobObject = _kernel32
    .lookupFunction<Int32 Function(IntPtr, IntPtr), int Function(int, int)>(
      'AssignProcessToJobObject',
    );

final _openProcess = _kernel32
    .lookupFunction<
      IntPtr Function(Uint32, Int32, Uint32),
      int Function(int, int, int)
    >('OpenProcess');

final _closeHandle = _kernel32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');

final _localAlloc = _kernel32
    .lookupFunction<
      Pointer<Uint8> Function(Uint32, IntPtr),
      Pointer<Uint8> Function(int, int)
    >('LocalAlloc');

final _localFree = _kernel32
    .lookupFunction<
      Pointer<Uint8> Function(Pointer<Uint8>),
      Pointer<Uint8> Function(Pointer<Uint8>)
    >('LocalFree');
