#include "flutter_window.h"

#include <optional>
#include <sstream>
#include <shellapi.h>
#include <filesystem>
#include <limits>
#include <thread>

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"

namespace {

constexpr UINT kElevatedOperationCompletedMessage = WM_APP + 301;

struct ElevatedOperationReply {
  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result;
  bool completed;
};

std::wstring QuoteArgument(const std::wstring& value) {
  std::wstring quoted = L"\"";
  size_t backslashes = 0;
  for (const wchar_t character : value) {
    if (character == L'\\') {
      ++backslashes;
      continue;
    }
    if (character == L'\"') {
      quoted.append(backslashes * 2 + 1, L'\\');
      quoted.push_back(L'\"');
      backslashes = 0;
      continue;
    }
    quoted.append(backslashes, L'\\');
    backslashes = 0;
    quoted.push_back(character);
  }
  quoted.append(backslashes * 2, L'\\');
  quoted.push_back(L'\"');
  return quoted;
}

std::wstring WideFromUtf8(const std::string& value) {
  if (value.empty()) return std::wstring();
  const int length = ::MultiByteToWideChar(
      CP_UTF8, MB_ERR_INVALID_CHARS, value.data(),
      static_cast<int>(value.size()), nullptr, 0);
  if (length <= 0) return std::wstring();
  std::wstring result(length, L'\0');
  ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, value.data(),
                        static_cast<int>(value.size()), result.data(), length);
  return result;
}

bool RunElevatedHelper(const std::string& operation,
                       const std::vector<std::string>& sources,
                       const std::vector<std::string>& targets) {
  if (sources.empty() ||
      (operation == "copy" && targets.size() != sources.size()) ||
      ((operation == "delete" || operation == "mkdir") && !targets.empty()) ||
      (operation != "copy" && operation != "delete" && operation != "mkdir")) {
    return false;
  }
  wchar_t executable[MAX_PATH] = {};
  if (::GetModuleFileNameW(nullptr, executable, MAX_PATH) == 0) return false;

  std::wstringstream parameters;
  parameters << L"--fir-elevated-operation " << WideFromUtf8(operation) << L" "
             << sources.size();
  for (const auto& source : sources) {
    parameters << L" " << QuoteArgument(WideFromUtf8(source));
  }
  if (operation == "copy") {
    for (const auto& target : targets) {
      parameters << L" " << QuoteArgument(WideFromUtf8(target));
    }
  }

  SHELLEXECUTEINFOW info = {};
  info.cbSize = sizeof(info);
  info.fMask = SEE_MASK_NOCLOSEPROCESS | SEE_MASK_NOASYNC;
  info.lpVerb = L"runas";
  info.lpFile = executable;
  const std::wstring arguments = parameters.str();
  info.lpParameters = arguments.c_str();
  info.nShow = SW_HIDE;
  if (!::ShellExecuteExW(&info) || info.hProcess == nullptr) return false;
  ::WaitForSingleObject(info.hProcess, INFINITE);
  DWORD exit_code = 1;
  ::GetExitCodeProcess(info.hProcess, &exit_code);
  ::CloseHandle(info.hProcess);
  return exit_code == 0;
}

std::optional<uint64_t> AllocatedFileSize(const std::filesystem::path& path) {
  DWORD high = 0;
  ::SetLastError(NO_ERROR);
  const DWORD low = ::GetCompressedFileSizeW(path.c_str(), &high);
  if (low == INVALID_FILE_SIZE && ::GetLastError() != NO_ERROR) {
    return std::nullopt;
  }
  return (static_cast<uint64_t>(high) << 32) | low;
}

