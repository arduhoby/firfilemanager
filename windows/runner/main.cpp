#include <algorithm>
#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <filesystem>
#include <iterator>
#include <shellapi.h>
#include <vector>

#include "flutter_window.h"
#include "utils.h"

namespace {

std::vector<std::wstring> WideArguments() {
  int argc = 0;
  wchar_t** argv = ::CommandLineToArgvW(::GetCommandLineW(), &argc);
  std::vector<std::wstring> result;
  if (!argv) return result;
  for (int index = 1; index < argc; ++index) result.emplace_back(argv[index]);
  ::LocalFree(argv);
  return result;
}

constexpr size_t kMaximumElevatedTreeEntries = 100000;
constexpr int kMaximumElevatedTreeDepth = 64;

bool IsProtectedPath(const std::filesystem::path& input) {
  const std::wstring raw = input.native();
  if (!input.is_absolute() || raw.rfind(L"\\\\.\\", 0) == 0 ||
      raw.rfind(L"\\\\?\\GLOBALROOT", 0) == 0) {
    return true;
  }
  const size_t colon = raw.find(L':', 2);
  if (colon != std::wstring::npos) return true;
  std::error_code error;
  const auto path = std::filesystem::absolute(input, error).lexically_normal();
  if (error || path.empty() || path == path.root_path()) return true;
  const auto root = path.root_path();
  if (!root.empty() && ::GetDriveTypeW(root.c_str()) == DRIVE_REMOTE) {
    return true;
  }
  wchar_t user_profile[MAX_PATH] = {};
  const DWORD length = ::GetEnvironmentVariableW(
      L"USERPROFILE", user_profile, static_cast<DWORD>(std::size(user_profile)));
  if (length > 0 && length < std::size(user_profile)) {
    const auto profile = std::filesystem::path(user_profile).lexically_normal();
    const auto normalized_profile = profile.wstring();
    const auto normalized_path = path.wstring();
    if (normalized_path == normalized_profile ||
        (normalized_path.size() > normalized_profile.size() &&
         _wcsnicmp(normalized_path.c_str(), normalized_profile.c_str(),
                   normalized_profile.size()) == 0 &&
         (normalized_path[normalized_profile.size()] == L'\\' ||
          normalized_path[normalized_profile.size()] == L'/'))) {
      return true;
    }
  }
  return false;
}

bool HasReparsePoint(const std::filesystem::path& path) {
  const DWORD attributes = ::GetFileAttributesW(path.c_str());
  return attributes == INVALID_FILE_ATTRIBUTES ||
         (attributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0;
}

bool HasSafeExistingAncestors(std::filesystem::path path) {
  std::error_code error;
  while (!path.empty() && path != path.root_path()) {
    if (std::filesystem::exists(path, error)) {
      if (error || HasReparsePoint(path)) return false;
    } else if (error) {
      return false;
    }
    path = path.parent_path();
  }
  return true;
}

bool InspectSafeTree(const std::filesystem::path& root) {
  std::error_code error;
  if (!std::filesystem::exists(root, error) || error || HasReparsePoint(root)) {
    return false;
  }
  if (!std::filesystem::is_directory(root, error)) return !error;

  size_t entry_count = 0;
  std::filesystem::recursive_directory_iterator iterator(
      root, std::filesystem::directory_options::none, error);
  if (error) return false;
  const std::filesystem::recursive_directory_iterator end;
  while (iterator != end) {
    if (++entry_count > kMaximumElevatedTreeEntries ||
        iterator.depth() > kMaximumElevatedTreeDepth ||
        HasReparsePoint(iterator->path())) {
      return false;
    }
    iterator.increment(error);
    if (error) return false;
  }
  return true;
}

bool IsSameOrNestedPath(const std::filesystem::path& candidate,
                        const std::filesystem::path& parent) {
  const auto normalized_candidate = candidate.lexically_normal().wstring();
  const auto normalized_parent = parent.lexically_normal().wstring();
  return normalized_candidate == normalized_parent ||
         (normalized_candidate.size() > normalized_parent.size() &&
          _wcsnicmp(normalized_candidate.c_str(), normalized_parent.c_str(),
                    normalized_parent.size()) == 0 &&
          (normalized_candidate[normalized_parent.size()] == L'\\' ||
           normalized_candidate[normalized_parent.size()] == L'/'));
}

bool CopyTreeIntoNewPath(const std::filesystem::path& source,
                         const std::filesystem::path& target) {
  std::error_code error;
  std::filesystem::create_directories(target.parent_path(), error);
  if (error || !HasSafeExistingAncestors(target.parent_path())) return false;
  if (!std::filesystem::is_directory(source, error)) {
    return !error && std::filesystem::copy_file(
                         source, target, std::filesystem::copy_options::none,
                         error) &&
           !error;
  }
  std::filesystem::create_directories(target, error);
  if (error) return false;
  std::filesystem::recursive_directory_iterator iterator(
      source, std::filesystem::directory_options::none, error);
  if (error) return false;
  const std::filesystem::recursive_directory_iterator end;
  while (iterator != end) {
    const auto relative = std::filesystem::relative(iterator->path(), source, error);
    if (error) return false;
    const auto destination = target / relative;
    if (iterator->is_directory(error)) {
      std::filesystem::create_directories(destination, error);
    } else {
      std::filesystem::create_directories(destination.parent_path(), error);
      if (!error) {
        std::filesystem::copy_file(iterator->path(), destination,
                                   std::filesystem::copy_options::none,
                                   error);
      }
    }
    if (error) return false;
    iterator.increment(error);
    if (error) return false;
  }
  return true;
}

bool CopyTreeSafely(const std::filesystem::path& source,
                    const std::filesystem::path& target) {
  std::error_code error;
  if (!InspectSafeTree(source) || IsProtectedPath(target) ||
      !HasSafeExistingAncestors(target.parent_path()) ||
      IsSameOrNestedPath(target, source)) {
    return false;
  }
  const bool target_exists = std::filesystem::exists(target, error);
  if (error || (target_exists && HasReparsePoint(target))) return false;

  const auto nonce = std::to_wstring(::GetCurrentProcessId()) + L"-" +
                     std::to_wstring(::GetTickCount64());
  const auto temporary = target.parent_path() /
      (L"." + target.filename().wstring() + L".fir-part-" + nonce);
  const auto backup = target.parent_path() /
      (L"." + target.filename().wstring() + L".fir-backup-" + nonce);
  if (std::filesystem::exists(temporary, error) || error ||
      std::filesystem::exists(backup, error) || error) {
    return false;
  }
  if (!CopyTreeIntoNewPath(source, temporary)) {
    std::filesystem::remove_all(temporary, error);
    return false;
  }

  bool backed_up = false;
  if (target_exists) {
    std::filesystem::rename(target, backup, error);
    if (error) {
      std::filesystem::remove_all(temporary, error);
      return false;
    }
    backed_up = true;
  }
  std::filesystem::rename(temporary, target, error);
  if (error) {
    std::error_code cleanup_error;
    std::filesystem::remove_all(temporary, cleanup_error);
    if (backed_up) {
      std::filesystem::rename(backup, target, cleanup_error);
    }
    return false;
  }
  if (backed_up) {
    std::filesystem::remove_all(backup, error);
    if (error) return false;
  }
  return true;
}

bool DeleteTreeSafely(const std::filesystem::path& source) {
  if (!InspectSafeTree(source)) return false;
  std::error_code error;
  std::filesystem::remove_all(source, error);
  return !error;
}

int RunElevatedFileOperation(const std::vector<std::wstring>& arguments) {
  if (arguments.size() < 4 || arguments[0] != L"--fir-elevated-operation") {
    return 90;
  }
  const std::wstring operation = arguments[1];
  size_t item_count = 0;
  try {
    item_count = static_cast<size_t>(std::stoul(arguments[2]));
  } catch (...) {
    return 91;
  }
  if (item_count == 0 || (operation == L"copy" &&
                          arguments.size() != 3 + item_count * 2) ||
      ((operation == L"delete" || operation == L"mkdir") &&
       arguments.size() != 3 + item_count)) return 92;
  if (operation != L"copy" && operation != L"delete" &&
      operation != L"mkdir") return 93;

  try {
    for (size_t index = 0; index < item_count; ++index) {
      const std::filesystem::path source(arguments[3 + index]);
      if (IsProtectedPath(source)) return 94;
      if (operation == L"copy") {
        const std::filesystem::path target(arguments[3 + item_count + index]);
        if (target.empty() || IsProtectedPath(target)) return 95;
        if (!CopyTreeSafely(source, target)) return 96;
      } else if (operation == L"delete") {
        if (!DeleteTreeSafely(source)) return 96;
      } else {
        if (!HasSafeExistingAncestors(source.parent_path())) return 96;
        std::filesystem::create_directories(source);
      }
    }
  } catch (...) {
    return 96;
  }
  return 0;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  const auto wide_arguments = WideArguments();
  if (!wide_arguments.empty() &&
      wide_arguments[0] == L"--fir-elevated-operation") {
    return RunElevatedFileOperation(wide_arguments);
  }
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  const bool headless =
      std::find(command_line_arguments.begin(), command_line_arguments.end(),
                "--run-sync-id") != command_line_arguments.end() ||
      std::find(command_line_arguments.begin(), command_line_arguments.end(),
                "--run-sync") != command_line_arguments.end();
  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, headless);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"fir_file_manager", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