std::optional<uint64_t> AllocatedTreeSize(const std::filesystem::path& path) {
  const DWORD attributes = ::GetFileAttributesW(path.c_str());
  if (attributes == INVALID_FILE_ATTRIBUTES) return std::nullopt;
  if ((attributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
    return uint64_t{0};
  }
  if ((attributes & FILE_ATTRIBUTE_DIRECTORY) == 0) {
    return AllocatedFileSize(path);
  }

  uint64_t total = 0;
  WIN32_FIND_DATAW data = {};
  const auto pattern = path / L"*";
  HANDLE handle = ::FindFirstFileW(pattern.c_str(), &data);
  if (handle == INVALID_HANDLE_VALUE) return std::nullopt;
  bool success = true;
  do {
    const std::wstring name(data.cFileName);
    if (name == L"." || name == L"..") continue;
    const auto child_size = AllocatedTreeSize(path / name);
    if (!child_size.has_value()) {
      success = false;
      break;
    }
    total += child_size.value();
  } while (::FindNextFileW(handle, &data));
  if (::GetLastError() != ERROR_NO_MORE_FILES) success = false;
  ::FindClose(handle);
  if (!success) return std::nullopt;
  return total;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project, bool headless)
    : project_(project), headless_(headless) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  auto elevated_channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "fir_file_manager/elevated_operations",
          &flutter::StandardMethodCodec::GetInstance());
  elevated_channel->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() != "execute" || call.arguments() == nullptr) {
          result->NotImplemented();
          return;
        }
        const auto* arguments = std::get_if<flutter::EncodableMap>(call.arguments());
        if (arguments == nullptr) {
          result->Error("invalid_request", "Geçersiz yetkili işlem isteği.");
          return;
        }
        const auto operation_it = arguments->find(flutter::EncodableValue("operation"));
        const auto sources_it = arguments->find(flutter::EncodableValue("sources"));
        const auto targets_it = arguments->find(flutter::EncodableValue("targets"));
        if (operation_it == arguments->end() || sources_it == arguments->end() ||
            targets_it == arguments->end()) {
          result->Error("invalid_request", "Eksik yetkili işlem alanı.");
          return;
        }
        const auto* operation = std::get_if<std::string>(&operation_it->second);
        const auto* source_values = std::get_if<flutter::EncodableList>(&sources_it->second);
        const auto* target_values = std::get_if<flutter::EncodableList>(&targets_it->second);
        if (!operation || !source_values || !target_values ||
            (*operation != "copy" && *operation != "delete" &&
             *operation != "mkdir")) {
          result->Error("invalid_request", "Desteklenmeyen yetkili işlem.");
          return;
        }
        std::vector<std::string> sources;
        std::vector<std::string> targets;
        for (const auto& value : *source_values) {
          const auto* path = std::get_if<std::string>(&value);
          if (!path || path->empty()) {
            result->Error("invalid_path", "Geçersiz kaynak yolu.");
            return;
          }
          sources.push_back(*path);
        }
        for (const auto& value : *target_values) {
          const auto* path = std::get_if<std::string>(&value);
          if (!path || path->empty()) {
            result->Error("invalid_path", "Geçersiz hedef yolu.");
            return;
          }
          targets.push_back(*path);
        }
        if (sources.empty() ||
            (*operation == "copy" && targets.size() != sources.size()) ||
            ((*operation == "delete" || *operation == "mkdir") &&
             !targets.empty())) {
          result->Error("invalid_request", "Kaynak/hedef yolları uyuşmuyor.");
          return;
        }
        const HWND window = GetHandle();
        const std::string requested_operation = *operation;
        std::thread([window, requested_operation, sources = std::move(sources),
                     targets = std::move(targets), result = std::move(result)]() mutable {
          const bool completed =
              RunElevatedHelper(requested_operation, sources, targets);
          auto* reply = new ElevatedOperationReply{std::move(result), completed};
          if (!::PostMessageW(window, kElevatedOperationCompletedMessage,
                              0, reinterpret_cast<LPARAM>(reply))) {
            delete reply;
          }
        }).detach();
      });
  elevated_operations_channel_ = std::move(elevated_channel);

  auto folder_properties_channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "fir_file_manager/folder_properties",
          &flutter::StandardMethodCodec::GetInstance());
  folder_properties_channel->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() != "allocatedSize" || call.arguments() == nullptr) {
          result->NotImplemented();
          return;
        }
        const auto* arguments = std::get_if<flutter::EncodableMap>(call.arguments());
        if (arguments == nullptr) {
          result->Error("invalid_request", "Geçersiz klasör bilgisi isteği.");
          return;
        }
        const auto path_it = arguments->find(flutter::EncodableValue("path"));
        if (path_it == arguments->end()) {
          result->Error("invalid_path", "Klasör yolu eksik.");
          return;
        }
        const auto* utf8_path = std::get_if<std::string>(&path_it->second);
        if (utf8_path == nullptr || utf8_path->empty()) {
          result->Error("invalid_path", "Geçersiz klasör yolu.");
          return;
        }
        const std::wstring wide_path = WideFromUtf8(*utf8_path);
        if (wide_path.empty()) {
          result->Error("invalid_path", "Klasör yolu çözümlenemedi.");
          return;
        }
        const auto size = AllocatedTreeSize(std::filesystem::path(wide_path));
        if (!size.has_value() ||
            size.value() > static_cast<uint64_t>(
                               std::numeric_limits<int64_t>::max())) {
          result->Error("metadata_failed", "Disk kullanımı hesaplanamadı.");
          return;
        }
        result->Success(flutter::EncodableValue(
            static_cast<int64_t>(size.value())));
      });
  folder_properties_channel_ = std::move(folder_properties_channel);
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!headless_) {
      this->Show();
    }
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case kElevatedOperationCompletedMessage: {
      std::unique_ptr<ElevatedOperationReply> reply(
          reinterpret_cast<ElevatedOperationReply*>(lparam));
      reply->result->Success(flutter::EncodableValue(reply->completed));
      return 0;
    }
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
